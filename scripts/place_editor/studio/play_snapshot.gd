extends "res://scripts/place_editor/studio/controller.gd"

var _snapshot_key_classes := {}

func _capture_playtest_scene_snapshot_async(label: String, playtest_generation: int) -> Dictionary:
	var scene_roots: Array = []
	if host.placement_parent == null:
		return {"label": label, "scene_roots": scene_roots}
	_snapshot_key_classes.clear()
	var source_roots := host.placement_parent.get_children()
	var workspace_state := State.PlaytestServices.capture_workspace_state(host.placement_parent)
	host._studio_playtest_pending_roots = scene_roots
	var profile := OS.get_cmdline_user_args().has("--profile-playtest")
	var compact := int(host.current_roblox_place_manifest.get("total_instances", 0)) >= State.LARGE_IMPORTED_PLACE_SIZE
	var archive: State.ImportHistoryFile
	if compact:
		archive = State.ImportHistoryFile.new()
		if not archive.open_new("user://cache/studio_playtest"):
			archive = null
	var packed_root_count := 0
	var duplicate_us := 0
	var metadata_us := 0
	var slice_started := Time.get_ticks_usec()
	for root_index in range(source_roots.size()):
		if not is_instance_valid(host) or playtest_generation != host.studio_playtest_generation or not host.studio_playtest_active:
			_release_detached_playtest_roots(scene_roots)
			return {}
		var source_root := source_roots[root_index] as Node
		if source_root == null or bool(source_root.get_meta("bobux_runtime_generated", false)):
			continue
		var duplicate_started := Time.get_ticks_usec() if profile else 0
		var checkpoint: Variant = _capture_playtest_branch(source_root, compact, archive)
		if checkpoint == null:
			push_warning("[Studio] Could not snapshot Workspace root %s" % str(source_root.name))
			_release_detached_playtest_roots(scene_roots)
			return {}
		var metadata_started := Time.get_ticks_usec() if profile else 0
		if checkpoint is Node:
			_prepare_playtest_snapshot_metadata(checkpoint, source_root)
		else:
			packed_root_count += 1
		if profile:
			duplicate_us += metadata_started - duplicate_started
			metadata_us += Time.get_ticks_usec() - metadata_started
		scene_roots.append(checkpoint)
		if (root_index + 1) % 256 == 0 or Time.get_ticks_usec() - slice_started >= 4000:
			host._show_operation_stage(host.tr("Saving the editable scene"), root_index + 1, source_roots.size())
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Preparing Play test %d/%d..." % [root_index + 1, source_roots.size()]
			await host.get_tree().process_frame
			slice_started = Time.get_ticks_usec()
	if not is_instance_valid(host) or playtest_generation != host.studio_playtest_generation or not host.studio_playtest_active:
		_release_detached_playtest_roots(scene_roots)
		return {}
	var services_started := Time.get_ticks_usec()
	var service_snapshots: Variant = await State.PlaytestServices.capture(host, compact, playtest_generation, archive)
	if not is_instance_valid(host):
		_release_detached_playtest_roots(scene_roots)
		return {}
	if is_same(host._studio_playtest_pending_roots, scene_roots):
		host._studio_playtest_pending_roots = []
	if not service_snapshots is Array:
		_release_detached_playtest_roots(scene_roots)
		return {}
	if archive != null and not archive.finish():
		_release_detached_playtest_roots(scene_roots)
		State.PlaytestServices._discard(host, service_snapshots)
		return {}
	if profile:
		print("[playtest-snapshot] roots=", scene_roots.size(), " packed_roots=", packed_root_count, " capture_ms=", duplicate_us / 1000.0,
			" metadata_ms=", metadata_us / 1000.0, " services_ms=", (Time.get_ticks_usec() - services_started) / 1000.0,
			" disk_bytes=", archive.byte_count() if archive != null else 0)
	# stop_all_scripts strips Callable metadata on every service before
	# restore. Keep just the editor listener, not any runtime/Lua callbacks.
	var lighting: Node = host.data_model.get_service("Lighting") if is_instance_valid(host.data_model) else null
	var lighting_watch: Variant = lighting.get_meta(&"_bobux_lighting_watch", false) if is_instance_valid(lighting) else false
	return {
		"label": label,
		"lighting_watch": lighting_watch,
		"scene_roots": scene_roots,
		"service_snapshots": service_snapshots,
		"workspace_state": workspace_state,
		# Manifest entries are immutable during a play test. Keeping a shallow
		# snapshot avoids duplicating 20-50 MB of nested Roblox metadata.
		"roblox_manifest": host.current_roblox_place_manifest.duplicate(false),
	}

func _capture_playtest_branch(source: Node, compact: bool, archive: State.ImportHistoryFile = null) -> Variant:
	if compact:
		var checkpoint := State.PlaytestCheckpoint.new()
		if checkpoint.capture(source, _is_playtest_runtime_metadata_key, archive, _snapshot_key_classes):
			return checkpoint
	return source.duplicate()

func _release_detached_playtest_roots(roots: Array) -> void:
	for node in roots:
		if node is Node and is_instance_valid(node) and node.get_parent() == null:
			node.free()
	roots.clear()

func _prepare_playtest_snapshot_metadata(copy: Node, source: Node = null) -> void:
	if copy == null:
		return
	State.InlineStaticShape.copy_combined(source, copy)
	# Node.duplicate copies stored metadata. Isolate the mutable top level
	# and clear runtime handles in the same pass over the new tree.
	for key in copy.get_meta_list():
		var runtime: Variant = _snapshot_key_classes.get(key)
		if runtime == null:
			runtime = _is_playtest_runtime_metadata_key(str(key))
			if _snapshot_key_classes.size() < State.PlaytestCheckpoint.MAX_KEY_CLASSES and key.length() <= State.PlaytestCheckpoint.MAX_KEY_LENGTH:
				_snapshot_key_classes[key] = runtime
		if runtime:
			copy.remove_meta(key)
			continue
		if key == &"roblox_properties" and source != null:
			# Native Node.duplicate also copies resource metadata. Recover the
			# immutable authored bag so the scene snapshot can share it.
			var original: Variant = source.get_meta(key, false)
			if original is Dictionary and original.is_read_only():
				copy.set_meta(key, original)
				continue
		var value: Variant = copy.get_meta(key)
		if value is Dictionary:
			if not (value as Dictionary).is_read_only():
				copy.set_meta(key, (value as Dictionary).duplicate(false))
		elif value is Array:
			copy.set_meta(key, (value as Array).duplicate(false))
	for child in copy.get_children():
		var source_child := source.get_node_or_null(NodePath(child.name)) if source != null else null
		_prepare_playtest_snapshot_metadata(child, source_child)

func _is_playtest_runtime_metadata_key(key: String) -> bool:
	# bobux_runtime_generated is provenance of an existing editor helper,
	# not a live handle. Save skips these subtrees (e.g. the preview player).
	# Erasing the marker here would turn them into authored nodes after Stop.
	return key.begins_with("_bobux_") or key in [
		"bobux_touch_collision_count",
		"bobux_touch_notifications",
		"bobux_character_instance_id",
		"bobux_player_instance_id",
		"bobux_bound_target_path",
		"bobux_lua_event_bound",
	]

func _restore_playtest_scene_snapshot(snapshot: Dictionary) -> void:
	if host.placement_parent == null or not snapshot.has("scene_roots"):
		return
	host.is_restoring_history = true
	host._clear_selection()
	var current_roots := host.placement_parent.get_children()
	for root in current_roots:
		if root != null and is_instance_valid(root):
			host.placement_parent.remove_child(root)
			root.queue_free()
	var service_snapshots: Array = snapshot.get("service_snapshots", [])
	# Stop replaces service children and strips transient metadata. Disconnect
	# Lighting once before either packed or ordinary replacement, not per child.
	var lighting: Node = host.data_model.get_service("Lighting") if is_instance_valid(host.data_model) else null
	var saved_watch: Variant = snapshot.get("lighting_watch")
	var rebind_lighting := is_instance_valid(lighting) and (saved_watch is Callable or lighting.has_meta(&"_bobux_lighting_watch"))
	if rebind_lighting:
		preload("res://addons/roblox_studio/roblox_lighting_effects.gd").unwatch(lighting)
		# A missing metadata key does not mean the signal was disconnected.
		if saved_watch is Callable and lighting.child_order_changed.is_connected(saved_watch):
			lighting.child_order_changed.disconnect(saved_watch)
	State.PlaytestServices.release_packed_children(service_snapshots)
	await host.get_tree().process_frame
	var scene_roots: Array = snapshot.get("scene_roots", []) if snapshot.get("scene_roots", []) is Array else []
	for root_index in range(scene_roots.size()):
		var root_variant: Variant = scene_roots[root_index]
		var restored_root: Node = root_variant.instantiate() if root_variant is State.PlaytestCheckpoint else root_variant as Node
		if not is_instance_valid(restored_root):
			continue
		if restored_root is Node3D and restored_root.has_meta("bobux_terrain_preview_stats") and restored_root.get_meta("roblox_class", "") == "Terrain":
			preload("res://addons/rbxl_importer_v2/smooth_grid_preview.gd").restore_generated_markers(restored_root)
		host.placement_parent.add_child(restored_root, true)
		scene_roots[root_index] = null
		if (root_index + 1) % State.PLAYTEST_SNAPSHOT_BATCH == 0:
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Restoring scene %d/%d..." % [root_index + 1, scene_roots.size()]
			await host.get_tree().process_frame
	if snapshot.get("roblox_manifest", {}) is Dictionary:
		host.current_roblox_place_manifest = (snapshot.get("roblox_manifest", {}) as Dictionary).duplicate(false)
	State.PlaytestServices.restore(host, service_snapshots)
	if rebind_lighting:
		preload("res://addons/roblox_studio/roblox_lighting_effects.gd").watch(host)
	if snapshot.has("workspace_state"):
		State.PlaytestServices.restore_workspace_state(host.placement_parent, snapshot.workspace_state)
	host.is_restoring_history = false
	host._clear_selection()
	host._refresh_explorer()
	host._update_selection_status()
