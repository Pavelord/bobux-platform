extends RefCounted
## Detached, local Movement checks for generated Bobux bodies. The original
## three probes are also used by Accessory Fitting; leave that API untouched.
## Indices 0–3 remain stable for the existing Setup controls and saved clips.
const Base := preload("res://addons/roblox_studio/studio_rig_motion_check.gd")
const WALK := 0
const JUMP := 1
const SWIM := 2
const REST := 3
const IDLE := 4
const RUN := 5
const CLIMB := 6
const FALL := 7
const RANGE := 8
const SWIM_IDLE := 9
const ORDER := [RANGE, IDLE, WALK, RUN, JUMP, CLIMB, FALL, SWIM, SWIM_IDLE, REST]
const CHECKS := ["Walk", "Jump", "Swim", "Rest", "Idle", "Run", "Climb", "Fall", "Range of Motion", "Swim Idle"]
const PERIODS := [Base.PERIODS[0], Base.PERIODS[1], Base.PERIODS[2], Base.PERIODS[3], 3.4, .68, 1.65, 1.1, 6.4, 1.75]
const HINTS := [
	"Check each step at walking pace.",
	"Inspect the crouch, takeoff and landing.",
	"Test shoulder rotations while horizontal.",
	"Return to the unanimated bind pose.",
	"Breathing, head turns and relaxed arms. Feet stay planted.",
	"Faster stride, forward lean and opposing arm swing.",
	"Alternate high hand reaches and knee lifts on the spot.",
	"One drop from the apex. Press Play to repeat.",
	"Inspect the shoulders, waist, knees and overhead reach in one pass.",
	"Check the upright tread and hand scull without forward motion."
]


static func _pulse(time: float, start: float, end: float) -> float:
	var unit := clampf((time - start) / (end - start), 0.0, 1.0)
	return .5 - .5 * cos(TAU * unit)


static func sample(segmented: bool, motion: int, phase: float, scale: float) -> Dictionary:
	if motion <= REST: return Base.sample(segmented, motion, phase, scale)
	if motion > SWIM_IDLE or not is_finite(phase) or not is_finite(scale) or scale <= 0.0: return {}
	var pose := {}
	var root := "LowerTorso" if segmented else "Torso"
	var cycle := clampf(phase, 0.0, 1.0) if motion == FALL else fposmod(phase, 1.0)
	var beat := cycle * TAU
	var sway := sin(beat)
	var weight := .5 - .5 * cos(beat)
	var reach := 0.0
	var twist := 0.0
	var bend := 0.0
	var above := 0.0
	match motion:
		IDLE:
			# Do not move the hips: both feet are stationary even on R6.
			if segmented: pose.UpperTorso = Base._turn(2.0 * weight, 1.8 * sway)
			pose.Head = Base._turn(-3.0 * weight, 8.0 * sway, -2.0 * sin(beat * 2.0))
		RUN:
			pose[root] = Base._turn(-11.0, 7.0 * sway, -3.0 * sway, scale * (.09 + .21 * sway * sway))
			if segmented: pose.UpperTorso = Base._turn(-3.0, -19.0 * sway)
			pose.Head = Base._turn(12.0, (12.0 if segmented else -7.0) * sway, 3.0 * sway)
		CLIMB:
			# Two pulls per cycle. Body stays framed instead of climbing
			# out of the preview; the hands reach above the face in turns.
			pose[root] = Base._turn(-8.0, 5.0 * sway, -4.0 * sway, scale * (.12 - .12 * cos(2.0 * beat)))
			if segmented: pose.UpperTorso = Base._turn(4.0, -15.0 * sway)
			pose.Head = Base._turn(20.0, -8.0 * sway)
		FALL:
			var down := clampf(cycle / .8, 0.0, 1.0)
			reach = 1.0 - smoothstep(.62, .87, cycle)
			bend = _pulse(cycle, .74, 1.0)
			pose[root] = Base._turn(9.0 * reach - 14.0 * bend, 0, 0, scale * (1.14 * (1.0 - down * down) - .18 * bend))
			if segmented: pose.UpperTorso = Base._turn(-6.0 * bend)
			pose.Head = Base._turn(-15.0 * reach + 14.0 * bend)
		SWIM_IDLE:
			pose[root] = Base._turn(-7.0 + 2.0 * sway, 0.0, 2.0 * sway, .06 * scale * cos(2.0 * beat))
			if segmented: pose.UpperTorso = Base._turn(-2.0 * weight, 5.0 * sway)
			pose.Head = Base._turn(5.0 - 2.0 * sway, -6.0 * sway)
		RANGE:
			reach = _pulse(cycle, 0.0, .31)
			twist = _pulse(cycle, .19, .44) - _pulse(cycle, .38, .63)
			bend = _pulse(cycle, .52, .82)
			above = _pulse(cycle, .72, 1.0)
			# Lift the reaching shoulder. A negative roll here sinks the short
			# R6 arm below the crown even at maximum shoulder elevation.
			pose[root] = Base._turn(-18.0 * bend, (9.0 if segmented else 26.0) * twist, 8.0 * above, -.32 * bend * scale)
			if segmented: pose.UpperTorso = Base._turn(-8.0 * bend, 29.0 * twist, 5.0 * above)
			pose.Head = Base._turn(20.0 * bend + 18.0 * above, -34.0 * twist, -12.0 * above)
	for side: String in ["Left", "Right"]:
		# The player's LeftArmPivot is on the positive X side of this rig.
		var axis := 1.0 if side == "Left" else -1.0
		var stride := axis * sway
		var arm := side + ("UpperArm" if segmented else " Arm")
		var leg := side + ("UpperLeg" if segmented else " Leg")
		var elbow := 0.0
		var knee := 0.0
		var ankle := 0.0
		match motion:
			IDLE:
				pose[arm] = Base._turn(3.0 * stride, 0, axis * (3.0 + 3.0 * weight))
				elbow = 5.0 + 4.0 * weight
			RUN:
				pose[arm] = Base._turn(-42.0 * stride - (10.0 if segmented else -9.0), 0, axis * 8.0)
				pose[leg] = Base._turn(15.0 + 49.0 * stride)
				elbow = 58.0 - 12.0 * stride
				knee = -16.0 - 65.0 * maxf(0.0, cos(beat) * axis)
				ankle = -.46 * knee - 18.0 * stride
			CLIMB:
				pose[arm] = Base._turn(127.0 + 40.0 * stride, 0, axis * 6.0)
				pose[leg] = Base._turn(44.0 - 30.0 * stride)
				elbow = 20.0 - 18.0 * stride
				knee = -49.0 + 34.0 * stride
				ankle = 12.0 - 4.0 * stride
			FALL:
				pose[arm] = Base._turn(8.0 * reach + 32.0 * bend, 0, axis * (116.0 * reach + 16.0 * bend))
				pose[leg] = Base._turn((10.0 + axis * 15.0) * reach + 46.0 * bend)
				elbow = 26.0 * reach + 12.0 * bend
				knee = -26.0 * reach - 65.0 * bend
				ankle = -12.0 * reach + 26.0 * bend
			SWIM_IDLE:
				pose[arm] = Base._turn(-28.0 - 12.0 * stride, 0, axis * (38.0 + 12.0 * cos(beat)))
				pose[leg] = Base._turn(10.0 + 13.0 * stride)
				elbow = 21.0 + 11.0 * stride
				knee = -17.0 - 11.0 * stride
				ankle = 9.0 + 6.0 * stride
			RANGE:
				var high := above if axis > 0.0 else 0.0
				pose[arm] = Base._turn(40.0 * bend + axis * 26.0 * twist + 13.0 * high, 0, axis * (90.0 * reach + 16.0 * bend + 163.0 * high))
				pose[leg] = Base._turn(55.0 * bend)
				elbow = 27.0 * absf(twist) + 40.0 * bend + 18.0 * high
				knee = -76.0 * bend
				ankle = 36.0 * bend
		if segmented:
			pose[side + "LowerArm"] = Base._turn(elbow)
			pose[side + "Hand"] = Base._turn(-.24 * elbow)
			pose[side + "LowerLeg"] = Base._turn(knee)
			pose[side + "Foot"] = Base._turn(ankle)
	return pose