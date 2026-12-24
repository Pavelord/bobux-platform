extends HBoxContainer
## Optional full target in the existing accessory viewport. The anchor guide
## and the body use the same units; fitting itself never depends on this view.
const Probe := preload("res://addons/roblox_studio/studio_rig_probe.gd")
const Fit := preload("res://addons/roblox_studio/studio_accessory_fit.gd")
const Movement := preload("res://addons/roblox_studio/studio_accessory_motion.gd")
const Life := preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd")
var panel: Node
var view: SubViewportContainer
var full := CheckBox.new()
var controls: Array[Button] = []
var movement: Movement
var body: Node3D
var layers := {}
var target := 0
var bounds := AABB()
var focus := AABB()
var zoom := 1.0
var pan := Vector2.ZERO
var projected := Transform3D.IDENTITY
var last_size := Vector2.ZERO


func build(host: Node) -> void:
	name = "TargetView"
	panel = host
	view = panel.preview
	full.name = "ViewFullRig"
	full.text = "Full rig"
	full.tooltip_text = "See this body and its supported outfit. Drag to orbit; right-drag to pan."
	full.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full.toggled.connect(_toggle)
	add_child(full)
	_button("FitZoomOut", "−", "Zoom out", _zoom.bind(1.0 / 1.35))
	_button("FitZoomIn", "+", "Zoom in", _zoom.bind(1.35))
	_button("FitCenterView", "Frame", "Frame the whole body again", _center)
	movement = Movement.new()
	panel.form.add_child(movement)
	movement.build(self)
	view.gui_input.connect(_input_view)
	reset_target()


func _button(id: String, title: String, help: String, action: Callable) -> void:
	var button := Button.new()
	button.name = id
	button.text = title
	button.tooltip_text = help
	button.accessibility_name = help
	button.custom_minimum_size.x = 28
	button.pressed.connect(action)
	add_child(button)
	controls.append(button)


func reset_target() -> void:
	set_process(false)
	full.set_pressed_no_signal(false)
	full.disabled = true
	for button in controls: button.disabled = true
	movement.finish()
	if is_instance_valid(body):
		Life.detach_render_tree(body)
		body.free()
	view._meshes.clear()
	view._links.clear()
	body = null
	layers.clear()
	target = 0
	zoom = 1.0
	pan = Vector2.ZERO


func _toggle(enabled: bool) -> void:
	if panel.chosen.is_empty() or not panel._active(): return
	if enabled:
		var rig := Fit.matching_rig(panel.host, panel.chosen)
		var inspected := Probe.capture(rig)
		if inspected.has("error"):
			full.set_pressed_no_signal(false)
			panel.hint.text = str(inspected.error)
			return
		body = Node3D.new()
		body.name = "FitMannequin"
		view._stage.add_child(body)
		layers = Probe.populate(view, rig, inspected, body)
		target = rig.get_instance_id()
		bounds = _bounds()
		set_process(true)
		for button in controls: button.disabled = false
		movement.begin()
	else:
		reset_target()
	panel._choose_mount(panel.chosen.slot)


func _bounds() -> AABB:
	var result := AABB()
	for part: MeshInstance3D in view._meshes.values():
		var box := part.transform * part.mesh.get_aabb()
		result = box if not result.has_volume() else result.merge(box)
	# Decals sit against the body; allow the extra framing room only for
	# attached geometry close enough to be meaningful on this character.
	var nearby := result.grow(maxf(1.0, result.size.y))
	for piece: MeshInstance3D in layers.extras:
		var parent := piece.get_parent() as MeshInstance3D
		var box := (parent.transform * piece.transform) * piece.mesh.get_aabb()
		if box.is_finite() and nearby.encloses(box): result = result.merge(box)
	return result


func refresh(fit: Dictionary) -> void:
	full.disabled = false
	if not full.button_pressed or not is_instance_valid(body): return
	var state: Dictionary = panel.chosen
	if target != state.id: return
	# A fitting unit is a stud of the unscaled rig in pin space. Remove
	# exactly the target scale, not the map's unit or the part dimensions.
	body.transform = state.frame.affine_inverse().scaled(Vector3.ONE / state.factor)
	movement.reanchor()
	panel.guide.hide()
	panel.frame.visible = not fit.fits
	focus = (body.transform * bounds).merge(fit.bounds)
	_align()
	if fit.fits:
		panel.hint.text = "Full rig • drag to orbit, right-drag to pan."
		if layers.missed > 0: panel.hint.text += " %d pieces omitted." % layers.missed


func _align() -> void:
	if not is_instance_valid(body): return
	var camera := view._screen.get_camera_3d() as Camera3D
	if camera == null: return
	projected = view._stage.transform
	last_size = view.size
	var frame := focus
	if movement.mode == 0: frame = frame.grow(.5)
	if movement.mode == 1: frame = frame.merge(AABB(frame.position + Vector3.UP * 1.4, frame.size)).grow(.45)
	if movement.mode == 2: frame = frame.grow(1.45)
	var box := projected * frame
	var center := box.get_center()
	var aspect := maxf(.4, view.size.x / maxf(1.0, view.size.y))
	camera.position = Vector3(center.x + pan.x, center.y + pan.y, 24)
	camera.size = maxf(box.size.y + .5, (box.size.x + .5) / aspect) / zoom
	view._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _zoom(factor: float) -> void:
	zoom = clampf(zoom * factor, .65, 4.0)
	_align()


func _center() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	_align()


func _input_view(event: InputEvent) -> void:
	if not is_instance_valid(body) or not event is InputEventMouseMotion: return
	if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var camera := view._screen.get_camera_3d() as Camera3D
		if camera == null: return
		pan += Vector2(-event.relative.x, event.relative.y) * (camera.size / maxf(view.size.y, 1.0))
		pan = pan.clamp(Vector2(-8, -8), Vector2(8, 8))
		_align()
		view.accept_event()


func _process(_delta: float) -> void:
	if is_instance_valid(body) and (view._stage.transform != projected or view.size != last_size): _align()