extends RefCounted
## Per-gesture state for free Select drags, never for an axis handle.
const Geometry := preload("res://addons/roblox_studio/studio_part_geometry.gd")

var _excluded: Array[RID] = []
var _bottom := INF


func _init(parts: Array[Node3D], mask: int) -> void:
	# Ignore the whole moving selection, including nested authored helpers and
	# imported parts with a combined collider. Do this once, not on each motion.
	for part in parts:
		for body in part.find_children("*", "CollisionObject3D", true, false):
			if body is CollisionObject3D and (body.collision_layer & mask) != 0:
				_excluded.append(body.get_rid())
		if not part is MeshInstance3D or part.mesh == null:
			continue
		var bounds: AABB = part.mesh.get_aabb()
		var basis := part.global_basis.scaled_local(bounds.size)
		var shape := str(part.get_meta("shape_type", "Box"))
		if part.get_meta("roblox_mesh_applied", false):
			shape = "Box" # Imported meshes use their actual offset local bounds.
		elif shape == "Cylinder" and part.mesh is CylinderMesh:
			basis = Basis(basis.y, basis.x, basis.z) # Legacy cylinders use local Y.
		var bottom := part.to_global(bounds.get_center()).y - Geometry.support(shape, basis, Vector3.DOWN)
		_bottom = minf(_bottom, bottom)


func displacement(host: Node, pixel: Vector2, fallback: Vector3) -> Vector3:
	if _excluded.is_empty() or not is_finite(_bottom):
		return fallback
	var hit: Dictionary = host._selection_controller._get_ray_intersection(host.SELECTION_RAY_MASK, pixel, _excluded)
	if hit.is_empty():
		return fallback
	# Only the first visible horizontal top is a level. Do not look through
	# walls or invent a floor when the pointer leaves the building area.
	var normal: Vector3 = hit.normal
	if not normal.is_equal_approx(Vector3.UP):
		return fallback
	var origin: Vector3 = host.camera.project_ray_origin(pixel)
	var surface: Vector3 = hit.position
	var ray := surface - origin
	if ray.y >= -0.0001:
		return fallback
	# Keep the original clicked point under the pointer. The projection of
	# the grip is not the intersection of the ray with the support itself.
	var grip: Vector3 = host.gizmo_drag_start_hit
	var rise := surface.y - _bottom
	var t := (grip.y + rise - origin.y) / ray.y
	if t <= 0.0 or t > 1.0001:
		return fallback
	var delta := origin + ray * t - grip
	delta.y = rise
	# Snap X/Z as a delta; quantizing Y would reintroduce a gap or overlap.
	return Geometry.on_face(delta, Vector3.UP, 0.0, Geometry.snap_step(host))
