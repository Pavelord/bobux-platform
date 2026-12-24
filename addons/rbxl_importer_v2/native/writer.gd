@tool
extends RefCounted

## Class columns are transposed into rows one instance at a time. Constant
## scalar columns become v2 defaults. Never share mutable containers across rows.
const MAX_OUTPUT := 384 * 1024 * 1024
const BlobPool := preload("res://addons/rbxl_importer_v2/native/blob_pool.gd")

var _file: FileAccess
var _pool: BlobPool
var _controls := RegEx.create_from_string(r"[\x01-\x1f]")
var _rows := true
var _first := true
var _default_classes := {}
var _progress_path := ""
var _next_update := 0
var _written := 0
var _total := 0
var error := ""
## Only the v1 JSONL byte limit can authorize retrying with shared blobs.
## Tests may lower the budget, but a caller can never increase MAX_OUTPUT.
var inline_limit_exceeded := false
var _inline_limit := MAX_OUTPUT

## The UI polls this file while the worker is writing. Publish whole JSON
## documents only, and tolerate a temporary Windows reader holding the file.
static func post_progress(path: String, stage: String, done: int, total: int) -> void:
	var temp := path + ".tmp." + str(OS.get_thread_caller_id())
	if FileAccess.file_exists(temp):
		return
	var sink := FileAccess.open(temp, FileAccess.WRITE)
	if sink == null:
		return
	var written := sink.store_string(JSON.stringify([stage, done, total]))
	sink.close()
	if not written or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)

func write(target: String, rows: bool, progress: String, place: Dictionary, columns: Dictionary,
		extras: Dictionary, child_ids: Array, parent_ids: Array) -> Error:
	inline_limit_exceeded = false
	var token := "%d_%d_%d" % [OS.get_process_id(), OS.get_thread_caller_id(), Time.get_ticks_usec()]
	var stage := target + ".partial." + token
	if FileAccess.file_exists(stage):
		error = "intermediate file already exists"
		return ERR_ALREADY_EXISTS
	_file = FileAccess.open(stage, FileAccess.WRITE)
	if _file == null:
		error = "cannot create intermediate file"
		return ERR_FILE_CANT_WRITE
	_rows = rows
	_progress_path = progress
	_total = child_ids.size()
	_write_header(place)
	for key in place.classes:
		if not error.is_empty():
			break
		var schema: Dictionary = place.classes[key]
		_write_class(schema["class_name"], schema.referents, columns[key], extras)
		columns.erase(key)
	if error.is_empty():
		_write_edges(child_ids, parent_ids)
	_file.flush()
	if _file.get_error() != OK and (error.is_empty() or inline_limit_exceeded):
		inline_limit_exceeded = false
		error = "could not flush intermediate data"
	_file.close()
	if error.is_empty():
		var rename_error := DirAccess.rename_absolute(stage, target)
		if rename_error == OK:
			return OK
		error = "cannot activate converted place (error %d)" % rename_error
	DirAccess.remove_absolute(stage)
	return ERR_FILE_CANT_WRITE

func _fits_output(total_bytes: int) -> bool:
	if not error.is_empty():
		return false
	var inline_rows := _rows and _pool == null
	var limit := clampi(_inline_limit, 1, MAX_OUTPUT) if inline_rows else MAX_OUTPUT
	if total_bytes <= limit:
		return true
	inline_limit_exceeded = inline_rows
	error = "converted place exceeds v2 limit (%d bytes)" % limit
	return false

func _put(s: String) -> void:
	if not error.is_empty():
		return
	# Only the decoder can construct this JSON object. Quoted user strings
	# contain escaped quotes and are never interpreted as numeric tokens.
	var line := s.replace('{"__bobux_negative_zero":[null]}', "-0.0").to_utf8_buffer()
	if _pool != null and line.size() > BlobPool.MAX_LINE_BYTES:
		error = "built-in V2 shared row limit exceeded"
		return
	# Check actual UTF-8 bytes including LF, before writing any of this row.
	if _fits_output(_file.get_position() + line.size()) and not _file.store_buffer(line):
		error = "cannot write intermediate data"

## Godot 4.7 leaves some C0 characters (e.g. U+0001) as literal bytes in
## JSON.stringify. Escape only those still present, not backslash sequences
## typed by the author. Append the JSONL delimiter after escaping the data.
func _json(value: Variant) -> String:
	var encoded := JSON.stringify(value, "", false, true)
	if _controls.search(encoded) != null:
		for code in range(1, 32):
			var character := String.chr(code)
			if character in encoded:
				encoded = encoded.replace(character, "\\u%04x" % code)
	# Godot also emits \v, which its own JSON reader rejects. An even run
	# of backslashes before v is authored text, not an escaped vertical tab.
	var at := encoded.find("\\v")
	if at < 0:
		return encoded
	var parts := PackedStringArray()
	var start := 0
	while at >= 0:
		var before := at - 1
		while before >= 0 and encoded[before] == "\\":
			before -= 1
		if (at - before) % 2 == 1:
			parts.append(encoded.substr(start, at - start))
			parts.append("\\u000b")
			start = at + 2
		at = encoded.find("\\v", at + 2)
	parts.append(encoded.substr(start))
	return "".join(parts)

func _line(value: Variant) -> void:
	_put(_json(value) + "\n")

func _write_header(place: Dictionary) -> void:
	if _pool != null:
		_line({"schema": BlobPool.SCHEMA, "blob_codec": BlobPool.CODEC,
				"place": place, "instance_count": _total, "edge_count": _total})
	elif _rows:
		_line({"schema": "bobux.rbxl_rows.v1", "place": place, "instance_count": _total, "edge_count": _total})
	else:
		_put(_json(place).trim_suffix("}") + ',"instances":{')

func _instance_line(tag: String, ref: String, kind: String, values: Dictionary) -> void:
	if _pool != null:
		var bindings := _pool.collect(values)
		if not _pool.error.is_empty():
			error = _pool.error
			return
		for declaration in _pool.pending:
			_line(declaration)
		_pool.pending.clear()
		if not bindings.is_empty():
			var masked := values.duplicate(false)
			for key in bindings:
				masked[key] = null
			_line([tag + "_blobs", ref, kind, masked, bindings])
			return
	_line([tag, ref, kind, values])

func _write_class(kind: String, refs: Array, columns: Dictionary, extras: Dictionary) -> void:
	if refs.is_empty():
		return
	var use_defaults := _rows and not _default_classes.has(kind)
	var defaults := {}
	var varying := {}
	for prop in columns:
		var col: Variant = columns[prop]
		if col is Array:
			varying[prop] = col
			defaults[prop] = null
		else:
			defaults[prop] = col
	if use_defaults:
		_default_classes[kind] = true
		_line(["defaults", kind, defaults])
	for i in refs.size():
		if not error.is_empty():
			return
		var ref_id: int = refs[i]
		var compact := use_defaults and not extras.has(ref_id)
		var values := {} if compact else defaults.duplicate(false)
		for prop in varying:
			values[prop] = varying[prop][i]
		if extras.has(ref_id):
			var extra: Dictionary = extras[ref_id]
			# Python V2 places an opaque companion immediately before its
			# display field, before any aliases. Preserve this order as well
			# as the bytes without adding null fields to unaffected siblings.
			if extra.has("NameSerialize") or extra.has("SourceSerialize"):
				var ordered := {}
				for prop in values:
					if prop in ["Name", "Source"] and extra.has(prop + "Serialize"):
						var key: String = prop + "Serialize"
						if values.has(key):
							error = "opaque %s collides with existing %s" % [prop, key]
							return
						ordered[key] = extra[key]
					ordered[prop] = values[prop]
				values = ordered
			values.merge(extra, false)
		if _rows:
			_instance_line("instance" if compact else "instance_full", str(ref_id), kind, values)
		else:
			var entry := {"class": kind, "properties": values}
			_put(("" if _first else ",") + '"%d":' % ref_id + _json(entry))
			_first = false
		_written += 1
		if (_written & 511) == 0 and not _progress_path.is_empty() and Time.get_ticks_msec() >= _next_update:
			post_progress(_progress_path, "Writing indexed place", _written, _total)
			_next_update = Time.get_ticks_msec() + 250

func _write_edges(child_ids: Array, parent_ids: Array) -> void:
	if not _rows:
		_put('},"hierarchy":[')
	for i in child_ids.size():
		if not error.is_empty():
			return
		# Both values are checked integers. No user-provided strings here.
		var edge := '{"child":%d,"parent":%d}' % [child_ids[i], parent_ids[i]]
		_put('["edge",' + edge + "]\n" if _rows else ("" if i == 0 else ",") + edge)
	if not _rows:
		_put("]}")
