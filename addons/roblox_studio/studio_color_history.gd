extends RefCounted
## Color Undo changes the existing instances, never rebuilds their hierarchy.
static func record(host: Node, targets: Array[WeakRef], before: Array[Color], after: Color) -> void:
	if host.studio_playtest_active:return
	var changes: Array[Dictionary] = []
	for index in targets.size():
		var node: Node = targets[index].get_ref()
		if not is_instance_valid(node) or node.is_queued_for_deletion() or before[index] == after: continue
		changes.append({"target":targets[index], "ref":host.data_model._ensure_node_ref(node), "before":before[index], "after":after})
	if changes.is_empty(): return
	host._commit_editor_history("Change Color")
	host.undo_history[-1]["color_edit"] = changes

static func apply(host: Node, changes: Array, key: String) -> bool:
	var nodes: Array[Node] = []
	# Resolve the entire transaction before changing anything.
	for change in changes:
		var node: Node = change.target.get_ref()
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node):
			node = preload("res://addons/roblox_studio/studio_metadata_history.gd")._resolve_ref(host, change.ref)
		if not node is MeshInstance3D: return false
		nodes.append(node)
	for index in nodes.size():
		var node := nodes[index]
		var color: Color = changes[index][key]
		node.set_meta("block_color", color)
		node.set_meta("bobux_color", color)
		host._rebuild_block_material(node)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
