extends RefCounted

## Unlike WorldRoot:GetPartsInPart the old API requires a touch listener
## on a non-colliding source and only includes solid candidates.
const Spatial := preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const Queries := preload("res://addons/roblox_runtime/roblox_shape_queries.gd")
const Groups := preload("res://addons/roblox_runtime/roblox_collision_groups.gd")

static func _world(part: Node) -> Node:
	var cursor := part.get_parent()
	while cursor != null:
		if cursor.get_meta("roblox_class", "") in ["Workspace", "WorldModel"]: return cursor
		cursor = cursor.get_parent()
	return null

static func _solid(part: Node) -> bool:
	return bool(part.get_meta("can_collide", part.get_meta("roblox_properties", {}).get("CanCollide", true)))

static func _observed(part: Node) -> bool:
	var events: Dictionary = part.get_meta("_bobux_event_registry", {})
	for key in ["Touched", "TouchEnded"]:
		if events.has(key) and not events[key].connections.is_empty(): return true
	return false

static func query(part: MeshInstance3D, wrap: Callable) -> Array:
	if not part.is_inside_tree() or part.is_queued_for_deletion() or not (_solid(part) or _observed(part)): return []
	var world := _world(part)
	if world == null: return []
	var groups := Groups.for_queries(world)
	var group := Groups.part_group(part, groups)
	var bounds: AABB = part.global_transform * Spatial.bounds(part)
	var allowed := func(candidate: Node) -> bool:
		if not _solid(candidate) or _world(candidate) != world: return false
		# Adjacent box faces with no volume of intersection are not a touch.
		if not bounds.intersects(candidate.global_transform * Spatial.bounds(candidate)): return false
		return groups == null or not groups.restricted or groups.collidable(group, Groups.part_group(candidate, groups))
	var found := []
	for other in Queries.for_world(world).overlap(world, part, 0.0, 0, allowed):
		found.append(wrap.call(other))
	return found
