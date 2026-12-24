extends VBoxContainer
## Editable compact vector row with expandable components, shared by Properties.
signal value_changed(value: Variant)
signal expansion_changed(expanded: bool)
var _values: Array = []
var _kind := "Vector3"
var _summary: LineEdit
var _fields: Array[LineEdit] = []
var _body: VBoxContainer
var _toggle: Button
var _updating := false
var _display_tokens: PackedStringArray = []

func configure(label_: String, value: Variant, style: RefCounted, step_: float = 0.1, minimum: float = -1e10, maximum: float = 1e10) -> void:
	_kind = "Vector2" if value is Vector2 else "Vector3"
	_values = [value.x,value.y] if value is Vector2 else [value.x,value.y,value.z]
	set_meta("property_label", label_)
	add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	_toggle = Button.new()
	_toggle.name = "ExpandProperty"
	_toggle.text = "▸ " + label_
	_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle.flat = true
	_toggle.custom_minimum_size = Vector2(112, 22)
	_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle.add_theme_font_size_override("font_size", 11)
	_toggle.add_theme_color_override("font_color", Color("#34373B"))
	row.add_child(_toggle)
	_summary = LineEdit.new()
	_summary.name = "VectorSummary"
	_summary.custom_minimum_size.y = 22
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	style._style_property_control(_summary)
	row.add_child(_summary)
	_body = VBoxContainer.new()
	_body.name = "VectorComponents"
	_body.add_theme_constant_override("separation", 0)
	_body.hide()
	add_child(_body)
	for index in _values.size():
		var component := HBoxContainer.new()
		component.add_theme_constant_override("separation", 0)
		_body.add_child(component)
		var axis := Label.new()
		axis.text = "    " + ["X","Y","Z"][index]
		axis.custom_minimum_size = Vector2(112,22)
		axis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		axis.add_theme_font_size_override("font_size", 11)
		axis.add_theme_color_override("font_color", Color("#555555"))
		component.add_child(axis)
		var input_ := LineEdit.new()
		input_.name = ["X","Y","Z"][index]
		input_.custom_minimum_size.y = 22
		input_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		style._style_property_control(input_)
		component.add_child(input_)
		_fields.append(input_)
		var commit_component := func(text_: String):
			if _updating or not input_.editable or is_queued_for_deletion(): return
			var token := text_.strip_edges()
			if token == _display_tokens[index]: return
			if not token.is_valid_float(): _sync(); return
			var next := token.to_float()
			if not is_finite(next) or next < minimum or next > maximum: _sync(); return
			if _values[index] == next: _sync(); return
			_values[index] = next
			_sync()
			value_changed.emit(_value())
		input_.text_submitted.connect(commit_component)
		input_.focus_exited.connect(func(): commit_component.call(input_.text))
		input_.gui_input.connect(func(event: InputEvent):
			if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
				_sync()
				input_.release_focus()
				input_.accept_event())
	_toggle.pressed.connect(func():
		set_expanded(not _body.visible)
		expansion_changed.emit(_body.visible))
	var commit := func(text_: String):
		if not _summary.editable or is_queued_for_deletion(): return
		var parts: PackedStringArray = text_.replace("(", "").replace(")", "").split(",", true)
		var valid: bool = parts.size() == _values.size()
		var next := []
		for index in parts.size():
			var number: String = parts[index].strip_edges()
			if not number.is_valid_float(): valid = false; break
			# Keep the full value of components the user did not change. The
			# compact text is rounded for display, never for storage or history.
			var parsed: float = _values[index] if index < _display_tokens.size() and number == _display_tokens[index] else number.to_float()
			if not is_finite(parsed) or parsed < minimum or parsed > maximum: valid = false; break
			next.append(parsed)
		if not valid:
			_summary.tooltip_text = "Enter %d finite numbers separated by commas." % _values.size()
			_summary.add_theme_color_override("font_color", Color("#B53A32"))
			return
		var changed: bool = next != _values
		_values = next
		_sync()
		if changed: value_changed.emit(_value())
	_summary.text_submitted.connect(commit)
	_summary.focus_exited.connect(func(): commit.call(_summary.text))
	_summary.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_sync()
			_summary.release_focus()
			_summary.accept_event())
	_sync()

func set_read_only(read_only: bool) -> void:
	_summary.editable = not read_only
	for input_ in _fields: input_.editable = not read_only

func set_expanded(expanded: bool) -> void:
	_body.visible = expanded
	_toggle.text = ("▾ " if expanded else "▸ ") + str(get_meta("property_label"))

func _value() -> Variant:
	return Vector2(_values[0],_values[1]) if _kind == "Vector2" else Vector3(_values[0],_values[1],_values[2])

func _sync() -> void:
	_updating = true
	_display_tokens.clear()
	for number in _values: _display_tokens.append(String.num(number, 3).trim_suffix(".0"))
	_summary.text = ", ".join(_display_tokens)
	_summary.tooltip_text = ""
	_summary.add_theme_color_override("font_color", Color("#34373B"))
	for index in _fields.size(): _fields[index].text = _display_tokens[index]
	_updating = false
