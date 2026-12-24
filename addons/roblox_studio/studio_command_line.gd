extends CodeEdit
## The compact desktop field expands while editing. Plain Enter always
## inserts a newline. Ctrl+Enter and the explicit Run button share one route.
const Bookmarks := preload("res://addons/roblox_studio/studio_command_bookmarks.gd")
const History := preload("res://addons/roblox_studio/studio_command_history.gd")
var host: Node
var run_button: Button
var save_button: Button
var history_window: PopupPanel
var draft := ""
var changing := false

func configure(studio: Node, run: Button, save: Button) -> void:
	host = studio
	host._script_editor_controller.setup_lua_editor(self)
	line_folding = false
	gutters_draw_fold_gutter = false
	gutters_draw_line_numbers = false
	minimap_draw = false
	add_theme_font_size_override("font_size", 12)
	run_button = run
	save_button = save
	run_button.tooltip_text = tr("Run (Ctrl+Enter)")
	save_button.tooltip_text = tr("Save this command on this computer (Ctrl+B)")
	run_button.pressed.connect(submit)
	save_button.pressed.connect(save_command)
	placeholder_text = tr("Execute a command with Ctrl+Enter or use Ctrl+Up/Down for history")
	wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	highlight_current_line = false
	context_menu_enabled = true
	scroll_smooth = false
	add_theme_color_override("caret_color", Color("#111722"))
	add_theme_color_override("selection_color", Color("#BCD8FF"))
	add_theme_color_override("font_selected_color", Color("#131A25"))
	add_theme_color_override("font_placeholder_color", Color("#747B85"))
	add_theme_color_override("background_color", Color.TRANSPARENT)
	var border := StyleBoxFlat.new()
	border.bg_color = Color.WHITE
	border.set_corner_radius_all(4)
	border.set_border_width_all(1)
	border.border_color = Color("#477ED4")
	border.content_margin_left = 8
	border.content_margin_right = 6
	add_theme_stylebox_override("focus", border)
	focus_entered.connect(_fit)
	focus_exited.connect(_fit)
	text_set.connect(_changed)
	text_changed.connect(_changed)
	resized.connect(_fit)
	_changed()

func can_edit() -> bool:
	return editable and is_instance_valid(host) and is_visible_in_tree() and not host._is_studio_editing_locked(false) and not host.is_restoring_history and not host._studio_playtest_stopping

func _fit() -> void:
	var rows := clampi(get_total_visible_line_count(), 2, 10) if has_focus() else clampi(get_total_visible_line_count(), 1, 2)
	var height := maxi(24, rows * get_line_height() + 6)
	if int(custom_minimum_size.y) != height: custom_minimum_size.y = height

func _changed() -> void:
	if not changing: host.command_history_cursor = host.command_history.size()
	var empty := text.strip_edges().is_empty()
	run_button.disabled = empty or not editable
	save_button.disabled = empty or not editable
	_fit()

func _input(event: InputEvent) -> void:
	if not has_focus() or not event is InputEventKey or not event.pressed or event.alt_pressed or event.shift_pressed: return
	if not (event.ctrl_pressed or event.meta_pressed): return
	var code: Key = event.keycode
	if code == KEY_NONE or (code > 127 and code < KEY_SPECIAL): code = event.physical_keycode
	if code not in [KEY_ENTER, KEY_KP_ENTER, KEY_B, KEY_UP, KEY_DOWN]: return
	get_viewport().set_input_as_handled()
	if not can_edit() or is_instance_valid(history_window): return
	var focused: Window = Window.get_focused_window()
	if is_instance_valid(focused) and focused != get_window(): return
	for popup in get_window().get_embedded_subwindows():
		if popup.visible and (popup.exclusive or popup is Popup): return
	match code:
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo: submit()
		KEY_B:
			if not event.echo: save_command()
		KEY_UP: _browse(-1)
		KEY_DOWN: _browse(1)

func submit() -> void:
	if not can_edit() or text.strip_edges().is_empty(): return
	host._execute_command_bar(text)
	draft = ""
	_changed()

func save_command() -> void:
	if not can_edit() or text.strip_edges().is_empty(): return
	var result := Bookmarks.edit(text)
	match result:
		OK: host.toolbar_status_label.text = tr("Command saved on this computer.")
		ERR_ALREADY_EXISTS: host.toolbar_status_label.text = tr("Already saved.")
		ERR_INVALID_DATA: host.toolbar_status_label.text = tr("Saved commands must be 16 KiB or smaller.")
		ERR_OUT_OF_MEMORY: host.toolbar_status_label.text = tr("Saved commands are full. Remove one first.")
		_: host.toolbar_status_label.text = tr("Cannot save commands. Check local storage.")

func show_history(anchor: Control) -> void:
	if not can_edit(): return
	if is_instance_valid(history_window):
		history_window.hide()
		return
	history_window = History.new()
	host.add_child(history_window)
	history_window.open_for(self, anchor)

func recall(source: String) -> void:
	if not can_edit(): return
	host.command_history_cursor = host.command_history.size()
	_fill_field(source)
	grab_focus()

func _browse(step: int) -> void:
	var index: int = host.command_history_cursor
	var end: int = host.command_history.size()
	var next := clampi(index + step, maxi(0, end - 10), end)
	if next == index: return
	if index == end: draft = text
	host.command_history_cursor = next
	_fill_field(draft if next == end else host.command_history[next])

func _fill_field(source: String) -> void:
	changing = true
	text = source
	remove_secondary_carets()
	deselect()
	set_caret_line(get_line_count() - 1)
	set_caret_column(get_line(get_caret_line()).length())
	changing = false
