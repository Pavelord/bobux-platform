extends RefCounted

const META := &"_bobux_context_actions"
const INPUT = preload("res://addons/roblox_studio/roblox_input_bridge.gd")
const ENUM_ITEM = preload("res://addons/roblox_runtime/enums/roblox_enum_item.gd")
const DATA_MODEL = preload("res://addons/roblox_studio/roblox_data_model.gd")
const DEFAULT_PRIORITY := 2000

var _workspace: WeakRef
var _engine: WeakRef
var _entries: Array[Dictionary] = []
var _next_order := 0


func _init(workspace: Node, engine: Node) -> void:
	_workspace = weakref(workspace)
	_engine = weakref(engine)


func bind(action: String, callback: Callable, touch: bool, priority: int, input_values: Variant, owner: int, registry: RefCounted) -> String:
	var inputs: Array = input_values if input_values is Array else []
	var keys := {}
	var devices := {}
	for item in inputs:
		if item is ENUM_ITEM:
			var domain: Variant = item.enum_type()
			if domain != null and domain.name() == "KeyCode":
				keys[item.value()] = true
			elif domain != null and domain.name() == "UserInputType":
				devices[item.value()] = true
			else:
				return "Expected a KeyCode or UserInputType"
		elif item is int or item is float:
			var code := int(item)
			if code in [0, 1, 2, 3, 4, 7, 9, 10, 11, 14, 15, 16, 17, 18, 19, 20, 21, 22]:
				devices[code] = true
			else:
				keys[code] = true
		else:
			return "Expected a KeyCode or UserInputType"
	unbind(action)
	var entry := {
		"name": action, "callback": callback, "createTouchButton": touch, "priorityLevel": priority,
		"inputTypes": inputs, "owner": owner, "keys": keys, "devices": devices,
		"order": _next_order, "active": {}, "button": null, "registry": registry,
	}
	_next_order += 1
	_entries.append(entry)
	_entries.sort_custom(func(a: Dictionary, b: Dictionary):
		return a.priorityLevel > b.priorityLevel if a.priorityLevel != b.priorityLevel else a.order > b.order)
	if touch and DisplayServer.is_touchscreen_available():
		_create_touch_button(entry)
	return ""


func dispatch(data: Dictionary) -> bool:
	if _entries.is_empty():
		return false
	var device := int(data.UserInputType)
	var key := int(data.KeyCode)
	var signature := Vector2i(device, int(data.get("TouchId", key)))
	var ended := int(data.UserInputState) == 2 or int(data.UserInputState) == 3
	for entry in _entries.duplicate():
		if not _entries.has(entry) or not (entry.devices.has(device) or (key != 0 and entry.keys.has(key))):
			continue
		if ended:
			entry.active.erase(signature)
		elif int(data.UserInputState) == 0:
			entry.active[signature] = data
		if _invoke(entry, data) != 1:
			return true
	return false


func unbind(action: String, cancel := true) -> void:
	var entry := _find(action)
	if entry.is_empty():
		return
	_entries.erase(entry)
	var button: Variant = entry.button
	if is_instance_valid(button):
		var engine: Node = _engine.get_ref()
		if is_instance_valid(engine):
			var proxy: Variant = engine.BobuxInstance.wrap(button)
			proxy._shared_event("MouseButton1Down").Disconnect()
			proxy._shared_event("MouseButton1Up").Disconnect()
		button.queue_free()
	if cancel:
		for data in entry.active.values():
			var canceled: Dictionary = data.duplicate(false)
			canceled.KeyCode = 0
			canceled.UserInputType = 22
			canceled.UserInputState = 3
			_invoke(entry, canceled)


func unbind_all() -> void:
	for entry in _entries.duplicate():
		unbind(entry.name)


func remove_owner(owner: int) -> void:
	for entry in _entries.duplicate():
		if entry.owner == owner:
			unbind(entry.name, false)


func action_info(action: String) -> Dictionary:
	var entry := _find(action)
	if entry.is_empty():
		return {}
	return {
		"createTouchButton": entry.createTouchButton, "priorityLevel": entry.priorityLevel,
		"inputTypes": entry.inputTypes.duplicate(), "stackOrder": entry.order,
	}


func all_action_info() -> Dictionary:
	var result := {}
	for entry in _entries:
		result[entry.name] = action_info(entry.name)
	return result


func get_button(action: String) -> Variant:
	var button: Variant = _find(action).get("button")
	var engine: Node = _engine.get_ref()
	return engine.BobuxInstance.wrap(button) if is_instance_valid(engine) and is_instance_valid(button) else null


func set_button_value(action: String, property: String, value: Variant) -> void:
	var proxy: Variant = get_button(action)
	if proxy == null:
		return
	if property == "Title":
		proxy.FindFirstChild("ActionTitle").SetProperty("Text", value)
	else:
		proxy.SetProperty(property, value)


func _find(action: String) -> Dictionary:
	for entry in _entries:
		if entry.name == action:
			return entry
	return {}


func _invoke(entry: Dictionary, data: Dictionary) -> Variant:
	var callback: Callable = entry.callback
	if not callback.is_valid():
		return 1
	var result: Variant = callback.call(entry.name, int(data.UserInputState), INPUT.InputObject.new(data, entry.registry))
	return result if result is int or result is float else 0


func _create_touch_button(entry: Dictionary) -> void:
	var engine: Node = _engine.get_ref()
	var workspace: Node = _workspace.get_ref()
	if not is_instance_valid(engine) or not is_instance_valid(workspace):
		return
	var gui: Node = engine.local_player_gui(workspace)
	if not is_instance_valid(gui):
		return
	var host := gui.get_node_or_null("ContextActionGui")
	if host == null:
		host = DATA_MODEL.create_instance("ScreenGui", "ContextActionGui")
		host.set_meta("roblox_properties", {"Enabled": true, "DisplayOrder": 20})
		gui.add_child(host)
	var button := DATA_MODEL.create_instance("ImageButton", "ContextActionButton%d" % int(entry.order))
	var slot := host.get_child_count()
	button.set_meta("roblox_properties", {
		"Position": [1.0, -96 - (slot % 3) * 76, 1.0, -122 - floori(float(slot) / 3) * 76],
		"Size": [0.0, 68, 0.0, 68], "Active": true, "ZIndex": 20, "Visible": true,
	})
	var title := DATA_MODEL.create_instance("TextLabel", "ActionTitle") as Label
	title.text = str(entry.name)
	title.set_meta("roblox_properties", {"Text": title.text, "Size": [1.0, 0, 1.0, 0], "BackgroundTransparency": 1.0, "ZIndex": 21})
	button.add_child(title)
	host.add_child(button)
	entry.button = button
	var proxy: Variant = engine.BobuxInstance.wrap(button)
	proxy._shared_event("MouseButton1Down").Connect(func(x, y): _touch(entry, 0, Vector2(x, y)))
	proxy._shared_event("MouseButton1Up").Connect(func(x, y): _touch(entry, 2, Vector2(x, y)))


func _touch(entry: Dictionary, state: int, point: Vector2) -> void:
	if not _entries.has(entry):
		return
	var data := {"KeyCode": 0, "Position": Vector3(point.x, point.y, 0), "Delta": Vector3.ZERO, "UserInputType": 7, "UserInputState": state}
	if state == 0:
		entry.active[&"button"] = data
	else:
		entry.active.erase(&"button")
	_invoke(entry, data)
