extends RefCounted

## Model bounds are in pivot axes, not a world-aligned visual mesh AABB.
## Use each BasePart's public dimensions. This excludes decals, selection
## geometry and helper meshes, and preserves thin imported Parts.
const Dimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const Spatial := preload("res://addons/roblox_runtime/roblox_spatial_query.gd")

static func calculate(root: Node, frame: Transform3D, stud_scale: float, pose_for: Callable) -> AABB:
	var inverse := frame.affine_inverse()
	var bounds := AABB()
	var initialized := false
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var parent: Node = pending.pop_back()
		for child in parent.get_children():
			if child.is_queued_for_deletion():
				continue
			if child.get_child_count() > 0:
				pending.append(child)
			if not child is Node3D or not Spatial.is_part(child):
				continue
			var pose: Transform3D = pose_for.call(child)
			var size: Vector3
			if child is MeshInstance3D:
				size = Dimensions.read(child, stud_scale) * stud_scale
				if not child.is_inside_tree() and child.get_parent() is Node3D:
					# Detached templates have no Godot global_transform.
					var local_scale: Vector3 = child.transform.basis.get_scale().abs()
					if local_scale.x > 0 and local_scale.y > 0 and local_scale.z > 0:
						size *= pose.basis.get_scale().abs() / local_scale
			else:
				size = pose.basis.get_scale().abs()
			if not pose.is_finite() or not size.is_finite() or absf(pose.basis.determinant()) < 1e-18:
				continue
			pose.basis = pose.basis.orthonormalized()
			var relative := inverse * pose
			var part_box := relative * AABB(-size * 0.5, size)
			bounds = bounds.merge(part_box) if initialized else part_box
			initialized = true
	return bounds
