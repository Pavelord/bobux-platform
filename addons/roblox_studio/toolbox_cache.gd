extends RefCounted

# A user's cache can be a junction to a disconnected drive. Never remove the
# directory or redirect their link. Read both stores, prefer the original one.
const PRIMARY := "user://toolbox_cache"
const LOCAL := "user://toolbox_cache_local"
const ROOTS := [PRIMARY, LOCAL]


static func verified_path(relative: String, checksum: String) -> String:
	for root in ROOTS:
		var path: String = root.path_join(relative)
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == checksum:
			return path
	return ""


static func store_verified(relative: String, bytes: PackedByteArray, checksum: String) -> String:
	for root in ROOTS:
		var path: String = root.path_join(relative)
		if write_file(path, bytes, checksum) == OK:
			return path
	return ""


# make_dir_recursive_absolute logs a red engine error on each failed nested
# directory. Walk the short user:// path explicitly so offline links can be
# skipped without flooding the debugger when a page requests 24 thumbnails.
static func _ensure_folder(folder: String) -> Error:
	if not folder.begins_with("user://") or ".." in folder.split("/"):
		return ERR_INVALID_PARAMETER
	var current := "user://"
	for segment in folder.trim_prefix("user://").split("/", false):
		current = current.path_join(segment)
		if not DirAccess.dir_exists_absolute(current):
			var created := DirAccess.make_dir_absolute(current)
			if created != OK and not DirAccess.dir_exists_absolute(current):
				return created
		if DirAccess.open(current) == null:
			return ERR_CANT_OPEN
	return OK


# Never truncate a previously good file on open, short write or disk-full.
# Each replacement stays on the same volume, even through a Windows junction.
static func write_file(path: String, bytes: PackedByteArray, checksum: String = "") -> Error:
	var created := _ensure_folder(path.get_base_dir())
	if created != OK:
		return created
	if DirAccess.dir_exists_absolute(path):
		return ERR_FILE_CANT_WRITE
	var tmp := "%s.%d.%d.part" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var wrote := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if not wrote or error != OK or (not checksum.is_empty() and FileAccess.get_sha256(tmp) != checksum):
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CANT_WRITE
	error = DirAccess.rename_absolute(tmp, path)
	if error != OK:
		DirAccess.remove_absolute(tmp)
	return error


static func valid_hash(value: String) -> bool:
	if value.length() != 64:
		return false
	for c in value:
		if c not in "0123456789abcdef":
			return false
	return true


static func safe_relative(value: String) -> bool:
	if value.is_absolute_path() or ":" in value or "\\" in value:
		return false
	if value.get_extension().to_lower() not in ["glb", "ogg", "png"]:
		return false
	for part in value.split("/"):
		if part in ["", ".", ".."] or part.ends_with(" ") or part.ends_with("."):
			return false
	return true
