extends RefCounted
## Presentation-only contact hysteresis. Physics, Humanoid states and collision
## remain authoritative; short step-down contacts do not restart the walk cycle.
const FALL_GRACE := 0.08
const STOP_GRACE := 0.05
var state := -1
var _pending := -1
var _elapsed := 0.0

func advance(raw_state: int, velocity: Vector3, delta: float, stud_scale: float) -> int:
	if state < 0:
		state = raw_state
	if raw_state != _pending:
		_pending = raw_state
		_elapsed = 0.0
	_elapsed += clampf(delta,0.0,0.1)
	# Jump, climbing, swimming, seating and death are immediate. Do not retain
	# a walk when a genuine fall is already fast or has outlasted a short seam.
	var brief_fall := raw_state == 4 and state in [0,1,2] and velocity.y > -12.0 * maxf(stud_scale,0.0001) and _elapsed < FALL_GRACE
	var brief_stop := raw_state == 0 and state in [1,2] and _elapsed < STOP_GRACE
	if not brief_fall and not brief_stop: state = raw_state
	return state
