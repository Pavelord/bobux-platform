extends "res://scripts/place_editor/studio/controller.gd"

func _serialize_block_for_clipboard(block: Node3D, deep_properties: bool = true, keep_property_record: bool = false) -> Dictionary:
	var shape_type: String = str(block.get_meta("shape_type", "Box"))
	var color: Color = host._get_bobux_block_color(block, Color.WHITE)
	var serialized := {
		"name": str(block.get_meta("block_name", block.name)),
		"shape": shape_type,
		"position": block.position,
		"rotation_degrees": block.rotation_degrees,
		"scale": block.scale,
		"color": color,
		"material": str(block.get_meta("material_type", "Plastic")),
		"transparency": float(block.get_meta("transparency", 0.0)),
		"can_collide": bool(block.get_meta("can_collide", true)),
		"anchored": bool(block.get_meta("anchored", true)),
		"deals_damage": bool(block.get_meta("deals_damage", false)),
		"damage_amount": float(block.get_meta("damage_amount", State.DEFAULT_BLOCK_DAMAGE)),
		"is_spawn": bool(block.get_meta("is_spawn", false))
	}
	if block.has_meta("bobux_mesh_resource_asset"):
		var asset := str(block.get_meta("bobux_mesh_resource_asset", ""))
		var resolved: String = host._resolve_existing_file_path_for_folder(asset, host.current_map_folder)
		serialized["bobux_mesh_resource_asset"] = asset if resolved.is_empty() else resolved
	if block.has_meta(State.AuthoredPartDetails.KEY):
		serialized[State.AuthoredPartDetails.KEY] = block.get_meta(State.AuthoredPartDetails.KEY).duplicate(true)
	if block.has_meta("bobux_ai_effects"):
		serialized["bobux_ai_effects"] = block.get_meta("bobux_ai_effects", []).duplicate(true)
	if block.has_meta("bobux_ai_interaction"):
		serialized["bobux_ai_interaction"] = block.get_meta("bobux_ai_interaction", {}).duplicate(true)
	# History/clipboard must retain authored instance metadata, not only geometry.
	# Otherwise Undo of a property edit erased every attribute and tag on Parts.
	var source_properties: Dictionary = block.get_meta("roblox_properties", {}) if keep_property_record else State.DeferredPartProperties.read_on_node(block)
	var attributes: Dictionary = source_properties.get("Attributes", {}).duplicate(true)
	for key in block.get_meta_list():
		if str(key).begins_with("attribute_"): attributes[str(key).trim_prefix("attribute_")] = block.get_meta(key)
	var authored_tags: Variant = block.get_meta("roblox_tags", source_properties.get("Tags", []))
	var properties := source_properties
	if deep_properties or not properties.is_read_only() or attributes != properties.get("Attributes") or authored_tags != properties.get("Tags"):
		properties = source_properties.duplicate(deep_properties)
		properties["Attributes"] = attributes
		properties["Tags"] = authored_tags.duplicate(true) if authored_tags is Array else authored_tags
	serialized["roblox_properties"] = properties
	if block.has_meta("roblox_ref"):
		serialized["roblox_ref"] = block.get_meta("roblox_ref")
		var container := block.get_parent()
		if is_instance_valid(container) and container != host.placement_parent and container.has_meta("roblox_ref"):
			serialized["history_parent_ref"] = container.get_meta("roblox_ref")
	if block.has_meta("roblox_class"): serialized["roblox_class"] = block.get_meta("roblox_class")
	for physics_key in [
		"bobux_physics_mode", "bobux_physics_mass", "bobux_physics_friction",
		"bobux_physics_bounce", "bobux_physics_gravity_scale",
		"bobux_physics_linear_damp", "bobux_physics_angular_damp"
	]:
		if block.has_meta(physics_key):
			serialized[physics_key] = block.get_meta(physics_key)
	return serialized

func _create_block_from_clipboard(block_data: Dictionary, paste_offset: Vector3, preserve_original_name: bool = false) -> MeshInstance3D:
	var shape_type: String = str(block_data.get("shape", "Box"))
	if bool(block_data.get("is_spawn", false)) and shape_type == "Box":
		shape_type = "Spawn"
	var color: Color = host._color_from_block_data(block_data, Color.WHITE)
	var material_type: String = str(block_data.get("material", "Plastic"))
	var transparency: float = float(block_data.get("transparency", 0.0))
	var can_collide: bool = bool(block_data.get("can_collide", true))
	var original_name: String = str(block_data.get("name", shape_type)).strip_edges()
	var block_name := original_name if preserve_original_name else _make_unique_block_copy_name(original_name)
	var mesh_inst: MeshInstance3D = host._build_block_instance(shape_type, color, material_type, transparency, can_collide, block_name)
	mesh_inst.position = _vector3_from_variant(block_data.get("position", Vector3.ZERO), Vector3.ZERO) + paste_offset
	mesh_inst.rotation_degrees = _vector3_from_variant(block_data.get("rotation_degrees", Vector3.ZERO), Vector3.ZERO)
	mesh_inst.scale = _vector3_from_variant(block_data.get("scale", Vector3.ONE), Vector3.ONE)
	mesh_inst.set_meta("anchored", bool(block_data.get("anchored", true)))
	mesh_inst.set_meta("is_spawn", shape_type == "Spawn")
	mesh_inst.set_meta("deals_damage", bool(block_data.get("deals_damage", false)))
	mesh_inst.set_meta("damage_amount", float(block_data.get("damage_amount", State.DEFAULT_BLOCK_DAMAGE)))
	if block_data.get("bobux_ai_effects", []) is Array:
		mesh_inst.set_meta("bobux_ai_effects", (block_data.get("bobux_ai_effects", []) as Array).duplicate(true))
	if block_data.get("bobux_ai_interaction", {}) is Dictionary:
		mesh_inst.set_meta("bobux_ai_interaction", (block_data.get("bobux_ai_interaction", {}) as Dictionary).duplicate(true))
	for physics_key in [
		"bobux_physics_mode", "bobux_physics_mass", "bobux_physics_friction",
		"bobux_physics_bounce", "bobux_physics_gravity_scale",
		"bobux_physics_linear_damp", "bobux_physics_angular_damp"
	]:
		if block_data.has(physics_key):
			mesh_inst.set_meta(physics_key, block_data[physics_key])
	var metadata := block_data.duplicate(true)
	if not preserve_original_name: metadata.erase("roblox_ref")
	host._restore_saved_roblox_block_metadata(mesh_inst, metadata)
	var authored: Dictionary = mesh_inst.get_meta("roblox_properties", {}).duplicate(true)
	authored["Name"] = block_name
	mesh_inst.set_meta("roblox_properties", authored)
	host._apply_saved_bobux_mesh_resource(mesh_inst, block_data, "")
	host._update_block_collision(mesh_inst)
	host._rebuild_studio_ai_components(mesh_inst)
	return mesh_inst

func _make_unique_block_copy_name(original_name: String) -> String:
	var base_name := original_name.strip_edges()
	if base_name.is_empty():
		base_name = "Part"
	return "%s_Copy_%04d" % [base_name, randi() % 10000]

func _vector3_from_variant(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float((value as Array)[0]), float((value as Array)[1]), float((value as Array)[2]))
	if value is Dictionary:
		return Vector3(float((value as Dictionary).get("x", fallback.x)), float((value as Dictionary).get("y", fallback.y)), float((value as Dictionary).get("z", fallback.z)))
	return fallback

func _capture_editor_snapshot(label: String) -> Dictionary:
	var parts: Array[Node3D] = host._get_editor_parts()
	var blocks: Array = []
	blocks.resize(parts.size())
	for index in parts.size():
		if host.data_model != null:
			host.data_model._ensure_node_ref(parts[index])
		blocks[index] = _serialize_block_for_clipboard(parts[index])
	return {
		"label": label,
		"blocks": blocks
	}

func _capture_import_history(on_disk: bool = false) -> Dictionary:
	var parts: Array[Node3D] = host._get_editor_parts()
	var archive := State.ImportHistoryFile.new() if on_disk else null
	if archive != null and not archive.open_new("user://cache/studio_import_history"):
		archive = null
	var offsets := PackedInt64Array()
	var blocks: Array = []
	var stores: Array[Resource] = []
	var store_indices := {}
	if archive == null:
		blocks.resize(parts.size())
	else:
		offsets.resize(parts.size())
	var slice_started := Time.get_ticks_usec()
	for index in parts.size():
		# Imported property records keep nested values by reference. Their
		# editors replace those values, and restore duplicates before editing.
		var part: Node3D = parts[index]
		var store: Variant = part.get_meta(State.DeferredPartProperties.STORE_KEY) if part.has_meta(State.DeferredPartProperties.STORE_KEY) else null
		var keep_record := archive != null and store is Resource
		var block := _serialize_block_for_clipboard(part, false, keep_record)
		if archive != null:
			if keep_record:
				var id: int = store.get_instance_id()
				if not store_indices.has(id):
					store_indices[id] = stores.size()
					stores.append(store)
				block["property_store_index"] = store_indices[id]
				block[State.DeferredPartProperties.OFFSET_KEY] = part.get_meta(State.DeferredPartProperties.OFFSET_KEY)
			var offset := archive.append(block)
			if offset < 0:
				return await _capture_import_history()
			offsets[index] = offset
		else:
			blocks[index] = block
		if (index + 1) % 256 == 0 and Time.get_ticks_usec() - slice_started >= 4000:
			host._show_operation_stage(host.tr("Recording Undo history"), index + 1, parts.size())
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Recording import history %d/%d..." % [index + 1, parts.size()]
			await host.get_tree().process_frame
			slice_started = Time.get_ticks_usec()
	if archive == null:
		return {"label": "Import RBXL", "blocks": blocks}
	if not archive.finish():
		return await _capture_import_history()
	return {"label": "Import RBXL", "block_file": archive, "block_offsets": offsets, "property_stores": stores}

func _commit_editor_history(label: String, clear_redo: bool = true) -> void:
	if host.is_restoring_history or host.studio_playtest_active:
		return
	_append_editor_history(_capture_editor_snapshot(label), clear_redo)

func _append_editor_history(snapshot: Dictionary, clear_redo: bool = true) -> void:
	host._place_lifecycle.stamp_history(snapshot)
	host.undo_history.append(snapshot)
	if host.undo_history.size() > 80:
		host.undo_history.pop_front()
	if clear_redo:
		host.redo_history.clear()

func _record_terrain_history(label: String, before: Dictionary, after: Dictionary) -> void:
	if host.undo_history.is_empty() or host.is_restoring_history or host.studio_playtest_active:
		return
	var previous: Dictionary = host.undo_history.back()
	var geometry: Dictionary = previous.get("geometry", previous)
	var carried := {}
	for key in ["blocks", "block_file", "block_offsets", "property_stores", "omitted_refs"]:
		if geometry.has(key):
			carried[key] = geometry[key]
	_append_editor_history({"label": label, "geometry": carried, "terrain_edit": {"before": before, "after": after}})


func _apply_terrain_history(snapshot: Dictionary, direction: String) -> bool:
	if not is_instance_valid(host.placement_parent) or host.roblox_terrain_editor == null:
		return false
	if not host.roblox_terrain_editor.apply_history(snapshot.terrain_edit[direction]):
		return false
	host._refresh_explorer()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = ("Undo: " if direction == "before" else "Redo: ") + str(snapshot.label)
	return true


func _append_deleted_instance_history(changes: Array, refs: Dictionary, manifest_entries: Dictionary) -> void:
	var previous: Dictionary = host.undo_history.back() if not host.undo_history.is_empty() else {}
	var geometry: Dictionary = previous.get("geometry", {}).duplicate(false)
	if geometry.is_empty():
		for key in ["blocks", "block_file", "block_offsets", "property_stores"]:
			if previous.has(key):
				geometry[key] = previous[key]
	var omitted: Dictionary = geometry.get("omitted_refs", {}).duplicate(false)
	omitted.merge(refs)
	geometry["omitted_refs"] = omitted
	_append_editor_history({
		"label": "Delete Instances",
		"presence_edit": changes,
		"manifest_entries": manifest_entries,
		"geometry": geometry,
	})

func _restore_editor_snapshot(snapshot: Dictionary) -> bool:
	var geometry: Dictionary = snapshot.get("geometry", snapshot)
	var archive: State.ImportHistoryFile = geometry.get("block_file")
	if archive == null and not geometry.has("blocks"):
		return false
	var offsets: PackedInt64Array = geometry.get("block_offsets", PackedInt64Array())
	var property_stores: Array = geometry.get("property_stores", [])
	var omitted: Dictionary = geometry.get("omitted_refs", {})
	if archive != null and not offsets.is_empty() and not archive.read_record(offsets[0]) is Dictionary:
		return false
	host.is_restoring_history = true
	var parent: Node = host.placement_parent if host.placement_parent else host
	for block in host._get_editor_parts():
		if is_instance_valid(block):
			block.queue_free()
	await host.get_tree().process_frame
	var live_parents := {}
	LuaScriptEngine._index_nodes_by_roblox_ref(parent, live_parents)
	var restored_blocks: Array = geometry.get("blocks", []) if geometry.get("blocks", []) is Array else []
	var count := offsets.size() if archive != null else restored_blocks.size()
	for restore_index in count:
		var block_variant: Variant = archive.read_record(offsets[restore_index]) if archive != null else restored_blocks[restore_index]
		if not block_variant is Dictionary or omitted.has(str(block_variant.get("roblox_ref", ""))):
			continue
		var store_index := int(block_variant.get("property_store_index", -1))
		if store_index >= 0 and store_index < property_stores.size():
			block_variant[State.DeferredPartProperties.STORE_KEY] = property_stores[store_index]
		var block := _create_block_from_clipboard((block_variant as Dictionary).duplicate(true), Vector3.ZERO, true)
		if block:
			var container: Node = live_parents.get(str(block_variant.get("history_parent_ref","")),parent)
			container.add_child(block)
		if (restore_index + 1) % State.PLAYTEST_SNAPSHOT_BATCH == 0:
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Restoring scene %d/%d..." % [restore_index + 1, count]
			await host.get_tree().process_frame
	host.is_restoring_history = false
	host._clear_selection()
	host._refresh_explorer()
	host._update_selection_status()
	return true

func _undo_editor_action() -> void:
	State.ViewportDrag.cancel(host)
	if host.is_restoring_history or host._is_studio_editing_locked(false): return
	if host.roblox_terrain_editor != null:
		host.roblox_terrain_editor.end_stroke()
	if host.undo_history.size() <= 1:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Nothing to undo"
		return
	var current_snapshot: Dictionary = host.undo_history.back()
	if current_snapshot.has("lighting_edit"):
		if preload("res://addons/roblox_studio/roblox_lighting_inspector.gd").apply(host, current_snapshot.lighting_edit, "before"):
			host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("gui_edit"):
		if preload("res://addons/roblox_studio/studio_gui_history.gd").apply(host, current_snapshot.gui_edit, "before"):
			host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("terrain_edit"):
		if _apply_terrain_history(current_snapshot, "before"):
			host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("group_edit") or current_snapshot.has("creation_edit") or current_snapshot.has("hinge_edit"):
		if not _apply_instance_history(current_snapshot, false): return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("pivot_edit"):
		if not preload("res://addons/roblox_studio/studio_model_pivot.gd").apply(host, current_snapshot.pivot_edit, "before"):
			if host.toolbar_status_label: host.toolbar_status_label.text = "Pivot history blocked: model or parts changed."
			return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("rig_scale_edit"):
		if not preload("res://addons/roblox_studio/studio_rig_scale.gd").apply(host, current_snapshot.rig_scale_edit, "before"): return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("outfit_edit"):
		if not preload("res://addons/roblox_studio/studio_rig_outfit_history.gd").apply(host, current_snapshot.outfit_edit, "before"): return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("avatar_edit"):
		if not preload("res://addons/roblox_studio/studio_avatar_settings.gd").apply_edit(host, current_snapshot.avatar_edit, "before"): return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("presence_edit"):
		if not preload("res://addons/roblox_studio/studio_tree_commands.gd").apply_presence(host, current_snapshot.presence_edit, true, current_snapshot.get("manifest_entries", {})): return
		host.undo_history.pop_back()
		host.redo_history.append(current_snapshot)
		return
	if current_snapshot.has("property_edit"):
		if not preload("res://addons/roblox_studio/studio_property_commands.gd").apply(host,current_snapshot.property_edit,"before"): return
		host.undo_history.pop_back()
		host.redo_history.append(current_snapshot)
		return
	if current_snapshot.has("tree_edit"):
		if not preload("res://addons/roblox_studio/studio_tree_commands.gd").apply(host,current_snapshot.tree_edit,"before"): return
		host.undo_history.pop_back()
		host.redo_history.append(current_snapshot)
		return
	if current_snapshot.has("color_value_edit"):
		if not preload("res://addons/roblox_studio/studio_color_value_history.gd").apply(host,current_snapshot.color_value_edit,"before"): return
		host.redo_history.append(host.undo_history.pop_back())
		return
	if current_snapshot.has("color_edit"):
		if not preload("res://addons/roblox_studio/studio_color_history.gd").apply(host, current_snapshot.color_edit, "before"): return
		host.undo_history.pop_back()
		host.redo_history.append(current_snapshot)
		return
	if current_snapshot.has("metadata_edit"):
		if not preload("res://addons/roblox_studio/studio_metadata_history.gd").apply(host, current_snapshot.metadata_edit, "before"):
			if host.toolbar_status_label: host.toolbar_status_label.text = "Cannot undo metadata: target is missing or ambiguous."
			return
		host.undo_history.pop_back()
		host.redo_history.append(current_snapshot)
		if host.toolbar_status_label: host.toolbar_status_label.text = "Undo: " + str(current_snapshot.label)
		return
	var previous_snapshot: Dictionary = host.undo_history[host.undo_history.size() - 2]
	if not await _restore_editor_snapshot(previous_snapshot):
		return
	host.undo_history.pop_back()
	host.redo_history.append(current_snapshot)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Undo: %s" % str(previous_snapshot.get("label", "Edit"))

func _apply_instance_history(snapshot: Dictionary, forward: bool) -> bool:
	if snapshot.has("hinge_edit") or snapshot.has("constraint_anchor"):
		return State.StudioJoint.apply(host, snapshot, forward)
	if snapshot.has("group_edit"):
		return State.StudioGroups.apply(host, snapshot.group_edit, forward)
	return State.StudioClipboard.apply(host, snapshot.creation_edit, forward)

func _redo_editor_action() -> void:
	State.ViewportDrag.cancel(host)
	if host.is_restoring_history or host._is_studio_editing_locked(false): return
	if host.roblox_terrain_editor != null:
		host.roblox_terrain_editor.end_stroke()
	if host.redo_history.is_empty():
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Nothing to redo"
		return
	var snapshot: Dictionary = host.redo_history.back()
	if snapshot.has("lighting_edit"):
		if preload("res://addons/roblox_studio/roblox_lighting_inspector.gd").apply(host, snapshot.lighting_edit, "after"):
			host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("gui_edit"):
		if preload("res://addons/roblox_studio/studio_gui_history.gd").apply(host, snapshot.gui_edit, "after"):
			host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("terrain_edit"):
		if _apply_terrain_history(snapshot, "after"):
			host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("group_edit") or snapshot.has("creation_edit") or snapshot.has("hinge_edit"):
		if not _apply_instance_history(snapshot, true): return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("pivot_edit"):
		if not preload("res://addons/roblox_studio/studio_model_pivot.gd").apply(host, snapshot.pivot_edit, "after"):
			if host.toolbar_status_label: host.toolbar_status_label.text = "Pivot history blocked: model or parts changed."
			return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("rig_scale_edit"):
		if not preload("res://addons/roblox_studio/studio_rig_scale.gd").apply(host, snapshot.rig_scale_edit, "after"): return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("outfit_edit"):
		if not preload("res://addons/roblox_studio/studio_rig_outfit_history.gd").apply(host, snapshot.outfit_edit, "after"): return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("avatar_edit"):
		if not preload("res://addons/roblox_studio/studio_avatar_settings.gd").apply_edit(host, snapshot.avatar_edit, "after"): return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("presence_edit"):
		if not preload("res://addons/roblox_studio/studio_tree_commands.gd").apply_presence(host, snapshot.presence_edit, false, snapshot.get("manifest_entries", {})): return
		host.redo_history.pop_back()
		host.undo_history.append(snapshot)
		return
	if snapshot.has("property_edit"):
		if not preload("res://addons/roblox_studio/studio_property_commands.gd").apply(host,snapshot.property_edit,"after"): return
		host.redo_history.pop_back()
		host.undo_history.append(snapshot)
		return
	if snapshot.has("tree_edit"):
		if not preload("res://addons/roblox_studio/studio_tree_commands.gd").apply(host,snapshot.tree_edit,"after"): return
		host.redo_history.pop_back()
		host.undo_history.append(snapshot)
		return
	if snapshot.has("color_value_edit"):
		if not preload("res://addons/roblox_studio/studio_color_value_history.gd").apply(host,snapshot.color_value_edit,"after"): return
		host.undo_history.append(host.redo_history.pop_back())
		return
	if snapshot.has("color_edit"):
		if not preload("res://addons/roblox_studio/studio_color_history.gd").apply(host, snapshot.color_edit, "after"): return
		host.redo_history.pop_back()
		host.undo_history.append(snapshot)
		return
	if snapshot.has("metadata_edit"):
		if not preload("res://addons/roblox_studio/studio_metadata_history.gd").apply(host, snapshot.metadata_edit, "after"):
			if host.toolbar_status_label: host.toolbar_status_label.text = "Cannot redo metadata: target is missing or ambiguous."
			return
		host.redo_history.pop_back()
		host.undo_history.append(snapshot)
		if host.toolbar_status_label: host.toolbar_status_label.text = "Redo: " + str(snapshot.label)
		return
	if not await _restore_editor_snapshot(snapshot):
		return
	host.redo_history.pop_back()
	host.undo_history.append(snapshot)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Redo: %s" % str(snapshot.get("label", "Edit"))
