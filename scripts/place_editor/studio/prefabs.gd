extends "res://scripts/place_editor/studio/controller.gd"

func _create_authored_tool(tool_parent: Node, specification: Dictionary = {}) -> Node3D:
	if host.data_model == null:
		return null
	if tool_parent == null or (bool(tool_parent.get_meta("is_roblox_service", false)) and str(tool_parent.get_meta("roblox_class", "")) != "StarterPack"):
		tool_parent = host.data_model.ensure_service("StarterPack")
	if tool_parent == null:
		return null
	var tool_kind := str(specification.get("tool_kind", "Hammer"))
	if not tool_kind in ["Hammer", "Sword", "Pickup"]:
		tool_kind = "Hammer"
	var default_name := "Tool" if specification.is_empty() else ("Bobux %s" % tool_kind)
	var tool_name := str(specification.get("name", default_name)).strip_edges()
	if tool_name.is_empty():
		tool_name = default_name
	var tool_color := Color.from_string(str(specification.get("color", "#6E97C8")), Color("#6E97C8"))
	var damage := clampf(float(specification.get("damage", 25.0)), 0.0, 200.0)
	var cooldown := clampf(float(specification.get("cooldown", 0.55)), 0.1, 5.0)
	var attack_range := clampf(float(specification.get("range", 5.0)), 1.0, 24.0)
	var fallback_handle_size := Vector3(0.55, 3.5, 0.55) if tool_kind != "Sword" else Vector3(0.45, 4.2, 0.45)
	var handle_size: Vector3 = host._studio_ai_vector3(specification.get("handle_size", [fallback_handle_size.x, fallback_handle_size.y, fallback_handle_size.z]), fallback_handle_size, 0.15, 12.0)

	var tool := State.RobloxDataModelClass.create_instance("Tool", tool_name) as Node3D
	if tool == null:
		return null
	tool.name = tool_name
	tool.set_meta("Name", tool_name)
	tool.set_meta("block_name", tool_name)
	tool.set_meta("bobux_ai_generated", not specification.is_empty())
	tool.set_meta("bobux_tool_kind", tool_kind)
	tool.set_meta("bobux_tool_damage", damage)
	tool.set_meta("bobux_tool_cooldown", cooldown)
	tool.set_meta("bobux_tool_range", attack_range)
	tool.set_meta("bobux_tool_last_activation_msec", 0)
	tool.add_to_group("roblox_tools")
	tool.set_meta("inventory_source", true)
	var tool_properties: Dictionary = tool.get_meta("roblox_properties", {}) if tool.get_meta("roblox_properties", {}) is Dictionary else {}
	tool_properties["RequiresHandle"] = true
	tool_properties["CanBeDropped"] = false
	tool_properties["ToolTip"] = "%s - %.0f damage" % [tool_kind, damage]
	tool_properties["GripPos"] = [0.0, -0.35, 0.0]
	tool.set_meta("roblox_properties", tool_properties)
	tool.visible = false
	tool_parent.add_child(tool, true)

	var handle := _create_authored_tool_part(tool, "Handle", "Box", handle_size, Vector3.ZERO, tool_color.darkened(0.28), "Wood")
	if tool_kind == "Hammer":
		_create_authored_tool_part(tool, "HammerHead", "Box", Vector3(3.1, 1.05, 1.15), Vector3(0.0, handle_size.y * 0.47, 0.0), tool_color, "Metal")
		_create_authored_tool_part(tool, "HammerFace", "Cylinder", Vector3(1.35, 0.5, 1.35), Vector3(1.75, handle_size.y * 0.47, 0.0), tool_color.lightened(0.12), "Metal", Vector3(0.0, 0.0, 90.0))
	elif tool_kind == "Sword":
		_create_authored_tool_part(tool, "Blade", "Wedge", Vector3(0.65, 4.3, 0.28), Vector3(0.0, handle_size.y * 0.83, 0.0), tool_color.lightened(0.35), "Metal")
		_create_authored_tool_part(tool, "Guard", "Box", Vector3(2.3, 0.3, 0.55), Vector3(0.0, handle_size.y * 0.48, 0.0), tool_color, "Metal")
	if handle != null:
		handle.set_meta("bobux_tool_handle", true)

	var local_script := State.RobloxDataModelClass.create_instance("LocalScript", "ToolClient")
	var source := """local tool = script.Parent
local lastSwing = 0
tool.Equipped:Connect(function()
	tool:SetAttribute(\"Equipped\", true)
end)
tool.Unequipped:Connect(function()
    tool:SetAttribute(\"Equipped\", false)
end)
tool.Activated:Connect(function()
    local now = tick()
    if now - lastSwing < %.3f then return end
    lastSwing = now
    tool:SetAttribute(\"LastSwing\", now)
    print(tool.Name .. \" activated\")
end)
""" % cooldown
	local_script.set_meta("code", source)
	local_script.set_meta("lua_source", source)
	local_script.set_meta("disabled", false)
	local_script.set_meta("bobux_ai_generated", not specification.is_empty())
	tool.add_child(local_script, true)
	return tool

func _create_authored_tool_part(parent: Node3D, part_name: String, shape: String, size: Vector3, position: Vector3, color: Color, material: String, rotation_degrees_value: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var part: MeshInstance3D = host._build_imported_block_instance(shape, color, material, 0.0, false, part_name)
	part.name = part_name
	part.scale = size
	part.position = position
	part.rotation_degrees = rotation_degrees_value
	part.set_meta("Name", part_name)
	part.set_meta("block_name", part_name)
	part.set_meta("roblox_class", "Part")
	part.set_meta("anchored", false)
	part.set_meta("can_collide", false)
	parent.add_child(part, true)
	return part

func _create_builtin_model(asset_name: String, options: Dictionary = {}, drop_origin: Vector3 = Vector3.ZERO) -> Node3D:
	var canonical := asset_name.strip_edges().to_lower()
	if canonical == "hammer":
		var hammer_options := options.duplicate(true)
		hammer_options["tool_kind"] = "Hammer"
		return _create_authored_tool(null, hammer_options)
	var specs := _builtin_model_part_specs(canonical)
	if specs.is_empty():
		return null
	var model := Node3D.new()
	model.name = str(options.get("name", asset_name.capitalize())).strip_edges()
	if model.name.is_empty():
		model.name = asset_name.capitalize()
	model.set_meta("roblox_class", "Model")
	model.set_meta("bobux_builtin_asset", canonical)
	model.set_meta("bobux_ai_generated", bool(options.get("bobux_ai_generated", true)))
	host.placement_parent.add_child(model)
	var offset: Vector3 = host._studio_ai_vector3(options.get("position", [0.0, 0.0, 0.0]), Vector3.ZERO, -512.0, 512.0)
	model.global_position = drop_origin + offset
	model.rotation_degrees = host._studio_ai_vector3(options.get("rotation", [0.0, 0.0, 0.0]), Vector3.ZERO, -360.0, 360.0)
	model.scale = host._studio_ai_vector3(options.get("scale", [1.0, 1.0, 1.0]), Vector3.ONE, 0.1, 16.0)
	var requested_color_text := str(options.get("color", "")).strip_edges()
	var tint_enabled := not requested_color_text.is_empty() and requested_color_text.to_upper() != "#A3A2A5"
	var requested_color := Color.from_string(requested_color_text, Color.WHITE)
	for spec_variant in specs:
		if not spec_variant is Dictionary:
			continue
		var spec: Dictionary = spec_variant
		var default_color := Color.from_string(str(spec.get("color", "#A3A2A5")), Color("#A3A2A5"))
		if tint_enabled and bool(spec.get("tint", true)):
			default_color = requested_color
		var part_action := {
			"name": str(spec.get("name", "Part")),
			"shape": str(spec.get("shape", "Box")),
			"size": spec.get("size", [1.0, 1.0, 1.0]),
			"position": spec.get("position", [0.0, 0.0, 0.0]),
			"rotation": spec.get("rotation", [0.0, 0.0, 0.0]),
			"color": default_color.to_html(false),
			"material": str(spec.get("material", "Plastic")),
			"anchored": true,
			"can_collide": bool(spec.get("can_collide", true)),
			"effects": spec.get("effects", []),
			"interaction": spec.get("interaction", {}),
		}
		var part: MeshInstance3D = host._create_studio_ai_part(part_action, model, Vector3.ZERO, true)
		if part != null and bool(spec.get("climbable", false)):
			part.set_meta("climbable", true)
			part.add_to_group("roblox_climbable")
	return model

func _builtin_model_part_specs(asset_name: String) -> Array[Dictionary]:
	match asset_name:
		"coin":
			return [{"name":"Coin", "shape":"Cylinder", "size":[2.6, 0.38, 2.6], "position":[0, 2.2, 0], "rotation":[90, 0, 0], "color":"#F5C542", "material":"Metal", "can_collide":false, "interaction":{"mode":"click", "action":"collect", "prompt":"Collect coin", "max_distance":16}}]
		"tree":
			return [
				{"name":"Trunk", "shape":"Cylinder", "size":[2.0, 8.0, 2.0], "position":[0, 4, 0], "color":"#7A4D2A", "material":"Wood", "tint":false},
				{"name":"CrownLow", "shape":"Sphere", "size":[7.2, 4.5, 7.2], "position":[0, 8.1, 0], "color":"#2E8B45", "material":"Grass"},
				{"name":"CrownHigh", "shape":"Sphere", "size":[5.4, 4.0, 5.4], "position":[0, 11.0, 0], "color":"#39A852", "material":"Grass"},
			]
		"crate":
			return [
				{"name":"CrateBody", "shape":"Box", "size":[4,4,4], "position":[0,2,0], "color":"#A86F3D", "material":"Wood"},
				{"name":"BraceA", "shape":"Box", "size":[0.35,5.2,0.25], "position":[0,2,2.08], "rotation":[0,0,45], "color":"#6D4427", "material":"Wood", "tint":false},
				{"name":"BraceB", "shape":"Box", "size":[0.35,5.2,0.25], "position":[0,2,2.1], "rotation":[0,0,-45], "color":"#6D4427", "material":"Wood", "tint":false},
			]
		"chair":
			return [
				{"name":"Seat", "shape":"Box", "size":[4,0.6,4], "position":[0,3,0], "color":"#9A6337", "material":"Wood"},
				{"name":"Back", "shape":"Box", "size":[4,4.5,0.55], "position":[0,5.4,-1.72], "color":"#9A6337", "material":"Wood"},
				{"name":"Leg1", "shape":"Box", "size":[0.55,3,0.55], "position":[-1.5,1.5,-1.5], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg2", "shape":"Box", "size":[0.55,3,0.55], "position":[1.5,1.5,-1.5], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg3", "shape":"Box", "size":[0.55,3,0.55], "position":[-1.5,1.5,1.5], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg4", "shape":"Box", "size":[0.55,3,0.55], "position":[1.5,1.5,1.5], "color":"#754724", "material":"Wood", "tint":false},
			]
		"table":
			return [
				{"name":"Top", "shape":"Box", "size":[8,0.7,5], "position":[0,4.2,0], "color":"#9A6337", "material":"Wood"},
				{"name":"Leg1", "shape":"Box", "size":[0.65,4.2,0.65], "position":[-3.2,2.1,-1.7], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg2", "shape":"Box", "size":[0.65,4.2,0.65], "position":[3.2,2.1,-1.7], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg3", "shape":"Box", "size":[0.65,4.2,0.65], "position":[-3.2,2.1,1.7], "color":"#754724", "material":"Wood", "tint":false},
				{"name":"Leg4", "shape":"Box", "size":[0.65,4.2,0.65], "position":[3.2,2.1,1.7], "color":"#754724", "material":"Wood", "tint":false},
			]
		"lamp":
			return [
				{"name":"Base", "shape":"Cylinder", "size":[2.4,0.5,2.4], "position":[0,0.25,0], "color":"#4B4F58", "material":"Metal", "tint":false},
				{"name":"Pole", "shape":"Cylinder", "size":[0.45,8,0.45], "position":[0,4.25,0], "color":"#4B4F58", "material":"Metal", "tint":false},
				{"name":"Light", "shape":"Sphere", "size":[2.2,2.2,2.2], "position":[0,8.7,0], "color":"#FFE08A", "material":"Neon", "can_collide":false, "effects":[{"type":"PointLight", "color":"#FFE08A", "enabled":true, "brightness":2.4, "range":18}]},
			]
		"door":
			return [
				{"name":"Door", "shape":"Box", "size":[5,8,0.45], "position":[0,4,0], "color":"#7A4728", "material":"Wood", "interaction":{"mode":"click", "action":"hide", "prompt":"Open door", "max_distance":16}},
				{"name":"Knob", "shape":"Sphere", "size":[0.45,0.45,0.45], "position":[1.8,4,0.32], "color":"#E1B34C", "material":"Metal", "can_collide":false, "tint":false},
			]
		"ladder":
			# Use the same open X-braced TrussPart used by Roblox instead of the
			# old disconnected rails and oversized cylinder rungs.
			return [{"name":"TrussLadder", "shape":"Truss", "size":[2.0,12.0,2.0], "position":[0,6.0,0], "color":"#A3A2A5", "material":"Plastic", "climbable":true}]
		"arch":
			return [
				{"name":"LeftPillar", "shape":"Box", "size":[3,10,3], "position":[-5,5,0], "color":"#B8A58D", "material":"Concrete"},
				{"name":"RightPillar", "shape":"Box", "size":[3,10,3], "position":[5,5,0], "color":"#B8A58D", "material":"Concrete"},
				{"name":"ArchTop", "shape":"Cylinder", "size":[13,3,3], "position":[0,10,0], "rotation":[0,0,90], "color":"#B8A58D", "material":"Concrete"},
			]
		"stairs":
			var stairs: Array[Dictionary] = []
			for stair_index in range(8):
				stairs.append({"name":"Step%d" % (stair_index + 1), "shape":"Box", "size":[6,0.75,2.2], "position":[0,0.375 + stair_index * 0.75,stair_index * -1.7], "color":"#A87945", "material":"WoodPlanks"})
			return stairs
	return []
