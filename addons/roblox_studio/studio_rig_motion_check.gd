extends RefCounted
## Local movement probes. These are procedural poses for checking a rig,
## not animation assets, playback of user scripts, or actual player physics.
const CHECKS := ["Walk", "Jump", "Swim", "Rest"]
const PERIODS := [1.16, 1.72, 1.85, 1.0]


static func _turn(x: float, y := 0.0, z := 0.0, lift := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(x, y, z) * (PI / 180.0)), Vector3.UP * lift)


static func sample(segmented: bool, motion: int, phase: float, scale: float) -> Dictionary:
	if motion < 0 or motion >= 3 or not is_finite(phase) or not is_finite(scale): return {}
	var pose := {}
	var root := "LowerTorso" if segmented else "Torso"
	var cycle := fposmod(phase, 1.0)
	var beat := TAU * cycle
	var swing := sin(beat)
	var twist := cos(beat)
	# Compress before takeoff and after landing. Around the apex the arms are
	# high and knees bend, making loose attachments particularly easy to see.
	var air := sin(PI * clampf((cycle - .17) / .66, 0.0, 1.0))
	var crouch := sin(PI * clampf(minf(cycle, 1.0 - cycle) / .26, 0.0, 1.0))
	match motion:
		0:
			pose[root] = _turn(-3.0, 5.0 * swing, 2.0 * swing, .08 * scale * swing * swing)
			if segmented: pose.UpperTorso = _turn(0.0, -13.0 * swing)
			pose.Head = _turn(3.0, (8.0 if segmented else -5.0) * swing, -2.0 * swing)
		1:
			pose[root] = _turn(-16.0 * crouch + 7.0 * air, 0, 0, scale * (1.25 * air - .25 * crouch))
			if segmented: pose.UpperTorso = _turn(-6.0 * crouch + 5.0 * air)
			pose.Head = _turn(12.0 * crouch + 10.0 * air)
		2:
			pose[root] = _turn(-77.0, 0.0, 17.0 * swing, scale * .1 * twist)
			if segmented: pose.UpperTorso = _turn(0.0, 7.0 * twist, 6.0 * swing)
			pose.Head = _turn(42.0, -20.0 * swing, -12.0 * swing)
	for side: String in ["Left", "Right"]:
		var hand := -1.0 if side == "Left" else 1.0
		var step := swing * hand
		var arm := side + ("UpperArm" if segmented else " Arm")
		var leg := side + ("UpperLeg" if segmented else " Leg")
		var bend := 0.0
		var knee := 0.0
		var ankle := 0.0
		match motion:
			0:
				pose[arm] = _turn(-27.0 * step, 0.0, hand * 4.0)
				pose[leg] = _turn(29.0 * step)
				bend = 11.0 + 10.0 * maxf(0.0, -step)
				knee = -35.0 * maxf(0, twist * hand)
				ankle = -.58 * knee - 12.0 * step
			1:
				pose[arm] = _turn(19.0 * air - 22.0 * crouch, 0.0, hand * (142.0 * air + 6.0))
				pose[leg] = _turn(35.0 * crouch + (18.0 + hand * 14.0) * air)
				bend = 12.0 * air
				knee = -64.0 * crouch - 39.0 * air
				ankle = 28.0 * crouch - 10.0 * air
			2:
				pose[arm] = _turn(rad_to_deg(beat) + (180.0 if hand < 0 else 0.0), 0.0, hand * 16.0)
				pose[leg] = _turn(17.0 * hand * sin(2.0 * beat))
				bend = 36.0 * maxf(0, -step)
				knee = -22.0 * maxf(0, cos(2.0 * beat) * hand)
				ankle = -14.0
		if segmented:
			pose[side + "LowerArm"] = _turn(bend)
			pose[side + "Hand"] = _turn(-.25 * bend)
			pose[side + "LowerLeg"] = _turn(knee)
			pose[side + "Foot"] = _turn(ankle)
	return pose
