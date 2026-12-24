extends "res://scripts/place_editor/studio/controller.gd"

func _setup_mobile_studio_controls() -> void:
	if not _is_mobile_studio_runtime() or host.mobile_studio_controls_layer != null:
		return
	host.mobile_studio_controls_layer = CanvasLayer.new()
	host.mobile_studio_controls_layer.name = "StudioMobileControls"
	host.mobile_studio_controls_layer.layer = 95
	host.add_child(host.mobile_studio_controls_layer)

	host.mobile_studio_joystick_base = Panel.new()
	host.mobile_studio_joystick_base.name = "StudioMoveJoystick"
	host.mobile_studio_joystick_base.anchor_left = 0.0
	host.mobile_studio_joystick_base.anchor_top = 1.0
	host.mobile_studio_joystick_base.anchor_right = 0.0
	host.mobile_studio_joystick_base.anchor_bottom = 1.0
	host.mobile_studio_joystick_base.offset_left = 54.0
	host.mobile_studio_joystick_base.offset_top = -198.0
	host.mobile_studio_joystick_base.offset_right = 198.0
	host.mobile_studio_joystick_base.offset_bottom = -54.0
	host.mobile_studio_joystick_base.mouse_filter = Control.MOUSE_FILTER_STOP
	host.mobile_studio_joystick_base.add_theme_stylebox_override("panel", _make_mobile_round_style(Color(0.08, 0.10, 0.12, 0.34), Color(1, 1, 1, 0.22), 72))
	host.mobile_studio_joystick_base.gui_input.connect(_on_mobile_studio_joystick_input)
	host.mobile_studio_controls_layer.add_child(host.mobile_studio_joystick_base)

	host.mobile_studio_joystick_knob = Panel.new()
	host.mobile_studio_joystick_knob.name = "StudioMoveKnob"
	host.mobile_studio_joystick_knob.anchor_left = 0.5
	host.mobile_studio_joystick_knob.anchor_top = 0.5
	host.mobile_studio_joystick_knob.anchor_right = 0.5
	host.mobile_studio_joystick_knob.anchor_bottom = 0.5
	host.mobile_studio_joystick_knob.offset_left = -31.0
	host.mobile_studio_joystick_knob.offset_top = -31.0
	host.mobile_studio_joystick_knob.offset_right = 31.0
	host.mobile_studio_joystick_knob.offset_bottom = 31.0
	host.mobile_studio_joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.mobile_studio_joystick_knob.add_theme_stylebox_override("panel", _make_mobile_round_style(Color(0.94, 0.96, 1.0, 0.72), Color(0, 0, 0, 0.14), 31))
	host.mobile_studio_joystick_base.add_child(host.mobile_studio_joystick_knob)
	_build_mobile_studio_action_bar()
	_apply_mobile_studio_layout()

func _is_mobile_studio_runtime() -> bool:
	if host.mobile_studio_force_runtime_for_tests:
		return true
	if OS.has_feature("android") or OS.has_feature("ios"):
		return true
	var mobile_runtime := host.get_node_or_null("/root/MobileRuntime")
	return mobile_runtime != null and mobile_runtime.has_method("is_mobile_beta") and bool(mobile_runtime.call("is_mobile_beta"))

func _on_mobile_studio_joystick_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if host.mobile_studio_joystick_touch_index >= 0:
				return
			host.mobile_studio_joystick_touch_index = touch.index
			_update_mobile_studio_joystick(touch.position)
		elif touch.index == host.mobile_studio_joystick_touch_index:
			host.mobile_studio_joystick_touch_index = -1
			_reset_mobile_studio_joystick()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == host.mobile_studio_joystick_touch_index:
			_update_mobile_studio_joystick(drag.position)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed:
			_update_mobile_studio_joystick(button.position)
		else:
			_reset_mobile_studio_joystick()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask != 0:
		_update_mobile_studio_joystick((event as InputEventMouseMotion).position)

func _update_mobile_studio_joystick(local_position: Vector2) -> void:
	if host.mobile_studio_joystick_base == null or host.mobile_studio_joystick_knob == null:
		return
	var base_size := host.mobile_studio_joystick_base.size
	var center := base_size * 0.5
	var radius := maxf(48.0, minf(base_size.x, base_size.y) * 0.42)
	var delta := (local_position - center).limit_length(radius)
	host.mobile_studio_move_vector = delta / radius
	var knob_size := host.mobile_studio_joystick_knob.size
	host.mobile_studio_joystick_knob.position = center + delta - knob_size * 0.5

func _reset_mobile_studio_joystick() -> void:
	host.mobile_studio_move_vector = Vector2.ZERO
	if host.mobile_studio_joystick_base == null or host.mobile_studio_joystick_knob == null:
		return
	var center := host.mobile_studio_joystick_base.size * 0.5
	host.mobile_studio_joystick_knob.position = center - host.mobile_studio_joystick_knob.size * 0.5

func _on_mobile_studio_look_input(event: InputEvent) -> void:
	if host.camera == null:
		return
	if event is InputEventScreenTouch:
		host.mobile_studio_look_touch_active = (event as InputEventScreenTouch).pressed
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		host._apply_camera_look_delta(drag.relative)
	elif event is InputEventMouseButton:
		host.mobile_studio_look_touch_active = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and host.mobile_studio_look_touch_active:
		var motion := event as InputEventMouseMotion
		host._apply_camera_look_delta(motion.relative)

func _handle_mobile_studio_viewport_input(event: InputEvent) -> bool:
	if host.studio_playtest_active:
		return false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		host._set_studio_mouse_from_viewport_container(touch.position)
		if touch.pressed:
			host.mobile_studio_view_touches[touch.index] = touch.position
			if host.mobile_studio_primary_touch_index < 0:
				host.mobile_studio_primary_touch_index = touch.index
				host.mobile_studio_primary_touch_origin = touch.position
				host.mobile_studio_primary_touch_moved = false
				if host._handle_terrain_viewport_input(_screen_touch_as_mouse_button(touch)):
					return true
				if host.current_shape == "Select" and host.current_editor_tool != "select":
					var gizmo_result: Dictionary = host._get_ray_intersection(State.GIZMO_RAY_MASK)
					var gizmo_handle: Node3D = host._get_gizmo_handle_from_ray_result(gizmo_result)
					if gizmo_handle != null:
						host._begin_gizmo_drag(gizmo_handle)
			else:
				host.mobile_studio_primary_touch_moved = true
			_update_mobile_studio_pinch_distance()
			return true

		var was_primary := touch.index == host.mobile_studio_primary_touch_index
		var painting: bool = host.current_editor_tool == "terrain" and host.roblox_terrain_editor != null and host.roblox_terrain_editor.is_brush_active()
		if was_primary and painting:
			host.roblox_terrain_editor.end_stroke()
		elif was_primary and host.is_gizmo_dragging:
			host._end_gizmo_drag()
		elif was_primary and not host.mobile_studio_primary_touch_moved and host.mobile_studio_view_touches.size() <= 1:
			_handle_mobile_studio_viewport_tap()
		host.mobile_studio_view_touches.erase(touch.index)
		if was_primary:
			host.mobile_studio_primary_touch_index = -1
			for remaining_index in host.mobile_studio_view_touches.keys():
				host.mobile_studio_primary_touch_index = int(remaining_index)
				host.mobile_studio_primary_touch_origin = host.mobile_studio_view_touches[remaining_index]
				host.mobile_studio_primary_touch_moved = true
				break
		_update_mobile_studio_pinch_distance()
		return true

	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		host._set_studio_mouse_from_viewport_container(drag.position)
		host.mobile_studio_view_touches[drag.index] = drag.position
		if host.mobile_studio_view_touches.size() >= 2:
			var new_distance := _mobile_studio_touch_distance()
			if host.mobile_studio_pinch_distance > 0.0 and new_distance > 0.0:
				_zoom_mobile_studio_camera(new_distance - host.mobile_studio_pinch_distance)
			host.mobile_studio_pinch_distance = new_distance
			host.mobile_studio_primary_touch_moved = true
			return true
		if drag.index != host.mobile_studio_primary_touch_index:
			return true
		if drag.position.distance_to(host.mobile_studio_primary_touch_origin) > 10.0:
			host.mobile_studio_primary_touch_moved = true
		if host.current_editor_tool == "terrain" and host.roblox_terrain_editor != null and host.roblox_terrain_editor.is_brush_active():
			host.roblox_terrain_editor.continue_stroke(host._terrain_brush_world_position())
		elif host.is_gizmo_dragging and host.selected_block != null and is_instance_valid(host.selected_block):
			host._update_gizmo_drag(host.studio_viewport_mouse_position)
		else:
			host._apply_camera_look_delta(drag.relative * 0.82)
		return true
	return false

func _screen_touch_as_mouse_button(touch: InputEventScreenTouch) -> InputEventMouseButton:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = touch.pressed
	button.position = touch.position
	return button

func _handle_mobile_studio_viewport_tap() -> void:
	if host.current_shape == "Select":
		var clicked_block: Node3D = host._get_block_from_ray_result(host._get_ray_intersection(State.SELECTION_RAY_MASK))
		if clicked_block != null:
			host._set_selection([clicked_block])
		else:
			host._clear_selection()
	else:
		host._attempt_placement()

func _mobile_studio_touch_distance() -> float:
	if host.mobile_studio_view_touches.size() < 2:
		return 0.0
	var positions: Array = host.mobile_studio_view_touches.values()
	return (positions[0] as Vector2).distance_to(positions[1] as Vector2)

func _update_mobile_studio_pinch_distance() -> void:
	host.mobile_studio_pinch_distance = _mobile_studio_touch_distance()

func _zoom_mobile_studio_camera(distance_delta: float) -> void:
	if host.camera == null or absf(distance_delta) < 0.1:
		return
	var zoom_amount := clampf(distance_delta * 0.028, -4.0, 4.0)
	host.camera.global_position += -host.camera.global_basis.z.normalized() * zoom_amount
	host._reset_studio_camera_interpolation()

func _build_mobile_studio_action_bar() -> void:
	if host.mobile_studio_controls_layer == null or host.mobile_studio_action_panel != null:
		return
	host.mobile_studio_action_panel = PanelContainer.new()
	host.mobile_studio_action_panel.name = "StudioMobileActionBar"
	host.mobile_studio_action_panel.anchor_left = 0.0
	host.mobile_studio_action_panel.anchor_top = 1.0
	host.mobile_studio_action_panel.anchor_right = 1.0
	host.mobile_studio_action_panel.anchor_bottom = 1.0
	host.mobile_studio_action_panel.offset_left = 216.0
	host.mobile_studio_action_panel.offset_top = -66.0
	host.mobile_studio_action_panel.offset_right = -8.0
	host.mobile_studio_action_panel.offset_bottom = -8.0
	host.mobile_studio_action_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	host.mobile_studio_action_panel.add_theme_stylebox_override(
		"panel",
		host._studio_panel_style(Color(0.96, 0.97, 0.98, 0.96), Color(0.55, 0.58, 0.62, 0.9), 1, 5)
	)
	host.mobile_studio_controls_layer.add_child(host.mobile_studio_action_panel)
	var scroll := ScrollContainer.new()
	scroll.name = "ActionScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	host.mobile_studio_action_panel.add_child(scroll)
	var row := HBoxContainer.new()
	row.name = "ActionRow"
	row.add_theme_constant_override("separation", 3)
	scroll.add_child(row)
	for action_name in [
		"Select", "Move", "Scale", "Rotate", "Part", "Undo", "Redo",
		"Explorer", "Properties", "Toolbox", "Save", "Publish", "Play", "Stop", "Reset"
	]:
		var button: Button = host._create_ribbon_button(action_name, 54.0 if action_name in ["Explorer", "Properties", "Publish"] else 48.0)
		button.custom_minimum_size.y = 50.0
		button.pressed.connect(_on_mobile_studio_action_pressed.bind(action_name))
		row.add_child(button)
		host.mobile_studio_action_buttons[action_name] = button

func _on_mobile_studio_action_pressed(action_name: String) -> void:
	match action_name:
		"Select":
			host._set_shape("Select")
		"Move", "Scale", "Rotate":
			host._set_shape("Select")
			host._set_transform_mode(action_name.to_lower())
		"Part":
			host._place_shape_from_ribbon("Box")
		"Undo":
			host._undo_editor_action()
		"Redo":
			host._redo_editor_action()
		"Explorer", "Properties", "Toolbox":
			_toggle_mobile_studio_panel(action_name.to_lower())
		"Save":
			host._on_save_button_pressed()
		"Publish":
			host._on_publish_pressed()
		"Play", "Stop", "Reset":
			host._on_studio_test_control_pressed(action_name)

func _toggle_mobile_studio_panel(window_name: String) -> void:
	if window_name == "toolbox":
		var next_visible := host.toolbox_dock_panel != null and not host.toolbox_dock_panel.visible
		if host.right_side != null:
			host.right_side.visible = false
		if host.toolbox_dock_panel != null:
			host.toolbox_dock_panel.visible = next_visible
		return
	if host.toolbox_dock_panel != null:
		host.toolbox_dock_panel.visible = false
	if host.right_side == null:
		return
	var target := host.explorer_dock_panel if window_name == "explorer" else host.properties_dock_panel
	var next_visible := not (host.right_side.visible and target != null and target.visible)
	host.right_side.visible = next_visible
	if host.explorer_dock_panel != null:
		host.explorer_dock_panel.visible = next_visible and window_name == "explorer"
	if host.properties_dock_panel != null:
		host.properties_dock_panel.visible = next_visible and window_name == "properties"

func _apply_mobile_studio_layout() -> void:
	if not _is_mobile_studio_runtime():
		return
	if host.toolbox_dock_panel != null:
		host.toolbox_dock_panel.custom_minimum_size.x = 250.0
		host.toolbox_dock_panel.visible = false
	if host.right_side != null:
		host.right_side.custom_minimum_size.x = 260.0
		host.right_side.visible = false
	if host.explorer_dock_panel != null: host.explorer_dock_panel.visible = false
	if host.properties_dock_panel != null: host.properties_dock_panel.visible = false
	var status_bar := host.main_container.get_node_or_null("StatusBar") as Control if host.main_container != null else null
	if status_bar != null:
		status_bar.visible = false

func _make_mobile_round_style(fill: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style
