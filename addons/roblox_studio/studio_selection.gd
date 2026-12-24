extends RefCounted
## Selection is independent of renderable geometry. Keep no ownership of nodes.
var _nodes: Array[WeakRef] = []
func replace(nodes: Array) -> void:
	_nodes.clear()
	var seen := {}
	for node in nodes:
		if not is_instance_valid(node) or not node is Node or node.is_queued_for_deletion(): continue
		if seen.has(node.get_instance_id()): continue
		seen[node.get_instance_id()] = true
		_nodes.append(weakref(node))
func get_nodes() -> Array[Node]:
	var result: Array[Node] = []
	for item in _nodes:
		var node: Node = item.get_ref()
		if is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_inside_tree(): result.append(node)
	return result
