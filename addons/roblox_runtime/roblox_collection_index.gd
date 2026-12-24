extends RefCounted

const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
static var _by_scope: Dictionary = {}


static func invalidate() -> void:
	_by_scope.clear()


static func model_for(node: Node) -> Node:
	var cursor := node
	while is_instance_valid(cursor) and not InstanceTree.is_root(cursor):
		cursor = InstanceTree.parent(cursor)
	return cursor


static func tags_in_scope(service: Node, read_tags: Callable) -> Dictionary:
	if not is_instance_valid(service) or not service.is_inside_tree():
		return {}
	var scene_tree := service.get_tree()
	if not scene_tree.tree_changed.is_connected(invalidate):
		scene_tree.tree_changed.connect(invalidate)
	var scope := model_for(service)
	if scope == null:
		scope = scene_tree.current_scene if scene_tree.current_scene != null else scene_tree.root
	var scope_id := scope.get_instance_id()
	if _by_scope.has(scope_id):
		return _by_scope[scope_id]

	var index := {}
	var pending: Array[Node] = [scope]
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		var properties: Variant = item.get_meta("roblox_properties", {})
		if item.has_meta("roblox_tags") or (properties is Dictionary and properties.has("Tags")):
			for value in read_tags.call(item):
				var tag := str(value)
				var targets: Array = index.get(tag, [])
				targets.append(item)
				index[tag] = targets
		pending.append_array(InstanceTree.children(item))
	_by_scope[scope_id] = index
	return index
