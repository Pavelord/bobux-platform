extends RefCounted
## Check only the local, generated Model. Never ask the runtime to bind
## instances, restore missing joints, run scripts, or resolve user file paths.
const Rig := preload("res://addons/roblox_studio/roblox_character_factory.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Mirror := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
const MAX_PATCHES := 180
const MAX_PIECES := 64
const MAX_VERTICES := 160000


static func _fail(message: String) -> Dictionary:
	return {"error": message}


static func _part(model: Node3D, label: String) -> MeshInstance3D:
	var part := model.get_node_or_null(NodePath(label)) as MeshInstance3D
	if part == null or part.is_queued_for_deletion() or part.top_level or part.get_script() != null or part.mesh == null \
			or not part.transform.is_finite() or part.mesh.get_surface_count() != 1 \
			or part.scale[part.scale.min_axis_index()] < .001 or part.scale[part.scale.max_axis_index()] > 256.0 \
			or part.position.length() > 1024.0 or str(part.get_meta("roblox_ref", "")).is_empty(): return null
	return part


static func _frame(value: Variant) -> Variant:
	if value is Dictionary:
		if not Rig.Codec.valid_record(value) or Rig.Codec.kind(value) != "CFrame": return null
		value = Rig.Codec.decode(value)
	if not value is Transform3D or not value.is_finite() or value.origin.length() > 1024.0: return null
	var basis: Basis = value.basis
	if absf(basis.determinant() - 1.0) > .002 or not (basis.transposed() * basis).is_equal_approx(Basis.IDENTITY): return null
	return value


static func _live_motor(joint: Node, label: String, source: Node, target: Node) -> Dictionary:
	if joint == null or joint.get_meta("roblox_class", "") != "Motor6D" or joint.is_queued_for_deletion():
		return _fail("Missing Motor6D: %s. Close and use Adapt on the model." % label)
	var props: Variant = joint.get_meta("roblox_properties", {})
	if not props is Dictionary or not joint.get_meta("Enabled", props.get("Enabled", true)):
		return _fail("Disabled joint: %s." % label)
	for side in 2:
		var key := "Part%d" % side
		var actual: Variant = joint.get_meta(key, props.get(key, ""))
		var part := source if side == 0 else target
		if actual is Node: actual = actual.get_meta("roblox_ref", "")
		if str(actual) != str(part.get_meta("roblox_ref")):
			return _fail("%s must connect %s to %s." % [label, source.name, target.name])
	var c0: Variant = _frame(joint.get_meta("C0", props.get("C0")))
	var c1: Variant = _frame(joint.get_meta("C1", props.get("C1")))
	if c0 == null or c1 == null: return _fail("Invalid joint frame: %s." % label)
	return {"from": str(source.name), "to": str(target.name), "size": target.scale, "c0": c0, "c1": c1.affine_inverse()}


static func capture(model: Node3D) -> Dictionary:
	if not is_instance_valid(model) or not model.is_inside_tree() or model.is_queued_for_deletion() \
			or not model.is_in_group("studio_character_models") or not Rig.RigScale.owns(model) \
			or model.get_script() != null or not model.global_transform.is_finite() or absf(model.global_basis.determinant()) < .0000001:
		return _fail("Select a generated Bobux character in this place.")
	var core := _part(model, "HumanoidRootPart")
	if core == null: return _fail("Missing or invalid HumanoidRootPart.")
	var humanoid := model.get_node_or_null("Humanoid")
	if humanoid == null or humanoid.get_meta("roblox_class", "") != "Humanoid": return _fail("Missing Humanoid. Close and use Adapt on the model.")
	var animator := humanoid.get_node_or_null("Animator")
	if animator == null or animator.get_meta("roblox_class", "") != "Animator": return _fail("Missing Animator. Close and use Adapt on the model.")
	var links: Array[Dictionary] = []
	var body := {}
	var refs := {str(core.get_meta("roblox_ref")): core}
	var largest := 0.0
	for spec in Rig.Layout.joints(model):
		var first := _part(model, spec[1])
		var second := _part(model, spec[2])
		if first == null or second == null or not second.is_visible_in_tree(): return _fail("Missing, hidden or invalid part: %s." % spec[2])
		var ref := str(second.get_meta("roblox_ref"))
		if refs.has(ref): return _fail("Duplicate body reference: %s." % spec[2])
		refs[ref] = second
		body[spec[2]] = second
		var joint := model.get_node_or_null(NodePath(Rig.Layout.motor_path(spec)))
		var link := _live_motor(joint, spec[0], first, second)
		if link.has("error"): return link
		var expected: Transform3D = link.c0 * link.c1
		var local := first.transform.orthonormalized().affine_inverse() * second.transform.orthonormalized()
		var error := local.origin.distance_to(Mirror * expected.origin)
		largest = maxf(largest, error)
		if error > .03 * maxf(1.0, second.scale.y): return _fail("Check %s: rest offset differs by %.3f studs." % [spec[0], error])
		links.append(link)
	return {"body": body, "links": links, "largest": largest}


static func populate(view: Node, model: Node3D, result: Dictionary, container: Node3D = null) -> Dictionary:
	# Setup owns its viewport. Accessory fitting supplies an isolated child
	# of its existing preview so only the mannequin is placed at the pin.
	if container == null:
		view.build_stage()
		container = view._stage
	view._links = result.links
	var clothes := []
	var sources := {}
	var extras := []
	var missed := 0
	var budget := MAX_VERTICES
	var patch_count := 0
	for label in result.body:
		var part: MeshInstance3D = result.body[label]
		var copy: MeshInstance3D = view._mesh_copy(part, container)
		copy.transform = part.transform
		view._meshes[label] = copy
		for child in part.get_children():
			if child.get_script() != Face: continue
			var image := (child as Face).face_renderer()
			if image == null or image.mesh == null or not image.is_visible_in_tree() or patch_count >= MAX_PATCHES:
				missed += 1
				continue
			patch_count += 1
			var overlay: MeshInstance3D = view._mesh_copy(image, copy)
			overlay.transform = child.transform * image.transform
			if label != "Head":
				clothes.append(overlay)
				# Keep only a transient ID, never a strong reference to the source.
				sources[overlay] = child.get_instance_id()
	var anchors := preload("res://addons/roblox_studio/studio_accessory_anchor.gd")
	for item in model.get_children():
		if item.get_meta("roblox_class", "") != "Accessory": continue
		var carrier := anchors.display_part(model, item)
		if carrier == null or not view._meshes.has(str(carrier.name)):
			missed += 1
			continue
		var anchor := carrier.global_transform.affine_inverse()
		for piece in item.get_children():
			if not piece is MeshInstance3D: continue
			var mesh := piece as MeshInstance3D
			if mesh.mesh == null or mesh.mesh.get_surface_count() != 1 or not mesh.is_visible_in_tree() \
					or not mesh.global_transform.is_finite() or mesh.skin != null or extras.size() >= MAX_PIECES:
				missed += 1
				continue
			var vertices := (mesh.mesh as ArrayMesh).surface_get_array_len(0) if mesh.mesh is ArrayMesh else 256
			if vertices > budget:
				missed += 1
				continue
			budget -= vertices
			var copy: MeshInstance3D = view._mesh_copy(mesh, view._meshes[str(carrier.name)])
			copy.transform = anchor * mesh.global_transform
			extras.append(copy)
	return {"clothes": clothes, "extras": extras, "missed": missed, "sources": sources}
