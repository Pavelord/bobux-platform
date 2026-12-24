extends Node

const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Gui = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const Dimensions = preload("res://addons/roblox_runtime/roblox_dimensions.gd")
const DEFAULTS := {
	"Animated": true, "Circular": false, "EasingDirection": 1, "EasingStyle": 2,
	"FillDirection": 0, "HorizontalAlignment": 1, "VerticalAlignment": 1, "SortOrder": 0,
	"GamepadInputEnabled": true, "ScrollWheelInputEnabled": true, "TouchInputEnabled": true,
	"TweenTime": 1.0,
}
const STYLES := [Tween.TRANS_LINEAR, Tween.TRANS_SINE, Tween.TRANS_BACK, Tween.TRANS_QUAD, Tween.TRANS_QUART, Tween.TRANS_QUINT, Tween.TRANS_BOUNCE, Tween.TRANS_ELASTIC, Tween.TRANS_EXPO, Tween.TRANS_CIRC, Tween.TRANS_CUBIC]
const EASE := [Tween.EASE_IN, Tween.EASE_OUT, Tween.EASE_IN_OUT]
const ENUM_KEYS := ["EasingDirection", "EasingStyle", "FillDirection", "HorizontalAlignment", "VerticalAlignment", "SortOrder"]
const ENUM_NAMESPACE = preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd")

var _selected_id := 0
var _page_number := 0
var _offset := 0.0
var _transition: Tween
var _container: WeakRef
var _visuals := {}
var _visible_ids := {}
var _attached := false
var _last_content_size: Variant = null
var _interactive := true
var _installed_focus := false
var _touch_start := Vector2.ZERO
var _touch_index := -1

func _exit_tree() -> void:
	detach()

func get_property_value(key: String) -> Variant:
	var properties: Dictionary = get_meta("roblox_properties", {})
	if key == "Padding":
		return Dimensions.udim_from_gui_record(properties.get(key))
	return properties.get(key, DEFAULTS.get(key))

func set_property_value(key: String, value: Variant) -> bool:
	if key == "Padding":
		if not Dimensions.is_kind(value, "UDim"):
			return false
		value = Dimensions.to_gui_record(value)
	elif not DEFAULTS.has(key):
		return false
	elif key == "TweenTime":
		if not value is float and not value is int:
			return false
		value = maxf(float(value), 0.01)
	elif DEFAULTS[key] is int:
		var values: Array = ENUM_NAMESPACE.DEFINITIONS[key]
		if value is Object and value.has_method("enum_type"):
			var enum_type: Variant = value.enum_type()
			if enum_type == null or enum_type.name() != key:
				return false
			value = value.value()
		elif value is String:
			for entry in values:
				if entry[0] == value:
					value = entry[1]
					break
		if not (value is int or value is float):
			return false
		value = int(value)
		if not values.any(func(member: Array): return member[1] == value):
			return false
	else:
		value = value != null and (not value is bool or value)
	var properties: Dictionary = get_meta("roblox_properties", {}).duplicate(false)
	if properties.get(key, DEFAULTS.get(key)) == value:
		return true
	properties[key] = value
	set_meta("roblox_properties", properties)
	var wrapper = _wrapper(self)
	wrapper._notify_property_changed(key)
	_update_view()
	return true

func pages() -> Array[Node]:
	var result: Array[Node] = []
	var parent := get_parent()
	if not parent is Control:
		return result
	for page in InstanceTree.children(parent):
		if page is Control and page.visible:
			result.append(page)
	var order := int(get_property_value("SortOrder"))
	if order == 0:
		result.sort_custom(func(a: Node, b: Node):
			var a_name := InstanceTree.name_of(a)
			var b_name := InstanceTree.name_of(b)
			return a.get_index() < b.get_index() if a_name == b_name else a_name < b_name)
	elif order == 2:
		result.sort_custom(func(a: Node, b: Node):
			var a_order := int(a.get_meta("roblox_properties", {}).get("LayoutOrder", 0))
			var b_order := int(b.get_meta("roblox_properties", {}).get("LayoutOrder", 0))
			return a.get_index() < b.get_index() if a_order == b_order else a_order < b_order)
	return result

func current_page() -> Node:
	var selected := instance_from_id(_selected_id) as Node if _selected_id != 0 else null
	if is_instance_valid(selected) and not selected.is_queued_for_deletion() and selected.get_parent() == get_parent():
		return selected
	var available := pages()
	_selected_id = 0 if available.is_empty() else available[0].get_instance_id()
	_page_number = 0
	_offset = 0.0
	if _transition != null:
		_transition.kill()
		_transition = null
	return available.front() if not available.is_empty() else null

func absolute_content_size() -> Vector2:
	var available := pages()
	var parent := get_parent() as Control
	if parent == null:
		return Vector2.ZERO
	var rect := Gui.absolute_rect(parent)
	var axis := int(get_property_value("FillDirection"))
	var amount := available.size()
	var result := rect.size
	result[axis] = rect.size[axis] * amount + _padding(rect.size[axis]) * maxi(0, amount - 1)
	return result

func jump_index(index: int) -> void:
	var available := pages()
	if not available.is_empty():
		jump_to(available[posmod(index, available.size())])

func step(delta: int) -> void:
	var available := pages()
	if available.is_empty():
		return
	var current := available.find(current_page())
	var next := maxi(0, current + delta) if current < 0 else current + delta
	if bool(get_property_value("Circular")) or (next >= 0 and next < available.size()):
		jump_to(available[posmod(next, available.size())])

func jump_to(page: Node) -> bool:
	var available := pages()
	var destination := available.find(page)
	if destination < 0:
		return false
	if current_page() == page:
		return true
	if _transition != null:
		_transition.kill()
		_transition = null
	_selected_id = page.get_instance_id()
	_page_number = destination
	var wrapper = _wrapper(self)
	wrapper._shared_event("PropertyChanged_CurrentPage").Fire()
	wrapper.Changed.Fire("CurrentPage")
	var endpoint := float(destination)
	if bool(get_property_value("Circular")):
		endpoint += roundf((_offset - endpoint) / available.size()) * available.size()
	if not is_inside_tree() or not bool(get_property_value("Animated")):
		_set_offset(endpoint)
		return true
	var duration := float(get_property_value("TweenTime"))
	var style := clampi(int(get_property_value("EasingStyle")), 0, STYLES.size() - 1)
	var ease := clampi(int(get_property_value("EasingDirection")), 0, EASE.size() - 1)
	_transition = create_tween().set_trans(STYLES[style]).set_ease(EASE[ease])
	_transition.tween_method(_set_offset, _offset, endpoint, duration)
	_transition.finished.connect(func():
		_transition = null
		_set_offset(float(_page_number))
		var selected := current_page()
		if selected != null:
			_fire("Stopped", selected))
	return true

func attach(container: Control, views: Dictionary, interactive: bool = true) -> void:
	if _container == null or _container.get_ref() != container:
		detach()
		_container = weakref(container)
	_interactive = interactive
	_visuals = views
	_update_view()

func detach() -> void:
	var old_container: Control = _container.get_ref() if _container != null else null
	if _installed_focus and is_instance_valid(old_container):
		old_container.focus_mode = Control.FOCUS_NONE
	_installed_focus = false
	_container = null
	_visuals = {}
	_visible_ids.clear()
	_attached = false
	_last_content_size = null
	_touch_index = -1

func handle_input(event: InputEvent) -> bool:
	var container: Control = _container.get_ref() if _container != null else null
	if not is_instance_valid(container) or not container.is_visible_in_tree():
		return false
	if event is InputEventMouseButton and event.pressed and bool(get_property_value("ScrollWheelInputEnabled")):
		if container.get_global_rect().has_point(event.position):
			match event.button_index:
				MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
					step(1)
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
					step(-1)
				_:
					return false
			return true
	elif event is InputEventScreenTouch:
		if not bool(get_property_value("TouchInputEnabled")):
			_touch_index = -1
			return false
		if event.pressed and _touch_index == -1 and container.get_global_rect().has_point(event.position):
			_touch_index = event.index
			_touch_start = event.position
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			var axis := int(get_property_value("FillDirection"))
			var displacement: Vector2 = event.position - _touch_start
			if not event.canceled and absf(displacement[axis]) > 25.0 and absf(displacement[axis]) > absf(displacement[1 - axis]):
				step(-1 if displacement[axis] > 0.0 else 1)
				return true
	elif event is InputEventJoypadButton and event.pressed and bool(get_property_value("GamepadInputEnabled")):
		var focus := container.get_viewport().gui_get_focus_owner()
		if focus == null or not (focus == container or container.is_ancestor_of(focus)):
			return false
		var axis := int(get_property_value("FillDirection"))
		var previous := JOY_BUTTON_DPAD_LEFT if axis == 0 else JOY_BUTTON_DPAD_UP
		var following := JOY_BUTTON_DPAD_RIGHT if axis == 0 else JOY_BUTTON_DPAD_DOWN
		if event.button_index in [previous, following]:
			step(-1 if event.button_index == previous else 1)
			return true
	return false

func _set_offset(amount: float) -> void:
	_offset = amount
	_update_view()

func _padding(extent: float) -> float:
	var padding: Variant = get_property_value("Padding")
	return extent * float(padding._data[0]) + float(padding._data[1])

func position_for_page(page: Control, container_size: Vector2, page_size: Vector2) -> Variant:
	var selected := current_page()
	var available := pages()
	var index := available.find(page)
	if index < 0:
		return null
	var current := available.find(selected)
	var offset := float(current) if _transition == null and current >= 0 else _offset
	return _page_position(index, available.size(), offset, container_size, page_size)

func _page_position(index: int, count: int, offset: float, container_size: Vector2, page_size: Vector2) -> Vector2:
	var axis := int(get_property_value("FillDirection"))
	var relative := float(index) - offset
	if bool(get_property_value("Circular")):
		relative -= roundf(relative / count) * count
	var margin := container_size - page_size
	var position := Vector2(margin.x * _alignment("HorizontalAlignment"), margin.y * _alignment("VerticalAlignment"))
	position[axis] += relative * (container_size[axis] + _padding(container_size[axis]))
	return position

func _update_view() -> void:
	var container: Control = _container.get_ref() if _container != null else null
	if not is_instance_valid(container):
		return
	var gamepad := _interactive and bool(get_property_value("GamepadInputEnabled"))
	if gamepad and container.focus_mode == Control.FOCUS_NONE:
		container.focus_mode = Control.FOCUS_ALL
		_installed_focus = true
	elif not gamepad and _installed_focus:
		container.focus_mode = Control.FOCUS_NONE
		_installed_focus = false
	var current := current_page()
	var available := pages()
	var axis := int(get_property_value("FillDirection"))
	var extent := container.size[axis]
	var absolute_size := container.size
	absolute_size[axis] = extent * available.size() + _padding(extent) * maxi(0, available.size() - 1)
	if _last_content_size != null and _last_content_size != absolute_size:
		_wrapper(self)._shared_event("PropertyChanged_AbsoluteContentSize").Fire()
		_wrapper(self).Changed.Fire("AbsoluteContentSize")
	_last_content_size = absolute_size
	var current_index := available.find(current)
	if _transition == null and current_index >= 0:
		_page_number = current_index
		_offset = float(current_index)
	var clip := Rect2(Vector2.ZERO, container.size)
	var visible_now := {}
	for index in available.size():
		var page := available[index]
		var visual: Variant = _visuals.get(str(page.get_meta("roblox_ref", "")))
		if not is_instance_valid(visual) or visual.get_parent() != container:
			continue
		var position := _page_position(index, available.size(), _offset, container.size, visual.size)
		visual.position = position
		if container.clip_contents and clip.intersects(Rect2(position, visual.size)):
			visible_now[page.get_instance_id()] = true
	if _attached:
		for id in _visible_ids:
			if not visible_now.has(id):
				var page: Variant = instance_from_id(id)
				if is_instance_valid(page):
					_fire("PageLeave", page)
		for id in visible_now:
			if not _visible_ids.has(id):
				_fire("PageEnter", instance_from_id(id))
	_visible_ids = visible_now
	_attached = true

func _alignment(key: String) -> float:
	return [0.5, 0.0, 1.0][clampi(int(get_property_value(key)), 0, 2)]

func _wrapper(node: Node) -> Variant:
	return (Engine.get_main_loop() as SceneTree).root.get_node("LuaScriptEngine").BobuxInstance.wrap(node)

func _fire(event_name: String, page: Node) -> void:
	_wrapper(self)._shared_event(event_name).Fire(_wrapper(page))
