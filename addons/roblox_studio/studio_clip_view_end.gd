extends LineEdit
## Temporary timeline viewport. Only an explicit pose edit can extend
## the saved animation. A per-draft length never enters clip checkpoints.
const FPS := 30
const GUIDE := "View end in seconds:frames (30 fps). Enter to extend the view only. Clear to fit all authored keys."
var editor: AcceptDialog
var _views := {}
var _editing := 0
var _restore_close := false


func setup(host: AcceptDialog, row: HBoxContainer) -> void:
	editor = host
	name = "ClipViewEnd"
	accessibility_name = "Timeline view end, seconds and frames"
	tooltip_text = GUIDE
	max_length = 8
	custom_minimum_size.x = 62
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	var label: Label = editor._label(row, "View")
	label.tooltip_text = GUIDE
	row.add_child(self)
	focus_entered.connect(_begin)
	focus_exited.connect(_reset)
	text_submitted.connect(_submit)
	set_process_input(false)


func _begin() -> void:
	editor._pause()
	_editing = editor.clip.get_instance_id()
	# An embedded AcceptDialog handles ui_close_dialog separately. Only
	# its focused time field may suspend that behavior; never the dock.
	if get_window() == editor and editor.dialog_close_on_escape:
		_restore_close = true
		editor.dialog_close_on_escape = false
	set_process_input(true)
	select_all.call_deferred()


func _reset() -> void:
	_editing = 0
	set_process_input(false)
	if _restore_close:
		_restore_close = false
		if is_instance_valid(editor): editor.dialog_close_on_escape = true
	if is_instance_valid(editor) and not editor.clip.keys.is_empty():
		_show_view(seconds())


func _input(event: InputEvent) -> void:
	# LineEdit can relinquish focus on Escape before _gui_input reaches
	# this script. Keep that one key from dismissing the enclosing dialog.
	if not event is InputEventKey or event.keycode != KEY_ESCAPE: return
	if not has_focus() or not is_visible_in_tree() or _editing == 0: return
	get_viewport().set_input_as_handled()
	if event.pressed:
		if not event.echo: _show_view(seconds())
	else:
		release_focus()


func seconds() -> float:
	var actual: float = editor.clip.duration()
	return maxf(actual, _views.get(editor.clip.get_instance_id(), 0.0))


func refresh() -> float:
	var view := seconds()
	_show_view(view)
	return view


func _caption(view: float) -> String:
	var frames := roundi(view * FPS)
	return "%d:%02d" % [floori(float(frames) / FPS), frames % FPS]


func _show_view(view: float) -> void:
	text = _caption(view)
	tooltip_text = GUIDE + "\nLast authored key: %.3f s." % editor.clip.duration()


func _parse(raw: String) -> float:
	var value := raw.strip_edges()
	if value.is_empty(): return 0.0
	var parts := value.split(":")
	if parts.size() != 2 or parts[0].length() not in [1, 2] or parts[1].length() != 2: return -1.0
	for digits in parts:
		for letter in digits:
			if not "0123456789".contains(letter): return -1.0
	var whole := int(parts[0])
	var frames := int(parts[1])
	if frames >= FPS or whole * FPS + frames <= 0: return -1.0
	return snappedf(whole + float(frames) / FPS, .001)


func _submit(raw: String) -> void:
	if _editing != editor.clip.get_instance_id(): return
	# Millisecond pose keys need not fall exactly on a 30 fps frame.
	if raw == _caption(seconds()):
		_reset()
		release_focus()
		return
	var requested := _parse(raw)
	var last: float = editor.clip.duration()
	var clearing := is_zero_approx(requested)
	if requested < 0 or requested > editor.time_field.max_value or (not clearing and requested < last - .0005):
		editor.status.text = "Use seconds:frames, from the last key to 60:00. Clear the box to fit the clip."
		_reset()
		release_focus()
		return
	if clearing or requested <= last + .0005:
		_views.erase(_editing)
	else:
		_views[_editing] = requested
	var end := refresh()
	if editor.timeline.value > end: editor.timeline.set_value_no_signal(end)
	editor.timeline.max_value = end
	editor._seek(minf(editor.clock, end))
	editor.status.text = "View only. Add a pose in the shaded area to extend playback and saving." if end > last else "Timeline fitted to actual pose keys."
	release_focus()
