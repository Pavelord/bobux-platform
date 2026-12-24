@tool
extends Resource
## A temporary, seekable stream of native Variant records.

var _path := ""
var _file: FileAccess
var _end := 0
var _access := Mutex.new()


func open_new(folder: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	_remove_inactive_records(folder)
	_path = folder.path_join("%d-%d-%d.bin" % [OS.get_process_id(), Time.get_ticks_usec(), get_instance_id()])
	_file = FileAccess.open(_path, FileAccess.WRITE_READ)
	return _file != null


static func _remove_inactive_records(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "bin":
			continue
		var parts := file.get_basename().split("-", true, 2)
		if parts.size() != 3 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2].is_valid_int():
			continue
		var process_id := int(parts[0])
		if process_id > 0 and process_id != OS.get_process_id() and not OS.is_process_running(process_id):
			DirAccess.remove_absolute(folder.path_join(file))


func append(record: Dictionary) -> int:
	_access.lock()
	if _file.get_position() != _end:
		_file.seek(_end)
	var offset := _end
	var ok := _file.store_var(record)
	if ok:
		_end = _file.get_position()
	_access.unlock()
	return offset if ok else -1


func finish() -> bool:
	_file.flush()
	return _file.get_error() == OK


func byte_count() -> int:
	return _end


func read_record(offset: int) -> Variant:
	if offset < 0 or offset >= _end:
		return null
	_access.lock()
	_file.seek(offset)
	var value: Variant = _file.get_var()
	_access.unlock()
	return value


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	if _file != null:
		_file.close()
	if not _path.is_empty() and FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
