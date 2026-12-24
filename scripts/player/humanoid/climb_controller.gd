extends RefCounted
class_name ClimbController


static func velocity_for(current: Vector3, truss: Node, normal: Vector3, vertical_input: float, walk_speed: float, delta: float, config: HumanoidConfig) -> Vector3:
	var axis := Vector3.UP
	if is_instance_valid(truss) and truss is Node3D:
		axis = (truss as Node3D).global_basis.y.normalized()
	if axis.length_squared() <= 0.000001:
		axis = Vector3.UP
	# A truss has no designated top: rotating it 180 degrees must not turn
	# forward/up input into descent. Preserve the slope, choose its upward end.
	if axis.dot(Vector3.UP) < 0.0:
		axis = -axis
	var speed_factor := config.float_value("ClimbController.MoveSpeedFactor")
	var approach := -normal.normalized() * config.float_value("ClimbController.SurfaceApproachSpeed")
	var desired := axis * clampf(vertical_input, -1.0, 1.0) * walk_speed * speed_factor + approach
	var acceleration_time := maxf(config.float_value("ClimbController.AccelerationTime"), 0.000001)
	return current.move_toward(desired, walk_speed * delta / acceleration_time)

static func sole_height(body: CharacterBody3D) -> float:
	var lowest := INF
	for name in ["CollisionLeftLeg", "CollisionRightLeg"]:
		var leg := body.get_node_or_null(name) as CollisionShape3D
		if leg == null or not leg.shape is BoxShape3D:
			continue
		var size_: Vector3 = leg.shape.size
		var bounds: AABB = leg.global_transform * AABB(-size_ * 0.5, size_)
		lowest = minf(lowest, bounds.position.y - body.global_position.y)
	return lowest if is_finite(lowest) else 0.0


static func crest_target(body: CharacterBody3D, forward: Vector3, config: HumanoidConfig) -> Vector3:
	# A crest is a measured, walkable surface within a short stride of the
	# feet, not an unconditional upward nudge or a teleport over a wall.
	if body.get_world_3d() == null or forward.is_zero_approx():
		return Vector3.INF
	var scale_: float = body.get("world_stud_scale")
	var space := body.get_world_3d().direct_space_state
	var start := body.global_position
	var sole := sole_height(body)
	var margin := config.float_value("Motion.SafeMargin") * scale_
	var floor_offset := config.float_value("GroundController.GroundOffset") * scale_
	# An ordinary rung may be the only landing. Prefer the near side so
	# the motor can brake on it instead of aiming for the far edge.
	# Keep the longer transfer onto a deck for authored trusses.
	var surface: Variant = body.get("_climb_surface")
	var reaches := [1.50, 1.10, 0.75]
	if is_instance_valid(surface) and (surface.get_meta("roblox_class", "") == "Part" or surface.get_meta("shape_type", "") == "Box"):
		reaches.reverse()
	for reach in reaches:
		var horizontal := forward * float(reach) * scale_
		var sample := start + horizontal + Vector3.UP * sole
		var query := PhysicsRayQueryParameters3D.create(sample + Vector3.UP * 0.20 * scale_, sample - Vector3.UP * 0.34 * scale_, body.collision_mask, [body.get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or Vector3(hit.normal).dot(Vector3.UP) < 0.65:
			continue
		var standing_y := float(hit.position.y) - sole + floor_offset
		var raise := Vector3.UP * maxf(0.0, standing_y - start.y)
		var raised := body.global_transform
		raised.origin += raise
		if raise.length_squared() > 0.000001 and body.test_move(body.global_transform, raise, null, margin):
			continue
		if body.test_move(raised, horizontal, null, margin):
			continue
		return Vector3(sample.x, standing_y, sample.z)
	return Vector3.INF
