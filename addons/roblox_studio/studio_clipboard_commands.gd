extends RefCounted
## A clipboard entry owns a detached, immutable copy of a whole Instance.
## Duplicate works from live roots and never overwrites the user's clipboard.
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const Names = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Deferred = preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const Ownership = preload("res://addons/roblox_runtime/roblox_instance_ownership.gd")
const LIVE_BINDINGS := [
	Ownership.WRAPPER, Ownership.ORPHAN_TREE, &"_bobux_clone_refs", &"_bobux_event_registry",
	&"_bobux_signal_owner", &"_bobux_signal_callbacks", &"_bobux_signal_bridge",
]
const LINKS := ["PrimaryPart", "Part0", "Part1", "Attachment0", "Attachment1", "Adornee", "ObjectToTrack", "CameraSubject"]

static func valid_roots(host: Node, nodes: Array) -> Array[Node]:
	var roots := TreeEdit.roots(nodes)
	for node in roots:
		if not host.is_ancestor_of(node) or node == host.placement_parent or node == host.data_model or node.get_meta("is_roblox_service", false):
			return []
		if not host.placement_parent.is_ancestor_of(node) and not host.data_model.is_ancestor_of(node):
			return []
	return roots

static func _status(host: Node, message: String) -> void:
	if host.toolbar_status_label: host.toolbar_status_label.text = message

static func _isolate(host: Node, source: Node, clone: Node, paths: Dictionary) -> void:
	# Node.duplicate copies an old deletion owner's WeakRef, and does not
	# guarantee isolation of nested metadata or nonpersistent group membership.
	if clone.has_meta("_studio_delete_history_owner"):
		clone.remove_meta("_studio_delete_history_owner")
	for group in source.get_groups():
		if not String(group).begins_with("_") and not clone.is_in_group(group):
			clone.add_to_group(group)
	for key in source.get_meta_list():
		# Node.duplicate copies cached Luau objects by reference. In particular
		# a cloned PrimaryPart must wrap the new child, not the source's Part.
		# Drop only transient identities, not authored pivot or geometry data.
		if key in LIVE_BINDINGS:
			if clone.has_meta(key): clone.remove_meta(key)
			continue
		var value: Variant = source.get_meta(key)
		if value is Dictionary or value is Array:
			clone.set_meta(key, value.duplicate(true))
	if source.has_meta(Deferred.STORE_KEY):
		clone.set_meta("roblox_properties", Deferred.read_on_node(source).duplicate(true))
		Deferred.bind_record(clone, {})
	if source.is_inside_tree() and not host.data_model._should_skip_serialized_node(source):
		var ref: String = host.data_model._ensure_node_ref(source)
		clone.set_meta("roblox_ref", ref)
		paths[source.get_path()] = ref
		if source.is_in_group("bobux_scripts"):
			var tab: Node = host.open_scripts.get(source.get_instance_id())
			if is_instance_valid(tab):
				var editor: CodeEdit = host._find_code_edit(tab)
				if is_instance_valid(editor) and host._script_editor_has_unsaved_changes(editor):
					clone.set_meta("code", editor.text)
					clone.set_meta("lua_source", editor.text)
	# Godot sanitizes auto-generated names such as @MeshInstance3D@42 on
	# duplicate. Pair by child order, not name, or nested paths point back
	# to the original object. Both lists omit internal children.
	var originals := source.get_children()
	var children := clone.get_children()
	for index in children.size():
		var child: Node = children[index]
		var original: Node = originals[index] if originals.size() == children.size() else source.get_node_or_null(NodePath(child.name))
		if is_instance_valid(original):
			if original.is_queued_for_deletion():
				child.free()
			else:
				_isolate(host, original, child, paths)

static func _read(host: Node, nodes: Array, snapshot: bool) -> Array:
	var entries: Array = []
	for node in valid_roots(host, nodes):
		var entry := {"source": node, "parent": TreeEdit._endpoint(host, node.get_parent()), "paths": {}}
		if snapshot and node is Node3D:
			entry["world"] = node.global_transform
		if snapshot:
			var clone := node.duplicate()
			if clone == null: return []
			_isolate(host, node, clone, entry.paths)
			entry.source = clone
			entry["owner"] = Detached.acquire(clone)
		entries.append(entry)
	return entries

static func copy(host: Node, cut := false) -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history: return false
	var nodes: Array = host.editor_selection.get_nodes()
	var entries := _read(host, nodes, true)
	if entries.is_empty():
		_status(host, "Select editable objects to copy")
		return false
	# Only remove live objects after every requested root was copied.
	if cut and not TreeEdit.delete(host, nodes): return false
	host.block_clipboard = entries
	_status(host, "%s %d object(s)" % ["Cut" if cut else "Copied", entries.size()])
	return true

static func duplicate_selection(host: Node, nodes: Array) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	var entries := _read(host, nodes, false)
	if entries.is_empty():
		_status(host, "Select editable objects to duplicate")
		return
	paste(host, entries, null, true)

static func _destination(host: Node, entry: Dictionary, into: Node, duplicating := false) -> Node:
	if not is_instance_valid(entry.source): return null
	var parent := into
	if parent == null:
		# Duplicate stays beside its source. Ordinary Paste targets Workspace
		# even after Cut deleted the source folder. GUI retains its own parent.
		parent = TreeEdit._resolve(host, entry.parent) if duplicating or entry.source is Control else host.placement_parent
	if not is_instance_valid(parent) or not host.is_ancestor_of(parent) or parent.is_queued_for_deletion():
		return null
	if parent != host.placement_parent and not host.placement_parent.is_ancestor_of(parent) and not host.data_model.is_ancestor_of(parent):
		return null
	if entry.source is Control and not TreeEdit.accepts_control(host, entry.source, parent):
		return null
	if entry.source is Node3D and parent is Control: return null
	return parent

static func can_paste_into(host: Node, nodes: Array) -> bool:
	if nodes.is_empty() or host.block_clipboard.is_empty(): return false
	for parent in nodes:
		if not is_instance_valid(parent) or not parent is Node: return false
		for entry in host.block_clipboard:
			if _destination(host, entry, parent) == null: return false
	return true

static func paste_into_selection(host: Node) -> void:
	var parents: Array = host.editor_selection.get_nodes()
	if not can_paste_into(host, parents):
		_status(host, "Select one or more compatible destinations")
		return
	_paste_batch(host, host.block_clipboard, parents, false)

static func _fresh_refs(host: Node, root: Node, refs: Dictionary, clones: Array[Node]) -> void:
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		var old := str(node.get_meta("roblox_ref", ""))
		if not old.is_empty():
			node.remove_meta("roblox_ref")
			host.data_model._ensure_node_ref(node)
			refs[old] = node
		clones.append(node)
		pending.append_array(node.get_children())

static func _link(value: Variant, paths: Dictionary, refs: Dictionary) -> Variant:
	if value is NodePath and paths.has(value) and refs.has(paths[value]):
		return refs[paths[value]].get_path()
	if value is String and refs.has(value):
		return refs[value].get_meta("roblox_ref")
	if value is Dictionary and value.has("ref") and refs.has(value.ref):
		var updated: Dictionary = value.duplicate()
		updated.ref = refs[value.ref].get_meta("roblox_ref")
		return updated
	return value

static func _relink(node: Node, paths: Dictionary, refs: Dictionary) -> void:
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var keys := LINKS.duplicate()
	if node.get_meta("roblox_class", "") == "ObjectValue": keys.append("Value")
	for key in keys:
		if node.has_meta(key):
			node.set_meta(key, _link(node.get_meta(key), paths, refs))
		if props.has(key):
			props[key] = _link(props[key], paths, refs)
	if node.get_meta("roblox_class", "") == "Animation":
		# A cloned rig must animate from its own KeyframeSequence. Preserve
		# external links when the referenced sequence was not copied.
		var prefix := preload("res://addons/roblox_runtime/roblox_animation_clip.gd").PLACE_CLIP_PREFIX
		var content := str(node.get_meta("AnimationId", props.get("AnimationId", "")))
		if content.begins_with(prefix):
			var old_ref := content.trim_prefix(prefix)
			if refs.has(old_ref):
				props["AnimationId"] = prefix + str(refs[old_ref].get_meta("roblox_ref"))
				if node.has_meta("AnimationId"):
					node.set_meta("AnimationId", props["AnimationId"])

static func paste(host: Node, entries: Array, into: Node = null, duplicating := false) -> void:
	_paste_batch(host, entries, [into], duplicating)

static func _paste_batch(host: Node, entries: Array, destinations: Array, duplicating: bool) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	if entries.is_empty():
		_status(host, "Clipboard is empty")
		return
	var pending: Array[Dictionary] = []
	var batches: Array[Dictionary] = []
	for destination in destinations:
		# Each destination owns a separate graph. Sharing the map here would
		# retarget a Weld or ObjectValue in A to the last copy made in B.
		var clones: Array[Node] = []
		var refs := {}
		var paths := {}
		for entry in entries:
			var parent := _destination(host, entry, destination, duplicating)
			if not is_instance_valid(parent):
				_status(host, "Choose a compatible parent and use Paste Into")
				return
			var node: Node = entry.source.duplicate()
			if node == null: return
			paths.merge(entry.paths)
			_isolate(host, entry.source, node, paths)
			_fresh_refs(host, node, refs, clones)
			pending.append({
				"node": node, "entry": entry, "parent": parent,
				"offset": destination == null, "owner": Detached.acquire(node),
			})
		batches.append({"clones": clones, "refs": refs, "paths": paths})

	# Do not touch the live DataModel until every clone and destination exists.
	var created: Array[Node] = []
	var changes: Array[Dictionary] = []
	var offset := Vector3.RIGHT + Vector3.BACK
	var assigned_names := {}
	for item in pending:
		var node: Node = item.node
		preload("res://addons/roblox_studio/studio_instance_names.gd").prepare(host, item.parent, node, Names.name_of(node), assigned_names)
		var props: Dictionary = node.get_meta("roblox_properties", {})
		props["Name"] = Names.name_of(node)
		node.set_meta("roblox_properties", props)
		# Duplicate inserts a sibling in place. Keep the local basis verbatim:
		# converting through world space drifts under rotated/scaled parents.
		if duplicating and node is Node3D:
			node.transform = item.entry.source.transform
		item.parent.add_child(node, true)
		if not duplicating and node is Node3D:
			node.global_transform = item.entry.world
			if item.offset and (node.is_in_group("studio_parts") or node.get_meta("roblox_class", "") == "Model"):
				node.global_position += offset
		created.append(node)
		changes.append({"node": TreeEdit._endpoint(host, node), "state": TreeEdit._state(host, node), "owner": item.owner})
	for batch in batches:
		for node in batch.clones:
			_relink(node, batch.paths, batch.refs)
			if not duplicating and node is MeshInstance3D:
				preload("res://addons/roblox_studio/studio_storage_preview.gd").pasted_part(host, node)
	host._refresh_explorer()
	host._set_editor_selection(created)
	host._on_data_model_gui_changed()
	host._commit_editor_history("Duplicate" if duplicating else "Paste")
	host.undo_history[-1]["creation_edit"] = changes
	_status(host, "%s %d object(s)" % ["Duplicated" if duplicating else "Pasted", created.size()])

static func apply(host: Node, changes: Array, restore: bool) -> bool:
	if not restore:
		# Play/Stop can recreate the authored tree with new instance IDs.
		for change in changes:
			var node := TreeEdit._resolve(host, change.node)
			if not is_instance_valid(node): return false
			change.node.weak = weakref(node)
			change.owner = Detached.acquire(node)
	if not TreeEdit.apply_presence(host, changes, restore): return false
	host._on_data_model_gui_changed()
	return true
