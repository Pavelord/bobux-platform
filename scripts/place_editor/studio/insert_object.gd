extends "res://scripts/place_editor/studio/controller.gd"
const LightingEffects := preload("res://addons/roblox_studio/roblox_lighting_effects.gd")
const NewNames := preload("res://addons/roblox_studio/studio_instance_names.gd")
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const StoragePreview := preload("res://addons/roblox_studio/studio_storage_preview.gd")
const LightDefaults := preload("res://addons/roblox_studio/studio_light_defaults.gd")
const AttachmentFrames := preload("res://scripts/player/humanoid/character_frame.gd")
const AttachmentCodec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")

func _open_insert_object_dialog(selected_parent: Node = null) -> void:
	var target: Node = selected_parent if is_instance_valid(selected_parent) else host._get_selected_editor_node()
	preload("res://scripts/place_editor/studio/studio_insert_palette.gd").open(host, target)

func _insert_roblox_instance(selected_parent: Node, roblox_class: String) -> void:
	if host._is_studio_editing_locked() or host.data_model == null:
		return
	var insert_in_preview: bool = selected_parent != null and (selected_parent.get_meta("roblox_class", "") in ["ViewportFrame", "WorldModel"] or State.RobloxInstanceTree.viewport_frame_ancestor(selected_parent) != null)
	if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
		_add_script_to_node(_resolve_insert_parent(selected_parent, roblox_class), "", roblox_class)
		return
	if not insert_in_preview and roblox_class in ["Part", "WedgePart", "CornerWedgePart", "TrussPart", "MeshPart", "Seat", "VehicleSeat"]:
		_add_shape_to_node(_resolve_insert_parent(selected_parent, roblox_class), roblox_class)
		return
	if roblox_class == "Character":
		_add_character_to_node(_resolve_insert_parent(selected_parent, "Model"))
		return
	# Plain Tool uses the standard empty instance and its reversible history.
	# Explicit gameplay prefabs keep their separate _add_tool_to_node path.
	if roblox_class == "SpawnLocation":
		_add_spawn_to_node(_resolve_insert_parent(selected_parent, roblox_class))
		return
	if roblox_class == "PointLight":
		_add_light_to_node(_resolve_insert_parent(selected_parent, roblox_class))
		return
	if roblox_class == "Sound":
		_add_sound_to_node(_resolve_insert_parent(selected_parent, roblox_class))
		return
	var gui_object := State.RobloxDataModelClass.default_service_for_class(roblox_class) == "StarterGui"
	var screens := []
	if gui_object and not selected_parent is Control:
		screens = host.data_model.ensure_service("StarterGui").get_children()
	var parent_node := _resolve_insert_parent(selected_parent, roblox_class)
	if parent_node == null:
		return
	if roblox_class == "Atmosphere":
		for child in parent_node.get_children():
			if child.get_meta("roblox_class", "") == "Atmosphere" and not child.is_queued_for_deletion():
				host._set_editor_selection([child])
				if host.toolbar_status_label:
					host.toolbar_status_label.text = "Lighting already has an Atmosphere. Edit the existing one."
				return
	var instance := State.RobloxDataModelClass.create_instance(roblox_class, roblox_class)
	if roblox_class == "MaterialVariant":
		instance.set_meta("roblox_properties", preload("res://addons/roblox_studio/studio_material_variants.gd").DEFAULTS.duplicate())
	if LightingEffects.DEFAULTS.has(roblox_class):
		LightingEffects.watch(host)
		instance.set_meta("roblox_properties", LightingEffects.DEFAULTS[roblox_class].duplicate(true))
	preload("res://addons/roblox_studio/studio_gui_design.gd").initialize(instance, roblox_class)
	if roblox_class == "TextChatCommand":
		instance.set_meta("roblox_properties", preload("res://addons/roblox_studio/studio_text_chat.gd").DEFAULTS.TextChatCommand.duplicate(true))
	if roblox_class == "SpotLight" and instance is SpotLight3D:
		instance.spot_range = 16.0 * host._get_workspace_stud_scale()
		instance.spot_angle = 45.0
		instance.set_meta("roblox_properties", {"Angle": 90.0, "Brightness": 1.0, "Enabled": true, "Face": 5, "Range": 16.0})
		LightDefaults.apply_to_new(host, instance)
	NewNames.prepare(host, parent_node, instance, roblox_class)
	var centered: bool = roblox_class == "Attachment" and not insert_in_preview and parent_node == selected_parent \
		and _prepare_center_attachment(parent_node, instance)
	parent_node.add_child(instance, true)
	if host.roblox_explorer != null:
		host.roblox_explorer.request_reveal([instance])
	if insert_in_preview and instance is MeshInstance3D:
		preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").hide_logical_geometry(instance)
	host._refresh_explorer()
	host._set_editor_selection([instance])
	host._show_properties_for_node(instance)
	if centered or insert_in_preview or roblox_class.begins_with("UI") or State.RobloxDataModelClass.default_service_for_class(roblox_class) == "StarterGui" or instance is Control:
		host._on_data_model_gui_changed()
	var added_screen: bool = gui_object and not selected_parent is Control and parent_node.get_meta("roblox_class", "") == "ScreenGui" and not screens.has(parent_node)
	_record_insertion(parent_node if added_screen else instance, roblox_class)

# Explorer creates a *new* centered point. Like Model > Attachment, the
# authored frame is rigid in studs; only the backend inherits Part size.
func _prepare_center_attachment(parent_node: Node, instance: Node) -> bool:
	if host.is_restoring_history or host.has_meta("_rbxl_staging_document"): return false
	var part := parent_node as MeshInstance3D
	var pin := instance as Node3D
	if part == null or part.mesh == null or part.is_queued_for_deletion() or not part.is_inside_tree(): return false
	if part.get_meta("roblox_class", "") != "Part" or not part.is_in_group("studio_parts"): return false
	var world := host.placement_parent
	if not is_instance_valid(world) or not world.is_ancestor_of(part): return false
	if not is_same(world.get_meta("_bobux_studio_workspace", false), true): return false
	if pin == null or pin.get_class() != "Node3D" or pin.top_level or pin.has_meta("CFrame") or pin.has_meta("roblox_properties"): return false
	var base := part.global_transform
	if not AttachmentFrames.frame_error(base).is_empty() or base.basis.determinant() <= 0.0: return false
	var pose := Transform3D(base.basis.inverse() * base.basis.orthonormalized(), Vector3.ZERO)
	if not AttachmentFrames.frame_error(pose).is_empty(): return false
	pin.transform = pose
	pin.set_meta("roblox_properties", {"CFrame": AttachmentCodec.encode(Transform3D.IDENTITY)})
	# Properties captures both IDs before the normal insertion history entry.
	host.data_model._ensure_node_ref(part)
	host.data_model._ensure_node_ref(pin)
	return true

func _record_insertion(node: Node, kind: String) -> void:
	# Non-geometry objects cannot be undone by restoring only a Part snapshot.
	# Use the same detached instance and endpoint identity as Paste and GUI.
	var label := "Insert %s" % kind
	if node is MeshInstance3D and node.is_in_group("studio_parts"):
		preload("res://addons/roblox_studio/studio_part_placement.gd").record(host, node, label)
	else:
		preload("res://addons/roblox_studio/studio_gui_history.gd").inserted(host, node, label)

func _resolve_insert_parent(selected_parent: Node, roblox_class: String) -> Node:
	var default_service := State.RobloxDataModelClass.default_service_for_class(roblox_class)
	if roblox_class == "MaterialVariant":
		var materials: Node = host.data_model.ensure_service("MaterialService")
		if selected_parent != null and materials.is_ancestor_of(selected_parent) and selected_parent.get_meta("roblox_class", "") == "Folder":
			return selected_parent
		return materials
	if LightingEffects.DEFAULTS.has(roblox_class):
		return host.data_model.ensure_service("Lighting")
	if roblox_class in ["Team", "TextChannel", "TextChatCommand"]:
		return host.data_model.ensure_service(default_service)
	if roblox_class == "UIDragDetector":
		if selected_parent is Control:
			return selected_parent
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Select a GUI object in Explorer"
		return null
	if roblox_class in ["Tool", "HopperBin"]:
		var selected_class := str(selected_parent.get_meta("roblox_class", "")) if selected_parent != null else ""
		if selected_class in ["StarterPack", "Backpack"]:
			return selected_parent
		return host.data_model.ensure_service("StarterPack")
	# A directly parented SurfaceGui uses its BasePart. Keep StarterGui
	# available for the separate Adornee workflow and untargeted insertion.
	if TreeEdit.is_surface_part_parent(host, roblox_class, selected_parent):
		return selected_parent
	if roblox_class in ["ScreenGui", "SurfaceGui", "BillboardGui"]:
		return host.data_model.ensure_service("StarterGui")
	if default_service == "StarterGui":
		if selected_parent is Control:
			return selected_parent
		# StarterGui is a CanvasLayer, not a renderable ScreenGui.
		return host._ensure_starter_screen_gui()
	if selected_parent != null and (selected_parent.get_meta("roblox_class", "") in ["ViewportFrame", "WorldModel"] or State.RobloxInstanceTree.viewport_frame_ancestor(selected_parent) != null):
		return selected_parent
	# The per-row Explorer + button means “insert under this row”. Honor the
	# chosen service (for example Workspace or ServerScriptService) before falling
	# back to the class default used by the global Insert Object action.
	if selected_parent != null and bool(selected_parent.get_meta("is_roblox_service", false)):
		return selected_parent
	if roblox_class in ["Part", "Model", "WedgePart", "CornerWedgePart", "TrussPart", "MeshPart", "Seat", "VehicleSeat", "SpawnLocation"]:
		if selected_parent is Node3D:
			return selected_parent
		return host.placement_parent
	if selected_parent != null and not bool(selected_parent.get_meta("is_roblox_service", false)):
		return selected_parent
	if selected_parent != null and str(selected_parent.get_meta("roblox_class", "")) == default_service:
		return selected_parent
	return host.data_model.ensure_service(default_service)

func _add_part(parent_node: Node) -> void:
	_add_shape_to_node(parent_node, "Part")

func _add_shape_to_node(parent_node: Node, roblox_class: String) -> void:
	if host._is_studio_editing_locked():
		return
	var shape_name := {
		"WedgePart": "Wedge", "CornerWedgePart": "CornerWedge",
		"TrussPart": "Truss", "MeshPart": "Box", "Seat": "Box", "VehicleSeat": "Box",
	}.get(roblox_class, "Box") as String
	# A storage service is a real shape destination despite being a plain
	# Node. Keep the 3D-parent fallback for unrelated tools and assets.
	var target := _resolve_studio_3d_parent(parent_node)
	if is_instance_valid(parent_node) and is_instance_valid(host.data_model) and parent_node.get_parent() == host.data_model:
		var service := str(parent_node.get_meta("roblox_class", ""))
		if service in StoragePreview.SERVICES and host.data_model.get_service(service) == parent_node:
			target = parent_node
	preload("res://addons/roblox_studio/studio_part_placement.gd").create(
		host, shape_name, true, target, roblox_class
	)

func _add_model_container(parent_node: Node) -> void:
	if host._is_studio_editing_locked():
		return
	var model := Node3D.new()
	model.name = "Model_%04d" % (randi() % 10000)
	model.set_meta("roblox_class", "Model")
	_resolve_studio_3d_parent(parent_node).add_child(model)
	model.global_position = host._get_editor_drop_position(10.0)
	host._refresh_explorer()
	host._commit_editor_history("Add Model")

func _add_character_to_node(parent_node: Node) -> void:
	if host._is_studio_editing_locked():
		return
	var target_parent := _resolve_studio_3d_parent(parent_node)
	if not (target_parent is Node3D):
		return
	var character: Node3D = State.RobloxCharacterFactoryClass.create_r6(
		host,
		target_parent as Node3D,
		host._get_editor_drop_position(8.0),
		"R6Character"
	)
	if character == null:
		return
	host._set_editor_selection([character])
	host._refresh_explorer()
	host._show_properties_for_node(character)
	State.RobloxCharacterFactoryClass.record_insert(host, character)

func _add_tool_to_node(parent_node: Node) -> void:
	if host._is_studio_editing_locked() or host.data_model == null:
		return
	var tool: Node3D = host._create_authored_tool(parent_node, {})
	if tool == null:
		return

	host._set_editor_selection([tool])
	host._refresh_explorer()
	host._show_properties_for_node(tool)
	host._commit_editor_history("Add Tool")

func _add_light_to_node(parent_node: Node) -> void:
	if host._is_studio_editing_locked():
		return
	var light := State.RobloxDataModelClass.create_instance("PointLight", "PointLight") as OmniLight3D
	var parent := _resolve_studio_3d_parent(parent_node)
	NewNames.prepare(host, parent, light, "PointLight")
	parent.add_child(light, true)
	# A child light is attached to its Part/Attachment, not the mouse ray.
	if parent == host.placement_parent: light.global_position = host._get_editor_drop_position(10.0)
	else: light.position = Vector3.ZERO
	light.light_energy = 1.0
	light.omni_range = 8.0 * host._get_workspace_stud_scale()
	light.set_meta("roblox_properties", {"Brightness": 1.0, "Range": 8.0, "Enabled": true})
	LightDefaults.apply_to_new(host, light)
	host._refresh_explorer()
	host._set_editor_selection([light])
	_record_insertion(light, "PointLight")

func _add_sound_to_node(parent_node: Node) -> void:
	if host._is_studio_editing_locked():
		return
	if parent_node == null:
		parent_node = host.data_model.ensure_service("SoundService")
	var sound := State.RobloxDataModelClass.create_instance("Sound", "Sound") as AudioStreamPlayer3D
	if sound == null:
		return
	sound.set_meta("SoundId", "")
	sound.set_meta("Volume", 0.5)
	sound.set_meta("PlaybackSpeed", 1.0)
	sound.set_meta("Looped", false)
	sound.set_meta("Playing", false)
	sound.set_meta("roblox_properties", {
		"SoundId": "", "Volume": 0.5, "PlaybackSpeed": 1.0, "Looped": false, "Playing": false,
	})
	# Sounds under a BasePart/Attachment are spatial. Sounds under SoundService
	# remain global; do not silently move them into Workspace.
	NewNames.prepare(host, parent_node, sound, "Sound")
	parent_node.add_child(sound, true)
	if parent_node is Node3D and not bool(parent_node.get_meta("is_roblox_service", false)):
		sound.position = Vector3.ZERO
	host._refresh_explorer()
	host._set_editor_selection([sound])
	host._show_properties_for_node(sound)
	_record_insertion(sound, "Sound")

func _add_spawn_to_node(parent_node: Node) -> void:
	preload("res://addons/roblox_studio/studio_part_placement.gd").create(
		host, "Spawn", true, _resolve_studio_3d_parent(parent_node), "SpawnLocation"
	)

func _resolve_studio_3d_parent(parent_node: Node) -> Node:
	if parent_node is Node3D:
		return parent_node
	if host.placement_parent != null:
		return host.placement_parent
	return host

func _add_script_to_node(parent_node: Node, service_name: String = "", requested_class: String = "") -> void:
	if host._is_studio_editing_locked():
		return
	var script_parent: Node = parent_node
	if service_name != "":
		if host.data_model != null:
			script_parent = host.data_model.ensure_service(service_name)
		if script_parent == null:
			script_parent = Node.new()
			script_parent.name = service_name
			host.add_child(script_parent)

	if script_parent == null:
		script_parent = host.placement_parent

	var script_class := requested_class.strip_edges()
	if script_class.is_empty():
		var parent_class := str(script_parent.get_meta("roblox_class", ""))
		script_class = preload("res://scripts/place_editor/studio/studio_insert_palette.gd").preferred_script(parent_class)
		if script_class.is_empty():
			script_class = "LocalScript" if host._is_gui_script_parent(script_parent) or parent_class in ["PlayerScripts", "StarterGui"] else "Script"
	var new_script := State.RobloxDataModelClass.create_instance(script_class, script_class)
	new_script.add_to_group("bobux_scripts")
	new_script.set_meta("script_type", script_class)
	new_script.set_meta("roblox_class", script_class)
	new_script.set_meta("disabled", false)
	var source := "-- Server Script\r\nlocal object = script.Parent\r\nprint('Script loaded in: ' .. object.Name)\r\n"
	if script_class == "LocalScript":
		source = "-- LocalScript: runs on the player's copy during Play\r\nlocal player = game:GetService('Players').LocalPlayer\r\nprint('LocalScript loaded for ' .. player.Name)\r\n"
	elif script_class == "ModuleScript":
		source = "-- ModuleScript: return values or functions for require()\r\nlocal module = {}\r\n\nreturn module\r\n"
	new_script.set_meta("code", source)
	new_script.set_meta("lua_source", source)

	NewNames.prepare(host, script_parent, new_script, script_class)
	script_parent.add_child(new_script, true)
	host._set_editor_selection([new_script])
	host._refresh_explorer()
	_record_insertion(new_script, script_class)
	host._open_script_in_editor(new_script)
