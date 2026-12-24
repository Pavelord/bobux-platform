extends "res://scripts/place_editor/studio/studio_state.gd"
## Bobux Studio scene entry point. Controllers own behavior, while this file
## owns lifecycle, input dispatch, and the API used by plugins and tools.
## For edits, see the corresponding controller in place_editor/studio/.

var _navigation_controller := preload("res://scripts/place_editor/studio/navigation.gd").new(self)
var _mobile_controller := preload("res://scripts/place_editor/studio/mobile.gd").new(self)
var _selection_controller := preload("res://scripts/place_editor/studio/selection.gd").new(self)
var _edit_history_controller := preload("res://scripts/place_editor/studio/edit_history.gd").new(self)
var _play_snapshot_controller := preload("res://scripts/place_editor/studio/play_snapshot.gd").new(self)
var _parts_controller := preload("res://scripts/place_editor/studio/parts.gd").new(self)
var _gizmo_geometry_controller := preload("res://scripts/place_editor/studio/gizmo_geometry.gd").new(self)
var _gizmo_drag_controller := preload("res://scripts/place_editor/studio/gizmo_drag.gd").new(self)
var _workspace_controller := preload("res://scripts/place_editor/studio/workspace.gd").new(self)
var _console_controller := preload("res://scripts/place_editor/studio/console.gd").new(self)
var _ai_panel_controller := preload("res://scripts/place_editor/studio/ai_panel.gd").new(self)
var _ribbon_controller := preload("res://scripts/place_editor/studio/ribbon.gd").new(self)
var _menus_controller := preload("res://scripts/place_editor/studio/menus.gd").new(self)
var _test_controls_controller := preload("res://scripts/place_editor/studio/test_controls.gd").new(self)
var _help_controller := preload("res://scripts/place_editor/studio/help.gd").new(self)
var _authoring_controller := preload("res://scripts/place_editor/studio/authoring.gd").new(self)
var _script_tools_controller := preload("res://scripts/place_editor/studio/script_tools.gd").new(self)
var _documents_controller := preload("res://scripts/place_editor/studio/documents.gd").new(self)
var _explorer_dock_controller := preload("res://scripts/place_editor/studio/explorer_dock.gd").new(self)
var _toolbox_dock_controller := preload("res://scripts/place_editor/studio/toolbox_dock.gd").new(self)
var _local_assets_controller := preload("res://scripts/place_editor/studio/local_assets.gd").new(self)
var _ribbon_buttons_controller := preload("res://scripts/place_editor/studio/ribbon_buttons.gd").new(self)
var _play_session_controller := preload("res://scripts/place_editor/studio/play_session.gd").new(self)
var _play_character_controller := preload("res://scripts/place_editor/studio/play_character.gd").new(self)
var _play_scripts_controller := preload("res://scripts/place_editor/studio/play_scripts.gd").new(self)
var _operations_controller := preload("res://scripts/place_editor/studio/operations.gd").new(self)
var _grid_terrain_controller := preload("res://scripts/place_editor/studio/grid_terrain.gd").new(self)
var _appearance_controller := preload("res://scripts/place_editor/studio/appearance.gd").new(self)
var _place_files_controller := preload("res://scripts/place_editor/studio/place_files.gd").new(self)
var _place_lifecycle := preload("res://scripts/place_editor/studio/place_lifecycle.gd").new(self)
var _local_ai_workbench := preload("res://scripts/place_editor/studio/ai_workbench_local.gd").new(self)
var _rbxl_import_controller := preload("res://scripts/place_editor/studio/rbxl_import.gd").new(self)
var _insert_object_controller := preload("res://scripts/place_editor/studio/insert_object.gd").new(self)
var _ai_actions_controller := preload("res://scripts/place_editor/studio/ai_actions.gd").new(self)
var _prefabs_controller := preload("res://scripts/place_editor/studio/prefabs.gd").new(self)
var _ai_components_controller := preload("res://scripts/place_editor/studio/ai_components.gd").new(self)
var _script_editor_controller := preload("res://scripts/place_editor/studio/script_editor.gd").new(self)
var _toolbox_browser_controller := preload("res://scripts/place_editor/studio/toolbox_browser.gd").new(self)
var _model_assets_controller := preload("res://scripts/place_editor/studio/model_assets.gd").new(self)
var _explorer_tree_controller := preload("res://scripts/place_editor/studio/explorer_tree.gd").new(self)
var _inspector_controller := preload("res://scripts/place_editor/studio/inspector.gd").new(self)
var _atmosphere_controller := preload("res://scripts/place_editor/studio/atmosphere.gd").new(self)
var _manifest_preview_controller := preload("res://scripts/place_editor/studio/manifest_preview.gd").new(self)
var _block_colors_controller := preload("res://scripts/place_editor/studio/block_colors.gd").new(self)
var _place_assets_controller := preload("res://scripts/place_editor/studio/place_assets.gd").new(self)
var _runtime_objects_controller := preload("res://scripts/place_editor/studio/runtime_objects.gd").new(self)
var _map_files_controller := preload("res://scripts/place_editor/studio/map_files.gd").new(self)
var _part_materials_controller := preload("res://scripts/place_editor/studio/part_materials.gd").new(self)

func _ready() -> void:
	_place_lifecycle.install_quit_guard()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	preload("res://addons/roblox_studio/studio_chrome_theme.gd").install(self)
	if not camera:
		camera = Camera3D.new()
		placement_parent.get_parent().add_child(camera)
		camera.position.y = 5.0
		camera.position.z = 10.0
	_reset_studio_camera_interpolation()

	_build_main_white_layout()
	_setup_studio_layout.call_deferred()
	LuaScriptEngine.script_message.connect(_on_lua_script_message)
	LuaScriptEngine.default_loading_screen_removed.connect(_on_script_default_loading_removed)
	_setup_roblox_data_model()
	_build_explorer_panel()
	_build_inspector_panel()
	_setup_rbxl_import_dialog()
	_create_selection_highlight()
	_create_transform_gizmo()

	var requested: Variant = get_tree().get_meta(GameState.STUDIO_NEW_PLACE, {})
	if get_tree().has_meta(GameState.STUDIO_NEW_PLACE): get_tree().remove_meta(GameState.STUDIO_NEW_PLACE)
	var creation: Dictionary = requested if requested is Dictionary and requested.get("data") is Dictionary else {}
	var play_return: Dictionary = GameState.place_playtest
	# Open a previously saved document, or consume an in-memory template.
	if creation.is_empty() and not GameState.selected_map_folder.is_empty():
		current_map_folder = GameState.selected_map_folder
		var meta_path := current_map_folder + "/meta.json"
		if FileAccess.file_exists(meta_path):
			var f := FileAccess.open(meta_path, FileAccess.READ)
			if f:
				var json := JSON.new()
				if json.parse(f.get_as_text()) == OK:
					current_map_name = json.data.get("name", "Untitled Place")
				f.close()

	if not creation.is_empty():
		current_map_name = _normalize_map_name(str(creation.get("name", "")))
		await _load_map_document(creation.data, "")
	elif current_map_folder != "":
		# Opening from Develop must not paint a second grid over a place.
		# Workspace already created the hidden guide; Show Grid recalculates
		# its spacing from the loaded place's stud scale when requested.
		await _load_map_from_folder(current_map_folder)
		# Check if icon already exists (user may have set a custom one)
		if FileAccess.file_exists(current_map_folder + "/icon.png"):
			custom_icon_set = true
	if not play_return.is_empty():
		current_map_folder = str(play_return.get("source_folder", current_map_folder))
		_place_file = str(play_return.get("file", ""))
		_place_file_folder = current_map_folder
		GameState.selected_map_folder = current_map_folder
		GameState.place_playtest = {}
	_refresh_studio_title_text()

	# If no blocks loaded, create a default baseplate as a studio_parts object
	var has_blocks := not _get_editor_parts().is_empty()
	if not has_blocks and current_map_folder.is_empty() and creation.is_empty() and play_return.is_empty():
		await _create_default_baseplate()
	undo_history.clear()
	redo_history.clear()
	_commit_editor_history("Initial", false)
	_place_lifecycle.start_document(
		str(creation.get("template_source", play_return.get("template_source", _load_map_meta(current_map_folder).get("template_source", "")))),
		bool(play_return.get("dirty", false)), str(play_return.get("recovery_token", "")))
	_setup_mobile_studio_controls()
	_setup_studio_autosave()
	_open_requested_animation_draft.call_deferred()


func _open_requested_animation_draft() -> void:
	const Index := preload("res://addons/roblox_studio/studio_animation_draft_index.gd")
	var tree := get_tree()
	if tree == null or not tree.has_meta(Index.HANDOFF): return
	var request: Variant = tree.get_meta(Index.HANDOFF)
	tree.remove_meta(Index.HANDOFF)
	if not request is Dictionary or str(request.get("folder", "")) != current_map_folder: return
	var resolved := Index.resolve(self, request.get("entry"))
	if resolved.is_empty():
		if toolbar_status_label:
			toolbar_status_label.text = "Draft preview unavailable. This place needs a compatible character rig."
		return
	_set_editor_selection([resolved.rig])
	preload("res://addons/roblox_studio/studio_r6_clip_editor.gd").new().open(self, resolved.asset)


func _exit_tree() -> void:
	_local_ai_workbench._close()
	_place_lifecycle.restore_quit_guard()
	viewport_capture.stop(false)
	if current_editor_tool=="color":preload("res://addons/roblox_studio/studio_color_paint.gd").reset_cursor(self)
	# Test snapshots are detached Nodes, so freeing the Studio alone does
	# not release their geometry/physics resources when the window closes.
	_release_detached_playtest_roots(_studio_playtest_pending_roots)
	_release_detached_playtest_roots(studio_playtest_snapshot.get("scene_roots", []))
	studio_playtest_snapshot.clear()

func _process(delta: float) -> void:
	preload("res://addons/roblox_studio/studio_color_paint.gd").update_cursor(self)
	_process_movement(delta)
	_update_selection_highlight()
	_update_transform_gizmo()

func _notification(what: int) -> void:
	if not is_inside_tree(): return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_place_lifecycle.request_app_close.call_deferred()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_place_files_controller._on_back_pressed.call_deferred()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		ViewportDrag.cancel(self)
		_navigation_controller.cancel_orbit()
		_navigation_controller.cancel_pan()
		_navigation_controller.cancel_look()

func _input(event: InputEvent) -> void:
	if _place_lifecycle.deciding: return
	if _navigation_controller.interrupt_pan(event):
		get_viewport().set_input_as_handled()
		return
	if _navigation_controller.interrupt_look(event):
		get_viewport().set_input_as_handled()
		return
	if is_gizmo_dragging or is_box_selecting or is_orbit_dragging:
		if not is_orbit_dragging and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			ViewportDrag.cancel(self)
			get_viewport().set_input_as_handled()
			return
		# A release over another dock must not leave the gesture latched.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if is_instance_valid(viewport_container_node) and not viewport_container_node.get_global_rect().has_point(event.position):
				if is_orbit_dragging:
					_navigation_controller.cancel_orbit()
				else:
					ViewportDrag.release(self)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventKey and _test_controls_controller.handle_shortcut(event):
		get_viewport().set_input_as_handled()
		return
	# Resolve Explorer commands before Tree's built-in incremental search.
	if event is InputEventKey and not studio_playtest_active and _handle_explorer_keyboard_shortcut(event):
		get_viewport().set_input_as_handled()
		return
	if not studio_playtest_active or not is_instance_valid(studio_inventory_controller) or _is_text_input_focused():
		return
	# CanvasLayer lives in the embedded viewport. Route game shortcuts before
	# editor focus navigation consumes Tab or prevents the viewport receiving it.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("interact") and preload("res://addons/roblox_runtime/roblox_interaction_runtime.gd").activate_nearest_prompt(placement_parent, studio_playtest_player, LuaScriptEngine):
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_TAB, KEY_QUOTELEFT, KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]:
			studio_inventory_controller._unhandled_input(event)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not is_inside_tree() or _place_lifecycle.deciding:
		return
	# While Test is running the player camera and character own viewport input.
	# Returning without marking the event handled still lets the CharacterBody3D
	# receive it, while preventing editor selection/orbit from running underneath.
	if studio_playtest_active:
		return
	var text_input_focused := _is_text_input_focused()
	if event is InputEventKey:
		if StudioEdit.shortcut(self, event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and not text_input_focused and _navigation_controller.pan_input(event, true):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if _navigation_controller.look_button(event, true):
				get_viewport().set_input_as_handled()
			return
		if is_instance_valid(viewport_container_node) and not viewport_container_node.get_global_rect().has_point(get_viewport().get_mouse_position()):
			return

		if text_input_focused:
			return

		# The embedded SubViewport normally receives this through gui_input. Keep
		# an unhandled-input path as well for platform/window configurations where
		# Godot forwards the click directly to the scene root.
		if _handle_terrain_viewport_input(event):
			get_viewport().set_input_as_handled()
			return

		if event.button_index == MOUSE_BUTTON_LEFT and (event.alt_pressed or is_orbit_dragging) and not (is_gizmo_dragging or is_box_selecting):
			_navigation_controller.orbit_button(event, _get_studio_mouse_position())
			return

		if event.button_index == MOUSE_BUTTON_LEFT and not is_dragging:
			if not _ribbon_controller.part_key.is_empty() and StudioEdit.handle_part_key(self, event, _get_studio_mouse_position()):
				get_viewport().set_input_as_handled()
				return
			if preload("res://addons/roblox_studio/studio_color_paint.gd").handle(self,event,_get_studio_mouse_position()):
				get_viewport().set_input_as_handled()
				return
			if event.pressed:
				if current_shape == "Select":
					ViewportDrag.press(self, _get_studio_mouse_position(), event.ctrl_pressed or event.shift_pressed)
				else:
					_attempt_placement()
			else:
				ViewportDrag.release(self)
			return

	if event is InputEventMouseMotion:
		if _handle_terrain_viewport_input(event):
			get_viewport().set_input_as_handled()
			return
		if is_dragging:
			_navigation_controller.look_motion(event.relative)
			get_viewport().set_input_as_handled()
		elif is_orbit_dragging:
			_apply_studio_orbit_delta(event.relative)
		elif is_gizmo_dragging or is_box_selecting:
			ViewportDrag.motion(self, _get_studio_mouse_position())
		return


func _handle_explorer_keyboard_shortcut(event: InputEvent) -> bool:
	return StudioEdit.explorer_shortcut(self, event)

# Navigation
func _process_movement(delta: float) -> void: _navigation_controller._process_movement(delta)
func _reset_studio_camera_interpolation() -> void: _navigation_controller._reset_studio_camera_interpolation()
func _apply_camera_look_delta(relative: Vector2) -> void: _navigation_controller._apply_camera_look_delta(relative)
func _look_studio_camera_at(target: Vector3, up: Vector3 = Vector3.UP) -> void: _navigation_controller._look_studio_camera_at(target, up)
func _begin_studio_orbit() -> void: _navigation_controller._begin_studio_orbit()
func _apply_studio_orbit_delta(relative: Vector2) -> void: _navigation_controller._apply_studio_orbit_delta(relative)
func _set_studio_mouse_from_viewport_container(local_position: Vector2) -> void: _navigation_controller._set_studio_mouse_from_viewport_container(local_position)
func _get_studio_mouse_position() -> Vector2: return _navigation_controller._get_studio_mouse_position()
func _on_studio_viewport_gui_input(event: InputEvent) -> void: _navigation_controller._on_studio_viewport_gui_input(event)
func _handle_terrain_viewport_input(event: InputEvent) -> bool: return _navigation_controller._handle_terrain_viewport_input(event)
func _terrain_brush_world_position() -> Vector3: return _navigation_controller._terrain_brush_world_position()
func _focus_camera_on_selection() -> void: _navigation_controller._focus_camera_on_selection()
func _reset_studio_camera() -> void: _navigation_controller._reset_studio_camera()
func _zoom_camera_to_mouse(zoom_in: bool, viewport_position: Vector2) -> void: _navigation_controller._zoom_camera_to_mouse(zoom_in, viewport_position)
func _set_studio_axis_view(direction: Vector3) -> void: _navigation_controller._set_studio_axis_view(direction)

# Mobile
func _setup_mobile_studio_controls() -> void: _mobile_controller._setup_mobile_studio_controls()
func _is_mobile_studio_runtime() -> bool: return _mobile_controller._is_mobile_studio_runtime()
func _on_mobile_studio_joystick_input(event: InputEvent) -> void: _mobile_controller._on_mobile_studio_joystick_input(event)
func _update_mobile_studio_joystick(local_position: Vector2) -> void: _mobile_controller._update_mobile_studio_joystick(local_position)
func _reset_mobile_studio_joystick() -> void: _mobile_controller._reset_mobile_studio_joystick()
func _on_mobile_studio_look_input(event: InputEvent) -> void: _mobile_controller._on_mobile_studio_look_input(event)
func _handle_mobile_studio_viewport_input(event: InputEvent) -> bool: return _mobile_controller._handle_mobile_studio_viewport_input(event)
func _toggle_mobile_studio_panel(window_name: String) -> void: _mobile_controller._toggle_mobile_studio_panel(window_name)
func _apply_mobile_studio_layout() -> void: _mobile_controller._apply_mobile_studio_layout()
func _make_mobile_round_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat: return _mobile_controller._make_mobile_round_style(fill, border, radius)

# Selection
func _is_text_input_focused() -> bool: return _selection_controller._is_text_input_focused()
func _get_editor_parts() -> Array[Node3D]: return _selection_controller._get_editor_parts()
func _collect_editor_parts_recursive(root: Node, out_parts: Array[Node3D]) -> void: _selection_controller._collect_editor_parts_recursive(root, out_parts)
func _set_selection(blocks: Array) -> void: _selection_controller._set_selection(blocks)
func _set_editor_selection(nodes: Array) -> void: _selection_controller._set_editor_selection(nodes)
func _clear_selection() -> void: _selection_controller._clear_selection()
func _select_all_blocks() -> void: _selection_controller._select_all_blocks()
func _delete_selected_blocks() -> void: _selection_controller._delete_selected_blocks()
func _copy_selected_blocks() -> void: _selection_controller._copy_selected_blocks()
func _duplicate_selected_blocks() -> void: _selection_controller._duplicate_selected_blocks()
func _paste_clipboard_blocks() -> void: _selection_controller._paste_clipboard_blocks()
func _update_selection_status() -> void: _selection_controller._update_selection_status()
func _begin_box_selection(start_pos: Vector2, pending_block: Node3D = null, additive: bool = false) -> void: _selection_controller._begin_box_selection(start_pos, pending_block, additive)
func _complete_box_selection() -> void: _selection_controller._complete_box_selection()
func _apply_click_selection(block: Node3D, additive: bool) -> void: _selection_controller._apply_click_selection(block, additive)
func _update_selection_box_visual() -> void: _selection_controller._update_selection_box_visual()
func _clear_selection_box_visual() -> void: _selection_controller._clear_selection_box_visual()
func _get_block_screen_rect(block: Node3D) -> Variant: return _selection_controller._get_block_screen_rect(block)
func _get_node_world_center(node: Node3D) -> Vector3: return _selection_controller._get_node_world_center(node)
func _get_node_world_corners(node: Node3D) -> Array[Vector3]: return _selection_controller._get_node_world_corners(node)
func _get_aabb_world_corners(node: Node3D, aabb: AABB) -> Array[Vector3]: return _selection_controller._get_aabb_world_corners(node, aabb)
func _get_ray_intersection(collision_mask: int = SELECTION_RAY_MASK, at_position:Variant=null) -> Dictionary: return _selection_controller._get_ray_intersection(collision_mask, at_position)
func _get_block_from_ray_result(result: Dictionary) -> Node3D: return _selection_controller._get_block_from_ray_result(result)
func _get_gizmo_handle_from_ray_result(result: Dictionary) -> Node3D: return _selection_controller._get_gizmo_handle_from_ray_result(result)
func _try_select_block() -> bool: return _selection_controller._try_select_block()
func _select_block(block: Node3D) -> void: _selection_controller._select_block(block)
func _build_selection_overlay() -> void: _selection_controller._build_selection_overlay()
func _create_selection_highlight() -> void: _selection_controller._create_selection_highlight()
func _sync_selection_highlight_instances() -> void: _selection_controller._sync_selection_highlight_instances()
func _update_selection_highlight() -> void: _selection_controller._update_selection_highlight()

# Edit history
func _serialize_block_for_clipboard(block: Node3D, deep_properties: bool = true, keep_property_record: bool = false) -> Dictionary: return _edit_history_controller._serialize_block_for_clipboard(block, deep_properties, keep_property_record)
func _create_block_from_clipboard(block_data: Dictionary, paste_offset: Vector3, preserve_original_name: bool = false) -> MeshInstance3D: return _edit_history_controller._create_block_from_clipboard(block_data, paste_offset, preserve_original_name)
func _make_unique_block_copy_name(original_name: String) -> String: return _edit_history_controller._make_unique_block_copy_name(original_name)
func _vector3_from_variant(value: Variant, fallback: Vector3) -> Vector3: return _edit_history_controller._vector3_from_variant(value, fallback)
func _capture_editor_snapshot(label: String) -> Dictionary: return _edit_history_controller._capture_editor_snapshot(label)
func _capture_import_history(on_disk: bool = false) -> Dictionary: return await _edit_history_controller._capture_import_history(on_disk)
func _commit_editor_history(label: String, clear_redo: bool = true) -> void: _edit_history_controller._commit_editor_history(label, clear_redo)
func _append_editor_history(snapshot: Dictionary, clear_redo: bool = true) -> void: _edit_history_controller._append_editor_history(snapshot, clear_redo)
func _append_deleted_instance_history(changes: Array, refs: Dictionary, manifest_entries: Dictionary) -> void: _edit_history_controller._append_deleted_instance_history(changes, refs, manifest_entries)
func _restore_editor_snapshot(snapshot: Dictionary) -> bool: return await _edit_history_controller._restore_editor_snapshot(snapshot)
func _undo_editor_action() -> void: await _edit_history_controller._undo_editor_action()
func _redo_editor_action() -> void: await _edit_history_controller._redo_editor_action()

# Play snapshot
func _capture_playtest_scene_snapshot_async(label: String, playtest_generation: int) -> Dictionary: return await _play_snapshot_controller._capture_playtest_scene_snapshot_async(label, playtest_generation)
func _capture_playtest_branch(source: Node, compact: bool, archive: ImportHistoryFile = null) -> Variant: return _play_snapshot_controller._capture_playtest_branch(source, compact, archive)
func _release_detached_playtest_roots(roots: Array) -> void: _play_snapshot_controller._release_detached_playtest_roots(roots)
func _prepare_playtest_snapshot_metadata(copy: Node, source: Node = null) -> void: _play_snapshot_controller._prepare_playtest_snapshot_metadata(copy, source)
func _restore_playtest_scene_snapshot(snapshot: Dictionary) -> void: await _play_snapshot_controller._restore_playtest_scene_snapshot(snapshot)

# Parts
func _attempt_placement() -> void: _parts_controller._attempt_placement()
func _get_shape_support_distance(shape_name: String, surface_normal: Vector3) -> float: return _parts_controller._get_shape_support_distance(shape_name, surface_normal)
func _attempt_deletion() -> void: _parts_controller._attempt_deletion()
func _place_block(pos: Vector3) -> void: _parts_controller._place_block(pos)
func _build_block_instance(shape_name: String, color: Color, material_type: String, transparency: float, can_collide: bool, block_name: String) -> MeshInstance3D: return _parts_controller._build_block_instance(shape_name, color, material_type, transparency, can_collide, block_name)
func _build_imported_block_instance(shape_name: String, color: Color, material_type: String, transparency: float, can_collide: bool, block_name: String, share_geometry: bool = false) -> MeshInstance3D: return _parts_controller._build_imported_block_instance(shape_name, color, material_type, transparency, can_collide, block_name, share_geometry)
func _create_mesh_for_shape(shape_name: String) -> Mesh: return _parts_controller._create_mesh_for_shape(shape_name)
func _create_collision_for_shape(shape_name: String) -> Shape3D: return _parts_controller._create_collision_for_shape(shape_name)
func _create_material(color: Color, mat_type: String, transparency: float = 0.0) -> StandardMaterial3D: return _parts_controller._create_material(color, mat_type, transparency)
func _get_default_block_scale(shape_name: String) -> Vector3: return _parts_controller._get_default_block_scale(shape_name)
func _get_block_shape(block: Node3D) -> String: return _parts_controller._get_block_shape(block)
func _rebuild_block_helpers(block: MeshInstance3D, mesh_shapes: Dictionary = {}) -> void: _parts_controller._rebuild_block_helpers(block, mesh_shapes)
func _rebuild_body_shape(block: MeshInstance3D, body_name: String, disabled: bool, mesh_shape: Shape3D = null) -> void: _parts_controller._rebuild_body_shape(block, body_name, disabled, mesh_shape)
func _refresh_special_block_visuals(block: MeshInstance3D) -> void: _parts_controller._refresh_special_block_visuals(block)
func _update_block_collision(block: Node3D, mesh_shapes: Dictionary = {}) -> void: _parts_controller._update_block_collision(block, mesh_shapes)
func _configure_studio_water_volume(block: MeshInstance3D) -> void: _parts_controller._configure_studio_water_volume(block)
func _create_spawn_decal_node(block_scale: Vector3) -> Sprite3D: return _parts_controller._create_spawn_decal_node(block_scale)
func _apply_collision_shape_size(shape: Shape3D, shape_name: String) -> void: _parts_controller._apply_collision_shape_size(shape, shape_name)

# Gizmo geometry
func _create_transform_gizmo() -> void: _gizmo_geometry_controller._create_transform_gizmo()
func _create_gizmo_handle(mode: String, axis: String, color: Color, direction_sign: int = 1) -> Node3D: return _gizmo_geometry_controller._create_gizmo_handle(mode, axis, color, direction_sign)
func _update_transform_gizmo() -> void: _gizmo_geometry_controller._update_transform_gizmo()

# Gizmo drag
func _begin_gizmo_drag(gizmo_handle: Node3D, start_position:Variant=null) -> void: _gizmo_drag_controller._begin_gizmo_drag(gizmo_handle, start_position)
func _begin_transform_drag(mode: String, axis: String, axis_sign: int, start_position: Variant = null, grab_point: Variant = null) -> void: _gizmo_drag_controller._begin_transform_drag(mode, axis, axis_sign, start_position, grab_point)
func _update_gizmo_drag(mouse_position: Vector2) -> void: _gizmo_drag_controller._update_gizmo_drag(mouse_position)
func _end_gizmo_drag() -> void: _gizmo_drag_controller._end_gizmo_drag()
func _cancel_gizmo_drag() -> void: _gizmo_drag_controller._cancel_gizmo_drag()
func _get_gizmo_targets() -> Array[Node3D]: return _gizmo_drag_controller._get_gizmo_targets()
func _get_valid_selected_blocks() -> Array[Node3D]: return _gizmo_drag_controller._get_valid_selected_blocks()
func _selection_has_locked_parts() -> bool: return _gizmo_drag_controller._selection_has_locked_parts()
func _get_selection_pivot() -> Vector3: return _gizmo_drag_controller._get_selection_pivot()
func _get_axis_vector(axis: String) -> Vector3: return _gizmo_drag_controller._get_axis_vector(axis)
func _get_selection_gizmo_basis() -> Basis: return _gizmo_drag_controller._get_selection_gizmo_basis()
func _get_axis_rotation_degrees(axis: String) -> Vector3: return _gizmo_drag_controller._get_axis_rotation_degrees(axis)
func _get_ring_rotation_degrees(axis: String) -> Vector3: return _gizmo_drag_controller._get_ring_rotation_degrees(axis)
func _get_ring_pick_point(axis: String, angle: float) -> Vector3: return _gizmo_drag_controller._get_ring_pick_point(axis, angle)
func _get_axis_component(value: Vector3, axis: String) -> float: return _gizmo_drag_controller._get_axis_component(value, axis)
func _with_axis_component(value: Vector3, axis: String, axis_value: float) -> Vector3: return _gizmo_drag_controller._with_axis_component(value, axis, axis_value)
func _get_mouse_plane_intersection(mouse_position: Vector2, plane: Plane): return _gizmo_drag_controller._get_mouse_plane_intersection(mouse_position, plane)
func _make_axis_drag_plane(axis_world: Vector3, pivot: Vector3) -> Plane: return _gizmo_drag_controller._make_axis_drag_plane(axis_world, pivot)
func _make_rotation_drag_plane(axis_world: Vector3, pivot: Vector3) -> Plane: return _gizmo_drag_controller._make_rotation_drag_plane(axis_world, pivot)
func _signed_angle_around_axis(from_vector: Vector3, to_vector: Vector3, axis: Vector3) -> float: return _gizmo_drag_controller._signed_angle_around_axis(from_vector, to_vector, axis)

# Workspace
func _build_main_white_layout() -> void: _workspace_controller._build_main_white_layout()
func _setup_studio_layout() -> void: _workspace_controller._setup_studio_layout()
func _build_properties_dock(parent: Control) -> VBoxContainer: return _workspace_controller._build_properties_dock(parent)
func _studio_panel_style(fill: Color, border: Color, border_width: int = 1, radius: int = 0) -> StyleBoxFlat: return _workspace_controller._studio_panel_style(fill, border, border_width, radius)
func _studio_line_edit_style() -> StyleBoxFlat: return _workspace_controller._studio_line_edit_style()
func _add_dock_float_button(header: HBoxContainer, key: String) -> void: _workspace_controller._add_dock_float_button(header, key)
func _toggle_floating_dock(key: String) -> void: _workspace_controller._toggle_floating_dock(key)
func _set_tool_window_visible(window_name: String, visible: bool) -> void: _workspace_controller._set_tool_window_visible(window_name, visible)
func _toggle_tool_window(window_name: String) -> void: _workspace_controller._toggle_tool_window(window_name)

# Console
func _build_command_bar() -> void: _console_controller._build_command_bar()
func _execute_command_bar(source: String) -> void: _console_controller._execute_command_bar(source)
func _focus_command_bar() -> void: _console_controller._focus_command_bar()
func _open_output_panel() -> void: _console_controller._open_output_panel()

# Ai panel
func _show_studio_ai_window() -> void: _ai_panel_controller._show_studio_ai_window()
func _request_and_apply_studio_ai() -> void: await _ai_panel_controller._request_and_apply_studio_ai()
func _build_studio_ai_context(query: String = "") -> Dictionary: return _ai_panel_controller._build_studio_ai_context(query)
func _vector3_to_array(value: Vector3) -> Array: return _ai_panel_controller._vector3_to_array(value)
func _build_studio_ai_dock_chat() -> Control: return _ai_panel_controller._build_studio_ai_dock_chat()

# Ribbon
func _build_toolbar_white() -> void: _ribbon_controller._build_toolbar_white()
func _on_ribbon_tab_pressed(tab_name: String) -> void: _ribbon_controller._on_ribbon_tab_pressed(tab_name)
func _populate_script_ribbon() -> void: _ribbon_controller._populate_script_ribbon()
func _style_toolbar_button(button: Button, active: bool) -> void: _ribbon_controller._style_toolbar_button(button, active)
func _refresh_toolbar_states() -> void: _ribbon_controller._refresh_toolbar_states()
func _refresh_part_flags() -> void: _ribbon_controller._refresh_part_flags()
func _set_shape(shape_name: String) -> void: _ribbon_controller._set_shape(shape_name)
func _set_transform_mode(mode_name: String) -> void: _ribbon_controller._set_transform_mode(mode_name)

# Menus
func _build_studio_menu_bar() -> void: _menus_controller._build_studio_menu_bar()
func _refresh_studio_menu_state(popup: PopupMenu) -> void: _menus_controller._refresh_studio_menu_state(popup)
func _style_studio_popup(popup: PopupMenu) -> void: _menus_controller._style_studio_popup(popup)
func _on_studio_menu_action(id: int, _menu_name: String = "") -> void: _menus_controller._on_studio_menu_action(id, _menu_name)
func _set_studio_menu_item_checked(menu_name: String, id: int, checked: bool) -> void: _menus_controller._set_studio_menu_item_checked(menu_name, id, checked)
func _studio_viewport_center() -> Vector2: return _menus_controller._studio_viewport_center()

# Test controls
func _build_native_test_controls() -> HBoxContainer: return _test_controls_controller._build_native_test_controls()
func _refresh_studio_test_control_states() -> void: _test_controls_controller._refresh_studio_test_control_states()
func _set_studio_playtest_ui_locked(locked: bool) -> void: _test_controls_controller._set_studio_playtest_ui_locked(locked)
func _on_studio_test_control_pressed(action_name: String) -> void: _test_controls_controller._on_studio_test_control_pressed(action_name)
func _capture_studio_viewport() -> void: _test_controls_controller._capture_studio_viewport()

# Help
func _open_studio_architecture_guide() -> void: _help_controller._open_studio_architecture_guide()
func _open_studio_user_guide() -> void: _help_controller._open_studio_user_guide()
func _show_studio_about_dialog() -> void: _help_controller._show_studio_about_dialog()

# Authoring
func _open_uniform_scale_dialog() -> void: _authoring_controller._open_uniform_scale_dialog()
func _scale_selection_uniformly(factor: float) -> void: _authoring_controller._scale_selection_uniformly(factor)
func _get_selected_editor_node() -> Node: return _authoring_controller._get_selected_editor_node()
func _get_selected_character_root() -> Node3D: return _authoring_controller._get_selected_character_root()
func _ensure_character_humanoid(character: Node3D) -> Node: return _authoring_controller._ensure_character_humanoid(character)
func _open_avatar_settings_dialog() -> void: _authoring_controller._open_avatar_settings_dialog()
func _setup_selected_character() -> void: _authoring_controller._setup_selected_character()
func _insert_accessory_container() -> void: _authoring_controller._insert_accessory_container()
func _adapt_selected_character() -> void: _authoring_controller._adapt_selected_character()
func _open_clip_editor() -> void: _authoring_controller._open_clip_editor()
func _ensure_starter_screen_gui() -> Node: return _authoring_controller._ensure_starter_screen_gui()
func _insert_gui_instance(roblox_class: String) -> void: _authoring_controller._insert_gui_instance(roblox_class)
func _focus_selected_gui_properties() -> void: _authoring_controller._focus_selected_gui_properties()
func _insert_effect_for_selection() -> void: _authoring_controller._insert_effect_for_selection()
func _insert_attachment_for_selection() -> void: _authoring_controller._insert_attachment_for_selection()
func _insert_constraint_for_selection() -> void: _authoring_controller._insert_constraint_for_selection()
func _weld_selected_blocks() -> void: _authoring_controller._weld_selected_blocks()
func _align_selected_blocks() -> void: _authoring_controller._align_selected_blocks()
func _toggle_selected_lock() -> void: _authoring_controller._toggle_selected_lock()
func _open_plugin_manager_dialog() -> void: _authoring_controller._open_plugin_manager_dialog()
func _open_plugins_folder() -> void: _authoring_controller._open_plugins_folder()
func _toggle_grid_from_ribbon() -> void: _authoring_controller._toggle_grid_from_ribbon()
func _toggle_colliders_from_ribbon() -> void: _authoring_controller._toggle_colliders_from_ribbon()
func _place_shape_from_ribbon(shape_name: String) -> void: _authoring_controller._place_shape_from_ribbon(shape_name)
func _get_editor_drop_position(distance: float = 10.0, use_viewport_center: bool = true) -> Vector3: return _authoring_controller._get_editor_drop_position(distance, use_viewport_center)
func _get_position_snap_step() -> float: return _authoring_controller._get_position_snap_step()
func _open_terrain_panel_popup() -> void: _authoring_controller._open_terrain_panel_popup()
func _activate_terrain_brush_tool() -> void: _authoring_controller._activate_terrain_brush_tool()
func _record_terrain_history(label: String, before: Dictionary, after: Dictionary) -> void: _edit_history_controller._record_terrain_history(label, before, after)
func _insert_character_placeholder() -> void: _authoring_controller._insert_character_placeholder()
func _insert_gui_placeholder() -> void: _authoring_controller._insert_gui_placeholder()
func _insert_script_from_ribbon() -> void: _authoring_controller._insert_script_from_ribbon()
func _insert_script_class_from_ribbon(script_class: String) -> void: _authoring_controller._insert_script_class_from_ribbon(script_class)
func _open_studio_script_library() -> void: _authoring_controller._open_studio_script_library()
func _group_selected_blocks() -> void: _authoring_controller._group_selected_blocks()
func _ungroup_selected_models() -> void: _authoring_controller._ungroup_selected_models()
func _set_selected_locked(locked: bool) -> void: _authoring_controller._set_selected_locked(locked)
func _set_selected_anchored(anchored: bool) -> void: _authoring_controller._set_selected_anchored(anchored)
func _toggle_selected_can_collide() -> void: _authoring_controller._toggle_selected_can_collide()
func _toggle_selected_anchor() -> void: _authoring_controller._toggle_selected_anchor()

# Script tools
func _get_active_script_tab() -> Control: return _script_tools_controller._get_active_script_tab()
func _find_code_edit(root: Node) -> CodeEdit: return _script_tools_controller._find_code_edit(root)
func _find_output_log(root: Node) -> RichTextLabel: return _script_tools_controller._find_output_log(root)
func _script_history_back() -> void: _script_tools_controller._script_history_back()
func _script_history_forward() -> void: _script_tools_controller._script_history_forward()
func _format_active_script() -> void: _script_tools_controller._format_active_script()
func _find_in_active_script() -> void: _script_tools_controller._find_in_active_script()
func _go_to_line_in_active_script() -> void: _script_tools_controller._go_to_line_in_active_script()
func _toggle_active_script_breakpoint() -> void: _script_tools_controller._toggle_active_script_breakpoint()
func _analyze_active_script() -> void: _script_tools_controller._analyze_active_script()
func _show_find_dialog(code_edit: CodeEdit) -> void: _script_tools_controller._show_find_dialog(code_edit)
func _show_replace_dialog(code_edit: CodeEdit) -> void: _script_tools_controller._show_replace_dialog(code_edit)
func _show_goto_line_dialog(code_edit: CodeEdit) -> void: _script_tools_controller._show_goto_line_dialog(code_edit)
func _validate_script_now(code_edit: CodeEdit, console_text: RichTextLabel) -> void: _script_tools_controller._validate_script_now(code_edit, console_text)
func _validate_script_realtime(code_edit: CodeEdit, inst_id: int) -> void: _script_tools_controller._validate_script_realtime(code_edit, inst_id)
func _display_script_validation(code_edit: CodeEdit, validation: Dictionary) -> void: _script_tools_controller._display_script_validation(code_edit, validation)
func _set_script_focus_mode(enabled: bool) -> void: _script_tools_controller._set_script_focus_mode(enabled)
func _on_lua_script_message(context: Node, message: String, is_error: bool) -> void: _script_tools_controller._on_lua_script_message(context, message, is_error)
func _commit_script_editor_source(script_node: Node, source: String) -> void: _script_tools_controller._commit_script_editor_source(script_node, source)

# Documents
func _build_viewport_document_header(parent: VBoxContainer) -> void: _documents_controller._build_viewport_document_header(parent)
func _show_viewport_document() -> void: _documents_controller._show_viewport_document()
func _show_script_document(instance_id: int) -> void: _documents_controller._show_script_document(instance_id)
func _toggle_script_editor_window() -> void: _documents_controller._toggle_script_editor_window()
func _float_script_editor_window() -> void: _documents_controller._float_script_editor_window()
func _dock_script_editor_window() -> void: _documents_controller._dock_script_editor_window()
func _ensure_script_document_button(script_node: Node) -> Button: return _documents_controller._ensure_script_document_button(script_node)
func _refresh_document_tab_styles() -> void: _documents_controller._refresh_document_tab_styles()
func _refresh_studio_title_text() -> void: _documents_controller._refresh_studio_title_text()
func _sync_script_document_name(node: Node) -> void: _documents_controller._sync_script_document_name(node)
func _close_script_documents_under(root_node: Node) -> void: _documents_controller._close_script_documents_under(root_node)

# Explorer dock
func _build_explorer_dock() -> PanelContainer: return _explorer_dock_controller._build_explorer_dock()
func _set_explorer_collapsed_recursive(collapsed: bool) -> void: _explorer_dock_controller._set_explorer_collapsed_recursive(collapsed)
func _show_explorer_context_menu(item: TreeItem, pos: Vector2) -> void: _explorer_dock_controller._show_explorer_context_menu(item, pos)
func _on_explorer_tree_button_clicked(item: TreeItem, _column: int, button_id: int, _mouse_button_index: int) -> void: _explorer_dock_controller._on_explorer_tree_button_clicked(item, _column, button_id, _mouse_button_index)
func _explorer_can_drop_data(at_position: Vector2, data: Variant) -> bool: return _explorer_dock_controller._explorer_can_drop_data(at_position, data)
func _explorer_drop_data(at_position: Vector2, data: Variant) -> void: _explorer_dock_controller._explorer_drop_data(at_position, data)
func _rename_item_dialog(node: Node) -> void: _explorer_dock_controller._rename_item_dialog(node)
func _delete_node(node: Node) -> void: _explorer_dock_controller._delete_node(node)

# Toolbox dock
func _build_toolbox_dock() -> PanelContainer: return _toolbox_dock_controller._build_toolbox_dock()
func _get_toolbox_entries(category: String) -> Array[Dictionary]: return _toolbox_dock_controller._get_toolbox_entries(category)
func _studio_model_identity(entry: Dictionary) -> String: return _toolbox_dock_controller._studio_model_identity(entry)
func _resolve_toolbox_model_thumbnail(entry: Dictionary) -> String: return _toolbox_dock_controller._resolve_toolbox_model_thumbnail(entry)
func _activate_toolbox_entry(entry: Dictionary) -> void: _toolbox_dock_controller._activate_toolbox_entry(entry)

# Local assets
func _insert_local_mesh_asset(path: String) -> void: _local_assets_controller._insert_local_mesh_asset(path)
func _collect_mesh_instances(root: Node, result: Array[MeshInstance3D]) -> void: _local_assets_controller._collect_mesh_instances(root, result)
func _insert_local_image_asset(path: String) -> void: _local_assets_controller._insert_local_image_asset(path)
func _insert_local_audio_asset(path: String) -> void: _local_assets_controller._insert_local_audio_asset(path)
func _insert_local_video_asset(path: String) -> void: _local_assets_controller._insert_local_video_asset(path)
func _open_assets_dialog() -> void: _local_assets_controller._open_assets_dialog()
func _on_assets_dialog_item_activated(index: int, list: ItemList) -> void: _local_assets_controller._on_assets_dialog_item_activated(index, list)

# Ribbon buttons
func _create_studio_icon_button(icon_name: String, tooltip: String, minimum_size: Vector2) -> Button: return _ribbon_buttons_controller._create_studio_icon_button(icon_name, tooltip, minimum_size)
func _create_ribbon_group(title: String) -> VBoxContainer: return _ribbon_buttons_controller._create_ribbon_group(title)
func _add_to_ribbon_group(group: VBoxContainer, control: Control) -> void: _ribbon_buttons_controller._add_to_ribbon_group(group, control)
func _create_ribbon_button(text: String, width: float, accent_color := Color(0.29, 0.29, 0.29)) -> Button: return _ribbon_buttons_controller._create_ribbon_button(text, width, accent_color)
func _set_ribbon_button_content_visual(button: Button, icon_color: Color, text_color: Color) -> void: _ribbon_buttons_controller._set_ribbon_button_content_visual(button, icon_color, text_color)
func _get_ribbon_button_label(button: Button) -> String: return _ribbon_buttons_controller._get_ribbon_button_label(button)
func _get_ribbon_icon_color(label: String, active: bool) -> Color: return _ribbon_buttons_controller._get_ribbon_icon_color(label, active)
func _get_toolbar_icon(name: String, color: Color) -> Texture2D: return _ribbon_buttons_controller._get_toolbar_icon(name, color)
func _style_white_button(btn: Button, border_color := Color(0.8, 0.8, 0.8)) -> void: _ribbon_buttons_controller._style_white_button(btn, border_color)
func _draw_icon_line(image: Image, from_point: Vector2i, to_point: Vector2i, color: Color) -> void: _ribbon_buttons_controller._draw_icon_line(image, from_point, to_point, color)
func _draw_icon_rect(image: Image, rect: Rect2i, color: Color, filled: bool) -> void: _ribbon_buttons_controller._draw_icon_rect(image, rect, color, filled)
func _draw_icon_circle(image: Image, center: Vector2i, radius: int, color: Color) -> void: _ribbon_buttons_controller._draw_icon_circle(image, center, radius, color)
func _draw_icon_triangle(image: Image, a: Vector2i, b: Vector2i, c: Vector2i, color: Color) -> void: _ribbon_buttons_controller._draw_icon_triangle(image, a, b, c, color)
func _create_toolbar_button(text: String, width: float, accent_color: Color, toggle_mode := false) -> Button: return _ribbon_buttons_controller._create_toolbar_button(text, width, accent_color, toggle_mode)

# Play session
func _start_studio_playtest() -> void: await _play_session_controller._start_studio_playtest()
func _trace_playtest_load(stage: String, started: int) -> void: _play_session_controller._trace_playtest_load(stage, started)
func _on_script_default_loading_removed(workspace: Node) -> void: _play_session_controller._on_script_default_loading_removed(workspace)
func _activate_studio_playtest_dynamic_parts(playtest_generation: int) -> void: await _play_session_controller._activate_studio_playtest_dynamic_parts(playtest_generation)
func _await_playtest_script_startup(playtest_generation: int, realm_label: String, startup_ids: Dictionary) -> void: await _play_session_controller._await_playtest_script_startup(playtest_generation, realm_label, startup_ids)
func _toggle_studio_playtest_pause() -> void: _play_session_controller._toggle_studio_playtest_pause()
func _stop_studio_playtest() -> void: await _play_session_controller._stop_studio_playtest()
func _reset_studio_playtest_character() -> void: _play_session_controller._reset_studio_playtest_character()

# Play character
func _get_workspace_stud_scale() -> float: return _play_character_controller._get_workspace_stud_scale()
func _spawn_studio_playtest_player() -> void: _play_character_controller._spawn_studio_playtest_player()
func _despawn_studio_playtest_player() -> void: _play_character_controller._despawn_studio_playtest_player()
func _get_studio_subviewport() -> SubViewport: return _play_character_controller._get_studio_subviewport()
func _get_studio_playtest_player() -> CharacterBody3D: return _play_character_controller._get_studio_playtest_player()
func _get_studio_playtest_spawn_global_position() -> Vector3: return _play_character_controller._get_studio_playtest_spawn_global_position()
func _get_part_respawn_global_position(part: Node3D) -> Vector3: return _play_character_controller._get_part_respawn_global_position(part)
func _prepare_studio_playtest_respawn_triggers() -> void: _play_character_controller._prepare_studio_playtest_respawn_triggers()
func _on_studio_respawn_trigger_entered(body: Node3D, respawn_target: Vector3, checkpoint_name: String) -> void: _play_character_controller._on_studio_respawn_trigger_entered(body, respawn_target, checkpoint_name)
func _clear_studio_playtest_respawn_triggers() -> void: _play_character_controller._clear_studio_playtest_respawn_triggers()

# Play scripts
func _run_studio_playtest_server_scripts(playtest_generation: int) -> Dictionary: return await _play_scripts_controller._run_studio_playtest_server_scripts(playtest_generation)
func _run_studio_playtest_local_scripts(playtest_generation: int) -> Dictionary: return await _play_scripts_controller._run_studio_playtest_local_scripts(playtest_generation)

# Operations
func _is_studio_editing_locked(show_message: bool = true) -> bool: return _operations_controller._is_studio_editing_locked(show_message)
func _is_studio_property_editing_locked() -> bool: return _operations_controller._is_studio_property_editing_locked()
func _begin_studio_operation(operation_name: String) -> bool: return _operations_controller._begin_studio_operation(operation_name)
func _end_studio_operation() -> void: _operations_controller._end_studio_operation()
func _open_operation_progress(title: String, file_name: String = "", cancel: Callable = Callable()) -> void: _operations_controller._open_operation_progress(title, file_name, cancel)
func _show_operation_stage(message: String, done: int = 0, total: int = 0) -> void: _operations_controller._show_operation_stage(message, done, total)
func _close_operation_progress() -> void: _operations_controller._close_operation_progress()
func _finish_rbxl_import() -> void: _operations_controller._finish_rbxl_import()
func _setup_studio_autosave() -> void: _operations_controller._setup_studio_autosave()
func _ensure_directory_path(folder: String) -> void: _operations_controller._ensure_directory_path(folder)

# Grid terrain
func _toggle_grid_visibility(visible: bool) -> void: _grid_terrain_controller._toggle_grid_visibility(visible)
func _rebuild_studio_grid() -> void: await _grid_terrain_controller._rebuild_studio_grid()
func _toggle_collision_preview(enabled: bool) -> void: _grid_terrain_controller._toggle_collision_preview(enabled)
func _ensure_studio_grid() -> void: _grid_terrain_controller._ensure_studio_grid()

# Appearance
func _open_material_selector() -> void: _appearance_controller._open_material_selector()
func _create_ribbon_material_control() -> Control: return _appearance_controller._create_ribbon_material_control()
func _apply_ribbon_material(material_name:String) -> void: _appearance_controller._apply_ribbon_material(material_name)
func _open_color_selector() -> void: _appearance_controller._open_color_selector()
func _create_ribbon_color_control() -> Control: return _appearance_controller._create_ribbon_color_control()
func _refresh_ribbon_color_swatch() -> void: _appearance_controller._refresh_ribbon_color_swatch()
func _open_ribbon_color_palette(anchor:Control) -> void: _appearance_controller._open_ribbon_color_palette(anchor)
func _apply_current_ribbon_color() -> void: _appearance_controller._apply_current_ribbon_color()
func _apply_color_to_parts(parts:Array) -> void: _appearance_controller._apply_color_to_parts(parts)
func _open_part_color_editor(nodes: Array) -> void: _appearance_controller._open_part_color_editor(nodes)

# Place files
func _open_local_place_dialog() -> void: _place_files_controller._open_local_place_dialog()
func _open_local_place_folder(folder: String) -> void: await _place_files_controller._open_local_place_folder(folder)
func _choose_bobux_place_file(saving: bool) -> void: _place_files_controller._choose_bobux_place_file(saving)
func _open_bobux_place_file(path: String) -> bool: return await _place_files_controller._open_bobux_place_file(path)
func _new_studio_folder(display_name: String) -> String: return _place_files_controller._new_studio_folder(display_name)
func _use_saved_local_place(folder: String) -> void: _place_files_controller._use_saved_local_place(folder)
func _prepare_script_documents_for_save() -> String: return _place_files_controller._prepare_script_documents_for_save()
func _save_bobux_place(path: String = "", copy_name: String = "") -> bool: return await _place_files_controller._save_bobux_place(path, copy_name)
func _apply_place_lighting() -> void: _place_files_controller._apply_place_lighting()
func _restore_place_lighting() -> void: _place_files_controller._restore_place_lighting()
func _start_place_playtest() -> void: await _place_files_controller._start_place_playtest()
func _open_save_place_as_dialog() -> void: _place_files_controller._open_save_place_as_dialog()
func _open_maps_folder() -> void: _place_files_controller._open_maps_folder()
func _on_studio_file_menu_id_pressed(id: int) -> void: await _place_files_controller._on_studio_file_menu_id_pressed(id)
func _on_save_button_pressed() -> void: await _place_files_controller._on_save_button_pressed()
func _create_default_baseplate() -> void: await _place_files_controller._create_default_baseplate()
func _new_place_from_template(template_id:String) -> bool: return await _place_files_controller._new_place_from_template(template_id)
func _create_native_place_template(template_id:String) -> void: await _place_files_controller._create_native_place_template(template_id)
func _on_back_pressed() -> void: await _place_files_controller._on_back_pressed()

# Rbxl import
func _setup_rbxl_import_dialog() -> void: _rbxl_import_controller._setup_rbxl_import_dialog()
func _on_import_rbxl_pressed() -> void: _rbxl_import_controller._on_import_rbxl_pressed()
func _on_import_rbxl_v2_pressed() -> void: _rbxl_import_controller._on_import_rbxl_v2_pressed()
func _open_import_chooser() -> void: _rbxl_import_controller._open_import_chooser()
func _import_bobux_json_file(path: String) -> Dictionary: return await _rbxl_import_controller._import_bobux_json_file(path)
func _on_rbxl_file_selected(path: String) -> void: await _rbxl_import_controller._on_rbxl_file_selected(path)
func _on_rbxl_v2_file_selected(path: String) -> void: await _rbxl_import_controller._on_rbxl_v2_file_selected(path)
func _should_replace_map_for_rbxl_import() -> bool: return _rbxl_import_controller._should_replace_map_for_rbxl_import()
func _clear_map_for_rbxl_import() -> void: _rbxl_import_controller._clear_map_for_rbxl_import()
func _clear_runtime_object_nodes() -> void: _rbxl_import_controller._clear_runtime_object_nodes()
func _collect_nodes_in_group_recursive(root: Node, group_name: StringName, out_nodes: Array[Node]) -> void: _rbxl_import_controller._collect_nodes_in_group_recursive(root, group_name, out_nodes)
func _register_imported_sound_asset(sound_data: Dictionary) -> void: _rbxl_import_controller._register_imported_sound_asset(sound_data)
func _refresh_music_source_ui() -> void: _rbxl_import_controller._refresh_music_source_ui()

# Insert object
func _open_insert_object_dialog(selected_parent: Node = null) -> void: _insert_object_controller._open_insert_object_dialog(selected_parent)
func _insert_roblox_instance(selected_parent: Node, roblox_class: String) -> void: _insert_object_controller._insert_roblox_instance(selected_parent, roblox_class)
func _add_part(parent_node: Node) -> void: _insert_object_controller._add_part(parent_node)
func _add_shape_to_node(parent_node: Node, roblox_class: String) -> void: _insert_object_controller._add_shape_to_node(parent_node, roblox_class)
func _add_character_to_node(parent_node: Node) -> void: _insert_object_controller._add_character_to_node(parent_node)
func _add_tool_to_node(parent_node: Node) -> void: _insert_object_controller._add_tool_to_node(parent_node)
func _resolve_studio_3d_parent(parent_node: Node) -> Node: return _insert_object_controller._resolve_studio_3d_parent(parent_node)
func _add_script_to_node(parent_node: Node, service_name: String = "", requested_class: String = "") -> void: _insert_object_controller._add_script_to_node(parent_node, service_name, requested_class)

# Ai actions
func _studio_ai_node_reference(node: Node) -> String: return _ai_actions_controller._studio_ai_node_reference(node)
func _is_studio_ai_scene_node(node: Node) -> bool: return _ai_actions_controller._is_studio_ai_scene_node(node)
func _apply_studio_ai_actions(actions: Array, selected_ref: String = "") -> int: return _ai_actions_controller._apply_studio_ai_actions(actions, selected_ref)

# Prefabs
func _create_authored_tool(tool_parent: Node, specification: Dictionary = {}) -> Node3D: return _prefabs_controller._create_authored_tool(tool_parent, specification)
func _create_builtin_model(asset_name: String, options: Dictionary = {}, drop_origin: Vector3 = Vector3.ZERO) -> Node3D: return _prefabs_controller._create_builtin_model(asset_name, options, drop_origin)

# Ai components
func _create_studio_ai_part(action: Dictionary, parent: Node, origin: Vector3, local_position: bool) -> MeshInstance3D: return _ai_components_controller._create_studio_ai_part(action, parent, origin, local_position)
func _apply_studio_ai_part_update(part: MeshInstance3D, action: Dictionary, preserve_transform: bool = true) -> void: _ai_components_controller._apply_studio_ai_part_update(part, action, preserve_transform)
func _rebuild_studio_ai_components(part: MeshInstance3D) -> void: _ai_components_controller._rebuild_studio_ai_components(part)
func _studio_ai_vector3(value: Variant, fallback: Vector3, minimum: float, maximum: float) -> Vector3: return _ai_components_controller._studio_ai_vector3(value, fallback, minimum, maximum)

# Script editor
func _is_gui_script_parent(node: Node) -> bool: return _script_editor_controller._is_gui_script_parent(node)
func _open_script_in_editor(script_node: Node) -> void: _script_editor_controller._open_script_in_editor(script_node)
func _on_script_editor_gui_input(event: InputEvent, code_edit: CodeEdit, console_text: RichTextLabel) -> void: _script_editor_controller._on_script_editor_gui_input(event, code_edit, console_text)
func _request_close_script_tab(code_edit: CodeEdit) -> void: _script_editor_controller._request_close_script_tab(code_edit)
func _script_editor_has_unsaved_changes(code_edit: CodeEdit) -> bool: return _script_editor_controller._script_editor_has_unsaved_changes(code_edit)
func _save_script_tab(code_edit: CodeEdit) -> bool: return _script_editor_controller._save_script_tab(code_edit)
func _save_and_close_tab(code_edit: CodeEdit) -> void: _script_editor_controller._save_and_close_tab(code_edit)
func _close_script_tab(code_edit: CodeEdit, _saved: bool) -> void: _script_editor_controller._close_script_tab(code_edit, _saved)
func _on_lua_code_completion_requested(code_edit: CodeEdit) -> void: _script_editor_controller._on_lua_code_completion_requested(code_edit)

# Toolbox browser
func _set_item_icon(item: TreeItem, type_name: String) -> void: _toolbox_browser_controller._set_item_icon(item, type_name)
func _open_toolbox_dialog() -> void: await _toolbox_browser_controller._open_toolbox_dialog()
func _create_toolbox_model_row(entry: Dictionary) -> Control: return _toolbox_browser_controller._create_toolbox_model_row(entry)
func _show_toolbox_model_details(entry: Dictionary) -> void: _toolbox_browser_controller._show_toolbox_model_details(entry)
func _insert_model_draft_into_place(entry: Dictionary) -> void: await _toolbox_browser_controller._insert_model_draft_into_place(entry)

# Model assets
func _resolve_model_source_path(entry: Dictionary, source_entry: Dictionary) -> String: return await _model_assets_controller._resolve_model_source_path(entry, source_entry)
func _model_metadata_candidates(entry: Dictionary, source_entry: Dictionary) -> Array[Dictionary]: return _model_assets_controller._model_metadata_candidates(entry, source_entry)
func _insert_exact_model_source(entry: Dictionary, source_entry: Dictionary, source_path: String) -> bool: return _model_assets_controller._insert_exact_model_source(entry, source_entry, source_path)
func _load_external_model_scene(source_path: String) -> Node3D: return _model_assets_controller._load_external_model_scene(source_path)
func _cache_exact_model_mesh(mesh_node: MeshInstance3D, model_key: String, index: int) -> void: _model_assets_controller._cache_exact_model_mesh(mesh_node, model_key, index)
func _toolbox_model_data_from_entry(entry: Dictionary) -> Dictionary: return _model_assets_controller._toolbox_model_data_from_entry(entry)
func _toolbox_extract_parts_from_model_data(model_data: Dictionary) -> Array: return _model_assets_controller._toolbox_extract_parts_from_model_data(model_data)
func _toolbox_dictionary_from_jsonish_variant(value: Variant) -> Dictionary: return _model_assets_controller._toolbox_dictionary_from_jsonish_variant(value)
func _calculate_model_parts_pivot(parts: Array) -> Vector3: return _model_assets_controller._calculate_model_parts_pivot(parts)
func _create_toolbox_model_placeholder_part(entry: Dictionary, source_entry: Dictionary) -> Dictionary: return _model_assets_controller._create_toolbox_model_placeholder_part(entry, source_entry)
func _extract_toolbox_response_array(response: Dictionary) -> Array: return _model_assets_controller._extract_toolbox_response_array(response)
func _model_part_to_studio_block(model_part: Dictionary) -> Dictionary: return _model_assets_controller._model_part_to_studio_block(model_part)
func _load_local_model_draft_entries(limit: int = 96) -> Array[Dictionary]: return _model_assets_controller._load_local_model_draft_entries(limit)
func _get_model_drafts_root_path() -> String: return _model_assets_controller._get_model_drafts_root_path()

# Explorer tree
func _setup_roblox_data_model() -> void: _explorer_tree_controller._setup_roblox_data_model()
func _build_explorer_panel() -> void: _explorer_tree_controller._build_explorer_panel()
func _on_explorer_search_changed(text: String) -> void: _explorer_tree_controller._on_explorer_search_changed(text)
func _refresh_explorer() -> void: _explorer_tree_controller._refresh_explorer()
func _remove_explorer_rows(nodes: Array, parents: Array) -> void: _explorer_tree_controller._remove_explorer_rows(nodes, parents)
func _highlight_in_explorer(_block: Node3D) -> void: _explorer_tree_controller._highlight_in_explorer(_block)
func _sync_explorer_selection() -> void: _explorer_tree_controller._sync_explorer_selection()
func _on_explorer_item_selected() -> void: _explorer_tree_controller._on_explorer_item_selected()
func _apply_explorer_selection() -> void: _explorer_tree_controller._apply_explorer_selection()

# Inspector
func _show_properties_for_node(node: Node) -> void: _inspector_controller._show_properties_for_node(node)
func _on_properties_filter_changed(value: String) -> void: _inspector_controller._on_properties_filter_changed(value)
func _build_inspector_panel() -> void: _inspector_controller._build_inspector_panel()
func _clear_inspector() -> void: _inspector_controller._clear_inspector()
func _set_spinbox_values(hbox_name: String, vec: Vector3) -> void: _inspector_controller._set_spinbox_values(hbox_name, vec)
func _update_inspector() -> void: _inspector_controller._update_inspector()
func _on_transform_entered(value: float) -> void: _inspector_controller._on_transform_entered(value)
func _on_name_changed(new_name: String) -> void: _inspector_controller._on_name_changed(new_name)
func _on_transparency_changed(value: float) -> void: _inspector_controller._on_transparency_changed(value)
func _on_can_collide_toggled(toggled: bool) -> void: _inspector_controller._on_can_collide_toggled(toggled)
func _on_damage_enabled_toggled(toggled: bool) -> void: _inspector_controller._on_damage_enabled_toggled(toggled)
func _on_damage_amount_changed(value: float) -> void: _inspector_controller._on_damage_amount_changed(value)
func _on_material_changed(index: int) -> void: _inspector_controller._on_material_changed(index)
func _on_block_color_changed(color: Color) -> void: _inspector_controller._on_block_color_changed(color)
func _rebuild_block_material(block: MeshInstance3D) -> void: _inspector_controller._rebuild_block_material(block)
func _on_color_changed(color: Color) -> void: _inspector_controller._on_color_changed(color)
func _on_time_changed(value: float) -> void: _inspector_controller._on_time_changed(value)
func _on_player_settings_changed(_value: float) -> void: _inspector_controller._on_player_settings_changed(_value)
func _get_default_player_settings() -> Dictionary: return _inspector_controller._get_default_player_settings()
func _get_current_player_settings() -> Dictionary: return _inspector_controller._get_current_player_settings()
func _apply_player_settings_to_ui(settings: Dictionary) -> void: _inspector_controller._apply_player_settings_to_ui(settings)

# Atmosphere
func _on_music_browse_pressed() -> void: _atmosphere_controller._on_music_browse_pressed()
func _play_studio_music(index: int) -> void: _atmosphere_controller._play_studio_music(index)
func _on_sky_browse_pressed() -> void: _atmosphere_controller._on_sky_browse_pressed()
func _on_music_file_selected(path: String) -> void: _atmosphere_controller._on_music_file_selected(path)
func _on_music_files_selected(paths: PackedStringArray) -> void: _atmosphere_controller._on_music_files_selected(paths)
func _remove_music_track_at(index: int) -> void: _atmosphere_controller._remove_music_track_at(index)
func _on_sky_file_selected(path: String) -> void: _atmosphere_controller._on_sky_file_selected(path)
func _on_music_clear_pressed() -> void: _atmosphere_controller._on_music_clear_pressed()
func _on_sky_clear_pressed() -> void: _atmosphere_controller._on_sky_clear_pressed()
func _on_music_volume_changed(value: float) -> void: _atmosphere_controller._on_music_volume_changed(value)
func _get_default_mode_settings() -> Dictionary: return _atmosphere_controller._get_default_mode_settings()
func _apply_mode_settings_to_ui(settings: Dictionary, folder: String = "") -> void: _atmosphere_controller._apply_mode_settings_to_ui(settings, folder)
func _refresh_atmosphere_path_labels() -> void: _atmosphere_controller._refresh_atmosphere_path_labels()
func _rebuild_music_track_list() -> void: _atmosphere_controller._rebuild_music_track_list()
func _create_music_track_row(index: int, path: String) -> Control: return _atmosphere_controller._create_music_track_row(index, path)
func _apply_editor_sky_preview() -> void: _atmosphere_controller._apply_editor_sky_preview()

# Manifest preview
func _collect_roblox_environment_settings() -> Dictionary: return _manifest_preview_controller._collect_roblox_environment_settings()
func _collect_roblox_place_manifest_from_import() -> Dictionary: return _manifest_preview_controller._collect_roblox_place_manifest_from_import()
func _refresh_roblox_gui_preview() -> void: await _manifest_preview_controller._refresh_roblox_gui_preview()
func _on_data_model_gui_changed() -> void: _manifest_preview_controller._on_data_model_gui_changed()
func _clear_roblox_gui_preview() -> void: _manifest_preview_controller._clear_roblox_gui_preview()
func _install_roblox_manifest_data_model_preview() -> bool: return await _manifest_preview_controller._install_roblox_manifest_data_model_preview()
func _clear_imported_roblox_script_nodes() -> void: _manifest_preview_controller._clear_imported_roblox_script_nodes()
func _apply_imported_roblox_environment_preview() -> void: _manifest_preview_controller._apply_imported_roblox_environment_preview()
func _apply_roblox_procedural_sky_to_environment(env: Environment, sky_color: Color) -> void: _manifest_preview_controller._apply_roblox_procedural_sky_to_environment(env, sky_color)
func _hour_from_time_of_day(value: String) -> float: return _manifest_preview_controller._hour_from_time_of_day(value)
func _hour_from_lighting_props(props: Dictionary) -> float: return _manifest_preview_controller._hour_from_lighting_props(props)
func _roblox_sky_color_for_hour(hour: float) -> Color: return _manifest_preview_controller._roblox_sky_color_for_hour(hour)

# Block colors
func _color_to_array(color: Color) -> Array[float]: return _block_colors_controller._color_to_array(color)
func _color_from_array(raw: Variant, fallback: Color) -> Color: return _block_colors_controller._color_from_array(raw, fallback)
func _color_from_block_data(block_data: Dictionary, fallback: Color) -> Color: return _block_colors_controller._color_from_block_data(block_data, fallback)
func _block_data_has_roblox_color(block_data: Dictionary) -> bool: return _block_colors_controller._block_data_has_roblox_color(block_data)
func _roblox_color_from_block_data(block_data: Dictionary, fallback: Color) -> Color: return _block_colors_controller._roblox_color_from_block_data(block_data, fallback)
func _is_default_white_color(color: Color) -> bool: return _block_colors_controller._is_default_white_color(color)
func _should_apply_saved_roblox_block_material(block_data: Dictionary) -> bool: return _block_colors_controller._should_apply_saved_roblox_block_material(block_data)
func _block_data_has_explicit_roblox_identity(block_data: Dictionary) -> bool: return _block_colors_controller._block_data_has_explicit_roblox_identity(block_data)
func _block_data_has_legacy_bobux_color(block_data: Dictionary) -> bool: return _block_colors_controller._block_data_has_legacy_bobux_color(block_data)
func _get_bobux_block_color(block: Node, fallback: Color = Color.WHITE) -> Color: return _block_colors_controller._get_bobux_block_color(block, fallback)

# Place assets
func _collect_mode_settings_for_save(folder: String) -> Dictionary: return _place_assets_controller._collect_mode_settings_for_save(folder)
func _store_mode_playlist_files(source_paths: Array[String], folder: String) -> Array[String]: return _place_assets_controller._store_mode_playlist_files(source_paths, folder)
func _store_mode_asset_file(source_path: String, folder: String, target_basename: String) -> String: return _place_assets_controller._store_mode_asset_file(source_path, folder, target_basename)
func _resolve_existing_file_path_for_folder(path: String, folder: String) -> String: return _place_assets_controller._resolve_existing_file_path_for_folder(path, folder)
func _resolve_existing_file_path(path: String) -> String: return _place_assets_controller._resolve_existing_file_path(path)
func _store_runtime_object_asset_files(objects: Array[Dictionary], folder: String) -> bool: return await _place_assets_controller._store_runtime_object_asset_files(objects, folder)
func _store_manifest_asset_files(manifest: Dictionary, folder: String) -> bool: return _place_assets_controller._store_manifest_asset_files(manifest, folder)
func _store_block_asset_files(blocks: Array, folder: String, profile: RefCounted = null) -> void: await _place_assets_controller._store_block_asset_files(blocks, folder, profile)
func _sanitize_numeric_asset_id(value: String) -> String: return _place_assets_controller._sanitize_numeric_asset_id(value)
func _block_mesh_asset_id(data: Dictionary) -> String: return _place_assets_controller._block_mesh_asset_id(data)
func _block_texture_asset_id(data: Dictionary) -> String: return _place_assets_controller._block_texture_asset_id(data)
func _load_image_from_path(path: String) -> Image: return _place_assets_controller._load_image_from_path(path)
func _create_placeholder_spawn_decal() -> Texture2D: return _place_assets_controller._create_placeholder_spawn_decal()
func _load_spawn_decal_texture() -> Texture2D: return _place_assets_controller._load_spawn_decal_texture()

# Runtime objects
func _collect_runtime_objects_for_save() -> Array[Dictionary]: return await _runtime_objects_controller._collect_runtime_objects_for_save()
func _runtime_object_data_from_node(node: Node) -> Dictionary: return _runtime_objects_controller._runtime_object_data_from_node(node)
func _load_runtime_objects_from_map(raw_objects: Variant) -> void: _runtime_objects_controller._load_runtime_objects_from_map(raw_objects)
func _create_runtime_object_node_from_data(data: Dictionary) -> Node3D: return _runtime_objects_controller._create_runtime_object_node_from_data(data)
func _runtime_object_color(data: Dictionary) -> Color: return _runtime_objects_controller._runtime_object_color(data)
func _runtime_object_texture(data: Dictionary) -> Texture2D: return _runtime_objects_controller._runtime_object_texture(data)
func _runtime_decal_size(data: Dictionary) -> Vector3: return _runtime_objects_controller._runtime_decal_size(data)

const StudioPublish := preload("res://addons/roblox_studio/studio_publish_controller.gd")
const PublishPipeline := preload("res://addons/roblox_studio/studio_publish_pipeline.gd")
const PublishAssets := preload("res://addons/roblox_studio/studio_publish_assets.gd")

# Keep the public scene API and override hooks stable. Publish state lives on
# the Studio window; the workflow, transport and asset manifest are separate.
func _on_publish_pressed(as_new := false) -> void:
	StudioPublish.open(self, as_new)

func _submit_studio_publish(details: Dictionary, dialog: Window) -> void:
	await StudioPublish.submit(self, details, dialog)

func _publish_map(folder: String, details: Dictionary) -> Dictionary:
	return await StudioPublish.save_and_publish(self, folder, details)

func _upload_published_map_to_cloud(folder: String, map_name: String) -> Dictionary:
	return await PublishPipeline.upload(self, folder, map_name)

func _capture_studio_map_thumbnail() -> Image:
	return StudioPublish.capture(self)

func _embed_mode_assets_for_cloud(map_payload: Dictionary, folder: String, cloud_map_id: String) -> Dictionary:
	return await PublishPipeline.package(self, map_payload, folder, cloud_map_id)

func _collect_publish_asset_file_names(payload: Dictionary, playlist: Array, folder: String = "") -> Array[String]:
	return PublishAssets.collect(payload, playlist, folder)

func _find_unbundled_manifest_visual_assets(payload: Dictionary, folder: String) -> Array[String]:
	return PublishAssets.missing_visuals(payload, folder)

func _get_file_size_bytes(path: String) -> int:
	return PublishAssets.file_size(path)

func _get_playlist_total_size_bytes(paths: Array[String]) -> int:
	var total_size: int = 0
	for path in paths:
		var resolved_path := _resolve_existing_file_path(path)
		if resolved_path.is_empty():
			continue
		total_size += _get_file_size_bytes(resolved_path)
	return total_size

func _show_publish_progress(title: String, message: String, progress_ratio: float) -> void:
	StudioPublish.progress(self, title, message, progress_ratio)

func _finish_publish_progress(success: bool, message: String) -> void:
	StudioPublish.finish(self, success, message)

# Map files
func _read_json_dictionary(path: String) -> Dictionary: return _map_files_controller._read_json_dictionary(path)
func _read_json_dictionary_async(path: String, archive_part_properties: bool = false) -> Dictionary: return await _map_files_controller._read_json_dictionary_async(path, archive_part_properties)
func _extract_cloud_map_id(payload: Variant) -> String: return _map_files_controller._extract_cloud_map_id(payload)
func _extract_cloud_map_version(payload: Variant, fallback: String = "") -> String: return _map_files_controller._extract_cloud_map_version(payload, fallback)
func _save_map(folder: String, update_session: bool = true, profile: RefCounted = null) -> bool: return await _map_files_controller._save_map(folder, update_session, profile)
func _save_map_impl(folder: String) -> bool: return await _map_files_controller._save_map_impl(folder)
func _load_map_from_folder(folder: String) -> void: await _map_files_controller._load_map_from_folder(folder)
func _load_map_document(data: Dictionary, folder: String) -> void: await _map_files_controller._load_map_document(data, folder)
func _clear_authored_terrain_for_load() -> void: _map_files_controller._clear_authored_terrain_for_load()
func _normalize_map_name(raw_name: String) -> String: return _map_files_controller._normalize_map_name(raw_name)
func _sanitize_map_folder_name(display_name: String) -> String: return _map_files_controller._sanitize_map_folder_name(display_name)
func _get_unique_map_folder_name(base_folder_name: String) -> String: return _map_files_controller._get_unique_map_folder_name(base_folder_name)
func _load_map_meta(folder: String) -> Dictionary: return _map_files_controller._load_map_meta(folder)
func _save_map_meta(folder: String, description: String = "") -> bool: return _map_files_controller._save_map_meta(folder, description)

# Part materials
func _restore_saved_roblox_block_metadata(block: Node, block_data: Dictionary) -> void: _part_materials_controller._restore_saved_roblox_block_metadata(block, block_data)
func _apply_saved_roblox_part_material(mesh_inst: MeshInstance3D, block_data: Dictionary) -> void: _part_materials_controller._apply_saved_roblox_part_material(mesh_inst, block_data)
func _apply_saved_bobux_mesh_resource(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String) -> void: _part_materials_controller._apply_saved_bobux_mesh_resource(mesh_inst, block_data, folder)
func _apply_saved_roblox_mesh_asset(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String, meshes: Dictionary) -> void: _part_materials_controller._apply_saved_roblox_mesh_asset(mesh_inst, block_data, folder, meshes)
func _saved_block_mesh_asset_path(block_data: Dictionary, folder: String) -> String: return _part_materials_controller._saved_block_mesh_asset_path(block_data, folder)
func _apply_saved_roblox_block_texture(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String, use_mesh_uvs: bool) -> void: _part_materials_controller._apply_saved_roblox_block_texture(mesh_inst, block_data, folder, use_mesh_uvs)
func _apply_material_to_all_mesh_surfaces(mesh_inst: MeshInstance3D, material: Material) -> void: _part_materials_controller._apply_material_to_all_mesh_surfaces(mesh_inst, material)
func _apply_material_to_missing_mesh_surfaces(mesh_inst: MeshInstance3D, fallback_material: Material) -> void: _part_materials_controller._apply_material_to_missing_mesh_surfaces(mesh_inst, fallback_material)
func _mesh_surface_material_has_visible_appearance(material: Material) -> bool: return _part_materials_controller._mesh_surface_material_has_visible_appearance(material)
func _ensure_mesh_materials_double_sided(mesh_inst: MeshInstance3D) -> void: _part_materials_controller._ensure_mesh_materials_double_sided(mesh_inst)
func _saved_block_texture_asset_path(block_data: Dictionary, folder: String) -> String: return _part_materials_controller._saved_block_texture_asset_path(block_data, folder)
func _texture_file_has_supported_magic(path: String) -> bool: return _part_materials_controller._texture_file_has_supported_magic(path)
func _load_texture_from_file_path(path: String) -> Texture2D: return _part_materials_controller._load_texture_from_file_path(path)
