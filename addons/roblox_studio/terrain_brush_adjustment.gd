@tool
extends RefCounted
## A viewport-only B chord. Observe the down event so typing a B in a
## focused editor cannot arm resizing, even if the pointer is over the map.
## Do not change the InputMap, register shortcuts or consume ordinary B keys.
var _armed := false
var _drag: SpinBox
var _start := Vector2.ZERO
var _original := 0.0


func clear() -> void:
	if is_instance_valid(_drag): _drag.value = _original
	_drag = null
	_armed = false


func _editing(owner: Control) -> bool:
	var target := owner.get_viewport().gui_get_focus_owner()
	return target is LineEdit or target is TextEdit


func observe(guide: Control, event: InputEvent) -> bool:
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_B or event.physical_keycode == KEY_B:
			_armed = event.pressed and not _editing(guide)
		elif event.keycode == KEY_ESCAPE and event.pressed and is_instance_valid(_drag):
			clear()
			return true
	# Also finish when a mouse leaves the 3D panel before being released.
	if is_instance_valid(_drag) and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drag = null
		return true
	return false


func _field(guide, event: InputEventMouseButton) -> SpinBox:
	if event.alt_pressed: return null
	if event.ctrl_pressed or event.meta_pressed:
		if event.shift_pressed or not guide._editor._height_spin.is_visible_in_tree():
			return null
		return guide._editor._height_spin
	if event.shift_pressed:
		return guide.strength if guide.strength.is_visible_in_tree() else null
	return guide.diameter


func route(guide, event: InputEventMouse) -> bool:
	if not (_armed or is_instance_valid(_drag)): return false
	if _editing(guide) or not guide._editor._can_edit():
		clear()
		return false
	if is_instance_valid(_drag):
		if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			var amount := roundf((event.position.x - _start.x) / 8.0)
			_drag.value = _original + amount * _drag.step
			guide.aim()
		elif not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_drag = null
		return true
	if not event is InputEventMouseButton: return false
	var button := event as InputEventMouseButton
	var field := _field(guide,button)
	if field == null or not field.editable or not field.is_visible_in_tree():
		return false
	if button.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if button.pressed:
			var direction := 1.0 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			field.value += direction * field.step * clampf(roundf(button.factor),1.0,8.0)
			guide.aim()
		return true
	if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		_start = event.position
		_original = field.value
		_drag = field
		return true
	return false
