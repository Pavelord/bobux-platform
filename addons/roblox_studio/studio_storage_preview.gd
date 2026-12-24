extends RefCounted
## Editor-only handling for authored Parts outside Workspace. A storage service
## is a plain Node: Godot still renders its children in the editor's World3D.
## Never write temporary display/physics state into the Roblox property bag.
const Geometry := preload("res://addons/roblox_studio/studio_part_geometry.gd")
const SERVICES := ["ServerStorage", "ReplicatedStorage"]
const VISIBILITY := &"_studio_storage_local_visible"
const PHYSICS := &"_studio_storage_body_modes"


static func in_storage(node: Node) -> bool:
	while node != null:
		if node.get_meta("is_roblox_service", false):
			return node.get_meta("roblox_class", "") in SERVICES
		node = node.get_parent()
	return false


static func world_geometry(host: Node) -> Array[Node3D]:
	# A selected stored Part remains editable via Explorer and Properties.
	# Only the viewport projection (outline, gizmo, drag pivot) excludes it.
	var blocks := preload("res://addons/roblox_studio/studio_viewport_selection.gd").geometry(host)
	for index in range(blocks.size() - 1, -1, -1):
		if in_storage(blocks[index]):
			blocks.remove_at(index)
	return blocks


static func moved(host: Node, node: Node, previous_parent: Node) -> void:
	var stored := in_storage(node)
	if stored == in_storage(previous_parent):
		return
	var workspace: bool = not stored and is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(node)
	_sync_branch(host, node, stored, workspace, false)


static func pasted_part(host: Node, part: MeshInstance3D) -> void:
	# The clipboard owns a detached snapshot. Its former parent may have
	# moved or disappeared since Copy. Inspect only the inserted clone.
	var stored := in_storage(part)
	if not stored and not part.has_meta(VISIBILITY):
		return
	var workspace: bool = not stored and is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(part)
	if stored or workspace:
		_sync_part(host, part, stored, workspace, false)


static func restore(host: Node) -> void:
	if not is_instance_valid(host.data_model):
		return
	for service in SERVICES:
		var container: Node = host.data_model.get_service(service)
		if is_instance_valid(container):
			_sync_branch(host, container, true, false, true)


static func _sync_branch(host: Node, node: Node, stored: bool, workspace: bool, hydrate: bool) -> void:
	if node is MeshInstance3D:
		_sync_part(host, node, stored, workspace, hydrate)
	for part in node.find_children("*", "MeshInstance3D", true, false):
		_sync_part(host, part as MeshInstance3D, stored, workspace, hydrate)


static func _sync_part(host: Node, part: MeshInstance3D, stored: bool, workspace: bool, hydrate: bool) -> void:
	# RBXL template geometry is owned by the lazy importer. Never materialize
	# imported libraries or replace their mesh, appearance or physics adapters.
	if not part.is_in_group("studio_parts") or part.is_queued_for_deletion() or part.get_meta("bobux_deferred_geometry", false):
		return
	if stored:
		if hydrate:
			_restore_primitive(host, part)
		if not part.has_meta(VISIBILITY):
			# Snapshot the LOCAL bit, not visibility inherited from a Model.
			part.set_meta(VISIBILITY, part.visible)
		part.visible = false
		suspend_helpers(part)
	elif part.has_meta(VISIBILITY):
		part.visible = bool(part.get_meta(VISIBILITY))
		part.remove_meta(VISIBILITY)
		for body in part.get_children():
			if body is CollisionObject3D and body.has_meta(PHYSICS):
				var modes: Vector2i = body.get_meta(PHYSICS)
				body.remove_meta(PHYSICS)
				body.process_mode = modes.x
				body.disable_mode = modes.y
		# Stored Parts load as instances, not Workspace block records, so
		# they have no editor selection or collision helper on first return.
		if workspace and part.mesh != null and not part.has_node("CollisionBody"):
			host._update_block_collision(part)


static func suspend_helpers(part: MeshInstance3D) -> void:
	if not part.has_meta(VISIBILITY):
		return
	for body in part.get_children():
		if body is CollisionObject3D and body.name in [&"CollisionBody", &"SelectionBody", &"WaterVolume"] and not body.has_meta(PHYSICS):
			# Do not overwrite layer bits, collision masks, CanCollide or shape
			# ownership: property edits must survive a round trip through storage.
			body.set_meta(PHYSICS, Vector2i(body.process_mode, body.disable_mode))
			body.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
			body.process_mode = Node.PROCESS_MODE_DISABLED


static func _restore_primitive(host: Node, part: MeshInstance3D) -> void:
	var props: Dictionary = part.get_meta("roblox_properties", {})
	if not props.has("BobuxSize") or props.has("BobuxMeshResource") or part.get_meta("roblox_mesh_applied", false) or part.has_meta("roblox_special_mesh"):
		return
	var kind: String = part.get_meta("roblox_class", "")
	if kind == "WedgePart" or kind == "CornerWedgePart":
		# The service constructor already builds these two meshes.
		part.set_meta("shape_type", kind.trim_suffix("Part"))
		return
	if kind != "Part" or not part.mesh is BoxMesh:
		return
	var shape: String
	match str(props.get("Shape", props.get("shape", ""))).trim_prefix("Enum.PartType."):
		"0", "0.0", "Ball": shape = "Sphere"
		"2", "2.0", "Cylinder": shape = "Cylinder"
		"3", "3.0", "Wedge": shape = "Wedge"
		"4", "4.0", "CornerWedge": shape = "CornerWedge"
		_: return
	if shape != "Cylinder":
		var material := part.get_active_material(0)
		part.mesh = host._create_mesh_for_shape(shape)
		if material != null:
			part.set_surface_override_material(0, material)
	part.set_meta("shape_type", shape)
	Geometry.set_shape(part, shape)
