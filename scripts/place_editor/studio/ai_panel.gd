extends "res://scripts/place_editor/studio/controller.gd"

func _show_studio_ai_window() -> void:
	host._set_tool_window_visible("toolbox", true)
	if host.toolbox_content_tabs != null:
		host.toolbox_content_tabs.current_tab = 1
	if host.studio_ai_prompt_edit != null and is_instance_valid(host.studio_ai_prompt_edit):
		host.studio_ai_prompt_edit.grab_focus()
		host.studio_ai_prompt_edit.set_caret_line(host.studio_ai_prompt_edit.get_line_count() - 1)

func _build_studio_ai_window() -> void:
	host.studio_ai_window = Window.new()
	host.studio_ai_window.name = "BobuxAIWindow"
	host.studio_ai_window.title = "Bobux AI Builder"
	host.studio_ai_window.min_size = Vector2i(440, 420)
	host.studio_ai_window.close_requested.connect(host.studio_ai_window.hide)
	host.add_child(host.studio_ai_window)
	var surface := PanelContainer.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F7F8FA"), Color("#D1D4D8"), 1))
	host.studio_ai_window.add_child(surface)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	surface.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var title := Label.new()
	title.text = "Create with Bobux AI"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#202124"))
	column.add_child(title)
	var hint := Label.new()
	hint.text = "Describe a Luau script or a 3D build. The assistant can add validated Parts, Models and Scripts to this place."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("#5F6368"))
	column.add_child(hint)
	host.studio_ai_prompt_edit = TextEdit.new()
	host.studio_ai_prompt_edit.placeholder_text = "Examples:\r\nCreate an anchored wooden house with a door and four windows\r\nWrite a script that makes the selected part change color when touched"
	host.studio_ai_prompt_edit.custom_minimum_size = Vector2(0, 150)
	host.studio_ai_prompt_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.studio_ai_prompt_edit.add_theme_color_override("font_color", Color("#202124"))
	host.studio_ai_prompt_edit.add_theme_color_override("font_placeholder_color", Color("#6B7078"))
	host.studio_ai_prompt_edit.add_theme_color_override("background_color", Color.WHITE)
	column.add_child(host.studio_ai_prompt_edit)
	host.studio_ai_result_label = RichTextLabel.new()
	host.studio_ai_result_label.bbcode_enabled = true
	host.studio_ai_result_label.fit_content = false
	host.studio_ai_result_label.custom_minimum_size = Vector2(0, 120)
	host.studio_ai_result_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.studio_ai_result_label.add_theme_color_override("default_color", Color("#202124"))
	host.studio_ai_result_label.add_theme_stylebox_override("normal", host._studio_panel_style(Color.WHITE, Color("#DADCE0"), 1))
	host.studio_ai_result_label.text = "[color=#5f6368]The generated plan and result will appear here.[/color]"
	column.add_child(host.studio_ai_result_label)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	var close_button := Button.new()
	close_button.text = "Close"
	host._style_white_button(close_button)
	close_button.pressed.connect(host.studio_ai_window.hide)
	actions.add_child(close_button)
	host.studio_ai_submit_button = Button.new()
	host.studio_ai_submit_button.text = "Create in Studio"
	host.studio_ai_submit_button.tooltip_text = "Generate a validated plan and apply it to the current place"
	host._style_white_button(host.studio_ai_submit_button)
	host.studio_ai_submit_button.pressed.connect(_request_and_apply_studio_ai)
	actions.add_child(host.studio_ai_submit_button)

func _request_and_apply_studio_ai() -> void:
	if host.studio_ai_request_active or host.studio_ai_prompt_edit == null or host._is_studio_editing_locked():
		return
	var prompt := host.studio_ai_prompt_edit.text.strip_edges()
	if prompt.length() < 3:
		_append_studio_ai_message("Bobux AI", "Describe what should be created.", "#b3261e")
		return
	host.studio_ai_request_active = true
	host.studio_ai_submit_button.disabled = true
	_append_studio_ai_message("You", prompt, "#202124")
	host.studio_ai_prompt_edit.clear()
	_append_studio_ai_message("Bobux AI", "Preparing a validated Studio plan...", "#5f6368")
	await ToolboxAssetService.refresh_catalog()
	if not host.is_inside_tree(): return
	var context := _build_studio_ai_context(prompt)
	var requested_selection := str(context.get("selected_ref", ""))
	var response: Dictionary = preload("res://addons/roblox_studio/studio_ai_planner.gd").plan_for_request(prompt, context)
	if response.is_empty():
		var script_contract := "\r\nStudio scripting requirements: plain Luau, no HTML entities or markdown in source. Player input uses UserInputService.JumpRequest (never Humanoid.JumpRequested). Character scripts must be LocalScript parent=StarterCharacterScripts and use script.Parent:WaitForChild('Humanoid'). General client scripts use StarterPlayerScripts, Players.LocalPlayer.Character or CharacterAdded:Wait(). StateChanged supplies oldState and newState. Save stores code; Play runs it."
		var scripting_request := RegEx.new()
		scripting_request.compile("(?i)(скрипт|script|lua|прыж|jump|gui|кнопк|button|монет|coin|бафф|buff|летат|fly)")
		var provider_prompt := prompt + script_contract if scripting_request.search(prompt) != null and prompt.length() + script_contract.length() <= 4000 else prompt
		response = await CloudAPI.request_studio_ai(provider_prompt, context)
		response = _normalize_studio_ai_editor_response(response)
		if bool(response.get("ok", false)):
			var repair_feedback := _studio_ai_source_feedback(response.get("actions", []))
			if not repair_feedback.is_empty() and provider_prompt.length() < 2800:
				_append_studio_ai_message("Bobux AI", "Проверка обнаружила ошибку в Lua. Запрашиваю исправленный вариант...", "#975c00")
				response = await CloudAPI.request_studio_ai(provider_prompt + "\r\nPrevious generated source failed compilation. Return a corrected complete plan.\r\n" + repair_feedback.left(1000), context)
	response = _normalize_studio_ai_editor_response(response)
	if not bool(response.get("ok", false)):
		_finish_studio_ai_request()
		_append_studio_ai_message("Bobux AI", str(response.get("error", "Bobux AI request failed.")), "#b3261e")
		return
	var actions_value: Variant = response.get("actions", [])
	var actions: Array = actions_value if actions_value is Array else []
	var expanded := preload("res://addons/roblox_studio/studio_ai_planner.gd").expand_actions(actions)
	if not expanded.ok:
		_finish_studio_ai_request()
		_append_studio_ai_message("Bobux AI", expanded.error, "#b3261e")
		return
	actions = expanded.actions
	for action in actions:
		if action is Dictionary and action.get("type") in ["spawn_asset", "attach_sound"]:
			if not await ToolboxAssetService.ensure_asset(str(action.get("asset_id", ""))):
				_finish_studio_ai_request()
				_append_studio_ai_message("Bobux AI", ToolboxAssetService.last_error, "#b3261e")
				return
	var applied: int = host._apply_studio_ai_actions(actions, requested_selection)
	_finish_studio_ai_request()
	var details := "\r\n".join(host.studio_ai_last_errors)
	if applied <= 0:
		_append_studio_ai_message("Bobux AI", "%s\r\nNothing was changed in the place. %s" % [str(response.get("message", "No supported actions were returned.")), details], "#b3261e")
		return
	_append_studio_ai_message("Bobux AI", "%s\r\nApplied: %d object change(s).%s" % [str(response.get("message", "Done.")), applied, "\r\n" + details if not details.is_empty() else ""], "#137333" if details.is_empty() else "#975c00")

func _finish_studio_ai_request() -> void:
	host.studio_ai_request_active = false
	_sync_submit()

func _sync_submit() -> void:
	if not is_instance_valid(host.studio_ai_submit_button) or not is_instance_valid(host.studio_ai_prompt_edit): return
	var docked: bool = is_instance_valid(host.studio_ai_dock) and host.studio_ai_dock.is_ancestor_of(host.studio_ai_prompt_edit)
	host.studio_ai_submit_button.disabled = host.studio_ai_request_active or (docked and not host._is_mobile_studio_runtime() and host.studio_ai_prompt_edit.text.strip_edges().length() < 3)

func _build_studio_ai_context(query: String = "") -> Dictionary:
	var selected: Node = host._get_selected_editor_node()
	var context := {
		"map_name": host.current_map_name,
		"world_units": "studs",
		"avatar_metrics": {
			"height": 5.8,
			"width": 4.0,
			"depth": 2.0,
			"comfortable_door": [5.0, 8.0],
			"comfortable_room_height": 12.0
		},
		"selected_name": selected.name if selected != null else "",
		"selected_ref": host._studio_ai_node_reference(selected),
		"selected_class": str(selected.get_meta("roblox_class", selected.get_class())) if selected != null else "",
		"selected_position": _vector3_to_array((selected as Node3D).global_position) if selected is Node3D else []
	}
	var pending: Array[Node] = []
	if selected != null:
		pending.append(selected)
	if host.data_model != null:
		pending.append_array(host.data_model.get_children())
	if host.placement_parent != null:
		pending.append(host.placement_parent)
	var seen := {}
	var scene: Array = []
	var source_budget := 24000
	while not pending.is_empty() and scene.size() < 160:
		var node := pending.pop_front() as Node
		if not host._is_studio_ai_scene_node(node) or seen.has(node.get_instance_id()):
			continue
		seen[node.get_instance_id()] = true
		pending.append_array(node.get_children())
		var roblox_class := str(node.get_meta("roblox_class", ""))
		if roblox_class.is_empty() and node != host.placement_parent:
			continue
		var entry := {"ref": host._studio_ai_node_reference(node), "name": str(node.name), "class": roblox_class, "parent": host._studio_ai_node_reference(node.get_parent())}
		entry["attributes"] = LuaScriptEngine.BobuxInstance.new(node).GetAttributes()
		entry["properties"] = node.get_meta("roblox_properties", {}).duplicate(true)
		if node is Node3D:
			entry["position"] = _vector3_to_array((node as Node3D).global_position)
			entry["rotation"] = _vector3_to_array((node as Node3D).rotation_degrees)
		if node is MeshInstance3D:
			entry["size"] = _vector3_to_array((node as MeshInstance3D).scale)
			entry["color"] = "#" + host._get_bobux_block_color(node, Color.WHITE).to_html(false)
			entry["material"] = str(node.get_meta("material_type", "Plastic"))
			entry["anchored"] = bool(node.get_meta("anchored", true))
			entry["can_collide"] = bool(node.get_meta("can_collide", true))
		if roblox_class in ["Script", "LocalScript", "ModuleScript"] and source_budget > 0:
			var source := str(node.get_meta("code", node.get_meta("lua_source", "")))
			var script_tab := host.open_scripts.get(node.get_instance_id(), null) as Control
			if is_instance_valid(script_tab):
				var editor: CodeEdit = null
				for child in script_tab.get_children():
					if child is CodeEdit:
						editor = child
						break
				if editor is CodeEdit:
					source = (editor as CodeEdit).text
			entry["source"] = source.left(mini(source_budget, 16000 if node == selected else 2000))
			entry["source_truncated"] = str(entry["source"]).length() < source.length()
			source_budget -= str(entry["source"]).length()
		scene.append(entry)
	context["scene"] = scene
	context["scene_truncated"] = not pending.is_empty()
	context["prefabs"] = preload("res://addons/roblox_studio/studio_prefab_library.gd").entries()
	context["player_settings"] = host._get_current_player_settings()
	context["environment"] = host.current_roblox_environment_settings.duplicate(true)
	context["asset_candidates"] = preload("res://addons/roblox_studio/toolbox_asset_library.gd").ai_candidates(query) if not query.is_empty() else []
	return context

func _studio_ai_source_feedback(actions: Variant) -> String:
	if not actions is Array:
		return ""
	var feedback: Array[String] = []
	for action in actions:
		if not action is Dictionary or not str(action.get("type", "")) in ["create_script", "update_script"]:
			continue
		var source := str(action.get("source", ""))
		var validation: Dictionary = LuaScriptEngine.validate_script_source(source)
		for problem in preload("res://addons/roblox_studio/roblox_script_contract.gd").errors(source):
			feedback.append("%s: %s" % [action.get("name", "Script"), problem])
		if not bool(validation.get("ok", false)):
			feedback.append("%s: %s\r\nSource: %s" % [action.get("name", "Script"), validation.get("error", "Invalid Lua"), source.left(600)])
	return "\r\n".join(feedback)

func _normalize_studio_ai_editor_response(response: Dictionary) -> Dictionary:
	if response.has("actions") or not bool(response.get("ok", false)):
		return response
	var payload: Variant = response.get("data", {})
	if payload is String:
		var parsed_payload: Variant = JSON.parse_string((payload as String).strip_edges())
		if parsed_payload != null:
			payload = parsed_payload
	if not payload is Dictionary:
		return response
	var normalized: Dictionary = response.duplicate(true)
	for key_variant in (payload as Dictionary).keys():
		normalized[key_variant] = (payload as Dictionary)[key_variant]
	normalized["ok"] = bool(response.get("ok", false)) and bool((payload as Dictionary).get("ok", true))
	return normalized

func _append_studio_ai_message(author: String, message: String, color: String) -> void:
	if host.studio_ai_result_label == null or not is_instance_valid(host.studio_ai_result_label):
		return
	var safe_author := author.replace("[", "(").replace("]", ")")
	var safe_message := message.replace("[", "(").replace("]", ")")
	if host.studio_ai_result_label.has_meta(&"studio_welcome"):
		host.studio_ai_result_label.remove_meta(&"studio_welcome")
		host.studio_ai_result_label.clear()
	host.studio_ai_result_label.append_text("[b]%s[/b]\r\n[color=%s]%s[/color]\r\n\r\n" % [safe_author, color, safe_message])
	host.studio_ai_result_label.scroll_to_line(maxi(0, host.studio_ai_result_label.get_line_count() - 1))

func _vector3_to_array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func _build_studio_ai_dock_chat() -> Control:
	var panel := PanelContainer.new()
	host.studio_ai_dock = panel
	panel.name = "BobuxAIChat"
	panel.custom_minimum_size = Vector2(0, 214)
	panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F1F3F4"), Color("#CDD1D5"), 1, 3))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 7)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)
	var title := Label.new()
	title.text = "Bobux AI"
	title.tooltip_text = "Create parts, models and Luau scripts in the current place"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color("#202124"))
	column.add_child(title)
	host.studio_ai_result_label = RichTextLabel.new()
	host.studio_ai_result_label.bbcode_enabled = true
	host.studio_ai_result_label.custom_minimum_size = Vector2(0, 76)
	host.studio_ai_result_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.studio_ai_result_label.add_theme_font_size_override("normal_font_size", 10)
	host.studio_ai_result_label.add_theme_color_override("default_color", Color("#202124"))
	host.studio_ai_result_label.add_theme_stylebox_override("normal", host._studio_panel_style(Color.WHITE, Color("#DADCE0"), 1, 2))
	host.studio_ai_result_label.text = "[color=#5f6368]Ask for a build or a Luau script. The result is applied to this place.[/color]"
	host.studio_ai_result_label.set_meta(&"studio_welcome", true)
	column.add_child(host.studio_ai_result_label)
	host.studio_ai_prompt_edit = TextEdit.new()
	host.studio_ai_prompt_edit.placeholder_text = "Write a request..."
	host.studio_ai_prompt_edit.custom_minimum_size = Vector2(0, 52)
	host.studio_ai_prompt_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	host.studio_ai_prompt_edit.add_theme_font_size_override("font_size", 11)
	host.studio_ai_prompt_edit.add_theme_color_override("font_color", Color("#202124"))
	host.studio_ai_prompt_edit.add_theme_color_override("font_placeholder_color", Color("#777B82"))
	host.studio_ai_prompt_edit.add_theme_color_override("background_color", Color.WHITE)
	column.add_child(host.studio_ai_prompt_edit)
	host.studio_ai_submit_button = Button.new()
	host.studio_ai_submit_button.text = "Create in Studio"
	host.studio_ai_submit_button.tooltip_text = "Send this request and apply the validated result"
	host.studio_ai_submit_button.custom_minimum_size = Vector2(0, 28)
	host._style_white_button(host.studio_ai_submit_button, Color("#1677D2"))
	host.studio_ai_submit_button.pressed.connect(_request_and_apply_studio_ai)
	column.add_child(host.studio_ai_submit_button)
	if not host._is_mobile_studio_runtime():
		host.studio_ai_prompt_edit.text_changed.connect(_sync_submit)
		_sync_submit()
	return panel
