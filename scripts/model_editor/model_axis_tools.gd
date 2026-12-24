extends HFlowContainer
## Active-axis affordances only. Free mode retains the model editor gestures.
const Style = preload("res://scripts/creation_hub/workshop_sources.gd")
const History = preload("res://scripts/model_editor/model_edit_history.gd")
const COLORS := [Color("#ff7377"), Color("#70e79e"), Color("#70b6ff")]
const NAMES := ["X", "Y", "Z"]
const FREE := -1
enum ToolMode { SELECT, MOVE, SCALE, ROTATE }

var axis := FREE
var local := false
var guide := preload("res://scripts/model_editor/model_axis_guide.gd").new()
var _editor: Control
var _tool: int = ToolMode.SELECT
var _buttons: Array[Button] = []
var _orientation: Button
var _entry: HBoxContainer
var _caption: Label
var _value: LineEdit
var _hint: Label
var _handle := 0
var _start_angle := NAN
var _screen_direction := Vector2.ZERO
var _world_px := 0.0
var _extent := 0.0

func setup(editor: Control, overlay: Control) -> void:
	_editor = editor
	name = "ModelAxisTools"
	add_theme_constant_override("h_separation", 10)
	add_theme_constant_override("v_separation", 3)
	# A hidden Control is skipped by MarginContainer. Reserve the viewport's
	# layout even in Free mode, otherwise the first handle starts at (0,0)
	# and its size check can keep it hidden forever.
	var layer := Control.new()
	layer.name = "ModelAxisLayer"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(layer)
	layer.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", 4)
	add_child(group)
	for i in range(-1, 3):
		var title: String = "Free" if i < 0 else NAMES[i]
		var button := _button(group, "ModelAxis" + title, title, choose.bind(i))
		var ink: Color = Style.INK if i < 0 else COLORS[i]
		button.toggle_mode = true
		button.add_theme_color_override("font_color", ink)
		button.add_theme_color_override("font_pressed_color", Style.BASE)
		button.add_theme_color_override("font_hover_pressed_color", Style.BASE)
		for state in ["pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, Style.panel(ink, ink, 5, 5))
		button.tooltip_text = "Default tool gestures" if i < 0 else "Constrain to %s. Press %s again for Free." % [title, title]
		_buttons.append(button)
	_orientation = _button(group, "ModelAxisSpace", "World", switch_space)
	_orientation.custom_minimum_size.x = 64
	_entry = HBoxContainer.new()
	add_child(_entry)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 13)
	_entry.add_child(_caption)
	_value = LineEdit.new()
	_value.name = "ModelAxisValue"
	_value.custom_minimum_size = Vector2(93, 30)
	_value.max_length = 20
	_value.add_theme_font_size_override("font_size", 13)
	_value.text_submitted.connect(_apply)
	_entry.add_child(_value)
	_button(_entry, "ApplyModelAxisValue", "Apply", _submit)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Style.MUTED)
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint.size_flags_horizontal = SIZE_EXPAND_FILL
	_hint.custom_minimum_size = Vector2(1, 28)
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_hint)
	refresh()

func _button(group: Control, id: String, title: String, action: Callable) -> Button:
	var button := Style.action(group, id, title, action)
	button.custom_minimum_size = Vector2(34, 30)
	button.add_theme_font_size_override("font_size", 13)
	for state in ["normal", "hover", "disabled"]:
		var panel := Style.panel(Style.CARD if state != "hover" else Color("#404859"), Style.EDGE, 5, 5)
		button.add_theme_stylebox_override(state, panel)
	return button

func reset() -> void:
	axis = FREE
	local = false
	refresh()

func set_tool(mode: int) -> void:
	_tool = mode
	if mode == ToolMode.SELECT: axis = FREE
	refresh()

func choose(index: int) -> void:
	if _editor._drag_transform or _editor._summary.visible: return
	axis = FREE if axis == index else index
	if axis != FREE and _tool == ToolMode.SELECT:
		_editor._set_tool_mode(ToolMode.MOVE)
	refresh()
	_editor._set_status(_hint.text)

func switch_space() -> void:
	if _editor._drag_transform or axis == FREE or _tool == ToolMode.SCALE: return
	local = not local
	refresh()

func shortcut(event: InputEventKey) -> bool:
	if event.alt_pressed or event.shift_pressed or _editor._summary.visible: return false
	if event.is_command_or_control_pressed():
		if event.keycode == KEY_L and axis != FREE and _tool != ToolMode.SCALE:
			switch_space()
			return true
		return false
	var index := [KEY_X, KEY_Y, KEY_Z].find(event.keycode)
	if index < 0: index = [KEY_X, KEY_Y, KEY_Z].find(event.physical_keycode)
	if index >= 0:
		choose(index)
		return true
	return false

func refresh() -> void:
	if _orientation == null: return
	visible = not _editor._summary.visible
	var part := _editor._selected_node as Node3D
	for i in _buttons.size():
		_buttons[i].set_pressed_no_signal(i == axis + 1)
	_orientation.text = "Local" if local or _tool == ToolMode.SCALE else "World"
	_orientation.disabled = axis == FREE or _tool == ToolMode.SCALE
	_orientation.tooltip_text = "Size uses part-local axes to avoid shear." if _tool == ToolMode.SCALE else "World / local axes (Ctrl+L)"
	_value.clear()
	_entry.visible = axis != FREE and part != null
	_hint.text = "Choose X, Y or Z to constrain a tool. Shift: alternate axis."
	if not _entry.visible:
		guide.hide()
		return
	var letter: String = NAMES[axis]
	_caption.add_theme_color_override("font_color", COLORS[axis])
	_caption.text = ["", "Move %s by", "Size %s", "Turn %s by"][_tool] % letter
	_value.placeholder_text = "degrees" if _tool == ToolMode.ROTATE else "studs"
	_value.tooltip_text = "Exact signed offset in studs" if _tool == ToolMode.MOVE else ("Exact local size in studs, centered on the pivot" if _tool == ToolMode.SCALE else "Exact signed angle in degrees")
	_hint.text = "Drag a handle or the part. Shift: toggle snap."
	if _tool == ToolMode.SCALE: _hint.text = "Resize from center. Shift: toggle snap."
	project()

func _direction(part: Node3D, rotation: Vector3) -> Vector3:
	var unit := Vector3.ZERO
	unit[axis] = 1.0
	if local or _tool == ToolMode.SCALE:
		return Basis.from_euler(rotation, part.rotation_order) * unit
	return unit

func project() -> void:
	if axis == FREE or not visible or not is_visible_in_tree() or not is_instance_valid(_editor._selected_node):
		if guide.visible: guide.hide()
		return
	var part := _editor._selected_node as Node3D
	guide.project(_editor._camera, part.global_position, _direction(part, part.rotation), COLORS[axis], _tool == ToolMode.ROTATE, _tool == ToolMode.SCALE)

func _base_extent(part: Node3D) -> float:
	var mesh := part.get_node_or_null("Mesh") as MeshInstance3D
	if mesh != null and mesh.transform == Transform3D.IDENTITY:
		var shape := mesh.mesh
		if shape is BoxMesh: return shape.size[axis]
		if shape is SphereMesh: return shape.height if axis == 1 else shape.radius * 2.0
		if shape is CylinderMesh: return shape.height if axis == 1 else maxf(shape.top_radius, shape.bottom_radius) * 2.0
	var meshes: Array[MeshInstance3D] = []
	_editor._collect_mesh_instances(part, meshes)
	if meshes.is_empty(): return 0.0
	var bounds: AABB = _editor._combined_mesh_bounds_in_node_space(part, meshes)
	return bounds.size[axis]

func begin_drag(point: Vector2, handle: int) -> void:
	if axis == FREE: return
	project()
	_handle = handle
	_start_angle = guide.ring_angle(point) if handle != 0 and _tool == ToolMode.ROTATE else NAN
	_screen_direction = guide.direction
	_world_px = guide.units_per_pixel
	if _tool == ToolMode.SCALE:
		_extent = _base_extent(_editor._selected_node)

func drag(part: Node3D, before: Array, point: Vector2, delta: Vector2, shift: bool) -> void:
	var snap: bool = _editor._snap_enabled != shift
	var amount := delta.dot(_screen_direction) * _world_px
	if _tool == ToolMode.ROTATE:
		amount = delta.x * 0.6
		if is_finite(_start_angle) and point.distance_to(guide.pivot) > 4:
			amount = rad_to_deg(wrapf(guide.ring_angle(point) - _start_angle, -PI, PI))
		if snap: amount = snappedf(amount, 15.0)
	else:
		if _tool == ToolMode.SCALE: amount *= -2.0 if _handle < 0 else 2.0
		if snap: amount = snappedf(amount, _editor._snap_step)
		if _tool == ToolMode.SCALE:
			amount = maxf(_extent * 0.001, _extent * before[2][axis] + amount)
	_transform(part, before, amount, _extent)

func _submit() -> void:
	_apply(_value.text)

func _apply(raw: String) -> void:
	var clean := raw.strip_edges().replace(",", ".")
	if not clean.is_valid_float() or not is_finite(clean.to_float()) or absf(clean.to_float()) > 1000000.0:
		_editor._set_status("Enter a finite number between -1000000 and 1000000.")
		return
	if _commit(clean.to_float()):
		_value.clear()
		_value.release_focus()

func nudge(offset: Vector3) -> void:
	var sign_step := signf(offset.x + offset.y - offset.z)
	var step := 15.0 if _tool == ToolMode.ROTATE else float(_editor._snap_step)
	var amount := sign_step * step
	if _tool == ToolMode.SCALE:
		var part := _editor._selected_node as Node3D
		var extent := _base_extent(part)
		amount = maxf(extent * 0.001, part.scale[axis] * extent + amount)
	_commit(amount)

func _commit(amount: float) -> bool:
	var part := _editor._selected_node as Node3D
	if part == null or axis == FREE or _editor._drag_transform or _editor._summary.visible:
		return false
	var before := History.pose(part)
	var extent := _base_extent(part) if _tool == ToolMode.SCALE else 0.0
	if not _transform(part, before, amount, extent):
		return false
	_editor._history.remember("adjust " + NAMES[axis], part, &"pose", before, History.pose(part))
	_editor._refresh_selection_visuals()
	_editor._rebuild_properties_panel()
	project()
	return true

func _transform(part: Node3D, before: Array, amount: float, extent: float) -> bool:
	if not is_finite(amount): return false
	var dir := _direction(part, before[1])
	match _tool:
		ToolMode.MOVE:
			part.position = before[0] + dir * amount
		ToolMode.ROTATE:
			var initial := Basis.from_euler(before[1], part.rotation_order)
			part.rotation = before[1] if is_zero_approx(fmod(amount, 360.0)) else initial.rotated(dir, deg_to_rad(amount)).get_euler(part.rotation_order)
		ToolMode.SCALE:
			if extent <= 0.000001 or amount < extent * 0.001:
				_editor._set_status("Enter a positive size. A flat axis cannot be stretched.")
				return false
			var result: Vector3 = before[2]
			result[axis] = amount / extent
			part.scale = result
		_:
			return false
	var units := "deg" if _tool == ToolMode.ROTATE else "studs"
	_editor._set_status("%s %.3f %s" % [_caption.text, amount, units])
	return true
