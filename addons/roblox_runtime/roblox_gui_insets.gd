extends RefCounted

const Value = preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")
const FULL := 0
const DEVICE := 1
const CORE := 2
const TOPBAR := 3
const HUD_META := &"_bobux_runtime_topbar"
const ROOT_META := &"_bobux_screen_gui_origin"
const CLIP_META := &"_bobux_screen_gui_clip"
const AREAS_META := &"_bobux_gui_inset_areas"
const FALLBACK_TOPBAR_HEIGHT := 58.0


static func mode(props: Dictionary) -> int:
	var fallback := DEVICE if bool(props.get("IgnoreGuiInset", false)) else CORE
	var saved: Variant = props.get("ScreenInsets")
	if saved is int or saved is float: return clampi(int(saved), FULL, TOPBAR)
	return int({"None": FULL, "DeviceSafeInsets": DEVICE, "CoreUISafeInsets": CORE, "TopbarSafeInsets": TOPBAR}.get(saved, fallback))


static func measure(viewport: Viewport, override_size := Vector2.ZERO) -> Array[Rect2]:
	var extent := override_size if override_size.x > 0 and override_size.y > 0 else viewport.get_visible_rect().size
	var full := Rect2(Vector2.ZERO, extent)
	var device := full
	if (OS.has_feature("android") or OS.has_feature("ios")) and viewport is Window:
		var display := Rect2(DisplayServer.get_display_safe_area())
		var pixels := Vector2(viewport.size)
		if display.has_area() and pixels.x > 0 and pixels.y > 0:
			var scale := extent / pixels
			var clipped := full.intersection(Rect2((display.position - Vector2(viewport.position)) * scale, display.size * scale))
			if clipped.has_area(): device = clipped
	var hud: Variant = viewport.get_meta(HUD_META, false)
	var top := device.position.y
	var bottom := minf(device.end.y, top + FALLBACK_TOPBAR_HEIGHT)
	var left := device.position.x
	var right := device.end.x
	if hud is Rect2:
		top = clampf(hud.position.y, device.position.y, device.end.y)
		bottom = clampf(hud.end.y, top, device.end.y)
		left = clampf(hud.position.x, left, right)
		right = clampf(hud.end.x, left, right)
	var core := Rect2(Vector2(device.position.x, bottom), Vector2(device.size.x, device.end.y - bottom))
	var topbar := Rect2(Vector2(left, top), Vector2(right - left, bottom - top))
	return [full, device, core, topbar]


static func as_lua_rect(area: Rect2) -> RefCounted:
	return Value.new("Rect", [area.position.x, area.position.y, area.end.x, area.end.y])


static func layout_screen(view: Control, host: Control, props: Dictionary, areas: Array[Rect2]) -> void:
	var selected := mode(props)
	var area := areas[selected]
	var frame: Control = view.get_parent_control()
	var clipped := frame != null and frame.has_meta(CLIP_META)
	var needs_clip := selected != FULL and bool(props.get("ClipToDeviceSafeArea", true)) and areas[FULL] != areas[DEVICE]
	if needs_clip and not clipped:
		frame = Control.new()
		frame.name = "DeviceSafeClip"
		frame.set_meta(CLIP_META, true)
		frame.clip_contents = true
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(frame)
		view.reparent(frame, false)
	elif clipped and not needs_clip:
		view.reparent(host, false)
		frame.queue_free()
	if needs_clip:
		frame.position = areas[DEVICE].position
		frame.size = areas[DEVICE].size
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.position = area.position - (areas[DEVICE].position if needs_clip else Vector2.ZERO)
	view.size = area.size
	view.clip_contents = false
	view.set_meta(ROOT_META, host.get_global_rect().position + areas[CORE].position)


static func coordinate_origin(control: Control) -> Vector2:
	var current := control
	while current != null:
		if current.has_meta(ROOT_META): return current.get_meta(ROOT_META)
		current = current.get_parent_control()
	return Vector2.ZERO
