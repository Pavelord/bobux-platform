extends Control
## A sampled view of one local joint channel. It does not convert a
## KeyframeSequence to CurveAnimation or add keys on a mouse gesture.
const SERIES := [Color("#B33F31"), Color("#16764C"), Color("#2365B5")]
const LEFT := 46.0
const RIGHT := 10.0
const TOP := 10.0
const BOTTOM := 18.0
const RESOLUTION := 240

var editor: Window
var _fields: Control
var _tools: HBoxContainer
var _readout: Label
var _angles: Button
var _axes: Array[Button] = []
var _axis := 0
var _drag := false
var _signature: Array = []
var _times: Array[float] = []
var _values: Array[float] = []
var _keys: Array[int] = []
var _holds := {}
var _low := -1.0
var _high := 1.0
var _current := 0.0


func setup(host: Window, header: HBoxContainer, panel: Control, fields: Control) -> void:
	editor = host
	_fields = fields
	name = "ClipCurveView"
	custom_minimum_size = Vector2(260, 100)
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	tooltip_text = "Preview only. Click a key to seek, or drag to scrub. Angles use the inspector's Euler display."
	clip_contents = true
	var toggle := Button.new()
	toggle.name = "ClipCurves"
	toggle.toggle_mode = true
	toggle.text = "Curves"
	toggle.tooltip_text = "Show a sampled position or rotation curve for the selected joint."
	header.add_child(toggle)
	_tools = editor._row(panel)
	_angles = Button.new()
	_angles.name = "ClipRotationChannel"
	_angles.toggle_mode = true
	_angles.text = "Rotation"
	_angles.tooltip_text = "Off: translation in studs. On: Euler rotation in degrees."
	_angles.toggled.connect(func(_on: bool): sync())
	_tools.add_child(_angles)
	for i in 3:
		var axis := Button.new()
		axis.name = "ClipAxis" + "XYZ"[i]
		axis.toggle_mode = true
		axis.tooltip_text = "Show the " + "XYZ"[i] + " channel"
		axis.text = "XYZ"[i]
		axis.custom_minimum_size.x = 26
		axis.add_theme_color_override("font_color", SERIES[i])
		axis.pressed.connect(_select_axis.bind(i))
		_axes.append(axis)
		_tools.add_child(axis)
	_readout = Label.new()
	_readout.clip_text = true
	_readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tools.add_child(_readout)
	hide()
	_tools.hide()
	panel.add_child(self)
	toggle.toggled.connect(_toggle)
	visibility_changed.connect(_visibility)
	editor.focus_exited.connect(_cancel_drag)


func _toggle(enabled: bool) -> void:
	_fields.visible = not enabled
	_tools.visible = enabled
	visible = enabled
	if enabled: _select_axis(_axis)


func _visibility() -> void:
	_cancel_drag()
	if is_visible_in_tree(): sync()


func _cancel_drag() -> void:
	_drag = false


func _select_axis(axis: int) -> void:
	_axis = axis
	for i in 3: _axes[i].set_pressed_no_signal(i == axis)
	_readout.add_theme_color_override("font_color", SERIES[_axis])
	sync()


func _sample(at: float, limb: String) -> float:
	var frame: Transform3D = editor.clip.sample(at).get(limb, Transform3D.IDENTITY)
	if _angles.button_pressed:
		return rad_to_deg(frame.basis.get_euler()[_axis])
	return frame.origin[_axis]


func sync() -> void:
	if not is_visible_in_tree() or editor.target.selected < 0 or editor.clip.keys.size() < 2: return
	var limb: String = editor.clip.joints[editor.target.selected][2]
	var signature: Array = [editor.clip.get_instance_id(), limb, _axis, _angles.button_pressed]
	for key in editor.clip.keys:
		var curve: Dictionary = key.curves.get(limb, {})
		signature.append(key.time)
		signature.append(key.pose.get(limb, Transform3D.IDENTITY))
		signature.append(curve.get("style", 0))
		signature.append(curve.get("direction", 0))
	if signature != _signature:
		_signature = signature
		_resample(limb)
	_current = _sample(editor.clock, limb)
	_readout.text = "%.3f %s" % [_current, "deg" if _angles.button_pressed else "stud"]
	accessibility_name = "%s %s %s" % [limb, "XYZ"[_axis], _readout.text]
	queue_redraw()


func _resample(limb: String) -> void:
	_times.clear()
	_values.clear()
	_keys.clear()
	_holds.clear()
	var duration: float = editor.clip.duration()
	if duration <= 0.0: return
	var previous := 0.0
	for i in editor.clip.keys.size():
		var at: float = editor.clip.keys[i].time
		if i > 0:
			var count := maxi(4, ceili((at - previous) * RESOLUTION / duration))
			var curve: Dictionary = editor.clip.curve_at(i - 1, limb)
			# Hold up to the boundary rather than drawing a fictitious ramp.
			if curve.get("style", 0) == 1:
				_holds[_times.size()] = true
			else:
				for j in range(1, count):
					var t := lerpf(previous, at, float(j) / count)
					_times.append(t)
					_values.append(_sample(t, limb))
		_keys.append(_times.size())
		_times.append(at)
		_values.append(_sample(at, limb))
		previous = at
	_low = _values.min()
	_high = _values.max()
	var pad := maxf((_high - _low) * .08, .001)
	if _high == _low: pad = 1.0
	_low -= pad
	_high += pad


func _x(at: float) -> float:
	return LEFT + (size.x - LEFT - RIGHT) * at / _times.back()


func _y(value: float) -> float:
	return TOP + (size.y - TOP - BOTTOM) * inverse_lerp(_high, _low, value)


func _scrub(x: float) -> void:
	var fraction := clampf((x - LEFT) / maxf(1.0, size.x - LEFT - RIGHT), 0.0, 1.0)
	var at := snappedf(fraction * _times.back(), .001)
	var best := 5.0
	for i in _keys:
		var distance := absf(_x(_times[i]) - x)
		if distance < best:
			best = distance
			at = _times[i]
	editor._seek(at)


func _gui_input(event: InputEvent) -> void:
	if _times.is_empty(): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_drag = event.pressed
		if _drag: _scrub(event.position.x)
	elif _drag and event is InputEventMouseMotion:
		accept_event()
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT: _scrub(event.position.x)
		else: _cancel_drag()


func _draw() -> void:
	if _times.is_empty(): return
	var font := get_theme_default_font()
	var color: Color = SERIES[_axis]
	var text := Color("#41556D")
	draw_rect(Rect2(Vector2.ZERO, size), Color("#F3F7FC"))
	for i in 3:
		var value := lerpf(_low, _high, i * .5)
		var y := _y(value)
		draw_line(Vector2(LEFT, y), Vector2(size.x - RIGHT, y), Color("#D5DFEB"))
		draw_string(font, Vector2(0, y + 4), ("%.3f" if _high - _low < .02 else "%.2f") % value, HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 5, 10, text)
	draw_string(font, Vector2(LEFT, size.y - 3), "0 s", HORIZONTAL_ALIGNMENT_LEFT, 30, 10, text)
	draw_string(font, Vector2(size.x - RIGHT - 65, size.y - 3), "%.3f s" % _times.back(), HORIZONTAL_ALIGNMENT_RIGHT, 65, 10, text)
	var prior := Vector2(_x(_times[0]), _y(_values[0]))
	for i in range(1, _times.size()):
		var point := Vector2(_x(_times[i]), _y(_values[i]))
		if _holds.has(i):
			draw_line(prior, Vector2(point.x, prior.y), color, 1.8, true)
		elif not _angles.button_pressed or absf(_values[i] - _values[i - 1]) <= 180.0:
			# A wrap from +180 to -180 is not a turn through zero.
			draw_line(prior, point, color, 1.8, true)
		prior = point
	for i in _keys:
		draw_circle(Vector2(_x(_times[i]), _y(_values[i])), 3.0, color)
	var x := _x(clampf(editor.clock, 0.0, _times.back()))
	draw_line(Vector2(x, TOP), Vector2(x, size.y - BOTTOM), Color("#E67523"), 1.4)
	draw_circle(Vector2(x, _y(_current)), 3.8, Color("#E67523"))
