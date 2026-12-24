extends PopupPanel
## A picker only. Loading a recent/saved row explicitly leaves it in the
## editable field and requires a separate Run. No script action lives here.
const Bookmarks := preload("res://addons/roblox_studio/studio_command_bookmarks.gd")
const Chrome := preload("res://addons/roblox_studio/studio_desktop_chrome.gd")
var field: CodeEdit
var tabs: HBoxContainer
var list: VBoxContainer
var message: Label
var saved := false

func open_for(editor: CodeEdit, anchor: Control) -> void:
	field = editor
	name = "CommandHistory"
	theme = field.host.theme
	var frame := Chrome.surface(Color("#FAFAFC"), 6)
	frame.set_border_width_all(1)
	frame.border_color = Color("#BFC3CA")
	frame.set_content_margin_all(9)
	add_theme_stylebox_override("panel", frame)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	tabs = HBoxContainer.new()
	root.add_child(tabs)
	for caption: String in ["Recent", "Saved"]:
		var tab := _button(caption, tr(caption))
		tab.toggle_mode = true
		tab.pressed.connect(_show_page.bind(caption == "Saved"))
		tabs.add_child(tab)
	var scroll := ScrollContainer.new()
	scroll.name = "CommandList"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 1)
	scroll.add_child(list)
	message = Label.new()
	message.add_theme_font_size_override("font_size", 11)
	message.add_theme_color_override("font_color", Color("#565B65"))
	message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(message)
	popup_hide.connect(_dispose)
	var available := field.get_viewport_rect().size
	var area := Vector2(minf(470, available.x - 24), minf(352, maxf(130, anchor.global_position.y - 20)))
	var origin := Vector2(clampf(anchor.get_global_rect().end.x - area.x, 8, maxf(8, available.x - area.x - 8)), maxf(8, anchor.global_position.y - area.y - 6))
	var rect := Rect2i(field.get_viewport().get_screen_transform() * Rect2(origin, area)) if not is_embedded() else Rect2i(Rect2(origin, area))
	popup(rect)
	_show_page(false)

func _button(id: String, caption: String) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.text = caption
	btn.add_theme_font_size_override("font_size", 12)
	for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		btn.add_theme_color_override(key, Color("#242935"))
	for key in ["normal", "hover", "pressed", "focus"]:
		var frame := Chrome.surface({"normal": Color.TRANSPARENT, "hover": Color("#E9EEF7"), "pressed": Color("#DDE8FB"), "focus": Color("#E3EFFF")}[key], 4)
		frame.content_margin_left = 8
		frame.content_margin_right = 8
		btn.add_theme_stylebox_override(key, frame)
	btn.custom_minimum_size = Vector2(30, 26)
	return btn

func _show_page(show_saved: bool) -> void:
	saved = show_saved
	for tab: Button in tabs.get_children(): tab.set_pressed_no_signal((tab.name == "Saved") == saved)
	for row in list.get_children():
		list.remove_child(row)
		row.queue_free()
	var entries: Array = []
	if saved:
		var store := Bookmarks.load_saved()
		if not store.ok:
			message.text = tr("Cannot read saved commands. No data was changed.")
			tabs.get_child(1).grab_focus()
			return
		entries = store.items
	else:
		var recent: Array = field.host.command_history
		for i in range(recent.size() - 1, maxi(-1, recent.size() - 11), -1): entries.append(recent[i])
	message.text = tr("Enter loads a command. Ctrl+Enter runs it from the command bar.")
	if entries.is_empty():
		message.text = tr("No bookmarks yet. Use Ctrl+B to save a command.") if saved else tr("No commands run this session.")
		tabs.get_child(1 if saved else 0).grab_focus()
		return
	for entry: String in entries:
		var row := HBoxContainer.new()
		list.add_child(row)
		var btn := _button("Load", entry.left(260).replace("\n", "  ").replace("\t", "  "))
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.tooltip_text = entry.left(700)
		btn.pressed.connect(_choose.bind(entry))
		row.add_child(btn)
		if saved:
			var remove := _button("Forget", "×")
			remove.tooltip_text = tr("Remove this saved command")
			remove.pressed.connect(_remove.bind(entry))
			row.add_child(remove)
	list.get_child(0).get_child(0).grab_focus.call_deferred()

func _choose(source: String) -> void:
	if not field.can_edit(): return
	hide()
	field.call_deferred("recall", source)

func _remove(source: String) -> void:
	if not field.can_edit(): return
	if Bookmarks.edit(source, true) != OK:
		message.text = tr("Could not remove this command.")
		return
	_show_page(true)

func _dispose() -> void:
	if is_instance_valid(field): field.history_window = null
	queue_free()
