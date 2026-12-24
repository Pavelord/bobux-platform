extends PanelContainer

var editor: CodeEdit
var _search: LineEdit
var _replacement: LineEdit
var _replace_row: HBoxContainer
var _case: Button
var _whole: Button
var _regex: Button
var _count: Label
var _matches: Array[RegExMatch] = []
var _current := -1
var _editing := false

func setup(code_edit: CodeEdit) -> void:
	editor = code_edit
	name = "ScriptSearch"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -312
	offset_right = -17
	offset_top = 3
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F0F1F3")
	style.border_color = Color("#CED1D7")
	style.set_border_width_all(1)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	add_theme_stylebox_override("panel", style)
	var layout := VBoxContainer.new()
	add_child(layout)
	var row := HBoxContainer.new()
	layout.add_child(row)
	_button(row, "⌄", "Toggle Replace", func(): _replace_row.visible = not _replace_row.visible)
	_search = LineEdit.new()
	_search.name = "FindText"
	_search.placeholder_text = "Find..."
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_search)
	_button(row, "↑", "Find Previous", _step.bind(-1))
	_button(row, "↓", "Find Next", _step.bind(1))
	_button(row, "×", "Close", _close)
	var options := HBoxContainer.new()
	layout.add_child(options)
	_case = _option(options, "Aa", "Match Case")
	_whole = _option(options, "Ab", "Match Whole Word")
	_regex = _option(options, ".*", "Regular Expression")
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	options.add_child(_count)
	_replace_row = HBoxContainer.new()
	layout.add_child(_replace_row)
	_replacement = LineEdit.new()
	_replacement.name = "ReplaceText"
	_replacement.placeholder_text = "Replace..."
	_replacement.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replace_row.add_child(_replacement)
	_button(_replace_row, "Replace", "Replace current match", _replace.bind(false))
	_button(_replace_row, "All", "Replace all matches", _replace.bind(true))
	_search.text_changed.connect(func(_value: String): _refresh())
	_search.text_submitted.connect(func(_value: String): _step(-1 if Input.is_key_pressed(KEY_SHIFT) else 1))
	_replacement.text_submitted.connect(func(_value: String): _replace(false))
	_search.gui_input.connect(_on_field_input.bind(_search))
	_replacement.gui_input.connect(_on_field_input.bind(_replacement))
	editor.text_changed.connect(func():
		if visible and not _editing:
			_refresh())
	hide()

func open(with_replace: bool) -> void:
	if not visible:
		var selection := editor.get_selected_text()
		if not selection.contains("\n") and not selection.is_empty():
			_search.text = selection
	_replace_row.visible = with_replace
	show()
	_refresh()
	_search.grab_focus()
	_search.select_all()

func _button(parent: Control, label: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.tooltip_text = hint
	button.flat = true
	button.add_theme_font_size_override("font_size", 13)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _option(parent: Control, label: String, hint: String) -> Button:
	var option := _button(parent, label, hint, _refresh)
	option.toggle_mode = true
	return option

func _on_field_input(event: InputEvent, field: LineEdit) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE:
			_close()
		KEY_F3:
			_step(-1 if event.shift_pressed else 1)
		_:
			return
	field.accept_event()

func _close() -> void:
	hide()
	editor.grab_focus()

func _refresh() -> void:
	_current = -1
	_matches.clear()
	var needle := _search.text
	if needle.is_empty():
		_count.text = ""
		return
	var pattern := needle if _regex.button_pressed else _escape_pattern(needle)
	if _whole.button_pressed:
		pattern = "\\b(?:%s)\\b" % pattern
	if not _case.button_pressed:
		pattern = "(?i)" + pattern
	var regex := RegEx.new()
	if regex.compile(pattern, false) != OK:
		_count.text = "Invalid expression"
		return
	_matches = regex.search_all(editor.text)
	_count.text = "%d results" % _matches.size()

func _escape_pattern(needle: String) -> String:
	var escaped := ""
	for character in needle:
		if character in "\\.^$|?*+()[]{}":
			escaped += "\\"
		escaped += character
	return escaped

func _step(direction: int) -> void:
	if _matches.is_empty():
		return
	if _current == -1:
		var caret := _caret_offset()
		for index in _matches.size():
			if _matches[index].get_start() < caret:
				_current = index
			else:
				break
		if direction < 0:
			_current += 1
	_current = posmod(_current + direction, _matches.size())
	var found := _matches[_current]
	_select_range(found.get_start(), found.get_end())
	editor.center_viewport_to_caret()
	_count.text = "%d of %d" % [_current + 1, _matches.size()]

func _caret_offset() -> int:
	var offset := editor.get_caret_column()
	for line in editor.get_caret_line():
		offset += editor.get_line(line).length() + 1
	return offset

func _select_range(start: int, end: int) -> void:
	var before := editor.text.left(start)
	var through := editor.text.left(end)
	var from_line := before.count("\n")
	var to_line := through.count("\n")
	var from_column := start - before.rfind("\n") - 1
	var to_column := end - through.rfind("\n") - 1
	editor.set_caret_line(to_line)
	editor.set_caret_column(to_column)
	editor.select(from_line, from_column, to_line, to_column)

func _replace(all_matches: bool) -> void:
	if _matches.is_empty():
		return
	if _current == -1 and not all_matches:
		_step(1)
	_editing = true
	editor.begin_complex_operation()
	if all_matches:
		var source := editor.text
		var parts := PackedStringArray()
		var offset := 0
		for found in _matches:
			parts.append(source.substr(offset, found.get_start() - offset))
			parts.append(_replacement.text)
			offset = found.get_end()
		parts.append(source.substr(offset))
		editor.select_all()
		editor.insert_text_at_caret("".join(parts))
	else:
		var found := _matches[_current]
		_select_range(found.get_start(), found.get_end())
		editor.insert_text_at_caret(_replacement.text)
	editor.end_complex_operation()
	_editing = false
	_refresh()
