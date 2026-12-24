extends RefCounted

const STUDIO_PART_META := &"bobux_studio_inline_collision"


static func install(body: StaticBody3D, shape: Shape3D, pose := Transform3D.IDENTITY, disabled := false) -> void:
	var owners := body.get_shape_owners()
	if owners.is_empty():
		var new_owner := body.create_shape_owner(body)
		body.shape_owner_add_shape(new_owner, shape)
		if pose != Transform3D.IDENTITY:
			body.shape_owner_set_transform(new_owner, pose)
		if disabled:
			body.shape_owner_set_disabled(new_owner, true)
		return
	var owner := owners[0]
	if body.shape_owner_get_shape_count(owner) == 0:
		body.shape_owner_add_shape(owner, shape)
	elif body.shape_owner_get_shape(owner, 0) != shape:
		body.shape_owner_clear_shapes(owner)
		body.shape_owner_add_shape(owner, shape)
	if body.shape_owner_get_transform(owner) != pose:
		body.shape_owner_set_transform(owner, pose)
	if body.is_shape_owner_disabled(owner) != disabled:
		body.shape_owner_set_disabled(owner, disabled)


static func snapshot(body: StaticBody3D) -> Array:
	if body.get_child_count(true) != 0:
		return []
	var owners := body.get_shape_owners()
	if owners.size() != 1:
		return []
	var owner := owners[0]
	if body.shape_owner_get_owner(owner) != body or body.shape_owner_get_shape_count(owner) != 1:
		return []
	return [body.shape_owner_get_shape(owner, 0), body.shape_owner_get_transform(owner), body.is_shape_owner_disabled(owner)]


static func copy_combined(source: Node, target: Node) -> void:
	if not source is StaticBody3D or not target is StaticBody3D or not source.has_meta("bobux_studio_combined_collider"):
		return
	var saved := snapshot(source)
	if not saved.is_empty():
		install(target, saved[0], saved[1], saved[2])
