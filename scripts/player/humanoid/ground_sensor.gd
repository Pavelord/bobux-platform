extends RefCounted
class_name GroundSensor

var hit_part: Object
var hit_position := Vector3.ZERO
var hit_normal := Vector3.UP
var search_distance := 0.0
var hit_distance := INF
var _last_frame := -1
var _last_transform := Transform3D.IDENTITY
var _foot := BoxShape3D.new()
var _lower_body := BoxShape3D.new()

# Rotating the rendered walk does not rotate a scripted body root. Physical
# R6 contact nevertheless needs the same heading for torso, head and all
# sweeps of the two resting (non-colliding) legs. Their bind geometry stays
# untouched. Never use an animated limb basis for this footprint.
var _contact_axis := Basis.IDENTITY
var _turn_box := BoxShape3D.new()

func _contact_frame(body: CharacterBody3D) -> Transform3D:
	return body.global_transform * Transform3D(_contact_axis, Vector3.ZERO)

func reset_contact_heading(body: CharacterBody3D) -> void:
	if _contact_axis == Basis.IDENTITY: return
	for name in ["CollisionTorso", "CollisionHead"]:
		var shape := body.get_node_or_null(name) as CollisionShape3D
		if shape != null and shape.basis.is_equal_approx(_contact_axis):
			shape.basis = Basis.IDENTITY
	_contact_axis = Basis.IDENTITY
	_last_frame = -1

func _sweep_extent(width: float, depth: float, arc: float) -> float:
	# Max(width*cos(t) + depth*sin(t)) over the entire turn, not just
	# the endpoints. A right-angle turn of a 2 x 1 box needs sqrt(5).
	var peak := minf(arc, atan2(depth, width))
	return width * cos(peak) + depth * sin(peak)

func turn_contact(body: CharacterBody3D, desired: float, config: HumanoidConfig) -> bool:
	if not is_finite(desired) or not is_instance_valid(hit_part) or hit_normal.y < 0.99999:
		return false
	# Opposite headings describe the same centered rigid box. Never
	# swing it broadside simply because the avatar turned around.
	var current := atan2(_contact_axis.z.x, _contact_axis.z.z)
	var amount := wrapf(desired - current, -PI * 0.5, PI * 0.5)
	if absf(amount) < 0.001: return false
	var root := body.global_transform
	if not root.basis.y.is_equal_approx(Vector3.UP) or not root.basis.is_equal_approx(root.basis.orthonormalized()) or root.basis.determinant() < 0.9999:
		return false
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	var head := body.get_node_or_null("CollisionHead") as CollisionShape3D
	var left := body.get_node_or_null("CollisionLeftLeg") as CollisionShape3D
	var right := body.get_node_or_null("CollisionRightLeg") as CollisionShape3D
	for child in [torso, head, left, right]:
		if child == null or not child.shape is BoxShape3D: return false
	if torso.disabled or head.disabled or not left.disabled or not right.disabled: return false
	if not torso.basis.is_equal_approx(_contact_axis) or not head.basis.is_equal_approx(_contact_axis): return false
	if not left.basis.is_equal_approx(Basis.IDENTITY) or not right.basis.is_equal_approx(Basis.IDENTITY): return false
	# Only default, centered R6 dimensions are symmetric about this pivot.
	# Leave authored sizes, offsets, inclined parents and scales alone.
	var unit: float = torso.shape.size.z
	if unit <= 0.0 or not torso.shape.size.is_equal_approx(Vector3(2,2,1)*unit) or not head.shape.size.is_equal_approx(Vector3(2,1,1)*unit): return false
	if not torso.position.is_equal_approx(Vector3(0,3,0)*unit) or not head.position.is_equal_approx(Vector3(0,4.5,0)*unit): return false
	for leg in [left, right]:
		if not leg.shape.size.is_equal_approx(Vector3(1,2,1)*unit) or not leg.position.abs().is_equal_approx(Vector3(0.5,1,0)*unit): return false
	if left.position.x * right.position.x >= 0.0: return false
	var space := body.get_world_3d().direct_space_state
	var margin := maxf(config.float_value("Motion.SafeMargin") * float(body.get("world_stud_scale")), 0.003 * unit)
	var span := Vector3.UP * (0.02 * unit + margin)
	var ray := PhysicsRayQueryParameters3D.create(root.origin + span, root.origin - span, body.collision_mask, [body.get_rid()])
	var under := space.intersect_ray(ray)
	if under.is_empty() or under.collider != hit_part or Vector3(under.normal).y < 0.99999: return false
	if absf(Vector3(under.position).y - root.origin.y) > margin: return false
	# Include legs in this guard too. An otherwise valid end pose can
	# still cut through a thin wall, a low rail or a neighboring platform.
	var from_y := margin * 2.0
	var to_y := 5.0 * unit + margin
	var size := Vector3(_sweep_extent(2.0,1.0,absf(amount))*unit + margin*2.0, to_y-from_y, _sweep_extent(1.0,2.0,absf(amount))*unit + margin*2.0)
	if not _turn_box.size.is_equal_approx(size):
		_turn_box.size = size
		_turn_box.margin = 0.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _turn_box
	query.transform = _contact_frame(body) * Transform3D(Basis.IDENTITY, Vector3.UP * (from_y + to_y) * 0.5)
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	if not space.intersect_shape(query, 1).is_empty(): return false
	var next := Basis(Vector3.UP, wrapf(current + amount, -PI * 0.5, PI * 0.5))
	torso.basis = next
	head.basis = next
	_contact_axis = next
	_last_frame = -1
	return true

func recover_spawn_overlap(body: CharacterBody3D, config: HumanoidConfig) -> bool:
	# Teleports can place the non-colliding R6 legs inside a newly built floor.
	# Only recover upward during spawn, never while jumping beside a tall wall.
	var scale_: float = body.get("world_stud_scale")
	var space := body.get_world_3d().direct_space_state
	var origin := body.global_position
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 1.95 * scale_, origin - Vector3.UP * 0.05 * scale_, body.collision_mask, [body.get_rid()])
	var hit := space.intersect_ray(query)
	if hit.is_empty() or Vector3(hit.normal).dot(Vector3.UP) < 0.65: return false
	var rise := float(hit.position.y) - origin.y + config.float_value("GroundController.GroundOffset") * scale_
	if rise <= config.float_value("Motion.SafeMargin") * scale_ or rise > 1.95 * scale_: return false
	var upward := Vector3.UP * rise
	if body.test_move(body.global_transform, upward): return false
	body.global_position += upward
	body.velocity.y = maxf(body.velocity.y, 0.0)
	return true

func sweep_lower_body(body: CharacterBody3D, motion: Vector3, config: HumanoidConfig, grounded: bool) -> Dictionary:
	if Vector2(motion.x, motion.z).length_squared() < 0.00000001 or body.get_world_3d() == null: return {}
	var bounds := AABB()
	var first := true
	for name in ["CollisionLeftLeg", "CollisionRightLeg"]:
		var leg := body.get_node_or_null(name) as CollisionShape3D
		if leg == null or not leg.shape is BoxShape3D: continue
		var box: AABB = leg.transform * AABB(-leg.shape.size * 0.5, leg.shape.size)
		bounds = box if first else bounds.merge(box)
		first = false
	if first: return {}
	var stud_scale: float = body.get("world_stud_scale")
	# Animated R6 legs need not be rigid bodies, but their resting volume must
	# not enter a tall ledge sideways. Leave low grounded steps to try_step().
	var clearance := config.float_value("GroundController.StepHeight") if grounded else config.float_value("Motion.SafeMargin")
	clearance *= stud_scale
	_lower_body.size = Vector3(bounds.size.x, maxf(0.01, bounds.size.y - clearance), bounds.size.z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _lower_body
	query.transform = _contact_frame(body) * Transform3D(Basis.IDENTITY, bounds.get_center() + Vector3.UP * clearance * 0.5)
	query.motion = motion
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	var margin := config.float_value("Motion.SafeMargin") * stud_scale
	var start := query.transform
	var first_hit := _side_hit(space, query, motion, margin)
	if first_hit.is_empty(): return {}
	var normal: Vector3 = first_hit.normal
	# Back off along the incoming ray. Pushing away perpendicular to the
	# first face can place the next sweep inside the other face at a corner.
	var fraction := float(first_hit.fraction)
	var travelled := motion * fraction
	var tangent := (motion * (1.0 - fraction)).slide(normal)
	var speed := body.velocity
	if speed.dot(normal) < 0.0:
		speed = speed.slide(normal)
	# The non-colliding legs may hit a second low rail even though the
	# torso has a clear path. Sweep only a real horizontal remainder.
	if Vector2(tangent.x, tangent.z).length_squared() >= 0.00000001:
		start.origin += travelled
		query.transform = start
		var next := _side_hit(space, query, tangent, margin)
		if not next.is_empty():
			var other: Vector3 = next.normal
			var second := float(next.fraction)
			travelled += tangent * second
			tangent = _clip_corner(motion * (1.0 - fraction) * (1.0 - second), normal, other)
			speed = _clip_corner(body.velocity, normal, other)
	return {"motion": travelled + tangent, "normal": normal, "velocity": speed}

func _side_hit(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, motion: Vector3, margin: float) -> Dictionary:
	query.margin = 0.0
	query.motion = motion
	var fractions := space.cast_motion(query)
	if fractions[0] >= 1.0: return {}
	var start := query.transform
	query.transform.origin += motion * fractions[1]
	query.motion = Vector3.ZERO
	query.margin = margin
	var hit := space.get_rest_info(query)
	if hit.is_empty() or absf(Vector3(hit.normal).dot(Vector3.UP)) > 0.5: return {}
	var normal: Vector3 = hit.normal
	var closing := -motion.dot(normal)
	if closing <= 0.000001: return {}
	# A convex cast can bracket contact inside the hit face. Refine
	# only when the actual hit point lies on our finite box at that
	# earlier fraction, not on the extension of a corner or a thin edge.
	var distance := closing * fractions[0]
	var half := 0.5 * (query.shape as BoxShape3D).size
	var to_local := start.basis.transposed()
	var point := Vector3(hit.point) - start.origin
	var gap := -point.dot(normal) - half.dot((to_local * normal).abs())
	if gap >= 0.0 and gap < distance:
		var offset := (to_local * (point - motion * (gap / closing))).abs() - half
		if offset.x <= margin and offset.y <= margin and offset.z <= margin:
			distance = gap
	return {"normal": normal, "fraction": maxf(0.0, (distance - margin) / closing)}

func _clip_corner(value: Vector3, first: Vector3, second: Vector3) -> Vector3:
	var slide := value.slide(first) if value.dot(first) < 0.0 else value
	if slide.dot(second) >= 0.0: return slide
	if value.dot(second) < 0.0:
		slide = value.slide(second)
		if slide.dot(first) >= 0.0: return slide
	# Neither single-face projection is admissible. Keep only the motion
	# along the shared edge (vertical on upright walls).
	var edge := first.cross(second).normalized()
	return edge * value.dot(edge)
func sense(body: CharacterBody3D, config: HumanoidConfig) -> bool:
	var frame := Engine.get_physics_frames()
	var frame_pose := _contact_frame(body)
	if frame == _last_frame and frame_pose == _last_transform:
		return is_instance_valid(hit_part)
	_last_frame = frame
	_last_transform = frame_pose
	var previous := hit_part
	hit_part = null
	hit_distance = INF
	var scale_: float = body.get("world_stud_scale")
	search_distance = config.float_value("GroundSensor.SearchDistance")
	var offset := config.float_value("GroundController.GroundOffset")
	if offset >= search_distance or body.get_world_3d() == null: return false
	# Query the complete sole, including a beam between its corners. This is
	# a floor sensor, not an extra capsule or animated limb collider.
	var bounds := AABB()
	var first := true
	for name in ["CollisionLeftLeg", "CollisionRightLeg"]:
		var foot := body.get_node_or_null(name) as CollisionShape3D
		if foot == null or not foot.shape is BoxShape3D: continue
		var size_: Vector3 = foot.shape.size
		var box: AABB = foot.transform * AABB(-size_ * 0.5, size_)
		bounds = box if first else bounds.merge(box)
		first = false
	if first: return false
	var thickness := config.float_value("GroundSensor.ProbeThickness") * scale_
	_foot.size = Vector3(bounds.size.x, thickness, bounds.size.z)
	# Start above a walkable step. A sweep beginning inside a raised floor
	# ignores that floor, allowing non-colliding R6 legs to sink to the torso.
	var lift := config.float_value("GroundController.StepHeight")
	var travel := search_distance + lift
	var center := Vector3(bounds.get_center().x, bounds.position.y + (offset + lift) * scale_ + thickness * 0.5, bounds.get_center().z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _foot
	query.transform = _contact_frame(body) * Transform3D(Basis.IDENTITY, center)
	query.motion = Vector3.DOWN * travel * scale_
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	var fractions := space.cast_motion(query)
	var sole := frame_pose * Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	if fractions[0] >= 1.0:
		return _confirm_contact(body, previous, sole, bounds.size, scale_, config)
	query.transform.origin += query.motion * fractions[1]
	query.motion = Vector3.ZERO
	query.margin = config.float_value("Motion.SafeMargin") * scale_
	var hit := space.get_rest_info(query)
	if hit.is_empty() or Vector3(hit.normal).dot(Vector3.UP) < cos(deg_to_rad(config.float_value("MaxSlopeAngle"))):
		if _confirm_contact(body, previous, sole, bounds.size, scale_, config):
			return true
		if not hit.is_empty() and _confirm_flat_rim(body, previous, sole, bounds.size, scale_, config, hit):
			return true
		# At a seam a sideways sole can graze the vertical face of the
		# next step. Verify the floor under the centre before discarding
		# the whole sweep. Never use the vertical face as the support.
		var tolerance := config.float_value("GroundController.GroundTolerance") * scale_
		var ray := PhysicsRayQueryParameters3D.create(sole + Vector3.UP * tolerance,
			sole - Vector3.UP * tolerance, body.collision_mask, [body.get_rid()])
		var floor_hit := space.intersect_ray(ray)
		if floor_hit.is_empty() or not floor_hit.collider is StaticBody3D or Vector3(floor_hit.normal).y < 0.99999:
			return false
		hit_part = floor_hit.collider
		hit_normal = floor_hit.normal
		hit_position = floor_hit.position
		hit_distance = offset + (sole.y - hit_position.y) / scale_
		return true
	hit_part = instance_from_id(int(hit.collider_id))
	hit_position = hit.point
	hit_normal = hit.normal
	hit_distance = fractions[0] * travel - lift
	# The safe fraction is only a bracket: it jitters, especially on sloped
	# triangles. Project the *whole* oriented sole onto the contact plane so a
	# front or side corner can support the feet even if the centre is in air.
	# Trust the sweep on near-vertical faces or a conflicting edge normal.
	if hit_normal.y >= 0.5:
		var support := 0.5 * (bounds.size.x * absf(hit_normal.dot(frame_pose.basis.x)) + bounds.size.z * absf(hit_normal.dot(frame_pose.basis.z)))
		var refined := offset + (hit_normal.dot(sole - hit_position) - support) / (hit_normal.y * scale_)
		if absf(refined - hit_distance) <= 0.2:
			hit_distance = refined
		else:
			var floor_y := sole.y + (offset - refined) * scale_
			var margin := config.float_value("Motion.SafeMargin") * scale_
			if not _edge_contact(body, hit_part, sole, bounds.size, floor_y + margin, floor_y - margin).is_empty():
				hit_distance = refined
	return hit_part != null

# In rare long sweeps the broad bracket can trail the real plane by a
# fraction of a stud. Resolve those outliers at the supporting edge, but
# never extrapolate a bevel or a nearby object's face across a gap.
func _edge_contact(body: CharacterBody3D, owner: Object, sole: Vector3, size_: Vector3, high: float, low: float) -> Dictionary:
	if not is_instance_valid(owner) or hit_normal.y < 0.5:
		return {}
	var basis := _contact_frame(body).basis
	var edge := sole - basis.x * signf(hit_normal.dot(basis.x)) * size_.x * 0.5 \
			- basis.z * signf(hit_normal.dot(basis.z)) * size_.z * 0.5
	var ray := PhysicsRayQueryParameters3D.create(Vector3(edge.x, high, edge.z), Vector3(edge.x, low, edge.z), body.collision_mask, [body.get_rid()])
	var witness := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if witness.is_empty() or witness.collider != owner or hit_normal.dot(Vector3(witness.normal)) < 0.999:
		return {}
	return witness

# If a thin triangle vanishes in the sweep's unsafe interval, a fresh
# ray can still confirm the same surface within normal contact tolerance.
# A previous hit alone never buys a frame of support over empty space.
func _confirm_contact(body: CharacterBody3D, owner: Object, sole: Vector3, size_: Vector3, scale_: float, config: HumanoidConfig) -> bool:
	if not is_instance_valid(owner):
		return false
	var tolerance := config.float_value("GroundController.GroundTolerance") * scale_
	var witness := _edge_contact(body, owner, sole, size_, sole.y + tolerance, sole.y - tolerance)
	if witness.is_empty():
		return false
	hit_part = owner
	hit_normal = witness.normal
	hit_position = witness.position
	hit_distance = config.float_value("GroundController.GroundOffset") + (sole.y - hit_position.y) / scale_
	return true

# A rotated sole can still cover the last sliver of a flat triangle when
# the contact solver chooses its vertical edge instead. That side is not a
# floor: require a fresh, upward-facing triangle on the same stationary
# mesh, strictly inside the real footprint. No hold timer or widened box.
func _confirm_flat_rim(body: CharacterBody3D, previous: Object, sole: Vector3, size_: Vector3, scale_: float, config: HumanoidConfig, side: Dictionary) -> bool:
	if _contact_axis == Basis.IDENTITY or hit_normal.y < 0.99999 or not is_zero_approx(body.velocity.y):
		return false
	if not is_instance_valid(previous) or not previous is StaticBody3D or previous is AnimatableBody3D:
		return false
	var floor_body := previous as StaticBody3D
	if int(side.collider_id) != floor_body.get_instance_id() or absf(Vector3(side.normal).y) > 0.0001:
		return false
	if not floor_body.constant_linear_velocity.is_zero_approx() or not floor_body.constant_angular_velocity.is_zero_approx():
		return false
	var margin := config.float_value("Motion.SafeMargin") * scale_
	if margin <= 0.0 or absf(hit_position.y - sole.y) > margin or absf(Vector3(side.point).y - sole.y) > margin:
		return false
	var shape_index := int(side.shape)
	var key := floor_body.shape_find_owner(shape_index)
	if floor_body.shape_owner_get_shape_count(key) != 1 or not floor_body.shape_owner_get_shape(key, 0) is ConcavePolygonShape3D:
		return false
	var basis := _contact_frame(body).basis
	if not basis.y.is_equal_approx(Vector3.UP) or not basis.is_equal_approx(basis.orthonormalized()):
		return false
	var normal := basis.transposed() * Vector3(side.normal)
	var inset := minf(margin * 0.125, 0.001 * scale_)
	var edge := sole
	if absf(normal.z) > 0.99999:
		edge -= basis.z * signf(normal.z) * maxf(0.0, size_.z * 0.5 - inset)
	elif absf(normal.x) > 0.99999:
		edge -= basis.x * signf(normal.x) * maxf(0.0, size_.x * 0.5 - inset)
	else:
		return false
	var ray := PhysicsRayQueryParameters3D.create(edge + Vector3.UP * margin, edge - Vector3.UP * margin, body.collision_mask, [body.get_rid()])
	var witness := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if witness.is_empty() or witness.collider != floor_body or int(witness.shape) != shape_index:
		return false
	if Vector3(witness.normal).y < 0.99999 or absf(Vector3(witness.position).y - hit_position.y) > margin:
		return false
	hit_part = floor_body
	hit_normal = witness.normal
	hit_position = witness.position
	hit_distance = config.float_value("GroundController.GroundOffset") + (sole.y - hit_position.y) / scale_
	return true

# Positive vertical distance by which the support plane recedes under a
# horizontal move. Only a floor-like normal is safe to project.
func projected_drop(motion: Vector3) -> float:
	if hit_normal.y < 0.5:
		return 0.0
	return maxf(0.0, (motion.x * hit_normal.x + motion.z * hit_normal.z) / hit_normal.y)

func is_grounded(config: HumanoidConfig) -> bool:
	return is_instance_valid(hit_part) and hit_distance <= config.float_value("GroundController.GroundOffset") + config.float_value("GroundController.GroundTolerance")

func sweep_landing(body: CharacterBody3D, motion: Vector3, config: HumanoidConfig) -> Dictionary:
	if motion.y >= 0.0 or body.get_world_3d() == null: return {}
	# R6's animated legs are not rigid obstacles. Their full sole nevertheless
	# needs continuous floor contact: at terminal speed one tick spans four
	# studs, longer than the resting ground sensor, and the torso can otherwise
	# stop two studs below the floor.
	var scale_: float = body.get("world_stud_scale")
	var bounds := AABB()
	var first := true
	for name in ["CollisionLeftLeg", "CollisionRightLeg"]:
		var foot := body.get_node_or_null(name) as CollisionShape3D
		if foot == null or not foot.shape is BoxShape3D: continue
		var box: AABB = foot.transform * AABB(-foot.shape.size * 0.5, foot.shape.size)
		bounds = box if first else bounds.merge(box)
		first = false
	if first: return {}
	var thickness := config.float_value("GroundSensor.ProbeThickness") * scale_
	_foot.size = Vector3(bounds.size.x, thickness, bounds.size.z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _foot
	query.transform = _contact_frame(body) * Transform3D(Basis.IDENTITY, Vector3(bounds.get_center().x, bounds.position.y + thickness * 0.5, bounds.get_center().z))
	query.motion = motion
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	var fractions := space.cast_motion(query)
	if fractions[0] >= 1.0: return {}
	query.transform.origin += motion * fractions[1]
	query.motion = Vector3.ZERO
	query.margin = config.float_value("Motion.SafeMargin") * scale_
	var hit := space.get_rest_info(query)
	if hit.is_empty() or Vector3(hit.normal).dot(Vector3.UP) < cos(deg_to_rad(config.float_value("MaxSlopeAngle"))): return {}
	return {"fraction": fractions[0], "normal": hit.normal, "collider_id": hit.collider_id,
			"start": body.global_position, "limit_y": body.global_position.y + motion.y}

# A sweep resolves Y at the impact point. If horizontal travel continued
# downhill, the final sole can be slightly above that same surface. Only
# complete a real swept impact: never reach past the original attempted Y
# or catch an unrelated lower floor at a ledge, corner or column.
func can_finish_slope(body: CharacterBody3D, landing: Dictionary, config: HumanoidConfig) -> bool:
	if not is_instance_valid(hit_part) or hit_part.get_instance_id() != int(landing.collider_id):
		return false
	if hit_normal.y < 0.5 or hit_normal.dot(Vector3(landing.normal)) < 0.999:
		return false
	var scale_: float = body.get("world_stud_scale")
	var margin := config.float_value("Motion.SafeMargin") * scale_
	var gap := (hit_distance - config.float_value("GroundController.GroundOffset")) * scale_
	var moved: Vector3 = body.global_position - Vector3(landing.start)
	var grade_drop := projected_drop(moved)
	return grade_drop > 0.0 and gap <= grade_drop + margin and body.global_position.y - gap >= float(landing.limit_y) - margin
