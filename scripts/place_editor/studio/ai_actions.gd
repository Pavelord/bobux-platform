extends "res://scripts/place_editor/studio/controller.gd"

func _studio_ai_node_reference(node: Node) -> String:
	return "node:%d" % node.get_instance_id() if _is_studio_ai_scene_node(node) else ""

func _is_studio_ai_scene_node(node: Node) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion() and (
		node == host.placement_parent or (is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(node))
		or (is_instance_valid(host.data_model) and host.data_model.is_ancestor_of(node)))

func _resolve_studio_ai_reference(reference: String, selected: Node = null, aliases: Dictionary = {}) -> Node:
	var target: Node = null
	if reference == "selected":
		target = selected
	elif reference.begins_with("node:") and reference.trim_prefix("node:").is_valid_int():
		target = instance_from_id(int(reference.trim_prefix("node:"))) as Node
	elif reference.begins_with("action:"):
		target = aliases.get(reference.trim_prefix("action:"), null) as Node
	elif reference == "Workspace":
		target = host.placement_parent
	elif reference in ["StarterPlayerScripts", "StarterCharacterScripts"] and host.data_model != null:
		target = host.data_model.ensure_service("StarterPlayer").get_node_or_null(NodePath(reference))
	elif reference in ["ServerScriptService", "ServerStorage", "StarterGui", "StarterPack", "StarterPlayer", "ReplicatedStorage", "ReplicatedFirst", "Lighting", "SoundService"] and host.data_model != null:
		target = host.data_model.ensure_service(reference)
	return target if _is_studio_ai_scene_node(target) else null

func _apply_studio_ai_actions(actions: Array, selected_ref: String = "") -> int:
	host.studio_ai_last_errors.clear()
	if host._is_studio_editing_locked():
		host.studio_ai_last_errors.append("Stop the playtest before applying AI changes.")
		return 0
	var expanded := preload("res://addons/roblox_studio/studio_ai_planner.gd").expand_actions(actions)
	if not expanded.ok:
		host.studio_ai_last_errors.append(expanded.error)
		return 0
	actions = expanded.actions
	# Compile all returned sources before changing the place. Invalid code must not
	# silently replace working scripts, nor leave half of a dependent build applied.
	for action_variant in actions:
		if not action_variant is Dictionary:
			continue
		var candidate: Dictionary = action_variant
		if str(candidate.get("type", "")) in ["create_script", "update_script"]:
			host.studio_ai_last_errors.append_array(preload("res://addons/roblox_studio/roblox_script_contract.gd").errors(str(candidate.get("source", ""))))
			var validation: Dictionary = LuaScriptEngine.validate_script_source(str(candidate.get("source", "")))
			if not bool(validation.get("ok", false)):
				host.studio_ai_last_errors.append("%s: %s" % [str(candidate.get("name", "Script")), str(validation.get("error", "Invalid script source"))])
	if not host.studio_ai_last_errors.is_empty():
		return 0
	var captured_selection: Node = _resolve_studio_ai_reference(selected_ref) if not selected_ref.is_empty() else host._get_selected_editor_node()
	var aliases := {}
	var created_count := 0
	var created_parts: Array[Node3D] = []
	var drop_origin: Vector3 = host._get_editor_drop_position(12.0)
	for action_variant in actions:
		if not action_variant is Dictionary:
			continue
		var action: Dictionary = action_variant
		var created_node: Node = null
		match str(action.get("type", "")):
			"spawn_asset", "attach_sound":
				var library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
				var asset_id := str(action.get("asset_id", ""))
				var parent := _resolve_studio_ai_reference(str(action.get("parent", "Workspace")), captured_selection, aliases)
				if str(action.get("type")) == "attach_sound":
					created_node = library.attach_sound(asset_id, parent)
				elif parent is Node3D:
					var rotation_: Vector3 = host._studio_ai_vector3(action.get("rotation", [0, 0, 0]), Vector3.ZERO, -360, 360) * PI / 180
					var position_: Vector3 = host._studio_ai_vector3(action.get("position", [0, 0, 0]), Vector3.ZERO, -512, 512)
					var scale_: Vector3 = host._studio_ai_vector3(action.get("scale", [1, 1, 1]), Vector3.ONE, 0.05, 20)
					created_node = library.spawn_asset(asset_id, parent, Transform3D(Basis.from_euler(rotation_).scaled(scale_), position_))
					if created_node != null:
						if parent == host.placement_parent: created_node.global_position += drop_origin
						var mesh_index := 0
						for mesh in created_node.find_children("*", "MeshInstance3D", true, false):
							host._cache_exact_model_mesh(mesh, asset_id, mesh_index)
							host._update_block_collision(mesh)
							mesh_index += 1
						host._set_editor_selection([created_node])
						created_parts.append(created_node)
				if created_node == null:
					host.studio_ai_last_errors.append("Asset unavailable or invalid target: " + asset_id)
				else:
					created_count += 1
			"create_instance":
				var class_name_ := str(action.get("class", ""))
				if class_name_ not in ["ScreenGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame", "UICorner", "UIStroke", "UIPadding", "UIListLayout", "Folder", "Model", "Humanoid", "Attachment", "Explosion", "Tool", "ClickDetector", "ProximityPrompt", "IntValue", "NumberValue", "StringValue", "BoolValue", "BindableEvent", "RemoteEvent"]:
					host.studio_ai_last_errors.append("Unsupported instance class: " + class_name_)
					continue
				var parent := _resolve_studio_ai_reference(str(action.get("parent", "StarterGui" if class_name_ == "ScreenGui" else "Workspace")), captured_selection, aliases)
				if parent == null:
					host.studio_ai_last_errors.append("Instance parent could not be resolved.")
					continue
				created_node = State.RobloxDataModelClass.create_instance(class_name_, str(action.get("name", class_name_)))
				parent.add_child(created_node)
				created_node.set_meta("bobux_ai_generated", true)
				_apply_studio_ai_instance_properties(created_node, action.get("properties", {}))
				created_count += 1
			"update_instance":
				var target := _resolve_studio_ai_reference(str(action.get("target", "")), captured_selection, aliases)
				if target != null and _apply_studio_ai_instance_properties(target, action.get("properties", {})):
					created_count += 1
				else:
					host.studio_ai_last_errors.append("Instance properties could not be updated.")
			"modify_selected", "modify_object":
				var target := captured_selection if str(action.get("type", "")) == "modify_selected" else _resolve_studio_ai_reference(str(action.get("target", "")), captured_selection, aliases)
				if _apply_studio_ai_object_update(target, action):
					created_count += 1
					if target is Node3D:
						created_parts.append(target as Node3D)
				else:
					host.studio_ai_last_errors.append("Cannot edit target: %s" % str(action.get("target", "selected")))
			"update_script":
				var target := _resolve_studio_ai_reference(str(action.get("target", "")), captured_selection, aliases)
				if _update_studio_ai_script(target, action):
					created_count += 1
				else:
					host.studio_ai_last_errors.append("Script target no longer exists or is not a script.")
			"create_script":
				created_node = _create_studio_ai_script(action, captured_selection, aliases)
				if created_node != null:
					created_count += 1
			"set_environment":
				if _apply_studio_ai_environment(action):
					created_count += 1
			"set_player_settings":
				var settings: Dictionary = host._get_current_player_settings()
				for field in [["move_speed", 1, 200], ["jump_velocity", 1, 200], ["sprint_multiplier", 1, 10]]:
					if action.has(field[0]): settings[field[0]] = clampf(float(action[field[0]]), field[1], field[2])
				host._apply_player_settings_to_ui(settings)
				created_count += 1
			"create_tool":
				var authored_tool: Node3D = host._create_authored_tool(null, action)
				if authored_tool != null:
					created_node = authored_tool
					created_parts.append(authored_tool)
					created_count += 1
			"insert_asset":
				var inserted_model: Node3D = host._create_builtin_model(str(action.get("asset", "")), action, drop_origin)
				if inserted_model != null:
					created_node = inserted_model
					for descendant in inserted_model.find_children("*", "MeshInstance3D", true, false):
						if descendant is Node3D:
							created_parts.append(descendant as Node3D)
					created_count += 1
			"create_part":
				var parent := _resolve_studio_ai_reference(str(action.get("parent", "Workspace")), captured_selection, aliases)
				var part: MeshInstance3D = host._create_studio_ai_part(action, parent, drop_origin, parent != host.placement_parent)
				if part != null:
					created_node = part
					created_parts.append(part)
					created_count += 1
			"create_model":
				var parent := _resolve_studio_ai_reference(str(action.get("parent", "Workspace")), captured_selection, aliases)
				if parent == null:
					host.studio_ai_last_errors.append("Model parent could not be resolved.")
					continue
				var model := Node3D.new()
				model.name = str(action.get("name", "Model")).strip_edges()
				if model.name.is_empty():
					model.name = "Model"
				model.set_meta("roblox_class", "Model")
				model.set_meta("bobux_ai_generated", true)
				parent.add_child(model)
				var offset: Vector3 = host._studio_ai_vector3(action.get("position", [0, 0, 0]), Vector3.ZERO, -512.0, 512.0)
				if parent == host.placement_parent:
					model.global_position = drop_origin + offset
				else:
					model.position = offset
				model.rotation_degrees = host._studio_ai_vector3(action.get("rotation", [0, 0, 0]), Vector3.ZERO, -360.0, 360.0)
				var model_created := 0
				var parts: Array = action.get("parts", []) if action.get("parts", []) is Array else []
				for part_variant in parts.slice(0, 96):
					if not part_variant is Dictionary:
						continue
					var model_part: MeshInstance3D = host._create_studio_ai_part(part_variant, model, Vector3.ZERO, true)
					if model_part != null:
						created_parts.append(model_part)
						model_created += 1
				created_count += model_created
				if model_created == 0:
					model.queue_free()
				else:
					created_node = model
		if created_node != null and not str(action.get("id", "")).is_empty():
			aliases[str(action["id"])] = created_node
	if created_count > 0:
		host._on_data_model_gui_changed()
		if not created_parts.is_empty():
			host._set_selection(created_parts)
		host._refresh_explorer()
		host._commit_editor_history("Bobux AI changes")
		if not created_parts.is_empty():
			host.call_deferred("_focus_camera_on_selection")
	return created_count

func _apply_studio_ai_instance_properties(target: Node, properties: Variant) -> bool:
	if not properties is Dictionary:
		return false
	var saved: Dictionary = target.get_meta("roblox_properties", {}).duplicate(true)
	var allowed := ["Text", "TextSize", "TextColor3", "TextTransparency", "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel", "BorderColor3", "Position", "Size", "AnchorPoint", "Visible", "Enabled", "Active", "DisplayOrder", "ZIndex", "AutoButtonColor", "Image", "Value", "MaxActivationDistance", "RequiresHandle", "ToolTip", "ResetOnSpawn", "TextScaled", "TextWrapped"]
	allowed.append_array(["Health", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "UseJumpPower", "AutoRotate", "BlastRadius", "BlastPressure", "DestroyJointRadiusPercent"])
	allowed.append_array(["ActionText", "ObjectText", "HoldDuration", "MaxSpeed", "Disabled"])
	var changed := false
	for key in properties:
		if str(key) == "Attributes" and properties[key] is Dictionary:
			for attribute in properties[key]:
				var value: Variant = properties[key][attribute]
				if value is String or value is bool or value is int or value is float:
					LuaScriptEngine.BobuxInstance.new(target).SetAttribute(str(attribute), value)
			saved["Attributes"] = target.get_meta("roblox_properties", {}).get("Attributes", {}).duplicate(true)
			changed = true
			continue
		if str(key) not in allowed:
			continue
		saved[key] = properties[key]
		if key in ["Text", "Value", "Visible", "Enabled", "MaxActivationDistance", "RequiresHandle", "Health", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "UseJumpPower", "AutoRotate", "BlastRadius", "BlastPressure", "DestroyJointRadiusPercent", "ActionText", "ObjectText", "HoldDuration", "MaxSpeed", "Disabled"]:
			LuaScriptEngine.BobuxInstance.new(target)._set(str(key), properties[key])
		changed = true
	target.set_meta("roblox_properties", saved)
	if target is Control:
		State.RobloxGuiRuntime._apply_udim2_layout(target, saved)
		State.RobloxGuiRuntime._apply_visual_style(target, str(target.get_meta("roblox_class", "Frame")), saved)
	return changed

func _create_studio_ai_script(action: Dictionary, selected: Node = null, aliases: Dictionary = {}) -> Node:
	var script_class := str(action.get("script_type", "Script"))
	if not script_class in ["Script", "LocalScript", "ModuleScript"]:
		script_class = "Script"
	var parent_name := str(action.get("parent", "StarterPlayerScripts" if script_class == "LocalScript" else "ServerScriptService"))
	var script_parent := _resolve_studio_ai_reference(parent_name, selected, aliases)
	if script_parent == null:
		host.studio_ai_last_errors.append("Script parent could not be resolved: %s" % parent_name)
		return null
	var script_node := State.RobloxDataModelClass.create_instance(script_class, str(action.get("name", script_class)))
	script_node.name = str(action.get("name", script_class)).strip_edges()
	if script_node.name.is_empty():
		script_node.name = script_class
	var source := LuaScriptEngine.normalize_script_source(str(action.get("source", "")).left(60000))
	script_node.add_to_group("bobux_scripts")
	script_node.set_meta("script_type", script_class)
	script_node.set_meta("roblox_class", script_class)
	script_node.set_meta("disabled", false)
	script_node.set_meta("code", source)
	script_node.set_meta("lua_source", source)
	script_node.set_meta("bobux_ai_generated", true)
	script_parent.add_child(script_node)
	host._open_script_in_editor(script_node)
	return script_node

func _update_studio_ai_script(target: Node, action: Dictionary) -> bool:
	if not _is_studio_ai_scene_node(target) or not str(target.get_meta("roblox_class", "")) in ["Script", "LocalScript", "ModuleScript"]:
		return false
	if action.has("parent"):
		var script_parent := _resolve_studio_ai_reference(str(action["parent"]))
		if script_parent == null or script_parent == target or target.is_ancestor_of(script_parent):
			return false
		if target.get_parent() != script_parent:
			target.reparent(script_parent)
	if str(action.get("script_type", "")) in ["Script", "LocalScript", "ModuleScript"]:
		target.set_meta("roblox_class", str(action["script_type"]))
		target.set_meta("script_type", str(action["script_type"]))
	var source := LuaScriptEngine.normalize_script_source(str(action.get("source", "")).left(60000))
	target.set_meta("code", source)
	target.set_meta("lua_source", source)
	if action.has("disabled"):
		target.set_meta("disabled", bool(action["disabled"]))
		var properties: Dictionary = target.get_meta("roblox_properties", {})
		properties["Disabled"] = bool(action["disabled"])
		target.set_meta("roblox_properties", properties)
	if action.has("name"):
		target.name = str(action["name"])
		target.set_meta("Name", str(target.name))
	var tab := host.open_scripts.get(target.get_instance_id(), null) as Control
	if is_instance_valid(tab):
		for child in tab.get_children():
			if child is CodeEdit:
				(child as CodeEdit).text = source
	var document_button := host.script_document_buttons.get(target.get_instance_id(), null) as Button
	if is_instance_valid(document_button):
		document_button.text = str(target.name)
	host._open_script_in_editor(target)
	return true

func _apply_studio_ai_object_update(target: Node, action: Dictionary) -> bool:
	if not _is_studio_ai_scene_node(target) or not target is Node3D or bool(target.get_meta("is_roblox_service", false)):
		return false
	var spatial := target as Node3D
	var roblox_class := str(target.get_meta("roblox_class", ""))
	if not target is MeshInstance3D and not roblox_class in ["Model", "Tool", "Folder"]:
		return false
	if action.has("name") and not str(action["name"]).strip_edges().is_empty():
		target.name = str(action["name"]).strip_edges()
		target.set_meta("Name", str(target.name))
		target.set_meta("block_name", str(target.name))
	if action.has("position"):
		spatial.global_position = host._studio_ai_vector3(action["position"], spatial.global_position, -100000.0, 100000.0)
	if action.has("rotation"):
		spatial.rotation_degrees = host._studio_ai_vector3(action["rotation"], spatial.rotation_degrees, -360.0, 360.0)
	if action.has("scale"):
		spatial.scale *= host._studio_ai_vector3(action["scale"], Vector3.ONE, 0.1, 16.0)
	if target is MeshInstance3D:
		var part := target as MeshInstance3D
		if action.has("size"):
			var mesh_size := part.mesh.get_aabb().size if part.mesh != null else Vector3.ONE
			var requested_size: Vector3 = host._studio_ai_vector3(action["size"], part.scale * mesh_size, 0.1, 256.0)
			part.scale = requested_size / mesh_size.max(Vector3.ONE * 0.001)
		host._apply_studio_ai_part_update(part, action, true)
	else:
		var part_action := action.duplicate(true)
		for key in ["name", "position", "rotation", "size", "scale", "target"]:
			part_action.erase(key)
		for descendant in target.find_children("*", "MeshInstance3D", true, false):
			host._apply_studio_ai_part_update(descendant as MeshInstance3D, part_action, true)
	if roblox_class == "Tool":
		for field in [["damage", 0.0, 200.0], ["cooldown", 0.1, 5.0], ["range", 1.0, 24.0]]:
			if action.has(field[0]):
				target.set_meta("bobux_tool_" + str(field[0]), clampf(float(action[field[0]]), field[1], field[2]))
	return true

func _apply_studio_ai_environment(action: Dictionary) -> bool:
	var previous: Dictionary = host.current_roblox_environment_settings
	var previous_lighting: Dictionary = previous.get("lighting", {})
	var sky_color := Color.from_string(str(action.get("sky_color", "#" + host._color_from_array(previous.get("background_color", [0.47, 0.74, 0.95]), Color("#78BDF2")).to_html(false))), Color("#78BDF2"))
	var ambient_color := Color.from_string(str(action.get("ambient_color", "#" + host._color_from_array(previous.get("ambient_color", [0.72, 0.83, 0.91]), Color("#B7D3E8")).to_html(false))), Color("#B7D3E8"))
	var sun_color := Color.from_string(str(action.get("sun_color", "#FFF1D2")), Color("#FFF1D2"))
	var brightness := clampf(float(action.get("brightness", previous_lighting.get("Brightness", 2.0))), 0.0, 8.0)
	var clock_time := clampf(float(action.get("clock_time", previous_lighting.get("ClockTime", 14.0))), 0.0, 24.0)
	var lighting_properties := {
		"ClockTime": clock_time,
		"Brightness": brightness,
		"Ambient": host._color_to_array(ambient_color),
		"OutdoorAmbient": host._color_to_array(ambient_color),
		"ColorShift_Top": host._color_to_array(sun_color),
	}
	host.current_sky_source_path = ""
	host.current_roblox_environment_settings = {
		"custom_sky_color": action.has("sky_color") or bool(previous.get("custom_sky_color", false)),
		"lighting": lighting_properties.duplicate(true),
		"background_color": host._color_to_array(sky_color),
		"ambient_color": host._color_to_array(ambient_color),
		"ambient_energy": clampf(brightness * 0.32, 0.0, 2.0),
		"glow_enabled": brightness > 1.25,
		"glow_intensity": clampf(brightness * 0.18, 0.0, 1.25),
		"glow_bloom": 0.08,
		"fog_enabled": false,
	}
	host.set_meta("roblox_lighting_properties", lighting_properties.duplicate(true))
	if host.data_model != null:
		var lighting := host.data_model.ensure_service("Lighting")
		if lighting != null:
			lighting.set_meta("roblox_properties", lighting_properties.duplicate(true))
			lighting.set_meta("bobux_ai_generated", true)
	host._apply_imported_roblox_environment_preview()
	if host.sun_light != null:
		host.sun_light.light_color = sun_color
		host.sun_light.light_energy = brightness
		host.sun_light.shadow_enabled = true
		var daylight_angle := lerpf(-165.0, 15.0, clock_time / 24.0)
		host.sun_light.rotation_degrees = Vector3(daylight_angle, -32.0, 0.0)
	return true
