extends RefCounted
## Sweeps and exact overlap over the eligible collision geometry of one WorldRoot.
## The scratch space is inactive and contains only candidates from the spatial index.
const Spatial = preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const SPACE_META := &"_bobux_shape_query_space"
const MAX_IDLE_BODIES := 64

var _space := RID()
var _idle_bodies: Array[RID] = []
var _owners: Dictionary = {}
var _resources: Array[Shape3D] = []

static func for_world(world: Node) -> RefCounted:
	var existing: Variant = world.get_meta(SPACE_META, false)
	if existing is RefCounted: return existing
	var queries: RefCounted = load("res://addons/roblox_runtime/roblox_shape_queries.gd").new()
	world.set_meta(SPACE_META, queries)
	return queries

static func geometry(part: MeshInstance3D, frame: Transform3D, dimensions: Vector3) -> Dictionary:
	var shapes := Spatial.authored_collision_shapes(part, dimensions)
	if shapes.is_empty():
		shapes.append(Spatial.collision_shape(part, dimensions))
	var resources_bounds := AABB(-dimensions * 0.5, dimensions)
	return {"shapes": shapes, "frame": frame, "bounds": frame * resources_bounds}

static func part_geometry(part: MeshInstance3D) -> Dictionary:
	var pose := part.global_transform if part.is_inside_tree() else part.transform
	var box := Spatial.bounds(part)
	var size_ := (box.size * pose.basis.get_scale().abs()).max(Vector3.ONE * 0.0001)
	return geometry(part, Transform3D(pose.basis.orthonormalized(), pose * box.get_center()), size_)

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for body in _owners: PhysicsServer3D.free_rid(body)
	for body in _idle_bodies: PhysicsServer3D.free_rid(body)
	if _space.is_valid(): PhysicsServer3D.free_rid(_space)

func _prepare(world: Node, area: AABB, excluded: Node, allowed: Callable, segment: PackedVector3Array = PackedVector3Array()) -> PhysicsDirectSpaceState3D:
	if not _space.is_valid(): _space = PhysicsServer3D.space_create()
	for candidate in Spatial.candidates_in_bounds(world, area):
		if not candidate is MeshInstance3D or candidate == excluded or not candidate.is_inside_tree() or not allowed.call(candidate): continue
		var candidate_bounds: AABB = candidate.global_transform * Spatial.bounds(candidate)
		if not area.intersects(candidate_bounds): continue
		if not segment.is_empty() and candidate_bounds.grow(0.0001).intersects_segment(segment[0], segment[1]) == null: continue
		var item := part_geometry(candidate)
		var body: RID
		if _idle_bodies.is_empty():
			body = PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		else:
			body = _idle_bodies.pop_back()
		for shape: Shape3D in item.shapes:
			_resources.append(shape)
			PhysicsServer3D.body_add_shape(body, shape.get_rid())
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, item.frame)
		PhysicsServer3D.body_set_space(body, _space)
		_owners[body] = candidate
	return PhysicsServer3D.space_get_direct_state(_space)

func _reset() -> void:
	for body: RID in _owners:
		if _idle_bodies.size() < MAX_IDLE_BODIES:
			PhysicsServer3D.body_set_space(body, RID())
			PhysicsServer3D.body_clear_shapes(body)
			_idle_bodies.append(body)
		else:
			PhysicsServer3D.free_rid(body)
	_owners.clear()
	_resources.clear()

# Only imported solid Terrain has this generated body. Never treat a helper
# or an unrelated StaticBody3D as an Instance just because a ray touched it.
static func _terrain_owner(world: Node, body: StaticBody3D) -> Node:
	if body == null or not body.is_in_group(&"bobux_imported_solid_terrain") or body.is_queued_for_deletion():
		return null
	var terrain := body.get_parent()
	if terrain == null or terrain.is_queued_for_deletion() or terrain.get_parent() != world:
		return null
	if terrain.get_meta("roblox_class", "") != "Terrain" or terrain.get_meta("bobux_terrain_status", "") != "solid_cells_preview":
		return null
	return terrain if body.get_meta("bobux_runtime_generated", false) and body.collision_layer != 0 else null


static func _terrain_material(shape: CollisionShape3D) -> String:
	if shape == null or shape.disabled or shape.shape == null or shape.is_queued_for_deletion() or not shape.get_meta("bobux_runtime_generated", false):
		return ""
	return str(shape.get_meta("bobux_terrain_material", ""))


static func terrain_ray_hit(world: Node, hit: Dictionary) -> Dictionary:
	var body := hit.get("collider") as StaticBody3D
	var terrain := _terrain_owner(world, body)
	var index := int(hit.get("shape", -1))
	if terrain == null or index < 0:
		return {}
	var owner := body.shape_owner_get_owner(body.shape_find_owner(index)) as CollisionShape3D
	var material := _terrain_material(owner)
	return {"part": terrain, "material": material} if not material.is_empty() else {}


# Include filters can skip a nearer ordinary Part. Reuse its existing query
# space so the closest eligible part or solid wins, without casting twice or
# copying voxels. Scratch shape indices can differ from the live body's.
func _add_ray_terrain(world: Node, start: Vector3, finish: Vector3, allowed: Callable) -> Dictionary:
	var materials := {}
	if not world.is_inside_tree() or world.get_meta("roblox_class", "") == "WorldModel":
		return materials
	for item in world.get_tree().get_nodes_in_group(&"bobux_imported_solid_terrain"):
		var source := item as StaticBody3D
		var terrain := _terrain_owner(world, source)
		if terrain == null or not allowed.call(terrain):
			continue
		var frame := source.global_transform
		var body := RID()
		var slots: Array[String] = []
		for child in source.get_children():
			var collider := child as CollisionShape3D
			var material := _terrain_material(collider)
			if material.is_empty():
				continue
			var shape := collider.shape
			if shape is BoxShape3D:
				var bounds: AABB = (frame * collider.transform) * AABB(-shape.size * 0.5, shape.size)
				if bounds.grow(0.0001).intersects_segment(start, finish) == null:
					continue
			if not body.is_valid():
				if _idle_bodies.is_empty():
					body = PhysicsServer3D.body_create()
					PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
				else:
					body = _idle_bodies.pop_back()
			_resources.append(shape)
			PhysicsServer3D.body_add_shape(body, shape.get_rid(), collider.transform)
			slots.append(material)
		if body.is_valid():
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, frame)
			PhysicsServer3D.body_set_space(body, _space)
			_owners[body] = terrain
			materials[body] = slots
	return materials


func ray(world: Node, start: Vector3, finish: Vector3, allowed: Callable) -> Dictionary:
	var area := AABB(start.min(finish), (finish - start).abs()).grow(0.001)
	var state := _prepare(world, area, null, allowed, PackedVector3Array([start, finish]))
	var terrain_slots := _add_ray_terrain(world, start, finish, allowed)
	var hit := state.intersect_ray(PhysicsRayQueryParameters3D.create(start, finish)) if not _owners.is_empty() else {}
	if not hit.is_empty():
		hit["part"] = _owners.get(hit.rid)
		if terrain_slots.has(hit.rid):
			hit["terrain_material"] = terrain_slots[hit.rid][int(hit.shape)]
	_reset()
	return hit

func cast(world: Node, shapes: Array[Shape3D], frame: Transform3D, bounds: AABB, motion: Vector3, margin: float, excluded: Node, allowed: Callable) -> Dictionary:
	var finish_bounds := AABB(bounds.position + motion, bounds.size)
	var state := _prepare(world, bounds.merge(finish_bounds).grow(margin + 0.001), excluded, allowed)
	var result := {}
	if not _owners.is_empty():
		var params := PhysicsShapeQueryParameters3D.new()
		params.transform = frame
		var initially_overlapping: Array[RID] = []
		for shape in shapes:
			_configure_sweep_shape(params, shape, margin)
			for entry in state.intersect_shape(params, _resources.size()):
				if not initially_overlapping.has(entry.rid): initially_overlapping.append(entry.rid)
		params.exclude = initially_overlapping
		for shape in shapes:
			_configure_sweep_shape(params, shape, margin)
			var hit := _cast_single(state, params, frame, motion)
			if not hit.is_empty() and (result.is_empty() or float(hit.distance) < float(result.distance)): result = hit
	_reset()
	return result

func _configure_sweep_shape(params: PhysicsShapeQueryParameters3D, shape: Shape3D, margin: float) -> void:
	if margin > 0.0 and shape is SphereShape3D:
		# Godot applies query margin at the contact check but does not sweep
		# the wider volume. For spheres the inflated geometry is exact.
		var sphere := SphereShape3D.new()
		sphere.radius = shape.radius + margin
		params.shape = sphere
		params.margin = 0.0
		return
	params.shape = shape
	params.margin = margin

func _cast_single(state: PhysicsDirectSpaceState3D, params: PhysicsShapeQueryParameters3D, frame: Transform3D, motion: Vector3) -> Dictionary:
	params.transform = frame
	params.motion = motion
	var fractions := state.cast_motion(params)
	if fractions.size() != 2: return {}
	params.motion = Vector3.ZERO
	var distance := motion.length()
	var low := maxf(0.0, float(fractions[0]) - params.margin / distance)
	var high := float(fractions[1])
	var rest := _rest_at(state, params, frame, motion, high)
	if rest.is_empty():
		high = minf(1.0, high + 0.001 / distance)
		rest = _rest_at(state, params, frame, motion, high)
	# Some backends report a comparatively coarse unsafe fraction. Refine the
	# bracket to sub-millistud order without stepping the gameplay physics world.
	if rest.is_empty(): return {}
	for _iteration in 14:
		if (high - low) * distance < 0.00005: break
		var middle := (low + high) * 0.5
		var contact := _rest_at(state, params, frame, motion, middle)
		if contact.is_empty():
			low = middle
		else:
			high = middle
			rest = contact
	return {"part": _owners.get(rest.rid), "position": rest.point, "normal": rest.normal, "distance": high * distance}

func _rest_at(state: PhysicsDirectSpaceState3D, params: PhysicsShapeQueryParameters3D, frame: Transform3D, motion: Vector3, fraction: float) -> Dictionary:
	params.transform = Transform3D(frame.basis, frame.origin + motion * fraction)
	return state.get_rest_info(params)

func overlap(world: Node, source: MeshInstance3D, tolerance: float, max_parts: int, allowed: Callable) -> Array[Node]:
	var item := part_geometry(source)
	var state := _prepare(world, item.bounds.grow(tolerance + 0.001), source, allowed)
	var result: Array[Node] = []
	if not _owners.is_empty():
		var params := PhysicsShapeQueryParameters3D.new()
		params.transform = item.frame
		params.margin = tolerance
		var found := {}
		for shape: Shape3D in item.shapes:
			params.shape = shape
			for entry in state.intersect_shape(params, _resources.size()):
				var part: Node = _owners[entry.rid]
				if found.has(part): continue
				found[part] = true
				result.append(part)
				if max_parts > 0 and result.size() == max_parts: break
			if max_parts > 0 and result.size() == max_parts: break
	_reset()
	return result
