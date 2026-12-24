extends VBoxContainer
## Local animation events. Timestamps are not pose keys; editing or dragging
## this track never samples or rewrites the rig's transforms.
const Clip = preload("res://addons/roblox_studio/studio_r6_clip.gd")
const PAD := 9.0
var editor: Window
var toggle: Button
var lane := Control.new()
var choices := OptionButton.new()
var event_name := LineEdit.new()
var parameter := LineEdit.new()
var save: Button
var remove: Button
var move: Button
var copy: Button
var paste: Button
var selected := -1
var _clipboard := {}
var _down := -1.0
var _drag := -1.0


func setup(host: Window, button: Button) -> void:
	editor = host
	toggle = button
	name = "AnimationEvents"
	hide()
	toggle.toggle_mode = true
	toggle.name = "ShowClipEvents"
	toggle.tooltip_text = "Show animation events"
	toggle.toggled.connect(func(show_track: bool):
		visible = show_track
		_down = -1.0
		_drag = -1.0
		sync())
	var row: HBoxContainer = editor._row(self)
	choices.name = "ClipEventList"
	choices.fit_to_longest_item = false
	choices.clip_text = true
	choices.custom_minimum_size.x = 148
	choices.accessibility_name = "Select an animation event"
	choices.item_selected.connect(_pick.bind(true))
	row.add_child(choices)
	lane.name = "ClipEventLane"
	lane.custom_minimum_size = Vector2(112, 26)
	lane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lane.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lane.tooltip_text = "Click to seek. Drag an event to move it. The list lets you select overlapping events."
	lane.draw.connect(_draw_track)
	lane.gui_input.connect(_track_input)
	row.add_child(lane)
	copy = editor._button(row, "Copy", _copy)
	paste = editor._button(row, "Paste", _paste)
	remove = editor._button(row, "Delete", _delete)
	paste.tooltip_text = "Copy the saved event to the current playhead"
	var fields: HBoxContainer = editor._row(self)
	_field(fields, event_name, "Event name", Clip.MAX_EVENT_NAME)
	_field(fields, parameter, "Parameter (optional)", Clip.MAX_PARAMETER)
	move = editor._button(fields, "Move here", _move)
	move.tooltip_text = "Move this event to the current playhead"
	save = editor._button(fields, "Add event", _save)
	save.name = "SaveClipEvent"


func _field(row: Control, field: LineEdit, label: String, limit: int) -> void:
	field.placeholder_text = label
	field.accessibility_name = label
	field.max_length = limit
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.x = 120
	field.text_submitted.connect(func(_value: String): _save())
	row.add_child(field)


func refresh(index := -1) -> void:
	var events: Array = editor.clip.events
	toggle.text = "Events" if events.is_empty() else "Events (%d)" % events.size()
	choices.clear()
	choices.add_item("+ New event")
	for event in events:
		choices.add_item("%.3fs   %s" % [event.time, event.name])
	_pick(index + 1, false)


func _pick(index: int, seek: bool) -> void:
	_down = -1.0
	_drag = -1.0
	selected = index - 1
	choices.select(index)
	var item: Dictionary = editor.clip.events[selected] if selected >= 0 else {}
	event_name.text = item.get("name", "")
	parameter.text = item.get("value", "")
	save.text = "Save event" if selected >= 0 else "Add event"
	if selected >= 0 and seek: editor._seek(item.time)
	sync()


func sync() -> void:
	if not visible: return
	var in_range: bool = editor.clock <= editor.clip.duration()
	var can_add: bool = in_range and editor.clip.events.size() < Clip.MAX_EVENTS
	copy.disabled = selected < 0
	paste.disabled = _clipboard.is_empty() or not can_add
	remove.disabled = selected < 0
	save.disabled = selected < 0 and not can_add
	move.disabled = selected < 0 or not in_range or is_equal_approx(editor.clip.events[selected].time, editor.clock)
	lane.queue_redraw()


func _commit(index: int, time: float, label: String, value: String) -> void:
	editor._pause()
	var before: Dictionary = editor.clip.checkpoint(editor.clock)
	var result: int = editor.clip.set_event(index, time, label.strip_edges(), value)
	if result < 0:
		editor.status.text = "Use a valid, unique event name at this time within the clip."
		return
	editor.clip.record(before, "Edit event" if index >= 0 else "Add event")
	refresh(result)
	editor._seek(editor.clip.events[result].time)
	editor.status.text = "Event changed in this draft. Save As to keep it."
	if is_zero_approx(editor.clock):
		editor.status.text = "At 0s this event fires on loop wrap. For the first play, move it past 0s."


func _save() -> void:
	var time: float = editor.clock if selected < 0 else editor.clip.events[selected].time
	_commit(selected, time, event_name.text, parameter.text)


func _move() -> void:
	if selected >= 0:
		_commit(selected, editor.clock, event_name.text, parameter.text)


func _copy() -> void:
	if selected < 0: return
	_clipboard = editor.clip.events[selected].duplicate()
	editor.status.text = "Move the playhead, then paste this event."
	sync()


func _paste() -> void:
	if not _clipboard.is_empty(): _commit(-1, editor.clock, _clipboard.name, _clipboard.value)


func _delete() -> void:
	if selected < 0: return
	editor._pause()
	var before: Dictionary = editor.clip.checkpoint(editor.clock)
	editor.clip.events.remove_at(selected)
	editor.clip.record(before, "Remove event")
	refresh()
	editor._highlight()
	editor.status.text = "Event deleted from draft. Save As to keep it."


func _x(time: float) -> float:
	return PAD + (lane.size.x - PAD * 2.0) * clampf(time / editor.timeline.max_value, 0.0, 1.0)


func _time(x: float) -> float:
	return snappedf(clampf((x - PAD) / maxf(1.0, lane.size.x - PAD * 2.0), 0.0, 1.0) * editor.timeline.max_value, 0.001)


func _nearest(x: float) -> int:
	var best := -1
	var distance := 9.0
	for i in editor.clip.events.size():
		var dx := absf(_x(editor.clip.events[i].time) - x)
		if dx < distance or (is_equal_approx(dx, distance) and i == selected):
			best = i
			distance = dx
	return best


func _track_input(input: InputEvent) -> void:
	if input is InputEventMouseButton and input.button_index == MOUSE_BUTTON_LEFT:
		lane.accept_event()
		if input.pressed:
			var index := _nearest(input.position.x)
			_pick(index + 1, true)
			if index < 0: editor._seek(_time(input.position.x))
			else: _down = input.position.x
		else:
			var move_event := selected >= 0 and _down >= 0.0 and absf(_down - input.position.x) > 3.0
			_down = -1.0
			_drag = -1.0
			if move_event:
				_commit(selected, _time(input.position.x), event_name.text, parameter.text)
			lane.queue_redraw()
	elif input is InputEventMouseMotion and _down >= 0.0:
		if input.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag = _time(input.position.x)
		else:
			_down = -1.0
			_drag = -1.0
		lane.queue_redraw()


func _draw_track() -> void:
	var y := lane.size.y * 0.5
	lane.draw_line(Vector2(PAD, y), Vector2(lane.size.x - PAD, y), Color("#8996A9"), 2.0)
	var cursor := _x(editor.clock)
	lane.draw_line(Vector2(cursor, 1), Vector2(cursor, lane.size.y - 1), Color("#E76F13"), 2.0)
	for i in editor.clip.events.size():
		if i != selected: _diamond(_x(editor.clip.events[i].time), y, Color("#6387AB"))
	if selected >= 0:
		var time: float = _drag if _drag >= 0.0 else editor.clip.events[selected].time
		_diamond(_x(time), y, Color("#1157B9"))


func _diamond(x: float, y: float, color: Color) -> void:
	lane.draw_colored_polygon(PackedVector2Array([
		Vector2(x - 6, y), Vector2(x, y - 7), Vector2(x + 6, y), Vector2(x, y + 7)
	]), color)
