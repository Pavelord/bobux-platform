@tool
extends RefCounted
## Editing the authored Workspace camera, not the editor's active viewpoint.
## Native Transform > Origin is separate from the pivot and lens.
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const CameraProjection := preload("res://addons/roblox_runtime/roblox_camera_projection.gd")
const PROP_KEYS := ["CFrame", "BobuxPosition", "BobuxRotation"]


static func _dormant(host: Node, camera: Camera3D) -> bool:
	return is_instance_valid(host) and is_instance_valid(camera) and camera.is_inside_tree() \
		and not camera.is_queued_for_deletion() and camera.get_parent() == host.placement_parent \
		and camera != host.camera and not CameraProjection.is_current(camera) \
		and camera.get_meta("roblox_class", "") == "Camera" and not host.studio_playtest_active


static func _rigid(pose: Transform3D) -> bool:
	return pose.is_finite() and pose.origin.length_squared() < 1e20 and is_equal_approx(pose.basis.determinant(),1.0) \
		and pose.basis.get_scale().is_equal_approx(Vector3.ONE)


static func _can_edit(host: Node, camera: Camera3D) -> bool:
	if not _dormant(host, camera) or not host.is_ancestor_of(camera) or not is_instance_valid(host.data_model) \
			or host.is_restoring_history or host._is_studio_property_editing_locked() \
			or not _rigid(camera.global_transform) or not _rigid(camera.get_parent().global_transform): return false
	var props: Variant = camera.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed() or props.is_read_only() or camera.has_meta("CFrame"): return false
	return _valid_state(_capture(camera))


static func _wrapper(camera: Camera3D) -> Variant:
	return camera.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(camera)


static func build(panel: RefCounted, parent: VBoxContainer, camera: Camera3D) -> void:
	var host: Node = panel._studio
	if not _dormant(host,camera): return
	var current: Transform3D = _wrapper(camera)._godot_transform_to_roblox(camera.global_transform)
	if not _rigid(current): return
	var transform: VBoxContainer = panel._add_section(parent,"Transform")
	var origin: VBoxContainer = panel._add_section(transform,"Origin")
	var editable := _can_edit(host,camera)
	var degrees := current.basis.get_euler(EULER_ORDER_YXZ) * (180.0 / PI)
	panel._vec3_row(origin, "Position", current.origin, 0.001, -1e7, 1e7, _edit.bind(host,camera,false) if editable else Callable())
	panel._vec3_row(origin, "Orientation", degrees, 0.001, -36000, 36000, _edit.bind(host,camera,true) if editable else Callable())
	panel._finish_sections(transform)


static func _capture(camera: Camera3D) -> Dictionary:
	var props: Dictionary = camera.get_meta("roblox_properties", {})
	var state := {"pose":camera.transform}
	for key in PROP_KEYS:
		if props.has(key): state[key] = props[key]
	return state


static func _triple(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for number in value:
		if not (number is float or number is int) or not is_finite(float(number)): return false
	return true


static func _valid_state(state: Dictionary) -> bool:
	if not state.get("pose") is Transform3D or not _rigid(state.pose): return false
	for key in state:
		if key == "pose": continue
		if key not in PROP_KEYS: return false
		if key != "CFrame":
			if not _triple(state[key]): return false
			continue
		var frame: Variant = state[key]
		if not frame is Dictionary or frame.is_typed() or not _triple(frame.get("position")): return false
		if not frame.get("rotation") is Array or frame.rotation.size() != 3: return false
		for row in frame.rotation:
			if not _triple(row): return false
	return true


static func _components(v: Vector3) -> Array:
	return [v.x,v.y,v.z]


static func _after(before: Dictionary, local: Transform3D, authored: Transform3D) -> Dictionary:
	var next := {"pose":local}
	var frame: Dictionary = before.get("CFrame",{}).duplicate(false)
	frame.position = _components(authored.origin)
	var rows := authored.basis.transposed()
	frame.rotation = [_components(rows.x),_components(rows.y),_components(rows.z)]
	next.CFrame = frame
	if before.has("BobuxPosition"): next.BobuxPosition = _components(local.origin)
	if before.has("BobuxRotation"): next.BobuxRotation = _components(local.basis.get_euler() * (180.0 / PI))
	return next


static func _write(camera: Camera3D, state: Dictionary) -> void:
	var props: Dictionary = camera.get_meta("roblox_properties", {}).duplicate(false)
	for key in PROP_KEYS:
		if state.has(key): props[key] = state[key]
		else: props.erase(key)
	camera.transform = state.pose
	camera.set_meta("roblox_properties", props)


static func _edit(value: Vector3, host: Node, camera: Camera3D, rotation: bool) -> void:
	if not _can_edit(host,camera) or host.editor_selection.get_nodes() != [camera] or not value.is_finite(): return
	var bound := 36000.0 if rotation else 1e7
	if value.abs()[value.abs().max_axis_index()] > bound: return
	var wrapper: Variant = _wrapper(camera)
	var authored: Transform3D = wrapper._godot_transform_to_roblox(camera.global_transform)
	var world := camera.global_transform
	if rotation:
		authored.basis = Basis.from_euler(value * (PI / 180.0), EULER_ORDER_YXZ)
		world.basis = wrapper._roblox_transform_to_godot(authored).basis
	else:
		authored.origin = value
		world.origin = wrapper._roblox_point_to_godot(value)
	if not _rigid(world): return
	var local_pose: Transform3D = camera.get_parent().global_transform.affine_inverse() * world
	if rotation and local_pose.basis.is_equal_approx(camera.basis):
		host.call_deferred("_on_properties_filter_changed",host.properties_filter_edit.text)
		return
	if not rotation and local_pose.origin == camera.position: return
	var before := _capture(camera)
	var after := _after(before,local_pose,authored)
	if not _valid_state(after): return
	var change := {"target":weakref(camera), "ref":host.data_model._ensure_node_ref(camera), "origin_before":before, "after":after}
	_write(camera, after)
	History.append(host, {"label":"Edit Camera Orientation" if rotation else "Edit Camera Position", "property_edit":[change]})
	if rotation: host.call_deferred("_on_properties_filter_changed", host.properties_filter_edit.text)


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before","after"] or change.size() != 4 or not change.get("target") is WeakRef: return false
	var camera := change.target.get_ref() as Camera3D
	if not _can_edit(host,camera) or not change.get("ref") is String or change.ref.is_empty() or camera.get_meta("roblox_ref","") != change.ref: return false
	if not change.get("origin_before") is Dictionary or not change.get("after") is Dictionary: return false
	if not _valid_state(change.origin_before) or not _valid_state(change.after): return false
	if _capture(camera) != (change.after if direction == "before" else change.origin_before): return false
	_write(camera, change.origin_before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
