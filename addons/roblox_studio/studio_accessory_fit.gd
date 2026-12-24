extends RefCounted
## Rigid accessories for local R6 and R15 rigs. Snapshot values and IDs, never a cloned scene,
## script, material or user resource. The only scene edit is explicit Apply.
const Anchor := preload("res://addons/roblox_studio/studio_accessory_anchor.gd")
const Factory := preload("res://addons/roblox_studio/roblox_character_factory.gd")
const StaticMesh := preload("res://addons/roblox_studio/studio_accessory_mesh.gd")
const Refit := preload("res://addons/roblox_studio/studio_accessory_refit.gd")
# Classic envelope in local studs around the pin (Godot front = +Z).
# https://create.roblox.com/docs/avatar/rigid-accessories/specifications
const SLOTS := {
	"Hat": ["HatAttachment", 1, AABB(Vector3(-1.5, -2, -1.5), Vector3(3, 4, 3))],
	"Hair": ["HairAttachment", 2, AABB(Vector3(-1.5, -3, -2), Vector3(3, 5, 3.5))],
	"Face": ["FaceFrontAttachment", 3, AABB(Vector3(-1.5, -1, -1), Vector3(3, 2, 2))],
	"Neck": ["NeckAttachment", 4, AABB(Vector3(-1.5, -1.5, -1), Vector3(3, 3, 2))],
	"Front": ["BodyFrontAttachment", 6, AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))],
	"Back": ["BodyBackAttachment", 7, AABB(Vector3(-5, -3.5, -3), Vector3(10, 7, 4.5))],
	"WaistFront": ["WaistFrontAttachment", 8, AABB(Vector3(-2, -2, -3.5), Vector3(4, 3.5, 7))],
	"WaistBack": ["WaistBackAttachment", 8, AABB(Vector3(-2, -2, -3.5), Vector3(4, 3.5, 7))],
}
const MAX_PARTS := 32
const MAX_TARGETS := 128
const MIRROR := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)


static func _ready_for_edit(host: Node) -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() \
			and not host._is_studio_editing_locked(false) and not host.is_restoring_history \
			and not host.is_gizmo_dragging and not host.is_dragging_block and not host.explorer_selection_pending \
			and is_instance_valid(host.data_model) and is_instance_valid(host.placement_parent) \
			and not host.placement_parent.is_queued_for_deletion() and host.is_ancestor_of(host.placement_parent)


static func _rigid(t: Transform3D) -> bool:
	if not t.is_finite() or t.basis.determinant() <= 0.0: return false
	var axes := t.basis.get_scale()
	return axes[axes.min_axis_index()] >= .001 and axes[axes.max_axis_index()] <= 2048.0 \
			and t.basis.orthonormalized().scaled_local(axes).is_equal_approx(t.basis)


static func _editable(node: Node, kind: String) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion(): return false
	if node.get_script() != null or node.get_meta("roblox_class", "") not in [kind] or node.is_in_group("bobux_scripts"): return false
	var props: Variant = node.get_meta("roblox_properties", {})
	return props is Dictionary and not props.get("Locked", false) and not node.get_meta("locked", false) and not node.get_meta("Locked", false)


static func candidate(host: Node, model: Node3D) -> bool:
	if not _ready_for_edit(host) or not is_instance_valid(model): return false
	if _editable(model, "Accessory"):
		var owner := model.get_parent() as Node3D
		return _editable(owner, "Model") and owner.get_parent() == host.placement_parent \
				and not Refit.slot(model, SLOTS, MAX_PARTS).is_empty() and _rigid(model.global_transform)
	if model is MeshInstance3D and _editable(model, "MeshPart"):
		var parent := model.get_parent()
		var depth := 0
		while parent != host.placement_parent:
			if depth >= 12 or not parent is Node3D or parent.get_script() != null or parent.is_queued_for_deletion() \
					or parent.is_in_group("studio_character_models") or parent.get_meta("locked", false) \
					or parent.get_meta("Locked", false) or parent.get_meta("roblox_class", "") not in ["", "Model", "Folder"]:
				return false
			var properties: Variant = parent.get_meta("roblox_properties", {})
			if not properties is Dictionary or properties.get("Locked", false): return false
			parent = parent.get_parent()
			depth += 1
		return _rigid(model.global_transform) and StaticMesh.candidate(model)
	if model.get_parent() != host.placement_parent: return false
	if model is MeshInstance3D:
		return _editable(model, "Part") and model.is_visible_in_tree() and not model.top_level \
				and model.get_meta("shape_type", "") in ["Box", "Sphere", "Cylinder"] \
				and model.get_meta("material_type", "") == "Plastic" and _rigid(model.global_transform)
	if not _editable(model, "Model"): return false
	if model.get_child_count() < 1 or model.get_child_count() > MAX_PARTS or model.is_in_group("studio_character_models"): return false
	if model.top_level or model.has_meta("ModelScale") or not model.is_visible_in_tree() or not _rigid(model.global_transform): return false
	# A Studio group has neutral scale. A stud-space wrapper carries one
	# workspace unit. Reject arbitrary scaled ancestors; do not guess a unit.
	var scale := model.global_basis.get_scale()
	return scale.is_equal_approx(Vector3.ONE) or scale.is_equal_approx(Vector3.ONE * host._get_workspace_stud_scale())


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func source(host: Node) -> Dictionary:
	if not _ready_for_edit(host): return {}
	var nodes: Array = host.editor_selection.get_nodes()
	var model := nodes[0] as Node3D if nodes.size() == 1 else null
	if not candidate(host, model): return {}
	if model.get_meta("roblox_class", "") == "Accessory":
		var slot := Refit.slot(model, SLOTS, MAX_PARTS)
		var state := target(host, model.get_parent() as Node3D, slot)
		if state.is_empty(): return {}
		var copy := Refit.capture(host, model, state, SLOTS[slot][0])
		if copy.is_empty(): return {}
		var origin := adjusted(copy, slot, Vector3.ZERO, Vector3.ZERO, 1.0)
		if origin.is_empty(): return {}
		copy["bounds"] = origin.bounds
		return copy
	if model is MeshInstance3D and model.get_meta("roblox_class", "") == "MeshPart":
		var frozen := StaticMesh.capture(host, model)
		if frozen.is_empty() or not _rigid(frozen.pieces[0].pose): return {}
		return frozen
	var ids := []
	var members: Array = [model] if model is MeshInstance3D else model.get_children()
	for child in members:
		var part := child as MeshInstance3D
		if not _editable(part, "Part") or part.top_level or part.get_child_count() > 2: return {}
		for child_body in part.get_children():
			if not child_body is StaticBody3D or child_body.get_child_count() > 1: return {}
		if not (part.mesh is BoxMesh or part.mesh is SphereMesh or part.mesh is CylinderMesh) or part.mesh.get_script() != null: return {}
		var mat := part.get_active_material(0) as StandardMaterial3D
		if mat == null or mat.get_script() != null or mat.next_pass != null: return {}
		ids.append([part.name, part.mesh.get_instance_id(), mat.get_instance_id(), mat.albedo_color])
	# Resolve after autoload startup. This calls only the local, read-only
	# primitive converter (never its draft storage or an imported scene).
	var selection = load("res://scripts/creation_hub/creator_selection.gd")
	if selection == null or not selection.can_instantiate(): return {}
	var record: Dictionary = selection.capture(host)
	if not record.has("parts") or record.parts.size() != members.size(): return {}
	var drafts = load("res://scripts/creation_hub/creator_drafts.gd")
	var guides = load("res://scripts/creation_hub/accessory_fit_tools.gd")
	if drafts == null or guides == null or not drafts.can_instantiate() or not guides.can_instantiate(): return {}
	var unit: float = host._get_workspace_stud_scale()
	var pieces: Array[Dictionary] = []
	var bounds := AABB()
	for row: Dictionary in record.parts:
		if row.kind not in ["Block", "Sphere", "Cylinder"]: return {}
		var shape: String = "Box" if row.kind == "Block" else row.kind
		var dims: Vector3 = _vec(row.scale) * drafts.primitive_size(row.kind) / unit
		var pose := Transform3D(Basis.from_euler(_vec(row.rotation_degrees) * (PI / 180.0)).scaled_local(dims), _vec(row.position) / unit)
		if not _rigid(pose): return {}
		var mesh: Mesh = host._create_mesh_for_shape(shape)
		var box: AABB = pose * mesh.get_aabb() if shape == "Box" else guides.rounded_bounds(mesh, pose)
		if not box.is_finite() or not box.has_volume(): return {}
		bounds = box if pieces.is_empty() else bounds.merge(box)
		pieces.append({"shape": shape, "pose": pose, "color": drafts.primitive_color(row)})
	# Same slot clearance as Develop. Never enlarge a small authored model.
	if not bounds.is_finite() or not bounds.has_volume(): return {}
	var span := bounds.size
	var shrink := minf(1.0, minf(2.88 / maxf(span.x, span.z), 1.90 / span.y))
	var center := bounds.get_center()
	center.y = bounds.position.y
	for piece in pieces:
		var pose: Transform3D = piece.pose
		pose.origin = (pose.origin - center) * shrink + Vector3.UP * .026
		pose.basis = pose.basis.scaled_local(Vector3.ONE * shrink)
		if not _rigid(pose): return {}
		piece.pose = pose
	return {"id": model.get_instance_id(), "workspace": host.placement_parent.get_instance_id(),
		"data": host.data_model.get_instance_id(), "unit": unit, "pose": model.global_transform,
		"record": record, "ids": ids, "pieces": pieces, "shrink": shrink, "span": span * shrink}


static func target(host: Node, rig: Node3D, slot := "Hat") -> Dictionary:
	if not _ready_for_edit(host) or not _editable(rig, "Model") or rig.get_parent() != host.placement_parent: return {}
	var kind: Variant = rig.get_meta("roblox_properties", {}).get("BobuxRig")
	if not SLOTS.has(slot) or not rig.is_in_group("studio_character_models") or kind not in ["R6", "R15"]: return {}
	if rig.top_level or not rig.is_visible_in_tree() or not _rigid(rig.global_transform): return {}
	if not rig.global_basis.get_scale().is_equal_approx(Vector3.ONE * host._get_workspace_stud_scale()): return {}
	var humanoid := rig.get_node_or_null("Humanoid")
	if not _editable(humanoid, "Humanoid") or humanoid.get_meta("roblox_properties", {}).get("RigType") != kind: return {}
	var required := ["HumanoidRootPart"]
	for joint in Factory.Layout.joints(rig): required.append(joint[2])
	for key in required:
		var limb := rig.get_node_or_null(key) as MeshInstance3D
		if not _editable(limb, "Part") or not limb.is_in_group("studio_parts"): return {}
	var label := Anchor.part_name(kind, SLOTS[slot][0])
	if label.is_empty(): return {}
	var carrier := rig.get_node_or_null(NodePath(label)) as MeshInstance3D
	if not _editable(carrier, "Part") or carrier.top_level or not carrier.is_visible_in_tree() or not carrier.is_in_group("studio_parts"): return {}
	if not (carrier.mesh is BoxMesh or carrier.mesh is ArrayMesh) or carrier.mesh.get_script() != null or not _rigid(carrier.transform): return {}
	var ref: Variant = carrier.get_meta("roblox_ref", "")
	if not ref is String or ref.strip_edges().is_empty(): return {}
	var mount := carrier.get_node_or_null(NodePath(SLOTS[slot][0])) as Node3D
	if not _editable(mount, "Attachment") or mount.top_level or not _rigid(mount.transform): return {}
	if not _rigid(mount.global_transform): return {}
	var factor := Factory.RigScale.factor(host, rig)
	# The general model reader tolerates malformed values by returning 1.
	# Fitting must distinguish an omitted scale from a broken declaration.
	var props: Dictionary = rig.get_meta("roblox_properties", {})
	var scales := [factor]
	if rig.has_meta("ModelScale"): scales.append(rig.get_meta("ModelScale"))
	for key in ["Scale", "ScaleFactor"]:
		if props.has(key): scales.append(props[key])
	for raw in scales:
		if not (raw is int or raw is float) or not is_finite(raw): return {}
		if raw < Factory.RigScale.MIN_FACTOR or raw > Factory.RigScale.MAX_FACTOR: return {}
		if not is_equal_approx(float(raw), factor): return {}
	var box := carrier.mesh.get_aabb()
	if not box.is_finite() or not box.has_volume(): return {}
	var rotation := rig.global_basis.orthonormalized().inverse() * mount.global_basis.orthonormalized()
	var frame := Transform3D(rotation, rig.to_local(mount.global_position))
	# Never borrow user meshes for preview. Only the exact local generated
	# head is eligible for our own rounded guide; other rigs show a box.
	var guide := frame.affine_inverse() * carrier.transform * Transform3D(Basis.from_scale(box.size), box.get_center())
	guide = guide.scaled(Vector3.ONE / factor)
	if not _rigid(guide) or guide.origin.length() > 3 or guide.basis.get_scale().length() > 5: return {}
	var rounded: bool = carrier.mesh is ArrayMesh and carrier.get_meta("character_part", false) == true \
			and carrier.mesh == Factory.Geometry.parts().get("Head", {}).get("mesh")
	return {"id": rig.get_instance_id(), "name": str(rig.name), "pose": rig.global_transform,
		"kind": kind, "slot": slot, "rounded": rounded,
		"humanoid": humanoid.get_instance_id(), "limb": label, "carrier": carrier.get_instance_id(), "carrier_pose": carrier.transform,
		"carrier_ref": ref, "mount": mount.get_instance_id(), "mount_pose": mount.transform,
		"frame": frame, "factor": factor, "guide": guide}


static func choices(host: Node) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if not _ready_for_edit(host): return list
	for node in host.get_tree().get_nodes_in_group("studio_character_models"):
		var state := target(host, node as Node3D)
		if not state.is_empty(): list.append(state)
		if list.size() == MAX_TARGETS: break
	return list


static func matching_rig(host: Node, state: Dictionary) -> Node3D:
	if state.is_empty() or not is_instance_id_valid(state.id): return null
	var rig := instance_from_id(state.id) as Node3D
	return rig if target(host, rig, state.slot) == state else null


# All edits are relative to the attachment in Roblox coordinates. Compute
# from the frozen source each time; changing slots/Reset never accumulates drift.
static func adjusted(plan: Dictionary, slot: String, offset: Vector3, angle: Vector3, factor: float) -> Dictionary:
	if not SLOTS.has(slot) or not is_finite(factor) or factor < .1 or factor > 2.0: return {}
	if not offset.is_finite() or not angle.is_finite(): return {}
	if not offset.clamp(Vector3.ONE * -3.0, Vector3.ONE * 3.0).is_equal_approx(offset) \
			or not angle.clamp(Vector3.ONE * -180, Vector3.ONE * 180).is_equal_approx(angle): return {}
	var bias := Vector3.ZERO
	if plan.has("owner"):
		# A refitted item starts at its previous authored offset, not a
		# second auto-fit. Only a change of mount requests recentering.
		if slot != plan.owner.slot:
			var box: AABB = plan.bounds
			bias = -box.get_center()
			if slot == "Hat": bias.y = .026 - box.position.y
			if slot in ["Face", "Front", "WaistFront"]: bias.z = .01 - box.position.z
			if slot in ["Back", "WaistBack"]: bias.z = -.01 - box.end.z
	elif slot != "Hat":
		bias.y = -.026 - plan.span.y * .5
		if slot in ["Face", "Front", "WaistFront"]: bias.z = .01 + plan.span.z * .5
		if slot in ["Back", "WaistBack"]: bias.z = -.01 - plan.span.z * .5
	var basis := (MIRROR * Basis.from_euler(angle * (PI / 180.0)) * MIRROR).scaled_local(Vector3.ONE * factor)
	var local := Transform3D(basis, MIRROR * offset + basis * bias)
	var poses: Array[Transform3D] = []
	var bounds := AABB()
	for piece: Dictionary in plan.pieces:
		var pose: Transform3D = local * piece.pose
		if not _rigid(pose): return {}
		# Studio primitives are unit diameter/height. For round shapes
		# project each axis analytically, not the tessellated bounding box.
		var extents := Vector3.ZERO
		for axis in 3:
			var radial := Vector2(pose.basis.x[axis], pose.basis.z[axis]).abs()
			var height := absf(pose.basis.y[axis])
			match piece.shape:
				"Box", "MeshPart": extents[axis] = radial.x + radial.y + height
				"Sphere": extents[axis] = Vector2(radial.length(), height).length()
				"Cylinder": extents[axis] = radial.length() + height
				_: return {}
		var box := AABB(pose.origin - extents * .5, extents)
		bounds = box if poses.is_empty() else bounds.merge(box)
		poses.append(pose)
	var limit: AABB = SLOTS[slot][2]
	return {"poses": poses, "fits": limit.grow(.00001).encloses(bounds), "bounds": bounds, "limit": limit}


static func commit(host: Node, plan: Dictionary, state: Dictionary, offset := Vector3.ZERO, angle := Vector3.ZERO, factor := 1.0) -> bool:
	# Recompute the entire plan, including source identity and each absolute
	# transform. Never trust a previous selection or use a similarly named rig.
	var current := source(host)
	if current.is_empty() or current != plan: return false
	var rig := matching_rig(host, state)
	if rig == null or current.get("owner", {}).get("id") == state.id: return false
	var fit := adjusted(current, state.slot, offset, angle, factor)
	if not fit.get("fits", false): return false
	for pose: Transform3D in fit.poses:
		if not _rigid(pose.scaled(Vector3.ONE * state.factor)): return false
	var asset := {}
	if current.pieces[0].shape == "MeshPart":
		asset = StaticMesh.bundle(host, current.pieces[0])
		if asset.is_empty(): return false
	var accessory := _attach_copy(host, rig, state, current.pieces, fit.poses, asset)
	host._refresh_explorer()
	host._set_editor_selection([accessory])
	Factory._record(host, [accessory], "Fit rigid accessory")
	Factory._status(host, "Fitted a copy to %s. The source is unchanged." % state.name)
	return true


# Both explicit fitting and new outfit insertion use the same validated
# piece transforms. The caller owns selection and the single history entry.
static func _attach_copy(host: Node, rig: Node3D, state: Dictionary, pieces: Array, poses: Array, asset: Dictionary = {}) -> Node3D:
	var carrier := rig.get_node(NodePath(state.get("limb", "Head"))) as MeshInstance3D
	var pin_name: String = SLOTS[state.slot][0]
	var mount := carrier.get_node(NodePath(pin_name)) as Node3D
	var accessory := Factory._child(rig, "Accessory", "Accessory", {
		"AttachmentPoint": pin_name, "AccessoryType": SLOTS[state.slot][1]}) as Node3D
	accessory.set_meta("Name", str(accessory.name))
	accessory.transform = state.frame
	var handle: MeshInstance3D
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var pose: Transform3D = poses[i].scaled(Vector3.ONE * state.factor)
		var label := "Handle" if i == 0 else "Piece%d" % (i + 1)
		var shape: String = piece.shape if asset.is_empty() else "Box"
		var part := Factory._part(host, accessory, label, pose.origin, pose.basis.get_scale(), piece.color, false, 0.0, shape)
		part.transform = pose
		if not asset.is_empty(): StaticMesh.install(host, part, asset)
		if i == 0:
			handle = part
			# Stored CFrame is in unscaled studs; the editor node lives under
			# the nonuniformly scaled Handle. Align both to the same mount.
			var local := pose.orthonormalized().affine_inverse()
			var frame := Transform3D(MIRROR * local.basis * MIRROR, MIRROR * local.origin)
			var pin := Factory._child(handle, "Attachment", pin_name, {"CFrame": Factory.Codec.encode(frame)}) as Node3D
			pin.transform = handle.global_transform.affine_inverse() * mount.global_transform
			Factory._joint_data(host, Factory._child(handle, "Weld", "AccessoryWeld"), carrier, handle, accessory.global_position)
		else:
			Factory._joint_data(host, Factory._child(part, "Weld", "Weld"), handle, part, part.global_position)
	return accessory