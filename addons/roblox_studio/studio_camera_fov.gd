@tool
extends RefCounted
## Camera3D.fov is the authority used by Luau and _serialize_node_properties.
## Keep these edits out of geometry snapshot restore, which recreates Parts.
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")


static func build(panel: RefCounted, parent: VBoxContainer, camera: Camera3D) -> void:
	var host: Node = panel._studio
	var controls := HBoxContainer.new()
	var slider := HSlider.new()
	var field := SpinBox.new()
	field.name = "CameraFovNumber"
	field.custom_minimum_size.x = 54
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for input: Range in [slider, field]:
		input.min_value = 1.0
		input.max_value = 120.0
		input.step = 1.0 if input == slider else 0.01
		input.set_value_no_signal(camera.fov)
		panel._style_property_control(input)
		controls.add_child(input)
	var gesture := {}
	slider.drag_started.connect(func(): gesture["drag"] = true)
	slider.drag_ended.connect(func(_changed: bool): gesture.clear())
	slider.value_changed.connect(_edit.bind(host, camera, slider, field, gesture))
	field.value_changed.connect(_edit.bind(host, camera, field, slider, {}))
	panel._row(parent, "FieldOfView", controls)


static func _valid(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= 1.0 and value <= 120.0


static func _allowed(host: Node, camera: Camera3D) -> bool:
	return is_instance_valid(host) and is_instance_valid(camera) and not camera.is_queued_for_deletion() \
		and camera.is_inside_tree() and host.is_ancestor_of(camera) and camera != host.camera \
		and camera.get_meta("roblox_class", "") in ["Camera", "ViewportCamera"] \
		and not host._is_studio_property_editing_locked() and is_instance_valid(host.data_model)


static func _edit(value: float, host: Node, camera: Camera3D, source: Range, other: Range, gesture: Dictionary) -> void:
	if not _allowed(host, camera) or not source.is_inside_tree() or not host.inspector_panel.is_ancestor_of(source) \
			or host.editor_selection.get_nodes() != [camera] or not _valid(value) or not _valid(camera.fov):
		if is_instance_valid(camera): source.set_value_no_signal(camera.fov)
		return
	other.set_value_no_signal(value)
	var before := camera.fov
	if is_equal_approx(before, value): return
	camera.fov = value
	if host.studio_playtest_active: return
	# A held mouse gesture may emit many previews. Coalesce only while the
	# same history record is still at the tip and has not been changed.
	if gesture.get("drag", false) and gesture.has("entry") and not host.undo_history.is_empty() and host.redo_history.is_empty() \
			and is_same(gesture.entry, host.undo_history.back()):
		var change: Dictionary = gesture.entry.property_edit[0]
		if change.after == before:
			change.after = camera.fov
			if change.camera_before == camera.fov:
				host.undo_history.pop_back()
				gesture.erase("entry")
			return
	var delta := {"target": weakref(camera), "ref": host.data_model._ensure_node_ref(camera),
		"key": "FieldOfView", "camera_before": before, "after": camera.fov}
	var entry := {"label": "Edit FieldOfView", "property_edit": [delta]}
	History.append(host, entry)
	if gesture.get("drag", false): gesture["entry"] = entry


static func apply(host: Node, change: Dictionary, state: String) -> bool:
	if state not in ["before", "after"] or change.get("key") != "FieldOfView" or change.size() != 5: return false
	if not change.get("target") is WeakRef or not change.get("ref") is String or change.ref.is_empty(): return false
	if not _valid(change.get("camera_before")) or not _valid(change.get("after")): return false
	var camera := change.target.get_ref() as Camera3D
	if not is_instance_valid(camera) or not host.is_ancestor_of(camera):
		camera = Resolver._resolve_ref(host, change.ref) as Camera3D
	if not _allowed(host, camera) or host.studio_playtest_active or camera.get_meta("roblox_ref", "") != change.ref: return false
	if camera.fov != (change.after if state == "before" else change.camera_before): return false
	camera.fov = change.camera_before if state == "before" else change.after
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
