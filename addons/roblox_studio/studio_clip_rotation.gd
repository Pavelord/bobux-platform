extends Control
## Pose handles belong only to the isolated inspector preview. They do not
## attach to the live rig, write scene poses, or change the Studio camera.
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const COLORS := [Color("#D74B50"), Color("#188849"), Color("#256CD7")]
const MIRROR := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
const STEPS := 72
const HIT := 5.0
var editor: Window
var view: SubViewportContainer
var button: Button
var move_button: Button
var _moving := false
var _distance := 0.0
var center := Vector2.ZERO
var paths: Array[PackedVector2Array] = []
var _directions: Array[Vector2] = []
var _last := Transform3D.IDENTITY
var _last_size := Vector2.ZERO
var _last_target := -1
var _axis := -1
var _hover := -1
var _source: RefCounted
var _time := 0.0
var _initial := {}
var _trial := {}
var _anchor := Vector2.ZERO
var _start := 0.0
var _angle := 0.0


func setup(window: Window, toggle: Button, move: Button) -> void:
	editor = window
	view = editor.preview
	button = toggle
	move_button = move
	button.toggle_mode = true
	move_button.toggle_mode = true
	button.tooltip_text = "Show rotation rings. R switches modes in the preview."
	move_button.tooltip_text = "Show translation arrows. R switches modes in the preview."
	button.toggled.connect(_mode.bind(false))
	move_button.toggled.connect(_mode.bind(true))
	view.focus_mode = Control.FOCUS_CLICK
	for control: Control in [button, move_button, view]:
		control.gui_input.connect(_switch_key.bind(control))
	name = "ClipRotation"
	view.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	focus_mode = Control.FOCUS_CLICK
	editor.target.item_selected.connect(_selected)
	editor.focus_exited.connect(_cancel)
	focus_exited.connect(_cancel)
	mouse_exited.connect(func():
		_hover = -1
		queue_redraw())
	_enable(false)


func _selected(_i: int) -> void:
	_mode(true, _moving)


func _mode(enabled: bool, move: bool) -> void:
	_moving = move
	button.set_pressed_no_signal(enabled and not move)
	move_button.set_pressed_no_signal(enabled and move)
	tooltip_text = ("Move along an axis in studs. Shift inverts Snap. " if move else "Drag a ring to rotate. Shift snaps to 15 degrees. ") + "R switches modes. Esc cancels."
	_enable(enabled)
	if visible: grab_focus()


func _switch_key(event: InputEvent, owner: Control) -> void:
	# Listen only to the preview and these two controls. Never intercept a
	# name, a spin field, the scene's shortcuts or another inspector.
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed: return
	if event.keycode != KEY_R and event.physical_keycode != KEY_R: return
	if _axis >= 0 or editor.playing or not editor.visible or not owner.has_focus(): return
	owner.accept_event()
	_mode(true, not _moving)


func _enable(enabled: bool) -> void:
	_cancel()
	set_process(enabled)
	_last_target = -1
	_hover = -1
	visible = enabled and not editor.playing
	if visible: _project()


func _process(_delta: float) -> void:
	if not editor.visible or editor.playing:
		_cancel()
		hide()
		return
	if not visible: show()
	if _axis < 0: _project()
	elif not _valid(): _cancel()


func _project() -> void:
	var index: int = editor.target.selected
	if index < 0 or index >= view._links.size() or size.x < 50 or size.y < 50: return
	var link: Dictionary = view._links[index]
	var limb: MeshInstance3D = view._meshes[link.to]
	var camera: Camera3D = view._screen.get_camera_3d()
	if camera == null: return
	if _last_target == index and _last == limb.global_transform and size == _last_size: return
	_last = limb.global_transform
	_last_target = index
	_last_size = size
	# The preview stores inverse C1. Remove render-only scaling, then bring
	# the child back to its joint pivot: Part1 * C1 = Part0 * C0 * pose.
	var c1: Transform3D = link.c1.affine_inverse()
	var joint := _last.orthonormalized() * Transform3D(MIRROR * c1.basis * MIRROR, MIRROR * c1.origin)
	var ratio := size / Vector2(view._screen.size)
	center = camera.unproject_position(joint.origin) * ratio
	paths.clear()
	_directions.clear()
	queue_redraw()
	if not Rect2(Vector2.ZERO, size).has_point(center): return
	# Pose.Translation is relative to Part0 * C0, not the already-rotated
	# child axes. Its origin is in studs, irrespective of map render scale.
	if _moving:
		var parent: Node3D = view._meshes.get(link.from, view._stage)
		joint.basis = parent.global_transform.orthonormalized().basis * MIRROR * link.c0.basis * MIRROR
	var extent := 0.0
	for direction: Vector3 in AXES:
		var ray := camera.unproject_position(joint * (MIRROR * direction)) * ratio - center
		_directions.append(ray)
		extent = maxf(extent, ray.length())
	if extent < 0.01: return
	if _moving:
		for axis in 3:
			# Avoid unstable, effectively end-on drags. Orbit to expose them.
			if _directions[axis].length() < extent * .12: _directions[axis] = Vector2.ZERO
		return
	var radius := clampf(minf(minf(center.x, center.y), minf(size.x - center.x, size.y - center.y)) - 4.0, 18.0, 38.0)
	for i in 3: _directions[i] *= radius / extent
	for axis in 3:
		var line := PackedVector2Array()
		for n in STEPS + 1: line.append(_point(axis, TAU * n / STEPS))
		paths.append(line)


func _point(axis: int, angle: float) -> Vector2:
	return center + _directions[(axis + 1) % 3] * cos(angle) + _directions[(axis + 2) % 3] * sin(angle)


func _hit(p: Vector2) -> Vector2:
	var closest := Vector2(-1, 0)
	if p.distance_squared_to(center) < 64.0: return closest
	var best := HIT * HIT
	if _moving:
		for axis in _directions.size():
			var d := _directions[axis].normalized()
			if d.is_zero_approx(): continue
			var nearest := center + d * clampf(d.dot(p - center), -46.0, 46.0)
			var distance := p.distance_squared_to(nearest)
			if distance < best:
				best = distance
				closest = Vector2(axis, 0)
		return closest
	for axis in paths.size():
		var line := paths[axis]
		for segment in STEPS:
			var a := line[segment]
			var d := line[segment + 1] - a
			var t := clampf(d.dot(p - a) / maxf(0.0001, d.length_squared()), 0.0, 1.0)
			var distance := p.distance_squared_to(a + d * t)
			if distance < best:
				best = distance
				closest = Vector2(axis, TAU * (segment + t) / STEPS)
	return closest


func _has_point(p: Vector2) -> bool:
	# Everywhere except the colored arcs must still reach orbit and picking.
	return not editor.playing and Rect2(Vector2.ZERO, size).has_point(p) and _hit(p).x >= 0.0


func _valid() -> bool:
	return editor.clip == _source and editor.target.selected == _last_target and size == _last_size \
			and is_equal_approx(editor.clock, _time) and editor.visible and not editor.playing


func _begin(p: Vector2) -> void:
	var hit := _hit(p)
	if hit.x < 0.0 or editor.playing: return
	grab_focus()
	_axis = int(hit.x)
	_start = hit.y
	_angle = 0.0
	_distance = 0.0
	_anchor = p
	_time = editor.clock
	_source = editor.clip
	_initial = _source.sample(_time)
	queue_redraw()


func _translate(p: Vector2, shift: bool) -> void:
	var part: String = _source.joints[_last_target][2]
	var pose: Transform3D = _initial.get(part, Transform3D.IDENTITY)
	var pixels := _directions[_axis]
	var delta := (p - _anchor).dot(pixels) / pixels.length_squared()
	var host: Node = editor.host
	var enabled: bool = not is_instance_valid(host.snap_enabled_check) or host.snap_enabled_check.button_pressed
	var step := float(host.snap_step_spin.value) if is_instance_valid(host.snap_step_spin) else 1.0
	delta = snappedf(delta, maxf(.01, step) if enabled != shift else .01)
	if p.distance_to(_anchor) < 3.0: delta = 0.0
	var old := pose.origin[_axis]
	pose.origin[_axis] = clampf(old + delta, -32.0, 32.0) if delta != 0.0 else old
	_distance = pose.origin[_axis] - old
	_trial = _initial.duplicate()
	_trial[part] = pose
	view.show_pose(_trial)
	editor.status.text = "%s    %s  %.2f studs    /    Esc to cancel" % [part, "XYZ"[_axis], pose.origin[_axis]]
	queue_redraw()


func _update_preview(p: Vector2, snap: bool) -> void:
	if _moving:
		_translate(p, snap)
		return
	var x := _directions[(_axis + 1) % 3]
	var y := _directions[(_axis + 2) % 3]
	var determinant := x.cross(y)
	# Resolve cursor angle in the projected local plane. When the ring is
	# nearly edge-on, use its screen tangent instead of an unstable inverse.
	if p.distance_to(_anchor) < 3.0:
		_angle = 0.0
	elif absf(determinant) > maxf(x.length_squared(), y.length_squared()) * .12:
		var v := p - center
		_angle = wrapf(atan2(x.cross(v) / determinant, v.cross(y) / determinant) - _start, -PI, PI)
	else:
		var tangent := y * cos(_start) - x * sin(_start)
		_angle = tangent.normalized().dot(p - _anchor) / maxf(x.length(), y.length())
	if snap: _angle = snappedf(_angle, PI / 12.0)
	var part: String = _source.joints[_last_target][2]
	var before: Transform3D = _initial.get(part, Transform3D.IDENTITY)
	_trial = _initial.duplicate()
	_trial[part] = Transform3D(before.basis * Basis(AXES[_axis], _angle), before.origin)
	view.show_pose(_trial)
	editor.status.text = "%s    %s  %.1f degrees    /    Esc to cancel" % [part, "XYZ"[_axis], rad_to_deg(_angle)]
	queue_redraw()


func _finish(p: Vector2, snap: bool) -> void:
	if not _valid():
		_cancel()
		return
	_update_preview(p, snap)
	_axis = -1
	_source = null
	if absf(_distance if _moving else wrapf(_angle, -PI, PI)) > .0005:
		editor._write_pose(_trial)
		editor._set_time(_time)
	else:
		view.show_pose(_initial)
		editor.status.text = "Drag an arrow to move the joint." if _moving else "Drag a ring to set a joint rotation."
	_project()
	queue_redraw()


func _cancel() -> void:
	if _axis < 0: return
	_axis = -1
	_source = null
	if is_instance_valid(view) and view.is_inside_tree() and is_instance_valid(editor):
		view.show_pose(editor.clip.sample(editor.clock))
		editor.status.text = "Move cancelled." if _moving else "Rotation cancelled."
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey: _switch_key(event, self)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed: _begin(event.position)
		elif _axis >= 0: _finish(event.position, event.shift_pressed)
	elif event is InputEventMouseMotion:
		if _axis < 0:
			_hover = int(_hit(event.position).x)
			queue_redraw()
		elif not (event.button_mask & MOUSE_BUTTON_MASK_LEFT) or not _valid():
			_cancel()
		else:
			accept_event()
			_update_preview(event.position, event.shift_pressed)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and _axis >= 0:
		accept_event()
		_cancel()


func _draw_move() -> void:
	var pivot := center
	if _axis >= 0:
		pivot += _directions[_axis] * _distance
		draw_line(center, pivot, COLORS[_axis], 1.0, true)
	for axis in _directions.size():
		var d := _directions[axis].normalized()
		if d.is_zero_approx(): continue
		var selected := (_axis if _axis >= 0 else _hover) == axis
		var side := Vector2(-d.y, d.x) * (5.0 if selected else 4.0)
		for sign_ in [-1.0, 1.0]:
			var ray := d * float(sign_)
			var tip := pivot + ray * 46.0
			var wing := tip - ray * 8.0
			var arrow := PackedVector2Array([pivot + ray * 8.0, tip, wing - side, wing + side, tip])
			draw_polyline(arrow, Color(1, 1, 1, .8), 4.5, true)
			draw_polyline(arrow, COLORS[axis], 3.0 if selected else 2.0, true)
	draw_circle(pivot, 4.0, Color.WHITE)


func _draw() -> void:
	if _moving:
		_draw_move()
		return
	for axis in paths.size():
		var selected := (_axis if _axis >= 0 else _hover) == axis
		draw_polyline(paths[axis], Color(1, 1, 1, .75), 4.0 if selected else 3.0, true)
		draw_polyline(paths[axis], COLORS[axis], 3.0 if selected else 1.8, true)
	if _axis >= 0:
		draw_line(center, _point(_axis, _start + _angle), COLORS[_axis], 2.0, true)
		draw_circle(_point(_axis, _start + _angle), 4.5, COLORS[_axis])
