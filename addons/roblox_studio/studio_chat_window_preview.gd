@tool
extends Control
## An opt-in, click-through sizing guide over the current viewport. The
## sample is drawn locally; this node never mounts the game's chat client.
const ChatLayout := preload("res://addons/roblox_studio/studio_chat_window_layout.gd")
const INSET := Vector4(8, 56, 8, 8)
var _host: WeakRef
var _target: WeakRef
var _position: WeakRef
var _size: WeakRef
var _toggle: WeakRef
var _bubble := Panel.new()
var _sample := Label.new()
var _style := StyleBoxFlat.new()


func setup(host: Node, target: Node) -> void:
	name = "StudioChatWindowPreview"
	_host = weakref(host)
	_target = weakref(target)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_bubble.name = "SampleWindow"
	_bubble.clip_contents = true
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style.set_corner_radius_all(8)
	_bubble.add_theme_stylebox_override("panel", _style)
	add_child(_bubble)
	_sample.name = "SampleMessage"
	_sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sample.text = "Layout Preview\n\nPlayer: Hello!"
	_sample.clip_text = true
	_bubble.add_child(_sample)
	_sample.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,10)
	resized.connect(_render)


func owns(item: Node) -> bool:
	return is_instance_valid(_target) and _target.get_ref() == item and not is_queued_for_deletion()


func bind_inspector(toggle: Button, position_field: LineEdit, size_field: LineEdit) -> void:
	_toggle = weakref(toggle)
	_position = weakref(position_field)
	_size = weakref(size_field)
	toggle.set_pressed_no_signal(true)
	_render()


func _process(_delta: float) -> void:
	var host := _host.get_ref() as Node
	var item := _target.get_ref() as Node
	if not is_instance_valid(host) or not is_instance_valid(item) or item.is_queued_for_deletion() \
		or not host.is_ancestor_of(item) or host.editor_selection.get_nodes() != [item] \
		or host.studio_playtest_active or not is_visible_in_tree() or host.roblox_properties._target != item:
		dismiss()


func _paint(raw: Variant, fallback: Color) -> Color:
	if not raw is Array or raw.size() != 3: return fallback
	return Color(ChatLayout.number(raw[0],fallback.r,0.0,1.0),ChatLayout.number(raw[1],fallback.g,0.0,1.0),ChatLayout.number(raw[2],fallback.b,0.0,1.0))


func _render() -> void:
	if not is_inside_tree() or not is_instance_valid(_target): return
	var item := _target.get_ref() as Node
	if not is_instance_valid(item) or is_queued_for_deletion(): return
	var props: Variant = item.get_meta("roblox_properties", {})
	if not props is Dictionary: return
	var visible_area := Rect2()
	_bubble.visible = is_same(props.get("Enabled",true),true)
	if _bubble.visible:
		visible_area = ChatLayout.apply(_bubble,props,size,INSET)
		var bg := _paint(props.get("BackgroundColor3"), Color("#191B1D"))
		bg.a = 1.0 - ChatLayout.number(props.get("BackgroundTransparency"),0.3,0,1)
		_style.bg_color = bg
		_sample.add_theme_color_override("font_color",_paint(props.get("TextColor3"),Color.WHITE))
		_sample.add_theme_font_size_override("font_size",int(ChatLayout.number(props.get("TextSize"),14,1,128)))
		var stroke := 1.0 - ChatLayout.number(props.get("TextStrokeTransparency"),0.5,0,1)
		_sample.add_theme_color_override("font_outline_color",Color(0.0,0.0,0.0,stroke))
		_sample.add_theme_constant_override("outline_size",1)
	_report(visible_area)


func _report(area: Rect2) -> void:
	for pair in [[_position,area.position],[_size,area.size]]:
		if not is_instance_valid(pair[0]): continue
		var field := pair[0].get_ref() as LineEdit
		if is_instance_valid(field): field.text = "%d, %d" % [roundi(pair[1].x),roundi(pair[1].y)]


func dismiss() -> void:
	if is_queued_for_deletion(): return
	_report(Rect2())
	var toggle := _toggle.get_ref() as Button if is_instance_valid(_toggle) else null
	if is_instance_valid(toggle): toggle.set_pressed_no_signal(false)
	hide()
	queue_free()
