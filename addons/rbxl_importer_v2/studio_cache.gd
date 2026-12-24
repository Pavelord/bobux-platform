@tool
extends RefCounted

## Studio V2 must not depend on a removable/offloaded cache being mounted.
## Probe a new file, not just dir_exists: a stale junction or read-only directory
## can appear to exist yet refuse the converter's first write. Never change a
## user's existing symlink/junction or delete any cache contents to fix this.
const PRIMARY := "user://rbxl_import_cache_v2"
const LOCAL := "user://rbxl_local_v2/imports"
const ASSETS := "user://rbxl_assets"
const LOCAL_ASSETS := "user://rbxl_local_v2/assets"
const ASSET_DIRS := [ASSETS, LOCAL_ASSETS]

static func intermediate() -> String:
	return _writable(PRIMARY, LOCAL)

static func assets() -> String:
	return _writable(ASSETS, LOCAL_ASSETS)

static func _ensure_cache_dir(root: String) -> bool:
	# Use quiet per-component creation, never repair links or remove a
	# conflicting file. make_dir_recursive logs engine errors in these cases.
	var dir := DirAccess.open("user://")
	if dir == null:
		return false
	for component in root.trim_prefix("user://").split("/", false):
		if not dir.dir_exists(component):
			if dir.file_exists(component) or dir.is_link(component):
				return false
			if dir.make_dir(component) not in [OK, ERR_ALREADY_EXISTS]:
				return false
		if dir.change_dir(component) != OK:
			return false
	return true

static func _writable(primary: String, fallback: String) -> String:
	for root: String in [primary, fallback]:
		var folder := ProjectSettings.globalize_path(root)
		if not _ensure_cache_dir(root):
			continue
		var token := "%d_%d_%d" % [OS.get_process_id(), OS.get_thread_caller_id(), Time.get_ticks_usec()]
		var probe := folder.path_join(".rbxl_write_check_" + token)
		if FileAccess.file_exists(probe):
			continue
		var file := FileAccess.open(probe, FileAccess.WRITE)
		if file == null:
			continue
		file.store_8(1)
		file.flush()
		var ok := file.get_error() == OK and file.get_position() == 1
		file.close()
		var removed := DirAccess.remove_absolute(probe)
		if ok and removed == OK:
			return folder
	return ""

static func cached_asset(file_name: String) -> String:
	# The saved block stores a basename, not an absolute machine-specific
	# path. Resolve it in either location for both Save As and reload.
	if file_name.is_empty() or file_name != file_name.get_file() or ":" in file_name:
		return ""
	for directory: String in ASSET_DIRS:
		var path := directory.path_join(file_name)
		if FileAccess.file_exists(path):
			return ProjectSettings.globalize_path(path)
	return ""

static func read_roots() -> PackedStringArray:
	# Continue to recognise files cached offline when a drive is reconnected.
	# Compute once per import, not once per Part or texture extension.
	var result := PackedStringArray()
	for root: String in ASSET_DIRS:
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root)):
			result.append(root)
	result.append("res://addons/rbxl_importer/builtin_assets")
	return result
