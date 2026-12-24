extends RefCounted
## Refit an existing Bobux rigid accessory by value. No duplicate(), no
## source paths or player records. The owning character and its welds are
## read-only; they are re-sampled before Apply. One mesh OR plain parts.
const StaticMesh := preload("res://addons/roblox_studio/studio_accessory_mesh.gd")


static func _clean(node: Node, kind: String) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion(): return false
	if node.get_script() != null or node.is_in_group("bobux_scripts") or node.get_meta("roblox_class", "") != kind: return false
	if node is Node3D and (node.top_level or not node.transform.is_finite() or not node.is_visible_in_tree()): return false
	var props: Variant = node.get_meta("roblox_properties", {})
	return props is Dictionary and not props.get("Locked", false) and not node.get_meta("Locked", false) and not node.get_meta("locked", false)


static func slot(item: Node3D, slots: Dictionary, limit: int) -> String:
	if not _clean(item, "Accessory") or item.get_child_count() < 1 or item.get_child_count() > limit: return ""
	var rig := item.get_parent()
	if not rig.is_in_group("studio_character_models") or not item.has_node("Handle"): return ""
	var props: Dictionary = item.get_meta("roblox_properties", {})
	for key in slots:
		var pin: String = slots[key][0]
		# The original stock hat predates AccessoryType.
		if props.get("AttachmentPoint") == pin and props.get("AccessoryType", 1) == slots[key][1] \
				and item.has_node(NodePath("Handle/" + pin)) and item.has_node("Handle/AccessoryWeld"):
			return key
	return ""


static func _plain(part: MeshInstance3D, pin: Node, weld: Node) -> Dictionary:
	if not _clean(part, "Part") or part.get_meta("material_type", "") != "Plastic" \
			or part.get_child_count() > (4 if pin != null else 3): return {}
	for body in part.get_children():
		if body == pin or body == weld: continue
		if not body is StaticBody3D or body.get_script() != null or body.is_queued_for_deletion() \
				or body.name not in [&"CollisionBody", &"SelectionBody"] or body.get_child_count() > 1: return {}
		for helper in body.get_children():
			if not helper is CollisionShape3D or helper.get_script() != null or helper.get_child_count() > 0: return {}
	var mesh := part.mesh
	if mesh == null or mesh.get_script() != null: return {}
	var shape: Variant = part.get_meta("shape_type", "")
	match shape:
		"Box":
			if not mesh is BoxMesh or mesh.size != Vector3.ONE: return {}
		"Sphere":
			if not mesh is SphereMesh or mesh.radius != .5 or mesh.height != 1.0 or mesh.is_hemisphere: return {}
		"Cylinder":
			if not mesh is CylinderMesh or mesh.top_radius != .5 or mesh.bottom_radius != .5 or mesh.height != 1.0 \
					or not mesh.cap_top or not mesh.cap_bottom: return {}
		_: return {}
	var mat := part.get_active_material(0) as StandardMaterial3D
	if mat == null or mat.get_script() != null or mat.next_pass != null or mat.albedo_texture != null \
			or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a != 1.0 \
			or not StaticMesh._color(mat.albedo_color): return {}
	return {"shape": shape, "color": mat.albedo_color}


# Compare joint frames by value. Retaining the mutable property dictionary
# would let an in-place C0/C1 edit also change the supposed frozen plan.
static func _frame(raw: Variant) -> Array:
	if raw is Transform3D and raw.is_finite(): return [raw]
	if not raw is Dictionary or raw.get("__bobux_attribute_type") != "CFrame": return []
	var data: Variant = raw.get("value")
	if not data is Array or data.size() != 12: return []
	for value in data:
		if not (value is float or value is int) or not is_finite(value): return []
	return data.duplicate()


static func capture(host: Node, item: Node3D, state: Dictionary, pin_name: String) -> Dictionary:
	var rig := item.get_parent() as Node3D
	var carrier := rig.get_node_or_null(NodePath(state.limb)) as MeshInstance3D
	if carrier == null: return {}
	var mount := carrier.get_node_or_null(NodePath(pin_name)) as Node3D
	var handle := item.get_node_or_null("Handle") as MeshInstance3D
	if handle == null or mount == null: return {}
	var pin := handle.get_node_or_null(NodePath(pin_name)) as Node3D
	if not _clean(pin, "Attachment") or pin.get_child_count() != 0 \
			or pin.global_position.distance_to(mount.global_position) > .0005: return {}
	var local := _frame(pin.get_meta("roblox_properties", {}).get("CFrame"))
	if local.is_empty(): return {}
	var origin: Transform3D = (rig.global_transform * state.frame).affine_inverse()
	var parts := item.get_children()
	parts.erase(handle)
	parts.push_front(handle)
	var values: Array[Dictionary] = []
	var identity := []
	for child in parts:
		var part := child as MeshInstance3D
		if not is_instance_valid(part) or not part.is_in_group("studio_parts") or part.material_overlay != null \
				or part.skin != null or part.transparency != 0.0 or part.get_meta("transparency", 0.0) != 0 \
				or part.get_meta("can_collide", true): return {}
		var weld := part.get_node_or_null("AccessoryWeld" if part == handle else "Weld")
		var first := carrier if part == handle else handle
		if not _clean(weld, "Weld") or weld.get_child_count() > 0: return {}
		var props: Dictionary = weld.get_meta("roblox_properties", {})
		var ref: Variant = part.get_meta("roblox_ref", "")
		if not ref is String or ref.is_empty() or props.get("Part0") != first.get_meta("roblox_ref", "") \
				or props.get("Part1") != ref or props.get("Enabled", true) != true: return {}
		var c0 := _frame(props.get("C0"))
		var c1 := _frame(props.get("C1"))
		if c0.is_empty() or c1.is_empty(): return {}
		var pose: Transform3D = (origin * part.global_transform).scaled(Vector3.ONE / state.factor)
		var piece: Dictionary
		if _clean(part, "MeshPart"):
			if parts.size() != 1: return {}
			var data := StaticMesh.capture(host, part, pin_name)
			if data.is_empty(): return {}
			piece = data.pieces[0]
			var box: AABB = data.unscaled
			# Mesh capture normalizes the vertex cloud. Undo that change
			# in our mount-relative transform, not in the original mesh.
			pose *= Transform3D(Basis.from_scale(box.size), box.get_center())
		else:
			piece = _plain(part, pin if part == handle else null, weld)
			if piece.is_empty(): return {}
		piece.pose = pose
		values.append(piece)
		identity.append([part.get_instance_id(), part.name, ref, part.global_transform, part.mesh.get_instance_id(),
				part.get_active_material(0).get_instance_id(), weld.get_instance_id(), c0, c1, props.get("Part0"), props.get("Part1")])
	return {"id": item.get_instance_id(), "owner": state, "name": str(item.name), "pose": item.global_transform,
			"workspace": host.placement_parent.get_instance_id(), "data": host.data_model.get_instance_id(),
			"pin": [pin.get_instance_id(), pin.global_transform, local], "ids": identity, "pieces": values, "shrink": 1.0}