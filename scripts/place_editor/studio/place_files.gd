extends "res://scripts/place_editor/studio/controller.gd"

const Lifecycle := preload("res://scripts/place_editor/studio/place_lifecycle.gd")

func _open_local_place_dialog() -> void:
	UserSession.ensure_current_storage()
	var maps_root := UserSession.get_maps_root_path()
	host._ensure_directory_path(maps_root)
	var dialog := ConfirmationDialog.new()
	dialog.title = "Open Place"
	dialog.ok_button_text = "Open"
	dialog.cancel_button_text = "Cancel"
	host.add_child(dialog)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(560, 390)
	root.add_theme_constant_override("separation", 8)
	dialog.add_child(root)
	var summary := Label.new()
	summary.text = "Local places"
	summary.add_theme_color_override("font_color", Color("#4A4D52"))
	root.add_child(summary)
	var list := ItemList.new()
	list.name = "PlaceList"
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.select_mode = ItemList.SELECT_SINGLE
	list.add_theme_stylebox_override("panel", host._studio_panel_style(Color.WHITE, Color("#D0D2D5"), 1, 2))
	root.add_child(list)
	var directory := DirAccess.open(maps_root)
	var entries: Array[Dictionary] = []
	if directory != null:
		directory.list_dir_begin()
		var entry_name := directory.get_next()
		while not entry_name.is_empty():
			if directory.current_is_dir() and not entry_name.begins_with(".") and not directory.is_link(entry_name):
				var folder := maps_root.path_join(entry_name)
				if FileAccess.file_exists(State.MapJson.readable_path(folder.path_join("map_data.json"))):
					var meta: Dictionary = host._load_map_meta(folder)
					if not bool(meta.get("draft_unsaved", false)) and not bool(meta.get("autosave", false)):
						entries.append({
							"name": str(meta.get("name", entry_name)),
							"folder": folder,
						})
			entry_name = directory.get_next()
		directory.list_dir_end()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0
	)
	for entry in entries:
		list.add_item(str(entry.get("name", "Untitled Place")), host._get_toolbar_icon("Open", Color("#4B5563")))
		list.set_item_metadata(list.item_count - 1, str(entry.get("folder", "")))
	if list.item_count == 0:
		list.add_item("No saved places")
		list.set_item_disabled(0, true)
		dialog.get_ok_button().disabled = true
	else:
		list.select(0)
	dialog.confirmed.connect(func() -> void:
		var selected := list.get_selected_items()
		if selected.is_empty():
			return
		var folder := str(list.get_item_metadata(selected[0]))
		_open_local_place_folder(folder)
		dialog.queue_free()
	)
	list.item_activated.connect(func(index: int) -> void:
		if index < 0 or index >= list.item_count or list.is_item_disabled(index):
			return
		var folder := str(list.get_item_metadata(index))
		_open_local_place_folder(folder)
		dialog.queue_free()
	)
	dialog.canceled.connect(func() -> void: dialog.queue_free())
	dialog.popup_centered(Vector2i(600, 450))

func _open_local_place_folder(folder: String, already_confirmed := false) -> bool:
	if not already_confirmed and not host._place_lifecycle.can_make_decision(): return false
	if folder.is_empty() or not FileAccess.file_exists(State.MapJson.readable_path(folder.path_join("map_data.json"))):
		if host.toolbar_status_label: host.toolbar_status_label.text = "Place could not be opened"
		return false
	# Read before replacing anything. A broken place never discards the current
	# Studio workspace or invalidates its recoverable edits.
	var data: Dictionary = await host._read_json_dictionary_async(folder.path_join("map_data.json"), true)
	if data.is_empty() or (data.has("blocks") and not data.blocks is Array):
		if host.toolbar_status_label: host.toolbar_status_label.text = "Place data could not be read"
		return false
	if data.has("initialize_studio_template") and preload("res://addons/roblox_studio/studio_place_templates.gd").load_document(str(data.initialize_studio_template)).is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Unknown place template"
		return false
	if not already_confirmed:
		if not await host._place_lifecycle.confirm_transition(): return false
		if not host._begin_studio_operation("Open Local Place"): return false
	host._place_lifecycle.forget_recovery()
	host._close_script_documents_under(host.placement_parent)
	host._clear_map_for_rbxl_import()
	host.undo_history.clear()
	host.redo_history.clear()
	host._place_file = ""
	host._place_file_folder = ""
	host.current_map_folder = folder
	var meta: Dictionary = host._load_map_meta(folder)
	host.current_map_name = host._normalize_map_name(str(meta.get("name", folder.get_file())))
	host.custom_icon_set = FileAccess.file_exists(folder.path_join("icon.png"))
	GameState.selected_map_folder = folder
	GameState.selected_map = host.current_map_name
	host._refresh_studio_title_text()
	if host.toolbar_status_label: host.toolbar_status_label.text = "Opening %s..." % host.current_map_name
	await host._load_map_document(data, folder)
	host.undo_history.clear()
	host.redo_history.clear()
	host._commit_editor_history("Open Place")
	host._place_lifecycle.start_document(str(meta.get("template_source", "")), bool(meta.get("autosave", false)))
	if not already_confirmed: host._end_studio_operation()
	if host.toolbar_status_label: host.toolbar_status_label.text = "Opened %s" % host.current_map_name
	return true

func _choose_bobux_place_file(saving: bool) -> void:
	var dialog := FileDialog.new()
	dialog.title = "Save Bobux Place As File" if saving else "Open Bobux Place"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.bobuxplace ; Bobux Place"])
	if saving:
		dialog.current_file = host._sanitize_map_folder_name(host._normalize_map_name(host.current_map_name)) + State.BobuxPlaceFile.EXTENSION
	else:
		dialog.add_filter("*.zip", "Bobux Place archive")
		dialog.add_filter("map_data.json", "Bobux Place folder")
	host.add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		if saving:
			if not path.to_lower().ends_with(State.BobuxPlaceFile.EXTENSION):
				path += State.BobuxPlaceFile.EXTENSION
			await _save_bobux_place(path)
		else:
			await _open_bobux_place_file(path))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(840, 560))

func _open_bobux_place_file(path: String) -> bool:
	if not await host._place_lifecycle.confirm_transition(): return false
	if not host._begin_studio_operation("Open Bobux Place"):
		return false
	var folder := path.get_base_dir()
	var error := OK
	var archived := path.get_file().to_lower() != "map_data.json"
	if archived:
		var name: String = host._sanitize_map_folder_name(path.get_file().get_basename())
		folder = UserSession.get_maps_root_path().path_join(host._get_unique_map_folder_name(name))
		error = await _run_place_file_task(State.BobuxPlaceFile.extract.bind(path, folder))
	else:
		var document: Dictionary = await host._read_json_dictionary_async(path, true)
		if not document.get("blocks") is Array and not document.has("initialize_studio_template"):
			error = ERR_FILE_CORRUPT
	if error == OK:
		if await _open_local_place_folder(folder, true):
			host._place_file = path if archived and path.to_lower().ends_with(State.BobuxPlaceFile.EXTENSION) else ""
			host._place_file_folder = folder
		else:
			error = ERR_FILE_CORRUPT
	if error != OK and host.toolbar_status_label:
		host.toolbar_status_label.text = "Could not open Bobux Place. " + error_string(error)
	host._end_studio_operation()
	return error == OK

func _run_place_file_task(action: Callable) -> Error:
	var thread := Thread.new()
	if thread.start(action) != OK:
		return action.call()
	while thread.is_alive():
		await host.get_tree().process_frame
	return thread.wait_to_finish()

func _new_studio_folder(display_name: String) -> String:
	UserSession.ensure_current_storage()
	return UserSession.get_maps_root_path().path_join(host._get_unique_map_folder_name(host._sanitize_map_folder_name(display_name)))

func _use_saved_local_place(folder: String) -> void:
	host.current_map_folder = folder
	GameState.selected_map_folder = folder
	GameState.selected_map = host.current_map_name
	host._refresh_studio_title_text()
	host._place_lifecycle.mark_saved()

func _prepare_script_documents_for_save() -> String:
	# Do not silently publish an older script from the DataModel when the
	# user has edits in an inactive tab. Validate the entire batch first.
	var dirty: Array[CodeEdit] = []
	for id in host.open_scripts.keys():
		var tab := host.open_scripts.get(id) as Control
		if not is_instance_valid(tab) or tab.is_queued_for_deletion(): continue
		var editor: CodeEdit = host._find_code_edit(tab)
		if not is_instance_valid(editor) or not host._script_editor_has_unsaved_changes(editor): continue
		var validation: Dictionary = LuaScriptEngine.validate_script_source(LuaScriptEngine.normalize_script_source(editor.text))
		if not validation.get("ok", false):
			host._display_script_validation(editor, validation)
			return "Fix '%s' before saving: %s" % [tab.name, str(validation.get("error", "syntax error")).left(180)]
		dirty.append(editor)
	for editor in dirty:
		if not host._save_script_tab(editor): return "Could not save an open script. Check its Output."
	return ""

func _save_bobux_place(path: String = "", copy_name: String = "") -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history: return false
	var script_error := _prepare_script_documents_for_save()
	if not script_error.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = script_error
		return false
	if not host._begin_studio_operation("Save Bobux Place"): return false
	var previous_name := host.current_map_name
	var previous_icon := host.custom_icon_set
	var folder := host.current_map_folder
	if not copy_name.is_empty():
		host.current_map_name = host._normalize_map_name(copy_name)
		host.custom_icon_set = false
	var first_save := folder.is_empty() or not copy_name.is_empty()
	if first_save:
		folder = _new_studio_folder(host.current_map_name)
		# If disk or serialization fails partway through an explicit first
		# Save, a partial snapshot must not appear as a saved place.
		var root_dir := DirAccess.open(UserSession.get_maps_root_path())
		var metadata := {
			"name": host.current_map_name, "draft_unsaved": true,
			"template_source": host._place_lifecycle.template_source,
		}
		if root_dir == null or root_dir.make_dir(folder.get_file()) != OK or not State.PublishTarget.write_meta(folder, metadata):
			host.current_map_name = previous_name
			host.custom_icon_set = previous_icon
			host._end_studio_operation()
			if host.toolbar_status_label: host.toolbar_status_label.text = "Could not create a local save folder."
			return false
	var saved: bool = await host._save_map(folder)
	var error := OK if saved else ERR_FILE_CANT_WRITE
	if saved:
		_use_saved_local_place(folder)
		if not path.is_empty():
			error = await _run_place_file_task(State.BobuxPlaceFile.write.bind(folder, path))
			if error == OK:
				host._place_file = path
				host._place_file_folder = folder
	else:
		host.current_map_name = previous_name
		host.custom_icon_set = previous_icon
	if host.toolbar_status_label:
		if error == OK: host.toolbar_status_label.text = "Saved locally: " + host.current_map_name
		elif saved: host.toolbar_status_label.text = "Local draft saved. File export failed: " + error_string(error)
		else: host.toolbar_status_label.text = "Could not save Bobux Place. " + error_string(error)
	host._end_studio_operation()
	return error == OK

func _apply_place_lighting() -> void:
	var settings: Variant = host._authored_mode.get(State.PlaceLighting.KEY)
	if not State.PlaceLighting.supports(settings):
		return
	var environment := host.sun_light.get_parent().get_node("WorldEnvironment") as WorldEnvironment
	var viewport: SubViewport = host._get_studio_subviewport()
	var sun_properties := {}
	for key in ["light_color", "light_energy", "rotation_degrees", "shadow_enabled", "directional_shadow_mode", "directional_shadow_blend_splits", "directional_shadow_max_distance", "shadow_opacity", "shadow_bias", "shadow_normal_bias", "shadow_blur"]:
		sun_properties[key] = host.sun_light.get(key)
	host._lighting_restore = {"environment": environment.environment, "sun": sun_properties, "msaa": viewport.msaa_3d}
	State.PlaceLighting.apply(settings, environment, host.sun_light, viewport)

func _restore_place_lighting() -> void:
	if host._lighting_restore.is_empty():
		return
	var environment := host.sun_light.get_parent().get_node("WorldEnvironment") as WorldEnvironment
	environment.environment = host._lighting_restore.environment
	for key in host._lighting_restore.sun:
		host.sun_light.set(key, host._lighting_restore.sun[key])
	host._get_studio_subviewport().msaa_3d = host._lighting_restore.msaa
	host._lighting_restore.clear()

func _start_place_playtest() -> void:
	if not host._begin_studio_operation("Play Bobux Place"):
		return
	var folder := "user://studio_playtest/place_%d" % Time.get_ticks_usec()
	var prepared := _prepare_script_documents_for_save()
	if not prepared.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = prepared
		host._end_studio_operation()
		return
	var dirty: bool = host._place_lifecycle.is_dirty()
	var saved: bool = await host._save_map(folder, false)
	host._end_studio_operation()
	if not saved:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Не удалось создать копию карты для Play"
		return
	GameState.clear_launch_mode()
	GameState.place_playtest = {
		"source_folder": host.current_map_folder, "title": host.current_map_name,
		"file": host._place_file if host._place_file_folder == host.current_map_folder else "",
		"dirty": dirty, "template_source": host._place_lifecycle.template_source,
		"recovery_token": host._place_lifecycle.recovery_token
	}
	GameState.selected_map = host.current_map_name
	GameState.selected_map_folder = folder
	var started := host.get_tree().change_scene_to_file("res://scenes/main/main.tscn")
	if started != OK:
		GameState.place_playtest.clear()
		GameState.selected_map_folder = host.current_map_folder
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Could not start Play."

func _choose_local_save_name() -> String:
	if is_instance_valid(host.get_node_or_null("StudioSavePlaceAs")): return ""
	var dialog := Lifecycle.ChoiceDialog.new()
	dialog.name = "StudioSavePlaceAs"
	dialog.title = "Save Place As"
	dialog.ok_button_text = "Save"
	dialog.cancel_button_text = "Cancel"
	host.add_child(dialog)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(420, 90)
	root.add_theme_constant_override("separation", 6)
	dialog.add_child(root)
	var label := Label.new()
	label.text = "Place name"
	root.add_child(label)
	var name_field := LineEdit.new()
	name_field.name = "PlaceName"
	name_field.text = host.current_map_name
	name_field.placeholder_text = "Untitled Place"
	name_field.select_all_on_focus = true
	name_field.max_length = 96
	root.add_child(name_field)
	dialog.register_text_enter(name_field)
	dialog.wire()
	dialog.popup_centered(Vector2i(470, 180))
	name_field.grab_focus()
	var choice: String = await dialog.answered
	return host._normalize_map_name(name_field.text) if choice == "save" else ""

func _open_save_place_as_dialog() -> void:
	if not host._place_lifecycle.can_make_decision(): return
	var name := await _choose_local_save_name()
	if not name.is_empty(): await _save_bobux_place("", name)

func save_before_transition() -> bool:
	if host.current_map_folder.is_empty():
		var name := await _choose_local_save_name()
		if name.is_empty(): return false
		return await _save_bobux_place("", name)
	return await _save_bobux_place(host._place_file if host.current_map_folder == host._place_file_folder else "")

func _open_maps_folder() -> void:
	UserSession.ensure_current_storage()
	var maps_root := UserSession.get_maps_root_path()
	host._ensure_directory_path(maps_root)
	OS.shell_open(maps_root)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Opened local maps folder"

func _on_studio_file_menu_id_pressed(id: int) -> void:
	match id:
		1:
			await _new_place_from_template("modern_baseplate")
		2:
			host._on_import_rbxl_pressed()
		3:
			_on_save_button_pressed()
		4:
			host._on_publish_pressed()
		5:
			_on_back_pressed()

func _on_save_button_pressed() -> void:
	if not host._place_lifecycle.can_make_decision(): return
	await save_before_transition()

func _create_default_baseplate() -> void:
	await _create_native_place_template("modern_baseplate")

func _new_place_from_template(template_id:String) -> bool:
	if not host._place_lifecycle.can_make_decision(): return false
	if preload("res://addons/roblox_studio/studio_place_templates.gd").load_document(template_id).is_empty(): return false
	if not await host._place_lifecycle.confirm_transition(): return false
	if not host._begin_studio_operation("New Place"): return false
	host._place_lifecycle.forget_recovery()
	host._close_script_documents_under(host.placement_parent)
	host._clear_map_for_rbxl_import()
	host.undo_history.clear()
	host.redo_history.clear()
	host.current_map_name = "Untitled Place"
	host.current_map_folder = ""
	host._place_file = ""
	host._place_file_folder = ""
	GameState.selected_map_folder = ""
	host.custom_icon_set = false
	host._apply_player_settings_to_ui(host._get_default_player_settings())
	host._apply_mode_settings_to_ui(host._get_default_mode_settings())
	host._refresh_studio_title_text()
	await _create_native_place_template(template_id)
	host.undo_history.clear()
	host.redo_history.clear()
	host._commit_editor_history("New Place")
	var template_name := str(preload("res://addons/roblox_studio/studio_place_templates.gd").find(template_id).name)
	host._place_lifecycle.start_document(template_name)
	host._end_studio_operation()
	if host.toolbar_status_label: host.toolbar_status_label.text = "New " + template_name
	return true

func _create_native_place_template(template_id:String) -> void:
	# The template is source data captured from native Ctrl+N, fed through
	# the same importer and DataModel path as user-authored places.
	var template: Dictionary=preload("res://addons/roblox_studio/studio_place_templates.gd").load_document(template_id)
	# JSON object order is not a render order. The service establishes the
	# environment defaults (including clearing glow), then its children
	# supply effects. Keep all original refs, hierarchy and sibling order.
	var source: Dictionary = template.get("instances", {})
	var ordered := {}
	for ref in source:
		if source[ref] is Dictionary and source[ref].get("class") == "Lighting":
			ordered[ref] = source[ref]
	if not ordered.is_empty():
		ordered.merge(source)
		template["instances"] = ordered
	# Native templates can omit Sky and Atmosphere entirely. The previous
	# document's explicit lighting must not become the next one's defaults.
	for key in ["roblox_sky_properties", "roblox_atmosphere_properties", "roblox_lighting_properties"]:
		if host.has_meta(key):
			host.remove_meta(key)
	var environment := preload("res://addons/roblox_studio/roblox_lighting_inspector.gd").environment(host)
	if environment != null:
		environment.tonemap_exposure = 1.0
		environment.background_energy_multiplier = 1.0
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_density = 0.01
		environment.fog_sky_affect = 0.08
		environment.fog_aerial_perspective = 0.0
		environment.fog_sun_scatter = 0.0
		environment.glow_hdr_threshold = 1.0
		environment.adjustment_enabled = false
		environment.adjustment_brightness = 1.0
		environment.adjustment_contrast = 1.0
		environment.adjustment_saturation = 1.0
	var importer:=State.RbxlRuntimeImporter.new()
	importer.scale_factor=.5
	importer.defer_studio_explorer_refresh=true
	var report: Dictionary=importer.import_json(template,host.placement_parent,host)
	if not report.get("ok",false):
		push_error("Unable to construct native template: "+template_id)
		return
	host._toggle_grid_visibility(false)
	host.current_roblox_environment_settings=host._collect_roblox_environment_settings()
	host.current_roblox_place_manifest=host._collect_roblox_place_manifest_from_import()
	host._apply_imported_roblox_environment_preview()
	await host._install_roblox_manifest_data_model_preview()
	for camera_ref in template.instances:
		var record: Dictionary = template.instances[camera_ref]
		if record.get("class")=="Camera":
			var source_camera:Dictionary=record.properties
			host.camera.global_transform=importer._cframe_to_transform(source_camera.CFrame,.5)
			preload("res://addons/roblox_studio/studio_camera_template.gd").initialize(host.placement_parent,str(camera_ref),source_camera.CFrame,host.camera)
			# Parts reflect both world and local Z. Cameras keep native local
			# -Z viewing direction, as measured by WorldToViewportPoint.
			host.camera.global_basis.z=-host.camera.global_basis.z
			host.camera.fov=float(source_camera.FieldOfView)
			break
	host._reset_studio_camera_interpolation()
	host._clear_selection()
	host._refresh_explorer()

func _on_back_pressed() -> void:
	if not await host._place_lifecycle.confirm_transition(): return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var tree := host.get_tree()
	var error: Error = tree.change_scene_to_file("res://scenes/lobby/lobby.tscn")
	if error != OK:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Could not leave Studio: " + error_string(error)
		return
	host._place_lifecycle.forget_recovery()
	GameState.selected_map_folder = ""
