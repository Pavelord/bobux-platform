extends RefCounted

## BasePart:GetClosestPointOnSurface. Work in the same reflected local axes as
## the collision shapes, but in studs: no world query, no frame of physics lag.
const Dimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const Spatial := preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const Cylinder := preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const MIRROR := Vector3(1,1,-1)
const EPS := 0.000001

static func query(part: MeshInstance3D, frame: Transform3D, position: Vector3, scale: float) -> Vector3:
	var size := Dimensions.read(part, scale)
	if part.get_meta("bobux_character_part_proxy", false):
		size = part.get_meta("Size", size)
	var point := (frame.inverse() * position) * MIRROR
	var half := size * 0.5
	var kind := str(part.get_meta("roblox_class", "Part"))
	var shape := str(part.get_meta("shape_type", "Box"))
	var closest: Vector3
	if kind in ["MeshPart","PartOperation","UnionOperation","IntersectOperation","NegateOperation"]:
		var box := part.get_aabb()
		var center := box.get_center() * size / box.size.max(Vector3.ONE * EPS)
		closest = center + _mesh(part, point - center, half)
	elif kind == "WedgePart" or shape == "Wedge":
		closest = point.clamp(-half, half)
		if closest.y * half.z + closest.z * half.y > 0.0:
			var end := Vector3(closest.x, half.y, -half.z)
			closest = Geometry3D.get_closest_point_to_segment(point, end, Vector3(closest.x, -half.y, half.z))
	elif kind == "CornerWedgePart" or shape == "CornerWedge":
		# Four corners of the base and the single raised corner of the ramp.
		closest = _hull(point, PackedVector3Array([
			-half, half * Vector3(1,-1,-1), half * Vector3(1,-1,1),
			half * Vector3(-1,-1,1), half * Vector3(-1,1,1)
		]))
	elif shape in ["Sphere", "Ball"]:
		closest = point.limit_length(half.x)
	elif shape == "Cylinder":
		if Cylinder.is_mesh(part.mesh):
			var radial := _disc(Vector2(point.y,point.z), Vector2(half.y,half.z))
			closest = Vector3(clampf(point.x,-half.x,half.x), radial.x, radial.y)
		else:
			# Legacy imported Godot cylinders have their axis along local Y.
			var radial := Vector2(point.x,point.z).limit_length(maxf(half.x,half.z))
			closest = Vector3(radial.x, clampf(point.y,-half.y,half.y), radial.y)
	else:
		closest = point.clamp(-half, half)
	# In particular, interior points must not be round-tripped through the basis.
	if point.distance_squared_to(closest) <= EPS * EPS: return position
	return frame * (closest * MIRROR)

static func _disc(point: Vector2, radii: Vector2) -> Vector2:
	if is_equal_approx(radii.x, radii.y): return point.limit_length(radii.x)
	if (point / radii).length_squared() <= 1.0: return point
	# Imported non-circular cylinders: solve the constrained minimum, not a
	# radial rescale, which is not the closest point on an ellipse.
	var squares := radii * radii
	var lower := 0.0
	var upper := (point * radii).length()
	for _step in 32:
		var mid := (lower + upper) * 0.5
		if (point * radii / (squares + Vector2.ONE * mid)).length_squared() > 1.0:
			lower = mid
		else:
			upper = mid
	return point * squares / (squares + Vector2.ONE * upper)

static func _mesh(part: MeshInstance3D, point: Vector3, half: Vector3) -> Vector3:
	# Reuse the same fidelity selection (box, combined hull, or individual
	# convex pieces) as raycasts. Missing physical data has a box collider.
	var shapes := Spatial.authored_collision_shapes(part, half * 2.0)
	var closest := Vector3.INF
	for shape in shapes:
		if shape is ConvexPolygonShape3D:
			var candidate := _hull(point, shape.points)
			if candidate == point: return point
			if point.distance_squared_to(candidate) < point.distance_squared_to(closest):
				closest = candidate
	return closest if closest.is_finite() else point.clamp(-half, half)

## Distance GJK on the physical vertices. Keep a simplex of at most four
## points, with an iteration cap even on poorly conditioned imported hulls.
static func _hull(point: Vector3, vertices: PackedVector3Array) -> Vector3:
	var closest := vertices[0]
	var simplex: Array[Vector3] = [closest]
	for _step in 32:
		var delta := point - closest
		var distance := delta.length()
		if distance <= EPS: return point
		var direction := delta / distance
		var support := vertices[0]
		var maximum := support.dot(direction)
		for vertex in vertices:
			var score := vertex.dot(direction)
			if score > maximum:
				support = vertex
				maximum = score
		if direction.dot(support - closest) <= EPS or simplex.has(support): break
		simplex.append(support)
		closest = _reduce(simplex, point)
	return closest

## Project onto each candidate edge and face; drop vertices outside the
## nearest feature. A point on the inner side of all four faces is interior.
static func _reduce(simplex: Array[Vector3], point: Vector3) -> Vector3:
	var count := simplex.size()
	var closest := simplex[0]
	var best := point.distance_squared_to(closest)
	var keep: Array[Vector3] = [closest]
	for i in count:
		for j in i:
			var a := simplex[i]
			var b := simplex[j]
			var candidate := Geometry3D.get_closest_point_to_segment(point, a, b)
			var d2 := point.distance_squared_to(candidate)
			if d2 < best:
				best = d2
				closest = candidate
				keep.assign([candidate] if candidate == a or candidate == b else [a,b])
	var inside := count == 4
	for i in (4 if count == 4 else (1 if count == 3 else 0)):
		var a := simplex[i]
		var b := simplex[(i + 1) % count]
		var c := simplex[(i + 2) % count]
		var normal := (b - a).cross(c - a).normalized()
		var offset := normal.dot(point - a)
		if inside:
			var side := normal.dot(simplex[(i + 3) % count] - a)
			if absf(side) <= EPS or side * offset < 0: inside = false
		if normal == Vector3.ZERO or offset * offset >= best: continue
		var candidate := point - normal * offset
		if normal.dot((b - a).cross(candidate - a)) < 0: continue
		if normal.dot((c - b).cross(candidate - b)) < 0: continue
		if normal.dot((a - c).cross(candidate - c)) < 0: continue
		best = offset * offset
		closest = candidate
		keep = [a,b,c]
	if inside: return point
	simplex.assign(keep)
	return closest
