extends "res://scripts/place_editor/studio/controller.gd"

## Only an explicitly profiled headless checkpoint can emit this signal.
signal recovery_snapshot_ready(folder: String)

const RenderLifecycle := preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd")
const ImportPrompt := preload("res://addons/roblox_studio/studio_rbxl_import_prompt.gd")
const ConverterV2 := preload("res://addons/rbxl_importer_v2/rbxl_converter_bridge_v2.gd")
const ImportRecovery := preload("res://addons/roblox_studio/studio_rbxl_import_recovery.gd")
const StudioRows := preload("res://addons/rbxl_importer_v2/studio_rows.gd")

func _setup_rbxl_import_dialog() -> void:
	# Keep legacy callers and menu shortcuts pointing at one V2 picker.
	_setup_rbxl_v2_import_dialog()
	host.rbxl_file_dialog = host.rbxl_v2_file_dialog

func _setup_rbxl_v2_import_dialog() -> void:
	if host.rbxl_v2_file_dialog != null and is_instance_valid(host.rbxl_v2_file_dialog):
		return
	host.rbxl_v2_file_dialog = FileDialog.new()
	host.rbxl_v2_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	host.rbxl_v2_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	host.rbxl_v2_file_dialog.filters = PackedStringArray(["*.rbxl, *.rbxlx ; Roblox Place Files"])
	host.rbxl_v2_file_dialog.use_native_dialog = true
	host.rbxl_v2_file_dialog.title = "Import Roblox Place (V2)"
	host.rbxl_v2_file_dialog.file_selected.connect(_on_rbxl_v2_file_selected.bind(true))
	host.add_child(host.rbxl_v2_file_dialog)

func _on_import_rbxl_pressed() -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	_open_import_chooser()

func _on_import_rbxl_v2_pressed() -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	_setup_rbxl_v2_import_dialog()
	host.rbxl_v2_file_dialog.popup_centered(Vector2i(840, 560))

func _open_import_chooser() -> void:
	_setup_asset_import_dialog()
	host.asset_import_dialog.popup_centered(Vector2i(840, 560))

func _setup_asset_import_dialog() -> void:
	if host.asset_import_dialog == null or not is_instance_valid(host.asset_import_dialog):
		host.asset_import_dialog = FileDialog.new()
		host.asset_import_dialog.name = "StudioAssetImportDialog"
		host.asset_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
		host.asset_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		host.asset_import_dialog.filters = PackedStringArray([
			"*.rbxl, *.rbxlx ; Roblox place",
			"*.bobux.json ; Bobux JSON place",
			"*.glb, *.gltf, *.fbx, *.obj ; 3D models",
			"*.png, *.jpg, *.jpeg, *.webp, *.bmp ; Images and textures",
			"*.mp3, *.ogg, *.wav ; Audio",
			"*.ogv ; Video",
			"*.tscn, *.scn, *.res, *.tres ; Godot scenes and resources",
		])
		# Use the platform file picker (Windows Explorer / Android system picker),
		# never Godot's in-app filesystem browser for user imports.
		host.asset_import_dialog.use_native_dialog = true
		host.asset_import_dialog.title = "Import assets into Studio"
		host.asset_import_dialog.files_selected.connect(_on_import_files_selected.bind(true))
		host.add_child(host.asset_import_dialog)

func _on_import_files_selected(paths: PackedStringArray, from_picker := false) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	# A place replaces the entire document. Never silently replace the first
	# imported map with a second or discard assets from the same selection.
	if paths.size() > 1:
		for selected in paths:
			if selected.get_extension().to_lower() in ["rbxl", "rbxlx"] or selected.to_lower().ends_with(".bobux.json"):
				if host.toolbar_status_label:
					host.toolbar_status_label.text = "Import one place at a time, separately from other assets."
				return
	for raw_path in paths:
		var path := str(raw_path).strip_edges()
		if path.is_empty():
			continue
		var extension := path.get_extension().to_lower()
		if path.to_lower().ends_with(".bobux.json"):
			await _import_bobux_json_file(path)
		elif extension in ["rbxl", "rbxlx"]:
			await _on_rbxl_v2_file_selected(path, from_picker)
		elif extension in ["glb", "gltf", "fbx", "obj", "tscn", "scn", "res", "tres"]:
			_insert_imported_model_file(path)
		elif extension in ["png", "jpg", "jpeg", "webp", "bmp"]:
			host._insert_local_image_asset(path)
		elif extension in ["mp3", "ogg", "wav"]:
			host._insert_local_audio_asset(path)
		elif extension == "ogv":
			host._insert_local_video_asset(path)
		else:
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Unsupported file type: %s" % path.get_file()

func _import_bobux_json_file(path: String) -> Dictionary:
	if host._is_studio_editing_locked() or not host._begin_studio_operation("Import Bobux JSON"):
		return {"ok": false, "errors": [{"code": "BUSY", "message": "Studio is busy or in Play"}]}
	var result: Dictionary = preload("res://addons/roblox_studio/bobux_json_document.gd").load_file(path)
	if bool(result.get("ok", false)):
		for id in result.document.instances:
			var record: Dictionary = result.document.instances[id]
			if record.class in ["Script", "LocalScript", "ModuleScript"]:
				var compiled: Dictionary = LuaScriptEngine.validate_script_source(str(record.properties.get("Source", "")))
				if not bool(compiled.get("ok", false)):
					result = {"ok": false, "errors": [{"code": "LUAU_COMPILE", "path": "$.instances." + id, "message": str(compiled.get("error", "Invalid Luau"))}]}
					break
	if not bool(result.get("ok", false)):
		host.last_rbxl_import_report = result
		if host.toolbar_status_label: host.toolbar_status_label.text = "JSON import rejected; current place preserved: " + str(result.get("errors", []))
		host._end_studio_operation()
		return result
	_clear_map_for_rbxl_import()
	var importer := State.RbxlRuntimeImporter.new()
	importer.scale_factor = 0.5
	importer.replace_existing = false
	importer.defer_studio_explorer_refresh = true
	var report: Dictionary = await importer.import_json_async(result.document, host.placement_parent, host)
	if bool(report.get("ok", false)):
		host.current_roblox_environment_settings = host._collect_roblox_environment_settings()
		host.current_roblox_place_manifest = host._collect_roblox_place_manifest_from_import()
		host._apply_imported_roblox_environment_preview()
		await host._refresh_roblox_gui_preview()
		await host._install_roblox_manifest_data_model_preview()
		host._refresh_explorer()
		if host.toolbar_status_label: host.toolbar_status_label.text = "Imported Bobux JSON: %d instances, %d parts" % [result.instance_count, report.get("parts", 0)]
	host.last_rbxl_import_report = report
	host._end_studio_operation()
	return report

func _insert_imported_model_file(path: String) -> void:
	var extension := path.get_extension().to_lower()
	var imported_root: Node3D = null
	if extension == "obj":
		var mesh := State.RuntimeObjLoaderClass.load_mesh(path)
		if mesh != null:
			var part: MeshInstance3D = host._build_imported_block_instance("Box", Color.WHITE, "Plastic", 0.0, true, path.get_basename().get_file())
			part.mesh = mesh
			part.set_meta("roblox_class", "MeshPart")
			part.set_meta("shape_type", "MeshPart")
			part.set_meta("source_asset_path", path)
			var target: Node = host._resolve_studio_3d_parent(host._get_selected_editor_node())
			if not (target is Node3D): target = host.placement_parent
			(target as Node3D).add_child(part, true)
			part.global_position = host._get_editor_drop_position(10.0)
			host._update_block_collision(part)
			host._set_selection([part])
			host._refresh_explorer()
			host._commit_editor_history("Import OBJ model")
			return
	elif extension in ["glb", "gltf", "fbx"]:
		var document: GLTFDocument = FBXDocument.new() if extension == "fbx" else GLTFDocument.new()
		var state: GLTFState = FBXState.new() if extension == "fbx" else GLTFState.new()
		if document.append_from_file(path, state) == OK:
			var generated := document.generate_scene(state)
			if generated is Node3D:
				imported_root = generated as Node3D
	elif path.begins_with("res://") or path.begins_with("user://"):
		var resource := ResourceLoader.load(path)
		if resource is PackedScene:
			var generated := (resource as PackedScene).instantiate()
			if generated is Node3D: imported_root = generated as Node3D
		elif resource is Mesh:
			var mesh_part := MeshInstance3D.new()
			mesh_part.mesh = resource as Mesh
			imported_root = mesh_part
	if imported_root == null:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Could not import model: %s" % path.get_file()
		return
	var wrapper := Node3D.new()
	wrapper.name = path.get_basename().get_file()
	wrapper.set_meta("roblox_class", "Model")
	wrapper.set_meta("source_asset_path", path)
	var target_parent: Node = host._resolve_studio_3d_parent(host._get_selected_editor_node())
	if not (target_parent is Node3D): target_parent = host.placement_parent
	(target_parent as Node3D).add_child(wrapper, true)
	wrapper.global_position = host._get_editor_drop_position(10.0)
	wrapper.add_child(imported_root, true)
	var mesh_nodes: Array[MeshInstance3D] = []
	host._collect_mesh_instances(wrapper, mesh_nodes)
	for mesh_node in mesh_nodes:
		mesh_node.add_to_group("studio_parts")
		mesh_node.set_meta("roblox_class", "MeshPart")
		mesh_node.set_meta("shape_type", "MeshPart")
		mesh_node.set_meta("block_name", mesh_node.name)
		mesh_node.set_meta("can_collide", true)
		mesh_node.set_meta("transparency", 0.0)
		mesh_node.set_meta("source_asset_path", path)
		host._update_block_collision(mesh_node)
	host._set_selection(mesh_nodes)
	host._set_editor_selection([wrapper])
	host._refresh_explorer()
	host._commit_editor_history("Import 3D model")
	if host.toolbar_status_label: host.toolbar_status_label.text = "Imported model: %s (%d mesh(es))" % [path.get_file(), mesh_nodes.size()]

func _on_rbxl_file_selected(path: String) -> void:
	# Compatibility for scripts and the generic asset picker. Never run V1.
	await _on_rbxl_v2_file_selected(path)

func _prepare_rbxl_input(path: String, importer: RefCounted, interactive: bool) -> Dictionary:
	# A failed local parse is final: never retry by silently uploading a map.
	if not OS.has_feature("mobile") or ConverterV2.can_convert_locally(path):
		importer.use_studio_row_policy = true
		return await importer.prepare_file_async(path, host, true)
	if not interactive:
		return {"ok": false, "error": "This format needs online conversion. Choose File > Import Roblox Place to confirm."}
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return {"ok": false, "error": "The selected file could not be opened. Try selecting it from Downloads."}
	var source_size := source.get_length()
	source.close()
	if source_size <= 0 or source_size > 32 * 1024 * 1024:
		return {"ok": false, "error": "Online place conversion accepts a non-empty file of up to 32 MiB."}
	if not await ImportPrompt.server_conversion(host):
		return {"ok": false, "cancelled": true}
	host._show_operation_stage(host.tr("Converting the place on the server"))
	if host.toolbar_status_label:
		host.toolbar_status_label.text = host.tr("Converting the place on the server")
	var converted: Dictionary = await CloudAPI.convert_roblox_place(path, true)
	if not bool(converted.get("ok", false)):
		return {"ok": false, "error": str(converted.get("error", "Place conversion failed."))}
	var downloaded := str(converted.get("studio_rows_path", ""))
	if not downloaded.is_empty():
		var prepared: Dictionary = await importer.prepare_downloaded_rows_async(downloaded, host)
		prepared["source_sha256"] = str(converted.get("source_sha256", ""))
		prepared["converter_backend"] = "mobile_v2_rows"
		return prepared
	# Older mobile conversion servers return an inline place, not typed rows.
	# Validate it with the very same V2 preflight before changing the editor.
	var payload: Dictionary = converted.get("data", {}) if converted.get("data") is Dictionary else {}
	var remote_place: Dictionary = payload.get("place", {}) if payload.get("place") is Dictionary else {}
	StudioRows.restore_int64(remote_place)
	var validation_error: String = importer.validate_place_data(remote_place)
	if not validation_error.is_empty():
		return {"ok": false, "error": validation_error}
	return {"ok": true, "json": remote_place, "converter_backend": "mobile_v2_inline", "source_sha256": str(converted.get("source_sha256", ""))}

func _reject_before_replace(reason: Dictionary) -> void:
	var failure := str(reason.get("error", "Could not read the place."))
	host.last_rbxl_import_report = reason
	host.last_rbxl_import_report["ok"] = false
	host.last_rbxl_import_report["importer_backend"] = "experimental_v2"
	host.last_rbxl_import_report["current_place_preserved"] = true
	if reason.get("cancelled", false):
		if host.toolbar_status_label:
			host.toolbar_status_label.text = host.tr("Import cancelled. Current place preserved.")
		host._close_operation_progress()
		host._end_studio_operation()
		return
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "RBXL import failed. Current place preserved. " + failure
	host._finish_rbxl_import()

func _on_rbxl_v2_file_selected(path: String, from_picker := false) -> void:
	var clean_path := path.strip_edges()
	if clean_path.is_empty() or host._is_studio_editing_locked() or host.is_restoring_history:
		return
	if not host._begin_studio_operation("RBXL import"):
		return
	host._open_operation_progress(host.tr("Importing Roblox place"), clean_path.get_file())
	host._show_operation_stage(host.tr("Checking the map file"))
	await host.get_tree().process_frame
	var import_started := Time.get_ticks_msec()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Checking map before replacing the current place..."
	var importer := State.RbxlRuntimeImporterV2.new()
	importer.scale_factor = 0.5
	importer.import_lighting = true
	importer.replace_existing = false
	importer.parts_per_frame = 96
	importer.meta_per_frame = 192
	importer.defer_studio_explorer_refresh = true
	importer.defer_studio_history_commit = true
	importer.consume_converted_properties = true
	importer.import_progress.connect(func(done: int, total: int, message: String) -> void:
		host._show_operation_stage(host.tr(message.trim_prefix("V2: ")), done, total)
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Importing %s (%d/%d)" % [message, done, maxi(total, 1)]
	)
	var interactive := from_picker and DisplayServer.get_name() != "headless"
	var prepared: Dictionary = await _prepare_rbxl_input(clean_path, importer, interactive)
	if not bool(prepared.get("ok", false)):
		_reject_before_replace(prepared)
		return
	var place_data: Dictionary = prepared.json
	var staged_rows: StudioRows = prepared.get("rows")
	prepared.erase("json")
	prepared.erase("rows")
	var import_instances: Dictionary = place_data.get("instances", {})
	var large_v2_place := import_instances.size() >= State.LARGE_IMPORTED_PLACE_SIZE
	if large_v2_place:
		importer.store_part_properties_on_disk = staged_rows != null
	# The converter records must become reclaimable before DataModel creation.
	import_instances = {}
	var preflight_ms := Time.get_ticks_msec() - import_started
	host._trace_playtest_load("rbxl_prepared", import_started)
	# Undo only records geometry, not an entire previous DataModel. Ask about a
	# separate draft before replacing an actual document via either picker.
	var keep_copy := false
	if interactive and (not host.current_roblox_place_manifest.is_empty() or not host.current_map_folder.is_empty() or not host.undo_history.is_empty() or not host.open_scripts.is_empty()):
		var choice := await ImportPrompt.replace_document(host)
		if choice == ImportPrompt.CANCEL:
			_reject_before_replace({"ok": false, "cancelled": true})
			return
		keep_copy = choice == ImportPrompt.ACCEPT
	var recovery: Dictionary = await ImportRecovery.capture(host, interactive)
	if not bool(recovery.get("ok", false)):
		_reject_before_replace(recovery)
		return
	if recovery.has("recovery_profile"):
		var observed := Time.get_ticks_usec()
		recovery_snapshot_ready.emit(recovery.folder)
		recovery.recovery_profile["observer_us"] = Time.get_ticks_usec() - observed
	# Capture validates and saves the open documents. Do not retain stale tabs
	# pointing to script instances about to be freed by the scene replacement.
	for tab in host.open_scripts.values():
		if is_instance_valid(tab) and not tab.is_queued_for_deletion():
			var editor: CodeEdit = host._find_code_edit(tab)
			if is_instance_valid(editor):
				host._close_script_tab(editor, true)
	var build_started := Time.get_ticks_msec()
	var import_viewport: SubViewport = host._get_studio_subviewport()
	var previous_disable_3d := import_viewport.disable_3d if is_instance_valid(import_viewport) else false
	if is_instance_valid(import_viewport):
		import_viewport.disable_3d = true
	_clear_map_for_rbxl_import()
	# Do not serialize the last project's custom sky or Lighting overrides
	# into a new place that does not declare these Instances.
	host.current_sky_source_path = ""
	host._refresh_atmosphere_path_labels()
	for marker in ["roblox_sky_properties", "roblox_lighting_properties", "roblox_atmosphere_properties"]:
		if host.has_meta(marker):
			host.remove_meta(marker)
	host.show_grid_enabled = false
	host._toggle_grid_visibility(false)
	await host.get_tree().process_frame
	host._trace_playtest_load("rbxl_old_place_released", import_started)
	var report: Dictionary = await importer.import_json_async(place_data, host.placement_parent, host, staged_rows)
	report["importer_backend"] = "experimental_v2"
	report["converter_backend"] = str(prepared.get("converter_backend", ""))
	report["conversion_cache_hit"] = bool(prepared.get("conversion_cache_hit", false))
	report["cache_fallback"] = bool(prepared.get("cache_fallback", false))
	report["indexed_rows"] = staged_rows != null
	for key: String in ["row_schema", "row_codec", "row_retried"]:
		if prepared.has(key):
			report[key] = prepared[key]
	report["source_sha256"] = str(prepared.get("source_sha256", ""))
	report["intermediate_bytes"] = int(prepared.get("intermediate_bytes", 0))
	report["preflight_ms"] = preflight_ms
	report["capture_ms"] = int(recovery.get("capture_ms", 0))
	if recovery.has("recovery_profile"):
		report["recovery_profile"] = recovery.recovery_profile
	report["build_ms"] = Time.get_ticks_msec() - build_started
	staged_rows = null
	host._trace_playtest_load("rbxl_geometry_and_metadata", import_started)
	# The importer has already built its manifest and geometry. Keeping the
	# decoded converter document through DataModel construction doubles the
	# heap used by a large import.
	place_data.clear()
	host.last_rbxl_import_report = report
	host.show_grid_enabled = false
	host._toggle_grid_visibility(false)
	if bool(report.get("ok", false)):
		host.custom_icon_set = false
		host.current_roblox_environment_settings = host._collect_roblox_environment_settings()
		host.current_roblox_place_manifest = host._collect_roblox_place_manifest_from_import()
		host._apply_imported_roblox_environment_preview()
		host._show_operation_stage(host.tr("Installing the Explorer tree and services"))
		# The installer refreshes the GUI once its authoritative tree exists.
		var install_started := Time.get_ticks_msec()
		# The old document binding is retained until commit for recovery, but
		# must never be used to resolve relative media from the new place.
		host.set_meta(&"_rbxl_staging_document", true)
		var installed: bool = not host.current_roblox_place_manifest.is_empty() and await host._install_roblox_manifest_data_model_preview()
		host.remove_meta(&"_rbxl_staging_document")
		report["install_ms"] = Time.get_ticks_msec() - install_started
		if installed:
			# Select the first snapshot only after the new hierarchy is final.
			# A block-only Undo from a different document leaks stale instances.
			var history_started := Time.get_ticks_msec()
			host._show_operation_stage(host.tr("Recording Undo history"))
			host.undo_history.clear()
			host.redo_history.clear()
			host._append_editor_history(await host._capture_import_history(large_v2_place or int(report.get("parts", 0)) >= State.LARGE_IMPORTED_PLACE_SIZE))
			report["history_ms"] = Time.get_ticks_msec() - history_started
			host._trace_playtest_load("rbxl_history", import_started)
			# Imported content is a new document. Ctrl+S must never overwrite
			# the previous Bobux archive/draft or inherit its cloud identity.
			host._place_file = ""
			host._place_file_folder = ""
			host.current_map_name = host._normalize_map_name(clean_path.get_file().get_basename())
			host._use_saved_local_place("")
			host._trace_playtest_load("rbxl_editor_ready", import_started)
		else:
			host.last_rbxl_import_report["ok"] = false
			host.last_rbxl_import_report["error"] = "Could not install the imported Roblox DataModel."
			if host.toolbar_status_label:
				host.toolbar_status_label.text = host.last_rbxl_import_report["error"]
		if installed and host.toolbar_status_label:
			var warning_count: int = report.get("warnings", []).size() if report.get("warnings", []) is Array else 0
			var warning_suffix := " with %d warning(s)" % warning_count if warning_count > 0 else ""
			host.toolbar_status_label.text = "Imported RBXL: %d part(s), %d object(s), %d sound(s)%s" % [
				int(report.get("parts", 0)),
				int(report.get("runtime_objects", 0)),
				int(report.get("sounds", 0)),
				warning_suffix
			]
			var asset_refs := int(report.get("asset_refs", 0))
			var script_refs := int(report.get("script_refs", 0))
			var constraint_refs := int(report.get("constraint_refs", 0))
			var tool_refs := int(report.get("tool_refs", 0))
			var gui_refs := int(report.get("gui_refs", 0))
			var storage_libraries := int(report.get("storage_libraries", 0))
			if asset_refs > 0 or script_refs > 0 or constraint_refs > 0 or tool_refs > 0 or gui_refs > 0 or storage_libraries > 0:
				host.toolbar_status_label.text += " | Roblox: %d asset(s), %d script(s), %d constraint(s), %d tool(s), %d gui, %d storage item(s)" % [
					asset_refs, script_refs, constraint_refs, tool_refs, gui_refs, storage_libraries
				]
			var hidden_parts := int(report.get("hidden_parts", 0))
			if hidden_parts > 0:
				host.toolbar_status_label.text += " | Storage kept: %d hidden part(s)" % hidden_parts
			var sound_sources := int(report.get("sound_sources", 0))
			var missing_sounds := sound_sources - int(report.get("available_sound_sources", 0))
			if missing_sounds > 0:
				host.toolbar_status_label.text += " | %d of %d referenced audio files unavailable" % [missing_sounds, sound_sources]
	var retained := {}
	if bool(report.get("ok", false)):
		if keep_copy:
			retained = ImportPrompt.keep_local_copy(host, recovery)
			report["local_copy"] = retained
		else:
			ImportRecovery.discard(recovery)
	else:
		report["recovery_folder"] = str(recovery.get("folder", ""))
		var recovery_message: String = await ImportRecovery.restore(host, recovery)
		report["error"] = str(report.get("error", "Unknown error")) + " " + recovery_message
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "RBXL import failed: " + str(report.error)
	report["total_ms"] = Time.get_ticks_msec() - import_started
	host.last_rbxl_import_report = report
	if is_instance_valid(import_viewport):
		import_viewport.disable_3d = previous_disable_3d
	host._finish_rbxl_import()
	if not retained.is_empty():
		ImportPrompt.show_copy_location(host, retained)

func _should_replace_map_for_rbxl_import() -> bool:
	var parts: Array[Node3D] = host._get_editor_parts()
	if parts.is_empty():
		return true
	if parts.size() != 1:
		return false
	var only_part: Node3D = parts[0]
	var block_name := str(only_part.get_meta("block_name", only_part.name))
	var shape_name := str(only_part.get_meta("shape_type", "Box"))
	return block_name == "Baseplate" and shape_name == "Box" and only_part.scale.distance_to(Vector3(40.0, 1.0, 40.0)) < 0.05

func _clear_map_for_rbxl_import() -> void:
	State.StudioJoint.cancel_pick(host)
	host._restore_place_lighting()
	# A new or legacy place may not specify any tone curve of its own.
	const Grade = preload("res://addons/roblox_studio/studio_color_grading.gd")
	if host.current_roblox_environment_settings.has(Grade.SOURCE):
		Grade.restore(preload("res://addons/roblox_studio/roblox_lighting_preview.gd").environment(host), host.current_roblox_environment_settings)
	host._authored_mode.clear()
	host._clear_selection()
	host._imported_mesh_collision_cache.clear()
	_clear_workspace_manifest_nodes()
	for block: Node3D in host._get_editor_parts():
		if is_instance_valid(block):
			var block_parent := block.get_parent()
			if block_parent != null:
				block_parent.remove_child(block)
			# Surface overrides can own the last reference to the material.
			# Detach the renderer before freeing these native instances.
			RenderLifecycle.detach_render_tree(block)
			block.free()
	_clear_runtime_object_nodes()
	host.current_music_source_paths.clear()
	host.current_imported_sound_assets.clear()
	host.current_roblox_environment_settings.clear()
	host.current_roblox_place_manifest.clear()
	if is_instance_valid(host.placement_parent) and LuaScriptEngine != null:
		for marker in [LuaScriptEngine.DEFER_LOCAL_PLAYER_META, LuaScriptEngine.IMPORTED_SHARED_VM_META]:
			if host.placement_parent.has_meta(marker):
				host.placement_parent.remove_meta(marker)
	if host.has_meta("roblox_place_manifest"):
		host.remove_meta("roblox_place_manifest")
	host._clear_imported_roblox_script_nodes()
	if host.data_model != null and is_instance_valid(host.data_model) and host.data_model.has_method("clear_services"):
		host.data_model.clear_services(true)
	host._clear_roblox_gui_preview()
	_refresh_music_source_ui()

func _clear_workspace_manifest_nodes() -> void:
	var parent: Node = host.placement_parent if host.placement_parent else host
	for child in parent.get_children():
		if child.is_in_group("studio_parts"):
			continue
		if not child.has_meta("roblox_ref"):
			continue
		parent.remove_child(child)
		RenderLifecycle.detach_render_tree(child)
		child.free()

func _clear_runtime_object_nodes() -> void:
	var parent: Node = host.placement_parent if host.placement_parent else host
	var runtime_nodes: Array[Node] = []
	_collect_nodes_in_group_recursive(parent, State.RBXL_RUNTIME_OBJECT_GROUP, runtime_nodes)
	for runtime_node in runtime_nodes:
		if is_instance_valid(runtime_node):
			runtime_node.queue_free()

func _collect_nodes_in_group_recursive(root: Node, group_name: StringName, out_nodes: Array[Node]) -> void:
	for child in root.get_children():
		if child.is_in_group(group_name):
			out_nodes.append(child)
		_collect_nodes_in_group_recursive(child, group_name, out_nodes)

func _register_imported_sound_asset(sound_data: Dictionary) -> void:
	var stored := sound_data.duplicate(true)
	var sound_id := str(stored.get("sound_id", "")).strip_edges()
	var known := false
	for existing in host.current_imported_sound_assets:
		if str(existing.get("sound_id", "")).strip_edges() == sound_id and not sound_id.is_empty():
			known = true
			break
	if not known:
		host.current_imported_sound_assets.append(stored)
	# SoundService also contains one-shot effects. Their scripts own playback;
	# adding them to the music playlist loops every effect for the whole round.
	_refresh_music_source_ui()

func _refresh_music_source_ui() -> void:
	if host.atmosphere_music_path_edit:
		if host.current_music_source_paths.is_empty():
			host.atmosphere_music_path_edit.text = ""
		elif host.current_music_source_paths.size() == 1:
			host.atmosphere_music_path_edit.text = host.current_music_source_paths[0].get_file()
		else:
			host.atmosphere_music_path_edit.text = "%d tracks, %.1f MB" % [
				host.current_music_source_paths.size(),
				float(host._get_playlist_total_size_bytes(host.current_music_source_paths)) / 1048576.0
			]
		host.atmosphere_music_path_edit.placeholder_text = "No music selected"
	host._rebuild_music_track_list()
