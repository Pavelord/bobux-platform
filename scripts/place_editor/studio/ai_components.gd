extends "res://scripts/place_editor/studio/controller.gd"

func _create_studio_ai_part(action: Dictionary, parent: Node, origin: Vector3, local_position: bool) -> MeshInstance3D:
	if parent == null:
		return null
	var shape := str(action.get("shape", "Box"))
	if not shape in ["Box", "Sphere", "Cylinder", "Cone", "Wedge", "CornerWedge", "Truss", "Water", "Spawn", "Checkpoint", "Teleport", "Seat", "VehicleSeat"]:
		shape = "Box"
	var color := Color.from_string(str(action.get("color", "#A3A2A5")), Color("#A3A2A5"))
	var material := str(action.get("material", "Plastic"))
	var can_collide := bool(action.get("can_collide", true))
	var part: MeshInstance3D = host._build_block_instance(shape, color, material, 0.0, can_collide, str(action.get("name", "Part")))
	part.name = str(action.get("name", "Part")).strip_edges()
	if part.name.is_empty():
		part.name = "Part"
	part.scale = _studio_ai_vector3(action.get("size", [4.0, 1.0, 2.0]), Vector3(4.0, 1.0, 2.0), 0.1, 256.0)
	part.rotation_degrees = _studio_ai_vector3(action.get("rotation", [0.0, 0.0, 0.0]), Vector3.ZERO, -360.0, 360.0)
	part.set_meta("anchored", bool(action.get("anchored", true)))
	part.set_meta("bobux_ai_generated", true)
	parent.add_child(part)
	var offset := _studio_ai_vector3(action.get("position", [0.0, 0.0, 0.0]), Vector3.ZERO, -512.0, 512.0)
	if local_position:
		part.position = offset
	else:
		part.global_position = origin + offset
	_apply_studio_ai_part_update(part, action, false)
	return part

func _apply_studio_ai_part_update(part: MeshInstance3D, action: Dictionary, preserve_transform: bool = true) -> void:
	if part == null or not is_instance_valid(part):
		return
	if action.has("name"):
		var requested_name := str(action.get("name", part.name)).strip_edges()
		if not requested_name.is_empty():
			part.name = requested_name
			part.set_meta("block_name", requested_name)
	if action.has("color"):
		var color := Color.from_string(str(action.get("color", "#A3A2A5")), host._get_bobux_block_color(part, Color("#A3A2A5")))
		part.set_meta("bobux_color", Color(color.r, color.g, color.b, 1.0))
	if action.has("material"):
		part.set_meta("material_type", str(action.get("material", "Plastic")))
	if action.has("anchored"):
		part.set_meta("anchored", bool(action.get("anchored", true)))
	if action.has("physics_mode"):
		var physics_mode := str(action.get("physics_mode", "Static")).strip_edges().capitalize()
		part.set_meta("bobux_physics_mode", physics_mode)
		if physics_mode == "Dynamic":
			part.set_meta("anchored", false)
	for physics_field in [
		["mass", "bobux_physics_mass", 1.0, 0.05, 1000.0],
		["friction", "bobux_physics_friction", 0.5, 0.0, 1.0],
		["bounce", "bobux_physics_bounce", 0.0, 0.0, 1.0],
		["gravity_scale", "bobux_physics_gravity_scale", 1.0, -4.0, 4.0],
		["linear_damp", "bobux_physics_linear_damp", 0.1, 0.0, 32.0],
		["angular_damp", "bobux_physics_angular_damp", 0.1, 0.0, 32.0]
	]:
		var action_key := str(physics_field[0])
		if action.has(action_key):
			part.set_meta(
				str(physics_field[1]),
				clampf(float(action.get(action_key, physics_field[2])), float(physics_field[3]), float(physics_field[4]))
			)
	if action.has("can_collide"):
		part.set_meta("can_collide", bool(action.get("can_collide", true)))
	if action.has("effects") and action.get("effects", []) is Array:
		part.set_meta("bobux_ai_effects", (action.get("effects", []) as Array).duplicate(true))
	if action.has("interaction") and action.get("interaction", {}) is Dictionary:
		part.set_meta("bobux_ai_interaction", (action.get("interaction", {}) as Dictionary).duplicate(true))
	if not preserve_transform:
		part.set_meta("bobux_ai_generated", true)
	host._rebuild_block_material(part)
	host._rebuild_block_helpers(part)
	_rebuild_studio_ai_components(part)

func _rebuild_studio_ai_components(part: MeshInstance3D) -> void:
	if part == null or not is_instance_valid(part):
		return
	for child in part.get_children():
		if bool(child.get_meta("bobux_ai_component", false)):
			child.queue_free()
	var effects: Array = part.get_meta("bobux_ai_effects", []) if part.get_meta("bobux_ai_effects", []) is Array else []
	for index in range(effects.size()):
		if not effects[index] is Dictionary:
			continue
		var effect_spec: Dictionary = effects[index]
		var effect_type := str(effect_spec.get("type", ""))
		if not effect_type in ["Fire", "Smoke", "Sparkles", "PointLight"]:
			continue
		var effect_node := State.RobloxDataModelClass.create_instance(effect_type, "%s_%d" % [effect_type, index + 1])
		if effect_node == null:
			continue
		_configure_studio_ai_effect_node(effect_node, effect_spec)
		part.add_child(effect_node)
	var interaction: Dictionary = part.get_meta("bobux_ai_interaction", {}) if part.get_meta("bobux_ai_interaction", {}) is Dictionary else {}
	if interaction.is_empty():
		return
	var mode := str(interaction.get("mode", "click"))
	var interaction_class := "ProximityPrompt" if mode == "proximity" else ("TouchInterest" if mode == "touch" else "ClickDetector")
	var interaction_node := State.RobloxDataModelClass.create_instance(interaction_class, interaction_class)
	if interaction_node == null:
		interaction_node = Node.new()
	interaction_node.name = interaction_class
	interaction_node.set_meta("roblox_class", interaction_node.name)
	interaction_node.set_meta("bobux_ai_component", true)
	interaction_node.set_meta("bobux_runtime_generated", true)
	interaction_node.set_meta("bobux_ai_interaction", interaction.duplicate(true))
	interaction_node.set_meta("roblox_properties", {
		"Enabled": true,
		"ActionText": str(interaction.get("prompt", "Use")),
		"MaxActivationDistance": float(interaction.get("max_distance", 16.0))
	})
	interaction_node.set_meta("max_activation_distance", float(interaction.get("max_distance", 16.0)))
	interaction_node.set_meta("action_text", str(interaction.get("prompt", "Use")))
	if mode == "proximity":
		interaction_node.add_to_group("roblox_proximity_prompts")
	elif mode == "click":
		interaction_node.add_to_group("roblox_click_detectors")
	part.add_child(interaction_node)
	var interaction_source := _studio_ai_interaction_source(mode, str(interaction.get("action", "")))
	if not interaction_source.is_empty():
		var script_node := State.RobloxDataModelClass.create_instance("Script", "InteractionScript")
		if script_node != null:
			script_node.name = "InteractionScript"
			script_node.add_to_group("bobux_scripts")
			script_node.set_meta("script_type", "Script")
			script_node.set_meta("roblox_class", "Script")
			script_node.set_meta("disabled", false)
			script_node.set_meta("code", interaction_source)
			script_node.set_meta("lua_source", interaction_source)
			script_node.set_meta("bobux_ai_component", true)
			script_node.set_meta("bobux_ai_generated", true)
			part.add_child(script_node)

func _studio_ai_interaction_source(mode: String, action: String) -> String:
	var event_expression := "detector.MouseClick"
	if mode == "proximity":
		event_expression = "detector.Triggered"
	elif mode == "touch":
		event_expression = "part.Touched"
	var detector_lookup := "local detector = part:FindFirstChild(\"ClickDetector\")"
	if mode == "proximity":
		detector_lookup = "local detector = part:FindFirstChild(\"ProximityPrompt\")"
	elif mode == "touch":
		detector_lookup = "local detector = part"
	match action:
		"collect":
			return """local part = script.Parent
%s
local collected = false
%s:Connect(function(player)
    if collected then return end
    collected = true
    part:Destroy()
end)
""" % [detector_lookup, event_expression]
		"hide":
			return """local part = script.Parent
%s
local opened = false
%s:Connect(function(player)
    opened = not opened
    part.Transparency = opened and 1 or 0
    part.CanCollide = not opened
end)
""" % [detector_lookup, event_expression]
		"toggle_door":
			return """local door = script.Parent
%s
local closedPosition = door.Position
local openPosition = closedPosition + Vector3.new(0, math.max(door.Size.Y + 0.35, 4), 0)
local opened = false
%s:Connect(function(player)
    if opened then
        door.CanCollide = true
        door.Position = closedPosition
    else
        door.Position = openPosition
        door.CanCollide = false
    end
    opened = not opened
end)
""" % [detector_lookup, event_expression]
		"toggle_effect":
			return """local part = script.Parent
%s
%s:Connect(function(player)
	local effect = part:FindFirstChildOfClass("Fire")
	if effect == nil then effect = part:FindFirstChildOfClass("Smoke") end
	if effect == nil then effect = part:FindFirstChildOfClass("Sparkles") end
	if effect == nil then effect = part:FindFirstChildOfClass("PointLight") end
    if effect then effect.Enabled = not effect.Enabled end
end)
""" % [detector_lookup, event_expression]
	return ""

func _configure_studio_ai_effect_node(effect_node: Node, effect_spec: Dictionary) -> void:
	var effect_type := str(effect_spec.get("type", effect_node.name))
	var primary := Color.from_string(str(effect_spec.get("color", "#FF7814")), Color("#FF7814"))
	effect_node.name = effect_type
	effect_node.set_meta("roblox_class", effect_type)
	effect_node.set_meta("bobux_ai_component", true)
	effect_node.set_meta("bobux_runtime_generated", true)
	effect_node.set_meta("bobux_ai_effect", effect_spec.duplicate(true))
	effect_node.set_meta("roblox_properties", {
		"Enabled": bool(effect_spec.get("enabled", true)),
		"Color": [primary.r, primary.g, primary.b],
		"Brightness": float(effect_spec.get("brightness", 2.0)),
		"Range": float(effect_spec.get("range", 12.0)),
		"Rate": float(effect_spec.get("rate", 20.0))
	})
	if effect_node is GPUParticles3D:
		var particles := effect_node as GPUParticles3D
		particles.emitting = bool(effect_spec.get("enabled", true))
		particles.amount = maxi(1, int(effect_spec.get("rate", 20.0)))
		var process := particles.process_material as ParticleProcessMaterial
		if process == null:
			process = ParticleProcessMaterial.new()
			particles.process_material = process
		process.color = primary
	elif effect_node is Light3D:
		var light := effect_node as Light3D
		light.light_color = primary
		light.light_energy = float(effect_spec.get("brightness", 2.0))
		light.visible = bool(effect_spec.get("enabled", true))
		if light is OmniLight3D:
			(light as OmniLight3D).omni_range = float(effect_spec.get("range", 12.0))

func _studio_ai_vector3(value: Variant, fallback: Vector3, minimum: float, maximum: float) -> Vector3:
	if not value is Array or value.size() < 3:
		return fallback
	return Vector3(
		clampf(float(value[0]), minimum, maximum),
		clampf(float(value[1]), minimum, maximum),
		clampf(float(value[2]), minimum, maximum)
	)
