@tool
extends ColorRect
## A bounded, editor-only phone canvas. No DisplayServer calls, live device
## changes, user scripts, chats, input forwarding, or extra engine windows.
const Snapshot := preload("res://addons/roblox_studio/studio_device_scene.gd")
const LANDSCAPE := Vector2(800,360)
const PORTRAIT := Vector2(360,800)
const OUTSET := 6.0
var _owner_ref: WeakRef
var _target: WeakRef
var _button: WeakRef
var _screen: ColorRect
var _bezel := Panel.new()
var _caption := Label.new()
var _hint := Label.new()
var _sensor_turn := false
var _mode := -1
var _home_bar := ColorRect.new()
var _rotate := Button.new()
var _close := Button.new()


func setup(host: Node, starter: Node) -> void:
	name = "StudioPhonePreview"
	_owner_ref = weakref(host)
	_target = weakref(starter)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 1000
	color = Color("#20252D")
	clip_contents = true
	var shell := StyleBoxFlat.new()
	shell.set_corner_radius_all(10)
	shell.bg_color = Color("#080B10")
	shell.border_color = Color("#657384")
	shell.set_border_width_all(1)
	_bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bezel.add_theme_stylebox_override("panel",shell)
	add_child(_bezel)
	_home_bar.name = "HomeIndicator"
	# For fixed landscape modes the enum names the bottom edge, not the top.
	_home_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_bar.color = Color("#7993B3")
	add_child(_home_bar)
	_caption.name = "PhoneResolution"
	_hint.name = "PhoneStatus"
	for label in [_caption,_hint]:
		add_child(label)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.clip_text = true
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",12)
		label.add_theme_color_override("font_color",Color("#E2E8F2"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotate.name = "RotatePhone"
	_rotate.text = "Rotate"
	_rotate.tooltip_text = "Test the other axis in Sensor mode without changing the place."
	_rotate.pressed.connect(_turn)
	_close.name = "ClosePhone"
	_close.text = "Close"
	_close.pressed.connect(dismiss)
	for button in [_rotate,_close]:
		button.add_theme_font_size_override("font_size",12)
		add_child(button)
	resized.connect(_fit)


func owns(starter: Node) -> bool:
	return not is_queued_for_deletion() and is_instance_valid(_target) and _target.get_ref() == starter


func bind_inspector(button: Button, mode: int) -> void:
	if mode < 0 or mode > 4:
		dismiss()
		return
	_button = weakref(button)
	button.set_pressed_no_signal(true)
	if mode != _mode: _sensor_turn = false
	_mode = mode
	_render()


func _turn() -> void:
	if _mode != 4 or is_queued_for_deletion(): return
	_sensor_turn = not _sensor_turn
	_render()


func _render() -> void:
	var host := _owner_ref.get_ref() as Node
	var starter := _target.get_ref() as Node
	if not is_instance_valid(host) or not is_instance_valid(starter) or host.studio_playtest_active: return
	if is_instance_valid(_screen):
		remove_child(_screen)
		_screen.queue_free()
	_screen = ColorRect.new()
	_screen.name = "DeviceCanvas"
	_screen.color = Color("#657E94")
	_screen.clip_contents = true
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_screen.size = PORTRAIT if _mode == 3 or (_mode == 4 and _sensor_turn) else LANDSCAPE
	_rotate.visible = _mode == 4
	_hint.text = Snapshot.render(host,starter,_screen)
	_fit()


func _fit() -> void:
	if not is_instance_valid(_screen) or not is_inside_tree(): return
	var region := Vector2(maxf(1.0,size.x - 32.0),maxf(1.0,size.y - 78.0))
	var scale_by := minf(1.0,minf(region.x / _screen.size.x,region.y / _screen.size.y))
	_screen.scale = Vector2.ONE * scale_by
	var shown := _screen.size * scale_by
	_screen.position = ((size - shown) * 0.5 + Vector2(0,6)).floor()
	_bezel.position = _screen.position - Vector2.ONE * OUTSET
	_bezel.size = shown + Vector2.ONE * OUTSET * 2
	_home_bar.visible = _mode in [0,1]
	_home_bar.size = Vector2(2,minf(shown.y * 0.25,48))
	var side := -4.0 if _mode == 0 else shown.x + 2.0
	_home_bar.position = _screen.position + Vector2(side,(shown.y - _home_bar.size.y) * 0.5)
	_close.size = Vector2(58,24)
	_close.position = Vector2(size.x - _close.size.x - 8.0,6.0)
	_rotate.size = Vector2(64,24)
	_rotate.position = Vector2(_close.position.x - _rotate.size.x - 6.0,6.0)
	_caption.position = Vector2(12,5)
	_caption.size = Vector2(maxf(0.0,(_rotate.position.x if _rotate.visible else _close.position.x) - 18.0),26)
	_caption.text = "%d × %d    %d%%    ScreenGui" % [int(_screen.size.x),int(_screen.size.y),roundi(scale_by * 100)]
	_hint.position = Vector2(6,size.y - 23)
	_hint.size = Vector2(maxf(0.0,size.x - 12),20)


func _process(_delta: float) -> void:
	var host := _owner_ref.get_ref() as Node
	var starter := _target.get_ref() as Node
	if not is_instance_valid(host) or not is_instance_valid(starter) or starter.is_queued_for_deletion() \
		or host.studio_playtest_active or not is_visible_in_tree() or not host.is_ancestor_of(starter) \
		or host.editor_selection.get_nodes() != [starter] or host.roblox_properties._target != starter:
		dismiss()


func dismiss() -> void:
	if is_queued_for_deletion(): return
	var button := _button.get_ref() as Button if is_instance_valid(_button) else null
	if is_instance_valid(button): button.set_pressed_no_signal(false)
	hide()
	queue_free()
