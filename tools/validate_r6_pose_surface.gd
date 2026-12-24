extends SceneTree
## Exercise the actual local R6 player. The ground truth here is the analytic
## top plane of a rotated solid box, NOT the controller's own support result.
## Sample all mesh vertices to avoid conflating unused AABB corners with toes.
## On a 1:1 ramp meeting a plateau, measure the actual contact at the join.
## Includes strict 1:1 approaches, diagonals and turns by default.
## These use the same clearance, pose and jump assertions as the main suite.
const Clearance = preload("res://scripts/player/humanoid/foot_clearance.gd")
const PLAYER_PATH := "res://scenes/player/player.tscn"
var checks := 0
var failures: Array[String] = []
var samples := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func vertices(instance: MeshInstance3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for surface in instance.mesh.get_surface_count():
		points.append_array(instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	return points

func low(instance: MeshInstance3D, points: PackedVector3Array, grade: float) -> float:
	var frame := instance.global_transform
	var plane := Vector3(0, 1, -grade)
	var normal_local := frame.basis.transposed() * plane
	var result := INF
	for vertex in points:
		result = minf(result, normal_local.dot(vertex))
	return result + plane.dot(frame.origin)

func gap(point: Vector3, mesh: MeshInstance3D) -> float:
	var bounds := mesh.mesh.get_aabb()
	var contact := mesh.to_local(point)
	return contact.distance_to(contact.clamp(bounds.position, bounds.end))

func support_y(leg: MeshInstance3D, normal: Vector3) -> float:
	return Clearance.lift(leg, Vector3.ZERO, normal, 1.0)

func add_surface(world: Node3D, center: Vector3, grade: float, size: Vector3) -> void:
	var support := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	support.add_child(collision)
	support.rotation.x = -atan(grade)
	support.position = center - support.basis.y * size.y * 0.5
	world.add_child(support)

func finite_support() -> void:
	# A finite ramp ending at the origin. The plane is y=z/2 for z <= 0.
	# Use an independent rigid leg to put its toe beyond the platform edge.
	var world := Node3D.new()
	root.add_child(world)
	add_surface(world, Vector3(0, -2.5, -5), 0.5, Vector3(10, 1, 10 * sqrt(1.25)))
	var actor := CharacterBody3D.new()
	world.add_child(actor)
	var box := BoxMesh.new()
	box.size = Vector3(1, 2, 1)
	var leg := MeshInstance3D.new()
	leg.mesh = box
	actor.add_child(leg)
	leg.owner = actor
	await physics_frame
	var n := Vector3(0, 1, -0.5).normalized()
	actor.position = Vector3(0, -0.10, -2)
	var pose := leg.global_transform
	var full := support_y(leg, n)
	check(absf(full - 0.35) < 0.01, "rigid leg over full support")
	check(leg.global_transform == pose and is_equal_approx(support_y(leg, n), full), "repeatable with no pose mutation")
	check(support_y(leg, Vector3.BACK) == 0.0, "no wall correction")
	actor.position = Vector3(0, 0.90, 0)
	var rim := support_y(leg, n)
	check(absf(rim - 0.10) < 0.01, "heel still on rim; no imaginary extension of the slope")
	actor.position = Vector3(0, 1.05, 0.2)
	var beyond := support_y(leg, n)
	check(beyond == 0.0, "toe beyond rim with heel clear")
	actor.position = Vector3(0, 1.90, 2)
	check(support_y(leg, n) == 0.0, "other foot on a disconnected support")
	actor.position = Vector3(0, 0.5, -2)
	check(support_y(leg, n) == 0.0, "already clear")
	actor.position = Vector3(0, -0.6, -2)
	check(absf(support_y(leg, n) - 0.42) < 0.002, "bounded at 21 percent of leg height on 1:2 ramp")
	actor.position = Vector3(0, -0.1, -2)
	actor.collision_mask = 2
	check(support_y(leg, n) == 0.0, "non-collidable floor cannot lift leg")
	# A near-vertical wall (.24 upward normal) intersects the projected
	# leading toe but is not a support. The second wall is beside a valid rim.
	actor.collision_mask = 1
	add_surface(world, Vector3(0, 1.05, 2.5), 4.0, Vector3(1.5, 0.1, 8))
	add_surface(world, Vector3(3, 0.05, 0.5), 4.0, Vector3(1.5, 0.1, 8))
	add_surface(world, Vector3(0, -3, 5), 0.0, Vector3(2, 0.25, 2))
	await physics_frame
	actor.position = Vector3(0, 1.90, 2)
	var wall := support_y(leg, n)
	actor.position = Vector3(0, 3.40, 5)
	var below := support_y(leg, n)
	actor.position = Vector3(3, 0.90, 0)
	var mixed := support_y(leg, n)
	check(wall == 0.0, "near-vertical wall is not a support")
	check(below == 0.0, "distant floor under a gap")
	check(absf(mixed - 0.10) < 0.01, "wall by supported rim must not lift or hide the heel")
	# The supporting face rises toward z=0; a tilted toe can extend
	# onto a connected flat while remaining clear of the ramp itself.
	for index in 4:
		var x := 20.0 + index * 4.0
		var height := -0.08 if index == 1 else (0.08 if index == 2 else 0.0)
		var gap_z := 0.08 if index == 3 else 0.0
		add_surface(world, Vector3(x, -4, 4), -1.0, Vector3(3, 1, 8 * sqrt(2.0)))
		add_surface(world, Vector3(x, height, -2 - gap_z), 0.0, Vector3(3, 1, 4))
	await physics_frame
	var heights: Array[float] = []
	leg.rotation.x = -0.45
	for index in 4:
		var x := 20.0 + index * 4.0
		actor.position = Vector3(x, 0.98, -0.45)
		heights.append(Clearance.lift(leg, Vector3(x, -0.15, 0.15), Vector3(0, 1, 1).normalized(), 1.0))
	var expected := cos(0.45) + sin(0.45) * 0.5 - 0.98
	check(absf(heights[0] - expected) < 0.012, "physical ramp to plateau seam")
	check(heights[1] == 0.0 and heights[2] == 0.0, "offset platforms do not extend a ramp")
	check(heights[3] == 0.0, "empty gap between a ramp and a flat")
	print("[pose-surface] joined/lower/higher/gapped=", heights)
	# A rounded leg can be clear even while its unused box corner
	# would collide with the flat. Exercise the real player mesh.
	var sample_player: CharacterBody3D = load(PLAYER_PATH).instantiate()
	sample_player.surface_step_override = func(_material: String) -> bool: return true
	sample_player.set_meta("bobux_studio_playtest", true)
	sample_player.set_meta("bobux_trace_move_direction", Vector3.ZERO)
	world.add_child(sample_player)
	sample_player.set_lua_position(Vector3(60, 5, 0))
	await physics_frame
	leg.mesh = sample_player.left_leg_mesh.mesh
	var points := vertices(leg)
	check(leg.mesh is ArrayMesh and not points.is_empty(), "actual rounded leg on a seam")
	actor.position = Vector3(20, 1.0, -0.45)
	actor.position.y += 0.006 - low(leg, points, 0.0)
	var bound_gap := actor.position.y - cos(0.45) - sin(0.45) * 0.5
	var rounded_clear := Clearance.lift(leg, Vector3(20, -0.15, 0.15), Vector3(0, 1, 1).normalized(), 1.0)
	check(bound_gap < -0.005 and rounded_clear == 0.0, "clear rounded toe is not lifted by its AABB corner")
	actor.position.y -= 0.046
	var rounded_clip := Clearance.lift(leg, Vector3(20, -0.15, 0.15), Vector3(0, 1, 1).normalized(), 1.0)
	check(absf(rounded_clip - 0.040) < 0.004, "only real rounded toe penetration is recovered")
	print("[pose-surface] rounded bound_gap=", bound_gap, " clear=", rounded_clear, " buried=", rounded_clip)
	leg.rotation.x = 0.0
	print("[pose-surface] wall=", wall, " lower=", below, " mixed=", mixed)
	print("[pose-surface] finite ramp full=", full, " rim=", rim, " overhang=", beyond)
	world.queue_free()
	await process_frame
	await physics_frame

func run_case(grade: float, unit: float, height: float, box: bool, theta := 0.0) -> void:
	var label := "grade=%+.2f scale=%.2f height=%.1f box=%s" % [grade, unit, height, box]
	var direction := Vector3(sin(theta), 0, -cos(theta))
	if theta != 0.0: label += " yaw=%.2f" % theta
	var world := Node3D.new()
	root.add_child(world)
	add_surface(world, Vector3.ZERO, grade, Vector3(25 if theta == 0.0 else 80, 1, 180) * unit)
	var player: CharacterBody3D = load(PLAYER_PATH).instantiate()
	# Geometry-only, intentionally silent. Consume footsteps after material
	# resolution; this fixture does not verify sound or landing events.
	player.surface_step_override = func(_material: String) -> bool: return true
	player.set_meta("bobux_studio_playtest", true)
	player.set_meta("bobux_trace_move_direction", Vector3.ZERO)
	world.add_child(player)
	player.apply_world_stud_scale(unit)
	player._apply_avatar_body_scale({"avatar_height_studs": {"min": height, "max": height}})
	if box:
		var block := BoxMesh.new()
		block.size = Vector3(1, 2, 1)
		player.left_leg_mesh.mesh = block
		player.right_leg_mesh.mesh = block
	if not box:
		check(player.left_leg_mesh.mesh is ArrayMesh and player.right_leg_mesh.mesh is ArrayMesh, label + " rounded R6 leg meshes loaded")
	var left := vertices(player.left_leg_mesh)
	var right := vertices(player.right_leg_mesh)
	check(player.left_leg_mesh.owner == player and player.right_leg_mesh.owner == player, label + " local authority owns both meshes")
	check(not left.is_empty() and not right.is_empty(), label + " leg geometry")
	var factor := float(player._avatar_body_factor)
	player.set_lua_position(Vector3(0, 0.15 + absf(grade) * factor * 0.5, 0) * unit)
	for i in 26: await physics_frame
	var count := [0, 0, 0]
	var worst := [INF, INF, INF]
	var worst_unlifted := INF
	var peak_lift := 0.0
	var leg_gap := 0.0
	var torso_gap := 0.0
	var lane_error := 0.0
	var peak_offset := 0.0
	var peak_slide := 0.0
	var peak_change := 0.0
	var peak_slide_change := 0.0
	var previous_frame := -2
	var last_l := Vector3.ZERO
	var last_r := Vector3.ZERO
	var peak_swing := 0.0
	var max_pivot_air := 0.0
	var shortest_root := INF
	var airborne_steps := 0
	var false_air := 0
	var phase := 0
	var jump_baseline := 0.0
	var peak_jump := 0.0
	var seen_jump := false
	var frozen_leg := true
	for i in 192:
		if i == 24:
			phase = 1
			player.set_meta("bobux_trace_move_direction", direction)
		if i == 108:
			phase = 2
			jump_baseline = player.position.y
			player.set_meta("bobux_trace_move_direction", Vector3.ZERO)
			player.set_meta("bobux_trace_jump", true)
		await physics_frame
		var raw_l := Vector3(0.5, 2, 0)
		var raw_r := Vector3(-0.5, 2, 0)
		var frame: Transform3D = player.visuals.global_transform
		var hip_l := frame * raw_l
		var hip_r := frame * raw_r
		var dl: Vector3 = (player.left_leg_pivot.global_position - hip_l) / (unit * factor)
		var dr: Vector3 = (player.right_leg_pivot.global_position - hip_r) / (unit * factor)
		var lshift := dl.y - grade * dl.z
		var rshift := dr.y - grade * dr.z
		if phase == 2 and player.animation_airborne:
			seen_jump = true
			peak_jump = maxf(peak_jump, (player.position.y - jump_baseline) / unit)
			airborne_steps += 1
			max_pivot_air = maxf(max_pivot_air, maxf(dl.length(), dr.length()))
			continue
		if phase == 2 and not seen_jump: continue
		if not player._grounded_by_sensor or player.animation_airborne:
			if phase == 1: false_air += 1
			continue
		var l := low(player.left_leg_mesh, left, grade) / unit
		var r := low(player.right_leg_mesh, right, grade) / unit
		count[phase] += 1
		samples += 1
		worst[phase] = minf(worst[phase], minf(l, r))
		worst_unlifted = minf(worst_unlifted, minf(l - lshift * factor, r - rshift * factor))
		shortest_root = minf(shortest_root, (player.position.y - grade * player.position.z) / unit)
		var slide_l := Vector2(dl.x, dl.z)
		var slide_r := Vector2(dr.x, dr.z)
		leg_gap = maxf(leg_gap, maxf(gap(hip_l, player.left_leg_mesh), gap(hip_r, player.right_leg_mesh)))
		torso_gap = maxf(torso_gap, maxf(gap(player.left_leg_pivot.global_position, player.torso_mesh), gap(player.right_leg_pivot.global_position, player.torso_mesh)))
		lane_error = maxf(lane_error, maxf(absf(player.left_leg_pivot.position.x - raw_l.x), absf(player.right_leg_pivot.position.x - raw_r.x)))
		peak_lift = maxf(peak_lift, maxf(dl.y, dr.y))
		peak_offset = maxf(peak_offset, maxf(dl.length(), dr.length()))
		peak_slide = maxf(peak_slide, maxf(slide_l.length(), slide_r.length()))
		if previous_frame == i - 1:
			peak_change = maxf(peak_change, maxf(dl.distance_to(last_l), dr.distance_to(last_r)))
			peak_slide_change = maxf(peak_slide_change, maxf(slide_l.distance_to(Vector2(last_l.x, last_l.z)), slide_r.distance_to(Vector2(last_r.x, last_r.z))))
		previous_frame = i
		last_l = dl
		last_r = dr
		peak_swing = maxf(peak_swing, absf(player.left_leg_pivot.rotation.x))
		frozen_leg = frozen_leg and player.left_leg_mesh.position.is_equal_approx(Vector3.DOWN) and player.right_leg_mesh.position.is_equal_approx(Vector3.DOWN) and player.left_leg_mesh.scale.is_equal_approx(Vector3.ONE) and player.right_leg_mesh.scale.is_equal_approx(Vector3.ONE)
	print("[pose-hip] ", label, " hip_gap=", leg_gap, " pivot_gap=", torso_gap, " lane=", lane_error, " norm=", peak_offset, " slide=", peak_slide, " step=", peak_change, " step_slide=", peak_slide_change)
	check(leg_gap <= 0.01 and torso_gap <= 0.01, label + " hip within leg and pivot within torso")
	check(lane_error <= 0.001 and peak_offset <= 0.701 and peak_slide <= 0.401, label + " rigid hip lane and offset bounds")
	check(peak_slide_change <= 0.16 and peak_change <= 0.38, label + " no offset snap")
	check(peak_slide <= 0.001, label + " no horizontal correction in vertical clearance")
	print("[pose-surface] ", label, " ticks=", count, " min_sole=", worst, " min_raw=", worst_unlifted, " lift=", peak_lift, " swing=", peak_swing, " min_root=", shortest_root, " jump=", peak_jump, " false_air=", false_air, " air=", airborne_steps, " air_lift=", max_pivot_air, " travel=", player.position.dot(direction) / unit)
	check(count[0] >= 20 and count[1] >= 75 and count[2] >= 10, label + " adequate support samples")
	check(false_air == 0 and player.position.dot(direction) / unit > 15.0, label + " continuous walk")
	check(worst[0] >= -0.02 and worst[1] >= -0.02 and worst[2] >= -0.02, label + " visible sole above support")
	check(peak_lift <= 0.24 + 0.36 * minf(1.0, absf(grade)) + 0.10 * smoothstep(0.75, 1.0, absf(grade)) + 0.003, label + " attached avatar-relative lift cap")
	check(peak_jump >= 3.5 and airborne_steps >= 15 and max_pivot_air < 0.001, label + " jump untouched")
	check(frozen_leg and peak_swing > 0.40, label + " unchanged limb and active gait")
	world.queue_free()
	await process_frame
	await physics_frame

func crest_clearance(mesh: MeshInstance3D, faces: PackedVector3Array) -> float:
	# y = min(0, -z). A triangle crossing z=0 can bury an edge even if
	# both endpoint vertices are above the adjacent planes.
	var frame := mesh.global_transform
	var minimum := INF
	for i in range(0, faces.size(), 3):
		var a := frame * faces[i + 2]
		for j in 3:
			var b := frame * faces[i + j]
			minimum = minf(minimum, b.y - minf(0.0, -b.z))
			if a.z * b.z < 0.0:
				minimum = minf(minimum, lerpf(a.y, b.y, a.z / (a.z - b.z)))
			a = b
	return minimum

func crest(uphill: bool, rounded := false) -> void:
	var label := ("crest uphill" if uphill else "crest downhill") + (" rounded" if rounded else " box")
	var world := Node3D.new()
	root.add_child(world)
	add_surface(world, Vector3(0, -16, 16), -1.0, Vector3(24, 1, 32 * sqrt(2.0)))
	add_surface(world, Vector3(0, 0, -16), 0.0, Vector3(24, 1, 32))
	var player: CharacterBody3D = load(PLAYER_PATH).instantiate()
	player.surface_step_override = func(_material: String) -> bool: return true
	player.set_meta("bobux_studio_playtest", true)
	player.set_meta("bobux_trace_move_direction", Vector3.ZERO)
	world.add_child(player)
	var block := BoxMesh.new()
	block.size = Vector3(1, 2, 1)
	if not rounded:
		player.left_leg_mesh.mesh = block
		player.right_leg_mesh.mesh = block
	var left_faces: PackedVector3Array = player.left_leg_mesh.mesh.get_faces()
	var right_faces: PackedVector3Array = player.right_leg_mesh.mesh.get_faces()
	var seam_sole := INF
	var contacts := 0
	var min_raw := INF
	var z_start := 9.0 if uphill else -9.0
	var direction := Vector3.FORWARD if uphill else Vector3.BACK
	player.set_lua_position(Vector3(0, -8.35 if uphill else 0.15, z_start))
	for i in 26: await physics_frame
	player.set_meta("bobux_trace_move_direction", direction)
	var missing := 0
	var edge_frames := 0
	var min_sole := INF
	var hip_gap := 0.0
	var lane := 0.0
	var peak_step := 0.0
	var peak_fore := 0.0
	var peak_accel := 0.0
	var previous := [Vector3.ZERO, Vector3.ZERO]
	var previous_v := [Vector2.ZERO, Vector2.ZERO]
	for tick in 84:
		await physics_frame
		if player.animation_airborne or not player._grounded_by_sensor:
			missing += 1
		if absf(player.position.z) <= 1.75:
			edge_frames += 1
		for leg_id in 2:
			var pivot: Node3D = player.left_leg_pivot if leg_id == 0 else player.right_leg_pivot
			var leg: MeshInstance3D = player.left_leg_mesh if leg_id == 0 else player.right_leg_mesh
			var home := Vector3(0.5 if leg_id == 0 else -0.5, 2, 0)
			var hip: Vector3 = player.visuals.to_global(home)
			var motion := pivot.global_position - hip
			var diff: Vector3 = motion - previous[leg_id]
			var horizontal := Vector2(diff.x, diff.z)
			if tick > 0:
				peak_step = maxf(peak_step, diff.length())
				peak_fore = maxf(peak_fore, horizontal.length())
			if tick > 1:
				peak_accel = maxf(peak_accel, horizontal.distance_to(previous_v[leg_id]))
			previous[leg_id] = motion
			previous_v[leg_id] = horizontal
			var clearance := crest_clearance(leg, left_faces if leg_id == 0 else right_faces)
			var footprint := leg.global_transform * leg.mesh.get_aabb()
			if footprint.position.z < -0.005 and player._ground_sensor.hit_normal.y < 0.99:
				contacts += 1
				min_raw = minf(min_raw, clearance - motion.y)
				seam_sole = minf(seam_sole, clearance)
			min_sole = minf(min_sole, clearance)
			hip_gap = maxf(hip_gap, maxf(gap(hip, leg), gap(pivot.global_position, player.torso_mesh)))
			lane = maxf(lane, absf(pivot.position.x - home.x))
	var travel: float = (player.position.z - z_start) * direction.z
	print("[pose-surface] ", label, " missing=", missing, " edge_frames=", edge_frames, " full_approach_min=", min_sole, " hip_gap=", hip_gap, " lane=", lane, " step=", peak_step, " fore=", peak_fore, " accel=", peak_accel, " travel=", travel)
	print("[pose-surface] entry ", label, " contacts=", contacts, " raw=", min_raw, " corrected=", seam_sole)
	check(contacts > 0 and min_raw < -0.003, label + " actual toe passing onto plateau while sensor on ramp")
	check(seam_sole >= -0.005, label + " physical seam toe clearance")
	check(not left_faces.is_empty() and not right_faces.is_empty() and edge_frames >= 8 and travel > 18 and missing == 0, label + " genuine grounded crossing")
	check(min_sole >= -0.02, label + " exact triangle/crest clearance")
	check(hip_gap <= 0.01 and lane <= 0.001, label + " rigid hip still attached")
	check(peak_step <= 0.38 and peak_fore <= 0.16 and peak_accel <= 0.15, label + " correction continuity")
	world.queue_free()
	await process_frame
	await physics_frame

func run() -> void:
	await finite_support()
	await run_case(0.0, 1.0, 5.0, false)
	await run_case(0.25, 1.0, 5.0, false)
	await run_case(0.5, 1.0, 5.0, false)
	await run_case(-0.5, 1.0, 5.0, false)
	await run_case(0.5, 0.5, 5.0, true)
	await run_case(-0.5, 0.5, 5.0, true)
	await run_case(0.5, 1.0, 3.0, false)
	await run_case(0.5, 0.5, 8.0, false)
	await run_case(0.0, 1.0, 8.0, true)
	await run_case(-0.5, 0.5, 8.0, false)
	await run_case(-0.75, 1.0, 5.0, false)
	await run_case(0.75, 1.0, 5.0, false)
	await crest(true)
	await crest(false)
	await crest(true, true)
	await crest(false, true)
	print("[pose-surface] including strict 1:1 approaches")
	await run_case(-1.0, 1.0, 5.0, true)
	await run_case(1.0, 1.0, 5.0, true)
	await run_case(-1.0, 0.5, 8.0, false, -0.65)
	await run_case(1.0, 0.5, 3.0, false, 0.65)
	await run_case(-1.0, 1.0, 5.0, true, 1.20)
	await run_case(1.0, 1.0, 5.0, true, -1.20)
	for i in 8: await process_frame
	print("[pose-surface] checked=", checks, " grounded_samples=", samples, " failures=", failures)
	quit(0 if failures.is_empty() else 1)
