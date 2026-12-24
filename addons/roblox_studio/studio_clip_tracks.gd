extends VBoxContainer
## Read-only activity list for the existing full-pose clip. A diamond is
## a difference from the previous pose, not an independent joint key.
const MOVE := 1
const ROTATE := 2
const WEIGHT := 4
const PAD := 7.0
var editor: AcceptDialog
var _toggle := Button.new()
var _curves: Button
var _fields: Control
var _search := LineEdit.new()
var _active := Button.new()
var _scroll := ScrollContainer.new()
var _hint := Label.new()
var _rows: Array[HBoxContainer] = []
var _names: Array[Button] = []
var _badges: Array[Label] = []
var _lanes: Array[Control] = []
var _marks: Array[PackedByteArray] = []
var _masks := PackedByteArray()
var _source := 0
var _seen_keys := 0
var _undo: Variant
var _redo: Variant
var _selected := -1
var _restore_close := false


func setup(host: AcceptDialog, header: HBoxContainer, panel: Control, fields: Control) -> void:
	editor = host
	_fields = fields
	_curves = header.get_node("ClipCurves") as Button
	name = "ClipTrackList"
	hide()
	panel.add_child(self)
	_toggle.name = "ClipTracks"
	_toggle.text = "Tracks"
	_toggle.tooltip_text = "Find changing joints and jump to their poses. All joints use the shared key timeline."
	_toggle.toggle_mode = true
	header.add_child(_toggle)
	_toggle.toggled.connect(_switch)
	_curves.toggled.connect(func(on: bool):
		if on and _toggle.button_pressed: _toggle.button_pressed = false)
	var bar: HBoxContainer = editor._row(self)
	_search.name = "TrackSearch"
	_search.placeholder_text = "Find joint"
	_search.accessibility_name = "Filter joints by name or body part"
	_search.max_length = 48
	_search.clear_button_enabled = true
	_search.tooltip_text = "Filter by joint name or body part; Escape clears this search."
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_text: String): _filter(true))
	_search.focus_entered.connect(_focus_search)
	_search.focus_exited.connect(_leave_search)
	bar.add_child(_search)
	_active.name = "ActiveTracks"
	_active.toggle_mode = true
	_active.button_pressed = true
	_active.tooltip_text = "Show only joints whose local transforms or saved weights change between poses."
	_active.toggled.connect(func(_on: bool): _filter(true))
	bar.add_child(_active)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(268, 92)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	_scroll.add_child(column)
	_hint.clip_text = true
	_hint.add_theme_font_size_override("font_size", 11)
	add_child(_hint)
	for i in editor.clip.joints.size(): _add_joint(column, i)
	visibility_changed.connect(_refresh)
	set_process_input(false)


func _add_joint(column: Control, index: int) -> void:
	var joint: Array = editor.clip.joints[index]
	var row: HBoxContainer = editor._row(column)
	row.name = "TrackRow%d" % index
	var title := Button.new()
	title.name = "TrackJoint%d" % index
	title.text = joint[2]
	title.tooltip_text = str(joint[0]) + " / " + str(joint[2]) + "  ·  Select at current time"
	title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.toggle_mode = true
	title.clip_text = true
	title.custom_minimum_size.x = 109
	title.pressed.connect(_select.bind(index))
	row.add_child(title)
	var badge: Label = editor._label(row, "", 32)
	badge.name = "TrackChannels%d" % index
	badge.add_theme_font_size_override("font_size", 11)
	var lane := Control.new()
	lane.name = "TrackChanges%d" % index
	lane.custom_minimum_size = Vector2(84, 23)
	lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lane.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lane.tooltip_text = "Diamond: local value changed. Dot: same value. Click to select the joint and seek a shared pose."
	lane.draw.connect(_draw_lane.bind(index))
	lane.gui_input.connect(_click_lane.bind(index))
	row.add_child(lane)
	_rows.append(row)
	_names.append(title)
	_badges.append(badge)
	_lanes.append(lane)
	_marks.append(PackedByteArray())
	_masks.append(0)


func _switch(on: bool) -> void:
	if on: _curves.button_pressed = false
	_fields.visible = not on and not _curves.button_pressed
	visible = on


func _focus_search() -> void:
	_restore_close = editor.dialog_close_on_escape
	editor.dialog_close_on_escape = false
	set_process_input(true)


func _leave_search() -> void:
	set_process_input(false)
	if _restore_close and is_instance_valid(editor): editor.dialog_close_on_escape = true
	_restore_close = false


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.keycode != KEY_ESCAPE or not _search.has_focus() or not is_visible_in_tree(): return
	get_viewport().set_input_as_handled()
	if event.pressed:
		_search.clear()
		_filter(true)
	else:
		_search.release_focus()


func _refresh() -> void:
	_source = 0
	_selected = -1
	_undo = null
	_redo = null
	if is_visible_in_tree(): sync()
	else: _leave_search()


func sync() -> void:
	if not is_visible_in_tree() or not is_instance_valid(editor) or editor.clip.keys.size() < 2: return
	# History limits can keep the same array length after a real edit.
	# Track the two checkpoint identities instead. Scrubbing only redraws.
	var draft: RefCounted = editor.clip
	var past: Variant = null if draft.undo_steps.is_empty() else draft.undo_steps.back()
	var future: Variant = null if draft.redo_steps.is_empty() else draft.redo_steps.back()
	if _source != draft.get_instance_id() or _seen_keys != draft.keys.size() or not is_same(_undo, past) or not is_same(_redo, future):
		_source = draft.get_instance_id()
		_seen_keys = draft.keys.size()
		_undo = past
		_redo = future
		for index in _rows.size(): _measure(index)
		_filter()
	var changed: bool = _selected != editor.target.selected
	_selected = editor.target.selected
	for i in _rows.size():
		_names[i].set_pressed_no_signal(_selected == i)
		if _rows[i].visible: _lanes[i].queue_redraw()
	if changed and _selected >= 0 and _rows[_selected].visible: _scroll.ensure_control_visible.call_deferred(_rows[_selected])


func _measure(index: int) -> void:
	var limb: String = editor.clip.joints[index][2]
	var previous := Transform3D.IDENTITY
	var previous_weight := 1.0
	var result := PackedByteArray()
	var mask := 0
	for key in editor.clip.keys:
		var current: Transform3D = key.pose.get(limb, Transform3D.IDENTITY)
		var weight: float = key.curves.get(limb, {}).get("weight", 1.0)
		var flags := 0
		if not result.is_empty():
			if not current.origin.is_equal_approx(previous.origin): flags |= MOVE
			if not current.basis.is_equal_approx(previous.basis): flags |= ROTATE
			if not is_equal_approx(weight, previous_weight): flags |= WEIGHT
		result.append(flags)
		mask |= flags
		previous = current
		previous_weight = weight
	_masks[index] = mask
	_marks[index] = result
	_badges[index].text = ("T" if mask & MOVE else "") + ("R" if mask & ROTATE else "") + ("W" if mask & WEIGHT else "")


func _filter(from_top := false) -> void:
	if from_top: _scroll.scroll_vertical = 0
	var term := _search.text.strip_edges().to_lower()
	var count := 0
	var shown := 0
	for i in _rows.size():
		var joint: Array = editor.clip.joints[i]
		var included := not _active.button_pressed or _masks[i] != 0
		if _masks[i] != 0: count += 1
		var matches := term.is_empty() or (str(joint[0]) + " " + str(joint[2])).to_lower().contains(term)
		_rows[i].visible = included and matches
		if _rows[i].visible: shown += 1
	_active.text = "Active %d/%d" % [count, _rows.size()]
	_hint.text = "T Move    R Rotate    W Weight    /    Shared poses"
	if shown == 0:
		_hint.text = "No changing joints. Turn Active off for all." if term.is_empty() else "No matches. Clear search or turn Active off."


func _select(index: int) -> void:
	editor.target.select(index)
	editor.target.item_selected.emit(index)
	editor.status.text = "Selected " + _names[index].text + ". Pose keys are shared across joints."


func _x(index: int, time: float) -> float:
	return PAD + (_lanes[index].size.x - PAD * 2.0) * clampf(time / editor.timeline.max_value, 0.0, 1.0)


func _click_lane(event: InputEvent, index: int) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	_lanes[index].accept_event()
	_select(index)
	var nearest := -1
	var best := 7.0
	for i in editor.clip.keys.size():
		var distance := absf(_x(index, editor.clip.keys[i].time) - event.position.x)
		if distance < best:
			nearest = i
			best = distance
	if nearest >= 0: editor._seek(editor.clip.keys[nearest].time)


func _draw_lane(index: int) -> void:
	var lane := _lanes[index]
	var y := lane.size.y * .5
	if _marks[index].size() != editor.clip.keys.size() or editor.timeline.max_value <= 0: return
	lane.draw_line(Vector2(PAD, y), Vector2(lane.size.x - PAD, y), Color("#94A7BC"))
	for i in editor.clip.keys.size():
		var x := _x(index, editor.clip.keys[i].time)
		if _marks[index][i] == 0: lane.draw_circle(Vector2(x, y), 2.0, Color("#7B8DA3"))
		else:
			lane.draw_colored_polygon(PackedVector2Array([
				Vector2(x, y - 5), Vector2(x + 5, y), Vector2(x, y + 5), Vector2(x - 5, y)
			]), Color("#196AC5"))
	var cursor := _x(index, editor.clock)
	lane.draw_line(Vector2(cursor, 1), Vector2(cursor, lane.size.y - 1), Color("#DF731E"), 2.0)
