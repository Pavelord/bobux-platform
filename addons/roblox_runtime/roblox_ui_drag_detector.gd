extends Node

const Dimensions = preload("res://addons/roblox_runtime/roblox_dimensions.gd")
const Gui = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const ENUM_NAMESPACE = preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd")
const ENUMS := {
	"BoundingBehavior": "UIDragDetectorBoundingBehavior",
	"DragRelativity": "UIDragDetectorDragRelativity",
	"DragSpace": "UIDragDetectorDragSpace",
	"DragStyle": "UIDragDetectorDragStyle",
	"ResponseStyle": "UIDragDetectorResponseStyle",
	"UIDragSpeedAxisMapping": "UIDragSpeedAxisMapping",
}
const DIMENSIONS := ["DragUDim2", "MinDragTranslation", "MaxDragTranslation", "SelectionModeDragSpeed"]
const NUMBERS := {"DragRotation": 0.0, "MinDragAngle": 0.0, "MaxDragAngle": 0.0, "SelectionModeRotateSpeed": 90.0}
const REFERENCES := ["BoundingUI", "ReferenceUIInstance"]
const EVENTS := ["DragStart", "DragContinue", "DragEnd"]

var _view_ref: WeakRef
var _fit := 1.0
var _drag_delta: Variant
var _applied_delta: Variant
var _drag_angle := 0.0
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _center := Vector2.ZERO
var _object_center := Vector2.ZERO
var _start_rect := Rect2()
var _start_position: Variant
var _start_rotation := 0.0
var _is_dragging := false
var _style_callback: WeakRef
var _constraint_callbacks: Array[Dictionary] = []
var _reference_targets: Dictionary = {}

func property_value(key: String) -> Variant:
	var properties: Dictionary = get_meta("roblox_properties", {})
	match key:
		"DragUDim2":
			if _drag_delta != null:
				return _drag_delta
		"DragRotation":
			return _drag_angle
		"Enabled":
			return properties.get(key, true)
		"DragAxis":
			return Gui._vector2_from_variant(properties.get(key), Vector2.RIGHT)
		"CursorIcon", "ActivatedCursorIcon":
			return str(properties.get(key, ""))
	if key in DIMENSIONS:
		var fallback := Vector2(300, 300) if key == "SelectionModeDragSpeed" else Vector2.ZERO
		return Dimensions.from_gui_record(properties.get(key), fallback)
	if ENUMS.has(key):
		return int(properties.get(key, 0))
	return properties.get(key, NUMBERS.get(key))

func has_drag_property(key: String) -> bool:
	return key in DIMENSIONS or key in REFERENCES or ENUMS.has(key) or NUMBERS.has(key) or key in ["Enabled", "DragAxis", "CursorIcon", "ActivatedCursorIcon"]

func set_property_value(key: String, value: Variant) -> bool:
	if key in DIMENSIONS:
		if not Dimensions.is_kind(value, "UDim2"):
			return false
		if key == "DragUDim2":
			if property_value(key)._data != value._data:
				_assign_translation(value)
			return true
		value = Dimensions.to_gui_record(value)
	elif ENUMS.has(key):
		value = _enum_value(ENUMS[key], value)
		if value == null:
			return false
	elif NUMBERS.has(key):
		if not (value is int or value is float or (value is String and value.is_valid_float())):
			return false
		value = float(value)
		if not is_finite(value):
			return false
		if key == "DragRotation":
			if _drag_angle != value:
				_set_angle(value, not _is_dragging)
			return true
	elif key == "Enabled":
		value = value != null and (not value is bool or value)
	elif key == "DragAxis":
		if not value is Vector2:
			return false
		if not value.is_finite() or value.is_zero_approx():
			return true
		var axis: Vector2 = value.normalized()
		value = [axis.x, axis.y]
	elif key in REFERENCES:
		if value != null and not (value is Object and value.has_method("GetNode")):
			return false
		return assign_reference(key, value.GetNode() if value != null else null)
	elif key in ["CursorIcon", "ActivatedCursorIcon"]:
		if not value is String:
			return false
	else:
		return false
	var props: Dictionary = get_meta("roblox_properties", {}).duplicate(false)
	if props.get(key) == value:
		return true
	props[key] = value
	set_meta("roblox_properties", props)
	_notify(key)
	if key == "Enabled" and not value and _is_dragging:
		end_drag(_last)
	return true

func _enum_value(domain: String, value: Variant) -> Variant:
	if value is Object and value.has_method("enum_type"):
		var type_: Variant = value.enum_type()
		return value.value() if type_ != null and type_.name() == domain else null
	for option in ENUM_NAMESPACE.DEFINITIONS[domain]:
		if (value is String and value == option[0]) or ((value is int or value is float) and value == option[1]):
			return option[1]
	return null

func attach(view: Control, fit: float) -> void:
	_view_ref = weakref(view)
	_fit = maxf(fit, 0.001)

func reference_node(key: String) -> Control:
	var ref: Variant = get_meta("roblox_properties", {}).get(key)
	var cached: Dictionary = _reference_targets.get(key, {})
	if not cached.is_empty() and cached.ref == ref:
		return cached.target.get_ref() as Control
	var wrapper: Variant = _wrapper(self)._resolve_instance_reference(ref)
	return wrapper.node as Control if wrapper != null and is_instance_valid(wrapper.node) else null

func can_reference(key: String, candidate: Node) -> bool:
	return candidate is Control and (key == "BoundingUI" or not Gui._is_gui_root_class(str(candidate.get_meta("roblox_class", ""))))

func assign_reference(key: String, target: Node) -> bool:
	if key not in REFERENCES or (target != null and not can_reference(key, target)):
		return false
	var current := reference_node(key)
	_bind_reference(key, target)
	if current != target:
		_notify(key)
	return true

func _bind_reference(key: String, target: Node) -> void:
	var properties: Dictionary = get_meta("roblox_properties", {}).duplicate(false)
	if target == null:
		properties.erase(key)
		_reference_targets.erase(key)
	else:
		var ref := str(target.get_meta("roblox_ref", ""))
		if ref.is_empty():
			ref = "runtime:%d" % target.get_instance_id()
			target.set_meta("roblox_ref", ref)
		properties[key] = ref
		_reference_targets[key] = {"ref": ref, "target": weakref(target)}
	set_meta("roblox_properties", properties)

func inherit_clone_state(source: Node, clones: Dictionary) -> void:
	_drag_delta = source.property_value("DragUDim2")
	_drag_angle = source.property_value("DragRotation")
	for key in REFERENCES:
		var target: Control = source.reference_node(key)
		var mapped: Node = clones.get(target.get_instance_id(), target) if target != null else null
		_bind_reference(key, mapped)

func _reference() -> Control:
	var reference := reference_node("ReferenceUIInstance")
	var target := get_parent() as Control
	return reference if reference != null else (target.get_parent_control() if target != null else null)

func reference_position() -> Variant:
	var reference := _reference()
	return _wrapper(reference)._get(&"Position") if reference != null else Dimensions.new_udim2()

func reference_rotation() -> float:
	var reference := _reference()
	var target := reference if reference != null else get_parent() as Control
	return float(_wrapper(target)._get(&"Rotation")) if target != null else 0.0

func register_drag_callback(priority: Variant, connection: RefCounted) -> void:
	if priority == null:
		var previous: Variant = _style_callback.get_ref() if _style_callback != null else null
		if previous != null:
			previous.Disconnect()
		_style_callback = weakref(connection)
		return
	for entry in _constraint_callbacks.duplicate():
		if not _has_callback(entry.connection):
			_constraint_callbacks.erase(entry)
	var entry := {"priority": float(priority), "connection": weakref(connection)}
	# Insert after existing entries with the same priority.
	var index := _constraint_callbacks.size()
	while index > 0 and _constraint_callbacks[index - 1].priority > entry.priority:
		index -= 1
	_constraint_callbacks.insert(index, entry)

func start_drag(point: Vector2) -> bool:
	var visual := _get_view()
	if _is_dragging or visual == null or not get_parent() is Control or not visual.is_visible_in_tree() or not bool(property_value("Enabled")):
		return false
	_start = point
	_last = point
	_start_rect = _global_bounds(visual)
	_object_center = visual.get_global_transform() * (visual.size * 0.5)
	var rotation_reference := _visual_of(reference_node("ReferenceUIInstance"))
	var pivot := rotation_reference if rotation_reference != null else visual
	_center = pivot.get_global_transform() * (pivot.size * 0.5)
	var target: Variant = _wrapper(get_parent())
	_start_position = target._get(&"Position")
	_start_rotation = float(target._get(&"Rotation"))
	_is_dragging = true
	_drag_angle = 0.0
	_applied_delta = Dimensions.new_udim2()
	_drag_delta = _reference_delta(_object_center)
	if _drag_delta == null:
		_drag_delta = _applied_delta
	_fire("DragStart", point)
	return true

func move_drag(point: Vector2) -> void:
	if not _is_dragging or point == _last:
		return
	_last = point
	var visual := _get_view()
	var parent := visual.get_parent_control() if visual != null else null
	if parent == null or is_zero_approx(parent.get_global_transform().determinant()):
		return
	var style := int(property_value("DragStyle"))
	# Keep the proposal in the visual parent's pixels and the drag's relative degrees.
	var motion := Vector3.ZERO
	var translates := style < 2
	var rotates := style == 2
	if style == 2:
		motion.z = rad_to_deg((_start - _center).angle_to(point - _center))
	elif style == 3:
		var output := _call_drag_callback(_style_callback, [point])
		translates = output.has("position")
		rotates = output.has("rotation")
		motion = _apply_callback_output(output, motion, parent, false)
	else:
		var delta := point - _start
		if style == 1:
			var axis: Vector2 = property_value("DragAxis")
			var space := _visual_of(reference_node("ReferenceUIInstance"))
			axis = space.get_global_transform().basis_xform(axis).normalized() if space != null else axis
			delta = axis * axis.dot(delta)
		delta = parent.get_global_transform().affine_inverse().basis_xform(delta)
		motion = Vector3(delta.x, delta.y, 0.0)
	for entry in _constraint_callbacks.duplicate():
		if not _is_dragging or not is_instance_valid(parent):
			return
		if not _has_callback(entry.connection):
			_constraint_callbacks.erase(entry)
			continue
		var argument := _constraint_arguments(motion, parent)
		var output := _call_drag_callback(entry.connection, argument)
		translates = translates or output.has("position")
		rotates = rotates or output.has("rotation")
		motion = _apply_callback_output(output, motion, parent, true)
	if not _is_dragging or not is_instance_valid(parent):
		return
	var transform := parent.get_global_transform()
	var offset := Vector2(motion.x, motion.y)
	if not offset.is_zero_approx():
		offset = transform.affine_inverse().basis_xform(_limit_to_bounds(transform.basis_xform(offset)))
	if translates:
		var minimum := _pixels(property_value("MinDragTranslation"), parent.size)
		var maximum := _pixels(property_value("MaxDragTranslation"), parent.size)
		for axis in 2:
			if minimum[axis] < maximum[axis]:
				offset[axis] = clampf(offset[axis], minimum[axis], maximum[axis])
	var minimum_angle := float(property_value("MinDragAngle"))
	var maximum_angle := float(property_value("MaxDragAngle"))
	var translation: Variant = _drag_units(offset, parent.size)
	var moved_center := _object_center + transform.basis_xform(_pixels(translation, parent.size))
	_set_translation(translation, false, _reference_delta(moved_center))
	_set_angle(clampf(motion.z, minimum_angle, maximum_angle) if rotates and minimum_angle < maximum_angle else motion.z, false)
	_fire("DragContinue", point)

func _has_callback(reference: WeakRef) -> bool:
	var connection: Variant = reference.get_ref() if reference != null else null
	return connection != null and connection.Connected and connection.callback is Callable and connection.callback.is_valid()

func _call_drag_callback(reference: WeakRef, args: Array) -> Dictionary:
	if not _has_callback(reference):
		return {}
	var connection: Variant = reference.get_ref()
	var callback: Callable = connection.callback
	var result: Variant = callback.callv(args)
	return result if result is Dictionary else {}

func _callback_space(parent: Control, space: int) -> Dictionary:
	var control := parent
	var centered := false
	if space == 1:
		while control.get_parent_control() != null and not Gui._is_gui_root_class(str(control.get_meta("roblox_class", ""))):
			control = control.get_parent_control()
	elif space == 2:
		var reference := _visual_of(reference_node("ReferenceUIInstance"))
		if reference != null:
			control = reference
			centered = true
	var transform := control.get_global_transform()
	if centered:
		transform = transform.translated_local(control.size * 0.5)
	if is_zero_approx(transform.determinant()):
		return {"transform": parent.get_global_transform(), "size": parent.size}
	return {"transform": transform, "size": control.size}

func _constraint_arguments(motion: Vector3, parent: Control) -> Array:
	var space := _callback_space(parent, int(property_value("DragSpace")))
	var transform: Transform2D = space.transform
	var parent_transform := parent.get_global_transform()
	var global_motion := parent_transform.basis_xform(Vector2(motion.x, motion.y))
	var rotation := float(motion.z)
	var proposed := transform.affine_inverse().basis_xform(global_motion)
	if int(property_value("DragRelativity")) == 0:
		proposed += transform.affine_inverse() * (parent_transform * _pixels(_start_position, parent.size))
		rotation += _start_rotation + rad_to_deg(parent_transform.get_rotation() - transform.get_rotation())
	return [_drag_units(proposed, space.size), rotation]

func _apply_callback_output(output: Dictionary, motion: Vector3, parent: Control, constraints: bool) -> Vector3:
	if output.is_empty() or not is_instance_valid(parent):
		return motion
	var space_index := int(property_value("DragSpace"))
	var relativity := int(property_value("DragRelativity"))
	if constraints:
		var override_space: Variant = _enum_value(ENUMS["DragSpace"], output.get("space"))
		var override_relativity: Variant = _enum_value(ENUMS["DragRelativity"], output.get("relativity"))
		if override_space != null:
			space_index = override_space
		if override_relativity != null:
			relativity = override_relativity
	var space := _callback_space(parent, space_index)
	var space_transform: Transform2D = space.transform
	var parent_transform := parent.get_global_transform()
	var parent_inverse := parent_transform.affine_inverse()
	var position: Variant = output.get("position")
	if Dimensions.is_kind(position, "UDim2"):
		var pixels := _pixels(position, space.size)
		if pixels.is_finite():
			var offset := parent_inverse.basis_xform(space_transform.basis_xform(pixels))
			if relativity == 0:
				offset = parent_inverse * (space_transform * pixels) - _pixels(_start_position, parent.size)
			motion.x = offset.x
			motion.y = offset.y
	if output.has("rotation"):
		motion.z = float(output.rotation)
		if relativity == 0:
			motion.z += rad_to_deg(space_transform.get_rotation() - parent_transform.get_rotation()) - _start_rotation
	return motion

func _drag_units(pixels: Vector2, extent: Vector2) -> Variant:
	if int(property_value("ResponseStyle")) % 2 == 1:
		return Dimensions.from_scale(pixels.x / maxf(extent.x, 1.0), pixels.y / maxf(extent.y, 1.0))
	return Dimensions.from_offset(roundf(pixels.x / _fit), roundf(pixels.y / _fit))

func _reference_delta(center: Vector2) -> Variant:
	var reference := _visual_of(reference_node("ReferenceUIInstance"))
	if reference == null:
		return null
	var transform := reference.get_global_transform()
	if is_zero_approx(transform.determinant()):
		return null
	var delta := transform.affine_inverse() * center - reference.size * 0.5
	return _drag_units(delta, reference.size)

func _assign_translation(value: Variant) -> void:
	var visual := _get_view()
	var parent := visual.get_parent_control() if visual != null else null
	var reference := _visual_of(reference_node("ReferenceUIInstance"))
	if _is_dragging or parent == null or reference == null or is_zero_approx(parent.get_global_transform().determinant()):
		_set_translation(value, not _is_dragging)
		return
	var center := visual.get_global_transform() * (visual.size * 0.5)
	var desired := reference.get_global_transform() * (reference.size * 0.5 + _pixels(value, reference.size))
	var offset := parent.get_global_transform().affine_inverse().basis_xform(desired - center)
	_set_translation(_drag_units(offset, parent.size), true, value)

func end_drag(point: Vector2) -> void:
	if _is_dragging:
		_is_dragging = false
		_fire("DragEnd", point)

func _exit_tree() -> void:
	_is_dragging = false
	_view_ref = null

func _limit_to_bounds(motion: Vector2) -> Vector2:
	var visual := _visual_of(reference_node("BoundingUI"))
	if visual == null:
		return motion
	var bounds := _global_bounds(visual)
	var behavior := int(property_value("BoundingBehavior"))
	var hit_point := behavior == 2 or (behavior == 0 and not bounds.encloses(_start_rect))
	var minimum := bounds.position - (_start if hit_point else _start_rect.position)
	var maximum := bounds.end - (_start if hit_point else _start_rect.end)
	return motion.clamp(minimum.min(maximum), maximum.max(minimum))

func _global_bounds(visual: Control) -> Rect2:
	var transform := visual.get_global_transform()
	var bounds := Rect2(transform.origin, Vector2.ZERO)
	bounds = bounds.expand(transform * Vector2(visual.size.x, 0.0))
	bounds = bounds.expand(transform * Vector2(0.0, visual.size.y))
	return bounds.expand(transform * visual.size)

func _pixels(value: Variant, extent: Vector2) -> Vector2:
	var data: Array = value._data
	return Vector2(float(data[0]) * extent.x + float(data[1]) * _fit, float(data[2]) * extent.y + float(data[3]) * _fit)

func _set_translation(value: Variant, increment: bool, reported: Variant = null) -> void:
	var delta: Variant = reported if reported != null else value
	var changed: bool = _drag_delta == null or _drag_delta._data != delta._data
	if not changed and _applied_delta != null and _applied_delta._data == value._data:
		return
	_drag_delta = delta
	_applied_delta = value
	if get_parent() is Control and int(property_value("ResponseStyle")) < 2:
		var instance: Variant = _wrapper(get_parent())
		var base: Variant = instance._get(&"Position") if increment else _start_position
		if Dimensions.is_kind(base, "UDim2"):
			var p: Array = base._data
			var d: Array = value._data
			instance._set(&"Position", Dimensions.new_udim2(p[0] + d[0], p[1] + d[1], p[2] + d[2], p[3] + d[3]))
			_update_view()
	if changed:
		_notify("DragUDim2")

func _set_angle(value: float, increment: bool) -> void:
	if _drag_angle == value:
		return
	_drag_angle = value
	if get_parent() is Control and int(property_value("ResponseStyle")) < 2:
		var instance: Variant = _wrapper(get_parent())
		var base := float(instance._get(&"Rotation")) if increment else _start_rotation
		instance._set(&"Rotation", base + value)
		_update_view()
	_notify("DragRotation")

func _update_view() -> void:
	var visual := _get_view()
	var target := get_parent() as Control
	if visual != null and target != null:
		var props: Dictionary = target.get_meta("roblox_properties", {})
		Gui._apply_udim2_layout(visual, props, {"gui_offset_scale": _fit})
		visual.set_meta("_bobux_gui_layout_dirty", true)
		if visual.scale.is_equal_approx(Vector2.ONE):
			visual.pivot_offset = visual.size * 0.5

func _get_view() -> Control:
	return _view_ref.get_ref() as Control if _view_ref != null else null

func _visual_of(node: Control) -> Control:
	if node == null:
		return null
	var visual_ref: Variant = node.get_meta("bobux_gui_view") if node.has_meta("bobux_gui_view") else null
	return visual_ref.get_ref() as Control if visual_ref is WeakRef else null

func _notify(key: String) -> void:
	_wrapper(self)._notify_property_changed(key)

func _fire(event_name: String, point: Vector2) -> void:
	_wrapper(self)._shared_event(event_name).Fire(point)

func _wrapper(node: Node) -> Variant:
	return (Engine.get_main_loop() as SceneTree).root.get_node("LuaScriptEngine").BobuxInstance.wrap(node)
