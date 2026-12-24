@tool
extends RefCounted

## In-process binary RBXL v2 converter. Only FileAccess, PackedByteArray and
## JSON; no subprocess, credentials, network access, object deserialization or
## script execution. See https://dom.rojo.space/binary.html (version 0).
const Chunk := preload("res://addons/rbxl_importer_v2/native/chunk.gd")
const Properties := preload("res://addons/rbxl_importer_v2/native/properties.gd")
const Attributes := preload("res://addons/rbxl_importer_v2/native/attributes.gd")
const Writer := preload("res://addons/rbxl_importer_v2/native/writer.gd")
const MAX_INSTANCES := 200000
const MAX_MOBILE_INSTANCES := 32000
const MAX_CHUNKS := 65536
const MAX_CLASSES := 8192
const MIB := 1024 * 1024
const ALIASES := {
	"Decal": {"Texture": "TextureContent", "NormalMap": "NormalMapContent", "MetalnessMap": "MetalnessMapContent", "RoughnessMap": "RoughnessMapContent"},
	"Texture": {"Texture": "TextureContent", "NormalMap": "NormalMapContent", "MetalnessMap": "MetalnessMapContent", "RoughnessMap": "RoughnessMapContent"},
	"ShirtGraphic": {"Graphic": "TextureContent"},
	"ImageLabel": {"Image": "ImageContent"},
	"ImageButton": {"Image": "ImageContent"},
	"Sound": {"SoundId": "AudioContent"},
	"FileMesh": {"MeshId": "MeshContent", "TextureId": "TextureContent"},
	"Flag": {"TextureId": "TextureContent"},
	"PartOperation": {"AssetId": "Content"},
	"UnionOperation": {"AssetId": "Content"},
	"NegateOperation": {"AssetId": "Content"},
	"VideoFrame": {"Video": "VideoContent"},
}
const FONT_FAMILIES := [
	"LegacyArial", "Arimo", "Arimo", "SourceSansPro", "SourceSansPro",
	"SourceSansPro", "SourceSansPro", "AccanthisADFStd", "Guru",
	"ComicNeueAngular", "Inconsolata", "HighwayGothic", "Zekton",
	"PressStart2P", "Balthazar", "RomanAntique", "SourceSansPro",
	"Montserrat", "Montserrat", "Montserrat", "Montserrat", "AmaticSC",
	"Bangers", "Creepster", "DenkOne", "Fondamento", "FredokaOne",
	"GrenzeGotisch", "IndieFlower", "JosefinSans", "Jura", "Kalam",
	"LuckiestGuy", "Merriweather", "Michroma", "Nunito", "Oswald",
	"PatrickHand", "PermanentMarker", "Roboto", "RobotoCondensed",
	"RobotoMono", "Sarpanch", "SpecialElite", "TitilliumWeb", "Ubuntu",
	"BuilderSans", "BuilderSans", "BuilderSans", "BuilderSans", "Arimo", "Arimo",
]
const FONT_WEIGHTS := {2: 700, 4: 700, 5: 300, 16: 600, 18: 500, 19: 700, 20: 900, 47: 500, 48: 700, 49: 800, 51: 700}
const MATERIALS := [
	"Grass", "Slate", "Concrete", "Brick", "Sand", "WoodPlanks", "Rock",
	"Glacier", "Snow", "Sandstone", "Mud", "Basalt", "Ground", "CrackedLava",
	"Asphalt", "Cobblestone", "Ice", "LeafyGrass", "Salt", "Limestone", "Pavement",
]

var last_error := ""
var inline_limit_exceeded := false
var _inline_limit := Writer.MAX_OUTPUT
var _mobile := OS.has_feature("mobile")
var _classes := {}
var _columns := {}
var _extras := {}
var _refs := {}
var _shared := []
var _repaired_names := {}
var _child_ids := []
var _parent_ids := []
var _warnings := []
var _metadata := {}
var _extra_chunks := []
var _migrations := {}
var _expected := 0
var _non_finite := 0
var _cells := 0
var _saw_parents := false
var _saw_end := false
var _last_stage := 0

static func _magic(header: PackedByteArray) -> bool:
	return header.size() >= 14 and header.slice(0, 14).hex_encode() == "3c726f626c6f782189ff0d0a1a0a"

## Check actual bytes, never the filename. An XML file can use .rbxl too.
## A recognized but broken binary goes through the local error path; failure
## here must never silently escalate an attempted local parse to an upload.
static func supports(path: String, mobile: bool = OS.has_feature("mobile")) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var header := file.get_buffer(32)
	if not _magic(header):
		return false
	if header.size() < 32:
		return true
	return header.decode_u16(14) == 0 and _limit_error(header, file.get_length(), mobile).is_empty()

static func _limit_error(header: PackedByteArray, bytes: int, mobile: bool) -> String:
	var file_limit := 32 if mobile else 128
	var item_limit := MAX_MOBILE_INSTANCES if mobile else MAX_INSTANCES
	var classes := header.decode_u32(16)
	var items := header.decode_u32(20)
	if bytes > file_limit * MIB:
		return "Binary RBXL is too large for local import (%d bytes; limit: %d MiB)." % [bytes, file_limit]
	if classes > MAX_CLASSES:
		return "Too many binary RBXL classes for local import (%d; limit: %d)." % [classes, MAX_CLASSES]
	if items > item_limit:
		return "Too many binary RBXL instances for local import (%d; limit: %d)." % [items, item_limit]
	return ""

func _fail(reason: String) -> void:
	if last_error.is_empty():
		last_error = reason

func _warn(message: String) -> void:
	if _warnings.size() < 64:
		_warnings.append(message)
	elif _warnings.size() == 64:
		_warnings.append("Further conversion warnings omitted.")

## Instances are single-use: don't retain previous columns after success/failure.
func convert_file(source: String, output: String, rows: bool = true, progress: String = "", prefetch_requested: bool = false, blob_rows: bool = false) -> Error:
	inline_limit_exceeded = false
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		last_error = "cannot read RBXL input (%d)" % FileAccess.get_open_error()
		return ERR_FILE_CANT_READ
	var header := file.get_buffer(32)
	if header.size() != 32 or not _magic(header):
		last_error = "expected a binary RBXL file (invalid or truncated signature)"
		return ERR_FILE_UNRECOGNIZED
	if header.decode_u16(14) != 0:
		last_error = "unsupported binary RBXL version %d" % header.decode_u16(14)
		return ERR_UNAVAILABLE
	var expected_classes := header.decode_u32(16)
	_expected = header.decode_u32(20)
	last_error = _limit_error(header, file.get_length(), _mobile)
	if not last_error.is_empty():
		return ERR_OUT_OF_MEMORY
	_read_chunks(file, progress)
	_repaired_names.clear()
	file.close()
	if not _saw_end:
		_fail("missing RBXL END chunk")
	if _classes.size() != expected_classes or _refs.size() != _expected or _child_ids.size() != _expected:
		_fail("incomplete RBXL: got %d/%d classes, %d/%d instances and %d parents" % [
			_classes.size(), expected_classes, _refs.size(), _expected, _child_ids.size()])
	if last_error.is_empty():
		_check_tree()
	if not last_error.is_empty():
		return ERR_PARSE_ERROR
	_shared.clear()
	_refs.clear()
	_migrate()
	if _non_finite:
		_warn("Preserved %d non-finite value(s) as typed markers." % _non_finite)
	if prefetch_requested:
		_warn("Local binary conversion used cached assets only. External asset references were retained.")
	var place := {
		"format": "binary", "version": 0, "class_count_hint": expected_classes,
		"instance_count_hint": _expected, "metadata": _metadata, "classes": _classes,
		"warnings": _warnings, "converter_backend": "builtin_binary_v2",
	}
	if not _migrations.is_empty():
		place["property_migrations"] = _migrations
	if not _extra_chunks.is_empty():
		place["extra_chunks"] = _extra_chunks
	var writer := Writer.new()
	writer._inline_limit = _inline_limit
	if rows and blob_rows:
		writer._pool = Writer.BlobPool.new()
	var result := writer.write(output, rows, progress, place, _columns, _extras, _child_ids, _parent_ids)
	last_error = writer.error
	inline_limit_exceeded = writer.inline_limit_exceeded
	return result

func _read_chunks(file: FileAccess, progress: String) -> void:
	var total := 0
	var chunks := 0
	var length := file.get_length()
	var chunk_limit := (12 if _mobile else 32) * MIB
	var total_limit := (48 if _mobile else 192) * MIB
	while file.get_position() < length and last_error.is_empty():
		var header := file.get_buffer(16)
		if header.size() < 16:
			_fail("truncated RBXL chunk header")
			return
		var tag := header.slice(0, 4)
		var kind := "END" if tag.decode_u32(0) == 0x00444e45 else tag.get_string_from_ascii()
		var packed := header.decode_u32(4)
		var size := header.decode_u32(8)
		var required := packed if packed else size
		chunks += 1
		total += size
		if chunks > MAX_CHUNKS or total > total_limit or size > chunk_limit or required > chunk_limit:
			_fail("%s exceeds local binary decoding limits (%d bytes expanded)" % [kind, size])
			return
		if required > length - file.get_position():
			_fail("truncated %s chunk (%d bytes needed)" % [kind, required])
			return
		var raw := file.get_buffer(required)
		if raw.size() != required:
			_fail("could not read %s chunk" % kind)
			return
		if packed:
			if size == 0:
				_fail("invalid compressed %s chunk length" % kind)
				return
			if raw.size() >= 4 and raw.decode_u32(0) == 0xfd2fb528:
				raw = raw.decompress(size, FileAccess.COMPRESSION_ZSTD)
			else:
				raw = Chunk.lz4(raw, size)
			if raw.size() != size:
				_fail("cannot decompress %s chunk (expected %d bytes)" % [kind, size])
				return
		if kind == "END":
			if raw != "</roblox>".to_ascii_buffer() or file.get_position() != length:
				_fail("invalid END chunk or trailing data")
			_saw_end = true
			return
		var cursor := Properties.new(raw)
		match kind:
			"META":
				for _i in cursor.count(8):
					var key := cursor.text()
					var value := cursor.text()
					if _metadata.has(key):
						cursor.fail("duplicate metadata key")
					_metadata[key] = value
					if not cursor.error.is_empty():
						break
			"SSTR":
				if cursor.u32() != 0:
					cursor.fail("unsupported shared string version")
				for _i in cursor.count(20, MAX_INSTANCES):
					cursor.take(16)
					_shared.append(Chunk.string_value(cursor.blob()))
					if not cursor.error.is_empty():
						break
			"INST":
				_instances(cursor)
			"PROP":
				_property(cursor)
			"PRNT":
				if _saw_parents or cursor.u8() != 0:
					cursor.fail("duplicate or unsupported parent chunk")
				_saw_parents = true
				var n := cursor.count(8, _expected)
				_child_ids = cursor.integers(n, true, true)
				_parent_ids = cursor.integers(n, true, true)
			_:
				_extra_chunks.append({"tag_hex": tag.hex_encode(), "data": Chunk.binary(raw)})
				_warn("Unknown chunk %s preserved as bytes." % tag.hex_encode())
				cursor.take(size)
		if not cursor.error.is_empty():
			_fail("%s chunk %d: %s" % [kind, chunks, cursor.error])
		elif cursor.pos != size:
			_fail("%s chunk %d: %d unconsumed bytes" % [kind, chunks, size - cursor.pos])
		_non_finite += cursor.non_finite
		if not progress.is_empty() and Time.get_ticks_msec() >= _last_stage:
			Writer.post_progress(progress, "Reading binary place", file.get_position(), length)
			_last_stage = Time.get_ticks_msec() + 250

func _instances(cursor: Properties) -> void:
	var key := str(cursor.u32())
	var kind := cursor.text()
	var service := cursor.u8() != 0
	var n := cursor.count(5 if service else 4, _expected)
	if _classes.has(key) or kind.is_empty() or _refs.size() + n > _expected:
		cursor.fail("invalid or duplicate class %s" % key)
		return
	var refs := cursor.integers(n, true, true)
	for ref_id in refs:
		if ref_id == -1 or _refs.has(ref_id):
			cursor.fail("reserved or duplicate instance ID %s" % ref_id)
			return
		_refs[ref_id] = true
	var schema := {"class_name": kind, "is_service": service, "referents": refs}
	if service:
		var flags := []
		for _i in n:
			flags.append(cursor.u8())
		schema["service_flags"] = flags
	_classes[key] = schema
	_columns[key] = {}

func _property(cursor: Properties) -> void:
	var key := str(cursor.u32())
	var prop := cursor.text()
	var kind := cursor.u8()
	if not _classes.has(key) or prop.is_empty() or _columns[key].has(prop):
		cursor.fail("invalid or repeated PROP %s.%s" % [key, prop])
		return
	var refs: Array = _classes[key].referents
	var n := refs.size()
	_cells += n
	if _cells > (4000000 if _mobile else 20000000):
		cursor.fail("too many property values for local decoding")
		return
	var values := cursor.read_values(kind, n, _shared)
	if not cursor.error.is_empty() or values.size() != n:
		_fail("PROP %s.%s (0x%02X): %s" % [_classes[key]["class_name"], prop, kind, cursor.error])
		return
	var cols: Dictionary = _columns[key]
	if prop in ["Tags", "Name", "Source", "AttributesSerialize", "MaterialColors"]:
		_special(prop, refs, values, cols)
	_set_column(cols, prop, values)

static func _set_column(cols: Dictionary, key: String, values: Array) -> void:
	if not values.is_empty() and typeof(values[0]) in [TYPE_BOOL, TYPE_INT, TYPE_STRING] and values.count(values[0]) == values.size():
		cols[key] = values[0]
	else:
		cols[key] = values

static func _bytes(value: Variant) -> PackedByteArray:
	if value is String:
		return value.to_utf8_buffer()
	if value is Dictionary and value.has("__bobux_binary_base64"):
		return Marshalls.base64_to_raw(value["__bobux_binary_base64"])
	return PackedByteArray()

func _special(prop: String, refs: Array, values: Array, cols: Dictionary) -> void:
	var decoded := []
	for i in values.size():
		var value: Variant = values[i]
		match prop:
			"Name", "Source":
				# Source may also be a referent (e.g. CustomEventReceiver).
				if value is Dictionary and value.has("__bobux_binary_base64"):
					var ref_id: int = refs[i]
					if not _extras.has(ref_id):
						_extras[ref_id] = {}
					_extras[ref_id][prop + "Serialize"] = value
					# Never turn binary bytecode into executable script text.
					if prop == "Source":
						values[i] = ""
					else:
						# Identical shared strings can occur on many siblings.
						var encoded: String = value["__bobux_binary_base64"]
						if not _repaired_names.has(encoded):
							_repaired_names[encoded] = Chunk.display_name(_bytes(value))
						values[i] = _repaired_names[encoded]
					_warn("Non-text %s on %d retained as %sSerialize." % [prop, ref_id, prop])
			"Tags":
				if value is String:
					values[i] = [] if value.is_empty() else [value]
				else:
					var raw := _bytes(value)
					var tags := []
					var start := 0
					while start < raw.size():
						var stop := raw.find(0, start)
						if stop == -1:
							stop = raw.size()
						if stop > start:
							var tag: Variant = Chunk.string_value(raw.slice(start, stop))
							if not tag is String:
								_fail("invalid UTF-8 tag on %d" % refs[i])
								return
							tags.append(tag)
						start = stop + 1
					values[i] = tags
			"AttributesSerialize":
				var bytes := _bytes(value)
				if bytes.is_empty():
					decoded.append({})
				else:
					var attrs := Attributes.new(bytes)
					decoded.append(attrs.read_attributes())
					_non_finite += attrs.non_finite
					if not attrs.error.is_empty():
						_warn("AttributesSerialize ref=%d preserved but not decoded: %s" % [refs[i], attrs.error])
			"MaterialColors":
				decoded.append(value)
				var colors := _bytes(value)
				if colors.size() == 69:
					var colors_by_name := {}
					for j in MATERIALS.size():
						var p := 6 + j * 3
						colors_by_name[MATERIALS[j]] = [colors[p], colors[p + 1], colors[p + 2]]
					values[i] = colors_by_name
				else:
					_warn("Invalid MaterialColors length (%d bytes), original retained." % colors.size())
	if prop == "AttributesSerialize" and not cols.has("Attributes"):
		cols["Attributes"] = decoded
	elif prop == "MaterialColors" and not cols.has("MaterialColorsSerialize"):
		_set_column(cols, "MaterialColorsSerialize", decoded)

func _check_tree() -> void:
	var parents := {}
	for i in _child_ids.size():
		var child: int = _child_ids[i]
		var parent: int = _parent_ids[i]
		if not _refs.has(child) or parents.has(child) or (parent != -1 and not _refs.has(parent)):
			_fail("invalid parent relationship %d -> %d" % [child, parent])
			return
		parents[child] = parent
	# Linear cycle check: visit every link once, never recurse into map data.
	var visited := {}
	for start in parents:
		var current: int = start
		while current != -1 and not visited.has(current):
			visited[current] = start
			current = parents[current]
		if current != -1 and visited[current] == start:
			_fail("RBXL hierarchy cycle at instance %d" % current)
			return

func _migrate() -> void:
	for key in _classes:
		var kind: String = _classes[key]["class_name"]
		var n: int = _classes[key].referents.size()
		var cols: Dictionary = _columns[key]
		var aliases: Dictionary = ALIASES.get(kind, {})
		for old in aliases:
			var new_name: String = aliases[old]
			if cols.has(old) and not cols.has(new_name):
				cols[new_name] = cols[old]
				_migrations[kind + "." + old + "->" + new_name] = n
			elif old in ["Image", "SoundId"] and not cols.has(old) and cols.has(new_name):
				var count := 0
				for i in n:
					var source: Variant = cols[new_name]
					var uri: Variant = source[i] if source is Array else source
					if uri is String and not uri.is_empty():
						var ref_id: int = _classes[key].referents[i]
						if not _extras.has(ref_id):
							_extras[ref_id] = {}
						_extras[ref_id][old] = uri
						count += 1
				if count:
					_migrations[kind + "." + new_name + "->" + old] = count
		if kind in ["TextLabel", "TextButton", "TextBox"] and cols.has("Font") and not cols.has("FontFace"):
			var count := 0
			for i in n:
				var source: Variant = cols["Font"]
				var font: Variant = source[i] if source is Array else source
				if font is int and font >= 0 and font < FONT_FAMILIES.size():
					var ref_id: int = _classes[key].referents[i]
					if not _extras.has(ref_id):
						_extras[ref_id] = {}
					_extras[ref_id]["FontFace"] = {
						"family": "rbxasset://fonts/families/%s.json" % FONT_FAMILIES[font],
						"weight": FONT_WEIGHTS.get(font, 400), "style": int(font == 6), "cachedFaceId": "",
					}
					count += 1
			if count:
				_migrations[kind + ".Font->FontFace"] = count
		if kind in ["ScreenGui", "GuiMain"] and cols.has("IgnoreGuiInset") and not cols.has("ScreenInsets"):
			var insets := []
			for i in n:
				var source: Variant = cols["IgnoreGuiInset"]
				var ignored: Variant = source[i] if source is Array else source
				insets.append(1 if ignored else 2)
			_set_column(cols, "ScreenInsets", insets)
			_migrations[kind + ".IgnoreGuiInset->ScreenInsets"] = n
