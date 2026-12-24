extends RefCounted
static func locked(node:Node)->bool:
	return bool(node.get_meta("Locked",node.get_meta("locked",node.get_meta("roblox_properties",{}).get("Locked",false))))
static func target(host:Node,part:Node3D)->Node3D:
	if not is_instance_valid(part) or locked(part):return null
	var result:Node3D=part
	var cursor:Node=part.get_parent()
	while cursor!=null and cursor!=host.placement_parent and cursor!=host:
		if cursor is Node3D and cursor.get_meta("roblox_class","")=="Model":result=cursor
		cursor=cursor.get_parent()
	return result

static func cycle_behind(host: Node, point: Vector2, selected_id: int) -> void:
	# Only the clicked ray, never a scan of all Parts. Stop at the next
	# distinct selectable root. Bobux keeps the current selection on the
	# last hit, a miss, or a stack too deep to query in one click.
	var excluded: Array[RID] = []
	var seen := {}
	var passed := false
	for _layer in 128:
		var hit: Dictionary = host._selection_controller._get_ray_intersection(host.SELECTION_RAY_MASK, point, excluded)
		var rid: RID = hit.get("rid", RID())
		if not rid.is_valid() or excluded.has(rid):
			return
		excluded.append(rid)
		var part: Node3D = host._get_block_from_ray_result(hit)
		if not is_instance_valid(part) or part.is_queued_for_deletion() or not part.is_visible_in_tree() or not host.placement_parent.is_ancestor_of(part):
			continue
		var candidate := target(host, part)
		if candidate == null or candidate.is_queued_for_deletion() or seen.has(candidate):
			continue
		seen[candidate] = true
		if passed:
			host._set_editor_selection([candidate])
			return
		passed = candidate.get_instance_id() == selected_id

static func geometry(host: Node) -> Array[Node3D]:
	# Both the editor selection and the scene-tree group contain unique
	# nodes in a defined order. Keep that order; never cache scene nodes
	# between calls (reparent, Undo, storage moves and deletion are live).
	var result: Array[Node3D] = []
	var chosen: Array = host.editor_selection.get_nodes()
	if chosen.is_empty(): return result
	if chosen.size() == 1:
		var selected: Node = chosen[0]
		if selected is Node3D and selected.is_in_group("studio_parts"):
			result.append(selected)
		elif selected.get_meta("roblox_class","") == "Model":
			for part: Node3D in host._get_editor_parts():
				if selected.is_ancestor_of(part): result.append(part)
		return result
	var models := {}
	for item: Node in chosen:
		if item is Node3D and item.is_in_group("studio_parts"):
			result.append(item)
		elif item.get_meta("roblox_class","") == "Model":
			models[item] = models.size()
	if models.is_empty(): return result
	# Multiple (possibly nested) Models: each Part belongs to the earliest
	# selected ancestor. Resolve siblings once, in editor part order.
	var buckets: Array[Array] = []
	for _index in models.size(): buckets.append([])
	var unselected := models.size()
	var parents := {}
	for part: Node3D in host._get_editor_parts():
		var parent := part.get_parent()
		var rank: int = parents.get(parent,-1)
		if rank == -1:
			rank = unselected
			var ancestor := parent
			while ancestor and rank != 0:
				rank = mini(rank,models.get(ancestor,unselected))
				ancestor = ancestor.get_parent()
			parents[parent] = rank
		if rank != unselected: buckets[rank].append(part)

	# Directly selected Parts may precede or follow their owning Model.
	# The first occurrence wins, just as with Ctrl / Shift selection.
	result.clear()
	var seen := {}
	for item: Node in chosen:
		if models.has(item):
			for part: Node3D in buckets[models[item]]:
				if not seen.has(part): result.append(part)
				seen[part] = true
		elif item is Node3D and item.is_in_group("studio_parts") and not seen.has(item):
			seen[item] = true
			result.append(item)
	return result
