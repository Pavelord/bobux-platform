extends RefCounted
## Multiple Roblox features can independently exclude the same body pair.

static var _pairs: Dictionary[String, Dictionary] = {}


static func acquire(first: PhysicsBody3D, second: PhysicsBody3D, owner: int) -> String:
	var first_id := first.get_instance_id()
	var second_id := second.get_instance_id()
	var key := "%d:%d" % [mini(first_id, second_id), maxi(first_id, second_id)]
	if not _pairs.has(key):
		var add_first := not first.get_collision_exceptions().has(second)
		var add_second := not second.get_collision_exceptions().has(first)
		if add_first: first.add_collision_exception_with(second)
		if add_second: second.add_collision_exception_with(first)
		_pairs[key] = {"first": first_id, "second": second_id, "added": [add_first, add_second], "owners": {}}
	_pairs[key].owners[owner] = true
	return key


static func release(key: String, owner: int) -> void:
	if not _pairs.has(key): return
	var pair := _pairs[key]
	pair.owners.erase(owner)
	if not pair.owners.is_empty(): return
	_pairs.erase(key)
	var first := instance_from_id(pair.first) as PhysicsBody3D
	var second := instance_from_id(pair.second) as PhysicsBody3D
	if not is_instance_valid(first) or not is_instance_valid(second): return
	if pair.added[0]: first.remove_collision_exception_with(second)
	if pair.added[1]: second.remove_collision_exception_with(first)
