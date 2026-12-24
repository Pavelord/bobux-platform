extends "res://scripts/place_editor/studio/controller.gd"

const ScriptTitle := preload("res://addons/roblox_studio/studio_script_title.gd")

func _is_gui_script_parent(node: Node) -> bool:
	var cursor := node
	while cursor != null:
		var roblox_class := str(cursor.get_meta("roblox_class", ""))
		if roblox_class in [
			"StarterGui", "PlayerGui", "ScreenGui", "SurfaceGui", "BillboardGui",
			"CanvasGroup", "Frame", "ScrollingFrame", "TextLabel", "TextButton",
			"TextBox", "ImageLabel", "ImageButton"
		]:
			return true
		cursor = cursor.get_parent()
	return false

func _show_service_properties(service_name: String) -> void:
	host._clear_inspector()
	var label := Label.new()
	label.text = "Service: " + service_name
	host.inspector_panel.add_child(label)

func _open_script_in_editor(script_node: Node) -> void:
	var inst_id := script_node.get_instance_id()
	host._ensure_script_document_button(script_node)

	if host.open_scripts.has(inst_id):
		host._show_script_document(inst_id)
		return

	var tab_root := VBoxContainer.new()
	tab_root.name = script_node.name
	tab_root.set_meta("script_title_subject", weakref(script_node))
	host.script_editor_tabs.add_child(tab_root)
	host.open_scripts[inst_id] = tab_root
	host._show_script_document(inst_id)

	# --- Toolbar ---
	var toolbar := HBoxContainer.new()
	toolbar.name = "ScriptActions"
	toolbar.add_theme_constant_override("separation", 6)
	toolbar.add_theme_constant_override("margin_left", 8)
	toolbar.add_theme_constant_override("margin_right", 8)
	toolbar.add_theme_constant_override("margin_top", 4)
	toolbar.add_theme_constant_override("margin_bottom", 4)
	tab_root.add_child(toolbar)

	var script_type := str(script_node.get_meta("script_type", "Script"))
	var type_label := Label.new()
	type_label.text = script_type
	type_label.add_theme_font_size_override("font_size", 11)
	type_label.add_theme_color_override("font_color", Color("#888888"))
	type_label.add_theme_constant_override("margin_right", 12)
	toolbar.add_child(type_label)

	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.tooltip_text = "Save script (Ctrl+S)"
	host._style_white_button(save_btn)
	toolbar.add_child(save_btn)

	var find_btn := Button.new()
	find_btn.text = "Find"
	find_btn.tooltip_text = "Find (Ctrl+F)"
	host._style_white_button(find_btn)
	toolbar.add_child(find_btn)

	var replace_btn := Button.new()
	replace_btn.text = "Replace"
	replace_btn.tooltip_text = "Replace (Ctrl+H)"
	host._style_white_button(replace_btn)
	toolbar.add_child(replace_btn)

	var goto_btn := Button.new()
	goto_btn.text = "Go to Line"
	goto_btn.tooltip_text = "Go to Line (Ctrl+G)"
	host._style_white_button(goto_btn)
	toolbar.add_child(goto_btn)

	var validate_btn := Button.new()
	validate_btn.text = "Validate"
	validate_btn.tooltip_text = "Check syntax (Ctrl+Shift+V)"
	host._style_white_button(validate_btn)
	toolbar.add_child(validate_btn)
	var output_toggle_btn := Button.new()
	output_toggle_btn.text = "Output"
	output_toggle_btn.tooltip_text = "Show or hide the script output panel"
	host._style_white_button(output_toggle_btn)
	toolbar.add_child(output_toggle_btn)
	var focus_btn := Button.new()
	focus_btn.name = "ScriptFocusButton"
	focus_btn.text = "Restore Docks" if host._script_focus_mode else "Focus Editor"
	focus_btn.tooltip_text = "Hide Studio side docks to give the code editor more space"
	host._style_white_button(focus_btn)
	toolbar.add_child(focus_btn)

	var keyboard_btn: Button = null
	if host._is_mobile_studio_runtime():
		keyboard_btn = Button.new()
		keyboard_btn.text = "Keyboard"
		keyboard_btn.tooltip_text = "Focus the code editor and open the screen keyboard"
		host._style_white_button(keyboard_btn)
		toolbar.add_child(keyboard_btn)

	# Keep the close action at the far end of the toolbar.
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.tooltip_text = "Close tab (Ctrl+W)"
	host._style_white_button(close_btn)
	toolbar.add_child(close_btn)

	var editor_output_split := VSplitContainer.new()
	editor_output_split.name = "EditorOutputSplit"
	editor_output_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_output_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor_output_split.add_theme_constant_override("separation", 8)
	editor_output_split.add_theme_constant_override("minimum_grab_thickness", 14)
	editor_output_split.touch_dragger_enabled = host._is_mobile_studio_runtime()
	editor_output_split.dragger_visibility = SplitContainer.DRAGGER_VISIBLE
	editor_output_split.drag_nested_intersections = true
	editor_output_split.add_theme_constant_override("autohide", 0)
	var split_bar_style := StyleBoxFlat.new()
	split_bar_style.bg_color = Color("#D8DDE3")
	editor_output_split.add_theme_stylebox_override("split_bar_background", split_bar_style)
	tab_root.add_child(editor_output_split)

	# --- Editor ---
	var code_edit := CodeEdit.new()
	code_edit.text = script_node.get_meta("code", "")
	code_edit.set_meta("_saved_source", code_edit.text)
	code_edit.set_meta("_script_dirty", false)
	code_edit.custom_minimum_size = Vector2(0, 170 if host._is_mobile_studio_runtime() else 220)
	code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.size_flags_stretch_ratio = 3.2
	setup_lua_editor(code_edit)
	editor_output_split.add_child(code_edit)
	var validation_timer := Timer.new()
	validation_timer.name = "ScriptValidationDebounce"
	validation_timer.one_shot = true
	validation_timer.wait_time = 0.45
	tab_root.add_child(validation_timer)
	code_edit.set_meta("_validation_timer", validation_timer)
	validation_timer.timeout.connect(host._validate_script_realtime.bind(code_edit, inst_id))

	if keyboard_btn != null:
		keyboard_btn.pressed.connect(func() -> void:
			code_edit.grab_focus()
		)
		code_edit.call_deferred("grab_focus")

	var document_button := host.script_document_buttons.get(inst_id, null) as Button
	code_edit.text_changed.connect(func() -> void:
		var is_dirty := code_edit.text != str(code_edit.get_meta("_saved_source", ""))
		code_edit.set_meta("_script_dirty", is_dirty)
		if document_button != null and is_instance_valid(document_button):
			document_button.text = ScriptTitle.caption(script_node, is_dirty)
		# Validate after the user pauses typing. Creating/compiling a Luau state
		# for every keystroke made large scripts noticeably stall the Studio UI.
		validation_timer.start()
	)

	# --- Output Panel (resizable) ---
	var console_panel := PanelContainer.new()
	console_panel.custom_minimum_size = Vector2(0, 100 if host._is_mobile_studio_runtime() else 120)
	console_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_panel.size_flags_stretch_ratio = 1.0
	console_panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#FFFFFF"), Color("#D4D8DD"), 1))
	console_panel.hide()
	editor_output_split.add_child(console_panel)
	editor_output_split.set_deferred("split_offsets", PackedInt32Array([0]))

	var console_vbox := VBoxContainer.new()
	console_vbox.add_theme_constant_override("separation", 4)
	console_vbox.add_theme_constant_override("margin_left", 8)
	console_vbox.add_theme_constant_override("margin_right", 8)
	console_vbox.add_theme_constant_override("margin_top", 6)
	console_vbox.add_theme_constant_override("margin_bottom", 6)
	console_panel.add_child(console_vbox)

	var console_header := HBoxContainer.new()
	console_header.add_theme_constant_override("separation", 8)
	console_vbox.add_child(console_header)

	var console_title := Label.new()
	console_title.text = "Output Log"
	console_title.add_theme_font_size_override("font_size", 11)
	console_title.add_theme_color_override("font_color", Color("#3B4652"))
	console_header.add_child(console_title)

	var clear_console_btn := Button.new()
	clear_console_btn.text = "Clear"
	clear_console_btn.custom_minimum_size = Vector2(60, 22)
	host._style_white_button(clear_console_btn)
	console_header.add_child(clear_console_btn)

	var console_text := RichTextLabel.new()
	console_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	console_text.scroll_following = true
	console_text.add_theme_color_override("default_color", Color("#263238"))
	console_text.add_theme_font_size_override("normal_font_size", 12)
	console_text.bbcode_enabled = true
	console_vbox.add_child(console_text)
	console_text.set_meta("output_panel", console_panel)

	var editor_status_panel := PanelContainer.new()
	editor_status_panel.custom_minimum_size = Vector2(0, 24)
	editor_status_panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F3F5F7"), Color("#D4D8DD"), 1))
	tab_root.add_child(editor_status_panel)
	var editor_status_row := HBoxContainer.new()
	editor_status_row.add_theme_constant_override("separation", 12)
	editor_status_panel.add_child(editor_status_row)
	var language_status := Label.new()
	language_status.text = "Luau"
	language_status.add_theme_color_override("font_color", Color("#3F4852"))
	editor_status_row.add_child(language_status)
	var indent_status := Label.new()
	indent_status.text = "Spaces: 4"
	indent_status.add_theme_color_override("font_color", Color("#68727E"))
	editor_status_row.add_child(indent_status)
	var status_spacer := Control.new()
	status_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_status_row.add_child(status_spacer)
	var cursor_status := Label.new()
	cursor_status.text = "Ln 1, Col 1"
	cursor_status.add_theme_color_override("font_color", Color("#3F4852"))
	editor_status_row.add_child(cursor_status)
	code_edit.caret_changed.connect(func() -> void:
		cursor_status.text = "Ln %d, Col %d" % [code_edit.get_caret_line() + 1, code_edit.get_caret_column() + 1]
	)

	# Store references for external access
	code_edit.set_meta("_script_inst_id", inst_id)
	code_edit.set_meta("_console_text", console_text)
	code_edit.set_meta("_document_button", document_button)
	code_edit.set_meta("_script_node", script_node)

	# --- Connections ---
	save_btn.pressed.connect(func() -> void: _save_script_tab(code_edit))
	find_btn.pressed.connect(func() -> void: host._show_find_dialog(code_edit))
	replace_btn.pressed.connect(func() -> void: host._show_replace_dialog(code_edit))
	goto_btn.pressed.connect(func() -> void: host._show_goto_line_dialog(code_edit))
	validate_btn.pressed.connect(func() -> void: host._validate_script_now(code_edit, console_text))
	clear_console_btn.pressed.connect(func() -> void: console_text.clear())

	close_btn.pressed.connect(_request_close_script_tab.bind(code_edit))
	output_toggle_btn.pressed.connect(func() -> void:
		console_panel.visible = not console_panel.visible
	)
	console_panel.visibility_changed.connect(func():
		output_toggle_btn.text = "Hide Output" if console_panel.visible else "Output")
	focus_btn.pressed.connect(func() -> void:
		host._set_script_focus_mode(not host._script_focus_mode)
		focus_btn.text = "Restore Docks" if host._script_focus_mode else "Focus Editor"
	)
	var float_editor_btn := Button.new()
	float_editor_btn.name = "FloatScriptEditorButton"
	float_editor_btn.text = "Отдельное окно"
	float_editor_btn.tooltip_text = "Открыть редактор в отдельном изменяемом окне"
	float_editor_btn.visible = not host._is_mobile_studio_runtime()
	host._style_white_button(float_editor_btn)
	toolbar.add_child(float_editor_btn)
	float_editor_btn.pressed.connect(host._toggle_script_editor_window)

	# CodeEdit has no add_shortcut() method in Godot 4. Route editor shortcuts
	# through its focused gui_input signal instead of silently failing at runtime.
	code_edit.gui_input.connect(_on_script_editor_gui_input.bind(code_edit, console_text))

	host.script_editor_tabs.current_tab = host.script_editor_tabs.get_tab_idx_from_control(tab_root)


# ===== Script Editor Helpers =====

func _on_script_editor_gui_input(event: InputEvent, code_edit: CodeEdit, console_text: RichTextLabel) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var key_event := event as InputEventKey
	if not key_event.ctrl_pressed:
		return
	var handled := true
	match key_event.keycode:
		KEY_S:
			_save_script_tab(code_edit)
		KEY_F:
			host._show_find_dialog(code_edit)
		KEY_H:
			host._show_replace_dialog(code_edit)
		KEY_G:
			host._show_goto_line_dialog(code_edit)
		KEY_W:
			_request_close_script_tab(code_edit)
		KEY_V:
			if key_event.shift_pressed:
				host._validate_script_now(code_edit, console_text)
			else:
				handled = false
		_:
			handled = false
	if handled:
		code_edit.accept_event()

func _request_close_script_tab(code_edit: CodeEdit) -> void:
	if not is_instance_valid(code_edit):
		return
	if not _script_editor_has_unsaved_changes(code_edit):
		_close_script_tab(code_edit, false)
		return
	var script_node := code_edit.get_meta("_script_node", null) as Node
	var confirm := ConfirmationDialog.new()
	confirm.title = "Unsaved Changes"
	confirm.dialog_text = "Save changes to %s before closing?" % (script_node.name if is_instance_valid(script_node) else "this script")
	confirm.ok_button_text = "Save"
	confirm.add_button("Don't Save", true, "dont_save")
	confirm.add_button("Cancel", false, "cancel")
	host.add_child(confirm)
	confirm.confirmed.connect(func() -> void:
		_save_and_close_tab(code_edit)
		if is_instance_valid(confirm): confirm.queue_free()
	)
	confirm.custom_action.connect(func(action: String) -> void:
		if action == "dont_save":
			_close_script_tab(code_edit, false)
		if is_instance_valid(confirm): confirm.queue_free()
	)
	confirm.canceled.connect(func() -> void:
		if is_instance_valid(confirm): confirm.queue_free()
	)
	confirm.close_requested.connect(func() -> void:
		if is_instance_valid(confirm): confirm.queue_free()
	)
	confirm.popup_centered()

func _script_editor_has_unsaved_changes(code_edit: CodeEdit) -> bool:
	if not is_instance_valid(code_edit):
		return false
	var dirty := code_edit.text != str(code_edit.get_meta("_saved_source", ""))
	code_edit.set_meta("_script_dirty", dirty)
	var document_button := code_edit.get_meta("_document_button", null) as Button
	var script_node := code_edit.get_meta("_script_node", null) as Node
	if is_instance_valid(document_button) and is_instance_valid(script_node):
		document_button.text = ScriptTitle.caption(script_node, dirty)
	return dirty

func _save_script_tab(code_edit: CodeEdit) -> bool:
	var inst_id := int(code_edit.get_meta("_script_inst_id", 0))
	var console_text := code_edit.get_meta("_console_text", null) as RichTextLabel
	var document_button := code_edit.get_meta("_document_button", null) as Button
	var script_node := code_edit.get_meta("_script_node", null) as Node

	if not is_instance_valid(script_node):
		if console_text: console_text.append_text("[Error] Script instance no longer exists.\r\n")
		return false

	code_edit.text = LuaScriptEngine.normalize_script_source(code_edit.text)
	var validation: Dictionary = LuaScriptEngine.validate_script_source(code_edit.text)
	host._display_script_validation(code_edit, validation)
	if not bool(validation.get("ok", false)):
		if console_text:
			(console_text.get_meta("output_panel") as Control).show()
			console_text.append_text("[Compile Error] %s\r\n" % str(validation.get("error", "Unknown syntax error")))
		return false

	host._commit_script_editor_source(script_node, code_edit.text)
	code_edit.set_meta("_saved_source", code_edit.text)
	code_edit.set_meta("_script_dirty", false)
	if document_button != null and is_instance_valid(document_button):
		document_button.text = ScriptTitle.caption(script_node)
	if console_text: console_text.append_text("[System] Saved successfully.\r\n")
	return true

func _save_and_close_tab(code_edit: CodeEdit) -> void:
	if not _save_script_tab(code_edit):
		return
	_close_script_tab(code_edit, true)

func _close_script_tab(code_edit: CodeEdit, _saved: bool) -> void:
	var inst_id := int(code_edit.get_meta("_script_inst_id", 0))
	var doc_button := code_edit.get_meta("_document_button", null) as Button
	var tab_root := host.open_scripts.get(inst_id) as Control

	if host.open_scripts.has(inst_id):
		host.open_scripts.erase(inst_id)
	if host.script_document_buttons.has(inst_id):
		host.script_document_buttons.erase(inst_id)
	if doc_button != null and is_instance_valid(doc_button):
		doc_button.queue_free()

	if tab_root != null and is_instance_valid(tab_root):
		tab_root.queue_free()

	if host.active_document_script_id == inst_id:
		host._show_viewport_document()
	else:
		host._refresh_document_tab_styles()

func setup_lua_editor(code_edit: CodeEdit) -> void:
	var highlighter := CodeHighlighter.new()
	for kw in [
		"and", "break", "do", "else", "elseif", "end", "false", "for",
		"function", "if", "in", "local", "nil", "not", "or", "repeat",
		"return", "then", "true", "until", "while", "continue"
	]:
		highlighter.add_keyword_color(kw, Color("#0451A5"))
	for type_name in ["number", "string", "boolean", "table", "any", "void"]:
		highlighter.add_keyword_color(type_name, Color("#267F99"))
	for api in [
		"game", "workspace", "script", "print", "warn", "error",
		"wait", "task", "Instance", "Vector3", "Vector2", "CFrame",
		"Color3", "BrickColor", "UDim", "UDim2", "Enum", "math",
		"string", "table", "pairs", "ipairs", "next", "select",
		"tostring", "tonumber", "type", "typeof", "rawget", "rawset"
	]:
		highlighter.add_keyword_color(api, Color("#267F99"))
	for roblox_api in [
		"Game", "Workspace", "Players", "Lighting", "ReplicatedStorage",
		"ServerScriptService", "ServerStorage", "StarterGui", "StarterPack",
		"StarterPlayer", "Teams", "SoundService", "TextChatService",
		"RunService", "TweenService", "Debris", "CollectionService",
		"DataStoreService", "UserInputService", "ContextActionService",
		"MarketplaceService", "BadgeService", "InsertService", "PhysicsService",
		"HttpService", "TeleportService", "LocalizationService", "coroutine",
		"os", "debug", "bit32", "utf8", "buffer", "super"
	]:
		highlighter.add_keyword_color(roblox_api, Color("#267F99"))
	for member_name in [
		"GetService", "FindFirstChild", "FindFirstChildOfClass", "WaitForChild",
		"GetChildren", "GetDescendants", "IsA", "Clone", "Destroy", "GetAttribute",
		"SetAttribute", "GetPivot", "PivotTo", "Connect", "Once", "Disconnect",
		"Fire", "FireServer", "FireClient", "FireAllClients", "Invoke", "InvokeServer",
		"Play", "Stop", "GetPropertyChangedSignal", "GetAttributeChangedSignal",
		"Lerp", "Dot", "Cross", "Magnitude", "Unit", "Name", "Parent", "Position",
		"CFrame", "Size", "Color", "Transparency", "Anchored", "CanCollide", "Health",
		"WalkSpeed", "JumpPower", "Touched", "Changed", "Heartbeat", "RenderStepped",
		"OnServerEvent", "OnClientEvent", "OnServerInvoke", "OnClientInvoke",
		"FillBlock", "FillBall", "FillCylinder", "FillWedge", "FillRegion", "Clear",
		"WorldToCell", "CellCenterToWorld", "CellCornerToWorld", "CountCells", "Terrain", "Sound",
		"SoundId", "Volume", "Looped", "Playing", "PlaybackSpeed", "TimePosition",
		"Create", "Cancel", "Pause", "PlaybackState", "Completed",
		"Air", "Asphalt", "Basalt", "Brick", "Cobblestone", "Concrete", "Grass", "Ground",
		"Ice", "LeafyGrass", "Limestone", "Marble", "Metal", "Mud", "Neon", "Plastic",
		"Rock", "Salt", "Sand", "Sandstone", "Slate", "Snow", "SmoothPlastic", "Water",
		"Wood", "WoodPlanks", "Linear", "Sine", "Quad", "Cubic", "Bounce", "Elastic", "InOut"
	]:
		highlighter.add_member_keyword_color(member_name, Color("#795E26"))
	highlighter.add_color_region('"', '"', Color("#A31515"))
	highlighter.add_color_region("'", "'", Color("#A31515"))
	highlighter.add_color_region("[[", "]]", Color("#A31515"))
	highlighter.add_color_region("--[[", "]]", Color("#008000"), false)
	highlighter.add_color_region("--", "", Color("#008000"), true)
	highlighter.number_color = Color("#098658")
	highlighter.symbol_color = Color("#333333")
	highlighter.function_color = Color("#795E26")
	highlighter.member_variable_color = Color("#001080")
	code_edit.syntax_highlighter = highlighter
	code_edit.indent_automatic = true
	code_edit.indent_size = 4
	code_edit.line_folding = true
	code_edit.gutters_draw_fold_gutter = true
	code_edit.gutters_draw_line_numbers = true
	code_edit.indent_use_spaces = true
	code_edit.highlight_current_line = true
	code_edit.minimap_draw = not host._is_mobile_studio_runtime()
	code_edit.minimap_width = 88
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY if host._is_mobile_studio_runtime() else TextEdit.LINE_WRAPPING_NONE
	code_edit.virtual_keyboard_enabled = true
	code_edit.code_completion_enabled = true
	code_edit.code_completion_prefixes = [".", ":"]
	if not code_edit.code_completion_requested.is_connected(_on_lua_code_completion_requested.bind(code_edit)):
		code_edit.code_completion_requested.connect(_on_lua_code_completion_requested.bind(code_edit))
	code_edit.auto_brace_completion_enabled = true
	code_edit.add_theme_font_override("font", State.CASCADIA_MONO_FONT)
	code_edit.add_theme_font_size_override("font_size", 17 if host._is_mobile_studio_runtime() else 14)
	code_edit.add_theme_color_override("background_color", Color("#FFFFFF"))
	code_edit.add_theme_color_override("font_color", Color("#202124"))
	code_edit.add_theme_color_override("font_readonly_color", Color("#6B7280"))
	code_edit.add_theme_color_override("caret_color", Color("#202124"))
	code_edit.add_theme_color_override("current_line_color", Color("#F3F6FA"))
	code_edit.add_theme_color_override("selection_color", Color("#B7D7F8"))
	code_edit.add_theme_color_override("line_number_color", Color("#7A828C"))
	code_edit.add_theme_color_override("completion_background_color", Color("#FFFFFF"))
	code_edit.add_theme_color_override("completion_selected_color", Color("#DCEBFA"))
	code_edit.add_theme_color_override("completion_existing_color", Color("#EAF2FB"))
	code_edit.add_theme_color_override("completion_scroll_color", Color("#AAB4BF"))
	code_edit.add_theme_color_override("completion_scroll_hovered_color", Color("#7E8995"))
	var completion_style := StyleBoxFlat.new()
	completion_style.bg_color = Color("#FFFFFF")
	completion_style.border_color = Color("#B9C3CF")
	completion_style.set_border_width_all(1)
	completion_style.set_corner_radius_all(3)
	completion_style.content_margin_left = 4
	completion_style.content_margin_right = 4
	code_edit.add_theme_stylebox_override("completion", completion_style)

func _on_lua_code_completion_requested(code_edit: CodeEdit) -> void:
	if not is_instance_valid(code_edit):
		return
	var caret_line := code_edit.get_caret_line()
	var caret_column := code_edit.get_caret_column()
	var before_caret := code_edit.get_line(caret_line).left(caret_column)
	var member_regex := RegEx.new()
	member_regex.compile("[.:]([A-Za-z_][A-Za-z0-9_]*)?$")
	var member_match := member_regex.search(before_caret)
	var member_context := member_match != null
	var query := str(member_match.get_string(1)) if member_context else ""
	if not member_context:
		var word_regex := RegEx.new()
		word_regex.compile("[A-Za-z_][A-Za-z0-9_]*$")
		var word_match := word_regex.search(before_caret)
		if word_match != null:
			query = word_match.get_string()
	var candidates: Array[Dictionary] = []
	if before_caret.ends_with("Enum.Material."):
		for name in ["Air", "Asphalt", "Basalt", "Brick", "Cobblestone", "Concrete", "CorrodedMetal", "CrackedLava", "DiamondPlate", "Fabric", "Foil", "ForceField", "Glacier", "Glass", "Granite", "Grass", "Ground", "Ice", "LeafyGrass", "Leather", "Limestone", "Marble", "Metal", "Mud", "Neon", "Pavement", "Pebble", "Plastic", "Rock", "Salt", "Sand", "Sandstone", "Slate", "Snow", "SmoothPlastic", "Water", "Wood", "WoodPlanks"]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_VARIABLE})
	elif before_caret.ends_with("Enum.EasingStyle."):
		for name in ["Back", "Bounce", "Circular", "Cubic", "Elastic", "Exponential", "Linear", "Quad", "Quart", "Quint", "Sine"]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_VARIABLE})
	elif before_caret.ends_with("Enum.EasingDirection."):
		for name in ["In", "InOut", "Out"]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_VARIABLE})
	elif before_caret.ends_with("Enum.HumanoidStateType."):
		for name in ["Climbing", "Dead", "Freefall", "GettingUp", "Jumping", "Landed", "Running", "Seated", "Swimming"]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_VARIABLE})
	elif before_caret.ends_with("Vector3.") or before_caret.ends_with("Vector2.") or before_caret.ends_with("CFrame.") or before_caret.ends_with("TweenInfo."):
		candidates.append({"name": "new", "kind": CodeEdit.KIND_FUNCTION})
	elif before_caret.ends_with("Color3."):
		for name in ["fromRGB", "fromHSV", "new"]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_FUNCTION})
	elif member_context:
		for name in [
			"GetService", "FindFirstChild", "FindFirstChildOfClass", "FindFirstAncestor",
			"WaitForChild", "GetChildren", "GetDescendants", "IsA", "Clone", "Destroy",
			"GetAttribute", "SetAttribute", "GetAttributes", "GetPivot", "PivotTo",
			"Connect", "Once", "Disconnect", "Wait", "Fire", "FireServer", "FireClient",
			"FireAllClients", "Invoke", "InvokeServer", "InvokeClient", "Play", "Stop",
			"FillBlock", "FillBall", "FillCylinder", "FillWedge", "FillRegion", "Clear",
			"WorldToCell", "CellCenterToWorld", "CellCornerToWorld", "CountCells",
			"GetPropertyChangedSignal", "GetAttributeChangedSignal", "Lerp", "Dot", "Cross",
			"Magnitude", "Unit", "Name", "Parent", "Position", "CFrame", "Size", "Color",
			"SoundId", "Volume", "Looped", "Playing", "PlaybackSpeed", "TimePosition",
			"Create", "Cancel", "Pause", "PlaybackState", "Completed",
			"Transparency", "Anchored", "CanCollide", "Health", "WalkSpeed", "JumpPower",
			"Touched", "Changed", "Heartbeat", "RenderStepped", "OnServerEvent", "OnClientEvent",
			"OnServerInvoke", "OnClientInvoke", "LocalPlayer", "Character", "PlayerGui", "Backpack"
		]:
			candidates.append({"name": name, "kind": CodeEdit.KIND_FUNCTION})
	else:
		for name in [
			"game", "workspace", "script", "Instance", "Vector3", "Vector2", "CFrame", "Color3",
			"BrickColor", "UDim", "UDim2", "Enum", "task", "TweenInfo", "RaycastParams",
			"print", "warn", "error", "assert", "pairs", "ipairs", "next", "pcall", "xpcall",
			"require", "typeof", "tostring", "tonumber", "math", "string", "table", "coroutine",
			"RunService", "Players", "Workspace", "Lighting", "ReplicatedStorage", "ServerStorage",
			"ServerScriptService", "StarterGui", "StarterPlayer", "StarterPack", "SoundService",
			"CollectionService", "TweenService", "Debris", "UserInputService", "HttpService"
		]:
			var kind := CodeEdit.KIND_CLASS if name in ["Instance", "Vector3", "Vector2", "CFrame", "Color3", "BrickColor", "UDim", "UDim2", "Enum", "TweenInfo", "RaycastParams"] else CodeEdit.KIND_FUNCTION if name in ["print", "warn", "error", "assert", "pairs", "ipairs", "next", "pcall", "xpcall", "require", "typeof", "tostring", "tonumber"] else CodeEdit.KIND_VARIABLE
			candidates.append({"name": name, "kind": kind})
	var added := 0
	for candidate in candidates:
		var name := str(candidate.name)
		if not query.is_empty() and not name.to_lower().begins_with(query.to_lower()):
			continue
		code_edit.add_code_completion_option(int(candidate.kind), name, name, Color("#9CDCFE"))
		added += 1
		if added >= 48:
			break
	code_edit.update_code_completion_options(true)
