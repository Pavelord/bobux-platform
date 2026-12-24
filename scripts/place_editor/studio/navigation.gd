extends "res://scripts/place_editor/studio/controller.gd"

const PartCue := preload("res://addons/roblox_studio/studio_orientation_indicator.gd")
var _orientation: PartCue
var _right_target := 0
var _right_start := Vector2.ZERO
var _right_motion := Vector2.ZERO
var _right_pose := Transform3D.IDENTITY

var _alt_target := 0
var _alt_point := Vector2.ZERO
var _alt_motion := Vector2.ZERO
var _alt_pose := Transform3D.IDENTITY
var _pan_depth := 0.0
var _pan_pixel := Vector2.ZERO
var _yaw_target_id := 0
var _yaw_target_pose := Transform3D.IDENTITY
var _yaw_camera_pose := Transform3D.IDENTITY
var _yaw_center := Vector3.ZERO

func _process_movement(delta: float) -> void:
	if host.studio_playtest_active and host.studio_test_mode!="Run":
		host.velocity = Vector3.ZERO
		return
	if host._is_text_input_focused():
		host.velocity = Vector3.ZERO
		return
	var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if host.mobile_studio_move_vector.length() > 0.05:
		input_dir = host.mobile_studio_move_vector

	var up_dir = 0.0
	if Input.is_physical_key_pressed(KEY_E): up_dir += 1.0
	if Input.is_physical_key_pressed(KEY_Q): up_dir -= 1.0

	var viewport_has_keyboard_focus := host.viewport_container_node == null or not is_instance_valid(host.viewport_container_node) or host.viewport_container_node.has_focus() or host.is_dragging
	if not viewport_has_keyboard_focus and host.mobile_studio_move_vector.length() <= 0.05:
		host.velocity = host.velocity.lerp(Vector3.ZERO, State.ACCELERATION * delta)
		return

	var direction = (host.camera.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	direction += host.camera.transform.basis.y * up_dir

	var current_speed = State.MAX_SPEED
	if Input.is_physical_key_pressed(KEY_SHIFT):
		current_speed *= 2.5
	if host.mobile_studio_move_vector.length() > 0.05:
		current_speed *= 0.82

	if direction.length() > 0.001:
		host.velocity = host.velocity.lerp(direction * current_speed, State.ACCELERATION * delta)
	else:
		host.velocity = host.velocity.lerp(Vector3.ZERO, State.ACCELERATION * delta)

	host.camera.position += host.velocity * delta
	_reset_studio_camera_interpolation()

func _reset_studio_camera_interpolation() -> void:
	if host.camera == null:
		return
	host.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.camera.reset_physics_interpolation()

func _apply_camera_look_delta(relative: Vector2) -> void:
	if host.camera == null or relative.is_zero_approx():
		return
	# Imported cameras retain a reflected basis to match native projection.
	# Euler decomposition turns that reflection into negative scale and a PI
	# roll. Rotate the actual basis instead of editing those ambiguous angles.
	var handedness := signf(host.camera.global_basis.determinant())
	var basis := Basis(Vector3.UP, -relative.x * State.MOUSE_SENSITIVITY * handedness) * host.camera.global_basis
	var forward := -basis.z.normalized()
	var elevation := asin(clampf(forward.dot(Vector3.UP), -1.0, 1.0))
	var next_elevation := clampf(elevation - relative.y * State.MOUSE_SENSITIVITY, deg_to_rad(-89.5), deg_to_rad(89.5))
	basis = Basis(basis.x.normalized(), (next_elevation - elevation) * handedness) * basis
	host.camera.global_basis = basis
	_reset_studio_camera_interpolation()

func _look_studio_camera_at(target: Vector3, up: Vector3 = Vector3.UP) -> void:
	var direction := target - host.camera.global_position
	if direction.length_squared() < .000001:
		return
	var handedness := signf(host.camera.global_basis.determinant())
	if absf(direction.normalized().dot(up.normalized())) > .9999:
		# Top/Bottom axis views need a screen-up perpendicular to the view.
		up = host.camera.global_basis.y.normalized()
		if absf(direction.normalized().dot(up)) > .9999:
			up = Vector3.FORWARD
	var basis := Basis.looking_at(direction, up)
	if handedness < 0:
		basis.x = -basis.x
	host.camera.global_basis = basis

func _cycle_target() -> int:
	if host.current_editor_tool != "select" or host.current_shape != "Select" or not host._ribbon_controller.part_key.is_empty():
		return 0
	if host._is_mobile_studio_runtime() or host._is_studio_editing_locked(false) or host.is_restoring_history or not is_instance_valid(host.camera):
		return 0
	var selected := host.editor_selection.get_nodes()
	if selected.size() != 1 or not selected[0] is Node3D or not host.placement_parent.is_ancestor_of(selected[0]):
		return 0
	return selected[0].get_instance_id()

func cancel_pan() -> void:
	_pan_depth = 0.0

func interrupt_pan(event: InputEvent) -> bool:
	if _pan_depth == 0.0:
		return false
	# Release may go to another dock. Don't consume its input or capture the mouse.
	if host.studio_playtest_active or event is InputEventMouseButton:
		cancel_pan()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_pan()
		return true
	elif event is InputEventMouseMotion:
		var panel: SubViewportContainer = host.viewport_container_node
		if not (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) or not is_instance_valid(panel) or not panel.get_global_rect().has_point(event.position):
			cancel_pan()
	return false

func pan_input(event: InputEventMouse, from_root := false) -> bool:
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_MIDDLE:
			return false
		cancel_pan()
		if not event.pressed:
			return not from_root
	elif not event is InputEventMouseMotion or _pan_depth == 0.0:
		return false
	elif not (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
		cancel_pan()
		return false

	var panel: SubViewportContainer = host.viewport_container_node
	var camera: Camera3D = host.camera
	if not is_instance_valid(panel) or not panel.is_visible_in_tree() or not is_instance_valid(camera):
		cancel_pan()
		return false
	var point := event.position
	if from_root:
		point = panel.get_global_transform_with_canvas().affine_inverse() * point
	if not Rect2(Vector2.ZERO, panel.size).has_point(point):
		cancel_pan()
		return false
	if (host.is_dragging or host.is_orbit_dragging or host.is_gizmo_dragging or host.is_box_selecting
			or (event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT))
			or host.is_restoring_history or host._is_studio_editing_locked(false) or host._is_mobile_studio_runtime()):
		cancel_pan()
		return true

	var pixel := _viewport_container_to_subviewport_position(point)
	if event is InputEventMouseButton:
		# Pick once. Keep the surface under the cursor on a fixed camera plane.
		# Empty space shares orbit's 16-unit reference; cap distant sky geometry.
		var hit: Dictionary = host._get_ray_intersection(State.SELECTION_RAY_MASK, pixel)
		var depth := 16.0
		if hit.get("position") is Vector3:
			var surface: Vector3 = hit.position
			depth = (surface - camera.global_position).dot(-camera.global_basis.z.normalized())
		_pan_depth = clampf(depth, 0.05, 256.0) if is_finite(depth) else 16.0
	else:
		var delta: Vector3 = camera.project_position(_pan_pixel, _pan_depth) - camera.project_position(pixel, _pan_depth)
		if delta.is_finite():
			camera.global_position += delta
			_reset_studio_camera_interpolation()
	host.velocity = Vector3.ZERO
	_pan_pixel = pixel
	return true

func cancel_look() -> void:
	_right_target = 0
	if not host.is_dragging:
		return
	host.is_dragging = false
	if not host.studio_playtest_active and not host.is_orbit_dragging:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func interrupt_look(event: InputEvent) -> bool:
	if not host.is_dragging:
		return false
	var panel: SubViewportContainer = host.viewport_container_node
	if host.studio_playtest_active or not is_instance_valid(panel) or not panel.is_visible_in_tree():
		cancel_look()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_look()
		return true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		if not panel.get_global_rect().has_point(event.position):
			cancel_look()
	elif _right_target != 0 and event is InputEventMouseMotion:
		if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) or not panel.get_global_rect().has_point(event.position):
			cancel_look()
	elif _right_target != 0 and ((event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed)):
		# Middle pressed during a pending click is neither a pan nor a look.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
			cancel_look()
			return true
		_right_target = 0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return false

func look_button(button: InputEventMouseButton, from_root := false) -> bool:
	var panel: SubViewportContainer = host.viewport_container_node
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		cancel_look()
		return false
	var canvas := panel.get_global_transform_with_canvas()
	var local := canvas.affine_inverse() * button.position if from_root else button.position
	var inside := Rect2(Vector2.ZERO, panel.size).has_point(local)
	var plain := not (button.alt_pressed or button.ctrl_pressed or button.shift_pressed or button.meta_pressed) \
		and (button.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE)) == 0
	if button.pressed:
		if not inside:
			return false
		if button.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			cancel_pan()
			return true
		if from_root:
			panel.grab_focus()
		# Delay capture only on the already selected standalone Part. All
		# other presses still enter camera look immediately.
		_right_target = PartCue.target_id(host, _viewport_container_to_subviewport_position(local)) if plain else 0
		host.is_dragging = true
		host.is_orbit_dragging = false
		if _right_target != 0:
			_right_start = canvas * local
			_right_motion = Vector2.ZERO
			_right_pose = host.camera.global_transform
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true
	if not host.is_dragging:
		return false
	var target := _right_target
	cancel_look()
	if target == 0 or not inside or not plain or not is_instance_valid(host.camera) or host.camera.global_transform != _right_pose:
		return true
	if (canvas * local).distance_to(_right_start) >= State.BOX_SELECT_MIN_DRAG:
		return true
	if target != PartCue.target_id(host, _viewport_container_to_subviewport_position(local)):
		return true
	if not is_instance_valid(_orientation):
		_orientation = PartCue.new()
		_orientation.install(host)
	_orientation.offer(target, _right_start)
	return true

func look_motion(relative: Vector2) -> void:
	if _right_target != 0:
		_right_motion += relative
		if _right_motion.length() < State.BOX_SELECT_MIN_DRAG:
			return
		# Deliver all travel once on threshold crossing, including jitter.
		relative = _right_motion
		_right_target = 0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_camera_look_delta(relative)

func orbit_button(button: InputEventMouseButton, pixel: Vector2) -> void:
	if button.pressed:
		_alt_target = 0
		if button.alt_pressed and not (host.is_dragging or button.ctrl_pressed or button.shift_pressed or button.meta_pressed):
			_alt_target = _cycle_target()
		if _alt_target != 0:
			# Do not capture or recenter the pointer until this becomes a drag.
			_alt_point = pixel
			_alt_pose = host.camera.global_transform
			_alt_motion = Vector2.ZERO
			host.is_orbit_dragging = true
		else:
			_begin_studio_orbit()
		return
	var selected_id := _alt_target if host.is_orbit_dragging else 0
	cancel_orbit()
	if selected_id == 0 or selected_id != _cycle_target() or host.camera.global_transform != _alt_pose:
		return
	if pixel.distance_to(_alt_point) < State.BOX_SELECT_MIN_DRAG:
		State.StudioEdit.Selection.cycle_behind(host, _alt_point, selected_id)

func cancel_orbit() -> void:
	if host.is_orbit_dragging and _alt_target == 0 and not host.is_dragging:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host.is_orbit_dragging = false
	_alt_target = 0

func _begin_studio_orbit() -> void:
	if host.camera == null:
		return
	host.orbit_pivot = host._get_selection_pivot() if not State.StudioEdit.Selection.geometry(host).is_empty() else _get_camera_orbit_fallback_pivot()
	host.is_orbit_dragging = true
	host.is_dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _apply_studio_orbit_delta(relative: Vector2) -> void:
	if host.camera == null:
		return
	if host.is_orbit_dragging and _alt_target != 0:
		_alt_motion += relative
		if _alt_motion.length() < State.BOX_SELECT_MIN_DRAG:
			return
		relative = _alt_motion
		_alt_target = 0
		_begin_studio_orbit()
	var offset := host.camera.global_position - host.orbit_pivot
	if offset.length_squared() < 0.0001:
		offset = Vector3(0, 0, 8)
	var handedness := signf(host.camera.global_basis.determinant())
	var yaw := Basis(Vector3.UP, -relative.x * State.MOUSE_SENSITIVITY * handedness)
	offset = yaw * offset
	var right := (yaw * host.camera.global_basis.x).normalized()
	var pitch := Basis(right, -relative.y * State.MOUSE_SENSITIVITY * handedness)
	var next_offset := pitch * offset
	if absf(next_offset.normalized().dot(Vector3.UP)) < 0.985:
		offset = next_offset
	host.camera.global_position = host.orbit_pivot + offset
	_look_studio_camera_at(host.orbit_pivot)
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()

func _get_camera_orbit_fallback_pivot() -> Vector3:
	if host.camera == null:
		return Vector3.ZERO
	var result: Dictionary = host._get_ray_intersection(State.SELECTION_RAY_MASK)
	var hit_position = result.get("position", null)
	if hit_position is Vector3:
		return hit_position
	return host.camera.global_position + (-host.camera.global_basis.z.normalized() * 16.0)

func _set_studio_mouse_from_viewport_container(local_position: Vector2) -> void:
	host.studio_viewport_mouse_position = _viewport_container_to_subviewport_position(local_position)

func _get_studio_mouse_position() -> Vector2:
	if host.viewport_container_node != null and is_instance_valid(host.viewport_container_node) and host.camera != null:
		var main_mouse := host.get_viewport().get_mouse_position()
		var local_mouse := host.viewport_container_node.get_global_transform_with_canvas().affine_inverse() * main_mouse
		if Rect2(Vector2.ZERO, host.viewport_container_node.size).has_point(local_mouse):
			_set_studio_mouse_from_viewport_container(local_mouse)
	return host.studio_viewport_mouse_position

func _viewport_container_to_subviewport_position(local_position: Vector2) -> Vector2:
	if host.viewport_container_node == null or not is_instance_valid(host.viewport_container_node):
		return local_position
	var container_size := host.viewport_container_node.size
	if container_size.x <= 0.0 or container_size.y <= 0.0:
		return local_position
	var viewport_size := container_size
	if host.camera != null and host.camera.get_viewport() != null:
		viewport_size = Vector2(host.camera.get_viewport().size)
	return Vector2(
		clampf(local_position.x / container_size.x, 0.0, 1.0) * viewport_size.x,
		clampf(local_position.y / container_size.y, 0.0, 1.0) * viewport_size.y
	)

func _on_studio_viewport_gui_input(event: InputEvent) -> void:
	if not host.is_inside_tree():
		return
	if (not host.studio_playtest_active or host.studio_test_mode=="Run") and event is InputEventMouseButton:
		if not host._ribbon_controller.part_key.is_empty() and State.StudioEdit.handle_part_key(host, event, _viewport_container_to_subviewport_position(event.position)):
			host.accept_event()
			return
		if preload("res://addons/roblox_studio/studio_color_paint.gd").handle(host,event,_viewport_container_to_subviewport_position(event.position)):
			host.accept_event()
			return
	if host._is_mobile_studio_runtime() and host._handle_mobile_studio_viewport_input(event):
		host.accept_event()
		return
	# During Play the embedded SubViewport owns pointer input. Do not consume the
	# event here: SubViewportContainer will forward it to the player camera and
	# runtime GUI after this handler returns.
	if host.studio_playtest_active:
		if host.studio_test_mode=="Run":
			if event is InputEventMouseButton:
				_set_studio_mouse_from_viewport_container(event.position)
				if event.button_index==MOUSE_BUTTON_RIGHT:
					Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
				elif event.button_index==MOUSE_BUTTON_LEFT:
					if event.pressed:
						host.get_viewport().gui_release_focus()
						host.viewport_container_node.grab_focus()
						var point:=_viewport_container_to_subviewport_position(event.position)
						host._begin_box_selection(point,host._get_block_from_ray_result(host._get_ray_intersection(State.SELECTION_RAY_MASK,point)),event.ctrl_pressed or event.shift_pressed)
					else:host._complete_box_selection()
				elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
					_zoom_camera_to_mouse(event.button_index==MOUSE_BUTTON_WHEEL_UP,event.position)
			elif event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
				_apply_camera_look_delta(event.relative)
			elif event is InputEventMouseMotion and host.is_box_selecting:
				_set_studio_mouse_from_viewport_container(event.position)
				host.box_select_current=_viewport_container_to_subviewport_position(event.position)
				host._update_selection_box_visual()
			return
		if event is InputEventMouse:
			var pointer_viewport: SubViewport = host._get_studio_subviewport()
			pointer_viewport.set_meta("bobux_pointer_position", event.position * Vector2(pointer_viewport.size) / host.viewport_container_node.size.max(Vector2.ONE))
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			host.get_viewport().gui_release_focus()
			if host.viewport_container_node != null:
				host.viewport_container_node.grab_focus()
			if event.button_index == MOUSE_BUTTON_LEFT:
				var play_viewport: SubViewport = host._get_studio_subviewport()
				var viewport_position: Vector2 = event.position * Vector2(play_viewport.size) / host.viewport_container_node.size.max(Vector2.ONE)
				if preload("res://addons/roblox_runtime/roblox_interaction_runtime.gd").activate_click(play_viewport.get_camera_3d(), viewport_position, host.placement_parent, host.studio_playtest_player, LuaScriptEngine):
					host.accept_event()
					return
		var route_to_camera := false
		if event is InputEventMouseButton:
			var button := event as InputEventMouseButton
			route_to_camera = button.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		elif event is InputEventMouseMotion:
			route_to_camera = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or (
				host.studio_playtest_player != null
				and is_instance_valid(host.studio_playtest_player)
				and bool(host.studio_playtest_player.get("_embedded_camera_dragging"))
			)
		if route_to_camera and host.studio_playtest_player != null and is_instance_valid(host.studio_playtest_player):
			if host.studio_playtest_player.has_method("handle_embedded_playtest_pointer_input"):
				host.studio_playtest_player.call("handle_embedded_playtest_pointer_input", event)
			else:
				host.studio_playtest_player.call("_unhandled_input", event)
			host.accept_event()
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		_set_studio_mouse_from_viewport_container(mouse_button.position)
		if _terrain_adjustment(mouse_button):
			host.accept_event()
			return
		if mouse_button.pressed:
			host.get_viewport().gui_release_focus()
			if host.viewport_container_node:
				host.viewport_container_node.grab_focus()
		if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP or mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera_to_mouse(mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP, mouse_button.position)
			host.accept_event()
			return
		if _handle_terrain_viewport_input(mouse_button):
			host.accept_event()
			return
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			look_button(mouse_button)
			host.accept_event()
			return
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and (mouse_button.alt_pressed or host.is_orbit_dragging) and not (host.is_gizmo_dragging or host.is_box_selecting):
			orbit_button(mouse_button, host.studio_viewport_mouse_position)
			host.accept_event()
			return
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and not host.is_dragging:
			if mouse_button.pressed:
				if host.current_shape == "Select":
					State.ViewportDrag.press(host, host.studio_viewport_mouse_position, mouse_button.ctrl_pressed or mouse_button.shift_pressed)
				else:
					host._attempt_placement()
			else:
				State.ViewportDrag.release(host)
			host.accept_event()
			return
		if pan_input(mouse_button):
			host.accept_event()
			return
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_set_studio_mouse_from_viewport_container(motion.position)
		if pan_input(motion) or _terrain_adjustment(motion) or _handle_terrain_viewport_input(motion):
			host.accept_event()
			return
		if host.is_dragging:
			look_motion(motion.relative)
			host.accept_event()
		elif host.is_orbit_dragging:
			_apply_studio_orbit_delta(motion.relative)
			host.accept_event()
		elif host.is_gizmo_dragging or host.is_box_selecting:
			State.ViewportDrag.motion(host, host.studio_viewport_mouse_position)
			host.accept_event()

func _terrain_adjustment(event: InputEventMouse) -> bool:
	if host.current_editor_tool != "terrain" or host.is_dragging or host.is_orbit_dragging:
		return false
	var editor = host.roblox_terrain_editor
	if editor == null or not editor.is_brush_active() or editor._active_mode == "region" or editor._stroke_active:
		return false
	var guide = editor._guide
	return is_instance_valid(guide) and guide.is_visible_in_tree() and guide.adjustment.route(guide,event)


func _handle_terrain_viewport_input(event: InputEvent) -> bool:
	if host.current_editor_tool != "terrain" or host.roblox_terrain_editor == null or not host.roblox_terrain_editor.is_brush_active():
		return false
	if host.is_dragging or host.is_orbit_dragging:
		return false
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		if button.pressed:
			if button.alt_pressed:
				return false
			return host.roblox_terrain_editor.begin_stroke(_terrain_brush_world_position(button.ctrl_pressed or button.meta_pressed, button.shift_pressed), button.ctrl_pressed or button.meta_pressed, button.shift_pressed)
		host.roblox_terrain_editor.end_stroke()
		return true
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
			host.roblox_terrain_editor.end_stroke()
			if motion.button_mask == 0 and host.roblox_terrain_editor._active_mode != "region":
				_terrain_brush_world_position()
			return false
		return host.roblox_terrain_editor.continue_stroke(_terrain_brush_world_position(motion.ctrl_pressed or motion.meta_pressed, motion.shift_pressed), motion.ctrl_pressed or motion.meta_pressed, motion.shift_pressed)
	return false

func _terrain_brush_world_position(invert: bool = false, smooth: bool = false) -> Vector3:
	var terrain = host.roblox_terrain_editor
	if terrain != null and terrain._active_mode != "region" and is_instance_valid(terrain._guide):
		return terrain._guide.aim(invert, smooth)
	var result: Dictionary = host._get_ray_intersection(State.SELECTION_RAY_MASK)
	if result.get("position", null) is Vector3:
		var position: Vector3 = result.position
		# Sample the hit voxel, not its empty neighbor at an exact face boundary.
		var collider := result.get("collider") as Node
		if (collider is GridMap or (collider != null and collider.has_meta("bobux_terrain_surface"))) and result.get("normal") is Vector3:
			position -= (result.normal as Vector3) * 0.001
		return position
	return host._get_editor_drop_position(12.0, false)

func _single_yaw_target() -> Node3D:
	var selected := host.editor_selection.get_nodes()
	if selected.size() != 1:
		return null
	return selected[0] as Node3D

func yaw_key(left: bool) -> bool:
	var camera: Camera3D = host.camera
	if _pan_depth > 0.0 or not is_instance_valid(camera):
		return false
	var pose := camera.global_transform
	if not pose.is_finite() or is_zero_approx(pose.basis.determinant()):
		return false
	# Bobux chooses a 15-degree step. Use the same handedness as mouse look.
	var handedness := signf(pose.basis.determinant())
	var turn := Basis(Vector3.UP, deg_to_rad(15.0 if left else -15.0) * handedness)
	if _yaw_target_id != 0:
		# Reuse F's actual bounds center, not the Model origin or Alt pivot.
		# A change of selection, camera pose or target releases the orbit.
		var target := _single_yaw_target()
		if (target == null or target.get_instance_id() != _yaw_target_id or not target.is_visible_in_tree()
				or pose != _yaw_camera_pose or target.global_transform != _yaw_target_pose):
			_yaw_target_id = 0
		else:
			pose.origin = _yaw_center + turn * (pose.origin - _yaw_center)
	pose.basis = turn * pose.basis
	if not pose.is_finite():
		return false
	camera.global_transform = pose
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()
	if _yaw_target_id != 0:
		_yaw_camera_pose = camera.global_transform
	return true

func _focus_camera_on_selection() -> void:
	_yaw_target_id = 0
	var valid_blocks := preload("res://addons/roblox_studio/studio_viewport_selection.gd").geometry(host)
	if valid_blocks.is_empty() or host.camera == null:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Select a block to focus"
		return
	var min_point := Vector3(INF, INF, INF)
	var max_point := Vector3(-INF, -INF, -INF)
	var has_target := false
	for block in valid_blocks:
		# Explorer can select stored templates. Ignore them only while hidden.
		if not block.is_visible_in_tree() and preload("res://addons/roblox_studio/studio_storage_preview.gd").in_storage(block):
			continue
		has_target = true
		for point in host._get_node_world_corners(block):
			min_point = min_point.min(point)
			max_point = max_point.max(point)
	if not has_target:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Move the stored object to Workspace to focus"
		return
	var center := (min_point + max_point) * 0.5
	var bounds_size := max_point - min_point
	var distance := preload("res://addons/roblox_studio/studio_part_geometry.gd").focus_distance(host.camera, bounds_size)
	var forward := -host.camera.global_transform.basis.z.normalized()
	host.camera.global_position = center - forward * distance
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()
	var target := _single_yaw_target()
	if target != null and center.is_finite():
		_yaw_target_id = target.get_instance_id()
		_yaw_target_pose = target.global_transform
		_yaw_camera_pose = host.camera.global_transform
		_yaw_center = center
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Focused selection"

func _reset_studio_camera() -> void:
	if host.camera == null:
		return
	host.camera.global_position = Vector3(24, 24, 24)
	_look_studio_camera_at(Vector3.ZERO)
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Camera reset"

func _zoom_camera_to_mouse(zoom_in: bool, viewport_position: Vector2) -> void:
	if host.camera == null:
		return
	var ray_dir := host.camera.project_ray_normal(_viewport_container_to_subviewport_position(viewport_position)).normalized()
	var zoom_distance := 3.0 if zoom_in else -3.0
	if is_instance_valid(host.studio_layout_state): zoom_distance *= float(host.studio_layout_state.get_meta("camera_scroll_multiplier", 1.0))
	if Input.is_physical_key_pressed(KEY_SHIFT):
		zoom_distance *= 3.0
	host.camera.global_position += ray_dir * zoom_distance
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()

func _set_studio_axis_view(direction: Vector3) -> void:
	if host.camera == null:
		return
	var focus: Vector3 = host._get_selection_pivot() if not State.StudioEdit.Selection.geometry(host).is_empty() else Vector3.ZERO
	var distance := 36.0
	var dir := direction.normalized()
	host.camera.global_position = focus - dir * distance
	var up := Vector3.UP
	if absf(dir.dot(Vector3.UP)) > 0.95:
		up = Vector3.FORWARD
	_look_studio_camera_at(focus, up)
	host.velocity = Vector3.ZERO
	_reset_studio_camera_interpolation()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Viewport axis view"
