extends RefCounted

static func is_current(camera: Camera3D) -> bool:
	return camera.is_inside_tree() and camera.get_viewport().get_camera_3d() == camera

static func viewport_size(camera: Camera3D) -> Vector2:
	return camera.get_viewport().get_visible_rect().size if is_current(camera) else Vector2.ONE

static func native_pose(camera: Camera3D, rendered := true) -> Transform3D:
	if not camera.is_inside_tree():
		return camera.transform.orthonormalized()
	if rendered:
		return camera.get_camera_transform().orthonormalized()
	return camera.global_transform.orthonormalized()

static func _focal_length(camera: Camera3D, size: Vector2) -> float:
	var extent := size.y if camera.keep_aspect == Camera3D.KEEP_HEIGHT else size.x
	return maxf(extent, 1.0) * 0.5 / tan(deg_to_rad(camera.fov * 0.5))

static func project(camera: Camera3D, world_point: Vector3, units_per_stud: float) -> Dictionary:
	var size := viewport_size(camera)
	var local := native_pose(camera).affine_inverse() * world_point
	var depth := -local.z
	var offset := Vector2(local.x, -local.y)
	var screen := size * 0.5
	if is_zero_approx(depth):
		for axis in 2:
			screen[axis] = NAN if is_zero_approx(offset[axis]) else (INF if offset[axis] > 0.0 else -INF)
	else:
		screen += offset * (_focal_length(camera, size) / depth)
	var visible := depth > 0.0 and screen.x >= 0.0 and screen.y >= 0.0 and screen.x <= size.x and screen.y <= size.y
	return {"point": Vector3(screen.x, screen.y, depth / units_per_stud), "visible": visible}

static func viewport_ray(camera: Camera3D, pixel: Vector2, depth: float, units_per_stud: float) -> Dictionary:
	var size := viewport_size(camera)
	var focal := _focal_length(camera, size)
	var local := Vector3((pixel.x - size.x * 0.5) / focal, (size.y * 0.5 - pixel.y) / focal, -1.0)
	var pose := native_pose(camera)
	var direction := (pose.basis * local).normalized()
	var origin := (pose * (local * camera.near)) + direction * depth * units_per_stud
	return {"origin": origin, "direction": direction}
