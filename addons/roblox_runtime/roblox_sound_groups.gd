extends RefCounted
## A route is an explicit reference. The physical parent of a Sound decides
## spatialisation only. Channels with the same display name must stay distinct.
const Instances := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const DEFAULTS := {"Volume": 0.5, "RollOffMinDistance": 10.0, "RollOffMaxDistance": 10000.0}


static func model_of(item: Node) -> Node:
	var cursor := item
	while is_instance_valid(cursor) and not cursor.is_queued_for_deletion():
		if Instances.is_root(cursor): return cursor
		cursor = Instances.parent(cursor)
	return null


static func catalog(model: Node) -> Dictionary:
	var result := {"groups": [], "refs": {}}
	if not is_instance_valid(model): return result
	# SoundService is recommended as a location, not a routing restriction.
	# Use the logical document hierarchy, including the Workspace alias.
	for child in model.find_all_of_class("SoundGroup"):
		result.groups.append(child)
		var id := str(child.get_meta("roblox_ref", "")).strip_edges()
		if not id.is_empty() and id != "-1":
			# Ref collisions in an imported document must not route by order.
			result.refs[id] = null if result.refs.has(id) else child
	return result

static func raw(node: Node, key: String) -> Variant:
	if node.has_meta(key): return node.get_meta(key)
	var props: Variant = node.get_meta("roblox_properties", {})
	return props.get(key) if props is Dictionary else null


static func ref_string(value: Variant) -> String:
	if value is float:
		if not is_finite(value) or value != floor(value): return ""
		value = int(value)
	if not value is String and not value is int: return ""
	var id := str(value).strip_edges()
	return "" if id == "-1" else id


static func route(sound: Node, index: Dictionary = {}) -> Node:
	var id := ref_string(raw(sound, "SoundGroup"))
	if id.is_empty(): return null
	if index.is_empty(): index = catalog(model_of(sound))
	return index.refs.get(id) as Node


static func number(item: Node, key: String) -> float:
	var value: Variant = raw(item, key)
	if not (value is float or value is int) or not is_finite(float(value)): return DEFAULTS[key]
	if key == "Volume": return clampf(float(value), 0.0, 10.0)
	return maxf(float(value), 0.0)


static func gain(sound: Node, index: Dictionary = {}) -> float:
	var value := number(sound, "Volume")
	var group := route(sound, index)
	while is_instance_valid(group) and group.get_meta("roblox_class", "") == "SoundGroup":
		value *= number(group, "Volume")
		group = Instances.parent(group)
	return minf(value, 10000.0) if is_finite(value) else 0.0


static func set_value(item: Node, key: String, value: Variant) -> bool:
	var fields: Variant = item.get_meta("roblox_properties", {})
	if not fields is Dictionary or fields.is_typed(): return false
	var props: Dictionary = fields.duplicate(false)
	if value == null:
		props.erase(key)
		if item.has_meta(key): item.remove_meta(key)
	else:
		props[key] = value
		item.set_meta(key, value)
	item.set_meta("roblox_properties", props)
	return true


static func assign(sound: Node, group: Node) -> bool:
	if group == null: return set_value(sound, "SoundGroup", null)
	if group.get_meta("roblox_class", "") != "SoundGroup" or group.is_queued_for_deletion(): return false
	var model := model_of(sound)
	if model == null or model_of(group) != model: return false
	var id: String = model._ensure_node_ref(group)
	if catalog(model).refs.get(id) != group: return false
	return set_value(sound, "SoundGroup", id)
