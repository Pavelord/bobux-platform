extends RefCounted
## Structural document commands preserve live Instance identity and child order.
const Resolver = preload("res://addons/roblox_studio/studio_metadata_history.gd")
const StoragePreview = preload("res://addons/roblox_studio/studio_storage_preview.gd")
const ClassCatalog := preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const MANIFEST_SECTIONS := ["instances", "scripts", "gui", "tools", "assets", "constraints", "motion", "storage_libraries", "hierarchy"]

static func roots(nodes: Array) -> Array[Node]:
	var candidates := {}
	for node in nodes:
		if is_instance_valid(node) and node is Node and not node.is_queued_for_deletion():
			candidates[node] = true
	var result: Array[Node] = []
	for node: Node in candidates:
		var ancestor := node.get_parent()
		while ancestor != null and not candidates.has(ancestor):
			ancestor = ancestor.get_parent()
		if ancestor == null:
			result.append(node)
	return result

# Explorer insertion, move (including history replay) and clipboard validation
# must agree. Only SurfaceGui can mount directly on a live BasePart here.
static func is_surface_part_parent(host: Node, kind: String, parent: Node) -> bool:
	return kind == "SurfaceGui" and is_instance_valid(parent) and not parent.is_queued_for_deletion() \
			and host.is_ancestor_of(parent) and ClassCatalog.derives_from(str(parent.get_meta("roblox_class", "")), "BasePart")

static func accepts_control(host: Node, control: Control, parent: Node) -> bool:
	return parent is Control or parent is CanvasLayer \
			or is_surface_part_parent(host, str(control.get_meta("roblox_class", "")), parent)

static func can_reparent(host: Node, nodes: Array, parent: Node) -> bool:
	if host._is_studio_editing_locked(false) or not is_instance_valid(parent) or parent.is_queued_for_deletion() or not host.is_ancestor_of(parent): return false
	var targets := roots(nodes)
	if targets.is_empty(): return false
	for node in targets:
		if not host.is_ancestor_of(node) or node.get_parent() == null or node == parent or node.is_ancestor_of(parent) or bool(node.get_meta("is_roblox_service", false)): return false
		if node is Control and not accepts_control(host, node, parent): return false
	return true

static func _endpoint(host: Node, node: Node) -> Dictionary:
	return {"weak":weakref(node), "ref":host.data_model._ensure_node_ref(node)}

static func _state(host: Node, node: Node) -> Dictionary:
	var result := {"parent":_endpoint(host,node.get_parent()), "index":node.get_index()}
	if node is Node3D: result["transform"] = node.transform
	elif node is Control:
		result["position"] = node.position
		result["rotation"] = node.rotation
		result["scale"] = node.scale
	return result

static func reparent(host: Node, nodes: Array, parent: Node) -> bool:
	if not can_reparent(host, nodes, parent): return false
	var changes: Array[Dictionary] = []
	for node in roots(nodes):
		if node.get_parent() == parent: continue
		changes.append({"node":_endpoint(host,node), "before":_state(host,node)})
	if changes.is_empty(): return true
	for change in changes:
		var node: Node = change.node.weak.get_ref()
		var previous_parent := node.get_parent()
		node.reparent(parent, true)
		StoragePreview.moved(host, node, previous_parent)
		change["after"] = _state(host,node)
	host._refresh_explorer()
	host._set_editor_selection(nodes)
	host._commit_editor_history("Reparent Instances")
	host.undo_history[-1]["tree_edit"] = changes
	host._on_data_model_gui_changed()
	return true

static func _resolve(host: Node, endpoint: Dictionary) -> Node:
	var node: Node = endpoint.weak.get_ref()
	if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node):
		node = Resolver._resolve_ref(host, endpoint.ref)
	return node

static func delete(host: Node, nodes: Array) -> bool:
	if host._is_studio_editing_locked(false): return false
	var targets := roots(nodes)
	if targets.is_empty(): return false
	var changes: Array[Dictionary] = []
	var parents: Array[Node] = []
	for node in targets:
		if not host.is_ancestor_of(node) or node.get_parent()==null or bool(node.get_meta("is_roblox_service",false)): return false
		parents.append(node.get_parent())
		changes.append({"node":_endpoint(host,node),"state":_state(host,node),"owner":preload("res://addons/roblox_studio/studio_detached_instance.gd").acquire(node)})
	var refs := _subtree_refs(targets)
	var manifest_entries := _remove_manifest_entries(host.current_roblox_place_manifest, refs)
	for node in targets:
		host._close_script_documents_under(node)
		node.get_parent().remove_child(node)
	host._clear_selection()
	host._remove_explorer_rows(targets, parents)
	if manifest_entries.has("gui"):
		host._refresh_roblox_gui_preview()
	host._append_deleted_instance_history(changes, refs, manifest_entries)
	return true

static func apply_presence(host: Node, changes: Array, restore: bool, manifest_entries: Dictionary = {}) -> bool:
	if host._is_studio_editing_locked(false): return false
	var resolved: Array[Dictionary] = []
	for change in changes:
		var node: Node = change.node.weak.get_ref()
		if not is_instance_valid(node) or node.is_queued_for_deletion(): return false
		var parent := _resolve(host,change.state.parent)
		if not is_instance_valid(parent): return false
		if restore:
			if not is_instance_valid(parent) or node==parent or node.is_ancestor_of(parent): return false
			if node.get_parent()!=null and not host.is_ancestor_of(node): return false
		elif not host.is_ancestor_of(node): return false
		resolved.append({"node":node,"parent":parent,"state":change.state})
	resolved.sort_custom(func(a,b):
		if a.parent==b.parent: return int(a.state.index)<int(b.state.index)
		return a.parent.get_instance_id()<b.parent.get_instance_id())
	var restored: Array[Node] = []
	for item in resolved:
		var node: Node = item.node
		if not restore:
			host._close_script_documents_under(node)
			node.get_parent().remove_child(node)
		else:
			if node.get_parent()!=null: node.get_parent().remove_child(node)
			item.parent.add_child(node)
			item.parent.move_child(node,mini(int(item.state.index),item.parent.get_child_count()-1))
			if node is Node3D: node.transform = item.state.transform
			elif node is Control:
				node.position=item.state.position
				node.rotation=item.state.rotation
				node.scale=item.state.scale
			restored.append(node)
	if restore:
		_restore_manifest_entries(host.current_roblox_place_manifest, manifest_entries)
		host._refresh_explorer()
		host._set_editor_selection(restored)
	else:
		var targets: Array[Node] = []
		var parents: Array[Node] = []
		for item in resolved:
			targets.append(item.node)
			parents.append(item.parent)
		_remove_manifest_entries(host.current_roblox_place_manifest, _subtree_refs(targets))
		host._clear_selection()
		host._remove_explorer_rows(targets, parents)
	if manifest_entries.has("gui"):
		host._refresh_roblox_gui_preview()
	return true

static func _subtree_refs(targets: Array[Node]) -> Dictionary:
	var refs := {}
	var pending := targets.duplicate()
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		var ref := str(node.get_meta("roblox_ref", ""))
		if not ref.is_empty():
			refs[ref] = true
		pending.append_array(node.get_children())
	return refs

static func _remove_manifest_entries(manifest: Dictionary, refs: Dictionary) -> Dictionary:
	var removed := {}
	if manifest.is_empty() or refs.is_empty():
		return removed
	for section in MANIFEST_SECTIONS:
		var records: Array = manifest.get(section, [])
		var kept: Array = []
		var extracted: Array = []
		var ref_key := "child" if section == "hierarchy" else "ref"
		for index in records.size():
			var entry: Variant = records[index]
			if entry is Dictionary and refs.has(str(entry.get(ref_key, ""))):
				extracted.append([index, entry])
			else:
				kept.append(entry)
		if not extracted.is_empty():
			manifest[section] = kept
			removed[section] = extracted
	return removed

static func _restore_manifest_entries(manifest: Dictionary, removed: Dictionary) -> void:
	for section in removed:
		var current: Array = manifest.get(section, [])
		var result: Array = []
		var cursor := 0
		var ref_key := "child" if section == "hierarchy" else "ref"
		var existing_refs := {}
		for entry in current:
			if entry is Dictionary:
				existing_refs[str(entry.get(ref_key, ""))] = true
		for record in removed[section]:
			if existing_refs.has(str(record[1].get(ref_key, ""))):
				continue
			while cursor < current.size() and result.size() < int(record[0]):
				result.append(current[cursor])
				cursor += 1
			result.append(record[1])
		while cursor < current.size():
			result.append(current[cursor])
			cursor += 1
		manifest[section] = result

static func apply(host: Node, changes: Array, key: String) -> bool:
	if host._is_studio_editing_locked(false): return false
	var resolved: Array[Dictionary] = []
	# Resolve and validate the complete batch before any mutation.
	for change in changes:
		var node := _resolve(host, change.node)
		var state: Dictionary = change[key]
		var parent := _resolve(host,state.parent)
		if not is_instance_valid(node) or not can_reparent(host,[node],parent): return false
		resolved.append({"node":node,"parent":parent,"state":state})
	# Restore sibling positions in ascending order, independently of selection order.
	resolved.sort_custom(func(a,b):
		if a.parent == b.parent: return int(a.state.index)<int(b.state.index)
		return a.parent.get_instance_id()<b.parent.get_instance_id())
	for item in resolved:
		var node: Node = item.node
		var parent: Node = item.parent
		var previous_parent := node.get_parent()
		if previous_parent != parent: node.reparent(parent,false)
		parent.move_child(node,mini(int(item.state.index),parent.get_child_count()-1))
		if node is Node3D: node.transform = item.state.transform
		elif node is Control:
			node.position = item.state.position
			node.rotation = item.state.rotation
			node.scale = item.state.scale
		if previous_parent != parent:
			StoragePreview.moved(host, node, previous_parent)
	host._refresh_explorer()
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	host._on_data_model_gui_changed()
	return true
