@tool
extends "res://addons/rbxl_importer_v2/native/writer.gd"

## Bounded two-pass XML importer. XMLParser holds the input in memory; no DOM
## or full JSON tree is built. First validate nesting and index tokens/offsets.
## Then decode a single instance at a time, staging the body before its header
## so warnings and property migrations are accurate even on the last record.
const XMLValues := preload("res://addons/rbxl_importer_v2/native/xml_values.gd")
const Chunk := preload("res://addons/rbxl_importer_v2/native/chunk.gd")
const MAX_DEPTH := 512
const MAX_PROPERTIES := 4096
const MIB := 1024 * 1024
const FILE_LIMIT_MIB := 32
const MOBILE_FILE_LIMIT_MIB := 8
const MAX_ITEMS := 60000
const MOBILE_MAX_ITEMS := 16000
var _mobile := OS.has_feature("mobile")
var _raw := PackedByteArray()
var _parser := XMLParser.new()
var _values := XMLValues.new()
var _classes := []
var _tokens := []
var _offsets := []
var _ids := []
var _parents := []
var _root_fields := {}
var _metadata := []
var _unclosed := []
var _owners := []
var _props_depth := -1
var _aux_start := -1
var _aux_depth := -1
var _decimal := RegEx.create_from_string(r'\{"__bobux_decimal":\[null,"(-?(?:0|[1-9][0-9]*)(?:[.][0-9]+)?(?:[eE][+-]?[0-9]+)?)"\]\}')
var _shared_id := ""
var _shared_text := ""
var _root_seen := false
var _events := 0

var last_error: String:
	get:
		return error

static func supports(path: String, mobile: bool = OS.has_feature("mobile")) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	var limit := MOBILE_FILE_LIMIT_MIB if mobile else FILE_LIMIT_MIB
	return file != null and file.get_length() <= limit * MIB and _xml_prefix(file)

## Eligibility includes device limits, but format detection must not. A file
## that is too big for offline XML is not a malformed binary place.
static func recognizes(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and _xml_prefix(file)

static func _xml_prefix(file: FileAccess) -> bool:
	var probe := file.get_buffer(256)
	if probe.size() >= 3 and probe.slice(0, 3).hex_encode() == "efbbbf":
		probe = probe.slice(3)
	if probe.slice(0, 8) == "<roblox!".to_ascii_buffer():
		return false
	var text := probe.get_string_from_ascii().strip_edges()
	return not text.begins_with("<roblox!") and (text.begins_with("<roblox") or text.begins_with("<?xml") or text.begins_with("<!--"))

func convert_file(source: String, output: String, rows: bool = true, progress: String = "", prefetch_requested: bool = false, blob_rows: bool = false) -> Error:
	inline_limit_exceeded = false
	_rows = rows
	if rows and blob_rows:
		_pool = BlobPool.new()
	_progress_path = progress
	var src := FileAccess.open(source, FileAccess.READ)
	if src == null:
		error = "cannot read RBXLX file"
		return ERR_FILE_CANT_READ
	var length := src.get_length()
	var limit := MOBILE_FILE_LIMIT_MIB if _mobile else FILE_LIMIT_MIB
	if length <= 0:
		error = "empty XML document"
		return ERR_FILE_CORRUPT
	if length > limit * MIB:
		error = "XML place is too large for local import (%d bytes; limit: %d MiB)." % [length, limit]
		return ERR_OUT_OF_MEMORY
	_raw = src.get_buffer(length)
	src.close()
	if _raw.size() != length or _raw.has(0):
		error = "truncated XML or null character"
		return ERR_FILE_CORRUPT
	if _raw.size() >= 3 and _raw.slice(0, 3).hex_encode() == "efbbbf":
		_raw = _raw.slice(3)
	var document := _raw.get_string_from_utf8()
	if document.to_utf8_buffer() != _raw:
		error = "RBXLX input must contain valid UTF-8"
		return ERR_PARSE_ERROR
	# XML 1.0 normalizes physical line endings before resolving entities.
	document = document.replace("\r\n", "\n").replace("\r", "\n").strip_edges()
	if not document.ends_with(">") or document.begins_with("<roblox!"):
		error = "invalid or truncated XML document"
		return ERR_FILE_CORRUPT
	_raw = document.to_utf8_buffer()
	document = ""
	if _parser.open_buffer(_raw) != OK:
		error = "cannot open XML document"
		return ERR_PARSE_ERROR
	_scan()
	if not error.is_empty():
		return ERR_PARSE_ERROR
	_assign_ids()
	if not error.is_empty():
		return ERR_PARSE_ERROR
	if prefetch_requested:
		_values.warn("Local XML conversion used cached assets only. External asset references were retained.")
	return _stage(output)

func _fail(reason: String) -> void:
	if error.is_empty():
		error = "RBXLX at byte %d: %s" % [_parser.get_node_offset(), reason]

func _offset() -> int:
	# XMLParser may subsume one or two spaces into the next token.
	return _raw.find(60, _parser.get_node_offset())

func _attributes() -> Dictionary:
	var result := {}
	if _parser.get_attribute_count() > 64:
		_fail("too many XML attributes")
		return result
	for i in _parser.get_attribute_count():
		var key := _parser.get_attribute_name(i)
		if result.has(key):
			_fail("duplicate XML attribute")
			return {}
		result[key] = _parser.get_attribute_value(i)
	return result

func _open(tag: String) -> void:
	var depth := _unclosed.size()
	if depth >= MAX_DEPTH or tag.is_empty() or tag.length() > 256:
		_fail("invalid tag or nesting limit exceeded")
		return
	var parent: String = "" if depth == 0 else _unclosed[-1]
	if depth == 0:
		if _root_seen or tag != "roblox":
			_fail("expected one roblox root")
			return
		_root_seen = true
		_root_fields = _attributes()
		if str(_root_fields.get("version", "4")) != "4":
			_fail("unsupported XML place version")
	elif _props_depth >= 0:
		if depth - _props_depth > 24 or tag == "Item":
			_fail("unexpected Item or excessive nesting in property")
	elif _aux_start >= 0:
		if tag == "Item":
			_fail("unexpected Item inside auxiliary field")
	elif tag == "Item" and parent in ["roblox", "Item"]:
		var attributes := _attributes()
		var kind := str(attributes.get("class", ""))
		var token := str(attributes.get("referent", "")).strip_edges()
		var limit := MOBILE_MAX_ITEMS if _mobile else MAX_ITEMS
		if _classes.size() >= limit:
			_fail("too many XML items for local import (limit: %d)." % limit)
			return
		if kind.is_empty() or kind.length() > 256 or token.length() > 1024:
			_fail("missing or invalid XML item class or referent")
			return
		_parents.append(-1 if _owners.is_empty() else _owners[-1])
		_owners.append(_classes.size())
		_classes.append(kind)
		_tokens.append(token)
		_offsets.append(-1)
	elif tag == "Properties" and parent == "Item":
		if _offsets[_owners[-1]] != -1:
			_fail("duplicate Properties section")
			return
		_offsets[_owners[-1]] = _offset()
		_props_depth = depth
	elif tag == "SharedStrings" and parent == "roblox":
		pass
	elif tag == "SharedString" and parent == "SharedStrings":
		_shared_id = _parser.get_named_attribute_value_safe("md5")
		_shared_text = ""
		if _shared_id.is_empty() or _values.shared.has(_shared_id) or _values.shared.size() >= 100000:
			_fail("missing or duplicate XML shared string ID")
	elif parent == "roblox" or (parent == "Item" and tag == "External"):
		# Preserve Meta, External and future root-level elements losslessly.
		_aux_start = _offset()
		_aux_depth = depth
	else:
		_fail("unexpected element %s under %s" % [tag, parent])
	_unclosed.append(tag)

func _close(tag: String, single: bool) -> void:
	if _unclosed.is_empty() or _unclosed[-1] != tag:
		_fail("mismatched closing tag: " + tag.left(64))
		return
	_unclosed.pop_back()
	var depth := _unclosed.size()
	if _props_depth >= 0:
		if depth == _props_depth:
			_props_depth = -1
	elif _aux_start >= 0:
		if depth == _aux_depth:
			var end := _raw.find(62, _aux_start if single else _offset())
			if end < 0:
				_fail("unterminated root metadata")
				return
			var xml := _raw.slice(_aux_start, end + 1).get_string_from_utf8()
			_metadata.append(xml if depth == 1 else {"item_index": _owners[-1], "xml": xml})
			_aux_start = -1
			_aux_depth = -1
	elif tag == "Item":
		_owners.pop_back()
	elif tag == "SharedString":
		_values.shared[_shared_id] = Chunk.string_value(_values.base64_bytes(_shared_text))
		if not _values.error.is_empty():
			_fail(_values.error)
		_shared_id = ""
		_shared_text = ""

func _scan() -> void:
	while error.is_empty() and _parser.read() == OK:
		_events += 1
		if _events > (1600000 if _mobile else 6000000):
			_fail("XML event limit exceeded")
			return
		if (_events & 1023) == 0:
			_progress("Checking XML structure", _parser.get_node_offset(), _raw.size())
		var node := _parser.get_node_type()
		match node:
			XMLParser.NODE_ELEMENT:
				var tag := _parser.get_node_name()
				_open(tag)
				if error.is_empty() and _parser.is_empty():
					_close(tag, true)
			XMLParser.NODE_ELEMENT_END:
				_close(_parser.get_node_name().strip_edges(), false)
			XMLParser.NODE_TEXT, XMLParser.NODE_CDATA:
				if not _shared_id.is_empty():
					_shared_text += _parser.get_node_data() if node == XMLParser.NODE_TEXT else _parser.get_node_name()
				elif _props_depth < 0 and _aux_start < 0:
					if node == XMLParser.NODE_CDATA or not _parser.get_node_data().strip_edges().is_empty():
						_fail("unexpected text outside properties")
			XMLParser.NODE_COMMENT:
				# Godot reports DOCTYPE/ENTITY declarations as NODE_COMMENT.
				var p := _offset()
				if p < 0 or _raw.slice(p, p + 4) != "<!--".to_ascii_buffer():
					_fail("DTD and entity declarations are not supported")
			XMLParser.NODE_UNKNOWN:
				if _root_seen or not _parser.get_node_name().begins_with("?xml "):
					_fail("unsupported processing instruction")
			_:
				_fail("invalid XML token")
	if not _unclosed.is_empty() or not _root_seen or _classes.is_empty():
		_fail("missing root, items or closing tag")

func _assign_ids() -> void:
	var reserved := {}
	for token in _tokens:
		reserved[XMLValues.numeric_id(token)] = true
	var seen := {}
	var next := 0
	var duplicates := 0
	for i in _tokens.size():
		var token: String = _tokens[i]
		var ref_id := XMLValues.numeric_id(token)
		if ref_id < 0 or seen.has(ref_id):
			while reserved.has(next) or seen.has(next):
				next += 1
			ref_id = next
			next += 1
		seen[ref_id] = true
		_ids.append(ref_id)
		# Parentage is structural. Copied trees can reuse tokens that no
		# property actually targets. Keep all nodes, but reject ambiguous
		# targets when resolving Ref and Content.Ref in pass two.
		if not token.is_empty() and _values.ids.has(token):
			if not _values.duplicate_refs.has(token):
				_values.duplicate_refs[token] = [_values.ids[token]]
			_values.duplicate_refs[token].append(ref_id)
			duplicates += 1
		elif not token.is_empty():
			_values.ids[token] = ref_id
		if _parents[i] != -1:
			_parents[i] = _ids[_parents[i]]
	_tokens.clear()
	if duplicates:
		_values.warn("Remapped %d duplicate XML referent(s) to distinct IDs; all items retained." % duplicates)

func _read_instance(i: int) -> Dictionary:
	var result := {}
	if _offsets[i] == -1:
		return result
	if _parser.seek(_offsets[i]) != OK or _parser.get_node_type() != XMLParser.NODE_ELEMENT or _parser.get_node_name() != "Properties":
		_fail("cannot read indexed item")
		return result
	if _parser.is_empty():
		return result
	var seen := {}
	while error.is_empty() and _parser.read() == OK:
		match _parser.get_node_type():
			XMLParser.NODE_ELEMENT_END:
				_values.migrate(_classes[i], result)
				return result
			XMLParser.NODE_ELEMENT:
				var attributes := _attributes()
				var key := str(attributes.get("name", ""))
				if key.is_empty() or key.length() > 512 or seen.has(key) or seen.size() >= MAX_PROPERTIES:
					_fail("missing, duplicate or excessive properties for item %d" % _ids[i])
					return {}
				seen[key] = true
				var value: Variant = _read_property(_parser.get_node_name(), attributes)
				if _values.error.is_empty() and error.is_empty():
					_values.assign(result, _ids[i], key, value)
				if not _values.error.is_empty():
					_fail("%s.%s: %s" % [_classes[i], key, _values.error])
	_fail("unterminated Properties")
	return {}

func _read_property(tag: String, attributes: Dictionary) -> Variant:
	var values := {"": ""}
	var start := _offset()
	var path := ""
	var single := _parser.is_empty()
	if not single:
		while _parser.read() == OK:
			var node := _parser.get_node_type()
			if tag in ["string", "ProtectedString"] and node != XMLParser.NODE_TEXT:
				# XMLParser suppresses all-whitespace runs shorter than 3 bytes.
				var gap := _parser.get_node_offset()
				if _raw[gap] in [9, 10, 13, 32]:
					values[""] += _raw.slice(gap, _offset()).get_string_from_utf8()
			if node == XMLParser.NODE_ELEMENT_END:
				if path.is_empty():
					break
				path = path.get_base_dir()
			elif node == XMLParser.NODE_ELEMENT:
				var key := _parser.get_node_name()
				var next := key if path.is_empty() else path + "/" + key
				values[next] = ""
				if not _parser.is_empty():
					path = next
			elif node == XMLParser.NODE_TEXT:
				values[path] += _parser.get_node_data()
			elif node == XMLParser.NODE_CDATA:
				values[path] += _parser.get_node_name()
	var result: Variant = _values.parse(tag, values, attributes)
	if result == null and _values.error.is_empty():
		var end := _raw.find(62, start if single else _offset())
		if end < 0:
			_fail("malformed unknown property")
			return null
		result = {"__bobux_xml_type": tag, "xml": _raw.slice(start, end + 1).get_string_from_utf8()}
	return result

func _progress(label: String, done: int, total: int) -> void:
	if not _progress_path.is_empty() and Time.get_ticks_msec() >= _next_update:
		post_progress(_progress_path, label, done, total)
		_next_update = Time.get_ticks_msec() + 250

func _put(s: String) -> void:
	# Only an impossible-in-source [null,NUMBER] marker can substitute a
	# whitelisted number. Quoted user source and metadata stay escaped.
	super._put(_decimal.sub(s, "$1", true) if "__bobux_decimal" in s else s)

func _stage(target: String) -> Error:
	var token := "%d_%d_%d" % [OS.get_process_id(), OS.get_thread_caller_id(), Time.get_ticks_usec()]
	var stage := target + ".partial." + token
	var body := stage + ".body"
	if FileAccess.file_exists(stage) or FileAccess.file_exists(body):
		error = "staging file already exists"
		return ERR_ALREADY_EXISTS
	_file = FileAccess.open(body, FileAccess.WRITE)
	if _file == null:
		error = "cannot create XML staging file"
		return ERR_FILE_CANT_WRITE
	_total = _ids.size()
	for i in _total:
		if (i & 255) == 0:
			_progress("Decoding XML properties", i, _total)
		var properties := _read_instance(i)
		if not error.is_empty():
			break
		if _rows:
			_instance_line("instance_full", str(_ids[i]), _classes[i], properties)
		else:
			var item := {"class": _classes[i], "properties": properties}
			_put(("" if i == 0 else ",") + '"%d":' % _ids[i] + _json(item))
		if not error.is_empty():
			break
	if error.is_empty():
		_write_edges(_ids, _parents)
	_file.flush()
	if _file.get_error() != OK and (error.is_empty() or inline_limit_exceeded):
		inline_limit_exceeded = false
		error = "XML body write failed"
	var length := _file.get_position()
	_file.close()
	if not error.is_empty():
		DirAccess.remove_absolute(body)
		return ERR_FILE_CANT_WRITE if inline_limit_exceeded else ERR_PARSE_ERROR
	_values.finish()
	var place := {
		"format": "xml", "version": 0, "class_count_hint": 0, "instance_count_hint": _total,
		"classes": {}, "metadata": {},
		"warnings": _values.warnings, "converter_backend": "builtin_xml_v2",
		"xml_root": _root_fields, "xml_metadata": _metadata,
	}
	if not _values.migrations.is_empty():
		place["property_migrations"] = _values.migrations
	if not _values.duplicate_refs.is_empty():
		place["metadata"]["remapped_duplicate_referents"] = _values.duplicate_refs
	var input := FileAccess.open(body, FileAccess.READ)
	_file = FileAccess.open(stage, FileAccess.WRITE)
	if input == null or _file == null:
		error = "cannot assemble XML conversion"
	else:
		_write_header(place)
		_fits_output(_file.get_position() + length)
		while error.is_empty() and input.get_position() < length:
			var amount := mini(256 * 1024, length - input.get_position())
			var data := input.get_buffer(amount)
			if data.size() != amount or not _file.store_buffer(data):
				error = "could not assemble XML rows"
		_file.flush()
		if _file.get_error() != OK:
			inline_limit_exceeded = false
			error = "cannot flush converted XML"
	if input != null:
		input.close()
	if _file != null:
		_file.close()
	DirAccess.remove_absolute(body)
	if error.is_empty():
		if DirAccess.rename_absolute(stage, target) == OK:
			return OK
		error = "cannot activate converted XML"
	if FileAccess.file_exists(stage):
		DirAccess.remove_absolute(stage)
	return ERR_FILE_CANT_WRITE
