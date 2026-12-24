extends RefCounted
## Editor-only authored rigs. The map's Body height and normal Part handles
## are separate features. During a drag use exactly one parent transform;
## bake it through the same ScaleTo path as Luau once, on release.
const Scaling := preload("res://addons/roblox_runtime/roblox_model_scale.gd")
const Dims := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const MIN_FACTOR := 0.01
const MAX_FACTOR := 100.0
const PROPERTY_KEYS := ["Scale", "CFrame", "PivotOffset", "C0", "C1", "Size", "HipHeight"]
const META_KEYS := ["ModelScale", "CFrame", "PivotOffset", "C0", "C1", "HipHeight", Scaling.PIVOT]
var _model: Node3D
var _start: Transform3D
var _local: Transform3D
var _pin: Vector3
var _span: float
var _original: float
var _target: float


static func owns(node: Node) -> bool:
	return is_instance_valid(node) and node is Node3D and node.get_meta("roblox_class", "") == "Model" and node.get_meta("roblox_properties", {}).get("BobuxRig", "") in ["R6", "R15"]


static func _legacy(host: Node, model: Node3D) -> bool:
	# Old editor versions wrote the raw parent size into Scale. A generated
	# rig normally keeps the workspace unit on this node, even at scale 1.
	var raw := model.scale
	var props: Dictionary = model.get_meta("roblox_properties", {})
	return props.has("Scale") and raw.is_equal_approx(Vector3.ONE * Scaling.factor(model)) and not is_equal_approx(raw.x, host._get_workspace_stud_scale())


static func factor(host: Node, model: Node3D) -> float:
	if _legacy(host, model):
		return model.scale.x / float(host._get_workspace_stud_scale())
	return Scaling.factor(model)


func capture(host: Node, face: Vector3) -> bool:
	var selection: Array = host.editor_selection.get_nodes()
	if selection.size() != 1 or not owns(selection[0]): return false
	var center: Vector3 = host.gizmo_drag_start_pivot
	_pin = 2.0 * center - face
	_span = face.distance_to(_pin)
	if not is_finite(_span) or _span <= 0.000001: return false
	_model = selection[0]
	_start = _model.global_transform
	_local = _model.transform
	_original = factor(host, _model)
	_target = _original
	return true


func preview(distance: float) -> float:
	if not is_instance_valid(_model) or not is_finite(distance): return _target
	_target = clampf(_original * (1.0 + distance / _span), MIN_FACTOR, MAX_FACTOR)
	var ratio := _target / _original
	_model.global_transform = Transform3D(_start.basis.scaled_local(Vector3.ONE * ratio), _pin + (_start.origin - _pin) * ratio)
	return _target


func finish(host: Node, commit: bool) -> void:
	if not is_instance_valid(_model) or _model.is_queued_for_deletion(): return
	_model.transform = _local
	if commit and host.editor_selection.get_nodes() == [_model]:
		resize(host, _model, _target, _pin)
	host._update_transform_gizmo()
	host._on_properties_filter_changed(host.properties_filter_edit.text)


static func _snapshot(node: Node) -> Dictionary:
	var source: Dictionary = node.get_meta("roblox_properties", {})
	var state := {"props": {}, "meta": {}}
	for key in PROPERTY_KEYS:
		if source.has(key): state.props[key] = source[key]
	for key in META_KEYS:
		if node.has_meta(key): state.meta[key] = node.get_meta(key)
	if node is Node3D: state["pose"] = node.transform
	return state


static func _capture(host: Node, model: Node3D) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	var pending: Array[Node] = [model]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion(): continue
		pending.append_array(node.get_children())
		var kind: String = node.get_meta("roblox_class", "")
		if not (node is MeshInstance3D and node.is_in_group("studio_parts")) and kind not in ["Model", "Attachment", "Motor6D", "Motor", "Weld", "ManualWeld", "Snap", "Humanoid"]:
			continue
		changes.append({"entry": TreeEdit._endpoint(host, node), "before": _snapshot(node)})
	return changes


static func _restore(node: Node, state: Dictionary) -> void:
	if state.has("pose"): node.transform = state.pose
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	for key in PROPERTY_KEYS:
		if state.props.has(key): props[key] = state.props[key]
		else: props.erase(key)
	node.set_meta("roblox_properties", props)
	for key in META_KEYS:
		if state.meta.has(key): node.set_meta(key, state.meta[key])
		elif node.has_meta(key): node.remove_meta(key)
	if node.has_meta(Scaling.CACHE): node.remove_meta(Scaling.CACHE)


static func apply(host: Node, changes: Array, direction: String) -> bool:
	# Resolve everything first. Never restore just half a character, or
	# replace a rig with loose Parts from the legacy block-only snapshot.
	var nodes: Array[Node] = []
	for row in changes:
		var node := TreeEdit._resolve(host, row.entry)
		if not is_instance_valid(node): return false
		if not nodes.is_empty() and not nodes[0].is_ancestor_of(node): return false
		nodes.append(node)
	if nodes.is_empty() or not owns(nodes[0]): return false
	for i in nodes.size():
		_restore(nodes[i], changes[i][direction])
	for node in nodes:
		if node is MeshInstance3D:
			host._update_block_collision(node)
			for child in node.get_children():
				if child.has_method("refresh_face"): child.refresh_face()
	host._update_transform_gizmo()
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true


static func resize(host: Node, model: Node3D, requested: float, pin: Variant = null) -> bool:
	if not owns(model) or not is_instance_valid(host) or not host.is_ancestor_of(model) or model.is_queued_for_deletion(): return false
	if host.is_restoring_history or host._is_studio_editing_locked() or not is_finite(requested) or requested <= 0.0: return false
	var target := clampf(requested, MIN_FACTOR, MAX_FACTOR)
	var start := factor(host, model)
	if is_equal_approx(start, target): return true
	var engine := host.get_node("/root/LuaScriptEngine")
	var wrapper: Variant = engine.BobuxInstance.wrap(model)
	var pivot: Vector3 = wrapper._roblox_point_to_godot(wrapper.GetPivot().Position)
	var offset := Vector3.ZERO
	if pin is Vector3: offset = (pin - pivot) * (1.0 - target / start)
	if not pivot.is_finite() or not offset.is_finite(): return false
	var changes := _capture(host, model)
	var unit := float(host._get_workspace_stud_scale())
	if _legacy(host, model):
		# Legacy children and Motor6D offsets were never scaled. Rebase the
		# parent only at edit time, never when inspecting or opening a map.
		model.scale = Vector3.ONE * unit
		model.set_meta("ModelScale", 1.0)
		if model.has_meta(Scaling.CACHE): model.remove_meta(Scaling.CACHE)
	var before := Scaling.factor(model)
	var error := Scaling.resize(wrapper, target, engine.BobuxInstance.wrap, engine.BobuxInstance._spatial_pose, engine.BobuxInstance._write_spatial_pose)
	if not error.is_empty():
		_restore(model, changes[0].before)
		if host.toolbar_status_label: host.toolbar_status_label.text = error
		return false
	# Properties.Scale uses the model pivot. A handle additionally moves the
	# pivot to keep the opposite face (the soles for a top grip) in place.
	if not offset.is_zero_approx(): model.global_position += offset
	for row in changes:
		var node: Node = row.entry.weak.get_ref()
		var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
		match node.get_meta("roblox_class", ""):
			"Model":
				props["Scale"] = Scaling.factor(node)
			"Humanoid":
				var height: Variant = node.get_meta("HipHeight", props.get("HipHeight", 0.0))
				if (height is int or height is float) and is_finite(height) and height != 0:
					props["HipHeight"] = float(height) * (target / before)
					if node.has_meta("HipHeight"): node.set_meta("HipHeight", props.HipHeight)
		if node is MeshInstance3D:
			var size := Dims.read(node, unit)
			props["Size"] = [size.x, size.y, size.z]
			host._update_block_collision(node)
		node.set_meta("roblox_properties", props)
		row["after"] = _snapshot(node)
	host._update_transform_gizmo()
	host._commit_editor_history("Scale Character")
	host.undo_history[-1]["rig_scale_edit"] = changes
	return true
