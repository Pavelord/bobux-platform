extends RefCounted
## A failed new import must not consume unsaved work. Checkpoint via the
## existing local place serializer; never overwrite or rebind the source file.
const Profile := preload("res://addons/roblox_studio/studio_rbxl_recovery_profile.gd")
const ROOT := "user://rbxl_import_recovery"
const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")

static func capture(host: Node, from_picker: bool = false) -> Dictionary:
	if not is_instance_valid(host) or not is_instance_valid(host.placement_parent):
		return {"ok": false, "error": "No editable place to back up."}
	var mode := Profile.test_mode()
	# Only the interactive replacement workflow runs under Studio's edit
	# lock. Direct API calls and ordinary saves retain their old cadence.
	if from_picker and DisplayServer.get_name() != "headless" and host.studio_operation_busy:
		mode = "interactive"
	var profile := Profile.new(mode) if not mode.is_empty() else null
	var script_error: String = host._prepare_script_documents_for_save()
	if profile != null:
		profile.mark("prepare_docs_us")
	if not script_error.is_empty():
		return {"ok": false, "error": "The current place was kept. " + script_error}
	var time_started := Time.get_ticks_msec()
	var nonce := Crypto.new().generate_random_bytes(12).hex_encode()
	if nonce.length() != 24:
		return {"ok": false, "error": "Could not reserve a place recovery folder. The current place was kept."}
	var app_data := DirAccess.open("user://")
	if app_data == null or app_data.is_link(ROOT.get_file()):
		return {"ok": false, "error": "The recovery folder is redirected. The current place was kept."}
	var folder := ROOT.path_join("place_" + nonce)
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(absolute) or DirAccess.make_dir_recursive_absolute(absolute) != OK:
		return {"ok": false, "error": "Could not create a local recovery folder. The current place was kept."}
	var name: String = host.current_map_name
	var source_folder: String = host.current_map_folder
	var original_meta: Dictionary = host._load_map_meta(source_folder)
	var prior_manifest: Dictionary = host.current_roblox_place_manifest
	var prior_icon: bool = host.custom_icon_set
	var grid: bool = host.show_grid_enabled
	host._show_operation_stage(host.tr("Protecting the current place before import"))
	# Recovery is not a publish action and doesn't need to capture a screenshot.
	host.custom_icon_set = true
	var saved: bool
	if profile != null:
		profile.mark("setup_us")
		saved = await host._save_map(folder, false, profile)
	else:
		saved = await host._save_map(folder, false)
	host.custom_icon_set = prior_icon
	host.current_roblox_place_manifest = prior_manifest
	if not saved:
		discard({"folder": folder})
		return {"ok": false, "error": "Could not save a local recovery copy. The current place was kept."}
	var recovery_meta: Dictionary = host._load_map_meta(folder)
	for key in ["name", "description", "creator"]:
		if original_meta.has(key):
			recovery_meta[key] = original_meta[key]
	recovery_meta["name"] = name
	# Copy explicitly authored artwork only. No account IDs, cloud map
	# association, remote publication state, or accidental source binding.
	if not source_folder.is_empty():
		for pair in [["custom_icon", "icon.png"], ["custom_thumbnail", "thumbnail.png"]]:
			var source := source_folder.path_join(pair[1])
			if bool(original_meta.get(pair[0], false)) and FileAccess.file_exists(source):
				var copied := DirAccess.copy_absolute(ProjectSettings.globalize_path(source), absolute.path_join(pair[1]))
				if copied == OK:
					recovery_meta[pair[0]] = true
	if not bool(MapJson.write_document(folder.path_join("meta.json"), recovery_meta).get("ok", false)):
		discard({"folder": folder})
		return {"ok": false, "error": "Could not save recovery metadata. The current place was kept."}
	var result := {"ok": true, "folder": folder, "name": name, "grid": grid,
		"parts": host._get_editor_parts().size(), "capture_ms": Time.get_ticks_msec() - time_started}
	if profile != null and profile.recording:
		result["recovery_profile"] = profile.finish()
	return result

static func restore(host: Node, checkpoint: Dictionary) -> String:
	var folder := str(checkpoint.get("folder", ""))
	if not _valid_folder(folder) or not FileAccess.file_exists(MapJson.readable_path(folder.path_join("map_data.json"))):
		return "Could not find the previous place's recovery copy."
	host._show_operation_stage(host.tr("Restoring the previous place"))
	host._clear_map_for_rbxl_import()
	host.current_map_name = str(checkpoint.get("name", "Recovered Place"))
	await host._load_map_from_folder(folder)
	if host.current_map_folder != folder or host._get_editor_parts().size() != int(checkpoint.get("parts", -1)):
		return "The previous place's recovery copy is available at %s. Automatic restoration could not be verified." % ProjectSettings.globalize_path(folder)
	host._use_saved_local_place(folder)
	host._place_file = ""
	host._place_file_folder = ""
	host.custom_icon_set = bool(host._load_map_meta(folder).get("custom_icon", false))
	host._toggle_grid_visibility(bool(checkpoint.get("grid", false)))
	# The original scene was destroyed by the failed operation. Old Undo
	# entries may carry invalid identities; start a fresh, recoverable draft.
	host.undo_history.clear()
	host.redo_history.clear()
	host._commit_editor_history("Recovered before Roblox import")
	return "The previous place was restored as a local recovery copy. The original file was not overwritten."

static func discard(checkpoint: Dictionary) -> void:
	var folder := str(checkpoint.get("folder", ""))
	if not _valid_folder(folder):
		return
	var app_data := DirAccess.open("user://")
	if app_data == null or app_data.is_link(ROOT.get_file()):
		return
	var root := DirAccess.open(ROOT)
	if root == null or root.is_link(folder.get_file()):
		return
	_remove_generated_tree(ProjectSettings.globalize_path(folder))

static func _valid_folder(folder: String) -> bool:
	var name := folder.get_file()
	return folder.get_base_dir() == ROOT and name.begins_with("place_") and name.length() == 30 and name.substr(6).is_valid_hex_number(false)

static func _remove_generated_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		if not dir.is_link(file):
			dir.remove(file)
	for child in dir.get_directories():
		if not dir.is_link(child):
			_remove_generated_tree(path.path_join(child))
	dir = null
	DirAccess.remove_absolute(path)
