extends RefCounted
## A finite crest onto one detached, walkable shelf. Uses the ordinary
## climbing motor for every actual move. Never synthesizes ground support.
const Contacts = preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")
# Engineering limits relative to the R6 torso, not map or part identifiers.
const ALIGNMENT := 0.97
const LIP_MIN := 1.55
const LEVEL := 0.99026 # Allow a measured crest up to eight degrees, not arbitrary ramps.
# Beyond this depth a static grip needs a sustained upward pull.
const MAX_CREST_DEPTH := 1.73
const MAX_DEPTH := 2.52
const MAX_TRANSFER_SECONDS := 0.85
var _floor_frame := -100
var _flight := -1
var _step_flight := -1
var _step_remaining := 0.0
var _first_contact := false
var _takeoff_speed := 0.0
var _takeoff_y := 0.0
var _ran_into_jump := false
var _approach: Dictionary = {}
var _last_frame := -100
var _last_pos := Vector3.ZERO
var _transfer: Dictionary = {}
var _hull := BoxShape3D.new()


# Presentation is independent of the physical contact. A jump or a
# removed support cancels motion immediately, never the pose blend.
var _arm_bindings: Dictionary = {}
var _arm_weight := 0.0
var _arm_frame := -10


func releasing_pose() -> bool:
	return _arm_weight > 0.0


func holding() -> bool:
	return _transfer.has("held_at")


func descending() -> bool:
	return bool(_transfer.get("descending", false))


func can_descend(body: CharacterBody3D, distance: float) -> bool:
	if not descending() or distance <= 0.0:
		return false
	var unit := float(_transfer.unit)
	var torso_y := body.global_position.y + 3.0 * unit
	# Keep a short chest contact at the underside. One native shelf
	# released +0.158 above its underside; 0.2 is a tolerance, not a
	# map dimension or a target position.
	if torso_y <= Vector3(_transfer.gap).y + 0.2 * unit:
		return false
	return _clear_path(body, body.global_position + Vector3.DOWN * distance,
		_transfer.basis, unit, float(_transfer.margin))


func within_grip(body: CharacterBody3D) -> bool:
	# The last portion is a step across the top, not a grip. Stop
	# suspending the body when the edge is already below arm reach.
	if _transfer.is_empty() or body.get("_climb_crest_target") != _transfer.target:
		return false
	var height := (float(_transfer.top) - body.global_position.y) / float(_transfer.unit)
	return height >= LIP_MIN and height <= 4.8


func _keep_grip(body: CharacterBody3D, direction: Vector3, now: int, jump: bool, effort: float) -> bool:
	var normal := Vector3(_transfer.normal)
	if (now >= int(_transfer.deadline) or not is_instance_valid(_transfer.collider)
			or float(body.get("_logical_move_speed")) <= 0.0
			or body.get("_climb_surface") != _transfer.collider):
		return false
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	if (torso == null or torso.disabled or not torso.shape is BoxShape3D
			or not torso.position.is_equal_approx(Vector3(0,3,0) * float(_transfer.unit))
			or not torso.global_basis.is_equal_approx(_transfer.basis)
			or not torso.shape.size.is_equal_approx(Vector3(2,2,1) * float(_transfer.unit))):
		return false
	var neutral := direction.is_zero_approx()
	if holding() and body.global_position.distance_to(_transfer.held_at) > 0.002 * float(_transfer.unit):
		return false
	var pressing := direction.dot(-normal)
	var gripping := within_grip(body)
	if not gripping and pressing <= 0.08 and not jump:
		return false
	_transfer.descending = pressing < -0.08
	if not _still_valid(body, _transfer):
		return false
	if gripping or jump:
		# Active transfer time is bounded. Waiting is not upward motion.
		# Confirm the same front face immediately beside the avatar.
		var unit := float(_transfer.unit)
		var pivot := body.global_position
		pivot.y = (float(_transfer.top) + Vector3(_transfer.gap).y) * 0.5
		var reach := float(_transfer.depth) + float(_transfer.inset) + 0.12 * unit
		var reach_end := pivot - normal * reach
		var contact := _ray(body, pivot, reach_end)
		if _transfer.curved:
			# Both neighbouring facets meet exactly on the centre line.
			# Re-establish the tangent instead of binding to either one.
			if (not _same_face(contact, _transfer, normal, ALIGNMENT)
					or absf(normal.dot(Vector3(contact.position) - Vector3(_transfer.face))) > float(_transfer.margin)
					or _chord(body, contact, -normal, unit).dot(normal) < 0.9995):
				return false
		elif not _confirmed_face(body, _transfer, contact, pivot, reach_end, _transfer.face_normal):
			return false
	if jump:
		# Past the bar for hanging, a leg can still push off the same
		# validated face. Never launch from empty air above the deck.
		return body.global_position.y < float(_transfer.top) - float(_transfer.margin)
	# A deep overhang permits a hand contact but the feet cannot
	# transfer across its rim. Keep testing the live face while hanging.
	var at_limit := (_transfer.has("grip_limit") and body.global_position.y >= float(_transfer.grip_limit)
		and pressing > 0.08 and gripping)
	if at_limit and body.velocity.y > 0.0 and not holding():
		# A sustained pull leaves some upward momentum at the lip. The
		# conversion fraction and cap are approximations from the repeated
		# 1.75/1.8-stud trials. A stationary grip cannot build up credit.
		var scale_ := float(_transfer.unit)
		var gravity := float(body.call("_get_current_gravity"))
		var travel := body.global_position.y - float(_transfer.grip_start)
		var excess := float(_transfer.top) - Vector3(_transfer.gap).y - MAX_CREST_DEPTH * scale_
		if gravity > 0.0 and travel >= 0.5 * scale_ and excess <= minf(0.08 * scale_, 0.125 * body.velocity.y ** 2 / gravity):
			_transfer.erase("grip_limit")
			at_limit = false
	if neutral or at_limit:
		_transfer.held_at = body.global_position
		_transfer.deadline = int(_transfer.deadline) + 1
	else:
		_transfer.erase("held_at")
		if gripping and effort < 1.0:
			# A half-tilt is half the travel budget, regardless of the
			# scripted WalkSpeed. A full command still times out as usual.
			var credit := float(_transfer.get("time_credit", 0.0)) + 1.0 - clampf(effort, 0.08, 1.0)
			if credit >= 1.0:
				_transfer.deadline = int(_transfer.deadline) + 1
				credit -= 1.0
			_transfer.time_credit = credit
	return true


func probe(body: CharacterBody3D, direction: Vector3, grounded: bool, free: bool, config: HumanoidConfig, jump: bool = false, effort: float = 1.0, can_climb: bool = true) -> Dictionary:
	var now := Engine.get_physics_frames()
	var scale_: float = body.get("world_stud_scale")
	var uninterrupted := now == _last_frame + 1 and body.global_position.distance_to(_last_pos) <= 1.5 * scale_
	var previous := _last_pos
	_last_frame = now
	_last_pos = body.global_position
	var active := bool(body.get("_climbing_active"))
	if grounded or not free or active or not uninterrupted or body.get("_motion_on_ceiling") or direction.is_zero_approx():
		_step_flight = -1
	if not _transfer.is_empty():
		if not active or body.get("_climb_crest_target") != _transfer.target:
			_transfer = {}
		elif free and can_climb and uninterrupted and _keep_grip(body, direction, now, jump, effort):
			return {}
		else:
			_transfer = {}
			return {"cancel": true}
	if grounded:
		if not _approach.is_empty():
			_approach.clear()
		_floor_frame = now if free and not active else -100
		_flight = -1
		return {}
	if not free or active or not uninterrupted or body.has_meta(ClimbSensor.JUMP_RELEASE) or body.get("_motion_on_ceiling"):
		_flight = -1
		_approach.clear()
		return {}
	# Only the first airborne approach after a genuine supported Jumping
	# transition, not walking off a cliff, an injected impulse or a ladder exit.
	var impulse := int(body.get("_humanoid_jump_physics_frame"))
	if (impulse == now - 1 and _floor_frame >= impulse - 1 and body.velocity.y > 0.0
			and body.call("get_runtime_humanoid_state") == 3):
		_flight = impulse
		_step_flight = impulse
		_step_remaining = 1.88 * scale_
		_first_contact = true
		_takeoff_speed = body.velocity.y
		_takeoff_y = previous.y
		var stride := (body.global_position - previous).dot(direction)
		var full_step := float(body.get("_logical_move_speed")) * scale_ * body.get_physics_process_delta_time()
		_ran_into_jump = stride > 0.5 * full_step
		_approach.clear()
		_floor_frame = -100
	# A landing on a solid lip is independent of the Climbing state.
	if not can_climb:
		_flight = -1
		_approach.clear()
		return {}
	if _flight < 0 or _flight != impulse:
		return {}
	if direction.is_zero_approx() or body.call("get_runtime_humanoid_state") not in [3,5]:
		_approach.clear()
		_flight = -1
		return {}
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	if torso == null or torso.disabled or not torso.shape is BoxShape3D or not torso.global_basis.y.is_equal_approx(Vector3.UP):
		return {}
	var size_: Vector3 = torso.shape.size
	var unit := size_.z
	if (unit <= 0.0 or not size_.is_equal_approx(Vector3(2,2,1) * unit)
			or not torso.position.is_equal_approx(Vector3(0,3,0) * unit)
			or not torso.global_basis.is_equal_approx(torso.global_basis.orthonormalized())):
		return {}
	var margin := config.float_value("Motion.SafeMargin") * scale_
	var extent := _radius(torso.global_basis, direction) * unit
	# A rising head cannot initiate a grip from below. A descending body
	# gets a short finger-width of reach before its next collision step.
	var reach := extent + (0.10 * unit if body.velocity.y < 0.0 else 3.0 * margin)
	var lip := body.global_position + direction * reach
	var scan := 7.6 if now == _flight + 1 else 6.5
	var top := _ray(body, lip + Vector3.UP * scan * unit, lip + Vector3.UP * 0.25 * unit)
	if top.is_empty():
		if not _approach.is_empty():
			_flight = -1
			_approach.clear()
		return {}
	var plan := _candidate(body, torso, top, direction, reach, margin, unit)
	if plan.is_empty() or (not _approach.is_empty() and (
			_approach.rid != plan.rid or _approach.shape != plan.shape or _approach.member != plan.member
			or _approach.pose != plan.pose or _approach.basis != plan.basis
			or _approach.normal != plan.normal or absf(_approach.top - plan.top) > margin
			or now >= _approach.until or (body.velocity.y < 0.0) != _approach.falling)):
		_flight = -1
		_approach.clear()
		return {}
	# AutoRotate can still be turning the torso when the first side
	# contact arrives. Let it finish within the same short approach
	# window. A locked or scripted heading must still pass the face test.
	if plan.wait or not body.call("_faces_climb", plan.normal):
		# A shin or the side of the head can meet the same face before
		# the chest does. Keep ordinary flight while the torso approaches.
		# A missed ray, a new face, a reversal or a real ceiling ends it.
		if _approach.is_empty():
			_approach = plan
			_approach.until = now + ceili(0.12 * Engine.physics_ticks_per_second)
			_approach.falling = body.velocity.y < 0.0
		return {}
	_flight = -1
	_approach.clear()
	plan.deadline = now + ceili(MAX_TRANSFER_SECONDS * Engine.physics_ticks_per_second)
	_transfer = plan
	return plan


func approaching_face() -> Vector3:
	# At very short range the rising forehead can touch the side during
	# the very first air-control tick. Keep the torso outside the edge
	# for that tick only. Ordinary collision still handles the upward cast.
	if _flight + 1 == Engine.get_physics_frames() and _approach.get("forehead",false):
		return _approach.normal
	return Vector3.ZERO


func _shoulder_hit(body: CharacterBody3D, top: Dictionary, underside: float, unit: float, launching: bool) -> bool:
	# Reconstruct height at first side contact, not after sliding up
	# the face for the rest of a tick. This matters on short run-ups.
	for hit: KinematicCollision3D in body.get("_motion_collisions"):
		if (hit.get_collider() != top.collider or hit.get_collider_shape_index() != top.shape
				or absf(hit.get_normal().y) > 0.0005):
			continue
		var rise_at_contact := underside - body.global_position.y + maxf(0.0, hit.get_remainder().y)
		return rise_at_contact < (4.75 if launching else 4.5) * unit
	return false


# Project onto a *measured* physical plane. Vertical witnesses must
# have already passed the slope test, not just the material or class.
func _height_at(point: Vector3, sample: Vector3, normal: Vector3) -> float:
	return point.y - (point - sample).dot(normal) / normal.y


# A plateau can end in the apex of two convex facets. A solver may
# report either facet at the seam. Only use their common tangent if
# two more contacts on the same shape prove a shallow convex edge.
func _chord(body: CharacterBody3D, front: Dictionary, direction: Vector3, unit: float) -> Vector3:
	var side := direction.cross(Vector3.UP)
	var point := Vector3(front.position)
	var samples: Array[Vector3] = []
	for i in [-1.0, 1.0]:
		var at: Vector3 = point + side * (0.45 * i * unit)
		var hit := _ray(body, at - direction * 0.08 * unit, at + direction * 0.16 * unit)
		if not _same_face(hit, front, -direction, 0.97):
			return Vector3.ZERO
		var outward: Vector3 = hit.normal
		var bend: float = outward.dot(side) * i
		var recess := (Vector3(hit.position) - at).dot(direction) / unit
		if absf(outward.y) > 0.0005 or bend < 0.04 or recess < 0.001 or recess > 0.13:
			return Vector3.ZERO
		samples.append(hit.position)
	var axis := (samples[1] - samples[0]).cross(Vector3.UP).normalized()
	# Symmetric facet casts may differ by a few ulps. Snap only the
	# proven near-centre chord to the user's horizontal approach.
	return -direction if axis.dot(-direction) > 0.9995 else Vector3.ZERO


# The two planes of a lip need not be parallel (e.g. a wedge).
# Intersect each observed plane with the actual side at the centre.
func _rim(front: Dictionary, sample: Dictionary, axis: Vector3) -> Vector3:
	var n := Vector3(front.normal)
	var deck := Vector3(sample.normal)
	var tangent := Vector3.UP - axis * n.y / n.dot(axis)
	var at := Vector3(front.position)
	return at + tangent * ((Vector3(sample.position) - at).dot(deck) / tangent.dot(deck))


func _candidate(body: CharacterBody3D, torso: CollisionShape3D, top: Dictionary, direction: Vector3, reach: float, margin: float, unit: float) -> Dictionary:
	var wall := top.collider as PhysicsBody3D
	var deck := Vector3(top.normal)
	if deck.y < LEVEL or not _stationary(wall) or body.get_collision_exceptions().has(wall):
		return {}
	var member := _member(wall, int(top.shape))
	if member == 0:
		return {}
	var edge := Vector3(top.position)
	var rise := edge.y - body.global_position.y
	var descending_now := body.velocity.y < 0.0
	var launching := Engine.get_physics_frames() == _flight + 1
	var wait := launching or (descending_now and rise < LIP_MIN * unit)
	# The observed R6 can get back to its takeoff height at almost
	# launch speed. WalkSpeed is not a vertical velocity budget. Reject
	# falls below the takeoff plane and trajectories faster than the jump.
	if float(body.get("_logical_move_speed")) <= 0.0 or body.global_position.y < _takeoff_y - margin:
		return {}
	if descending_now:
		if rise > 4.1 * unit or body.velocity.y < -_takeoff_speed:
			return {}
		if wait and _approach.is_empty():
			# A slow brush against the foot near the apex isn't a hand
			# catch. Only keep a fast contact that reaches the torso in
			# the next short interval, while the same face stays there.
			var span_time := 1.0 / 30.0
			var fall := (-body.velocity.y + 0.5 * float(body.call("_get_current_gravity")) * span_time) * span_time
			if not _ran_into_jump or rise + fall < LIP_MIN * unit:
				return {}
	elif rise < LIP_MIN * unit - 5.0 * margin:
		return {}
	# Inspect the underside of the actual shape, not its AABB. Air under
	# the lip and an upward-facing standing area must belong to one shape.
	var tilted := deck.y < 0.9995
	var base := edge + direction * 0.26 * unit if tilted else edge
	base.y = _height_at(base, edge, deck)
	var underneath := _ray(body, base - Vector3.UP * (MAX_DEPTH + 0.1) * unit, base - Vector3.UP * 0.02 * unit)
	if not _same_face(underneath, top, Vector3.DOWN, LEVEL):
		return {}
	var soffit := Vector3(underneath.normal)
	var bottom := edge
	bottom.y = _height_at(edge, underneath.position, soffit)
	var thickness := edge.y - bottom.y
	if thickness < 0.08 * unit or thickness > MAX_DEPTH * unit:
		return {}
	var underside_height := bottom.y - body.global_position.y
	if descending_now and rise > 3.5 * unit and underside_height > 2.2 * unit:
		return {}
	# An early head strike against a high overhang is not a handhold.
	# Test first contact, not the later height after sliding up the wall.
	if _approach.is_empty() and body.velocity.y > 8.0 * unit and not launching:
		var gravity := float(body.call("_get_current_gravity"))
		var remaining_rise := body.velocity.y * body.velocity.y / (2.0 * gravity) if gravity>0 else 0.0
		if rise > 4.45 * unit and rise - remaining_rise > 2.7 * unit and (rise > 4.8 * unit or underside_height > 3.5 * unit):
			return {}
	# Beyond chest height near the apex there is no usable forward purchase.
	if rise > 3.85 * unit and body.velocity.y <= 8.0 * unit and not descending_now:
		return {}
	# The bottom of a deep shelf can meet the shins. Do not hang
	# if the remaining upward motion already clears the torso.
	if thickness > MAX_CREST_DEPTH * unit and (rise <= 1.8 * unit or underside_height < -0.5 * unit
			or (rise < 2.3 * unit and body.velocity.y > 10.0 * unit)):
		return {}
	if rise > 3.0 * unit and underside_height > 2.48 * unit and body.velocity.y < 8.0 * unit:
		return {}
	if not descending_now and rise < LIP_MIN * unit and bottom.y < body.global_position.y + unit:
		# Near the bottom of hand reach, a tread down at the knees
		# should not eat a jump that will clear it by a full stud.
		var gravity := float(body.call("_get_current_gravity"))
		if gravity <= 0.0 or body.velocity.y * body.velocity.y > 2.0 * gravity * (rise + unit):
			return {}
	var forehead := (launching and not _ran_into_jump and underside_height >= 5.0 * unit
		and underside_height <= 5.0 * unit + body.velocity.y * body.get_physics_process_delta_time())
	if bottom.y >= torso.global_position.y + 0.98 * unit or rise > 4.8 * unit:
		# A jump against the face can continue beside the head; on
		# approach from distance, only tolerate a graze at the shoulders.
		# Never wait underneath an elevated slab or after a head strike.
		if descending_now or (not forehead and _approach.is_empty() and not _shoulder_hit(body, top, bottom.y, unit, launching)):
			return {}
		wait = true
	var from := body.global_position
	from.y = 0.5 * (bottom.y + edge.y)
	var overhang := 0.24 * unit if tilted else 0.0
	var front := _ray(body, from, from + direction * (reach + margin + overhang))
	if front.is_empty() or front.rid != top.rid or front.shape != top.shape:
		return {}
	var face_normal := Vector3(front.normal)
	if absf(face_normal.y) > 0.14 or face_normal.dot(-direction) < ALIGNMENT:
		return {}
	var normal := face_normal.slide(Vector3.UP).normalized()
	var span := _radius(torso.global_basis, normal) * unit
	var curved := false
	if (body.global_position - Vector3(front.position)).dot(normal) < span - margin and absf(face_normal.y) < 0.0005:
		normal = _chord(body, front, direction, unit)
		if normal.is_zero_approx():
			return {}
		span = _radius(torso.global_basis, normal) * unit
		curved = true
	if not ClimbSensor._faces_surface(body, normal):
		return {}
	var side := normal.cross(Vector3.UP)
	if absf(side.dot(deck)) > 0.01 or absf(side.dot(soffit)) > 0.01:
		return {}
	var high := _rim(front, top, normal)
	var low := _rim(front, underneath, normal)
	var rim_width := (high - low).dot(normal)
	if high.y - low.y < 0.08 * unit or high.y - low.y > MAX_DEPTH * unit or absf(rim_width) > 0.24 * unit:
		return {}
	var face := high if rim_width > 0.0 else low
	face.y = low.y
	var face_distance := (body.global_position - face).dot(normal)
	if face_distance < span - margin or face_distance > span + 0.11 * unit:
		return {}
	var target := body.global_position - normal * (face_distance + span + 0.16 * unit)
	var half_width := _radius(torso.global_basis, side) * unit
	# Clear the highest point of the swept footprint even on a gentle
	# incline. The support solver, not the climb, establishes contact.
	var highest := _height_at(target, high, deck) + (absf(deck.dot(normal)) * span + absf(deck.dot(side)) * half_width) / deck.y
	target.y = maxf(high.y, highest) + 2.0 * margin
	var inset := (0.20 if curved else 0.06) * unit + absf(rim_width)
	var gap := face - normal * inset
	gap.y = _height_at(gap, low, soffit)
	# The outer boot may hang just over an open edge. Require both
	# inner heels and a full half-width on at least one side. A post
	# in the gap is an obstruction, never the same as empty space.
	var short_side := 0.0
	var plan := {"wait":wait, "forehead":forehead, "collider": wall, "member":member, "pose": wall.global_transform, "target":target, "normal":normal,
		"shape":top.shape, "rid":top.rid, "top":high.y, "margin":margin, "basis":torso.global_basis,
		"unit":unit, "gap":gap, "depth":span, "width":half_width, "short_side":short_side,
		"face":face, "inset":inset, "high":high, "deck":deck, "soffit":soffit,
		"face_normal":face_normal, "curved":curved}
	for i in [-0.92,0.0,0.92]:
		var column: Vector3 = gap + side * (half_width * i)
		column.y = _height_at(column, gap, soffit)
		var support := _ray(body,column-Vector3.UP*0.45*unit,column+Vector3.UP*0.03*unit)
		if not _stitched(body, plan, gap, column, support, true, true):
			if not support.is_empty() or i == 0.0 or short_side != 0.0:
				return {}
			# An overhanging boot may cross open air, not the seam of a cutout.
			var rim := gap + side * (half_width * signf(i) * 1.02)
			rim.y = _height_at(rim, gap, soffit)
			var outside := _ray(body, rim - Vector3.UP*0.45*unit, rim + Vector3.UP*0.03*unit)
			if not outside.is_empty():
				return {}
			short_side = signf(i)
			column = gap + side * (half_width * short_side * 0.42)
			column.y = _height_at(column, gap, soffit)
			if not _same_face(_ray(body,column-Vector3.UP*0.45*unit,column+Vector3.UP*0.03*unit),top,soffit):
				return {}
	plan.short_side = short_side
	if thickness > MAX_CREST_DEPTH * unit:
		plan.grip_limit = low.y - 0.5 * unit
		plan.grip_start = body.global_position.y
	if not _still_valid(body,plan,true):
		return {}
	return plan


# A decomposed hull may have a seam under either boot. A coincident
# RID alone is not enough: a carrier can hold many unrelated members.
# Verify the transition geometrically down to a sub-margin interval,
# then recheck both sides of that join for as long as the grip lasts.
func _piece(body: CharacterBody3D, plan: Dictionary, point: Vector3, underside: bool) -> int:
	var axis := Vector3.DOWN if underside else Vector3.UP
	var normal := Vector3(plan.soffit if underside else plan.deck)
	var delta := axis * (0.04 * float(plan.unit))
	var hit := _ray(body, point + delta, point - delta)
	if (hit.is_empty() or hit.rid != plan.rid or Vector3(hit.normal).dot(normal) <= 0.9995
			or absf(Vector3(hit.position).y - point.y) > float(plan.margin)):
		return -1
	return int(hit.shape)


func _stitched(body: CharacterBody3D, plan: Dictionary, start: Vector3, point: Vector3, hit: Dictionary, underside: bool, create: bool) -> bool:
	var normal := Vector3(plan.soffit if underside else plan.deck)
	if (hit.is_empty() or hit.rid != plan.rid or Vector3(hit.normal).dot(normal) <= 0.9995
			or absf(Vector3(hit.position).y - point.y) > float(plan.margin)):
		return false
	var second := int(hit.shape)
	if second == int(plan.shape):
		return true
	var wall := plan.collider as PhysicsBody3D
	if int(plan.member) == wall.get_instance_id() or _member(wall, second) != int(plan.member):
		return false
	if not create:
		return second == int(plan.get("neighbor", -1))
	if second != int(plan.get("neighbor", second)) or _piece(body, plan, start, underside) != int(plan.shape):
		return false
	var error := minf(0.1 * float(plan.margin), 0.0005 * float(plan.unit))
	var a := start
	var b := point
	for i in 14:
		if a.distance_to(b) <= 0.5 * error:
			break
		var mid := (a + b) * 0.5
		var index := _piece(body, plan, mid, underside)
		if index == int(plan.shape):
			a = mid
		elif index == second:
			b = mid
		else:
			return false
	if a.distance_to(b) > 0.5 * error:
		return false
	# Exactly on an edge the ray collector can alternate between
	# overlapping hull boundaries. Store two unambiguous witnesses,
	# one strictly inside each half, without spanning a physical void.
	var step := (point - start).normalized() * (0.2 * error)
	if _piece(body, plan, a - step, underside) != int(plan.shape) or _piece(body, plan, b + step, underside) != second:
		return false
	if underside and a == start:
		plan.seam_offset = -step
	if not plan.has("neighbor"):
		plan.neighbor = second
		plan.joins = []
	plan.joins.append([a - step, b + step, underside])
	return true


# A physical centre hit is still mandatory. Accept its proven twin
# only after the same cast just inside the original half also succeeds.
func _confirmed_face(body: CharacterBody3D, plan: Dictionary, hit: Dictionary, start: Vector3, end: Vector3, normal: Vector3) -> bool:
	if _same_face(hit, plan, normal):
		return true
	if (not plan.has("seam_offset") or hit.is_empty() or hit.rid != plan.rid or hit.shape != plan.neighbor
			or Vector3(hit.normal).dot(normal) <= 0.9995):
		return false
	var offset: Vector3 = plan.seam_offset
	var other := _ray(body, start + offset, end + offset)
	return (_same_face(other, plan, normal)
		and absf(normal.dot(Vector3(other.position) - Vector3(hit.position))) < 0.5 * float(plan.margin))


func _still_valid(body: CharacterBody3D, plan: Dictionary, create := false) -> bool:
	if not is_instance_valid(plan.collider):
		return false
	var wall := plan.collider as PhysicsBody3D
	if not _stationary(wall) or wall.global_transform != plan.pose or body.get_collision_exceptions().has(wall):
		return false
	var unit := float(plan.unit)
	var gap := Vector3(plan.gap)
	var target := Vector3(plan.target)
	var normal := Vector3(plan.normal)
	var side := normal.cross(Vector3.UP)
	var start := gap - Vector3.UP * 0.45 * unit
	var end := gap + Vector3.UP * 0.03 * unit
	if not _confirmed_face(body, plan, _ray(body, start, end), start, end, plan.soffit):
		return false
	if _member(wall, int(plan.shape)) != int(plan.member):
		return false
	if plan.has("neighbor") and not create:
		for joint in plan.joins:
			if (_piece(body, plan, joint[0], joint[2]) != int(plan.shape)
					or _piece(body, plan, joint[1], joint[2]) != int(plan.neighbor)):
				return false
		if _member(wall, int(plan.neighbor)) != int(plan.member):
			return false
	var check_depth := Vector3.UP * 0.04 * unit
	for corner in [Vector2.ZERO,Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var lateral: float = corner.y * (0.42 if corner.y == plan.short_side else 0.98)
		var point: Vector3 = target + normal * (corner.x * plan.depth * 0.98) + side * (lateral * plan.width)
		point.y = _height_at(point, plan.high, plan.deck)
		var hit := _ray(body, point + check_depth, point - check_depth)
		var centre: Vector3 = target + normal * (corner.x * plan.depth * 0.98)
		centre.y = _height_at(centre, plan.high, plan.deck)
		if not _stitched(body, plan, centre, point, hit, false, create):
			return false
	return _clear_path(body, target, plan.basis, unit, float(plan.margin))


func _clear_path(body: CharacterBody3D, target: Vector3, basis: Basis, unit: float, margin: float) -> bool:
	# Both the actual torso/head and the normally noncolliding R6 leg
	# volume travel up before travelling horizontally onto a real floor.
	var physical := body.global_transform
	var up := Vector3.UP * maxf(0.0,target.y - physical.origin.y)
	var along := target - physical.origin - up
	if up.length_squared()>0.00000001 and body.test_move(physical,up,null,margin):
		return false
	physical.origin += up
	if body.test_move(physical,along,null,margin):
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	_hull.size = Vector3(2,5,1) * unit - Vector3.ONE * margin * 2.0
	query.shape = _hull
	query.transform = Transform3D(basis,body.global_position+Vector3.UP*2.5*unit)
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	var space := body.get_world_3d().direct_space_state
	for motion in [up,along]:
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query,1).is_empty():
			return false
		if motion.length_squared() > 0.00000001:
			query.motion = motion
			if space.cast_motion(query)[0] < 0.99999:
				return false
		query.transform.origin += motion
	query.motion = Vector3.ZERO
	return space.intersect_shape(query,1).is_empty()


# Resolving the actual member matters for merged collisions: a ray
# against the carrier can still succeed for one tick after queue_free()
# or a change to the individual Part's CanCollide.
func _live(node: Node) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return false
	var cursor := node
	while cursor != null:
		if cursor.is_queued_for_deletion() or bool(cursor.get_meta("_bobux_destroyed", false)):
			return false
		cursor = cursor.get_parent()
	return true


func _member(wall: PhysicsBody3D, index: int) -> int:
	# The index is from a fresh physics hit, never just a saved shape id.
	var owner_id := wall.shape_find_owner(index)
	var shape_node := wall.shape_owner_get_owner(owner_id) as Node
	if (shape_node == null or wall.is_shape_owner_disabled(owner_id)
			or (shape_node != wall and not _live(shape_node))):
		return 0
	var part := Contacts.part_for_collider(wall, index)
	var bound := int(wall.get_meta("_bobux_shape_parts", {}).get(index, 0))
	if bound == 0:
		bound = int(wall.get_meta("bobux_visual_instance_id", 0))
	if bound != 0 and (part == null or part.get_instance_id() != bound):
		return 0
	if part == null:
		# A direct visual owning an older solid may have no shape map.
		# Its physical flag still applies even before a queued rebuild.
		var visual := wall.get_parent() as MeshInstance3D
		part = visual if visual != null else wall
	if ((part != wall and not _live(part)) or ClimbSensor.is_truss(part) or ClimbSensor.is_truss(wall)
			or not bool(part.get_meta("can_collide", part.get_meta("roblox_properties", {}).get("CanCollide", true)))):
		return 0
	return part.get_instance_id()


func _stationary(wall: PhysicsBody3D) -> bool:
	if not _live(wall) or not bool(wall.get_meta("can_collide", true)):
		return false
	if wall is StaticBody3D and not wall is AnimatableBody3D:
		var fixed := wall as StaticBody3D
		return fixed.constant_linear_velocity == Vector3.ZERO and fixed.constant_angular_velocity == Vector3.ZERO
	var frozen := wall as RigidBody3D
	return (frozen != null and frozen.freeze and frozen.freeze_mode == RigidBody3D.FREEZE_MODE_STATIC
		and not frozen.has_meta("bobux_replicated_physics") and frozen.linear_velocity == Vector3.ZERO
		and frozen.angular_velocity == Vector3.ZERO)


# Native R6 can land with the deck between feet and torso. Only consider
# a side hit from the real leg sweep during a supported jump. The budget
# spans the entire flight, so a wall or staircase cannot recharge it.
func try_jump_step(body: CharacterBody3D, normal: Vector3, motion: Vector3, delta: float, config: HumanoidConfig) -> bool:
	if (_step_flight < 0 or _step_flight != body.get("_humanoid_jump_physics_frame")
			or _step_remaining <= 0.0 or not _transfer.is_empty()
			or _last_frame != Engine.get_physics_frames() or absf(normal.y) > 0.001
			or Vector3(body.get("_humanoid_move_direction")).dot(-normal) < 0.85):
		return false
	var unit := float(body.get("world_stud_scale"))
	if _first_contact:
		# Touching the wall well before the apex costs vertical reach.
		# Account for that loss once, even if the shins keep sliding.
		_first_contact = false
		_step_remaining -= minf(1.16 * unit, maxf(body.velocity.y - 12.0 * unit, 0.0) * 0.047)
		_step_remaining -= maxf(-body.velocity.y - 7.0 * unit, 0.0) * 0.045
	if (body.velocity.y > 10.0 * unit or body.velocity.y < -22.0 * unit
			or body.global_position.y < _takeoff_y or -normal.dot(motion) <= 0.0):
		return false
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	if (torso == null or torso.disabled or not torso.shape is BoxShape3D
			or not torso.shape.size.is_equal_approx(Vector3(2,2,1) * unit)
			or not torso.global_basis.y.is_equal_approx(Vector3.UP)):
		return false
	var margin := config.float_value("Motion.SafeMargin") * unit
	var span := _radius(torso.global_basis, normal) * unit
	var sole := body.global_position
	var toe := sole - normal * (span - normal.dot(motion) + 0.04 * unit)
	var top := _ray(body, toe + Vector3.UP * (_step_remaining + margin), toe)
	if top.is_empty() or Vector3(top.normal).y < 0.9995:
		return false
	var wall := top.collider as PhysicsBody3D
	if not _stationary(wall) or body.get_collision_exceptions().has(wall) or _member(wall, int(top.shape)) == 0:
		return false
	var rise := Vector3(top.position).y - sole.y
	if rise <= 0.0 or rise > _step_remaining:
		return false
	# Give the chest probe the first opportunity to catch a detached
	# shelf. A step during that same sweep would hide the grip entirely.
	if _flight >= 0 and rise >= LIP_MIN * unit - 5.0 * margin:
		var bottom := _ray(body, toe - Vector3.UP * 0.1 * unit, top.position)
		if _same_face(bottom, top, Vector3.DOWN, LEVEL):
			return false
	var front := _ray(body, sole + Vector3.UP * rise * 0.5, toe + Vector3.UP * rise * 0.5)
	if not _same_face(front, top, normal):
		return false
	var target := Vector3(front.position) - normal * (span + 0.05 * unit)
	target.y = sole.y + rise + 2.0 * margin
	for side in [-0.92, 0.0, 0.92]:
		var witness := target + normal.cross(Vector3.UP) * (float(side) * unit)
		if not _same_face(_ray(body, witness, witness - Vector3.UP * 4.0 * margin), top, Vector3.UP):
			return false
	if not _clear_path(body, target, torso.global_basis, unit, margin):
		return false
	var lift := minf(rise + 2.0 * margin, 36.0 * unit * delta)
	_step_remaining -= lift
	body.move_and_collide(Vector3.UP * lift, false, margin)
	return true


func _radius(basis: Basis, axis: Vector3) -> float:
	return absf(basis.x.dot(axis)) + 0.5 * absf(basis.z.dot(axis))


func _same_face(hit: Dictionary, witness: Dictionary, normal: Vector3, threshold := 0.9995) -> bool:
	return not hit.is_empty() and hit.rid == witness.rid and hit.shape == witness.shape and Vector3(hit.normal).dot(normal) > threshold


func _ray(body: CharacterBody3D, a: Vector3, b: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(a,b,body.collision_mask,[body.get_rid()])
	ray.hit_from_inside = true
	return body.get_world_3d().direct_space_state.intersect_ray(ray)


# Presentation only. The rising motor keeps a full R6 bind box outside the
# ledge, but a swung boot can protrude well beyond that box. Project just
# that forward swing toward the rest leg as the hip reaches the underside.
# Cache exactly the unmodified transform for the next animation blend.
func fit_legs(body: CharacterBody3D, saved: Dictionary) -> void:
	if (_transfer.is_empty() or not Engine.is_in_physics_frame() or _last_frame != Engine.get_physics_frames()
			or body.get("_climb_crest_target") != _transfer.target or not is_instance_valid(_transfer.collider)
			or not _live(_transfer.collider) or body.get("_climb_surface") != _transfer.collider or body.call("get_runtime_humanoid_state") != 12):
		return
	var unit := float(_transfer.unit)
	var normal := Vector3(_transfer.normal)
	var face := Vector3(_transfer.face)
	var crossed := maxf(0.0, float(_transfer.depth) - (body.global_position - face).dot(normal))
	var across := (face - Vector3(_transfer.target)).dot(normal) + float(_transfer.depth)
	var sensor: RefCounted = body.get("_ground_sensor")
	var supported: bool = (bool(body.get("_grounded_by_sensor")) and sensor.get("hit_part") == _transfer.collider
		and Vector3(sensor.get("hit_normal")).y > 0.9995
		and absf(Vector3(sensor.get("hit_position")).y - float(_transfer.top)) < 0.02 * unit)
	for slot in ["left_leg_mesh", "right_leg_mesh"]:
		var leg := body.get(slot) as MeshInstance3D
		if leg == null or not leg.visible or leg.mesh == null or leg.owner != body:
			continue
		var pivot := leg.get_parent_node_3d()
		if pivot == null or saved.has(pivot):
			continue
		var bounds := leg.mesh.get_aabb()
		if not _stock_leg(body, pivot, leg, bounds, unit):
			continue
		var rest := pivot.get_parent_node_3d().global_basis
		var contact := pivot.global_position
		contact -= normal * (contact - face).dot(normal)
		contact.y = (float(_transfer.top) + face.y) * 0.5
		var delta := normal * ((0.22 if _transfer.curved else 0.08) * unit + float(_transfer.inset))
		var front := _ray(body, contact + delta, contact - delta)
		if (not _same_face(front, _transfer, _transfer.face_normal) or absf(normal.dot(Vector3(front.position) - face)) > float(_transfer.margin)
				or _member(_transfer.collider, int(front.shape)) != int(_transfer.member)):
			continue
		# One short approach blend and a distance-based release across
		# the deck. No assumption about frame count, map axes or gravity.
		var approach := smoothstep(face.y - 0.7 * bounds.size.y * unit, face.y, pivot.global_position.y)
		var weight := approach * clampf(1.0 - crossed / across, 0.0, 1.0)
		if weight > 0.0:
			var half_span := 0.5 * bounds.size.dot((rest.transposed() * normal).abs())
			var clearance := normal.dot(pivot.global_position - face) + crossed
			var shim := clampf(half_span - clearance, 0.0, 0.11 * unit)
			if pivot.rotation.x < 0.0 or shim > 0.0:
				saved[pivot] = pivot.transform
				if pivot.rotation.x < 0.0:
					pivot.rotation.x *= 1.0 - weight
				pivot.global_position += normal * (shim * weight)
		# Never pretend air is a floor. Only the existing foot support
		# solver may raise a boot, after the deck is truly under the body.
		if supported:
			body.call("_ground_leg_visual", pivot, leg)


func _stock_leg(body: CharacterBody3D, pivot: Node3D, leg: MeshInstance3D, bounds: AABB, unit: float) -> bool:
	var visual := pivot.get_parent_node_3d()
	if visual == null or visual != body.get("visuals") or not visual.global_basis.y.is_equal_approx(Vector3.UP * unit):
		return false
	var rounded := leg.mesh as ArrayMesh
	if not leg.mesh is BoxMesh and (rounded == null or rounded.get_surface_count() != 1 or rounded.surface_get_array_len(0) > 256):
		return false
	return (leg.mesh.get_surface_count() == 1
		and leg.transform.is_equal_approx(Transform3D(Basis.IDENTITY, Vector3.DOWN))
		and pivot.position.abs().is_equal_approx(Vector3(0.5, 2.0, 0.0))
		and pivot.scale.is_equal_approx(Vector3.ONE) and absf(pivot.rotation.y) < 0.001 and absf(pivot.rotation.z) < 0.001
		and visual.global_basis.get_scale().is_equal_approx(Vector3.ONE * unit)
		and visual.global_basis.z.normalized().dot(-Vector3(_transfer.normal)) > ALIGNMENT
		and bounds.get_center().length_squared() < 0.000001 and bounds.size.distance_to(Vector3(1, 2, 1)) < 0.002)


# R6 has rigid, rectangular arms. While resting on a ledge, turn the
# lower inside corner of each arm toward the edge of the top plane.
# Never modify the physical body or an equipped item's hand.
func fit_hands(body: CharacterBody3D, saved: Dictionary) -> void:
	if not Engine.is_in_physics_frame():
		return
	var now := Engine.get_physics_frames()
	if _arm_frame < now - 1:
		_arm_bindings.clear()
		_arm_weight = 0.0
	var held: bool = (holding() and _last_frame == now and within_grip(body)
		and is_instance_valid(_transfer.collider) and body.get("_climbing_active")
		and body.get("_climb_surface") == _transfer.collider)
	if not held and _arm_weight <= 0.0:
		return
	for child in body.get_children():
		if bool(child.get_meta("bobux_tool_equipped", false)):
			_arm_weight = 0.0
			_arm_bindings.clear()
			return
	if held:
		_arm_bindings.clear()
		_hand_targets(body, saved)
	if _arm_frame != now:
		_arm_frame = now
		_arm_weight = move_toward(_arm_weight, 1.0 if held and not _arm_bindings.is_empty() else 0.0,
			9.0 / Engine.physics_ticks_per_second)
	if _arm_weight <= 0.0:
		_arm_bindings.clear()
		return
	for slot in _arm_bindings:
		var mesh := body.get(slot) as MeshInstance3D
		var pose: Dictionary = _arm_bindings[slot]
		if (not is_instance_valid(mesh) or mesh.get_instance_id() != pose.node or not mesh.visible
				or saved.has(mesh) or not mesh.transform.is_equal_approx(pose.rest)):
			continue
		var arm := mesh.get_parent_node_3d()
		if not is_instance_valid(arm) or arm.get_instance_id() != pose.arm or saved.has(arm):
			continue
		var local: Transform3D = arm.transform.affine_inverse() * pose.desired
		saved[mesh] = mesh.transform
		mesh.transform = mesh.transform.interpolate_with(local, _arm_weight)


func _hand_targets(body: CharacterBody3D, saved: Dictionary) -> void:
	var unit := float(_transfer.unit)
	var normal := Vector3(_transfer.normal)
	var face := Vector3(_transfer.face)
	var visual := body.get_node_or_null("Visuals") as Node3D
	if (visual == null or not visual.global_basis.get_scale().is_equal_approx(Vector3.ONE * unit)
			or visual.global_basis.z.normalized().dot(-normal) < ALIGNMENT):
		return
	for slot in ["left_arm_mesh", "right_arm_mesh"]:
		var mesh := body.get(slot) as MeshInstance3D
		if mesh == null or mesh.owner != body or not mesh.visible or mesh.mesh == null:
			continue
		var arm := mesh.get_parent_node_3d()
		if (arm == null or saved.has(mesh) or saved.has(arm) or arm.get_parent_node_3d() != visual
				or not arm.position.abs().is_equal_approx(Vector3(1.5,3.5,0))
				or not mesh.transform.is_equal_approx(Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.5))
				or mesh.mesh.get_aabb().size.distance_to(Vector3(1,2,1)) > 0.002):
			continue
		var rounded := mesh.mesh as ArrayMesh
		if not mesh.mesh is BoxMesh and (rounded == null or rounded.get_surface_count() != 1 or rounded.surface_get_array_len(0) > 256):
			continue
		# Use the hand's inner edge to find the support. On a rounded
		# rim that contact is set back from the centre of the chest.
		var spot := arm.global_position
		var anchor := face
		if _transfer.curved:
			var side := normal.cross(Vector3.UP)
			spot -= side * (0.49 * unit * signf(side.dot(spot - face)))
			spot -= normal * (spot - face).dot(normal)
			spot.y = (float(_transfer.top) + face.y) * 0.5
			var grip := _ray(body, spot + normal * 0.08 * unit, spot - normal * 0.45 * unit)
			if not _same_face(grip, _transfer, normal, 0.88):
				continue
			anchor = grip.position
		spot -= normal * ((spot - anchor).dot(normal) + 0.05 * unit)
		spot.y = _height_at(spot, _transfer.high, _transfer.deck)
		var pad := Vector3.UP * (0.04 * unit)
		var cap := _ray(body, spot + pad, spot - pad)
		if not _stitched(body, _transfer, spot, spot, cap, false, false):
			continue
		var h := (spot.y - arm.global_position.y) / unit
		var gap := (arm.global_position - anchor).dot(normal) / unit
		var pullback := clampf(0.65 - gap, 0.0, 0.16)
		gap += pullback
		# Near the top the hand braces the palm on the deck instead
		# of rotating down and penetrating through its front face.
		# Keep the shoulder attached to the torso while the arm slides
		# down (<= 0.65 studs) as it takes weight.
		var brace := -sqrt(maxf(0.0, 2.5 - pow(gap + 0.08, 2)))
		var lower := maxf(0.0, brace - h)
		if lower > 0.65 or gap < 0.505:
			continue
		h += lower
		var angle: float
		if h >= -0.5:
			angle = atan2(h, gap) + acos(clampf(-0.5 / Vector2(gap,h).length(), -1.0, 1.0))
		else:
			angle = atan2(0.5, 1.5) + acos(clampf(-h / sqrt(2.5), -1.0, 1.0))
		# Blend the rendered mesh relative to the original joint. Writing
		# the pivot and restoring its basis would convert a large pitch
		# into a different Euler branch on the next animation tick.
		var inward := -normal.slide(Vector3.UP).normalized()
		var aim := Basis(Vector3.UP.cross(inward), Vector3.UP, inward)
		var aim_local := visual.global_basis.orthonormalized().inverse() * aim
		var desired := Transform3D(aim_local * Basis(Vector3.RIGHT, -angle), arm.position)
		desired.origin += visual.global_basis.inverse() * ((normal * pullback + Vector3.DOWN * lower) * unit)
		_arm_bindings[slot] = {"node":mesh.get_instance_id(), "arm":arm.get_instance_id(),
			"rest":mesh.transform, "desired":desired * mesh.transform}
