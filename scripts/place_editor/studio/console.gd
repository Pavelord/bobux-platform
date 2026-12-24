extends "res://scripts/place_editor/studio/controller.gd"

func _build_command_bar() -> void:
	if host.main_container == null:
		return
	var command_panel := PanelContainer.new()
	command_panel.name = "StatusBar"
	command_panel.custom_minimum_size = Vector2(0, 32)
	command_panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F5F5F5"), Color("#CCCCCC"), 1))
	host.main_container.add_child(command_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	command_panel.add_child(row)
	host.toolbar_status_label = Label.new()
	host.toolbar_status_label.text = "No selection"
	host.toolbar_status_label.custom_minimum_size = Vector2(190, 0)
	host.toolbar_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.toolbar_status_label.add_theme_font_size_override("font_size", 11)
	host.toolbar_status_label.add_theme_color_override("font_color", Color("#555555"))
	row.add_child(host.toolbar_status_label)
	var desktop: bool = not host._is_mobile_studio_runtime()
	host.command_line_edit = preload("res://addons/roblox_studio/studio_command_line.gd").new() if desktop else LineEdit.new()
	host.command_line_edit.name = "CommandLine"
	host.command_line_edit.placeholder_text = "Execute a command with Ctrl+L or use Ctrl+Up/Down for history"
	host.command_line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.command_line_edit.add_theme_font_size_override("font_size", 11)
	host.command_line_edit.add_theme_color_override("font_placeholder_color", Color(0.50, 0.52, 0.56))
	host.command_line_edit.add_theme_color_override("font_color", Color(0.16, 0.17, 0.19))
	host.command_line_edit.add_theme_stylebox_override("normal", host._studio_line_edit_style())
	if not desktop:
		host.command_line_edit.text_submitted.connect(_execute_command_bar)
		host.command_line_edit.gui_input.connect(_on_command_bar_gui_input)
	row.add_child(host.command_line_edit)
	var save_btn: Button
	if desktop:
		save_btn = host._create_studio_icon_button("Save", host.tr("Save command"), Vector2(26, 22))
		save_btn.name = "BookmarkCommand"
		row.add_child(save_btn)
	var history_btn := Button.new()
	history_btn.name = "CommandHistoryButton"
	history_btn.text = "History"
	history_btn.custom_minimum_size = Vector2(74, 24)
	host._style_white_button(history_btn)
	if desktop:
		history_btn.text = ""
		history_btn.icon = host._get_toolbar_icon("History", Color("#414753"))
		history_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		history_btn.add_theme_constant_override("icon_max_width", 16)
		history_btn.tooltip_text = host.tr("Recent and saved commands (Ctrl+Up / Ctrl+Down)")
		history_btn.pressed.connect(host.command_line_edit.show_history.bind(history_btn))
	else:
		history_btn.pressed.connect(_show_command_history_popup.bind(history_btn))
	row.add_child(history_btn)
	var ai_btn := Button.new()
	ai_btn.text = "Bobux AI"
	ai_btn.tooltip_text = "Ask AI to create Luau scripts, parts, or complete models"
	ai_btn.custom_minimum_size = Vector2(86, 24)
	host._style_white_button(ai_btn)
	ai_btn.pressed.connect(host._show_studio_ai_window)
	row.add_child(ai_btn)
	var run_btn := Button.new()
	run_btn.name = "RunCommand"
	run_btn.text = "Run"
	run_btn.custom_minimum_size = Vector2(62, 24)
	run_btn.disabled = false
	host._style_white_button(run_btn)
	row.add_child(run_btn)
	if desktop:
		host.command_line_edit.configure(host, run_btn, save_btn)
	else:
		run_btn.pressed.connect(func() -> void: _execute_command_bar(host.command_line_edit.text))

func _execute_command_bar(source: String) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history or host._studio_playtest_stopping: return
	var command := source.strip_edges()
	if command.is_empty():
		return
	if host.command_history.is_empty() or host.command_history.back() != command:
		host.command_history.append(command)
		if host.command_history.size() > (10 if host.command_line_edit is CodeEdit else 64):
			host.command_history.pop_front()
	host.command_history_cursor = host.command_history.size()
	var context: Node = host._get_selected_editor_node()
	if context == null:
		context = host.data_model if host.data_model != null else host
	if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.has_method("begin_console_command"):
		host.studio_layout_state.begin_console_command()
	var result: Dictionary = LuaScriptEngine.run_script(command, context)
	if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.has_method("finish_console_command"):
		host.studio_layout_state.finish_console_command(result)
	if bool(result.get("ok", false)):
		host.toolbar_status_label.text = "Command completed%s" % (" (scheduled)" if bool(result.get("scheduled", false)) else "")
		host.command_line_edit.clear()
	else:
		host.toolbar_status_label.text = "Command error: %s" % str(result.get("error", "Unknown error"))

func _on_command_bar_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo or host.command_history.is_empty():
		return
	if event.keycode == KEY_UP:
		host.command_history_cursor = maxi(0, host.command_history_cursor - 1)
		host.command_line_edit.text = host.command_history[host.command_history_cursor]
		host.command_line_edit.caret_column = host.command_line_edit.text.length()
		host.command_line_edit.accept_event()
	elif event.keycode == KEY_DOWN:
		host.command_history_cursor = mini(host.command_history.size(), host.command_history_cursor + 1)
		host.command_line_edit.text = "" if host.command_history_cursor >= host.command_history.size() else host.command_history[host.command_history_cursor]
		host.command_line_edit.caret_column = host.command_line_edit.text.length()
		host.command_line_edit.accept_event()

func _show_command_history_popup(anchor: Control) -> void:
	var popup := PopupMenu.new()
	if host.command_history.is_empty():
		popup.add_item("No commands yet")
		popup.set_item_disabled(0, true)
	else:
		var start := maxi(0, host.command_history.size() - 12)
		for index in range(start, host.command_history.size()):
			popup.add_item(host.command_history[index].left(80), index)
		popup.id_pressed.connect(func(index: int) -> void:
			host.command_line_edit.text = host.command_history[index]
			host.command_line_edit.caret_column = host.command_line_edit.text.length()
			host.command_line_edit.grab_focus()
		)
	popup.popup_hide.connect(popup.queue_free)
	host.add_child(popup)
	popup.position = Vector2i(anchor.global_position + Vector2(0, -popup.size.y))
	popup.popup()

func _focus_command_bar() -> void:
	if host.command_line_edit != null:
		host.command_line_edit.grab_focus()

func _open_output_panel() -> void:
	if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.has_method("open_output"):
		host.studio_layout_state.open_output()
		return
	var active_tab: Control = host._get_active_script_tab()
	if active_tab == null:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Open a script to view Output"
		return
	var output: RichTextLabel = host._find_output_log(active_tab)
	if output != null:
		(output.get_meta("output_panel") as Control).show()
		output.scroll_to_line(maxi(0, output.get_line_count() - 1))
