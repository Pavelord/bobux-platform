extends RefCounted
## A WorldRoot owns one matrix. The serialized property remains the source for
## imported, saved and replicated worlds.

const Exceptions = preload("res://addons/roblox_runtime/roblox_collision_exceptions.gd")
const DEFAULT := "Default"
const LIMIT := 32
const DATA := &"CollisionGroupData"
const CACHE := &"_bobux_collision_groups"
const SOLVER_PROFILE := &"_bobux_collision_group_solver"
const OVERFLOW_QUEUED := &"_bobux_collision_group_refresh_queued"
const OVERFLOW_LAYER := 1 << 31
const GROUP_LAYERS := 0xfffffe00
const WORLD_BODY_LAYERS := 1 | 4 | 64
const WRITES := ["RegisterCollisionGroup", "UnregisterCollisionGroup", "RenameCollisionGroup",
	"CollisionGroupSetCollidable", "CreateCollisionGroup", "RemoveCollisionGroup"]

var _owner_id := 0
var _encoded: Variant
var _names := PackedStringArray()
var _masks := PackedInt32Array()
var _ids: Dictionary[String, int] = {}
var _solver_filters: Dictionary[String, Vector2i] = {}
var _overflow := false
var _exceptions: Dictionary[String, bool] = {}
var restricted := false


func _init() -> void:
	_names.resize(LIMIT)
	_masks.resize(LIMIT)
	_defaults()


static func find_world(node: Node) -> Node:
	while is_instance_valid(node):
		if node.get_meta("roblox_class", "") in ["Workspace", "WorldModel"]:
			return node
		node = node.get_parent()
	return null


static func for_world(world: Node) -> RefCounted:
	if not is_instance_valid(world): return null
	var groups: RefCounted = world.get_meta(CACHE) if world.has_meta(CACHE) else null
	if groups == null or groups._owner_id != world.get_instance_id():
		groups = load("res://addons/roblox_runtime/roblox_collision_groups.gd").new()
		groups._owner_id = world.get_instance_id()
		world.set_meta(CACHE, groups)
	var encoded: Variant = world.get_meta("roblox_properties", {}).get(DATA)
	if not is_same(groups._encoded, encoded):
		groups._encoded = encoded
		if not groups._read(encoded):
			push_warning("Unsupported Roblox CollisionGroupData in %s. The original bytes are retained." % world.name)
	return groups


static func for_queries(world: Node) -> RefCounted:
	if not is_instance_valid(world): return null
	if world.get_meta("roblox_class", "") == "WorldModel":
		var props: Dictionary = world.get_meta("roblox_properties", {})
		if bool(world.get_meta("UseWorkspaceCollisionGroups", props.get("UseWorkspaceCollisionGroups", false))):
			var parent := world.get_parent()
			while parent != null and parent.get_meta("roblox_class", "") != "Workspace":
				parent = parent.get_parent()
			if parent == null and world.is_inside_tree():
				var engine := world.get_tree().root.get_node_or_null("LuaScriptEngine")
				if engine != null: parent = engine._resolve_workspace_node(world.get_tree().root, world)
			if parent != null: return for_world(parent)
	return for_world(world)


static func part_group(part: Node, groups: RefCounted = null) -> String:
	var props: Dictionary = part.get_meta("roblox_properties", {})
	var name_: Variant = props.get("CollisionGroup", part.get_meta("CollisionGroup", ""))
	if name_ is String and not name_.is_empty(): return name_
	if groups != null and props.has("CollisionGroupId"):
		var legacy: Variant = props.CollisionGroupId
		if legacy is int or legacy is float:
			var old_name: String = groups.name_for_id(int(legacy))
			if not old_name.is_empty(): return old_name
	return DEFAULT


func _defaults() -> void:
	_names.fill("")
	_names[0] = DEFAULT
	_masks.fill(-1)
	_ids.clear()
	_ids[DEFAULT] = 0
	_solver_filters.clear()
	_overflow = false
	restricted = false


func _read(encoded: Variant) -> bool:
	_defaults()
	if encoded == null or (encoded is String and encoded.is_empty()): return true
	var bytes := PackedByteArray()
	if encoded is Dictionary:
		var base64: Variant = encoded.get("__bobux_binary_base64", null)
		# 32 entries, 100 UTF-8 bytes per name and a seven-byte prefix.
		if not base64 is String or base64.length() > 4572: return false
		bytes = Marshalls.base64_to_raw(base64)
	elif encoded is PackedByteArray:
		bytes = encoded
	if bytes.size() < 2 or bytes[0] != 1 or bytes[1] > LIMIT: return false
	var names := {}
	var ids := {}
	var masks := {}
	var offset := 2
	for _index in bytes[1]:
		if offset + 7 > bytes.size(): return false
		var id := bytes[offset]
		var size := bytes[offset + 6]
		if id >= LIMIT or bytes[offset + 1] != 4 or size == 0 or size > 100 or offset + 7 + size > bytes.size(): return false
		var name_ := bytes.slice(offset + 7, offset + 7 + size).get_string_from_utf8()
		if name_.is_empty() or ids.has(name_) or names.has(id) or (id == 0) != (name_ == DEFAULT): return false
		names[id] = name_
		ids[name_] = id
		masks[id] = bytes.decode_s32(offset + 2)
		offset += 7 + size
	if offset != bytes.size(): return false
	for id in names:
		_names[id] = names[id]
		_ids[names[id]] = id
		_masks[id] = masks[id]
	_update_restricted()
	return true


func save(world: Node) -> void:
	var bytes := PackedByteArray([1, _ids.size()])
	for id in LIMIT:
		if _names[id].is_empty(): continue
		var name_ := _names[id].to_utf8_buffer()
		var offset := bytes.size()
		bytes.resize(offset + 7)
		bytes.encode_u8(offset, id)
		bytes.encode_u8(offset + 1, 4)
		bytes.encode_s32(offset + 2, _masks[id])
		bytes.encode_u8(offset + 6, name_.size())
		bytes.append_array(name_)
	_encoded = {"__bobux_binary_base64": Marshalls.raw_to_base64(bytes), "encoding": "base64", "byte_length": bytes.size()}
	var properties: Dictionary = world.get_meta("roblox_properties", {}).duplicate(false)
	properties[DATA] = _encoded
	world.set_meta("roblox_properties", properties)
	_update_restricted()


func _update_restricted() -> void:
	restricted = false
	for id in _ids.values():
		if _masks[id] != -1:
			restricted = true
			break
	_solver_filters.clear()
	_overflow = false
	if not restricted: return
	var registered := 0
	for id in _ids.values(): registered |= 1 << id
	# Groups with the same row can share a layer. Keep project layers 2-9
	# for characters, sensors, selection and non-solid query geometry.
	var layers := {int(_masks[0]) & registered: 1}
	var groups := _ids.duplicate()
	groups[""] = -1 # Unregistered names collide with every registered group.
	var next_bit := 9
	var group_layers := {}
	for name_ in groups:
		var id: int = groups[name_]
		var row := (int(_masks[id]) & registered) if id >= 0 else registered
		if not layers.has(row):
			layers[row] = 1 << mini(next_bit, LIMIT - 1)
			_overflow = _overflow or next_bit >= LIMIT
			next_bit += 1
		group_layers[name_] = layers[row]
	for name_ in groups:
		var allowed := int(group_layers[""])
		for target in _ids:
			if collidable(name_, target): allowed |= int(group_layers[target])
		_solver_filters[name_] = Vector2i(group_layers[name_], allowed)


func solver_filter(group: String) -> Vector2i:
	return _solver_filters.get(group, _solver_filters.get("", Vector2i.ZERO))


static func configure_body(body: PhysicsBody3D, part: Node, layer: int, mask: int) -> void:
	body.set_meta(SOLVER_PROFILE, PackedInt64Array([part.get_instance_id(), layer, mask]))
	var world := find_world(part)
	var groups := for_world(world) if world != null and world.get_meta("roblox_class", "") == "Workspace" else null
	_apply_body(body, part, layer, mask, groups)
	if groups != null and groups._overflow: _schedule_refresh(world)


static func _apply_body(body: PhysicsBody3D, part: Node, layer: int, mask: int, groups: RefCounted) -> void:
	if (layer & WORLD_BODY_LAYERS) != 0 and groups != null and groups.restricted:
		var group := part_group(part, groups)
		var filter: Vector2i = groups.solver_filter(group)
		if filter.x != 0:
			layer = (layer & ~WORLD_BODY_LAYERS) | (int(filter.x) & 0xffffffff)
			if mask != 0:
				var legacy := mask & (~WORLD_BODY_LAYERS if groups.collidable(group, DEFAULT) else ~(WORLD_BODY_LAYERS | 2))
				mask = legacy | (int(filter.y) & 0xffffffff)
	body.collision_layer = layer
	body.collision_mask = mask


static func refresh_body(body: PhysicsBody3D) -> void:
	if not is_instance_valid(body) or body.collision_layer == 0 or not body.has_meta(SOLVER_PROFILE): return
	var profile: PackedInt64Array = body.get_meta(SOLVER_PROFILE)
	var part := instance_from_id(profile[0]) as Node
	if not is_instance_valid(part): return
	configure_body(body, part, profile[1], profile[2])


static func _schedule_refresh(world: Node) -> void:
	if world.has_meta(OVERFLOW_QUEUED): return
	world.set_meta(OVERFLOW_QUEUED, true)
	refresh_world.call_deferred(world.get_instance_id())


static func refresh_world(world_id: int) -> void:
	var world := instance_from_id(world_id) as Node
	if not is_instance_valid(world) or not world.is_inside_tree(): return
	if world.has_meta(OVERFLOW_QUEUED): world.remove_meta(OVERFLOW_QUEUED)
	var groups := for_world(world)
	var by_group := {}
	for child in world.find_children("*", "PhysicsBody3D", true, false):
		if not child.has_meta(SOLVER_PROFILE) or child.collision_layer == 0: continue
		var profile: PackedInt64Array = child.get_meta(SOLVER_PROFILE)
		var part := instance_from_id(profile[0]) as Node
		if not is_instance_valid(part) or find_world(part) != world: continue
		_apply_body(child, part, profile[1], profile[2], groups)
		if groups._overflow and (profile[1] & WORLD_BODY_LAYERS) != 0:
			var name_ := part_group(part, groups)
			if not by_group.has(name_): by_group[name_] = {"active": [], "fixed": []}
			var stationary: bool = child is StaticBody3D or (child is RigidBody3D and child.freeze)
			var bucket: Array = by_group[name_].fixed if stationary else by_group[name_].active
			bucket.append(child)
	groups._update_exceptions(by_group)
	for character in world.get_tree().get_nodes_in_group("roblox_live_characters"):
		if character.has_method("refresh_roblox_collision_mask") and (int(character.get_meta("bobux_workspace_instance_id", 0)) == world_id or find_world(character) == world):
			character.refresh_roblox_collision_mask()


static func character_mask(character: Node, world: Node, legacy_mask: int) -> int:
	if world == null: return legacy_mask
	var groups := for_world(world)
	if not groups.restricted: return legacy_mask
	var root_part := character.get_node_or_null("HumanoidRootPart")
	var group := part_group(root_part, groups) if root_part != null else DEFAULT
	var filter: Vector2i = groups.solver_filter(group)
	var keep := ~WORLD_BODY_LAYERS if groups.collidable(group, DEFAULT) else ~(WORLD_BODY_LAYERS | 32)
	return (legacy_mask & keep) | (int(filter.y) & 0xffffffff)


func _update_exceptions(by_group: Dictionary) -> void:
	if by_group.is_empty() and _exceptions.is_empty(): return
	# The shared overflow layer can admit extra pairs. Exceptions correct
	# only those pairs and own only the directions added by this matrix.
	var next := {}
	var names := by_group.keys()
	for i in names.size():
		for j in range(i, names.size()):
			var first: String = names[i]
			var second: String = names[j]
			var bits := (int(solver_filter(first).x) | int(solver_filter(second).x)) & 0xffffffff
			if (bits & OVERFLOW_LAYER) == 0 or collidable(first, second): continue
			var a: Dictionary = by_group[first]
			var b: Dictionary = by_group[second]
			for a_index in a.active.size():
				var mover: PhysicsBody3D = a.active[a_index]
				for target in b.fixed: _consider_exception(next, mover, target)
				for b_index in range(a_index + 1 if i == j else 0, b.active.size()):
					_consider_exception(next, mover, b.active[b_index])
			if i != j:
				for mover in b.active:
					for target in a.fixed: _consider_exception(next, mover, target)
	for key in _exceptions:
		Exceptions.release(key, _owner_id)
	_exceptions.assign(next)


func _consider_exception(next: Dictionary, a: PhysicsBody3D, b: PhysicsBody3D) -> void:
	if ((a.collision_mask & b.collision_layer) | (b.collision_mask & a.collision_layer)) == 0: return
	var a_id := a.get_instance_id()
	var b_id := b.get_instance_id()
	var key := "%d:%d" % [mini(a_id, b_id), maxi(a_id, b_id)]
	if not _exceptions.erase(key):
		Exceptions.acquire(a, b, _owner_id)
	next[key] = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for key in _exceptions:
			Exceptions.release(key, _owner_id)


func id_for_name(name_: String) -> int:
	return _ids.get(name_, -1)


func name_for_id(id: int) -> String:
	return _names[id] if id >= 0 and id < LIMIT else ""


func rows(legacy: bool = false) -> Array:
	var result: Array = []
	for id in LIMIT:
		if _names[id].is_empty(): continue
		var row := {"name": _names[id], "mask": _masks[id]}
		if legacy: row["id"] = id
		result.append(row)
	return result


func collidable(first: String, second: String) -> bool:
	if not restricted: return true
	var a := id_for_name(first)
	var b := id_for_name(second)
	return a < 0 or b < 0 or (_masks[a] & (1 << b)) != 0


static func name_error(name_: Variant, reserved_allowed: bool = false) -> String:
	if not name_ is String or name_.is_empty(): return "Collision group requires a valid name."
	if name_.to_utf8_buffer().size() > 100: return "Collision group name length cannot exceed 100 chars"
	if not reserved_allowed and name_ == DEFAULT: return "Can not use/change the Default collision group."
	return ""


func register_group(name_: String) -> int:
	if _ids.has(name_): return _ids[name_]
	for id in range(1, LIMIT):
		if not _names[id].is_empty(): continue
		_names[id] = name_
		_masks[id] = -1
		_ids[name_] = id
		return id
	return -1


func remove_group(name_: String) -> void:
	var id := id_for_name(name_)
	if id <= 0: return
	_names[id] = ""
	_masks[id] = -1
	_ids.erase(name_)
	for other in _ids.values():
		_masks[other] |= 1 << id


func rename_group(old_name: String, new_name: String) -> void:
	var id := id_for_name(old_name)
	if id <= 0 or _ids.has(new_name): return
	_names[id] = new_name
	_ids.erase(old_name)
	_ids[new_name] = id


func set_collidable(first: String, second: String, allowed: bool) -> void:
	var a := id_for_name(first)
	var b := id_for_name(second)
	if allowed:
		_masks[a] |= 1 << b
		_masks[b] |= 1 << a
	else:
		_masks[a] &= ~(1 << b)
		_masks[b] &= ~(1 << a)
