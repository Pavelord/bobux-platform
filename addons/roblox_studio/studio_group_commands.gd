extends RefCounted
## Group/Ungroup are structural edits, not geometry snapshots. The same Model,
## Parts, scripts, attributes and child order survive both directions of history.
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const DataModel = preload("res://addons/roblox_studio/roblox_data_model.gd")
const Frames = preload("res://addons/roblox_studio/studio_frame_group.gd")

static func _model(node: Node) -> bool:
	return node is Node3D and node.get_meta("roblox_class", "") == "Model" and not node.get_meta("is_roblox_service", false)

static func group_targets(host: Node) -> Array[Node]:
	var targets := TreeEdit.roots(host.editor_selection.get_nodes())
	for node in targets:
		if not host.placement_parent.is_ancestor_of(node) or not (node.is_in_group("studio_parts") or _model(node)):
			return []
	return targets

static func _scope(host: Node, node: Node) -> Node:
	# Several branches can share a Folder, but a group cannot straddle
	# Workspace and a script/data service or move a service into a Folder.
	if node == host.placement_parent or node.get_meta("is_roblox_service", false): return null
	var parent := node.get_parent()
	while parent != null and parent != host:
		if parent == host.placement_parent: return parent
		if parent.get_meta("is_roblox_service", false) and host.data_model.is_ancestor_of(parent):
			return parent
		parent = parent.get_parent()
	return null

static func folder_targets(host: Node) -> Array[Node]:
	var targets := TreeEdit.roots(host.editor_selection.get_nodes())
	var scope: Node
	for node in targets:
		if node is Control or node is CanvasLayer: return []
		var current := _scope(host, node)
		if current == null or (scope != null and current != scope): return []
		scope = current
	return targets

static func ungroup_targets(host: Node) -> Array[Node]:
	var models: Array[Node] = []
	for node in TreeEdit.roots(host.editor_selection.get_nodes()):
		if node is Node3D and node.get_meta("roblox_class", "") == "Folder" and _scope(host, node) != null:
			models.append(node)
			continue
		# Ungroup only selected containers. A selected Part must not release its siblings.
		if not _model(node) or not host.placement_parent.is_ancestor_of(node):
			return []
		models.append(node)
	return TreeEdit.roots(models)

static func _wrapper(host: Node, model: Node) -> Dictionary:
	return {
		"node": TreeEdit._endpoint(host, model), "state": TreeEdit._state(host, model),
		"owner": Detached.acquire(model), "children": [],
	}

# Studio-created Weld/Constraint objects can store NodePaths in addition
# to manifest refs. Moving a tree changes those paths, even for constraints
# outside the selection which point into it.
static func _links(host: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var pending: Array[Node] = [host.placement_parent]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion() or host.data_model._should_skip_serialized_node(node):
			continue
		pending.append_array(node.get_children())
		for key in ["Part0", "Part1", "Attachment0", "Attachment1", "PrimaryPart", "Adornee"]:
			if not node.has_meta(key): continue
			var path: Variant = node.get_meta(key)
			if not path is NodePath or path.is_empty(): continue
			var target := node.get_node_or_null(path)
			if is_instance_valid(target):
				result.append({"node": node, "key": key, "target": target, "absolute": path.is_absolute()})
	return result

static func _refresh_links(links: Array[Dictionary]) -> void:
	for link in links:
		var node: Node = link.node
		var target: Node = link.target
		if node.is_inside_tree() and target.is_inside_tree():
			node.set_meta(link.key, target.get_path() if link.absolute else node.get_path_to(target))

static func _record(host: Node, label_text: String, wrappers: Array, grouped: bool, selection: Array, entries: Dictionary = {}) -> void:
	host._refresh_explorer()
	host._set_editor_selection(selection)
	host._commit_editor_history(label_text)
	host.undo_history[-1]["group_edit"] = {"wrappers": wrappers, "grouped": grouped, "entries": entries}
	host._on_data_model_gui_changed()

static func group(host: Node, as_folder := false) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	if not as_folder and Frames.is_gui_selection(host):
		if not Frames.group(host) and host.toolbar_status_label:
			host.toolbar_status_label.text = "Select visible GUI siblings with a manual layout and the GUI overlay enabled."
		return
	var targets := folder_targets(host) if as_folder else group_targets(host)
	if targets.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Select Parts or Models in Workspace"
		return
	# Capture every original index before adding or moving a single node.
	var parent := targets[0].get_parent()
	var children: Array[Dictionary] = []
	for node in targets:
		while not parent.is_ancestor_of(node):
			parent = parent.get_parent()
		children.append({"node": TreeEdit._endpoint(host, node), "outside": TreeEdit._state(host, node)})
	# Use the nearest common ancestor, not the first Part's parent. A Model
	# spanning several branches must not accidentally become a child of one.
	var index := parent.get_child_count()
	for node in targets:
		if node.get_parent() == parent:
			index = mini(index, node.get_index())
	var links := _links(host)
	var kind := "Folder" if as_folder else "Model"
	var model: Node3D = DataModel.create_instance(kind, kind)
	parent.add_child(model, true)
	if not as_folder: model.global_position = host._get_selection_pivot()
	for i in targets.size():
		targets[i].reparent(model, true)
		children[i]["inside"] = TreeEdit._state(host, targets[i])
	parent.move_child(model, mini(index, parent.get_child_count() - 1))
	var wrapper := _wrapper(host, model)
	wrapper.children = children
	_refresh_links(links)
	_record(host, "Group as a Folder" if as_folder else "Group", [wrapper], true, [model])
	if host.toolbar_status_label: host.toolbar_status_label.text = "Grouped %d object(s)" % targets.size()

static func ungroup(host: Node) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	if Frames.is_gui_selection(host):
		if not Frames.ungroup(host) and host.toolbar_status_label:
			host.toolbar_status_label.text = "Select a transparent, unrotated Frame containing only GUI objects."
		return
	var models := ungroup_targets(host)
	if models.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Select a Model or Folder to ungroup"
		return
	var wrappers: Array[Dictionary] = []
	var moved: Array[Node] = []
	var links := _links(host)
	var refs := {}
	for model in models:
		var wrapper := _wrapper(host, model)
		refs[wrapper.node.ref] = true
		for child in model.get_children():
			wrapper.children.append({"node": TreeEdit._endpoint(host, child), "inside": TreeEdit._state(host, child)})
		wrappers.append(wrapper)
	for model in models:
		var parent := model.get_parent()
		for child in model.get_children():
			child.reparent(parent, true)
			parent.move_child(child, model.get_index())
			moved.append(child)
		parent.remove_child(model)
	for wrapper in wrappers:
		for item in wrapper.children:
			item["outside"] = TreeEdit._state(host, item.node.weak.get_ref())
	var entries := TreeEdit._remove_manifest_entries(host.current_roblox_place_manifest, refs)
	_refresh_links(links)
	_record(host, "Ungroup", wrappers, false, moved, entries)
	if host.toolbar_status_label: host.toolbar_status_label.text = "Ungrouped %d container(s)" % models.size()

static func apply(host: Node, edit: Dictionary, forward: bool) -> bool:
	if edit.has("frame"): return Frames.apply(host, edit, forward)
	var grouped: bool = edit.grouped == forward
	var links := _links(host)
	var wrappers: Array[Dictionary] = []
	var moves: Array[Dictionary] = []
	var selection: Array[Node] = []
	var refs := {}
	# Resolve everything first. Never detach a Model containing an unrecorded
	# child, e.g. if another operation changed the live tree out of band.
	for wrapper in edit.wrappers:
		var model: Node = wrapper.node.weak.get_ref() if grouped else TreeEdit._resolve(host, wrapper.node)
		var parent := TreeEdit._resolve(host, wrapper.state.parent)
		if not is_instance_valid(model) or not is_instance_valid(parent):
			return false
		if grouped and model.get_parent() != null:
			return false
		if not grouped and (model.get_parent() != parent or model.get_child_count() != wrapper.children.size()):
			return false
		wrappers.append({"node": model, "parent": parent, "state": wrapper.state})
		refs[wrapper.node.ref] = true
		wrapper.node.weak = weakref(model)
		wrapper.owner = Detached.acquire(model)
		for item in wrapper.children:
			var child := TreeEdit._resolve(host, item.node)
			var dest := model if grouped else TreeEdit._resolve(host, item.outside.parent)
			if not is_instance_valid(child) or not is_instance_valid(dest) or child == dest or child.is_ancestor_of(dest):
				return false
			if not grouped and child.get_parent() != model:
				return false
			moves.append({"node": child, "parent": dest, "state": item.inside if grouped else item.outside})
	if grouped:
		for wrapper in wrappers:
			wrapper.parent.add_child(wrapper.node)
			wrapper.node.transform = wrapper.state.transform
			selection.append(wrapper.node)
		TreeEdit._restore_manifest_entries(host.current_roblox_place_manifest, edit.entries)
	for move in moves:
		var child: Node = move.node
		child.reparent(move.parent, false)
		if child is Node3D:
			child.transform = move.state.transform
		elif child is Control:
			child.position = move.state.position
			child.rotation = move.state.rotation
			child.scale = move.state.scale
		if not grouped: selection.append(child)
	if not grouped:
		for wrapper in wrappers:
			wrapper.parent.remove_child(wrapper.node)
		edit.entries = TreeEdit._remove_manifest_entries(host.current_roblox_place_manifest, refs)
	else:
		moves.append_array(wrappers)
	# Order only after all wrappers have been attached/detached, otherwise
	# removing a wrapper shifts the index of the objects that followed it.
	moves.sort_custom(func(a, b): return int(a.state.index) < int(b.state.index))
	for move in moves:
		move.parent.move_child(move.node, mini(int(move.state.index), move.parent.get_child_count() - 1))
	_refresh_links(links)
	host._refresh_explorer()
	host._set_editor_selection(selection)
	host._on_data_model_gui_changed()
	return true
