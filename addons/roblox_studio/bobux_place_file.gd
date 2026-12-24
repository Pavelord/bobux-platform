extends RefCounted

const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")
const EXTENSION := ".bobuxplace"

static func write(folder: String, path: String) -> Error:
	if not FileAccess.file_exists(MapJson.readable_path(folder.path_join("map_data.json"))):
		return ERR_FILE_NOT_FOUND
	var files: Array[String] = []
	_collect_files(folder, "", files)
	if "map_data.json" not in files:
		files.append("map_data.json")
	if "meta.json" not in files and FileAccess.file_exists(MapJson.readable_path(folder.path_join("meta.json"))):
		files.append("meta.json")
	files.sort()
	var staged := path + ".%d.tmp" % Time.get_ticks_usec()
	var archive := ZIPPacker.new()
	var error := archive.open(staged)
	if error != OK:
		return error
	for name in files:
		var source := folder.path_join(name)
		if name in ["map_data.json", "meta.json"]:
			source = MapJson.readable_path(source)
		var file := FileAccess.open(source, FileAccess.READ)
		if file == null:
			error = FileAccess.get_open_error()
			break
		var size := file.get_length()
		var contents := file.get_buffer(size)
		file.close()
		if contents.size() != size:
			error = ERR_FILE_CANT_READ
			break
		if name.to_lower() == "meta.json":
			var meta: Variant = JSON.parse_string(contents.get_string_from_utf8())
			if not meta is Dictionary:
				error = ERR_FILE_CORRUPT
				break
			contents = JSON.stringify(_standalone_meta(meta)).to_utf8_buffer()
		error = archive.start_file(name)
		if error != OK:
			break
		error = archive.write_file(contents)
		var entry_error := archive.close_file()
		if error == OK: error = entry_error
		if error != OK:
			break
	var closed := archive.close()
	if error == OK:
		error = closed
	if error == OK:
		error = MapJson._commit(staged, path)
	if error != OK and FileAccess.file_exists(staged):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
	return error

static func extract(path: String, folder: String) -> Error:
	var archive := ZIPReader.new()
	var error := archive.open(path)
	if error != OK:
		return error
	var entries := archive.get_files()
	var documents: PackedStringArray = []
	for name in entries:
		if name.get_file() == "map_data.json":
			documents.append(name)
	if documents.size() != 1:
		return ERR_FILE_CORRUPT
	var map_entry := documents[0]
	var prefix := map_entry.trim_suffix("map_data.json")
	var saved: Variant = JSON.parse_string(archive.read_file(map_entry).get_string_from_utf8())
	if not saved is Dictionary or not saved.get("blocks") is Array:
		return ERR_FILE_CORRUPT
	var files := {}
	var case_folded := {}
	for entry in entries:
		if not entry.begins_with(prefix) or entry.ends_with("/"):
			continue
		var name := entry.substr(prefix.length())
		if not _valid_name(name) or not _valid_name(entry) or case_folded.has(name.to_lower()):
			return ERR_FILE_CORRUPT
		case_folded[name.to_lower()] = true
		if entry != map_entry:
			files[name] = entry
	var destination := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(destination):
		return ERR_ALREADY_EXISTS
	for name: String in files:
		var target := destination.path_join(name)
		error = DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if error != OK:
			return error
		if name.to_lower() == "meta.json":
			var meta: Variant = JSON.parse_string(archive.read_file(files[name]).get_string_from_utf8())
			if not meta is Dictionary: return ERR_FILE_CORRUPT
			var result := MapJson.write_document(destination.path_join("meta.json"), _standalone_meta(meta))
			if not result.get("ok", false):
				return ERR_FILE_CANT_WRITE
			continue
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			return FileAccess.get_open_error()
		var buffer := archive.read_file(files[name])
		var written := file.store_buffer(buffer)
		file.flush()
		error = file.get_error() if written and file.get_length() == buffer.size() else ERR_FILE_CANT_WRITE
		file.close()
		if error != OK:
			return error
	error = DirAccess.make_dir_recursive_absolute(destination)
	if error != OK:
		return error
	return OK if MapJson.write_document(destination.path_join("map_data.json"), saved).get("ok", false) else ERR_FILE_CANT_WRITE

# A portable copy is not authority to update an existing cloud map. Apply
# on both boundaries so old files and interrupted uploads cannot relink.
static func _standalone_meta(meta: Dictionary) -> Dictionary:
	for key in ["cloud_map_id", "cloud_version_id", "cloud_owner_id", "map_id", "owner_id",
			"pending_cloud_map_id", "pending_cloud_version_id", "pending_cloud_owner_id",
			"published_at", "publish_state"]:
		meta.erase(key)
	meta["is_published"] = false
	meta["publish_pending"] = false
	meta["draft_unsaved"] = false
	return meta

static func _collect_files(folder: String, prefix: String, files: Array[String]) -> void:
	var directory := DirAccess.open(folder.path_join(prefix))
	if directory == null:
		return
	for name in directory.get_files():
		# A user may export into the map's own folder repeatedly. Archive
		# only the scene, not a nested copy of every previous export.
		var lower := name.to_lower()
		if name.begins_with(".") or directory.is_link(name) or lower.ends_with(EXTENSION): continue
		if lower.ends_with(MapJson.PREVIOUS_SUFFIX) or lower.ends_with(".tmp") or lower.ends_with(".download"): continue
		files.append(prefix.path_join(name))
	for subfolder in directory.get_directories():
		if not subfolder.begins_with(".") and not directory.is_link(subfolder):
			_collect_files(folder, prefix.path_join(subfolder), files)

static func _valid_name(name: String) -> bool:
	if name.to_lower().ends_with(MapJson.PREVIOUS_SUFFIX): return false
	if name.is_empty() or name.contains("\\") or name.contains(":") or name.to_utf8_buffer().has(0):
		return false
	for component in name.split("/"):
		if component.is_empty() or component in [".", ".."] or component.ends_with(".") or component.ends_with(" "):
			return false
	return true
