extends Resource
## Keep the validated file open while Studio reads one instance at a time.

const CLASS_FIELD := 0
const OFFSET_FIELD := 1
const NAME_FIELD := 2
const INT64_MARKER := "__bobux_int64"
const ExactIntegers := preload("res://addons/roblox_runtime/bobux_json_integers.gd")
const BlobPool := preload("res://addons/rbxl_importer_v2/studio_blob_pool.gd")
const RowBuffer := preload("res://addons/rbxl_importer_v2/studio_row_buffer.gd")

var file: FileAccess
var blob_pool: BlobPool
var row_buffer: RowBuffer
var defaults: Dictionary = {}
var non_finite_count := 0
var temporary_path := ""
var _read_access := Mutex.new()


func read_properties(record: Array) -> Dictionary:
	return read_record(int(record[OFFSET_FIELD]))


func read_record(offset: int) -> Dictionary:
	if offset < 0:
		return {}
	_read_access.lock()
	var line: String
	if row_buffer != null:
		line = row_buffer.read_record(file, offset)
	else:
		file.seek(offset)
		line = file.get_line()
	_read_access.unlock()
	if row_buffer != null and line.is_empty():
		return {}
	var row: Variant = parse_json(line)
	if row is Array and row.size() == 5 and row[0] in ["instance_blobs", "instance_full_blobs"]:
		if blob_pool == null or not blob_pool.expand(row, false):
			return {}
	if not row is Array or row.size() != 4 or not row[3] is Dictionary:
		return {}
	return properties_from_row(row, defaults)


## Godot's JSON numbers cannot represent all 64-bit IDs and IntValues. The
## converter wraps only out-of-range integers, so ordinary rows take no walk.
static func parse_json(text: String) -> Variant:
	var parsed: Variant = JSON.parse_string(text)
	return restore_int64(parsed) if INT64_MARKER in text else parsed


static func restore_int64(value: Variant) -> Variant:
	if value is Dictionary:
		if value.size() == 1 and value.get(INT64_MARKER) is String:
			var decimal: String = value[INT64_MARKER]
			# Unsigned capability masks can exceed INT64_MAX. Keep the marker
			# rather than silently clamping, wrapping, or rounding their bits.
			var number := ExactIntegers.parse_signed(decimal)
			if str(number) == decimal and (number > ExactIntegers.MAX_EXACT or number < -ExactIntegers.MAX_EXACT):
				return number
			return value
		for key in value:
			var item: Variant = value[key]
			if item is Dictionary or item is Array:
				value[key] = restore_int64(item)
	elif value is Array:
		for index in range(value.size()):
			var item: Variant = value[index]
			if item is Dictionary or item is Array:
				value[index] = restore_int64(item)
	return value


static func properties_from_row(row: Array, class_defaults: Dictionary) -> Dictionary:
	var properties: Dictionary = row[3]
	if row[0] == "instance":
		properties = (class_defaults[row[2]] as Dictionary).duplicate(false)
		properties.merge(row[3], true)
	return properties


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	if file != null:
		file.close()
	if not temporary_path.is_empty():
		DirAccess.remove_absolute(temporary_path)
