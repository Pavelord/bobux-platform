extends "res://scripts/place_editor/studio/controller.gd"

func _create_studio_icon_button(icon_name: String, tooltip: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.text = ""
	button.tooltip_text = tooltip
	button.custom_minimum_size = minimum_size
	button.add_theme_constant_override("icon_max_width", 14)
	button.icon = _get_toolbar_icon(icon_name, Color("#34373C"))
	button.add_theme_color_override("icon_normal_color", Color("#34373C"))
	button.add_theme_color_override("icon_hover_color", Color("#1677D2"))
	button.add_theme_color_override("icon_pressed_color", Color("#0E5EA8"))
	_style_icon_button(button)
	return button

func _style_icon_button(button: Button) -> void:
	var empty := StyleBoxEmpty.new()
	var hover: StyleBoxFlat = host._studio_panel_style(Color("#E7F2FC"), Color("#B9D7F1"), 1, 3)
	button.add_theme_stylebox_override("normal", empty)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _create_ribbon_group(title: String) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.custom_minimum_size = Vector2(0, 60)
	group.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 2)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	group.add_child(row)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color("#777777"))
	label.visible = false
	group.add_child(label)
	return group

func _add_to_ribbon_group(group: VBoxContainer, control: Control) -> void:
	var row := group.get_node_or_null("Buttons") as HBoxContainer
	if row:
		row.add_child(control)
	else:
		group.add_child(control)

func _create_ribbon_button(text: String, width: float, accent_color := Color(0.29, 0.29, 0.29)) -> Button:
	var button := Button.new()
	button.text = ""
	button.tooltip_text = text
	button.custom_minimum_size = Vector2(width, 50)
	button.set_meta("accent_color", accent_color)
	button.set_meta("ribbon_label", text)
	button.add_theme_font_size_override("font_size", 11)
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_ribbon_button_base(button)

	var content := VBoxContainer.new()
	content.name = "RibbonButtonContent"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 2
	content.offset_top = 2
	content.offset_right = -2
	content.offset_bottom = -2
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 0)
	button.add_child(content)

	var icon := TextureRect.new()
	icon.name = "RibbonIcon"
	icon.texture = _get_toolbar_icon(text, _get_ribbon_icon_color(text, false))
	icon.self_modulate = _get_ribbon_icon_color(text, false)
	icon.custom_minimum_size = Vector2(22, 22)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_tile := PanelContainer.new()
	icon_tile.name = "RibbonIconTile"
	icon_tile.custom_minimum_size = Vector2(30, 26)
	icon_tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tile_color := Color.TRANSPARENT
	var tile_style := StyleBoxFlat.new()
	tile_style.bg_color = tile_color
	tile_style.set_corner_radius_all(7 if tile_color.a > 0.0 else 0)
	tile_style.set_border_width_all(0)
	tile_style.content_margin_left = 0
	tile_style.content_margin_right = 0
	tile_style.content_margin_top = 0
	tile_style.content_margin_bottom = 0
	icon_tile.add_theme_stylebox_override("panel", tile_style)
	icon_tile.add_child(icon)
	content.add_child(icon_tile)

	var label := Label.new()
	label.name = "RibbonLabel"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", Color("#333333"))
	button.custom_minimum_size.x = maxf(width, label.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)
	return button

func _style_ribbon_button_base(button: Button) -> void:
	var normal: StyleBoxFlat = host._studio_panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3)
	normal.content_margin_left = 0
	normal.content_margin_right = 0
	normal.content_margin_top = 0
	normal.content_margin_bottom = 0
	var hover: StyleBoxFlat = host._studio_panel_style(Color("#E7F2FC"), Color("#A8CDEA"), 1, 3)
	hover.content_margin_left = 0
	hover.content_margin_right = 0
	hover.content_margin_top = 0
	hover.content_margin_bottom = 0
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _set_ribbon_button_content_visual(button: Button, icon_color: Color, text_color: Color) -> void:
	var icon := button.get_node_or_null("RibbonButtonContent/RibbonIconTile/RibbonIcon") as TextureRect
	var label := button.get_node_or_null("RibbonButtonContent/RibbonLabel") as Label
	var label_text := _get_ribbon_button_label(button)
	if icon != null:
		if button.has_meta("primitive_icon"):
			icon.texture = button.get_meta("primitive_icon")
			icon.self_modulate = Color.WHITE
		elif button.has_meta("studio_tool_icon"):
			icon.texture = button.get_meta("studio_tool_icon")
			icon.self_modulate = Color.WHITE
		else:
			icon.texture = _get_toolbar_icon(label_text, icon_color)
			icon.self_modulate = icon_color
	if label != null:
		label.add_theme_color_override("font_color", text_color)

func _get_ribbon_button_label(button: Button) -> String:
	return str(button.get_meta("ribbon_label", button.text))

func _get_ribbon_icon_color(label: String, active: bool) -> Color:
	return preload("res://addons/roblox_studio/studio_chrome_theme.gd").icon_color(label,active)

func _get_toolbar_icon(name: String, color: Color) -> Texture2D:
	var icon_file := str(State.STUDIO_ICON_FILES.get(name, ""))
	if not icon_file.is_empty():
		var resource_path := "%s/%s" % [State.STUDIO_ICON_ROOT, icon_file]
		var resource_key := "svg:%s" % resource_path
		if host.studio_toolbar_icon_cache.has(resource_key):
			return host.studio_toolbar_icon_cache[resource_key]
		var svg_texture := load(resource_path) as Texture2D
		if svg_texture != null:
			host.studio_toolbar_icon_cache[resource_key] = svg_texture
			return svg_texture
	var key := "%s:%s" % [name, color.to_html()]
	if host.studio_toolbar_icon_cache.has(key):
		return host.studio_toolbar_icon_cache[key]
	var action_icon := preload("res://addons/roblox_studio/studio_action_icons.gd").make(name, color)
	if action_icon != null:
		host.studio_toolbar_icon_cache[key] = action_icon
		return action_icon
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var dark := color
	var light := color.lightened(0.35)
	match name:
		"Select":
			_draw_icon_line(image, Vector2i(5, 4), Vector2i(17, 13), dark)
			_draw_icon_line(image, Vector2i(5, 4), Vector2i(8, 18), dark)
			_draw_icon_line(image, Vector2i(8, 18), Vector2i(11, 13), dark)
		"Move":
			_draw_icon_arrow(image, Vector2i(12, 20), Vector2i(12, 4), dark)
			_draw_icon_arrow(image, Vector2i(4, 12), Vector2i(20, 12), dark)
		"Scale":
			_draw_icon_rect(image, Rect2i(6, 6, 11, 11), dark, false)
			_draw_icon_rect(image, Rect2i(15, 3, 5, 5), dark, true)
			_draw_icon_line(image, Vector2i(12, 12), Vector2i(17, 5), dark)
		"Rotate":
			_draw_icon_circle(image, Vector2i(12, 12), 7, dark)
			_draw_icon_arrow(image, Vector2i(16, 5), Vector2i(20, 8), dark)
		"Transform":
			_draw_icon_arrow(image, Vector2i(12, 19), Vector2i(12, 5), dark)
			_draw_icon_rect(image, Rect2i(4, 14, 6, 6), dark, false)
			_draw_icon_circle(image, Vector2i(18, 17), 3, dark)
		"Geometric":
			_draw_icon_rect(image, Rect2i(5, 6, 6, 6), dark, false)
			_draw_icon_rect(image, Rect2i(13, 6, 6, 6), light, true)
			_draw_icon_rect(image, Rect2i(9, 14, 6, 6), dark, false)
		"Part":
			_draw_icon_rect(image, Rect2i(6, 6, 12, 12), dark, true)
			_draw_icon_rect(image, Rect2i(6, 6, 12, 12), Color("#111111"), false)
		"Terrain":
			_draw_icon_line(image, Vector2i(4, 16), Vector2i(9, 10), dark)
			_draw_icon_line(image, Vector2i(9, 10), Vector2i(14, 15), dark)
			_draw_icon_line(image, Vector2i(14, 15), Vector2i(20, 8), dark)
		"Character":
			_draw_icon_circle(image, Vector2i(12, 6), 3, dark)
			_draw_icon_line(image, Vector2i(12, 9), Vector2i(12, 17), dark)
			_draw_icon_line(image, Vector2i(7, 12), Vector2i(17, 12), dark)
			_draw_icon_line(image, Vector2i(12, 17), Vector2i(8, 21), dark)
			_draw_icon_line(image, Vector2i(12, 17), Vector2i(16, 21), dark)
		"GUI":
			_draw_icon_rect(image, Rect2i(4, 5, 16, 12), dark, false)
			_draw_icon_rect(image, Rect2i(7, 8, 10, 2), dark, true)
			_draw_icon_rect(image, Rect2i(7, 12, 6, 2), dark, true)
		"Script":
			_draw_icon_rect(image, Rect2i(6, 4, 12, 16), dark, false)
			_draw_icon_line(image, Vector2i(8, 9), Vector2i(16, 9), dark)
			_draw_icon_line(image, Vector2i(8, 13), Vector2i(15, 13), dark)
			_draw_icon_line(image, Vector2i(8, 17), Vector2i(13, 17), dark)
		"Import":
			_draw_icon_arrow(image, Vector2i(12, 4), Vector2i(12, 15), dark)
			_draw_icon_rect(image, Rect2i(5, 16, 14, 4), dark, false)
		"Material":
			_draw_icon_circle(image, Vector2i(11, 12), 7, dark)
			_draw_icon_circle(image, Vector2i(15, 9), 3, light)
		"Group":
			_draw_icon_rect(image, Rect2i(4, 5, 7, 7), dark, false)
			_draw_icon_rect(image, Rect2i(13, 12, 7, 7), dark, false)
			_draw_icon_rect(image, Rect2i(8, 8, 8, 8), light, false)
		"Lock":
			_draw_icon_rect(image, Rect2i(7, 11, 10, 8), dark, true)
			_draw_icon_rect(image, Rect2i(7, 11, 10, 8), Color("#111111"), false)
			_draw_icon_circle(image, Vector2i(12, 11), 5, dark)
		"Anchor":
			_draw_icon_line(image, Vector2i(12, 4), Vector2i(12, 18), dark)
			_draw_icon_line(image, Vector2i(7, 12), Vector2i(17, 12), dark)
			_draw_icon_line(image, Vector2i(8, 19), Vector2i(16, 19), dark)
		"Explorer":
			_draw_icon_rect(image, Rect2i(5, 5, 14, 14), dark, false)
			_draw_icon_line(image, Vector2i(8, 9), Vector2i(16, 9), dark)
			_draw_icon_line(image, Vector2i(8, 13), Vector2i(16, 13), dark)
		"Properties":
			_draw_icon_rect(image, Rect2i(5, 4, 14, 16), dark, false)
			_draw_icon_rect(image, Rect2i(8, 8, 8, 2), dark, true)
			_draw_icon_rect(image, Rect2i(8, 13, 5, 2), dark, true)
		"Toolbox":
			_draw_icon_rect(image, Rect2i(5, 8, 14, 10), dark, false)
			_draw_icon_rect(image, Rect2i(9, 5, 6, 4), dark, false)
		"Assets":
			_draw_icon_rect(image, Rect2i(4, 7, 16, 12), dark, false)
			_draw_icon_line(image, Vector2i(5, 15), Vector2i(10, 10), dark)
			_draw_icon_line(image, Vector2i(10, 10), Vector2i(14, 14), dark)
		"Play":
			_draw_icon_triangle(image, Vector2i(8, 5), Vector2i(8, 19), Vector2i(18, 12), dark)
		"Pause":
			_draw_icon_rect(image, Rect2i(7, 5, 4, 14), dark, true)
			_draw_icon_rect(image, Rect2i(14, 5, 4, 14), dark, true)
		"Stop":
			_draw_icon_rect(image, Rect2i(7, 7, 10, 10), dark, true)
		"Record":
			_draw_icon_circle(image, Vector2i(12, 12), 6, dark)
		_:
			_draw_icon_rect(image, Rect2i(6, 6, 12, 12), dark, false)
	var tex := ImageTexture.create_from_image(image)
	host.studio_toolbar_icon_cache[key] = tex
	return tex

func _style_white_button(btn: Button, border_color := Color(0.8, 0.8, 0.8)) -> void:
	var style_normal := StyleBoxFlat.new()
	style_normal.bg_color = Color("#FDFDFD")
	style_normal.border_color = border_color if border_color != Color(0.8, 0.8, 0.8) else Color("#CCCCCC")
	style_normal.set_border_width_all(1)
	style_normal.corner_radius_top_left = 2
	style_normal.corner_radius_top_right = 2
	style_normal.corner_radius_bottom_left = 2
	style_normal.corner_radius_bottom_right = 2
	style_normal.content_margin_left = 7
	style_normal.content_margin_right = 7
	style_normal.content_margin_top = 4
	style_normal.content_margin_bottom = 4

	var style_hover := StyleBoxFlat.new()
	style_hover.bg_color = Color("#EAF3FF")
	style_hover.border_color = Color("#0066CC")
	style_hover.set_border_width_all(1)
	style_hover.corner_radius_top_left = 2
	style_hover.corner_radius_top_right = 2
	style_hover.corner_radius_bottom_left = 2
	style_hover.corner_radius_bottom_right = 2
	style_hover.content_margin_left = 7
	style_hover.content_margin_right = 7
	style_hover.content_margin_top = 4
	style_hover.content_margin_bottom = 4

	btn.add_theme_stylebox_override("normal", style_normal)
	btn.add_theme_stylebox_override("hover", style_hover)
	btn.add_theme_stylebox_override("pressed", style_hover)
	btn.add_theme_color_override("font_color", Color("#222222"))
	btn.add_theme_color_override("font_hover_color", Color("#0066CC"))
	btn.add_theme_color_override("font_pressed_color", Color("#0055AA"))

func _draw_icon_point(image: Image, point: Vector2i, color: Color) -> void:
	if point.x >= 0 and point.x < image.get_width() and point.y >= 0 and point.y < image.get_height():
		image.set_pixelv(point, color)

func _draw_icon_line(image: Image, from_point: Vector2i, to_point: Vector2i, color: Color) -> void:
	var x0 := from_point.x
	var y0 := from_point.y
	var x1 := to_point.x
	var y1 := to_point.y
	var dx: int = absi(x1 - x0)
	var sx: int = 1 if x0 < x1 else -1
	var dy: int = -absi(y1 - y0)
	var sy: int = 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		_draw_icon_point(image, Vector2i(x0, y0), color)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

func _draw_icon_rect(image: Image, rect: Rect2i, color: Color, filled: bool) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			var is_border := x == rect.position.x or y == rect.position.y or x == rect.position.x + rect.size.x - 1 or y == rect.position.y + rect.size.y - 1
			if filled or is_border:
				_draw_icon_point(image, Vector2i(x, y), color)

func _draw_icon_circle(image: Image, center: Vector2i, radius: int, color: Color) -> void:
	var r2 := radius * radius
	var inner := maxi(0, radius - 1)
	var inner2 := inner * inner
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var d2 := (x - center.x) * (x - center.x) + (y - center.y) * (y - center.y)
			if d2 <= r2 and d2 >= inner2:
				_draw_icon_point(image, Vector2i(x, y), color)

func _draw_icon_triangle(image: Image, a: Vector2i, b: Vector2i, c: Vector2i, color: Color) -> void:
	var min_x = mini(a.x, mini(b.x, c.x))
	var max_x = maxi(a.x, maxi(b.x, c.x))
	var min_y = mini(a.y, mini(b.y, c.y))
	var max_y = maxi(a.y, maxi(b.y, c.y))
	var area := _edge_function(a, b, c)
	if area == 0:
		return
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2i(x, y)
			var w0 := _edge_function(b, c, p)
			var w1 := _edge_function(c, a, p)
			var w2 := _edge_function(a, b, p)
			if (w0 >= 0 and w1 >= 0 and w2 >= 0) or (w0 <= 0 and w1 <= 0 and w2 <= 0):
				_draw_icon_point(image, p, color)

func _edge_function(a: Vector2i, b: Vector2i, c: Vector2i) -> int:
	return (c.x - a.x) * (b.y - a.y) - (c.y - a.y) * (b.x - a.x)

func _draw_icon_arrow(image: Image, from_point: Vector2i, to_point: Vector2i, color: Color) -> void:
	_draw_icon_line(image, from_point, to_point, color)
	var dir := Vector2(float(to_point.x - from_point.x), float(to_point.y - from_point.y)).normalized()
	var side := Vector2(-dir.y, dir.x)
	var p1 := Vector2(to_point) - dir * 5.0 + side * 3.0
	var p2 := Vector2(to_point) - dir * 5.0 - side * 3.0
	_draw_icon_line(image, to_point, Vector2i(roundi(p1.x), roundi(p1.y)), color)
	_draw_icon_line(image, to_point, Vector2i(roundi(p2.x), roundi(p2.y)), color)

func _create_toolbar_button(text: String, width: float, accent_color: Color, toggle_mode := false) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = toggle_mode
	button.custom_minimum_size = Vector2(width, 32)
	button.set_meta("accent_color", accent_color)
	host._style_toolbar_button(button, false)
	return button
