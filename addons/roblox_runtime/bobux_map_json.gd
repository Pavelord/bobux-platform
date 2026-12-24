extends RefCounted

const PREVIOUS_SUFFIX := ".previous"
const DeferredProperties := preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const ExactIntegers := preload("res://addons/roblox_runtime/bobux_json_integers.gd")
const RECORD_HEADER := "{\t  \t \t  \t  \t\n"
const NATIVE_READER_THRESHOLD := 8 * 1024 * 1024
static var _commit_mutex := Mutex.new()

class PartRecordArchive:
	const Preview = preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
	var store: Preview

	func keep_record(section: StringName, value: Variant) -> Variant:
		if not value is Dictionary:
			return value
		var entry: Dictionary = value
		if entry.has(ExactIntegers.KEY):
			ExactIntegers.decode_record(entry)
		var is_block := section == &"blocks"
		var field := "roblox_properties" if is_block else "properties"
		var properties: Variant = entry.get(field)
		if not properties is Dictionary or (is_block and not entry.has("roblox_ref")):
			return entry
		if not is_block and not bool(properties.get("BobuxDeferredGeometry", false)):
			return entry
		var offset := store.append(properties)
		if offset >= 0:
			var preview := Preview.preview(properties, is_block)
			preview.make_read_only()
			entry[field] = preview
			entry[Preview.STORE_KEY] = store
			entry[Preview.OFFSET_KEY] = offset
		return entry

static func readable_path(path: String) -> String:
	if FileAccess.file_exists(path):
		return path
	return path + PREVIOUS_SUFFIX

static func open_for_read(path: String) -> FileAccess:
	_commit_mutex.lock()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		file = FileAccess.open(path + PREVIOUS_SUFFIX, FileAccess.READ)
	_commit_mutex.unlock()
	return file

static func read_document(path: String, archive_part_properties: bool = false) -> Variant:
	var file := open_for_read(path)
	return read_dictionary(file, archive_part_properties) if file != null else null

static func read_dictionary(file: FileAccess, archive_part_properties: bool = false) -> Variant:
	var large := file.get_length() >= NATIVE_READER_THRESHOLD
	var archive: PartRecordArchive
	if large and archive_part_properties:
		var store := DeferredProperties.new()
		if store.open_new("user://cache/rbxl_properties"):
			archive = PartRecordArchive.new()
			archive.store = store
	var part_record := archive.keep_record if archive != null else Callable()
	var document: Variant
	if large and ClassDB.class_exists(&"BobuxMapReader"):
		document = ClassDB.instantiate(&"BobuxMapReader").read_dictionary(file, part_record)
	else:
		document = _read_portable_document(file, part_record)
	if archive != null and not archive.store.finish():
		return null
	if document is Dictionary:
		# The native and portable readers both return JSON numbers as doubles.
		# Archived records were restored before they were moved out of memory.
		_restore_record_integers(document, ["blocks", "runtime_objects"])
		if document.get("roblox_manifest") is Dictionary:
			_restore_record_integers(document.roblox_manifest, ["instances", "services", "scripts", "gui", "tools", "constraints", "motion"])
	return document

static func _restore_record_integers(document: Dictionary, sections: Array) -> void:
	for key in sections:
		var rows: Variant = document.get(key)
		if rows is Array:
			for row in rows:
				if row is Dictionary and row.has(ExactIntegers.KEY):
					ExactIntegers.decode_record(row)

static func _read_portable_document(file: FileAccess, part_record: Callable) -> Variant:
	# The header is legal JSON whitespace and identifies the layout below.
	# Read just this prefix so a legacy one-line map isn't decoded twice.
	var json := JSON.new()
	if file.get_buffer(RECORD_HEADER.length()).get_string_from_ascii() != RECORD_HEADER:
		file.seek(0)
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
			return json.data
		return null
	var document: Dictionary = {}
	if not _read_fields(file, json, document, part_record) or file.get_position() != file.get_length():
		return null
	return document

static func _read_fields(file: FileAccess, json: JSON, out: Dictionary, part_record: Callable,
		top_level: bool = true, manifest: bool = false) -> bool:
	var first := true
	while file.get_position() < file.get_length():
		var key_line := file.get_line()
		if key_line == "}":
			return true
		if not first and not key_line.begins_with(","):
			return false
		if not key_line.ends_with(":"):
			return false
		var key_record := key_line.substr(0 if first else 1).trim_suffix(":")
		if json.parse(key_record) != OK or not json.data is String:
			return false
		var key: String = json.data
		first = false
		var line := file.get_line()
		if line == "{" and top_level:
			var nested := {}
			if not _read_fields(file, json, nested, part_record, false, key == "roblox_manifest"):
				return false
			out[key] = nested
		elif line == "[":
			var rows := []
			var part_section := StringName(key) if (top_level and key == "blocks") or (manifest and key == "instances") else &""
			if not _read_rows(file, json, rows, part_record, part_section):
				return false
			out[key] = rows
		else:
			if json.parse(line) != OK:
				return false
			out[key] = json.data
	return false

static func _read_rows(file: FileAccess, json: JSON, out: Array, part_record: Callable, part_section: StringName) -> bool:
	while file.get_position() < file.get_length():
		var line := file.get_line()
		if line == "]":
			return true
		if not out.is_empty():
			if not line.begins_with(","):
				return false
			line = line.substr(1)
		if json.parse(line) != OK:
			return false
		out.append(part_record.call(part_section, json.data) if part_record.is_valid() and part_section != &"" else json.data)
	return false

static func write_document(path: String, data: Dictionary) -> Dictionary:
	var staged := "%s.%d.%d.%d.tmp" % [path, OS.get_process_id(), OS.get_thread_caller_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not open the staged map file."}
	var written := file.store_string(RECORD_HEADER) and _write_fields(file, data, 0)
	var byte_count := file.get_position()
	file.flush()
	written = written and file.get_error() == OK
	file.close()
	if not written:
		DirAccess.remove_absolute(staged)
		return {"ok": false, "error": "Could not write the complete map file."}
	_commit_mutex.lock()
	var error := _commit(staged, path)
	_commit_mutex.unlock()
	if error != OK:
		DirAccess.remove_absolute(staged)
		return {"ok": false, "error": "Could not replace the map file: " + error_string(error)}
	return {"ok": true, "bytes": byte_count}

static func _commit(staged: String, path: String) -> Error:
	var previous := path + PREVIOUS_SUFFIX
	var had_current := FileAccess.file_exists(path)
	if had_current:
		# On Windows Godot can remove the destination before attempting rename.
		# Keep the last complete document recoverable until promotion succeeds.
		var backup_error := DirAccess.rename_absolute(path, previous)
		if backup_error != OK:
			return backup_error
	var error := DirAccess.rename_absolute(staged, path)
	if error != OK:
		if had_current:
			DirAccess.rename_absolute(previous, path)
		return error
	if FileAccess.file_exists(previous):
		DirAccess.remove_absolute(previous)
	return OK

static func _write_fields(file: FileAccess, data: Dictionary, depth: int) -> bool:
	# Geometry and the manifest arrays are independent JSON records. Keep
	# their boundaries on disk so the reader never copies the whole payload.
	var keys := data.keys()
	keys.sort()
	for index in keys.size():
		var key: Variant = keys[index]
		var prefix := ("," if index > 0 else "") + JSON.stringify(str(key)) + ":"
		if not file.store_line(prefix):
			return false
		var value: Variant = data[key]
		if value is Dictionary and depth == 0:
			if not file.store_line("{") or not _write_fields(file, value, depth + 1):
				return false
		elif value is Array:
			if not _write_rows(file, value):
				return false
		elif not file.store_line(JSON.stringify(value, "", true, true)):
			return false
	return file.store_line("}")

static func _write_rows(file: FileAccess, rows: Array) -> bool:
	if not file.store_line("["):
		return false
	for index in rows.size():
		var entry: Variant = rows[index]
		if entry is Dictionary and entry.get(DeferredProperties.STORE_KEY) is Resource:
			entry = DeferredProperties.expand_for_save(entry)
			if entry.is_empty():
				return false
		if entry is Dictionary and (entry.has("properties") or entry.has("roblox_properties")):
			entry = ExactIntegers.encode_record(entry)
		if (index > 0 and not file.store_8(44)) or not file.store_line(JSON.stringify(entry, "", true, true)):
			return false
	return file.store_line("]")
