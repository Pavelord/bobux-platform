extends Control
## A one-row, 30 fps timeline for the clip's full-body pose keys.
## Completed gestures edit only the private draft. Events have their own row.
const KeySelection = preload("res://addons/roblox_studio/studio_clip_key_selection.gd")
const KeyMenu = preload("res://addons/roblox_studio/studio_clip_key_menu.gd")
const GROUP_ONLY := "Selected keys move together. Click one key for clipboard or Delete."
const FPS := 30
const PAD := 24.0
const TRACK_Y := 30.0
var editor: Window
var undo: Button
var redo: Button
var _menu: KeyMenu
var _context_down := false
var _scrubbing := false
var _index := -1
var _key: Dictionary = {}
var _down_x := 0.0
var _ghost := -1.0
var _selection := KeySelection.new()
var _group_drag := false
var _group_shift := 0
var _restore_escape := false
var _remove_reserved := false


func setup(host: Window, row: Control) -> void:
	editor = host
	name = "ClipKeyTimeline"
	accessibility_name = "Keyframe timeline, seconds and frames"
	custom_minimum_size = Vector2(275, 44)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Click to seek; press Space to play or pause. Double-click to set a pose key. Ctrl-click extra diamonds to move them together. Drag a diamond to retime it. Hold Shift for fine edits. Right-click or use Shift+F10 for key actions."
	undo = editor._button(row, "Undo", _restore.bind(false))
	redo = editor._button(row, "Redo", _restore.bind(true))
	undo.name = "UndoClipEdit"
	redo.name = "RedoClipEdit"
	focus_exited.connect(cancel)
	visibility_changed.connect(cancel)
	editor.focus_exited.connect(cancel)


func sync() -> void:
	var past: Array = editor.clip.undo_steps
	var future: Array = editor.clip.redo_steps
	_sync_remove()
	undo.disabled = past.is_empty()
	redo.disabled = future.is_empty()
	undo.tooltip_text = "Undo draft edit" if past.is_empty() else "Undo: " + str(past.back().label)
	redo.tooltip_text = "Redo draft edit" if future.is_empty() else "Redo: " + str(future.back().label)
	queue_redraw()


func _restore(forward: bool) -> void:
	cancel()
	editor._pause()
	var time: float = editor.clip.restore(editor.clock, forward)
	if time < 0.0: return
	editor.loop_button.set_pressed_no_signal(editor.clip.looped)
	editor.priority.select(editor.priority.get_item_index(editor.clip.priority))
	editor.events.refresh()
	editor._rebuild_keys()
	editor._seek(time)
	editor.status.text = "Draft edit restored. Save As to keep this version."


func cancel() -> void:
	_selection.clear()
	_end_gesture()


func _end_gesture() -> void:
	if _restore_escape:
		_restore_escape = false
		if is_instance_valid(editor): editor.dialog_close_on_escape = true
	_sync_remove()
	_group_drag = false
	_group_shift = 0
	_context_down = false
	_scrubbing = false
	_index = -1
	_key = {}
	_ghost = -1.0
	queue_redraw()


func _x(time: float) -> float:
	return PAD + (size.x - 2.0 * PAD) * clampf(time / editor.timeline.max_value, 0.0, 1.0)


func _time(x: float, fine: bool) -> float:
	var fraction := clampf((x - PAD) / maxf(1.0, size.x - 2.0 * PAD), 0.0, 1.0)
	var at: float = fraction * editor.timeline.max_value
	if not fine: at = roundf(at * FPS) / FPS
	return minf(editor.timeline.max_value, snappedf(at, 0.001))


func _near(x: float) -> int:
	var index := -1
	var best := 9.0
	for i in editor.clip.keys.size():
		var distance := absf(x - _x(editor.clip.keys[i].time))
		if distance < best:
			best = distance
			index = i
	return index


func _start(event: InputEventMouseButton) -> void:
	_end_gesture()
	grab_focus()
	var x := event.position.x
	var index := _near(x) if absf(event.position.y - TRACK_Y) <= 11.0 else -1
	if index < 0:
		_selection.clear()
		editor._seek(_time(x, event.shift_pressed))
		if event.double_click and not editor.add_key.disabled: editor._add_key()
		else: _scrubbing = true
		return
	if index == 0:
		_selection.clear()
		editor._seek(editor.clip.keys[0].time)
		editor.status.text = "The first pose anchors the start of the animation."
		return
	if event.is_command_or_control_pressed() and not event.alt_pressed:
		var active := _selection.toggle(editor.clip, index)
		editor._seek(editor.clip.keys[active].time)
		editor.status.text = "%d keys selected for dragging. Click once for single-key actions." % _selection.members.size()
		return
	_group_drag = _selection.contains(editor.clip, index)
	if not _group_drag:
		_selection.single(editor.clip, index)
	elif get_window() == editor and editor.dialog_close_on_escape:
		# Swallow Escape only until this embedded group gesture ends.
		editor.dialog_close_on_escape = false
		_restore_escape = true
	editor._seek(editor.clip.keys[index].time)
	_index = index
	_key = editor.clip.keys[index]
	_down_x = x


func _valid_drag() -> bool:
	return _index > 0 and _index < editor.clip.keys.size() and is_same(editor.clip.keys[_index], _key)


func _finish(event: InputEventMouseButton) -> void:
	if _group_drag:
		if _valid_drag() and absf(event.position.x - _down_x) <= 3.0:
			_selection.single(editor.clip, _index)
		elif _valid_drag():
			var point := _time(event.position.x, event.shift_pressed)
			if _selection.commit(editor.clip, _index, point, editor.timeline.max_value, event.shift_pressed):
				editor._rebuild_keys()
				editor._seek(_key.time)
				editor.status.text = "Moved %d pose keys together. Events stayed in place." % _selection.members.size()
			else:
				editor.status.text = "No valid group shift. Keep keys in order and markers within playback."
		_end_gesture()
		return
	if _valid_drag() and absf(event.position.x - _down_x) > 3.0:
		var to := _time(event.position.x, event.shift_pressed)
		var before: Dictionary = editor.clip.checkpoint(_key.time)
		if editor.clip.move_key(_index, to):
			editor.clip.record(before, "Move keyframe")
			editor._rebuild_keys()
			editor._seek(to)
			editor.status.text = "Key moved to %.3f s. Animation events stay at their original times." % to
		else:
			editor.status.text = "Keep pose keys in order and the last pose at or after the last event."
	_end_gesture()


func _context() -> KeyMenu:
	if not is_instance_valid(_menu):
		_menu = KeyMenu.new()
		add_child(_menu)
		_menu.setup(self)
	return _menu


func _right_click(event: InputEventMouseButton) -> void:
	if event.pressed:
		cancel()
		grab_focus()
		_context_down = true
	elif _context_down:
		cancel()
		if not Rect2(Vector2.ZERO, size).has_point(event.position): return
		var index := _near(event.position.x) if absf(event.position.y - TRACK_Y) <= 11.0 else -1
		editor._seek(editor.clip.keys[index].time if index >= 0 else _time(event.position.x, event.shift_pressed))
		_context().open_at(event.position)


func _sync_remove() -> void:
	if not is_instance_valid(editor) or not is_instance_valid(editor.remove_key): return
	var button: Button = editor.remove_key
	if _selection.members.size() > 1 and _selection.current(editor.clip):
		_remove_reserved = true
		button.disabled = true
		button.tooltip_text = GROUP_ONLY
	elif _remove_reserved:
		_remove_reserved = false
		var index: int = editor.clip.index_at(editor.clock)
		button.disabled = not editor.clip.can_remove_key(index)
		button.tooltip_text = "Move later events before shortening the clip" if button.disabled and index > 0 and editor.clip.keys.size() > 2 else "Remove pose key"


# The dock handles Delete before Control._gui_input. Both paths must
# consume group-only commands instead of deleting the active member.
func reserve_group_action(event: InputEventKey) -> bool:
	if not event.pressed or not has_focus() or not is_visible_in_tree(): return false
	if _selection.members.size() < 2 or not _selection.current(editor.clip): return false
	var clipboard := event.is_command_or_control_pressed() and event.keycode in [KEY_C, KEY_X, KEY_V]
	if not clipboard and event.keycode not in [KEY_DELETE, KEY_BACKSPACE]: return false
	if not event.echo:
		_end_gesture()
		editor.status.text = GROUP_ONLY
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		_right_click(event)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed: _start(event)
		else: _finish(event)
	elif event is InputEventMouseMotion and (_scrubbing or _index >= 0):
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			cancel()
			return
		accept_event()
		if _scrubbing: editor._seek(_time(event.position.x, event.shift_pressed))
		elif _valid_drag():
			_ghost = _time(event.position.x, event.shift_pressed)
			if _group_drag:
				_group_shift = _selection.delta_ms(editor.clip, _index, _ghost, editor.timeline.max_value, event.shift_pressed)
				editor.status.text = "Move %d pose keys   %+.3f s   /   Esc to cancel" % [_selection.members.size(), _group_shift * .001]
			else:
				editor.status.text = "Move pose  %.3f s  to  %.3f s    /    Esc to cancel" % [_key.time, _ghost]
			queue_redraw()
	elif event is InputEventKey and event.keycode == KEY_SPACE and has_focus() \
			and not event.ctrl_pressed and not event.meta_pressed and not event.alt_pressed and not event.shift_pressed:
		# Only the focused key lane owns Space, even when it is reparented
		# into the lower dock. Do not interrupt a gesture or auto-repeat.
		accept_event()
		if event.pressed and not event.echo and not _context_down and not _scrubbing and _index < 0:
			editor._play_pause()
	elif event is InputEventKey and event.pressed and not event.echo and has_focus():
		if reserve_group_action(event):
			accept_event()
			return
		if event.keycode == KEY_F10 and event.shift_pressed:
			cancel()
			_context().open_at(Vector2(_x(editor.clock), TRACK_Y))
		elif event.is_command_or_control_pressed() and not event.alt_pressed and event.keycode in [KEY_C, KEY_X, KEY_V]:
			cancel()
			_context().shortcut(event.keycode)
		elif event.keycode == KEY_ESCAPE and (_scrubbing or _index >= 0):
			cancel()
			editor.status.text = "Timeline gesture cancelled."
		elif event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
			_restore(event.keycode == KEY_Y or event.shift_pressed)
		elif event.keycode in [KEY_DELETE, KEY_BACKSPACE] and not editor.remove_key.disabled:
			cancel()
			editor._remove_key()
		elif event.keycode in [KEY_LEFT, KEY_RIGHT]:
			cancel()
			editor._jump_key(1 if event.keycode == KEY_RIGHT else -1)
		else: return
		accept_event()


func _draw() -> void:
	if not is_instance_valid(editor) or editor.timeline.max_value <= 0.0: return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#EDF2F7"))
	if editor.timeline.max_value > editor.clip.duration():
		var last := _x(editor.clip.duration())
		draw_rect(Rect2(last, 1, size.x - PAD - last, size.y - 2), Color("#DAE4F2"))
		draw_line(Vector2(last, 16), Vector2(last, size.y - 2), Color("#7892B7"))
	var border := Color("#3273BD") if has_focus() else Color("#B5C1D0")
	draw_rect(Rect2(Vector2.ZERO, size), border, false, 1.0)
	var span: float = editor.timeline.max_value * FPS
	var step := 1
	while span * 48.0 / step > size.x - PAD * 2: step += 1
	var minor := maxi(1, roundi(step / 5.0))
	for frame in range(0, ceili(span), minor):
		var x := _x(float(frame) / FPS)
		draw_line(Vector2(x, 16), Vector2(x, 20), Color("#B5C1D0"))
	for frame in range(0, ceili(span), step):
		var x := _x(float(frame) / FPS)
		if x <= size.x - PAD - 45.0: _label(x, frame)
	_label(size.x - PAD, roundi(span))
	draw_line(Vector2(PAD, TRACK_Y), Vector2(size.x - PAD, TRACK_Y), Color("#95A8BC"))
	var cursor := _x(editor.clock)
	draw_line(Vector2(cursor, 14), Vector2(cursor, size.y - 2), Color("#E67523"), 2.0)
	var active: int = editor.clip.index_at(editor.clock)
	var multiple := _selection.members.size() > 1 and _selection.current(editor.clip)
	for i in editor.clip.keys.size():
		if i == active: continue
		var selected := multiple and _selection.members.has(i)
		_diamond(_x(editor.clip.keys[i].time), Color("#178BC2") if selected else Color("#58779B"))
	if active >= 0: _diamond(_x(editor.clip.keys[active].time), Color("#145AB2"))
	if _ghost >= 0.0 and _valid_drag():
		if _group_drag:
			if multiple:
				for i: int in _selection.members:
					var t: float = editor.clip.keys[i].time + _group_shift * .001
					_diamond(_x(t), Color("#108369") if _group_shift != 0 else Color("#C14343"))
			return
		_diamond(_x(_ghost), Color("#108369") if editor.clip.can_move_key(_index, _ghost) else Color("#C14343"))


func _label(x: float, frame: int) -> void:
	var caption := "%d:%02d" % [floori(float(frame) / FPS), frame % FPS]
	draw_string(get_theme_default_font(), Vector2(x - 23, 13), caption, HORIZONTAL_ALIGNMENT_CENTER, 46, 11, Color("#35495F"))


func _diamond(x: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 7, TRACK_Y), Vector2(x, TRACK_Y - 8), Vector2(x + 7, TRACK_Y), Vector2(x, TRACK_Y + 8)
	]), color)
