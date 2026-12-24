extends RefCounted
## Editor-only direct Part -> Attachment transforms. Logical offsets are studs,
## not the backend's inverse-sized local translation or its decomposed Euler angles.
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Frames := preload("res://scripts/player/humanoid/character_frame.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const Selection := preload("res://addons/roblox_studio/studio_viewport_selection.gd")


static func _mutable(props: Variant) -> bool:
	return props is Dictionary and not props.is_read_only() and not props.is_typed()


static func _unlocked(item: Node) -> bool:
	return _mutable(item.get_meta("roblox_properties", {})) and not Selection.locked(item)


static func _valid_state(saved: Variant) -> bool:
	if not saved is Dictionary or not saved.get("had_props") is bool: return false
	if not saved.get("pose") is Transform3D or not Frames.frame_error(saved.pose).is_empty(): return false
	if saved.size() != 2 + int(saved.has("prop")) + int(saved.has("direct")) + int(saved.has("fallback")): return false
	if not saved.had_props and (saved.has("prop") or saved.has("fallback")): return false
	if saved.has("fallback"):
		if saved.has("prop") or saved.has("direct"): return false
		var offset: Variant = saved.fallback
		return (offset is Vector3 and offset.is_finite()) or Codec._numbers(offset, 3)
	for key in ["prop", "direct"]:
		if not saved.has(key): continue
		var raw: Variant = saved[key]
		if not (raw is Transform3D or (raw is Dictionary and raw.get(Codec.MARKER) == "CFrame")): return false
		var decoded: Variant = Codec.decode(raw)
		if not decoded is Transform3D or not Frames.frame_error(decoded).is_empty(): return false
	return true


# Only the editor's saved-map open path, after the final parenting pass. Old
# position/Euler/size records cannot represent inverse Part sizing + rotation.
static func restore_loaded_frames(host: Node, blocks: Array) -> void:
	if host.studio_playtest_active or host.has_meta("_rbxl_staging_document"): return
	var world: Node3D = host.placement_parent
	if not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion(): return
	if not is_same(world.get_meta("_bobux_studio_workspace", false), true): return
	if world.has_meta("room_id") or world.has_meta("bobux_network_role") or world.has_meta("_bobux_replica_workspace_id"): return
	var manifest: Dictionary = host.current_roblox_place_manifest
	if manifest.get("schema") != "bobux.roblox_manifest.v2" or manifest.has("format"): return
	var refs: Variant = world.get_meta("_bobux_manifest_refs", {})
	var entries: Variant = manifest.get("instances")
	var root_ref: String = str(world.get_meta("roblox_ref", ""))
	if not refs is Dictionary or not entries is Array or root_ref.is_empty() or refs.get(root_ref) != world: return
	# Count only relevant IDs, once per load. No scene scans or ref generation.
	var pins := {}
	var counts := {}
	counts[root_ref] = 0
	for item in entries:
		if not item is Dictionary or item.get("class") != "Attachment" or item.get("parent_class") != "Part": continue
		if item.get("root_class") != "Workspace" or item.get("root_ref") != root_ref: continue
		if not item.get("ref") is String or not item.get("parent_ref") is String: continue
		if item.ref.strip_edges().is_empty() or item.parent_ref.strip_edges().is_empty(): continue
		var fields: Variant = item.get("properties")
		if not fields is Dictionary or not fields.get("CFrame") is Dictionary or fields.CFrame.get(Codec.MARKER) != "CFrame": continue
		pins[item.ref] = item
		counts[item.ref] = 0
		counts[item.parent_ref] = 0
	if pins.is_empty(): return
	for group in ["instances", "services", "gui", "scripts", "tools", "storage_libraries", "blocks"]:
		var rows: Variant = blocks if group == "blocks" else manifest.get(group, [])
		if not rows is Array: return
		var key: String = "roblox_ref" if group == "blocks" else "ref"
		for row in rows:
			if not row is Dictionary: continue
			var id := str(row.get(key, "")).strip_edges()
			if counts.has(id): counts[id] += 1
	if counts[root_ref] != 1: return
	for id in pins:
		var item: Dictionary = pins[id]
		if counts[id] != 1 or counts[item.parent_ref] != 1: continue
		if not is_instance_valid(refs.get(id)) or not is_instance_valid(refs.get(item.parent_ref)): continue
		var node := refs[id] as Node3D
		var part := refs[item.parent_ref] as MeshInstance3D
		if node == null or part == null or node.get_parent() != part or node.top_level or node.has_meta("CFrame"): continue
		if node.is_queued_for_deletion() or part.is_queued_for_deletion() or not world.is_ancestor_of(part): continue
		if node.get_meta("roblox_ref", "") != id or node.get_meta("roblox_class", "") != "Attachment": continue
		if not part.is_in_group("studio_parts") or part.get_meta("roblox_ref", "") != item.parent_ref or part.get_meta("roblox_class", "") != "Part": continue
		_restore_frame(host, node, part, item.properties)


static func _restore_frame(host: Node, node: Node3D, part: MeshInstance3D, fields: Dictionary) -> void:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.get("CFrame") != fields.CFrame: return
	for key in ["BobuxPosition", "BobuxRotation", "BobuxSize"]:
		if not Codec._numbers(fields.get(key), 3) or props.get(key) != fields[key]: return
	var frame: Variant = Codec.decode(fields.CFrame)
	if not frame is Transform3D or not Frames.frame_error(frame).is_empty(): return
	if frame.basis.determinant() <= 0.0 or not frame.basis.is_equal_approx(frame.basis.orthonormalized()): return
	var base := part.global_transform
	if not Frames.frame_error(base).is_empty() or base.basis.determinant() <= 0.0: return
	var api: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	var pose: Transform3D = base.affine_inverse() * api._attachment_world_pose()
	if not Frames.frame_error(pose).is_empty() or node.transform.is_equal_approx(pose): return
	# Repair only a witnessed loss of shear, never a custom TRS or a moved node.
	var legacy := Transform3D(pose.basis.orthonormalized().scaled_local(pose.basis.get_scale()), pose.origin)
	if node.transform.is_equal_approx(legacy):
		node.transform = Transform3D(pose.basis, node.position)


static func _capture(node: Node3D) -> Dictionary:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary: return {}
	var saved := {"had_props": node.has_meta("roblox_properties"), "pose": node.transform}
	if props.has("CFrame"): saved.prop = props.CFrame
	if node.has_meta("CFrame"): saved.direct = node.get_meta("CFrame")
	if not saved.has("prop") and not saved.has("direct") and props.has("Position"): saved.fallback = props.Position
	return saved.duplicate(true) if _valid_state(saved) else {}


static func build(panel: RefCounted, host: Node, section: VBoxContainer, node: Node3D) -> bool:
	var part := node.get_parent() as MeshInstance3D
	if part == null or not part.is_in_group("studio_parts") or not is_instance_valid(host): return false
	if not host.placement_parent.is_ancestor_of(part) or node.get_meta("roblox_class", "") != "Attachment": return false
	# Legacy untagged RBXL records stay on their original path; this editor
	# handles typed CFrames or the documented local Position fallback.
	var props: Variant = node.get_meta("roblox_properties", {})
	var raw: Variant = node.get_meta("CFrame") if node.has_meta("CFrame") else (props.get("CFrame") if props is Dictionary else null)
	if raw is Dictionary and not raw.has(Codec.MARKER) and (raw.get("position") is Array or raw.get("rotation") is Array): return false
	var prior := _capture(node)
	if prior.is_empty() or node.top_level or not Frames.frame_error(part.global_transform).is_empty():
		panel._string_row(section, "CFrame", "Unavailable", Callable())
		return true
	# Short-lived reader only; wrap() caches a wrapper on the authored node.
	var api: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	var context := {"target": weakref(node), "holder": weakref(part), "ref": str(node.get_meta("roblox_ref", "")),
		"parent_ref": str(part.get_meta("roblox_ref", "")), "base": part.global_transform,
		"unit": api._stud_scale(), "attachment_before": prior}
	var editable: bool = not host._is_studio_editing_locked(false) and not host.is_restoring_history \
		and _unlocked(node) and _unlocked(part) and not context.ref.is_empty() and not context.parent_ref.is_empty()
	for key in ["Position", "Orientation"]:
		var edit: Callable = _submit.bind(weakref(host), weakref(section), context, key) if editable else Callable()
		var limit := 10000.0 if key == "Position" else 360.0
		panel._vec3_row(section, key, api.GetProperty(key), 0.05 if key == "Position" else 1.0, -limit, limit, edit)
	return true


static func _submit(value: Variant, owner: WeakRef, row: WeakRef, context: Dictionary, key: String) -> void:
	var host := owner.get_ref() as Node
	var section := row.get_ref() as Control
	var node := context.target.get_ref() as Node3D
	var part := context.holder.get_ref() as MeshInstance3D
	if not is_instance_valid(host) or not is_instance_valid(section) or not section.is_inside_tree(): return
	if not section.is_visible_in_tree() or section.is_queued_for_deletion() or not host.inspector_panel.is_ancestor_of(section): return
	if not is_instance_valid(node) or not is_instance_valid(part) or node.get_parent() != part: return
	if host._is_studio_editing_locked(false) or host.is_restoring_history or host.undo_history.is_empty(): return
	if host.explorer_selection_pending or host.editor_selection.get_nodes() != [node]: return
	if not value is Vector3 or not value.is_finite(): return
	var magnitude: Vector3 = value.abs()
	if magnitude[magnitude.max_axis_index()] > (10000.0 if key == "Position" else 360.0): return
	if not _unlocked(node) or not _unlocked(part) or _capture(node) != context.attachment_before or part.global_transform != context.base:
		host._on_properties_filter_changed(host.properties_filter_edit.text)
		return
	var api: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	var frame: Transform3D = api._attachment_local_frame()
	if key == "Position":
		if frame.origin == value: return
		frame.origin = value
	else:
		var rotation := Basis.from_euler(value * (PI / 180.0), EULER_ORDER_YXZ)
		if frame.basis.is_equal_approx(rotation):
			host._on_properties_filter_changed(host.properties_filter_edit.text)
			return
		frame.basis = rotation
	commit_frame(host, context, key, frame, part, api)


# Properties and the viewport share one typed, target-specific history path.
static func commit_frame(host: Node, context: Dictionary, key: String, frame: Transform3D, part: MeshInstance3D, api: Variant) -> void:
	# Match the Luau reader, without invoking any runtime replication callback.
	var mirror: Basis = api._coordinate_mirror_basis()
	var relative := Transform3D(mirror * frame.basis * mirror, api._roblox_velocity_to_godot(frame.origin))
	var pose: Transform3D = part.global_transform.affine_inverse() * (api._attachment_parent_pose(part) * relative)
	if not Frames.frame_error(pose).is_empty(): return
	var change := context.duplicate(false)
	change.key = key
	change.after = {"had_props": true, "prop": Codec.encode(frame), "pose": pose}
	if not apply(host, change, "after"):
		host._on_properties_filter_changed(host.properties_filter_edit.text)
		return
	preload("res://addons/roblox_studio/studio_gui_history.gd").append(host, {
		"label": "Edit Attachment " + key, "property_edit": [change]
	})


# A populated cache can outlive a Properties refresh. Update only this record;
# never rebuild other instances or invent persistent references during replay.
static func _cache_index(rows: Array, change: Dictionary) -> int:
	var found := -1
	for i in rows.size():
		var entry: Variant = rows[i]
		if not entry is Dictionary or entry.get("ref") != change.ref: continue
		if found != -1 or entry.get("class") != "Attachment" or entry.get("parent_ref") != change.parent_ref: return -2
		if not _mutable(entry) or not _mutable(entry.get("properties")): return -2
		found = i
	return found


static func apply(host: Node, change: Dictionary, state: String) -> bool:
	if state not in ["before", "after"] or host._is_studio_editing_locked(false) or host.is_restoring_history: return false
	if not is_instance_valid(host.data_model) or not is_instance_valid(host.placement_parent): return false
	if change.size() != 9 or not change.get("key") is String or change.key not in ["Position", "Orientation"]: return false
	if not change.get("target") is WeakRef or not change.get("holder") is WeakRef: return false
	for field in ["ref", "parent_ref"]:
		if not change.get(field) is String or change[field].strip_edges().is_empty(): return false
	if not change.get("base") is Transform3D or not Frames.frame_error(change.base).is_empty(): return false
	if not change.get("unit") is float or not is_finite(change.unit) or change.unit <= 0.0: return false
	if not _valid_state(change.get("attachment_before")) or not _valid_state(change.get("after")): return false
	if change.after.size() != 3 or not change.after.get("prop") is Dictionary or change.attachment_before == change.after: return false
	var node := change.target.get_ref() as Node3D
	var part := change.holder.get_ref() as MeshInstance3D
	if not is_instance_valid(node) or not is_instance_valid(part) or node.get_parent() != part: return false
	if not node.is_inside_tree() or node.is_queued_for_deletion() or part.is_queued_for_deletion(): return false
	if node.top_level or node.get_meta("roblox_class", "") != "Attachment" or not part.is_in_group("studio_parts"): return false
	if not _unlocked(node) or not _unlocked(part): return false
	if not host.placement_parent.is_ancestor_of(part) or part.global_transform != change.base: return false
	if Resolver._resolve_ref(host, change.ref) != node or Resolver._resolve_ref(host, change.parent_ref) != part: return false
	if host.get_node("/root/LuaScriptEngine").BobuxInstance.stud_scale_for(node) != change.unit: return false
	var current := _capture(node)
	if current.is_empty(): return false
	var expected: Dictionary = change.after if state == "before" else change.attachment_before
	if not expected.had_props and not node.get_meta("roblox_properties", {}).is_empty(): current.had_props = false
	if current != expected: return false
	var next: Dictionary = change.attachment_before if state == "before" else change.after
	if not next.has("prop") and not next.has("direct") and next.get("fallback") != node.get_meta("roblox_properties", {}).get("Position"): return false
	var manifest: Dictionary = host.current_roblox_place_manifest
	var entries: Variant = manifest.get("instances", [])
	if not _mutable(manifest) or not entries is Array or entries.is_read_only(): return false
	var index := _cache_index(entries, change)
	if index == -2: return false
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if next.has("prop"): props.CFrame = next.prop.duplicate(true) if next.prop is Dictionary else next.prop
	else: props.erase("CFrame")
	if next.had_props or not props.is_empty(): node.set_meta("roblox_properties", props)
	else: node.remove_meta("roblox_properties")
	if next.has("direct"): node.set_meta("CFrame", next.direct.duplicate(true) if next.direct is Dictionary else next.direct)
	else: node.remove_meta("CFrame")
	node.transform = next.pose
	if index >= 0:
		var live: Dictionary = host.data_model._serialize_node_properties(node, "Attachment", false, false)
		var entry: Dictionary = entries[index].duplicate(false)
		var fields: Dictionary = entry.properties.duplicate(false)
		for field in ["CFrame", "BobuxPosition", "BobuxRotation", "BobuxSize"]:
			if live.has(field): fields[field] = live[field]
			else: fields.erase(field)
		entry.properties = fields
		var updated := manifest.duplicate(false)
		updated.instances = entries.duplicate(false)
		updated.instances[index] = entry
		host.current_roblox_place_manifest = updated
	if not host.explorer_selection_pending and host.editor_selection.get_nodes() == [node] and node.get_parent() == part and part.global_transform == change.base:
		host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
