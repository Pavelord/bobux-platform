extends RefCounted

## Synchronous queries over input delivered to one active DataModel. Never use
## global keyboard/mouse polling: it would bypass the session and focus gates.
const Bridge := preload("res://addons/roblox_studio/roblox_input_bridge.gd")
const InstanceTree := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const TextBox := preload("res://addons/roblox_runtime/roblox_textbox_input.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const Numeric := preload("res://addons/roblox_runtime/enums/roblox_numeric_enums.gd")
const METHODS := {
	"GetFocusedTextBox": true, "GetKeysPressed": true, "IsKeyDown": true, "GetLastInputType": true,
	"GetMouseButtonsPressed": true, "IsMouseButtonPressed": true,
	"GetConnectedGamepads": true, "GetGamepadConnected": true,
	"GetGamepadState": true, "IsGamepadButtonDown": true,
}
const KEYS := &"_bobux_pressed_keys"
const MOUSE := &"_bobux_pressed_mouse"
const LAST := &"_bobux_last_input"
const SLOTS := &"_bobux_controller_slots"
const KEYBOARD := 8
const NO_INPUT := 22
const FIRST_PAD := 12
const LAST_PAD := 19
# Roblox KeyCode values -> Godot's normalized SDL controls.
const BUTTONS := {
	1000: JOY_BUTTON_X, 1001: JOY_BUTTON_Y, 1002: JOY_BUTTON_A, 1003: JOY_BUTTON_B,
	1004: JOY_BUTTON_RIGHT_SHOULDER, 1005: JOY_BUTTON_LEFT_SHOULDER,
	1008: JOY_BUTTON_RIGHT_STICK, 1009: JOY_BUTTON_LEFT_STICK,
	1010: JOY_BUTTON_START, 1011: JOY_BUTTON_BACK, 1012: JOY_BUTTON_DPAD_LEFT,
	1013: JOY_BUTTON_DPAD_RIGHT, 1014: JOY_BUTTON_DPAD_UP, 1015: JOY_BUTTON_DPAD_DOWN,
}
const TRIGGERS := {1006: JOY_AXIS_TRIGGER_RIGHT, 1007: JOY_AXIS_TRIGGER_LEFT}
const STICKS := {1016: [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], 1017: [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]}

static func clear(service: Node, reset_devices := true) -> void:
	if reset_devices and service.has_meta(SLOTS): service.remove_meta(SLOTS)
	for key in [KEYS, MOUSE, LAST]:
		if service.has_meta(key): service.remove_meta(key)

static func record(service: Node, data: Dictionary) -> bool:
	var kind := int(data.UserInputType)
	var changed := int(service.get_meta(LAST, NO_INPUT)) != kind
	if changed: service.set_meta(LAST, kind)
	if kind == KEYBOARD or kind in [0, 1, 2]:
		var tag := KEYS if kind == KEYBOARD else MOUSE
		var key := int(data.KeyCode) if kind == KEYBOARD else kind
		var down: Dictionary = service.get_meta(tag, {})
		if data.UserInputState == 0:
			down[key] = true if kind == KEYBOARD else data.duplicate(false)
		elif data.UserInputState == 2:
			down.erase(key)
		service.set_meta(tag, down)
	return changed

static func _focused(service: Node) -> Node:
	var model := service.get_parent()
	if not InstanceTree.is_root(model) or not service.is_inside_tree(): return null
	var viewport := service.get_viewport()
	var workspace: Node = model.get_workspace()
	var surfaces := [viewport]
	# Studio renders the DataModel in a SubViewport, but PlayerGui may be
	# mirrored onto its containing Window. Never expose the editor's LineEdits.
	var window := service.get_window()
	if window != null and window != viewport: surfaces.append(window)
	if is_instance_valid(workspace) and workspace.is_inside_tree() and not surfaces.has(workspace.get_viewport()):
		surfaces.append(workspace.get_viewport())
	for surface in surfaces:
		var view: Control = surface.gui_get_focus_owner()
		if not view is LineEdit or not view.is_visible_in_tree() or view.is_queued_for_deletion(): continue
		var link: Variant = view.get_meta(TextBox.SOURCE, false)
		var source: Variant = link.get_ref() if link is WeakRef else view
		if not source is LineEdit or source.is_queued_for_deletion() or source.get_meta("roblox_class", "") != "TextBox": continue
		if InstanceTree.is_ancestor(model, source): return source
	return null

static var _valid_codes := {}

static func _code(value: Variant, domain: String, registry: RefCounted) -> int:
	if registry != null:
		var code: Variant = registry.coerce(value, domain, true)
		return int(code) if code != null else -1
	if not (value is int or value is float) or not is_finite(float(value)) or value < 0 or value > 65535 or value != int(value): return -1
	if not _valid_codes.has(domain):
		var codes := {}
		for key in Numeric.domain(domain).values(): codes[key] = true
		_valid_codes[domain] = codes
	return int(value) if _valid_codes[domain].has(int(value)) else -1

static func _kind(value: int, registry: RefCounted) -> Variant:
	return registry.item_from_value("UserInputType", value) if registry != null else value

static func _snapshot(kind: int, key: int, state: int, position := Vector3.ZERO) -> Dictionary:
	return {"UserInputType": kind, "KeyCode": key, "UserInputState": state, "Position": position, "Delta": Vector3.ZERO}

# Godot device IDs can be sparse. Keep each slot until its own controller
# leaves; disconnecting gamepad 1 must not turn gamepad 2 into gamepad 1.
static func controller_slots(service: Node, devices: Array) -> Dictionary:
	var slots: Dictionary = service.get_meta(SLOTS, {})
	for slot in slots.keys():
		if not devices.has(slots[slot]): slots.erase(slot)
	for device in devices:
		if slots.values().has(device): continue
		for slot in range(FIRST_PAD, LAST_PAD + 1):
			if not slots.has(slot):
				slots[slot] = device
				break
	service.set_meta(SLOTS, slots)
	return slots

static func _control(provider: Object, device: int, kind: int, key: int) -> Dictionary:
	if BUTTONS.has(key):
		var down: bool = provider.is_joy_button_pressed(device, BUTTONS[key])
		return _snapshot(kind, key, 0 if down else 2, Vector3(0, 0, 1 if down else 0))
	if TRIGGERS.has(key):
		var depth := clampf(provider.get_joy_axis(device, TRIGGERS[key]), 0, 1)
		return _snapshot(kind, key, 0 if depth > 0.5 else 2, Vector3(0, 0, depth))
	var axes: Array = STICKS[key]
	var stick := Vector3(provider.get_joy_axis(device, axes[0]), -provider.get_joy_axis(device, axes[1]), 0)
	return _snapshot(kind, key, 2 if stick.is_zero_approx() else 1, stick)

static func controller_event(service: Node, event: InputEvent, provider: Object) -> Dictionary:
	var slots := controller_slots(service, provider.get_connected_joypads())
	var kind: Variant = slots.find_key(event.device)
	if kind == null: return {}
	if event is InputEventJoypadButton:
		var button: Variant = BUTTONS.find_key(event.button_index)
		if button == null: return {}
		return _snapshot(kind, button, 0 if event.pressed else 2, Vector3(0, 0, 1 if event.pressed else 0))
	if event is InputEventJoypadMotion:
		var trigger: Variant = TRIGGERS.find_key(event.axis)
		if trigger != null:
			var depth := clampf(event.axis_value, 0, 1)
			return _snapshot(kind, trigger, 1 if depth > 0 else 2, Vector3(0, 0, depth))
		for key in STICKS:
			if event.axis in STICKS[key]: return _control(provider, event.device, kind, key)
	return {}

static func gamepad(service: Node, method: String, first: Variant, second: Variant, registry: RefCounted, provider: Object) -> Variant:
	var slots := controller_slots(service, provider.get_connected_joypads())
	if method == "GetConnectedGamepads":
		var controllers := []
		for slot in range(FIRST_PAD, LAST_PAD + 1):
			if slots.has(slot): controllers.append(_kind(slot, registry))
		return controllers
	var kind := _code(first, "UserInputType", registry)
	if kind < FIRST_PAD or kind > LAST_PAD: return Policy.error_value("Expected a gamepad UserInputType")
	if method == "GetGamepadConnected": return slots.has(kind)
	if method == "IsGamepadButtonDown":
		var key := _code(second, "KeyCode", registry)
		if not BUTTONS.has(key) and not TRIGGERS.has(key): return Policy.error_value("Expected a gamepad button")
		return slots.has(kind) and _control(provider, slots[kind], kind, key).UserInputState == 0
	var states := []
	if slots.has(kind):
		for key in range(1000, 1018):
			states.append(Bridge.InputObject.new(_control(provider, slots[kind], kind, key), registry))
	return states

static func query(service: Node, method: String, first: Variant, second: Variant, registry: RefCounted) -> Variant:
	match method:
		"GetFocusedTextBox": return _focused(service)
		"GetLastInputType": return _kind(service.get_meta(LAST, NO_INPUT), registry)
		"IsKeyDown":
			var key := _code(first, "KeyCode", registry)
			if key < 0: return Policy.error_value("Expected a KeyCode")
			return service.get_meta(KEYS, {}).has(key)
		"IsMouseButtonPressed":
			var button := _code(first, "UserInputType", registry)
			if button not in [0, 1, 2]: return Policy.error_value("Expected a mouse button")
			return service.get_meta(MOUSE, {}).has(button)
		"GetKeysPressed":
			var keys := []
			for key in service.get_meta(KEYS, {}):
				keys.append(Bridge.InputObject.new(_snapshot(KEYBOARD, key, 0), registry))
			return keys
		"GetMouseButtonsPressed":
			var pressed := []
			for data in service.get_meta(MOUSE, {}).values():
				pressed.append(Bridge.InputObject.new(data.duplicate(false), registry))
			return pressed
	return gamepad(service, method, first, second, registry, Input)
