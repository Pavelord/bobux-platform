extends RefCounted
## Visual cadence in studs/second. Character state, not body height, selects
## walking versus sprinting; movement/Humanoid speed remains untouched.
static func state_name(state: int, velocity: Vector3, world_scale: float) -> String:
	if not velocity.is_finite() or not is_finite(world_scale) or state == 0: return "Idle"
	if state in [0,1,2]:
		# The shared visual-state filter owns short contact/stop hysteresis. A
		# single zero-speed collision sample must not bypass it and restart Idle.
		return "Run" if state == 2 else "Walk"
	return {3:"Jump",4:"Fall",5:"Seated",6:"Climb",7:"Swim",8:"Dead"}.get(state,"Idle")

static func playback_rate(state: String, velocity: Vector3, world_scale: float) -> float:
	if not velocity.is_finite() or not is_finite(world_scale): return 1.0
	var scale := maxf(world_scale,0.001)
	var speed := Vector2(velocity.x,velocity.z).length()/scale
	var reference := 16.0
	match state:
		"Walk": reference = 16.0
		"Run": reference = 24.0
		"Climb":
			speed = maxf(speed,absf(velocity.y)/scale)
			reference = 11.2
		"Swim":
			speed = velocity.length()/scale
			reference = 14.0
		_: return 1.0
	return clampf(speed/reference,0.35,3.8)
