extends PopupPanel
## A diamond represents a full pose. Its local clipboard includes curves and
## weights, never moves markers, and is discarded with this clip editor.
const Clip = preload("res://addons/roblox_studio/studio_r6_clip.gd")
const DELETE := "Delete"
const CUT := "Cut"
const COPY := "Copy"
const PASTE := "Paste"
const RESET := "Reset Selected"
const RENAME := "Rename Key Keyframe"
const STYLE := "Easing Style"
const DIRECTION := "Easing Direction"
const ADD_KEY := "Add Keyframe Here"
const ADD_EVENT := "Add Animation Event Here"
var _lane: Control
var _editor: Window
var _page := VBoxContainer.new()
var _commands := VBoxContainer.new()
var _groups := {}
var _actions := {}
var _source: RefCounted
var _time := 0.0
var _index := -1
var _key: Dictionary = {}
var _clipboard: Dictionary = {}
var _name: LineEdit
var _notice: Label
var _cut := false


func setup(track: Control) -> void:
	_lane = track
	_editor = track.editor
	name = "ClipKeyContext"
	theme = _editor.theme
	var style: StyleBoxFlat = _editor.host._studio_panel_style(Color.WHITE, Color("#B5C1D0"), 1, 3)
	style.set_content_margin_all(5)
	add_theme_stylebox_override("panel", style)
	_page.custom_minimum_size.x = 225
	add_child(_page)
	_page.add_child(_commands)
	_commands.add_theme_constant_override("separation", 1)
	for label in [ADD_KEY, DELETE, CUT, COPY, PASTE, RESET, RENAME, STYLE, DIRECTION, ADD_EVENT]:
		if label in [RESET, ADD_EVENT]: _commands.add_child(HSeparator.new())
		var button := _button(_commands, label)
		_actions[label] = button
		if label == RENAME:
			_suffix(button, ">")
			_build_name()
			button.pressed.connect(_edit_name)
		elif label in [STYLE, DIRECTION]:
			button.pressed.connect(_branch.bind(label))
			_suffix(button, ">")
			_build_branch(label, _editor.easing_style if label == STYLE else _editor.easing_direction)
		else:
			button.pressed.connect(_apply.bind(label))
			if label in [COPY, CUT, PASTE]:
				_suffix(button, {COPY: "Ctrl+C", CUT: "Ctrl+X", PASTE: "Ctrl+V"}[label])
	_actions[ADD_KEY].tooltip_text = "Insert the complete sampled pose here. This splits easing on every joint."
	_actions[RESET].tooltip_text = "Reset this entire pose, keeping the key's easing and events."
	_actions[STYLE].tooltip_text = "Change easing for all joints at this key."
	_actions[DIRECTION].tooltip_text = "Change only joints whose easing has a direction."
	_lane.visibility_changed.connect(func():
		if not _lane.is_visible_in_tree() and visible: hide())


func _button(parent: Control, label: String) -> Button:
	var button := Button.new()
	button.text = label
	for kind in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(kind, Color("#263444"))
	button.add_theme_color_override("font_disabled_color", Color("#9199A4"))
	for kind in ["normal", "hover", "pressed", "focus"]:
		var color := Color.TRANSPARENT if kind == "normal" else Color("#E3EFFF")
		button.add_theme_stylebox_override(kind, _editor.host._studio_panel_style(color, color, 0, 2))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 24
	parent.add_child(button)
	return button


func _suffix(button: Button, text: String) -> void:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_right = -9
	label.text = text
	label.add_theme_color_override("font_color", Color("#667888"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)


func _build_name() -> void:
	var branch := VBoxContainer.new()
	_groups[RENAME] = branch
	_page.add_child(branch)
	branch.hide()
	_button(branch, "<  " + RENAME).pressed.connect(_main.bind(RENAME))
	_name = LineEdit.new()
	_name.name = "KeyName"
	_name.placeholder_text = "Keyframe name"
	_name.max_length = Clip.MAX_KEY_NAME
	_name.text_submitted.connect(func(_value): _save_name())
	branch.add_child(_name)
	_notice = Label.new()
	_notice.clip_text = true
	_notice.add_theme_color_override("font_color", Color("#43526A"))
	branch.add_child(_notice)
	_button(branch, "Save").pressed.connect(_save_name)


func _edit_name() -> void:
	if not _current() or not _can(RENAME):
		hide()
		return
	_commands.hide()
	_groups[RENAME].show()
	_name.text = _key.get("name", "")
	_notice.text = "Leave blank to reset."
	reset_size()
	_name.grab_focus.call_deferred()
	_name.select_all.call_deferred()


func _save_name() -> void:
	if not _current() or not _can(RENAME):
		hide()
		return
	var before: Dictionary = _source.checkpoint(_time)
	var message: String = _source.rename_key(_index, _name.text)
	if not message.is_empty():
		_notice.text = message
		_name.grab_focus.call_deferred()
		return
	hide()
	_source.record(before, "Rename keyframe")
	_editor._rebuild_keys()
	_editor._seek(_time)
	_editor.status.text = "Keyframe: " + str(_key.get("name", "automatic name"))
	_lane.grab_focus.call_deferred()


func _build_branch(group: String, choices: OptionButton) -> void:
	var branch := VBoxContainer.new()
	_groups[group] = branch
	_page.add_child(branch)
	branch.hide()
	var back := _button(branch, "<  " + group)
	back.pressed.connect(_main.bind(group))
	for i in choices.item_count:
		var button := _button(branch, choices.get_item_text(i))
		var id := choices.get_item_id(i)
		button.toggle_mode = true
		button.set_meta("curve_id", id)
		button.pressed.connect(_adjust.bind(group, id))


func _capture() -> void:
	_editor._pause()
	_source = _editor.clip
	_time = _editor.clock
	_index = _source.index_at(_time)
	_key = _source.keys[_index] if _index >= 0 else {}


func _current() -> bool:
	if not _lane.is_visible_in_tree() or _source != _editor.clip or not is_equal_approx(_editor.clock, _time): return false
	if _editor.host.is_restoring_history or _editor.host._is_studio_editing_locked(false): return false
	return _source.index_at(_time) == _index and (_index < 0 or is_same(_source.keys[_index], _key))


func _can(action: String) -> bool:
	match action:
		CUT, DELETE: return _source.can_remove_key(_index)
		PASTE: return not _clipboard.is_empty() and (_index >= 0 or _source.keys.size() < Clip.MAX_KEYS)
		ADD_KEY: return _index < 0 and _time >= 0.0 and _time <= _editor.timeline.max_value and _source.keys.size() < Clip.MAX_KEYS
		ADD_EVENT: return _time <= _source.duration() and _source.events.size() < Clip.MAX_EVENTS
		DIRECTION:
			if _index >= 0:
				for curve in _key.curves.values():
					if curve.style not in [0, 1]: return true
			return false
	return _index >= 0


func open_at(point: Vector2) -> void:
	_capture()
	if not _current(): return
	_actions[ADD_KEY].visible = _index < 0
	for action in _actions: _actions[action].disabled = not _can(action)
	_main("")
	# Popup positions are local to the viewport embedding the window; the
	# floating inspector may itself be nested in the root viewport.
	var anchor := _lane.get_global_transform_with_canvas() * point
	if is_embedded():
		# Stay in logical canvas units. Converting from desktop pixels through
		# the root stretch twice would pin a dock menu to the far screen edge.
		var view := _lane.get_viewport() as Window
		while view != null and not view.gui_embed_subwindows and view.is_embedded():
			anchor += Vector2(view.position)
			view = view.get_parent().get_viewport() as Window
	else:
		anchor = _lane.get_screen_transform() * point
	position = Vector2i(anchor)
	popup()
	for button in _actions.values():
		if not button.disabled:
			button.grab_focus.call_deferred()
			break


func _main(focus: String) -> void:
	for group in _groups.values(): group.hide()
	_commands.show()
	reset_size()
	if not focus.is_empty(): _actions[focus].grab_focus.call_deferred()


func _branch(group: String) -> void:
	if not _current() or not _can(group):
		hide()
		return
	var current := -1
	for spec in _source.joints:
		var curve: Dictionary = _source.curve_at(_index, spec[2])
		if group == DIRECTION and curve.get("style", 0) in [0, 1]: continue
		var value := int(curve.get("style" if group == STYLE else "direction", 0))
		if current >= 0 and current != value:
			current = -1
			break
		current = value
	var branch: Control = _groups[group]
	_commands.hide()
	branch.show()
	var focus: Button = branch.get_child(1)
	for button in branch.get_children():
		if not button.toggle_mode: continue
		button.set_pressed_no_signal(button.get_meta("curve_id") == current)
		if button.button_pressed: focus = button
	reset_size()
	focus.grab_focus.call_deferred()


func _adjust(group: String, id: int) -> void:
	hide()
	if not _current() or not _can(group): return
	var before: Dictionary = _source.checkpoint(_time)
	for i in _source.joints.size():
		var curve: Dictionary = _source.curve_at(_index, _source.joints[i][2])
		var style := int(curve.get("style", 0))
		var direction := int(curve.get("direction", 0))
		if group == STYLE:
			if style == id: continue
			style = id
		else:
			if style in [0, 1] or direction == id: continue
			direction = id
		_source.set_curve(_time, i, style, direction)
	_source.record(before, group)
	_editor._seek(_time)
	_editor.status.text = group + " updated for the selected pose key."
	_lane.grab_focus.call_deferred()


func shortcut(code: Key) -> void:
	_capture()
	_apply({KEY_X: CUT, KEY_C: COPY, KEY_V: PASTE}[code])


func _apply(action: String) -> void:
	if visible: hide()
	if not _current() or not _can(action): return
	match action:
		COPY, CUT:
			_clipboard = _key.duplicate(true)
			_cut = action == CUT
			if action == CUT: _editor._remove_key()
			else: _editor.status.text = "Key copied with its easing. Paste at a different time."
		DELETE: _editor._remove_key()
		RESET: _editor._clear_pose()
		PASTE:
			var before: Dictionary = _source.checkpoint(_time)
			if not _source.set_frame(_time, _clipboard.pose): return
			var target: int = _source.index_at(_time)
			_source.keys[target].curves = _clipboard.curves.duplicate(true)
			# Repeated Copy/Paste must not create duplicated name lookups.
			# A Cut can carry its name once, only into an unnamed slot.
			if _cut and _clipboard.has("name") and not _source.keys[target].has("name"):
				_source.rename_key(target, _clipboard.name)
			_cut = false
			_source.record(before, "Paste keyframe")
			_editor._rebuild_keys()
			_editor._seek(_time)
			_editor.status.text = "Key pasted. Animation events are unchanged."
		ADD_KEY:
			# This master row represents a complete pose. Reuse + Key so the
			# preview, undo buffer and joint selection stay in sync.
			_editor._add_key()
		ADD_EVENT:
			_editor.events.toggle.button_pressed = true
			_editor.events._pick(0, false)
			_editor.events.event_name.grab_focus.call_deferred()
			return
	_lane.grab_focus.call_deferred()
