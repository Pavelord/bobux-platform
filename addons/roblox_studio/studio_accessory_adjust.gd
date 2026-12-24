extends VBoxContainer
## Numeric controls edit only a temporary pose. Real Parts are created in a
## single history transaction after the picker and all references revalidate.
signal slot_changed(key: String)
signal pose_changed
var _slots := {}
var _fields := {}
var _modes := ButtonGroup.new()
var _refreshing := false


func build(choices: Dictionary) -> void:
	name = "AdjustFit"
	add_theme_constant_override("separation", 4)
	var locations := GridContainer.new()
	locations.columns = 3
	add_child(locations)
	var belt := HBoxContainer.new()
	add_child(belt)
	for key: String in choices:
		var button := Button.new()
		button.name = "Fit" + key
		var waist := key in ["WaistFront", "WaistBack"]
		button.text = {"WaistFront": "Waist front", "WaistBack": "Waist back"}.get(key, key)
		button.tooltip_text = str(choices[key][0]) + (" • R15 only" if waist else "")
		button.toggle_mode = true
		button.button_group = _modes
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = true
		button.pressed.connect(_change.bind(key))
		if waist: belt.add_child(button)
		else: locations.add_child(button)
		_slots[key] = button
	for mode in ["Move", "Rotate", "Scale"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		add_child(row)
		var label := Label.new()
		label.text = mode
		label.custom_minimum_size.x = 44
		row.add_child(label)
		if mode == "Scale":
			_field(row, "Scale", "%", 10, 200, 1, 100)
			var reset := Button.new()
			reset.name = "ResetFit"
			reset.text = "Reset"
			reset.tooltip_text = "Restore this mount's starting size, position and rotation."
			reset.pressed.connect(_reset)
			reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(reset)
		else:
			for axis in ["X", "Y", "Z"]:
				var limit := 3 if mode == "Move" else 180
				_field(row, mode, axis, -limit, limit, .01 if mode == "Move" else 1, 0)
	visible = false


func _field(row: HBoxContainer, mode: String, axis: String, low: int, high: int, step: float, initial: int) -> void:
	var key := mode + axis if axis != "%" else "Scale"
	var spin := SpinBox.new()
	spin.name = "Fit" + key
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.value = initial
	spin.accessibility_name = mode + " " + axis
	spin.tooltip_text = mode + " " + axis + (" in studs (front is -Z)" if mode == "Move" else " in degrees" if mode == "Rotate" else "")
	if axis == "%": spin.suffix = "%"
	else: spin.prefix = axis
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size.x = 65
	spin.get_line_edit().add_theme_font_size_override("font_size", 11)
	spin.value_changed.connect(_changed)
	row.add_child(spin)
	_fields[key] = spin


func enable(available: Dictionary, preferred := "Hat") -> void:
	for key in _slots: _slots[key].disabled = not available.has(key)
	visible = available.has("Hat")
	if visible:
		# Never silently convert a missing pin (e.g. R15 waist to R6) into a hat.
		if _slots.has(preferred) and not available.has(preferred):
			for button in _slots.values(): button.set_pressed_no_signal(false)
			_reset(false)
			return
		var key: String = preferred if _slots.has(preferred) else "Hat"
		_slots[key].button_pressed = true
		_change(key)


func _change(key: String) -> void:
	if not visible or not _slots[key].button_pressed or _slots[key].disabled: return
	_reset(false)
	slot_changed.emit(key)


func _reset(emit := true) -> void:
	_refreshing = true
	for key in _fields:
		var spin: SpinBox = _fields[key]
		spin.value = 100 if key == "Scale" else 0
	_refreshing = false
	if emit: pose_changed.emit()


func _changed(_value: float) -> void:
	if not _refreshing: pose_changed.emit()


func offset() -> Vector3:
	return Vector3(_fields.MoveX.value, _fields.MoveY.value, _fields.MoveZ.value)


func angle() -> Vector3:
	return Vector3(_fields.RotateX.value, _fields.RotateY.value, _fields.RotateZ.value)


func factor() -> float:
	return _fields.Scale.value / 100.0


static func wireframe() -> MeshInstance3D:
	var lines := PackedVector3Array()
	# One centered unit box; resize and recolor without allocating each edit.
	for axis in 3:
		for sign_a in [-.5, .5]:
			for sign_b in [-.5, .5]:
				var from := Vector3.ZERO
				from[axis] = -.5
				from[(axis + 1) % 3] = sign_a
				from[(axis + 2) % 3] = sign_b
				lines.append(from)
				from[axis] = .5
				lines.append(from)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var edges := ArrayMesh.new()
	edges.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var node := MeshInstance3D.new()
	node.name = "ClassicBounds"
	node.mesh = edges
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = ink
	return node
