extends RefCounted
## A history entry owns a detached subtree until it is restored or discarded.
var node: Node
static func acquire(target: Node) -> RefCounted:
	var existing: Variant = target.get_meta("_studio_delete_history_owner") if target.has_meta("_studio_delete_history_owner") else null
	if existing is WeakRef:
		var owner: Variant = existing.get_ref()
		# Play/Stop can copy this WeakRef to a different node. An undo entry
		# must never own the old instance instead of the current selection.
		if is_instance_valid(owner) and is_instance_valid(owner.node) and owner.node == target:
			return owner
	var owner = load("res://addons/roblox_studio/studio_detached_instance.gd").new(target)
	target.set_meta("_studio_delete_history_owner",weakref(owner))
	return owner
func _init(target: Node) -> void: node = target
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(node) and node.get_parent() == null:
		# A discarded rig may own the last reference to the material of its
		# curved face. Detach just its renderer instances, not shared meshes.
		if node.get_meta("roblox_properties", {}).get("BobuxRig", "") in ["R6", "R15"]:
			preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd").detach_render_tree(node)
		node.free()
