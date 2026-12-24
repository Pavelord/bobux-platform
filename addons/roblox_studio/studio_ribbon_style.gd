extends RefCounted
## Style each live group after tab changes. Keep the original MenuButtons
## (including popup metadata and the remembered Part shape) and spin fields.
const Desktop := preload("res://addons/roblox_studio/studio_desktop_chrome.gd")
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const Icons := preload("res://addons/roblox_studio/studio_tool_glyphs.gd")

static func decorate(host: Node, ribbon: Control, compact: bool, labels: bool) -> void:
	var height := (39 if labels else 31) if compact else (53 if labels else 37)
	ribbon.tools_scroll.custom_minimum_size.y = height + 6
	ribbon.tools.custom_minimum_size.y = height
	for group in ribbon.tools.get_children():
		if group is VBoxContainer:
			group.custom_minimum_size.y = height
		elif group is VSeparator:
			group.custom_minimum_size = Vector2(1, height - 14)
			group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			group.add_theme_constant_override("separation",7)
			var line := StyleBoxLine.new()
			line.vertical = true
			line.color = Desktop.DIVIDER
			line.thickness = 1
			group.add_theme_stylebox_override("separator",line)
	for button: Button in ribbon.tools.find_children("*", "Button", true, false):
		if button.has_meta(&"ribbon_arrow") or button.name in ["PartShapeMenu","RibbonColorPalette","RibbonMaterialPalette"]:
			_split_button(button, height)
		elif button.has_meta("ribbon_label"):
			_button(host,button,height,compact,labels)
	var snap := ribbon.tools.find_child("SnapControls",true,false) as VBoxContainer
	if snap != null:
		snap.alignment = BoxContainer.ALIGNMENT_CENTER
		snap.custom_minimum_size = Vector2(90, 38)
		snap.add_theme_constant_override("separation",2)
		if not snap.has_meta("studio_style"):
			_snap(host,false)
			_snap(host,true)
			snap.set_meta("studio_style",true)

static func _split_button(button: Button, height: int) -> void:
	button.custom_minimum_size = Vector2(13 if button.has_meta(&"ribbon_arrow") else 15, height)
	button.text = ""
	button.icon = Desktop.chevron()
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for key in ["icon_normal_color","icon_hover_color","icon_pressed_color"]:
		button.add_theme_color_override(key, Color.WHITE)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", Chrome.tool_style(false,true))
	button.add_theme_stylebox_override("pressed", Chrome.tool_style(true))

static func _button(host: Node, button: Button, height: int, compact: bool, labels: bool) -> void:
	var content := button.get_node("RibbonButtonContent") as VBoxContainer
	var label := content.get_node("RibbonLabel") as Label
	var tile := content.get_node("RibbonIconTile") as PanelContainer
	var icon_view := tile.get_node("RibbonIcon") as TextureRect
	if not button.has_meta("normal_width"): button.set_meta("normal_width",button.custom_minimum_size.x)
	label.visible = labels
	var font_size := 10 if compact else 11
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",Desktop.INK)
	var text_width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var width := 30.0 if compact else 36.0
	if labels:
		var normal := float(button.get_meta("normal_width"))
		if button.has_meta(&"ribbon_split"):
			width = maxf(text_width + 4.0, 28.0 if compact else 32.0)
		else:
			width = maxf(text_width + 7.0, 34.0 if compact else maxf(44.0, normal))
	button.custom_minimum_size = Vector2(width,height)
	tile.custom_minimum_size = Vector2(20,18) if compact else Vector2(28,26)
	icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_view.custom_minimum_size = Vector2(17,17) if compact else Vector2(24,24)
	if label.text == "Material" and host.studio_material_thumbnails.has(host.current_material_type): return
	var art := Icons.texture(host,label.text)
	if art != null:
		button.set_meta("studio_tool_icon",art)
		icon_view.texture = art
		icon_view.self_modulate = Color.WHITE

static func _snap(host: Node, angle: bool) -> void:
	var check: CheckBox = host.angle_snap_enabled_check if angle else host.snap_enabled_check
	var step: SpinBox = host.angle_snap_step_spin if angle else host.snap_step_spin
	var enabled := "Snap rotation in degrees" if angle else "Snap movement in studs"
	check.text = ""
	check.tooltip_text = enabled
	check.custom_minimum_size.x = 18
	var checked := Chrome.svg('<rect x="1" y="1" width="12" height="12" rx="2.5" fill="#535962"/><path d="m3.5 7 2.4 2.6 4.8-5.3" stroke="#fff" stroke-width="1.5" fill="none"/>')
	var unchecked := Chrome.svg('<rect x="1" y="1" width="12" height="12" rx="2.5" fill="#fff" stroke="#8E949B"/>')
	check.add_theme_icon_override("checked",checked)
	check.add_theme_icon_override("unchecked",unchecked)
	var indicator := TextureRect.new()
	indicator.name = "SnapMode"
	indicator.texture = Icons.texture(host,"Rotate" if angle else "Move")
	indicator.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	indicator.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	indicator.custom_minimum_size = Vector2(13,13)
	indicator.tooltip_text = enabled
	var row: HBoxContainer = check.get_parent()
	row.add_child(indicator)
	row.move_child(indicator,1)
	row.add_theme_constant_override("separation",2)
	step.tooltip_text = enabled
	step.suffix = "°" if angle else "st"
	step.custom_minimum_size = Vector2(64,20)
	var field := step.get_line_edit()
	field.add_theme_font_size_override("font_size",11)
	var frame := Desktop.surface(Color("#E9EAED"),4)
	frame.content_margin_left = 6
	frame.content_margin_right = 3
	field.add_theme_stylebox_override("normal",frame)
	var focus := frame.duplicate() as StyleBoxFlat
	focus.bg_color = Color.WHITE
	focus.set_border_width_all(1)
	focus.border_color = Color("#477ED4")
	field.add_theme_stylebox_override("focus",focus)
