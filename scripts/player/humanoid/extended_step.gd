extends RefCounted
## Conservative automatic ascent of a broad stationary box by the default R6.
## Keep real torso/head collision and hand off only to the verified same deck.
# Highest verified native R6 rise for this family of wide level treads,
# not a claim about the maximum step height or arbitrary avatar profiles.
const REFERENCE_RISE := 2.10
const FACE_ALIGNMENT := 0.94
# Engineering hypothesis from near-lip S190/S210 samples: the virtual
# foot's effective leading point is inset while the leg can articulate.
const CONTACT_FRACTION := 0.80
const MAX_GUIDE_SECONDS := 0.34
var _plan: Dictionary = {}
var _support_frame := -1
var _support_pose := Transform3D.IDENTITY
var _support_contact_basis := Basis.IDENTITY
var _legs := BoxShape3D.new()
var _boot_latch := RID()
var _boot_point := Vector3.ZERO
var _boot_normal := Vector3.ZERO
var _boot_release_distance := 0.0
var _boot_serial := 0

func supports(body: CharacterBody3D) -> bool:
	return not _plan.is_empty() and Engine.get_physics_frames() <= _support_frame + 1 \
		and body.global_transform == _support_pose and _contact_frame(body).basis.is_equal_approx(_support_contact_basis) and _valid_tread() \
		and _anchored(_plan.floor, _plan.floor_pose)

func clear() -> void:
	_plan = {}
	_support_frame = -1

func _contact_frame(body: CharacterBody3D) -> Transform3D:
	# Match the accepted lower-body orientation without changing the solver,
	# root, or physical children. Pose/animation never owns contact.
	var sensor := body.get("_ground_sensor") as RefCounted
	if sensor == null:
		return body.global_transform
	return sensor.call("_contact_frame", body)

func _same_deck_support(body: CharacterBody3D, frame: Transform3D, bounds: AABB, margin: float, config: HumanoidConfig) -> bool:
	# This is a real contact handoff, not permission to hover above a lip.
	if not _valid_tread():
		return false
	var unit: float = body.get("world_stud_scale")
	var bottom := _sole(frame, bounds)
	var top_y := float(_plan.y)
	if absf(bottom.y - top_y) > margin * 2.0:
		return false
	var sensor := body.get("_ground_sensor") as RefCounted
	if sensor == null:
		return false
	sensor.call("sense", body, config)
	if (sensor.get("hit_part") != _plan.wall or not bool(sensor.call("is_grounded", config))
			or Vector3(sensor.get("hit_normal")).y < 0.9995
			or absf((float(sensor.get("hit_distance")) - config.float_value("GroundController.GroundOffset")) * unit) > margin * 2.0):
		return false
	# Prove one and the same selected shape under the center and the four
	# near-full resting sole corners; no rail, edge-only or different floor.
	var span := Vector3.UP * maxf(0.025 * unit, 4.0 * margin)
	for offset in [Vector2.ZERO, Vector2(-1,-1), Vector2(-1,1), Vector2(1,-1), Vector2(1,1)]:
		var p: Vector3 = bottom + frame.basis.x * (bounds.size.x * 0.49 * offset.x) + frame.basis.z * (bounds.size.z * 0.49 * offset.y)
		p.y = top_y
		var hit := _ray(body, p + span, p - span)
		if (hit.is_empty() or hit.rid != _plan.tread or int(hit.shape) != int(_plan.shape_index)
				or Vector3(hit.normal).y < 0.9995):
			return false
	return true

func _face_witness(body: CharacterBody3D, frame: Transform3D, bounds: AABB, margin: float, legacy_y: float) -> bool:
	if not _valid_tread():
		return false
	var face: Vector3 = _plan.normal
	var sole := _sole(frame, bounds)
	var half := _radius(frame.basis, bounds, face)
	var depth := (sole - Vector3(_plan.point)).dot(face)
	if depth < half - margin or depth > half + 2.5 * margin:
		return false
	var top_axis := Vector3.UP.cross(face).normalized()
	var plane := sole - face * depth
	plane.y = sole.y + legacy_y + margin * 0.5
	var wide := _radius(frame.basis, bounds, top_axis)
	for i in [-1.0, 0.0, 1.0]:
		var pt: Vector3 = plane + top_axis * (0.97 * wide * i)
		var edge := _ray(body, pt + face * (3.0 * margin), pt - face * (3.0 * margin))
		if (edge.is_empty() or edge.rid != _plan.tread or int(edge.shape) != int(_plan.shape_index)
				or Vector3(edge.normal).dot(face) < 0.9995):
			return false
	return true

func _bootstrap_clearance(body: CharacterBody3D, margin: float) -> float:
	# Real physical torso's lower OBB boundary, not a rendered animation.
	var hull := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	if hull == null or hull.disabled or not hull.shape is BoxShape3D:
		return INF
	var box := hull.shape as BoxShape3D
	var b := hull.global_basis
	var half_y := 0.5 * (absf(b.x.y) * box.size.x + absf(b.y.y) * box.size.y + absf(b.z.y) * box.size.z)
	var bottom := hull.global_position.y - half_y
	return maxf(2.0 * margin, float(_plan.y) - bottom + 2.0 * margin)

func _anchored(body: Variant, old_pose: Transform3D) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.global_transform != old_pose:
		return false
	if body is StaticBody3D and not body is AnimatableBody3D:
		var still := body as StaticBody3D
		# Constant velocities can make a stationary transform a conveyor.
		return still.constant_linear_velocity == Vector3.ZERO and still.constant_angular_velocity == Vector3.ZERO
	if body is RigidBody3D:
		var frozen := body as RigidBody3D
		return (frozen.freeze and frozen.freeze_mode == RigidBody3D.FREEZE_MODE_STATIC
			and not frozen.has_meta("bobux_replicated_physics")
			and frozen.linear_velocity == Vector3.ZERO and frozen.angular_velocity == Vector3.ZERO)
	return false

func _plain_support(body: CharacterBody3D, config: HumanoidConfig) -> bool:
	# Reuse the ordinary sensor's existing hit; no additional flat-foot
	# query just to decide whether to look for a candidate ahead.
	var sensor := body.get("_ground_sensor") as RefCounted
	if sensor == null or not bool(sensor.call("is_grounded", config)):
		return false
	var floor_body := sensor.get("hit_part") as Node3D
	return (is_instance_valid(floor_body) and Vector3(sensor.get("hit_normal")).y >= 0.9995
		and _anchored(floor_body, floor_body.global_transform))

func _valid_tread() -> bool:
	if not _anchored(_plan.wall, _plan.wall_pose):
		return false
	var wall := _plan.wall as CollisionObject3D
	var owners := wall.get_shape_owners()
	if owners.size() != 1 or int(owners[0]) != int(_plan.owner):
		return false
	var owner := int(owners[0])
	if wall.shape_owner_get_shape_count(owner) != 1 or wall.is_shape_owner_disabled(owner) \
			or wall.shape_owner_get_transform(owner) != _plan.shape_pose:
		return false
	var box := wall.shape_owner_get_shape(owner, 0) as BoxShape3D
	return box != null and box == _plan.resource and box.size == _plan.size


func _bounds(body: CharacterBody3D) -> AABB:
	var all := AABB()
	for limb in ["CollisionLeftLeg", "CollisionRightLeg"]:
		var leg := body.get_node_or_null(limb) as CollisionShape3D
		if leg == null or not leg.shape is BoxShape3D:
			return AABB()
		var size: Vector3 = leg.shape.size
		var current: AABB = leg.transform * AABB(-size * 0.5, size)
		all = current if all.size.is_zero_approx() else all.merge(current)
	return all

func _radius(basis_: Basis, bounds: AABB, along: Vector3) -> float:
	return 0.5 * (absf(along.dot(basis_.x)) * bounds.size.x + absf(along.dot(basis_.z)) * bounds.size.z)

func _sole(frame: Transform3D, bounds: AABB) -> Vector3:
	var c := bounds.get_center()
	return frame * Vector3(c.x, bounds.position.y, c.z)

func _ray(body: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(query)

func _foot_path_clear(body: CharacterBody3D, frame: Transform3D, bounds: AABB, motion: Vector3, margin: float, tread := RID()) -> bool:
	# The physical torso/head are checked separately. Test the originally
	# noncolliding leg volume without exposing its bottom to floor round-off.
	_legs.size = Vector3(bounds.size.x, bounds.size.y - margin, bounds.size.z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _legs
	query.transform = frame * Transform3D(Basis.IDENTITY, bounds.get_center() + Vector3.UP * margin * 0.5)
	query.collision_mask = body.collision_mask
	var excluded: Array[RID] = [body.get_rid()]
	# The optional exclusion is a validated single box, never a batched
	# collider or an arbitrary terrain part. Physical body sweeps still
	# include it and all other obstacles.
	if tread.is_valid():
		excluded.append(tread)
	query.exclude = excluded
	var space := body.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.motion = motion
	return space.cast_motion(query)[0] >= 0.99999

func _plan_from_edge(body: CharacterBody3D, frame: Transform3D, bounds: AABB, forward: Vector3, stride: float, unit: float, config: HumanoidConfig) -> Dictionary:
	var physical_frame := body.global_transform
	var bottom := _sole(frame, bounds)
	var legacy := config.float_value("GroundController.StepHeight") * unit
	var margin := config.float_value("Motion.SafeMargin") * unit
	# Decline nondefault authored profiles instead of changing their cap.
	if not is_equal_approx(legacy, unit):
		return {}
	var nominal_leg: Vector3 = config.value("R6.Left Leg.Size")
	# Do not grant unmeasured taller-rig headroom. Smaller rigs still use
	# their own actual collision-leg height and maps use their own stud scale.
	var cap := REFERENCE_RISE * minf(unit, bounds.size.y * frame.basis.y.length() / maxf(nominal_leg.y, 0.01))
	if legacy + margin >= cap:
		return {}
	var edge_origin := bottom + Vector3.UP * (legacy + 0.5 * margin)
	# Every allowed face is aligned at least FACE_ALIGNMENT, and its
	# footprint radius is at most this horizontal half-diagonal. Nothing
	# farther than the upcoming stride can enter the plan this tick.
	var half_diagonal := 0.5 * Vector2(bounds.size.x * frame.basis.x.length(),
		bounds.size.z * frame.basis.z.length()).length()
	var reach := stride + (half_diagonal + 2.0 * margin) / FACE_ALIGNMENT
	var edge := _ray(body, edge_origin, edge_origin + forward * reach)
	if edge.is_empty() or not is_instance_valid(edge.collider) or not edge.collider is CollisionObject3D:
		return {}
	var face: Vector3 = edge.normal
	if absf(face.y) > 0.035 or -face.dot(forward) < FACE_ALIGNMENT:
		return {}
	var wall := edge.collider as CollisionObject3D
	if not _anchored(wall, wall.global_transform):
		return {}
	var owners := wall.get_shape_owners()
	if owners.size() != 1:
		return {}
	var owner := int(owners[0])
	if wall.shape_owner_get_shape_count(owner) != 1 or wall.shape_find_owner(int(edge.shape)) != owner:
		return {}
	var box := wall.shape_owner_get_shape(owner, 0) as BoxShape3D
	if box == null or wall.is_shape_owner_disabled(owner):
		return {}
	var shape_frame := wall.global_transform * wall.shape_owner_get_transform(owner)
	# For an upright authored box the top height is exact from its shape,
	# so a held tall wall does not cause a new downward/profile probe each tick.
	if is_zero_approx(shape_frame.basis.x.y) and is_zero_approx(shape_frame.basis.z.y):
		var geometric_rise := shape_frame.origin.y + absf(shape_frame.basis.y.y) * box.size.y * 0.5 - bottom.y
		if geometric_rise <= legacy + margin or geometric_rise > cap + margin:
			return {}
	var along := -face.dot(forward)
	var radius := _radius(frame.basis, bounds, face)
	var from_face := (bottom - Vector3(edge.position)).dot(face)
	var before := from_face - radius * CONTACT_FRACTION
	# Enter only when this tick reaches the effective leading foot. A
	# character already beyond the face cannot claim support retroactively.
	var needs_boot := before > stride * along + margin
	# Do not start motion speculatively: a fallback may arm only when the
	# ordinary stride reaches the complete sole face. Its actual lift is
	# gated later by a physically travelled prefix and the same-RID rays.
	if from_face < 0.0 or (needs_boot and (from_face < radius - margin or from_face - radius > stride * along + margin)):
		return {}
	if needs_boot and edge.rid == _boot_latch:
		return {}
	var deck_run := forward * (((bottom - Vector3(edge.position)).dot(face) + _radius(frame.basis, bounds, face) + 3.0 * margin) / along)
	var deck := bottom + deck_run
	var top := _ray(body, deck + Vector3.UP * (cap + 2.0 * margin), deck + Vector3.UP * legacy)
	if top.is_empty() or top.rid != edge.rid or top.shape != edge.shape or Vector3(top.normal).y < 0.9995:
		return {}
	var rise := Vector3(top.position).y - bottom.y
	if rise <= legacy + margin or rise > cap + margin :
		return {}
	var floor := _ray(body, bottom + Vector3.UP * 0.06 * unit, bottom - Vector3.UP * 0.10 * unit)
	if floor.is_empty() or not is_instance_valid(floor.collider) or not floor.collider is CollisionObject3D:
		return {}
	var base := floor.collider as CollisionObject3D
	if Vector3(floor.normal).y < 0.9995 or not _anchored(base, base.global_transform):
		return {}
	# Prove the deck is wide/deep enough to stand on, not a rail/corner,
	# and that the existing floor joins the front lip instead of a gap.
	for offset in [Vector2(-1,-1), Vector2(-1,1), Vector2(1,-1), Vector2(1,1)]:
		var corner: Vector3 = deck + frame.basis.x * bounds.size.x * 0.48 * offset.x + frame.basis.z * bounds.size.z * 0.48 * offset.y
		corner.y = Vector3(top.position).y
		var witness := _ray(body, corner + Vector3.UP * 0.03 * unit, corner - Vector3.UP * 0.03 * unit)
		if witness.is_empty() or witness.rid != top.rid or witness.shape != top.shape or Vector3(witness.normal).y < 0.9995:
			return {}
	var lip := Vector3(edge.position) + face * 3.0 * margin
	lip.y = Vector3(floor.position).y
	for t in [0.30, 0.60, 1.0]:
		var approach := Vector3(floor.position).lerp(lip, float(t))
		var join := _ray(body, approach + Vector3.UP * 0.025 * unit, approach - Vector3.UP * 0.025 * unit)
		if join.is_empty() or Vector3(join.normal).y < 0.9995:
			return {}
	var raise := Vector3.UP * (rise + 2.0 * margin)
	var lifted := Transform3D(frame.basis, frame.origin + raise)
	var lifted_body := Transform3D(physical_frame.basis, physical_frame.origin + raise)
	if body.test_move(physical_frame, raise, null, margin) or body.test_move(lifted_body, deck_run, null, margin):
		return {}
	if not _foot_path_clear(body, lifted, bounds, deck_run, margin):
		return {}
	return {"floor": base, "floor_pose": base.global_transform, "wall": wall, "wall_pose": wall.global_transform,
		"owner": owner, "shape_pose": wall.shape_owner_get_transform(owner), "resource": box, "size": box.size,
		"normal": face, "point": edge.position, "y": Vector3(top.position).y, "axis": forward,
		"tread": wall.get_rid(), "shape_index": int(edge.shape), "base_y": bottom.y, "age": 0.0, "deck_boot": needs_boot, "boot_credit": 0.0}


func advance(body: CharacterBody3D, direction: Vector3, delta: float, allow: bool, config: HumanoidConfig) -> bool:
	if _boot_latch.is_valid() and (body.global_position - _boot_point).dot(_boot_normal) > _boot_release_distance:
		_boot_latch = RID()
	var planar := Vector3(body.velocity.x, 0.0, body.velocity.z) * delta
	var forward := planar.normalized()
	if (not allow or body.get_world_3d() == null or delta <= 0.0
			or forward.is_zero_approx() or forward.dot(direction) < 0.85):
		clear()
		return false
	var unit: float = body.get("world_stud_scale")
	var margin := config.float_value("Motion.SafeMargin") * unit
	if planar.length() < maxf(margin, 0.01 * unit):
		clear()
		return false
	if _plan.is_empty() and (not is_equal_approx(config.float_value("GroundController.StepHeight"), 1.0)
			or not _plain_support(body, config)):
		return false
	if not _plan.is_empty() and (not supports(body) or Vector3(_plan.axis).dot(forward) < FACE_ALIGNMENT
			or float(_plan.age) + delta > MAX_GUIDE_SECONDS):
		clear()
		return false
	var physical := body.global_transform
	var origin := physical.origin
	var frame := _contact_frame(body)
	if frame.basis.y.normalized().dot(Vector3.UP) < 0.99999 or not frame.basis.is_equal_approx(frame.basis.orthonormalized()):
		clear()
		return false
	var bounds := _bounds(body)
	if bounds.size.is_zero_approx():
		clear()
		return false
	for name_ in ["CollisionTorso", "CollisionHead"]:
		var hull := body.get_node_or_null(name_) as CollisionShape3D
		if hull == null or hull.disabled or not hull.shape is BoxShape3D:
			clear()
			return false
	if _plan.is_empty():
		_plan = _plan_from_edge(body, frame, bounds, forward, planar.length(), unit, config)
	if _plan.is_empty():
		return false
	_plan.age = float(_plan.age) + delta
	var sole := _sole(frame, bounds)
	var face: Vector3 = _plan.normal
	var inward := -forward.dot(face)
	if inward < FACE_ALIGNMENT:
		clear()
		return false
	var height := float(_plan.y) - float(_plan.base_y)
	var band := bounds.size.y * frame.basis.y.length()
	var gain := 1.0 + clampf((height - 0.875 * band) / maxf(band, margin), 0.0, 0.18)
	var half := _radius(frame.basis, bounds, face)
	var advance_span := planar.length()
	var prefix := Vector3.ZERO
	var armed := bool(_plan.deck_boot)
	var legacy := config.float_value("GroundController.StepHeight") * unit
	if armed:
		if _plan.tread == _boot_latch:
			clear()
			return false
		var d := (sole - Vector3(_plan.point)).dot(face)
		var pre := clampf((d - (half + 1.25 * margin)) / inward, 0.0, advance_span)
		prefix = forward * pre
		# This prefix travels only to the OUTSIDE of the proven face. It does
		# not exclude the selected box, any virtual rail, nor the real torso.
		if (not prefix.is_zero_approx() and (body.test_move(physical, prefix, null, margin)
				or not _foot_path_clear(body, frame, bounds, prefix, margin))):
			clear()
			return false
		physical.origin += prefix
		frame.origin += prefix
		sole = _sole(frame, bounds)
		if not _face_witness(body, frame, bounds, margin, legacy):
			clear()
			return false
		var credit := _bootstrap_clearance(body, margin)
		# A one-off, small geometry-limited lift; never extra X/Z speed.
		# The real R6 torso normally needs only ~.10 at the tallest witness.
		if credit > 0.13 * unit:
			clear()
			return false
		_plan.boot_credit = credit
		planar -= prefix
	var prior_distance := (sole - Vector3(_plan.point)).dot(face)
	var next_distance := prior_distance - planar.length() * inward
	var leading := CONTACT_FRACTION * half
	var progress := maxf(0.0, (leading - next_distance) / inward)
	# Pay back the initial contact clearance over one footprint radius, so
	# the same untravelled X/Z cannot keep adding lift and the gate stays late.
	var credit := float(_plan.boot_credit)
	var unpaid := credit * clampf(1.0 - progress / maxf(half, margin), 0.0, 1.0)
	var height_target := maxf(credit if armed else 0.0, progress * gain + unpaid)
	var target := minf(float(_plan.y) + margin * 0.25, float(_plan.base_y) + height_target)
	var rise := maxf(0.0, target - sole.y)
	const MIN_LIFT := 0.000001
	if rise <= MIN_LIFT or rise > advance_span * gain + 2.0 * margin + (credit if armed else 0.0):
		clear()
		return false
	var up := Vector3.UP * rise
	var raised := Transform3D(physical.basis, physical.origin + up)
	var foot_raised := Transform3D(frame.basis, frame.origin + up)
	if body.test_move(physical, up, null, margin) or not _foot_path_clear(body, frame, bounds, up, margin, _plan.tread):
		clear()
		return false
	var obstruction := KinematicCollision3D.new()
	if not planar.is_zero_approx() and body.test_move(raised, planar, obstruction, margin):
		if obstruction.get_collider() != _plan.wall or absf(obstruction.get_normal().y) > 0.035:
			clear()
			return false
		planar = obstruction.get_travel().slide(Vector3.UP)
	if not _foot_path_clear(body, foot_raised, bounds, planar, margin, _plan.tread):
		clear()
		return false
	if armed:
		if not prefix.is_zero_approx():
			body.move_and_collide(prefix, false, margin)
		# Confirm the actually reached pose after the ordinary, non-exempt
		# prefix, before taking even one upward bootstrap increment.
		if body.global_position.distance_to(physical.origin) > margin or not _face_witness(body, _contact_frame(body), bounds, margin, legacy):
			clear()
			return true
		_boot_latch = _plan.tread
		_boot_point = _plan.point
		_boot_normal = face
		_boot_release_distance = half + 0.25 * unit + 2.0 * margin
		_boot_serial += 1
		_plan.deck_boot = false
	body.move_and_collide(up, false, margin)
	if not planar.is_zero_approx():
		body.move_and_collide(planar, false, margin)
	var displacement := body.global_position - origin
	if absf(displacement.y - rise) > margin or displacement.slide(Vector3.UP).distance_to(prefix + planar) > 2.0 * margin:
		clear()
		return true
	if _same_deck_support(body, _contact_frame(body), bounds, margin, config):
		body.velocity.y = 0.0 # exactly the newly synthesized, completed lift
		clear()
		return true
	body.velocity.y = displacement.y / delta
	_support_frame = Engine.get_physics_frames()
	_support_pose = body.global_transform
	_support_contact_basis = _contact_frame(body).basis
	return true
