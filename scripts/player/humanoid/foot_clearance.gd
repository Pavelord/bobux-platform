extends RefCounted
## A visual R6 ankle/hip shim only: no collider, Humanoid or camera changes.
## A rigid leg's rectangular toe can cross the support even though its static
## sole sensor is grounded. Measure the rotated mesh rather than changing the
## body height or treating the animated limb as another physics collider.
const FLAT_LIMIT := 0.24
const SLOPE_ALLOWANCE := 0.36
const MIN_LIFT_STUDS := 0.001

# The authority samples its two rigid limbs serially in the physics tick.
# Reuse the shape instead of allocating a PhysicsServer RID on every step.
static var _probe := BoxShape3D.new()

static func lift(mesh: MeshInstance3D, plane_point: Vector3, normal: Vector3, stud_scale: float) -> float:
	var primary := _primary_lift(mesh, plane_point, normal, stud_scale)
	if normal.y < 0.99999 or mesh == null or mesh.mesh == null or stud_scale <= 0.0 or not Engine.is_in_physics_frame():
		return primary
	var body := mesh.owner as CharacterBody3D
	if body == null or not body.is_inside_tree():
		return primary
	var frame := mesh.global_transform
	var unit := minf(frame.basis.y.length(), stud_scale * 1.6)
	if unit <= 0.0 or absf(frame.basis.determinant()) < 1e-8:
		return primary
	var bounds := mesh.mesh.get_aabb()
	var depth := (bounds.size * 0.5).dot((frame.basis.transposed() * Vector3.UP).abs()) - ((frame * bounds.get_center()).y - plane_point.y)
	return _tread_pose(mesh,body,plane_point.y,stud_scale,unit,depth,primary)

# A rigid R6 leg has no knee. On a steep, confirmed support plane, merely
# raising its hip can exceed the torso's attachment range. Keep the original
# gait and solve for the closest safe pitch instead, only when the existing
# physical-contact correction actually reaches its bound. This is a cosmetic
# constraint; it never changes the body's sensor, collision or velocity.
static func constrain_grounded_pitch(pivot: Node3D, mesh: MeshInstance3D, point: Vector3, normal: Vector3, stud_scale: float, lift: float) -> float:
	if normal.y < 0.65 or normal.y >= 0.99999 or mesh.get_parent() != pivot:
		return lift
	var unit := minf(mesh.global_basis.y.length(), stud_scale * 1.6)
	var raw := pivot.rotation
	if unit <= 0.0 or absf(mesh.global_basis.determinant()) < 1e-8 or absf(raw.y) > 0.002 or absf(raw.z) > 0.002:
		return lift
	var limit := _support_limit(mesh.global_transform, mesh.mesh.get_aabb(), normal, unit)
	if lift < limit - 0.002 * unit:
		return lift # no actual contact at the cap, e.g. toe beyond a ledge
	var bounds := mesh.mesh.get_aabb()
	var points := PackedVector3Array()
	if mesh.mesh is ArrayMesh and mesh.mesh.get_surface_count() == 1 and mesh.mesh.surface_get_array_len(0) <= 256:
		points = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var scale := pivot.scale
	var parent := pivot.get_parent() as Node3D
	if parent == null:
		return lift
	var frame := parent.global_transform
	var home := pivot.position
	var actual := _plane_depth(bounds, mesh.global_transform, point, normal, points)
	if actual <= lift + 0.001 * unit:
		return lift
	# Find the nearest feasible pitch, not necessarily neutral: on a steep
	# diagonal the bind pose can be more embedded than a raised toe.
	var best := raw.x
	var best_clearance := actual - lift
	var best_change := INF
	for i in 17:
		var pitch := raw.x + (float(i - 8) / 8.0) * 0.40
		if absf(pitch) > maxf(absf(raw.x), 0.80): continue
		var basis := Basis(Vector3.RIGHT, pitch).scaled_local(scale)
		var candidate := frame * Transform3D(basis, home) * mesh.transform
		var depth := _plane_depth(bounds, candidate, point, normal, points)
		var allowance := _support_limit(candidate, bounds, normal, unit)
		var clearance := maxf(0.0, depth - allowance + 0.001 * unit)
		var change := absf(pitch - raw.x)
		if clearance < best_clearance - 0.0001 * unit or (clearance <= best_clearance + 0.0001 * unit and change < best_change):
			best = pitch
			best_change = change
			best_clearance = clearance
	if is_equal_approx(best, raw.x):
		return lift
	pivot.rotation.x = best
	# Re-confirm finite support at the constrained pose; the old contact may
	# have been a toe outside the new footprint. Revert if it disappeared.
	var fitted := _primary_lift(mesh, point, normal, stud_scale)
	if fitted <= 0.0:
		pivot.rotation = raw
		return lift
	return fitted


static func _support_limit(frame: Transform3D, bounds: AABB, normal: Vector3, unit: float) -> float:
	var grade := Vector2(normal.x, normal.z).length() / normal.y
	# Preserve the flat/shallow pose. For the steep approach alone, use more
	# of the available hip attachment, never beyond its measured .70-stud
	# visual envelope or past the side of the rotated rigid leg.
	var cap := (FLAT_LIMIT + SLOPE_ALLOWANCE * minf(1.0, grade) + 0.10 * smoothstep(0.75, 1.0, grade)) * unit
	var inward := frame.basis.inverse() * Vector3.UP
	for axis in [0, 2]:
		if absf(inward[axis]) > 0.0001:
			cap = minf(cap, bounds.size[axis] * 0.49 / absf(inward[axis]))
	return cap


static func _plane_depth(bounds: AABB, frame: Transform3D, point: Vector3, normal: Vector3, points: PackedVector3Array) -> float:
	var local_normal := frame.basis.transposed() * normal
	if points.is_empty():
		return ((bounds.size * 0.5).dot(local_normal.abs()) - normal.dot(frame * bounds.get_center() - point)) / normal.y
	var low := INF
	for vertex in points:
		low = minf(low, local_normal.dot(vertex))
	return (-low - normal.dot(frame.origin - point)) / normal.y


# Replicas render their own gait from network state; no motor/sensor runs
# on a receiver. Use only nearby, collision-verified world surface witnesses
# at the actual foot pose. Never use the remote body's disabled collision
# mask, change network state, or perform a full authority shape sweep.
static func remote_lift(mesh: MeshInstance3D, body: CharacterBody3D, mask: int, stud_scale: float) -> float:
	if mesh == null or mesh.mesh == null or not Engine.is_in_physics_frame() or not body.is_inside_tree():
		return 0.0
	var frame := mesh.global_transform
	var unit := minf(frame.basis.y.length(), stud_scale * 1.6)
	if unit <= 0.0 or absf(frame.basis.determinant()) < 1e-8:
		return 0.0
	var bounds := mesh.mesh.get_aabb()
	var half := bounds.size * 0.5
	var center := frame * bounds.get_center()
	var tip := center - frame.basis * (half * (frame.basis.transposed() * Vector3.UP).sign())
	var top_y := minf(tip.y + 0.75 * unit, body.global_position.y + 0.72 * unit)
	if top_y <= tip.y:
		return 0.0
	var space := body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(tip.x,top_y,tip.z),tip - Vector3.UP * 0.006 * unit,mask,[body.get_rid()])
	var hit := space.intersect_ray(ray)
	if not _solid(body, hit):
		return 0.0
	var normal := Vector3(hit.normal)
	var depth := maxf(0.0, Vector3(hit.position).y - tip.y)
	# A sloped top can meet a different extreme from the lowest toe.
	# Verify that point too, but only on this witnessed surface.
	if normal.y < 0.99999:
		var uphill := center - frame.basis * (half * (frame.basis.transposed() * normal).sign())
		var upper := minf(uphill.y + 0.75 * unit, body.global_position.y + 0.72 * unit)
		if upper > uphill.y:
			ray.from = Vector3(uphill.x, upper, uphill.z)
			ray.to = uphill - Vector3.UP * 0.006 * unit
			var witness := space.intersect_ray(ray)
			if _solid(body, witness) and witness.rid == hit.rid and witness.shape == hit.shape and Vector3(witness.normal).dot(normal) > 0.99:
				depth = maxf(depth, Vector3(witness.position).y - uphill.y)
	return minf(depth, _support_limit(frame, bounds, normal, unit)) if depth > MIN_LIFT_STUDS * unit else 0.0


# The motor may already have a valid collision heading while the rendered
# body is still turning toward it. If the intermediate torso volume actually
# intersects a wall/slab, use the closest clear yaw within that same turn.
# The body, camera, collision shape and input direction remain unchanged.
static var _turn_visual_box := BoxShape3D.new()
static func constrain_visual_heading(body: CharacterBody3D, visual: Node3D, torso: CollisionShape3D, stud_scale: float) -> void:
	if torso == null or not torso.shape is BoxShape3D or torso.disabled or not Engine.is_in_physics_frame():
		return
	var desired := visual.rotation.y
	var clear_yaw := desired + wrapf(torso.rotation.y - desired, -PI * 0.5, PI * 0.5)
	if absf(clear_yaw - desired) < 0.012:
		return
	var size: Vector3 = torso.shape.size - Vector3.ONE * (0.012 * stud_scale)
	if size[size.min_axis_index()] <= 0.0: return
	if not _turn_visual_box.size.is_equal_approx(size):
		_turn_visual_box.size = size
		_turn_visual_box.margin = 0.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _turn_visual_box
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	query.transform = body.global_transform * Transform3D(Basis(Vector3.UP,desired),torso.position)
	if not _any_world_overlap(body,space,query):
		return
	query.transform = body.global_transform * Transform3D(Basis(Vector3.UP,clear_yaw),torso.position)
	if _any_world_overlap(body,space,query):
		return # neither pose is clear; do not fake an arbitrary translation
	var lo := 0.0
	var hi := 1.0
	for step in 7:
		var mid := (lo + hi) * 0.5
		var candidate := lerpf(clear_yaw,desired,mid)
		query.transform = body.global_transform * Transform3D(Basis(Vector3.UP,candidate),torso.position)
		if _any_world_overlap(body,space,query):
			hi = mid
		else:
			lo = mid
	visual.rotation.y = lerpf(clear_yaw,desired,lo)


static func _any_world_overlap(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D) -> bool:
	for hit in space.intersect_shape(query,6):
		if _allowed(body,hit):
			return true
	return false


# A floating deck can cut a non-colliding R6 leg even though the physical
# torso has correctly stopped at its side. Test the actual posed leg hull,
# and constrain only the offending visual gait angle. Normally this costs
# one local overlap query; the candidate search runs only on a real hit.
static func constrain_obstacle_pitch(pivot: Node3D, mesh: MeshInstance3D, raw: Transform3D, point: Vector3, normal: Vector3, support: Object, stud_scale: float) -> void:
	if mesh.get_parent() != pivot or absf(pivot.rotation.x) < 0.015 or normal.y < 0.65:
		return
	var body := mesh.owner as CharacterBody3D
	if body == null or not Engine.is_in_physics_frame(): return
	var frame := mesh.global_transform
	var unit := minf(frame.basis.y.length(), stud_scale * 1.6)
	if unit <= 0.0 or absf(frame.basis.determinant()) < 1e-8: return
	var bounds := mesh.mesh.get_aabb()
	var scale := frame.basis.get_scale().abs()
	var size := bounds.size * scale
	if size[size.min_axis_index()] <= 0.0: return
	var shape := _foot_shape(mesh.mesh,scale)
	if shape == null: return
	if shape is BoxShape3D:
		if not shape.size.is_equal_approx(size):
			shape.size = size
			shape.margin = 0.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	if not _posed_obstruction(body,space,query,frame,bounds,support,unit):
		return
	var parent := pivot.get_parent() as Node3D
	if parent == null: return
	var original_pitch := pivot.rotation.x
	var parent_frame := parent.global_transform
	var local_scale := raw.basis.get_scale()
	var points := PackedVector3Array()
	if mesh.mesh is ArrayMesh and mesh.mesh.get_surface_count() == 1 and mesh.mesh.surface_get_array_len(0) <= 256:
		points = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# First approximate the nearest clear pitch toward bind. If a very
	# shallow slab crosses the remaining hip edge, try the opposite swing
	# within the stock range before giving up; never stretch the limb.
	for i in 16:
		var pitch := original_pitch * (1.0 - float(i + 1) / 8.0)
		var candidate := Transform3D(Basis(Vector3.RIGHT,pitch).scaled_local(local_scale),raw.origin)
		var pose := parent_frame * candidate * mesh.transform
		var lift := maxf(0.0,_plane_depth(bounds,pose,point,normal,points))
		if lift > _support_limit(pose,bounds,normal,unit) + 0.001 * unit:
			continue
		pose.origin += Vector3.UP * lift
		if _posed_obstruction(body,space,query,pose,bounds,support,unit):
			continue
		pivot.transform = candidate
		pivot.global_position += Vector3.UP * lift
		return


static func _posed_obstruction(body: CharacterBody3D, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, frame: Transform3D, bounds: AABB, support: Object, unit: float) -> bool:
	# Clear the floor's numerical tolerance without expanding or moving the
	# rendered mesh itself. A non-support or a real lateral contact remains.
	query.transform = Transform3D(frame.basis.orthonormalized(),frame * bounds.get_center() + Vector3.UP * 0.006 * unit)
	for hit in space.intersect_shape(query,6):
		if not _allowed(body,hit): continue
		if hit.collider == support:
			var rest := space.get_rest_info(query)
			if rest.is_empty() or rest.rid != hit.rid or Vector3(rest.normal).y >= 0.65:
				continue
		return true
	return false


static func _primary_lift(mesh: MeshInstance3D, plane_point: Vector3, normal: Vector3, stud_scale: float) -> float:
	if mesh == null or mesh.mesh == null or normal.y < 0.65 or stud_scale <= 0.0:
		return 0.0
	var bounds := mesh.mesh.get_aabb()
	var frame := mesh.global_transform
	var half := bounds.size * 0.5
	# Support function of the transformed box. Equivalent to checking all
	# eight corners against this slope, without allocating per frame.
	var local_normal := frame.basis.transposed() * normal
	var extent := half.dot(local_normal.abs())
	var center := frame * bounds.get_center()
	var depth := (extent - normal.dot(center - plane_point)) / normal.y
	var unit := minf(frame.basis.y.length(), stud_scale * 1.6) # max height 8 / default 5
	if unit <= 0.0 or depth <= MIN_LIFT_STUDS * unit or absf(frame.basis.determinant()) < 1e-8:
		return 0.0
	# Scale the bound with the avatar, not only the map. The uphill toe
	# reaches farther through the support when the forward leg swings.
	var limit := _support_limit(frame, bounds, normal, unit)
	var body := mesh.owner as CharacterBody3D
	if body == null or not body.is_inside_tree() or not Engine.is_in_physics_frame():
		return 0.0
	# Confirm this extremum actually sits over the support. The normal
	# tells us which toe/heel would reach the infinite plane first; a ray
	# avoids losing shallow contacts to a convex sweep's tolerance.
	var tip := center - frame.basis * (half * local_normal.sign())
	var travel := minf(depth, unit) + 0.05 * unit
	var space := body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(tip + Vector3.UP * travel, tip - Vector3.UP * 0.01 * unit, body.collision_mask, [body.get_rid()])
	var hit := space.intersect_ray(ray)
	if not hit.is_empty() and Vector3(hit.normal).y >= 0.65 and Vector3(hit.position).y - tip.y >= depth - 0.002 * unit:
		return minf(limit, depth)
	# Overhang: sweep the posed limb back down onto the remaining rim.
	# Empty space or a disconnected lower floor must not lift the leg.
	var size := bounds.size * frame.basis.get_scale().abs()
	if size[size.min_axis_index()] <= 0.0:
		return 0.0
	if not _probe.size.is_equal_approx(size):
		_probe.size = size
		_probe.margin = 0.0
	var start := Transform3D(frame.basis.orthonormalized(), center + Vector3.UP * travel)
	var motion := Vector3.DOWN * travel
	var excluded: Array[RID] = [body.get_rid()]
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe
	query.collision_mask = body.collision_mask
	# A sweep fraction alone does not identify a floor: a wall can touch
	# the descending toe first. Retry once without it to recover the heel.
	for attempt in 2:
		query.transform = start
		query.motion = motion
		query.margin = 0.0
		query.exclude = excluded
		var sweep := space.cast_motion(query)
		if sweep.size() != 2 or sweep[0] >= 1.0:
			return 0.0
		query.transform = Transform3D(start.basis, start.origin + motion * sweep[1])
		query.motion = Vector3.ZERO
		query.margin = 0.003 * unit
		var contact := space.get_rest_info(query)
		if contact.is_empty():
			return 0.0
		var error := absf(normal.dot(Vector3(contact.point) - plane_point)) / normal.y
		if Vector3(contact.normal).y >= 0.65 and error <= 0.025 * unit:
			var correction := minf(minf(limit, depth), (1.0 - sweep[0]) * travel)
			return correction if correction > MIN_LIFT_STUDS * unit else 0.0
		if Vector3(contact.normal).y >= 0.65 and normal.y < 0.999:
			var plateau := _plateau_lift(space, ray, mesh, plane_point, normal, contact, unit)
			if plateau > 0.0:
				return minf(depth, plateau)
		excluded.append(contact.rid)
	return 0.0

# A swing can reach the plateau a tick before the sensor leaves
# the ramp. Only accept a physically joined horizontal face, not an
# arbitrary nearby platform or a wall at the toe of a slope.
static func _plateau_lift(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, leg: MeshInstance3D, point: Vector3, normal: Vector3, contact: Dictionary, unit: float) -> float:
	var witness := Vector3(contact.point)
	var span := Vector3.UP * 0.035 * unit
	ray.from = witness + span
	ray.to = witness - span
	var top := space.intersect_ray(ray)
	if top.is_empty() or top.rid != contact.rid or Vector3(top.normal).y < 0.99999:
		return 0.0
	var plateau := Vector3(top.position)
	var ramp := normal / normal.y
	var rise := plateau.y - point.y
	var overrun := -ramp.dot(plateau - point)
	if rise < 0.0 or overrun <= 0.001 * unit:
		return 0.0
	var seam := point.lerp(plateau, rise / (rise + overrun))
	seam.y = plateau.y
	var downhill := (ramp - Vector3.UP).normalized()
	# Check both sides of the mathematical join. Reject steps, gaps and
	# the extended plane of a ramp that actually stopped short.
	for side in [-1, 1]:
		var target := seam + downhill * (0.004 * unit * float(side))
		if side > 0:
			target.y -= ramp.dot(target - seam)
		ray.from = target + span
		ray.to = target - span
		var check := space.intersect_ray(ray)
		if check.is_empty() or absf(Vector3(check.position).y - target.y) > 0.003 * unit:
			return 0.0
		if side > 0 and Vector3(check.normal).dot(normal) < 0.995:
			return 0.0
		if side < 0 and (check.rid != top.rid or Vector3(check.normal).y < 0.99999):
			return 0.0
	var frame := leg.global_transform
	var toe: Vector3
	if leg.mesh is BoxMesh:
		var bounds := leg.mesh.get_aabb()
		toe = frame * (bounds.get_center() - bounds.size * 0.5 * (frame.basis.transposed() * Vector3.UP).sign())
	elif leg.mesh is ArrayMesh:
		# The rounded R6 leg need not touch where its AABB does. Only
		# examine the small static mesh after a seam was confirmed.
		var geometry := leg.mesh as ArrayMesh
		if geometry.get_surface_count() != 1 or geometry.surface_get_array_len(0) > 256 or geometry.surface_get_array_index_len(0) > 768:
			return 0.0
		toe = Vector3.INF
		for vertex in geometry.get_faces():
			var candidate := frame * vertex
			if candidate.y < toe.y:
				toe = candidate
	else:
		return 0.0
	var depth := plateau.y - toe.y
	if depth <= MIN_LIFT_STUDS * unit or downhill.dot(toe - seam) >= 0.0:
		return 0.0
	# The real low point must still be on the witnessed plateau.
	toe.y = plateau.y
	ray.from = toe + span
	ray.to = toe - span
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.rid != top.rid or Vector3(hit.normal).y < 0.99999 or absf(Vector3(hit.position).y - plateau.y) > 0.003 * unit:
		return 0.0
	return minf(depth, FLAT_LIMIT * unit)

# The responsive foot may swing over a different tread than the one
# supporting the controller. Test the real rigid sole, including its face
# interior and the edges between its vertices. No persistent body/contact.
const TouchContacts := preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")
static var _hulls := {}

static func _foot_shape(mesh: Mesh, scale: Vector3) -> Shape3D:
	if mesh is BoxMesh:
		return _probe
	var geometry := mesh as ArrayMesh
	if geometry == null or geometry.get_surface_count() != 1 or geometry.surface_get_array_len(0) > 256:
		return null
	# R6 uses two separate rounded rigid leg meshes. Keep a small bounded
	# cache; never retain the avatar or the source mesh across map loads.
	var key := mesh.get_instance_id()
	if _hulls.has(key):
		var item: Dictionary = _hulls[key]
		if item.source.get_ref() == mesh and scale.is_equal_approx(item.scale):
			return item.shape
	var points: PackedVector3Array = geometry.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.size() < 4: return null
	var shape := ConvexPolygonShape3D.new()
	shape.margin = 0.0
	var frame := Transform3D(Basis.from_scale(scale), -mesh.get_aabb().get_center() * scale)
	shape.points = frame * points
	if _hulls.size() >= 4: _hulls.clear()
	_hulls[key] = {"source": weakref(mesh), "scale": scale, "shape": shape}
	return shape


# A box edge may cut across the middle of a foot without covering a
# vertex. Project every actual limb triangle vertically onto its finite
# top face. Projected (x,z) are coordinates on that face, y is the signed
# lift: all three vary linearly along an edge, even on a tilted tread.
static func _box_lift(mesh: MeshInstance3D, raw: Transform3D, target: Transform3D, box: BoxShape3D, floor_y: float, rise: float, unit: float) -> float:
	var axes := target.basis.orthonormalized()
	var half := box.size * target.basis.get_scale().abs() * 0.5
	var axis := 1 if absf(axes.y.y) >= 0.65 else (axes.transposed() * Vector3.UP).abs().max_axis_index()
	var normal := axes[axis] * signf(axes[axis].y)
	if normal.y < 0.65: return 0.0
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	var x := axes[u]
	var z := axes[v]
	var origin := target.origin + normal * half[axis]
	var h := origin.y - floor_y
	var span := absf(x.y) * half[u] + absf(z.y) * half[v]
	if h + span < -0.002 * unit or h - span > rise + 0.002 * unit:
		return 0.0
	var n := normal / normal.y
	var basis := Basis(x - n*x.y, -n, z - n*z.y).transposed()
	var project := Transform3D(basis, -(basis * origin)) * raw
	var vertices := project * mesh.mesh.get_faces()
	var sides := [Plane(Vector3.RIGHT,half[u]),Plane(Vector3.LEFT,half[u]),Plane(Vector3.BACK,half[v]),Plane(Vector3.FORWARD,half[v])]
	var best := 0.0
	for i in range(0,vertices.size(),3):
		var a := vertices[i]
		var b := vertices[i+1]
		var c := vertices[i+2]
		if maxf(a.y,maxf(b.y,c.y)) <= best: continue
		var lo := a.min(b).min(c)
		var hi := a.max(b).max(c)
		if lo.x > half[u] or hi.x < -half[u] or lo.z > half[v] or hi.z < -half[v]: continue
		var polygon := PackedVector3Array([a,b,c])
		for side in sides:
			polygon = Geometry3D.clip_polygon(polygon,side)
			if polygon.is_empty(): break
		for p in polygon:
			if p.y <= best: continue
			var y := h + x.y*p.x + z.y*p.z
			if y >= -0.002*unit and y <= rise + 0.002*unit: best = p.y
	return best

static func _allowed(body: CharacterBody3D, hit: Dictionary) -> bool:
	if not hit.collider is PhysicsBody3D: return false
	var obj := hit.collider as PhysicsBody3D
	if obj is CharacterBody3D or body.is_ancestor_of(obj):
		return false
	var part := TouchContacts.part_for_collider(obj, hit.shape)
	if part == null: part = obj
	var props: Dictionary = part.get_meta("roblox_properties", {})
	return bool(part.get_meta("can_collide", props.get("CanCollide", part.get_meta("CanCollide", true))))

static func _solid(body: CharacterBody3D, hit: Dictionary) -> bool:
	return not hit.is_empty() and Vector3(hit.normal).y >= 0.65 and _allowed(body,hit)

static func _adjacent_lift(mesh: MeshInstance3D, body: CharacterBody3D, plane_y: float, map_unit: float, unit: float, depth: float, primary: float, next: Transform3D) -> Vector2:
	var bounds := mesh.mesh.get_aabb()
	var frame := mesh.global_transform
	var scale := frame.basis.get_scale().abs()
	var size := bounds.size * scale
	if size[size.min_axis_index()] <= 0.0: return Vector2.ZERO
	if mesh.mesh is ArrayMesh:
		var geometry := mesh.mesh as ArrayMesh
		if geometry.get_surface_count() != 1 or geometry.surface_get_array_len(0) > 256 or geometry.surface_get_array_index_len(0) > 768:
			return Vector2.ZERO
	elif not mesh.mesh is BoxMesh: return Vector2.ZERO
	if not _probe.size.is_equal_approx(size):
		_probe.size = size
		_probe.margin = 0.0
	var space := body.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	query.shape = _band
	var center := frame * bounds.get_center()
	var rest := maxf(0.0, depth) + 0.005 * unit
	var basis := frame.basis.orthonormalized()
	var rise := minf(map_unit, unit * 1.5)
	var window := frame * bounds
	if next != frame: window = window.merge(next * bounds)
	var base := -0.006*unit if primary + 0.002*unit < depth else 0.005*unit
	window.position.y = plane_y + base
	window.size.y = rise - base + 0.01 * unit
	if not _band.size.is_equal_approx(window.size):
		_band.size = window.size
		_band.margin = 0.0
	query.transform = Transform3D(Basis.IDENTITY,window.get_center())
	var hits := space.intersect_shape(query, 4)
	if hits.is_empty(): return Vector2.ZERO
	var lift := 0.0
	var future := 0.0
	var irregular := false
	for hit in hits:
		if not _allowed(body, hit): continue
		var obj := hit.collider as PhysicsBody3D
		var owner := obj.shape_find_owner(hit.shape)
		if obj.shape_owner_get_shape_count(owner) == 1:
			var box := obj.shape_owner_get_shape(owner,0) as BoxShape3D
			if box != null:
				var pose := obj.global_transform * obj.shape_owner_get_transform(owner)
				var actual := _box_lift(mesh,frame,pose,box,plane_y,rise,unit)
				lift = maxf(lift,actual)
				if next != frame and obj is StaticBody3D and not obj is AnimatableBody3D and obj.constant_linear_velocity == Vector3.ZERO and obj.constant_angular_velocity == Vector3.ZERO:
					if absf(pose.basis.y.normalized().y) > 0.99999 and pose.origin.y + absf(pose.basis.y.y)*box.size.y*0.5 > plane_y + 0.30*unit:
						future = maxf(future,_box_lift(mesh,next,pose,box,plane_y,rise,unit))
				continue
		irregular = true
	if irregular:
		lift = maxf(lift,_cast_lift(mesh,body,space,query,center,basis,scale,rest,rise,plane_y,unit))
	if maxf(lift,future) <= 0.001*unit: return Vector2.ZERO
	var inward := frame.basis.inverse() * Vector3.UP
	var cap := 0.82 * unit
	for axis in [0,2]:
		if absf(inward[axis]) > 0.0001:
			cap = minf(cap, bounds.size[axis] * 0.49 / absf(inward[axis]))
	return Vector2(minf(lift,cap),minf(future,cap))

static func _cast_lift(mesh: MeshInstance3D, body: CharacterBody3D, space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, center: Vector3, basis: Basis, scale: Vector3, rest: float, rise: float, plane_y: float, unit: float) -> float:
	var shape := _foot_shape(mesh.mesh,scale)
	if shape == null: return 0.0
	var travel := rise + 0.04 * unit
	query.shape = shape
	query.transform = Transform3D(basis,center + Vector3.UP * (travel + rest))
	query.motion = Vector3.DOWN * travel
	var sweep := space.cast_motion(query)
	if sweep.size() != 2 or sweep[0] >= 1.0: return 0.0
	query.transform = Transform3D(basis,center + Vector3.UP * (rest + (1.0 - sweep[1]) * travel))
	query.motion = Vector3.ZERO
	query.margin = 0.003 * unit
	var contact := space.get_rest_info(query)
	if contact.is_empty(): return 0.0
	# A rim's separating normal can be oblique. Verify the touching top
	# with a short downward ray, nudged just onto that side of its edge.
	var witness := Vector3(contact.point)
	if witness.y < plane_y + 0.002 * unit or witness.y > plane_y + rise + 0.01 * unit:
		return 0.0
	var span := 0.025 * unit * Vector3.UP
	var normal := Vector3(contact.normal)
	var inset := Vector3(normal.x,0,normal.z).normalized() * 0.006 * unit
	var ray := PhysicsRayQueryParameters3D.create(witness + span - inset, witness - span - inset, body.collision_mask, [body.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.rid != contact.rid or hit.shape != contact.shape:
		ray.from = witness + span
		ray.to = witness - span
		hit = space.intersect_ray(ray)
	if not _solid(body,hit) or hit.rid != contact.rid or hit.shape != contact.shape:
		return 0.0
	return rest + (1.0 - sweep[0]) * travel

# Keep at most one previous raw pose. The prediction is used only for a
# forward-moving foot at the same ground height, never for a jump, turn
# in place or teleport. It cannot create a floor or influence the motor.
static var _last_tread := {}
static var _band := BoxShape3D.new()

static func _tread_pose(mesh: MeshInstance3D, body: CharacterBody3D, floor_y: float, stud: float, unit: float, depth: float, primary: float) -> float:
	var id := mesh.get_instance_id()
	var now := Engine.get_physics_frames()
	var frame := mesh.global_transform
	var previous: Dictionary = _last_tread.get(id,{})
	var next := frame
	var release := 0.0
	var movement := Vector3(body.velocity.x,0,body.velocity.z)
	var active := movement.length_squared() > 0.01*unit*unit and absf(body.velocity.y) < 0.05*unit
	if not previous.is_empty() and now == previous.tick+1 and absf(previous.floor_y - floor_y) < 0.005*unit and previous.mesh == mesh.mesh.get_instance_id():
		var old: Transform3D = previous.raw
		var delta := frame.origin - old.origin
		if delta.length() < 0.82*unit and absf(old.basis.determinant()) > 1e-8:
			release = previous.y - frame.origin.y - 0.33*unit
			if active and delta.dot(movement.normalized()) > 0.05*unit and absf(delta.y)<0.16*unit:
				var rotation := frame.basis * old.basis.inverse()
				if rotation.is_equal_approx(rotation.orthonormalized()) and rotation.get_rotation_quaternion().get_angle() < 0.24:
					next = Transform3D(rotation * frame.basis, frame.origin + delta)
	var lifts := _adjacent_lift(mesh, body, floor_y, stud, unit, depth, primary, next)
	var lift := maxf(primary, lifts.x)
	var anticipate := minf(0.34 * unit, lifts.y + next.origin.y - frame.origin.y - 0.30*unit)
	var target := maxf(anticipate, release if release < 0.55*unit else 0.0)
	if target > lift:
		# No soft release or advance over an edge, unsupported gap or void.
		var point := Vector3(frame.origin.x,floor_y,frame.origin.z)
		var span := Vector3.UP * 0.03*unit
		var ray := PhysicsRayQueryParameters3D.create(point+span,point-span,body.collision_mask,[body.get_rid()])
		if _solid(body,body.get_world_3d().direct_space_state.intersect_ray(ray)):
			lift = target
	if active or lift > 0.20*unit:
		if _last_tread.size() > 8: _last_tread.clear()
		_last_tread[id] = {"mesh":mesh.mesh.get_instance_id(),"tick":now,"floor_y":floor_y,"raw":frame,"y":frame.origin.y+lift}
	else: _last_tread.erase(id)
	return lift
