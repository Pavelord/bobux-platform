extends RefCounted
## Art-directed swing in rig space. The shared spring solver adds inertia and
## constrains the combined angle before publishing each bone pose.
var _hem := PackedInt32Array()
var _locks: Array[Dictionary] = []
var _head_bow := PackedInt32Array()
var _apron := -1
var _left := -1
var _right := -1
var _skeleton: Skeleton3D
var _offsets: Dictionary = {}
var _speed := 0.0
var _direction := Vector2(0, 1)
var _lift := 0.0
var _phase := 0.0
var _time := 0.0
var _prev_stride := 0.0

func configure(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	for i in 8:
		_hem.append(skeleton.find_bone("Skirt_%02d" % i))
	for group in ["Front","Side","Back"]:
		for side in ["L","R"]:
			for link in [1,2]:
				var bone := skeleton.find_bone("Hair%s_%s_%02d" % [group,side,link])
				_locks.append({"bone":bone, "sign":1.0 if side == "R" else -1.0,
					"tip":link == 2, "bang":group == "Front", "nape":group == "Back"})
	_head_bow.append(skeleton.find_bone("BowHair_01"))
	_head_bow.append(skeleton.find_bone("BowHair_02"))
	_apron = skeleton.find_bone("BowBack")
	_left = skeleton.find_bone("LowerLeg_L")
	_right = skeleton.find_bone("LowerLeg_R")

func sample(delta: float, phase: float, state: String, velocity: Vector3, quality: int) -> Dictionary:
	_offsets.clear()
	if quality >= 3 or delta > 0.1 or not velocity.is_finite() or state in ["Dead","Seated"]:
		_speed = 0.0
		_lift = 0.0
		_prev_stride = 0.0
		return _offsets
	_time += delta
	var planar := Vector2(velocity.x,velocity.z)
	var on_foot := state in ["Walk","Run"]
	var speed := clampf(planar.length()/16.0,0.0,1.45) if on_foot else 0.0
	if on_foot and speed > 0.025:
		_direction = _direction.lerp(planar.normalized(), 1.0-exp(-delta*11.0))
		_phase = phase*TAU
	else:
		_phase += delta*7.0
	_speed = lerpf(_speed, speed, 1.0-exp(-delta*(11.0 if on_foot else 7.0)))
	var air_lift := clampf(-velocity.y/38.0,-0.28,1.0) if state in ["Jump","Fall"] else 0.0
	_lift = lerpf(_lift,air_lift,1.0-exp(-delta*12.0))
	# Measure the animated knees rather than guessing which leg is leading.
	# This also covers strafing, backwards motion and animation crossfades.
	var stride := 0.0
	if _left >= 0 and _right >= 0 and on_foot:
		var lead := _skeleton.get_bone_global_pose(_right).origin-_skeleton.get_bone_global_pose(_left).origin
		stride = clampf(lead.z*6.0,-1.0,1.0)
	_prev_stride = lerpf(_prev_stride,stride,1.0-exp(-delta*16.0))
	var sway := sin(_phase-0.47)*_speed
	var bob := sin(2.0*_phase-0.92)*_speed
	var drift := sin(_time*1.67)
	for i in _hem.size():
		var a := float(i)*TAU/8.0
		var x := sin(a)
		var z := cos(a)
		var knee := maxf(0.0, z) * maxf(0.0, absf(stride)*0.40 + x*stride)
		var spread := 0.024*_speed + 0.078*knee + 0.020*bob + 0.052*_lift
		var trailing := (0.041 + 0.018*sin(2.0*_phase-1.45+z))*_speed
		var flare := 0.034*sin(_phase - 0.9 + x*0.6)*_speed
		var move := Vector2(x,z)*spread - _direction*trailing + Vector2(flare,0.0)
		_offsets[_hem[i]] = Vector3(-move.y,0.032*sway+0.022*_prev_stride,move.x)
	# The knot is anchored to the waist. The longer fabric lags behind it.
	_offsets[_apron] = Vector3(0.076*_speed+0.039*bob+0.045*_lift,0.067*sway,0.043*sway)
	for lock in _locks:
		var side: float = lock.sign
		var lag := (0.85 if lock.tip else 0.30) + side*0.12
		var pulse := sin(2.0*_phase-lag)*_speed
		var swing := sin(_phase-lag)*_speed
		var scale := 0.42 if lock.bang else (1.0 if lock.nape else 0.86)
		var back := 0.034*_speed*_direction.y+0.024*pulse+0.043*_lift
		if lock.bang: back = -0.020*_speed + 0.019*pulse
		var lateral := 0.037*swing + 0.015*side*pulse - 0.032*_speed*_direction.x
		_offsets[lock.bone] = Vector3(back,0.020*swing,lateral+0.005*drift)*scale
	for i in _head_bow.size():
		var wave := sin(_phase - 0.72 - i*0.62)
		var flutter := sin(2.0*_phase - 0.65 - i*0.48)
		_offsets[_head_bow[i]] = Vector3(0.066*_speed + 0.044*flutter*_speed + 0.04*_lift,
			0.021*sway, (0.016+0.061*wave)*_speed + 0.009*drift)
	return _offsets
