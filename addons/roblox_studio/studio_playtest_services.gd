extends RefCounted
## Keep service identities because engine caches reference them.

const CollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")

static func capture_workspace_state(workspace: Node) -> Dictionary:
	var props: Dictionary = workspace.get_meta("roblox_properties", {})
	var attributes: Variant = props.get("Attributes")
	var mirrors: Dictionary = {}
	for key in workspace.get_meta_list():
		if str(key).begins_with("attribute_"):
			mirrors[key] = workspace.get_meta(key)
	return {
		"attributes": attributes.duplicate(true) if attributes is Dictionary else attributes,
		"mirrors": mirrors,
		"collision_groups": props.get(CollisionGroups.DATA),
	}


static func restore_workspace_state(workspace: Node, checkpoint: Dictionary) -> void:
	var props: Dictionary = workspace.get_meta("roblox_properties", {}).duplicate(false)
	var groups_changed := not is_same(checkpoint.collision_groups, props.get(CollisionGroups.DATA))
	if checkpoint.attributes == null:
		props.erase("Attributes")
	else:
		props["Attributes"] = checkpoint.attributes
	if checkpoint.collision_groups == null:
		props.erase(CollisionGroups.DATA)
	else:
		props[CollisionGroups.DATA] = checkpoint.collision_groups
	workspace.set_meta("roblox_properties", props)
	for key in workspace.get_meta_list():
		if str(key).begins_with("attribute_"):
			workspace.remove_meta(key)
	for key in checkpoint.mirrors:
		workspace.set_meta(key, checkpoint.mirrors[key])
	if groups_changed:
		CollisionGroups.refresh_world(workspace.get_instance_id())


static func capture(host: Node, compact: bool, generation: int, archive: Resource = null) -> Variant:
	var result: Array = []
	var slice_started := Time.get_ticks_usec()
	for service in host.data_model.get_children():
		if not host.studio_playtest_active or generation != host.studio_playtest_generation:
			_discard(host, result)
			return null
		if not service.has_meta("roblox_class"):
			continue
		var checkpoint: Variant = host._capture_playtest_branch(service, compact, archive)
		if checkpoint == null:
			_discard(host, result)
			return null
		if checkpoint is Node:
			host._prepare_playtest_snapshot_metadata(checkpoint, service)
			var copy_ref := weakref(checkpoint)
			var cleanup := func():
				var leftover: Node = copy_ref.get_ref()
				if is_instance_valid(leftover):
					leftover.free()
			host.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
			result.append({"target": weakref(service), "copy": checkpoint, "cleanup": cleanup})
		else:
			result.append({"target": weakref(service), "checkpoint": checkpoint})
		if Time.get_ticks_usec() - slice_started >= 4000:
			host._show_operation_stage("Saving service %s" % service.name)
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Preparing Play test service %s..." % service.name
			await host.get_tree().process_frame
			slice_started = Time.get_ticks_usec()
	if not host.studio_playtest_active or generation != host.studio_playtest_generation:
		_discard(host, result)
		return null
	return result


static func _discard(host: Node, entries: Array) -> void:
	for entry in entries:
		if entry.has("copy"):
			host.tree_exiting.disconnect(entry.cleanup)
			entry.copy.free()


static func release_packed_children(entries: Array) -> void:
	for entry in entries:
		if entry.get("checkpoint") == null:
			continue
		var target: Node = entry.target.get_ref()
		if is_instance_valid(target):
			_clear_children(target)


static func restore(host: Node, entries: Array) -> void:
	var original_ids := {}
	for entry in entries:
		var target: Node = entry.target.get_ref()
		if is_instance_valid(target):
			original_ids[target.get_instance_id()] = true
	for service in host.data_model.get_children():
		if service.has_meta("roblox_class") and not original_ids.has(service.get_instance_id()):
			host.data_model.remove_child(service)
			service.queue_free()
	for entry in entries:
		var service: Node = entry.target.get_ref()
		var copy: Node = entry.get("copy")
		if entry.has("cleanup") and host.tree_exiting.is_connected(entry.cleanup):
			host.tree_exiting.disconnect(entry.cleanup)
		if not is_instance_valid(service):
			if is_instance_valid(copy):
				copy.free()
			continue
		if entry.get("checkpoint") != null:
			copy = entry.checkpoint.instantiate()
			entry.erase("checkpoint")
		if not is_instance_valid(copy):
			continue
		_clear_children(service)
		for key in service.get_meta_list():
			service.remove_meta(key)
		for key in copy.get_meta_list():
			service.set_meta(key, copy.get_meta(key))
		for child in copy.get_children():
			copy.remove_child(child)
			service.add_child(child)
		copy.free()


static func _clear_children(service: Node) -> void:
	for child in service.get_children():
		service.remove_child(child)
		child.queue_free()
