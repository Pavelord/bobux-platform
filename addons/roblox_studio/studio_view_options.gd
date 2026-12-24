extends MenuButton
## This button lives outside the SubViewport. It neither intercepts scene
## input beyond its own hit target nor appears in the place or its export.
const AXES := [Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN, Vector3.BACK, Vector3.LEFT, Vector3.UP]
const SPEEDS := [0.25, 0.5, 1.0, 2.0, 4.0]
const SPEED_LABELS := ["0.25x", "0.5x", "1x", "2x", "4x"]
const SPEED_KEY := "camera_scroll_multiplier"
const SHOW_HOVER_OVER := 314
var host: Node
var layout: Node
var selector: Control
var speed: MenuButton

func configure(studio: Node, state: Node) -> void:
	host = studio
	layout = state
	name = "VisualizationOptions"
	tooltip_text = "Visualization options and camera views"
	var overlay := Control.new()
	overlay.name = "ViewportChrome"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.viewport_frame_panel.add_child(overlay)
	overlay.add_child(self)
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -40
	offset_right = -8
	offset_top = 8
	offset_bottom = 36
	icon = preload("res://addons/roblox_studio/studio_chrome_theme.gd").svg('<path d="M1 7Q7-2 13 7 7 16 1 7Z" stroke="#fff" fill="none" stroke-width="1.25"/><circle cx="7" cy="7" r="2" fill="#fff"/>')
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flat = false
	for key in ["normal", "hover", "pressed", "hover_pressed"]:
		var panel := StyleBoxFlat.new()
		panel.set_corner_radius_all(7)
		panel.bg_color = Color("#222B3AE6") if key == "normal" else Color("#1262AF")
		add_theme_stylebox_override(key, panel)
	selector = preload("res://addons/roblox_studio/studio_view_selector.gd").new()
	overlay.add_child(selector)
	selector.configure(self)
	_build_speed(overlay)
	var menu := get_popup()
	host._style_studio_popup(menu)
	menu.hide_on_checkable_item_selection = false
	menu.add_check_item("Grid", 302)
	menu.add_check_item("GUI overlay", 309)
	menu.add_check_item("Wireframe", 308)
	menu.add_check_item("View selector",310)
	if not host._is_mobile_studio_runtime():
		menu.add_check_item("Show Hover Over", SHOW_HOVER_OVER)
	menu.add_separator()
	menu.add_item("Focus selection    F", 304)
	menu.add_item("Reset camera", 301)
	menu.add_separator("Camera view")
	for i in AXES.size():
		menu.add_item(["Front", "Right", "Top", "Back", "Left", "Bottom"][i], 400 + i)
	menu.add_separator("Scroll speed")
	for i in SPEEDS.size():
		menu.add_radio_check_item(SPEED_LABELS[i], 500 + i)
	menu.id_pressed.connect(_invoke)
	menu.about_to_popup.connect(_sync)
	_sync()

func _build_speed(overlay: Control) -> void:
	speed = MenuButton.new()
	speed.name = "CameraScrollSpeed"
	speed.tooltip_text = "Camera wheel speed"
	overlay.add_child(speed)
	speed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	speed.offset_left = -112
	speed.offset_right = -44
	speed.offset_top = 8
	speed.offset_bottom = 36
	speed.flat = false
	speed.icon = preload("res://addons/roblox_studio/studio_chrome_theme.gd").svg('<path d="M1 7a6 6 0 1 1 12 0v3H1Zm6 1 3-4" stroke="#fff" fill="none" stroke-width="1.3"/>')
	for state in ["normal","hover","pressed","hover_pressed"]:
		var surface := get_theme_stylebox(state).duplicate() as StyleBoxFlat
		surface.content_margin_left = 7
		surface.content_margin_right = 5
		speed.add_theme_stylebox_override(state,surface)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		speed.add_theme_color_override(key,Color.WHITE)
	speed.add_theme_font_size_override("font_size",12)
	var menu := speed.get_popup()
	host._style_studio_popup(menu)
	for i in SPEEDS.size():
		menu.add_radio_check_item(SPEED_LABELS[i],500+i)
	menu.id_pressed.connect(_invoke)
	menu.about_to_popup.connect(_sync)

func _process(_delta: float) -> void:
	# Leave the player's view and controls completely unobstructed in Play.
	if visible != host.studio_playtest_active: return
	if visible:
		get_popup().hide()
		speed.get_popup().hide()
	visible = not host.studio_playtest_active
	speed.visible = visible

func _sync() -> void:
	var menu := get_popup()
	var values := {302: host.show_grid_enabled, 309: host.studio_gui_preview_enabled, 308: host.studio_wireframe_enabled, 310: selector.enabled}
	if menu.get_item_index(SHOW_HOVER_OVER) >= 0:
		values[SHOW_HOVER_OVER] = layout.show_hover_over
	for id in values: menu.set_item_checked(menu.get_item_index(id), values[id])
	var setting: float = layout.get_meta(SPEED_KEY,1.0)
	speed.text = SPEED_LABELS[SPEEDS.find(setting)] if setting in SPEEDS else "1x"
	for i in SPEEDS.size():
		menu.set_item_checked(menu.get_item_index(500 + i), SPEEDS[i] == setting)
		speed.get_popup().set_item_checked(i,SPEEDS[i] == setting)

func _invoke(id: int) -> void:
	if host._is_studio_editing_locked(false): return
	if id == 310:
		selector.enabled = not selector.enabled
	elif id == SHOW_HOVER_OVER and not host._is_mobile_studio_runtime():
		layout.show_hover_over = not layout.show_hover_over
		layout.changed()
	elif id >= 500 and id < 500 + SPEEDS.size():
		layout.set_meta(SPEED_KEY, SPEEDS[id - 500])
		layout.changed()
	elif id >= 400 and id < 400 + AXES.size():
		host._set_studio_axis_view(AXES[id - 400])
	elif id in [301, 302, 304, 308, 309]:
		host._on_studio_menu_action(id, "View")
	_sync()
