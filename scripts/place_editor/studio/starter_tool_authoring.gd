extends RefCounted
## Creates a non-scripted starter item without relocating the source geometry.
const History = preload("res://addons/roblox_studio/studio_gui_history.gd")
const Model = preload("res://addons/roblox_studio/roblox_data_model.gd")

static func create(host: Node) -> String:
	if host._is_studio_editing_locked() or host.data_model == null:
		return "Tools can only be created in Edit mode."
	var selection: Array = host.editor_selection.get_nodes()
	if selection.size() != 1 or not selection[0] is Node3D:
		return "Select one Part or Model to create a starter tool."
	var source: Node3D = selection[0]
	if not host.placement_parent.is_ancestor_of(source):
		return "Select a Part or Model in Workspace."
	var parts: Array[MeshInstance3D] = []
	if source is MeshInstance3D and source.is_in_group("studio_parts"):
		parts.append(source)
	elif source.get_meta("roblox_class", "") == "Model":
		for part: Node in source.find_children("*", "MeshInstance3D", true, false):
			if part.is_in_group("studio_parts"):
				parts.append(part)
	if parts.is_empty() or parts.size() > 64:
		return "The selection must contain 1–64 editable Parts."
	var grip := parts[0]
	for part in parts:
		if part.get_meta("block_name", part.get_meta("Name", part.name)) == "Handle":
			grip = part
			break
	for part in parts:
		if not part.global_transform.is_finite():
			return "The selection contains an invalid transform."
	var pivot := Transform3D(grip.global_basis.orthonormalized(), grip.global_position)
	if absf(pivot.basis.determinant()) < 0.5:
		return "The handle needs a valid transform."
	var tool := Model.create_instance("Tool", str(source.get_meta("Name", source.name))) as Node3D
	if tool == null:
		return "Could not create a Tool."
	tool.add_to_group("roblox_tools")
	tool.set_meta("inventory_source", true)
	tool.visible = false
	for part in parts:
		var copy := part.duplicate(0) as MeshInstance3D
		for child in copy.get_children():
			child.free()
		for group in copy.get_groups():
			copy.remove_from_group(group)
		for key in ["roblox_ref", "roblox_parent_ref", "lua_source", "code", "locked"]:
			if copy.has_meta(key):
				copy.remove_meta(key)
		var display_name := "Handle" if part == grip else str(part.get_meta("block_name", part.get_meta("Name", part.name)))
		if part != grip and display_name.nocasecmp_to("Handle") == 0:
			display_name = "Decoration"
		copy.name = display_name.validate_node_name()
		copy.set_meta("Name", display_name)
		copy.set_meta("block_name", display_name)
		var props: Dictionary = copy.get_meta("roblox_properties", {}).duplicate(true)
		if not props.has("Material") and part.has_meta("material_type"):
			props["Material"] = part.get_meta("material_type")
		if copy.get_meta("roblox_class", "") == "Part" and not props.has("Shape"):
			var shapes := {"Sphere": 0, "Box": 1, "Cylinder": 2}
			props["Shape"] = shapes.get(str(part.get_meta("shape_type", "Box")), 1)
		props["Anchored"] = false
		props["CanCollide"] = false
		copy.set_meta("roblox_properties", props)
		copy.set_meta("anchored", false)
		copy.set_meta("can_collide", false)
		copy.top_level = false
		copy.transform = pivot.affine_inverse() * part.global_transform
		tool.add_child(copy, true)
	var pack: Node = host.data_model.ensure_service("StarterPack")
	if pack == null:
		tool.free()
		return "StarterPack is unavailable."
	pack.add_child(tool, true)
	host._set_editor_selection([tool])
	host._refresh_explorer()
	host._show_properties_for_node(tool)
	History.inserted(host, tool, "Create Starter Tool")
	return "Tool created in StarterPack. Set TextureId in Properties, then equip it in Play."
