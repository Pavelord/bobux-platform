extends RefCounted

const Lost := preload("res://maps/lost_star/layout.gd")
const RUNNER_CLEARANCE := 0.59

static func begin(path: Array) -> Dictionary:
	var first: Vector3 = path[1] - path[0]
	return {"step": 0, "distance": 0.0, "speed": 9.5, "offset": 0.0, "steering": Vector2.ZERO,
		"position": path[0] + Vector3.UP * RUNNER_CLEARANCE, "yaw": atan2(first.x, first.z), "miss": false}

static func advance(run: Dictionary, path: Array, delta: float) -> void:
	var step: int = run.step
	if step >= Lost.SLED_GATE.size() or run.miss: return
	var steer: Vector2 = run.steering
	var a: Vector3 = path[step]
	var b: Vector3 = path[step + 1]
	var span := a.distance_to(b)
	var requested_speed := 12.6 + steer.y * 9.6
	run.speed = move_toward(float(run.speed), requested_speed, delta * 10.6)
	run.offset = clampf(float(run.offset) + steer.x * delta * 5.55, -5.15, 5.15)
	run.distance += float(run.speed) * delta
	var t := clampf(float(run.distance) / span, 0, 1)
	var rise := (2.0 + float(run.speed) * 0.058) * pow(sin(PI * t), 3) if step in [2, 5] else 0.0
	var track := Lost.sled_point(step, t, run.offset, path)
	var direction := Lost.sled_point(step, 1.0, run.offset, path) - Lost.sled_point(step, 0.0, run.offset, path)
	run.position = track + Vector3.UP * (RUNNER_CLEARANCE + rise)
	# The sled and the Bobux avatar both face their local +Z.
	var yaw := atan2(direction.x, direction.z) - steer.x * 0.17
	run.yaw = lerp_angle(float(run.yaw), yaw, 1.0 - exp(-delta * 9.0))
	if t >= 1.0:
		if absf(float(run.offset) - float(Lost.SLED_GATE[step])) > 2.06:
			run.miss = true
			return
		run.step += 1
		run.distance = maxf(0.0, float(run.distance) - span)

static func mount(village: Node3D, at: Vector3, yaw: float) -> Node3D:
	var seat := Node3D.new()
	seat.name = "RacingSled"
	seat.set_meta("roblox_class", "Seat")
	seat.set_meta("bobux_frozen_rush", true)
	seat.set_meta("bobux_seat_jump_exit", false)
	seat.position = at
	seat.rotation.y = yaw
	village.add_child(seat)
	if village.visual:
		var chassis := Color("a3364c")
		for plank in 5:
			village._box(seat, Vector3((plank - 2) * 0.42, -0.24, 0.20), Vector3(0.40, 0.19, 3.1), chassis.lightened(0.03 * (plank % 3)), false, 0, false, true, false, "WoodPlanks")
		for sign_x: float in [-1, 1]:
			var x := sign_x * 0.88
			var brass := Color("e1ad66")
			village._beam(seat, Vector3(x, -0.48, -1.58), Vector3(x, -0.48, 1.79), 0.15, brass, false, false, false)
			village._beam(seat, Vector3(x, -0.48, 1.77), Vector3(x, -0.20, 2.16), 0.15, brass, false, false, false)
			village._beam(seat, Vector3(x, -0.20, 2.16), Vector3(x, 0.03, 2.28), 0.15, brass, false, false, false)
			village._box(seat, Vector3(x, -0.32, -0.92), Vector3(0.18, 0.24, 0.24), Color("4e3742"), false, 0, false, true, false, "Wood")
		village._box(seat, Vector3(0, -0.08, -1.21), Vector3(2.24, 0.34, 0.28), Color("593e46"), false, 0, false, true, false, "Wood")
		village._box(seat, Vector3(0, 0.025, 0.04), Vector3(1.83, 0.33, 0.77), Color("593e46"), false, 0, false, true, false, "Wood")
		village._box(seat, Vector3(0, 0.313, 0.04), Vector3(1.87, 0.255, 0.80), Color("255654"), false, 0, false, true, false, "Fabric")
		village._beam(seat, Vector3(-0.88, -0.11, 2.05), Vector3(0.88, -0.11, 2.05), 0.10, Color("e1ad66"), false, false, false)
	seat.reset_physics_interpolation()
	return seat
