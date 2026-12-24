extends RefCounted
## Editor-only reset for a single ordinary Model directly under Workspace.
## Reset on an automatic center pins it. Undo can restore the *absence* of a
## frame; identity would be a different pivot. Never rebase physical parts.
const Wire := preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd")
const Dims := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const Logical := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const Selection := preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const HELP := "Select one unlocked Workspace Model of plain Parts, without a PrimaryPart."


static func _ordinary(host: Node, node: Node) -> bool:
	if not is_instance_valid(node) or not node is Node3D or node is MeshInstance3D \
			or node.is_queued_for_deletion() or not node.is_inside_tree(): return false
	if node.get_parent() != host.placement_parent or not host.is_ancestor_of(node) \
			or str(node.get_meta("roblox_class", "")) != "Model" or node.get_meta("is_roblox_service", false): return false
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.has("BobuxRig") or node.has_meta("bobux_deferred_property_store"): return false
	# Don't guess at old/imported pivots, stale PrimaryPart refs or unknown wire revisions.
	for primary in [props.get("PrimaryPart"), node.get_meta("PrimaryPart", "")]:
		if primary != null and not (primary is String and primary.is_empty()): return false
	if props.has(Wire.FIELD) or not Wire.valid(node.global_transform): return false
	for key in props:
		if key is String and key.begins_with("BobuxLocalModelPivotV"): return false
	if node.has_meta(Wire.AUTHORED):
		var marker: Variant = node.get_meta(Wire.AUTHORED)
		if not marker is bool or not marker or not node.has_meta(Wire.LOCAL): return false
	if node.has_meta(Wire.LOCAL):
		var frame: Variant = node.get_meta(Wire.LOCAL)
		return Wire.valid(frame) and Wire.valid(node.global_transform * frame)
	for key in ["WorldPivot", "WorldPivotData"]:
		if props.has(key) or node.has_meta(key): return false
	return true


static func _plain(child: Node) -> bool:
	return child is MeshInstance3D and not child.is_queued_for_deletion() and child.is_in_group("studio_parts") \
			and str(child.get_meta("roblox_class", "")) == "Part" and child.mesh != null \
			and child.get_meta("roblox_properties", {}) is Dictionary and Logical.children(child).is_empty() \
			and Wire.valid(child.global_transform)


static func displayed(host: Node, model: Node3D) -> Variant:
	if not is_instance_valid(host) or not host.has_method("_get_workspace_stud_scale") or not _ordinary(host, model): return null
	if not model.has_meta(Wire.LOCAL):
		if model.get_child_count() == 0: return null
		for child in model.get_children():
			if not _plain(child): return null
	var engine := host.get_node_or_null("/root/LuaScriptEngine")
	if engine == null: return null
	return engine.BobuxInstance.wrap(model).GetPivot().Position


static func selected(host: Node) -> Node3D:
	if host._is_studio_editing_locked(false) or host.is_restoring_history or host.undo_history.is_empty() \
			or host.explorer_selection_pending or host.is_gizmo_dragging or host.is_box_selecting \
			or host.is_dragging_block or host.active_document_script_id != 0 or host._script_focus_mode: return null
	var nodes: Array = host.editor_selection.get_nodes()
	if nodes.size() != 1 or not _ordinary(host, nodes[0]): return null
	var model := nodes[0] as Node3D
	if Selection.locked(model) or model.get_child_count() == 0: return null
	for child in model.get_children():
		if not _plain(child) or Selection.locked(child): return null
	return model


# Resolve by a unique live reference. A still-alive detached node vetoes
# substitution. A recreated graph must also match every direct Part and pose.
static func _witness(model: Node3D, unit: float) -> Dictionary:
	if not is_finite(unit) or unit <= 0.0 or Selection.locked(model): return {}
	var parts := {}
	for child in model.get_children():
		if not _plain(child) or Selection.locked(child): return {}
		var ref := str(child.get_meta("roblox_ref", ""))
		if ref.is_empty() or ref != ref.strip_edges() or parts.has(ref): return {}
		var size := Dims.read(child, unit)
		if not size.is_finite() or size[size.min_axis_index()] <= 0.0: return {}
		parts[ref] = {"node": weakref(child), "pose": child.transform, "size": size}
	if parts.is_empty(): return {}
	return {"node": weakref(model), "pose": model.global_transform, "parts": parts, "unit": unit}


static func _same_node(old: Dictionary, now: Dictionary) -> bool:
	var original: Node = old.node.get_ref()
	return (original == null or original == now.node.get_ref()) and old.pose.is_equal_approx(now.pose)


static func _matches(old: Dictionary, now: Dictionary) -> bool:
	if old.is_empty() or now.is_empty() or old.unit != now.unit or not _same_node(old, now): return false
	if old.parts.size() != now.parts.size(): return false
	for ref in old.parts:
		if not now.parts.has(ref) or not _same_node(old.parts[ref], now.parts[ref]) \
				or not old.parts[ref].size.is_equal_approx(now.parts[ref].size): return false
	return true


static func _capture(model: Node3D) -> Dictionary:
	if not model.has_meta(Wire.LOCAL): return {}
	return {"frame": model.get_meta(Wire.LOCAL), "authored": model.has_meta(Wire.AUTHORED)}


static func _refresh(host: Node, message: String) -> void:
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	host._update_transform_gizmo()
	host._refresh_part_flags()
	if host.toolbar_status_label: host.toolbar_status_label.text = message


static func reset(host: Node) -> bool:
	var model := selected(host)
	if model == null or not is_instance_valid(host.data_model): return false
	var ref := str(model.get_meta("roblox_ref", ""))
	if ref.is_empty() or ref != ref.strip_edges() or Resolver._resolve_ref(host, ref) != model: return false
	var witness := _witness(model, host._get_workspace_stud_scale())
	if witness.is_empty(): return false
	var before := _capture(model)
	var view: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(model)
	# GetModelCFrame() reads the oriented bounds frame of a Bobux Model.
	var bounds: Variant = view.GetModelCFrame()
	var start: Transform3D = view.GetPivot().transform
	if not Wire.valid(start) or not Wire.valid(bounds.transform): return false
	if not before.is_empty() and start.origin.distance_to(bounds.transform.origin) <= 0.00001 \
			and start.basis.is_equal_approx(bounds.transform.basis):
		if host.toolbar_status_label: host.toolbar_status_label.text = "Pivot already centered."
		return true
	return _commit(host, model, ref, witness, before, view, bounds, false)


# Replacing a selection, even with the same Model, allocates a new WeakRef
# in StudioSelection. A dialog must not follow a newly selected object.
static func position_context(host: Node) -> Dictionary:
	var model := selected(host)
	if model == null or not is_instance_valid(host.data_model) or host.editor_selection._nodes.size() != 1: return {}
	var ref := str(model.get_meta("roblox_ref", ""))
	if ref.is_empty() or ref != ref.strip_edges() or Resolver._resolve_ref(host, ref) != model: return {}
	var witness := _witness(model, host._get_workspace_stud_scale())
	if witness.is_empty(): return {}
	var view: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(model)
	var frame: Transform3D = view.GetPivot().transform
	if not Wire.valid(frame): return {}
	return {"selection": host.editor_selection._nodes[0], "ref": ref, "frame": frame,
			"witness": witness, "before": _capture(model), "undo": host.undo_history.back(),
			"count": Vector2i(host.undo_history.size(), host.redo_history.size()),
			"redo": null if host.redo_history.is_empty() else host.redo_history.back()}


static func set_position(host: Node, request: Dictionary, point: Vector3) -> bool:
	if not point.is_finite() or request.is_empty(): return false
	var now := position_context(host)
	if now.is_empty() or not is_same(now.selection, request.selection) or now.ref != request.ref \
			or now.count != request.count or not is_same(now.undo, request.undo) or not is_same(now.redo, request.redo) \
			or now.frame != request.frame or now.before != request.before or not _matches(request.witness, now.witness): return false
	# Unlike replay, a pending dialog cannot accept even a precisely recreated
	# object, or rely on approximate equality after a small pose/scale edit.
	if now.witness.pose != request.witness.pose: return false
	for ref in now.witness.parts:
		var old: Dictionary = request.witness.parts[ref]
		var current: Dictionary = now.witness.parts[ref]
		if old.node.get_ref() != current.node.get_ref() or old.pose != current.pose or old.size != current.size: return false
	var model := request.selection.get_ref() as Node3D
	if model == null or model != now.witness.node.get_ref(): return false
	var target: Transform3D = now.frame
	if target.origin == point: return true
	target.origin = point
	if not Wire.valid(target): return false
	var engine := host.get_node("/root/LuaScriptEngine")
	var view: Variant = engine.BobuxInstance.wrap(model)
	return _commit(host, model, now.ref, now.witness, now.before, view, engine.BobuxCFrame.new(target), true)


static func _commit(host: Node, model: Node3D, ref: String, witness: Dictionary, before: Dictionary,
		view: Variant, bounds: Variant, numeric: bool) -> bool:
	var local_frame: Transform3D = model.global_transform.affine_inverse() * view._roblox_transform_to_godot(bounds.transform)
	if not Wire.valid(local_frame): return false

	# Keep the existing immutable geometry chain, not a fresh flat snapshot.
	var last: Dictionary = host.undo_history.back()
	var source: Dictionary = last.get("geometry", last)
	var geometry := {}
	for key in ["blocks", "block_file", "block_offsets", "property_stores", "omitted_refs"]:
		if source.has(key): geometry[key] = source[key]
	if not geometry.has("blocks") and not geometry.has("block_file"): return false
	if not view._set(&"WorldPivot", bounds): return false
	model.set_meta(Wire.AUTHORED, true)
	var edit := {"ref": ref, "witness": witness, "before": before, "after": _capture(model)}
	if numeric: edit["position_only"] = true
	host._append_editor_history({"label": "Set Pivot Position" if numeric else "Reset Pivot", "geometry": geometry, "pivot_edit": edit})
	if numeric: _refresh(host, "Pivot position updated. Parts unchanged.")
	else: _refresh(host, "Pinned automatic center." if before.is_empty() else "Pivot centered. Parts unchanged.")
	return true


static func apply(host: Node, edit: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or not is_instance_valid(host.data_model): return false
	if host._is_studio_editing_locked(false) or host.is_restoring_history: return false
	var model := Resolver._resolve_ref(host, str(edit.get("ref", ""))) as Node3D
	if not _ordinary(host, model) or not _matches(edit.get("witness", {}), _witness(model, host._get_workspace_stud_scale())): return false
	var expected := "after" if direction == "before" else "before"
	if _capture(model) != edit.get(expected) or not edit.get(direction) is Dictionary: return false
	var next: Dictionary = edit[direction]
	if next.is_empty():
		for key in ["WorldPivot", "WorldPivotData"]:
			if model.has_meta(key) or model.get_meta("roblox_properties", {}).has(key): return false
	if not next.is_empty() and (next.size() != 2 or not next.get("authored") is bool \
			or not Wire.valid(next.get("frame")) or not Wire.valid(model.global_transform * next.frame)): return false
	host.is_restoring_history = true
	if next.is_empty(): model.remove_meta(Wire.LOCAL)
	else: model.set_meta(Wire.LOCAL, next.frame)
	if next.get("authored", false): model.set_meta(Wire.AUTHORED, true)
	elif model.has_meta(Wire.AUTHORED): model.remove_meta(Wire.AUTHORED)
	host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(model)._notify_property_changed("WorldPivot")
	host.is_restoring_history = false
	var label := "Set Pivot Position" if edit.get("position_only", false) else "Reset Pivot"
	_refresh(host, ("Undo: " if direction == "before" else "Redo: ") + label)
	return true
