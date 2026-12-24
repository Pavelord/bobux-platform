extends "res://scripts/place_editor/studio/controller.gd"

func _get_active_script_tab() -> Control:
	if host.script_editor_tabs == null or not host.script_editor_tabs.visible or host.script_editor_tabs.get_child_count() == 0:
		return null
	var index := clampi(host.script_editor_tabs.current_tab, 0, host.script_editor_tabs.get_child_count() - 1)
	return host.script_editor_tabs.get_child(index) as Control

func _find_code_edit(root: Node) -> CodeEdit:
	if root is CodeEdit:
		return root as CodeEdit
	for child in root.get_children():
		var found := _find_code_edit(child)
		if found != null:
			return found
	return null

func _find_output_log(root: Node) -> RichTextLabel:
	if root is RichTextLabel:
		return root as RichTextLabel
	for child in root.get_children():
		var found := _find_output_log(child)
		if found != null:
			return found
	return null

func _active_script_node() -> Node:
	var active_tab := _get_active_script_tab()
	if active_tab == null:
		return null
	for instance_id in host.open_scripts.keys():
		if host.open_scripts[instance_id] == active_tab:
			return instance_from_id(int(instance_id))
	return null

func _script_history_back() -> void:
	if host.script_editor_tabs == null or host.script_editor_tabs.get_child_count() < 2:
		return
	host.script_editor_tabs.current_tab = posmod(host.script_editor_tabs.current_tab - 1, host.script_editor_tabs.get_child_count())

func _script_history_forward() -> void:
	if host.script_editor_tabs == null or host.script_editor_tabs.get_child_count() < 2:
		return
	host.script_editor_tabs.current_tab = posmod(host.script_editor_tabs.current_tab + 1, host.script_editor_tabs.get_child_count())

func _format_active_script() -> void:
	var code := _find_code_edit(_get_active_script_tab()) if _get_active_script_tab() != null else null
	if code == null:
		return
	var formatted: PackedStringArray = []
	for raw_line in code.text.replace("\r\n", "\r\n").split("\r\n"):
		formatted.append(str(raw_line).rstrip(" \t"))
	code.text = "\r\n".join(formatted)
	var script_node := _active_script_node()
	if script_node != null:
		_commit_script_editor_source(script_node, code.text)

func _find_in_active_script() -> void:
	var code := _find_code_edit(_get_active_script_tab()) if _get_active_script_tab() != null else null
	if code == null:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Find in Script"
	dialog.ok_button_text = "Find"
	host.add_child(dialog)
	var search := LineEdit.new()
	search.placeholder_text = "Search text"
	search.custom_minimum_size = Vector2(360, 30)
	dialog.add_child(search)
	dialog.confirmed.connect(func() -> void:
		var needle := search.text
		if needle.is_empty():
			return
		for line_index in range(code.get_line_count()):
			var column := code.get_line(line_index).find(needle)
			if column >= 0:
				code.set_caret_line(line_index)
				code.set_caret_column(column)
				code.select(line_index, column, line_index, column + needle.length())
				code.center_viewport_to_caret()
				return
	)
	dialog.popup_centered(Vector2i(400, 130))

func _go_to_line_in_active_script() -> void:
	var code := _find_code_edit(_get_active_script_tab()) if _get_active_script_tab() != null else null
	if code == null:
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Go To Line"
	host.add_child(dialog)
	var line_spin := SpinBox.new()
	line_spin.min_value = 1
	line_spin.max_value = maxi(1, code.get_line_count())
	line_spin.value = code.get_caret_line() + 1
	line_spin.custom_minimum_size = Vector2(220, 30)
	dialog.add_child(line_spin)
	dialog.confirmed.connect(func() -> void:
		code.set_caret_line(clampi(int(line_spin.value) - 1, 0, code.get_line_count() - 1))
		code.center_viewport_to_caret()
	)
	dialog.popup_centered(Vector2i(260, 130))

func _toggle_active_script_breakpoint() -> void:
	var code := _find_code_edit(_get_active_script_tab()) if _get_active_script_tab() != null else null
	if code == null:
		return
	var line := code.get_caret_line()
	var breakpoints: PackedInt32Array = code.get_breakpointed_lines()
	code.set_line_as_breakpoint(line, not breakpoints.has(line))

func _analyze_active_script() -> void:
	var code := _find_code_edit(_get_active_script_tab()) if _get_active_script_tab() != null else null
	if code == null:
		return
	var validation: Dictionary = LuaScriptEngine.validate_script_source(code.text)
	var output := _find_output_log(_get_active_script_tab())
	var message := "Analysis passed: Luau source compiles." if bool(validation.get("ok", false)) else "Analysis failed: %s" % str(validation.get("error", "Unknown error"))
	if output != null:
		(output.get_meta("output_panel") as Control).show()
		output.append_text("[Analysis] %s\r\n" % message)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = message

func _show_find_dialog(code_edit: CodeEdit) -> void:
	_open_script_search(code_edit, false)

func _show_replace_dialog(code_edit: CodeEdit) -> void:
	_open_script_search(code_edit, true)

func _open_script_search(code_edit: CodeEdit, with_replace: bool) -> void:
	var search := code_edit.get_node_or_null("ScriptSearch")
	if search == null:
		search = preload("res://addons/roblox_studio/studio_script_search.gd").new()
		code_edit.add_child(search)
		search.setup(code_edit)
	search.open(with_replace)

func _show_goto_line_dialog(code_edit: CodeEdit) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Go to Line"
	dialog.ok_button_text = "Go"
	host.add_child(dialog)

	var spin := SpinBox.new()
	spin.min_value = 1
	spin.max_value = maxi(1, code_edit.get_line_count())
	spin.value = code_edit.get_caret_line() + 1
	spin.custom_minimum_size = Vector2(240, 36)
	spin.add_theme_stylebox_override("normal", host._studio_line_edit_style())
	dialog.add_child(spin)

	dialog.confirmed.connect(func() -> void:
		var line := clampi(int(spin.value) - 1, 0, code_edit.get_line_count() - 1)
		code_edit.set_caret_line(line)
		code_edit.set_caret_column(0)
		code_edit.center_viewport_to_caret()
	)

	spin.grab_focus()
	dialog.popup_centered(Vector2i(300, 140))

func _validate_script_now(code_edit: CodeEdit, console_text: RichTextLabel) -> void:
	(console_text.get_meta("output_panel") as Control).show()
	code_edit.text = LuaScriptEngine.normalize_script_source(code_edit.text)
	var validation: Dictionary = LuaScriptEngine.validate_script_source(code_edit.text)
	_display_script_validation(code_edit, validation)
	if bool(validation.get("ok", false)):
		console_text.append_text("[color=#4EC9B0][Validate] Syntax OK[/color]\r\n")
	else:
		console_text.append_text("[color=#F44747][Validate Error] %s[/color]\r\n" % str(validation.get("error", "Unknown error")))

func _validate_script_realtime(code_edit: CodeEdit, inst_id: int) -> void:
	if not is_instance_valid(code_edit) or int(code_edit.get_meta("_script_inst_id", 0)) != inst_id:
		return
	var validation: Dictionary = LuaScriptEngine.validate_script_source(code_edit.text)
	_display_script_validation(code_edit, validation)

func _display_script_validation(code_edit: CodeEdit, validation: Dictionary) -> void:
	var old_line := int(code_edit.get_meta("_validation_error_line", -1))
	if old_line >= 0 and old_line < code_edit.get_line_count():
		code_edit.set_line_background_color(old_line, Color(0, 0, 0, 0))
	code_edit.set_meta("_validation_error_line", -1)
	if bool(validation.get("ok", false)):
		code_edit.tooltip_text = "Luau syntax: OK"
		if host.toolbar_status_label != null and int(code_edit.get_meta("_script_inst_id", 0)) == host.active_document_script_id:
			host.toolbar_status_label.text = "Luau syntax OK · %d lines" % code_edit.get_line_count()
		return
	var message := str(validation.get("error", "Unknown syntax error"))
	var source_line := int(validation.get("line", 0))
	if source_line > 0 and source_line <= code_edit.get_line_count():
		var line_index := source_line - 1
		code_edit.set_line_background_color(line_index, Color(0.42, 0.08, 0.08, 0.62))
		code_edit.set_meta("_validation_error_line", line_index)
		code_edit.set_caret_line(line_index)
		code_edit.center_viewport_to_caret()
		code_edit.tooltip_text = "Luau syntax error · line %d: %s" % [source_line, message]
		if host.toolbar_status_label != null and int(code_edit.get_meta("_script_inst_id", 0)) == host.active_document_script_id:
			host.toolbar_status_label.text = "Luau error · line %d: %s" % [source_line, message.left(150)]
	else:
		code_edit.tooltip_text = "Luau syntax error: " + message
		if host.toolbar_status_label != null and int(code_edit.get_meta("_script_inst_id", 0)) == host.active_document_script_id:
			host.toolbar_status_label.text = "Luau error: " + message.left(180)

func _set_script_focus_mode(enabled: bool) -> void:
	if enabled == host._script_focus_mode:
		return
	if enabled:
		host._script_focus_restore = {
			"toolbox": host.toolbox_dock_panel.visible if is_instance_valid(host.toolbox_dock_panel) else false,
			"right": host.right_side.visible if is_instance_valid(host.right_side) else false,
		}
		host._script_focus_mode = true
		if is_instance_valid(host.toolbox_dock_panel): host.toolbox_dock_panel.visible = false
		if is_instance_valid(host.right_side): host.right_side.visible = false
	else:
		host._script_focus_mode = false
		if is_instance_valid(host.toolbox_dock_panel): host.toolbox_dock_panel.visible = bool(host._script_focus_restore.get("toolbox", true))
		if is_instance_valid(host.right_side): host.right_side.visible = bool(host._script_focus_restore.get("right", true))
		host._script_focus_restore.clear()
	if is_instance_valid(host.studio_layout_state): host.studio_layout_state.docks.sync_visibility()

func _toggle_breakpoint_at_caret(code_edit: CodeEdit) -> void:
	var line := code_edit.get_caret_line()
	var breakpoints: PackedInt32Array = code_edit.get_breakpointed_lines()
	code_edit.set_line_as_breakpoint(line, not breakpoints.has(line))

func _on_lua_script_message(context: Node, message: String, is_error: bool) -> void:
	if not host._is_studio_ai_scene_node(context) and not (is_instance_valid(host.studio_playtest_player) and host.studio_playtest_player.is_ancestor_of(context)):
		return
	var reference := str(context.get_meta("roblox_ref", ""))
	for instance_id in host.open_scripts:
		var authored := instance_from_id(int(instance_id)) as Node
		if not is_instance_valid(authored):
			continue
		if authored != context and (reference.is_empty() or str(authored.get_meta("roblox_ref", "")) != reference):
			continue
		var output := _find_output_log(host.open_scripts[instance_id])
		if output != null:
			if output.get_line_count() > 500:
				output.clear()
			output.add_text(("[Error] " if is_error else "") + message + "\r\n")
	if is_error and host.toolbar_status_label != null:
		host.toolbar_status_label.text = "%s: %s" % [context.name, message.left(220)]

func _commit_script_editor_source(script_node: Node, source: String) -> void:
	if script_node == null:
		return
	script_node.set_meta("code", source)
	script_node.set_meta("lua_source", source)
	if host.data_model != null and host.data_model.has_method("build_manifest"):
		var live_manifest: Variant = host.data_model.call("build_manifest", host.current_roblox_place_manifest, true)
		if live_manifest is Dictionary:
			host.current_roblox_place_manifest = (live_manifest as Dictionary).duplicate(false)
	host._commit_editor_history("Edit script source")
