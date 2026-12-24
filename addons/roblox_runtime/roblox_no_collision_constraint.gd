extends Node
## A NoCollisionConstraint excludes a pair from the solver while keeping queries
## and touch events available on the authored BaseParts.

const GROUP := &"roblox_no_collision_constraints"
const LINKS := &"_bobux_no_collision_constraints"
const Groups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const Exceptions = preload("res://addons/roblox_runtime/roblox_collision_exceptions.gd")
const TouchContacts = preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")

var _parts: Array[Node] = [null, null]
var _refresh_pending := false
var _exception := ""
var _sensor: Area3D
var _solver_bodies: Array[PhysicsBody3D] = [null, null]


static func blocks(first: Node, second: Node, world: Node) -> bool:
	var links: Dictionary = first.get_meta(LINKS, {})
	for id in links:
		var constraint := instance_from_id(id) as Node
		if is_instance_valid(constraint) and constraint.enabled() and constraint._pair_world() == world:
			if (constraint._parts[0] == first and constraint._parts[1] == second) or (constraint._parts[0] == second and constraint._parts[1] == first):
				return true
	return false


static func refresh_part(part: Node) -> void:
	var links: Dictionary = part.get_meta(LINKS, {})
	for id in links:
		var constraint := instance_from_id(id) as Node
		if is_instance_valid(constraint): constraint.request_refresh()


static func refresh_world(world: Node) -> void:
	if not is_instance_valid(world) or not world.is_inside_tree(): return
	for constraint in world.get_tree().get_nodes_in_group(GROUP):
		if world.is_ancestor_of(constraint):
			constraint.refresh_constraint()


func enabled() -> bool:
	return bool(get_meta("Enabled", get_meta("roblox_properties", {}).get("Enabled", true)))


func _enter_tree() -> void:
	add_to_group(GROUP)
	request_refresh()


func _exit_tree() -> void:
	_set_parts(null, null)
	_clear_solver()


func request_refresh() -> void:
	if _refresh_pending: return
	_refresh_pending = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_pending = false
	if not is_inside_tree(): return
	_read_parts()
	_update_solver()


func refresh_constraint() -> void:
	if not is_inside_tree(): return
	_read_parts()
	request_refresh()


func _read_parts() -> void:
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null or engine._manifest_install_depth > 0: return
	var wrapper: Variant = engine.BobuxInstance.wrap(self)
	var first: Variant = wrapper._get(&"Part0")
	var second: Variant = wrapper._get(&"Part1")
	_set_parts(first.node if first != null else null, second.node if second != null else null)


func _set_parts(first: Node, second: Node) -> void:
	if first == _parts[0] and second == _parts[1]: return
	for old_part in _parts:
		if not is_instance_valid(old_part): continue
		var links: Dictionary = old_part.get_meta(LINKS, {})
		links.erase(get_instance_id())
		if links.is_empty(): old_part.remove_meta(LINKS)
		if old_part.tree_entered.is_connected(request_refresh):
			old_part.tree_entered.disconnect(request_refresh)
			old_part.tree_exiting.disconnect(request_refresh)
	_parts = [first, second]
	for part in _parts:
		if not is_instance_valid(part): continue
		var links: Dictionary = part.get_meta(LINKS, {})
		links[get_instance_id()] = true
		part.set_meta(LINKS, links)
		if not part.tree_entered.is_connected(request_refresh):
			part.tree_entered.connect(request_refresh)
			part.tree_exiting.connect(request_refresh)


func _pair_world() -> Node:
	if not is_inside_tree() or is_queued_for_deletion(): return null
	var world := Groups.find_world(self)
	if world == null: return null
	for part in _parts:
		if not is_instance_valid(part) or not part.is_inside_tree() or part.is_queued_for_deletion() or Groups.find_world(part) != world:
			return null
	return world


func _update_solver() -> void:
	var world := _pair_world() if enabled() else null
	var simulate: bool = world != null and world.get_meta("roblox_class") == "Workspace" and world.get_meta("bobux_network_role", "") != "client"
	if simulate and world.get_meta("_bobux_studio_workspace", false):
		simulate = bool(world.get_meta("_bobux_studio_playtest_simulating", false))
	if not simulate or _parts[0] == _parts[1] or (_anchored(_parts[0]) and _anchored(_parts[1])):
		_clear_solver()
		return
	var physics := load("res://addons/roblox_runtime/roblox_part_physics.gd")
	var first: PhysicsBody3D = physics.body_for(_parts[0], true)
	var second: PhysicsBody3D = physics.body_for(_parts[1], true)
	if first == null or second == null or first == second:
		_clear_solver()
		return
	# Godot exclusions act on whole bodies. A part pair must not suppress
	# contacts involving other members of a welded compound body.
	if _contains_other_parts(first, _parts[0]) or _contains_other_parts(second, _parts[1]):
		_clear_solver()
		return
	if _solver_bodies[0] != first or _solver_bodies[1] != second:
		_clear_solver()
		_solver_bodies = [first, second]
		_exception = Exceptions.acquire(first, second, get_instance_id())
	_update_sensor(world, first, second)


static func _anchored(part: Node) -> bool:
	return bool(part.get_meta("anchored", part.get_meta("roblox_properties", {}).get("Anchored", false)))


static func _contains_other_parts(body: PhysicsBody3D, part: Node) -> bool:
	var shape_parts: Dictionary = body.get_meta("_bobux_shape_parts", {})
	var part_id := part.get_instance_id()
	for shape_id in shape_parts:
		if int(shape_parts[shape_id]) != part_id: return true
	return false


func _clear_solver() -> void:
	Exceptions.release(_exception, get_instance_id())
	_exception = ""
	_solver_bodies = [null, null]
	_clear_sensor()


func _clear_sensor() -> void:
	if is_instance_valid(_sensor): _sensor.queue_free()
	_sensor = null


func _update_sensor(world: Node, first: PhysicsBody3D, second: PhysicsBody3D) -> void:
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	var observed := false
	for part in _parts:
		if not bool(part.get_meta("CanTouch", part.get_meta("roblox_properties", {}).get("CanTouch", true))):
			_clear_sensor()
			return
		observed = observed or engine.has_roblox_instance_event_listeners(part, "Touched") or engine.has_roblox_instance_event_listeners(part, "TouchEnded")
	_clear_sensor()
	if not observed or second.collision_layer == 0: return
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = second.collision_layer
	sensor.monitorable = false
	sensor.set_meta("bobux_runtime_generated", true)
	sensor.set_meta("bobux_visual_instance_id", _parts[0].get_instance_id())
	for owner in first.get_shape_owners():
		for i in first.shape_owner_get_shape_count(owner):
			var shape_index := first.shape_owner_get_shape_index(owner, i)
			if TouchContacts.part_for_collider(first, shape_index) != _parts[0]: continue
			var shape := CollisionShape3D.new()
			shape.shape = first.shape_owner_get_shape(owner, i)
			shape.transform = first.shape_owner_get_transform(owner)
			sensor.add_child(shape)
	if sensor.get_child_count() == 0:
		sensor.free()
		return
	TouchContacts.monitor_shapes(sensor, _accept_touch.bind(world))
	first.add_child(sensor)
	_sensor = sensor


func _accept_touch(_own_part: Node, other: Node, world: Node) -> bool:
	if other != _parts[1] or not enabled() or world != _pair_world(): return false
	if not bool(world.get_meta("TouchesUseCollisionGroups", world.get_meta("roblox_properties", {}).get("TouchesUseCollisionGroups", false))):
		return true
	var groups := Groups.for_world(world)
	return groups.collidable(Groups.part_group(_parts[0], groups), Groups.part_group(other, groups))
