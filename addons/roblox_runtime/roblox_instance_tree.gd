extends RefCounted
## Roblox hierarchy with logical edges for Workspace and live characters.
## Godot ownership and transform parenting stay intact.
const DataModelScript = preload("res://addons/roblox_studio/roblox_data_model.gd")
const WORKSPACE_ROOT_META := "_bobux_workspace_data_model"
const CHARACTER_EDGE_META := &"_bobux_character_workspace_edge"

static func _character_group(workspace_id: int) -> StringName:
	return StringName("bobux_workspace_characters_%d" % workspace_id)

static func bind_character(character: Node, workspace: Node) -> void:
	var host := character.get_parent()
	if host == null or host == workspace or workspace_root(workspace) == null:
		unbind_character(character)
		return
	var edge := [workspace.get_instance_id(), host.get_instance_id()]
	if character.get_meta(CHARACTER_EDGE_META, []) == edge: return
	unbind_character(character)
	character.set_meta(CHARACTER_EDGE_META, edge)
	character.add_to_group(_character_group(edge[0]))

static func unbind_character(character: Node) -> void:
	if not character.has_meta(CHARACTER_EDGE_META): return
	var edge: Array = character.get_meta(CHARACTER_EDGE_META)
	character.remove_from_group(_character_group(edge[0]))
	character.remove_meta(CHARACTER_EDGE_META)

static func is_root(node: Node) -> bool:
	return is_instance_valid(node) and is_instance_of(node, DataModelScript)

static func workspace_root(node: Node) -> Node:
	if not is_instance_valid(node): return null
	var reference: Variant = node.get_meta(WORKSPACE_ROOT_META) if node.has_meta(WORKSPACE_ROOT_META) else null
	if not (reference is WeakRef): return null
	var candidate: Variant = reference.get_ref()
	if not is_instance_valid(candidate) or not (candidate is Node): return null
	if not is_root(candidate) or candidate.is_queued_for_deletion(): return null
	return candidate if candidate.get_workspace() == node else null

static func parent(node: Node) -> Node:
	if not is_instance_valid(node) or is_root(node): return null
	var registered_root := workspace_root(node)
	if registered_root != null: return registered_root
	var physical_parent := node.get_parent()
	if physical_parent == null or physical_parent.is_queued_for_deletion(): return null
	if node.has_meta(CHARACTER_EDGE_META):
		var edge: Array = node.get_meta(CHARACTER_EDGE_META)
		# An authored Parent change can take the character out of its engine
		# container. That assignment takes precedence over the spawn edge.
		if physical_parent.get_instance_id() == edge[1]:
			var workspace := instance_from_id(edge[0]) as Node
			if is_instance_valid(workspace) and not workspace.is_queued_for_deletion() and workspace_root(workspace) != null:
				return workspace
	return physical_parent

static func is_native_helper(node: Node) -> bool:
	return str(node.get_meta("roblox_class", "")).is_empty() and (node is CollisionObject3D or node is CollisionShape3D or bool(node.get_meta("bobux_runtime_generated", false)))

static func name_of(node: Node) -> String:
	return str(node.get_meta("Name", node.get_meta("block_name", node.name)))

static func viewport_frame_ancestor(node: Node) -> Control:
	var cursor := node.get_parent()
	while cursor != null:
		if cursor is Control and cursor.get_meta("roblox_class", "") == "ViewportFrame":
			return cursor
		cursor = cursor.get_parent()
	return null

static func world_model_ancestor(node: Node) -> Node:
	var cursor := node.get_parent()
	while cursor != null:
		if cursor.get_meta("roblox_class", "") == "WorldModel":
			return cursor
		cursor = cursor.get_parent()
	return null

static func children(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	if not is_instance_valid(node): return result
	var workspace_alias: Node = null
	if is_root(node):
		var workspace: Node = node.get_workspace()
		if is_instance_valid(workspace) and not workspace.is_queued_for_deletion() and workspace_root(workspace) == node:
			workspace_alias = workspace
			result.append(workspace)
	for child in node.get_children():
		# A DataModel may physically live inside its own aliased Workspace.
		# Its logical Parent is nil: exposing it here would create a cycle.
		if child.is_queued_for_deletion() or is_native_helper(child) or parent(child) != node: continue
		if child != workspace_alias: result.append(child)
	if node.is_inside_tree() and workspace_root(node) != null:
		for character in node.get_tree().get_nodes_in_group(_character_group(node.get_instance_id())):
			if character.get_parent() != node and not character.is_queued_for_deletion() and parent(character) == node:
				result.append(character)
	return result

static func _named_child(node: Node, child_name: String) -> Node:
	if not is_instance_valid(node): return null
	if is_root(node):
		var workspace: Node = node.get_workspace()
		if is_instance_valid(workspace) and workspace_root(workspace) == node and (name_of(workspace) == child_name or str(workspace.name) == child_name):
			return workspace
	# NodePath metacharacters must not turn a Roblox child name into a path.
	if child_name.is_empty() or child_name in [".", ".."] or "/" in child_name or ":" in child_name: return null
	var candidate := node.get_node_or_null(NodePath(child_name))
	if candidate == null or candidate.is_queued_for_deletion() or is_native_helper(candidate) or parent(candidate) != node: return null
	return candidate if name_of(candidate) == child_name or str(candidate.name) == child_name else null

static func find_child(node: Node, child_name: String, recursive: bool = false) -> Node:
	var named := _named_child(node, child_name)
	if named != null: return named
	var direct := children(node)
	for child in direct:
		# Legacy Bobux scripts may address a backend character as Player while
		# its public Name metadata says Character. Keep that exact alias until
		# the binding/name migration has an explicit compatibility boundary.
		if name_of(child) == child_name or str(child.name) == child_name: return child
	if recursive:
		for child in direct:
			var found := find_child(child, child_name, true)
			if found != null: return found
	return null

static func is_ancestor(ancestor: Node, descendant: Node) -> bool:
	if not is_instance_valid(ancestor) or not is_instance_valid(descendant): return false
	var cursor := parent(descendant)
	while cursor != null:
		if cursor == ancestor: return true
		cursor = parent(cursor)
	return false

static func full_name(node: Node) -> String:
	if not is_instance_valid(node): return ""
	if is_root(node): return name_of(node)
	var names: Array[String] = []
	var cursor := node
	while cursor != null and not is_root(cursor):
		names.push_front(name_of(cursor))
		cursor = parent(cursor)
	return ".".join(names)
