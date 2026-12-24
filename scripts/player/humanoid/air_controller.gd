extends RefCounted
class_name AirController


static func update_horizontal(current: Vector3, move_direction: Vector3, input_strength: float, walk_speed: float, delta: float, config: HumanoidConfig, controlled_jump := false) -> Vector3:
	var key := "AirController.JumpAcceleration" if controlled_jump else "AirController.MoveMaxForce"
	var move_max_force := maxf(config.float_value(key), 0.0)
	var desired := move_direction * walk_speed * clampf(input_strength, 0.0, 1.0)
	var planar := Vector3(current.x, 0.0, current.z).move_toward(desired, move_max_force * delta)
	return planar


static func update_vertical(velocity_y: float, delta: float, config: HumanoidConfig, gravity_override: float = -1.0) -> float:
	var gravity := gravity_override if is_finite(gravity_override) and gravity_override >= 0.0 else config.float_value("Gravity")
	var max_fall_speed := config.float_value("Motion.MaxFallSpeed")
	return maxf(velocity_y - gravity * delta, -max_fall_speed)
