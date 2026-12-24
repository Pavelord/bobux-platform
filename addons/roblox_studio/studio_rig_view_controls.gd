extends VBoxContainer
## Setup owns this camera. Orbit never moves the character or changes the
## shared Clip Editor preview. Turning the camera and playing a pose are
## independent, including when the timeline has been paused or scrubbed.
const ZOOM_STEP := 1.25
const MIN_ZOOM := .5
const MAX_ZOOM := 3.0
const TURN := PI / 6.0
var view: SubViewportContainer
var camera: Camera3D
var neutral := Transform3D.IDENTITY
var center := Vector3.ZERO
var radius := 0.0
var base_size := 7.25
var yaw := 0.0
var pitch := 0.0
var zoom := 1.0
var orbit: Button
var closer: Button
var farther: Button


func mount(preview: SubViewportContainer) -> void:
	name = "CheckView"
	view = preview
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var surface := MarginContainer.new()
	surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(surface)
	# Keep the old shared view's model-rotation input away from this
	# standalone camera. The overlay only covers the preview rectangle.
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(view)
	var hit := Control.new()
	hit.name = "OrbitSurface"
	hit.tooltip_text = "Drag to orbit. Scroll to zoom."
	hit.mouse_default_cursor_shape = Control.CURSOR_DRAG
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.gui_input.connect(_input_view)
	surface.add_child(hit)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(bar)
	_button(bar, "Left", "Left", "Orbit one step to the left", _turn.bind(-TURN))
	_button(bar, "Right", "Right", "Orbit one step to the right", _turn.bind(TURN))
	orbit = _button(bar, "Orbit", "Orbit", "Turn continuously, even with the pose paused", _auto)
	orbit.toggle_mode = true
	farther = _button(bar, "ZoomOut", "−", "Zoom out", _zoom.bind(1.0 / ZOOM_STEP))
	closer = _button(bar, "ZoomIn", "+", "Zoom in", _zoom.bind(ZOOM_STEP))
	_button(bar, "Reset", "Reset", "Reset camera and zoom", _reset)
	set_process(false)


func _button(row: HBoxContainer, key: String, label: String, help: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = "CheckView" + key
	button.text = label
	button.accessibility_name = help
	button.tooltip_text = help
	button.custom_minimum_size = Vector2(26, 26)
	button.pressed.connect(action)
	row.add_child(button)
	return button


func frame(value: float) -> void:
	if not is_instance_valid(camera):
		camera = view._screen.get_camera_3d()
		if camera == null: return
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		neutral = camera.transform
		radius = maxf(1.0, absf(neutral.origin.z))
		center = neutral.origin - neutral.basis.z * radius
	base_size = value
	_apply()


func _apply() -> void:
	if not is_instance_valid(camera) or not camera.is_inside_tree(): return
	yaw = wrapf(yaw, -PI, PI)
	pitch = clampf(pitch, -.85, .85)
	var basis := neutral.basis * Basis.from_euler(Vector3(pitch, yaw, 0.0))
	camera.transform = Transform3D(basis, center + basis.z * radius)
	camera.size = base_size / zoom
	closer.disabled = zoom >= MAX_ZOOM
	farther.disabled = zoom <= MIN_ZOOM
	view._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _stop() -> void:
	orbit.set_pressed_no_signal(false)
	set_process(false)


func _reset() -> void:
	_stop()
	yaw = 0.0
	pitch = 0.0
	zoom = 1.0
	_apply()


func _auto() -> void:
	set_process(orbit.button_pressed)


func _turn(amount: float) -> void:
	_stop()
	yaw += amount
	_apply()


func _zoom(multiplier: float) -> void:
	zoom = clampf(zoom * multiplier, MIN_ZOOM, MAX_ZOOM)
	_apply()


func _input_view(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _zoom(ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0 / ZOOM_STEP)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_stop()
		yaw -= event.relative.x * .012
		pitch -= event.relative.y * .01
		_apply()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or not is_instance_valid(camera):
		_stop()
		return
	yaw += delta * TAU / 15.0
	_apply()