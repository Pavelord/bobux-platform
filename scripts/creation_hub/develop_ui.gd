extends RefCounted
## Local design primitives for the creator workspace, not a global lobby theme.
const BASE := Color("#111216")
const SIDE := Color("#18191f")
const PANEL := Color("#20232b")
const ELEVATED := Color("#292d36")
const LINE := Color("#353941")
const MUTED := Color("#b2b8c5")
const PRIMARY := Color("#335fff")
const ACTIVE := Color("#293348")
const LINK := Color("#94b4ff")
const ART := preload("res://scripts/creation_hub/template_art.gd")

static func surface(tint: Color, h := 0, v := 0, radius := 8, line := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(radius)
	style.content_margin_top = v
	style.content_margin_bottom = v
	style.content_margin_left = h
	style.content_margin_right = h
	if line.a > 0:
		style.border_color = line
		style.set_border_width_all(1)
	return style

static func box(parent: Control, column := true, gap := 10) -> BoxContainer:
	var node := BoxContainer.new()
	node.vertical = column
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

static func card(parent: Control, tint := PANEL, padding := 16) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", surface(tint, padding, padding, 11, LINE))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return panel

static func label(parent: Control, caption: String, points: int, color := Color.WHITE, wrap := false) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_color_override("font_color", color)
	item.add_theme_font_size_override("font_size", points)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wrap: item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else: item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(item)
	return item

static func icon(code: String) -> Texture2D:
	return load("res://assets/studio/icons/lucide/%s.svg" % code) as Texture2D

static func style_button(node: Button, kind := "neutral", padding := 13) -> void:
	var primary := kind == "primary"
	var main := PRIMARY if primary else ELEVATED
	if kind == "quiet" or kind == "link": main = Color.TRANSPARENT
	if kind == "active": main = ACTIVE
	var foreground := LINK if kind == "link" or kind == "active" else Color.WHITE
	node.set_meta("classic_flat", true)
	node.custom_minimum_size.y = 40
	node.add_theme_font_size_override("font_size", 14)
	node.add_theme_constant_override("icon_max_width", 18)
	node.add_theme_constant_override("h_separation", 9)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		node.add_theme_color_override(state, foreground)
	node.add_theme_stylebox_override("normal", surface(main, padding))
	node.add_theme_stylebox_override("hover", surface(Color("#4974ff") if primary else Color("#333b4c"), padding))
	node.add_theme_stylebox_override("pressed", surface(Color("#274ab7") if primary else ACTIVE, padding))
	node.add_theme_stylebox_override("disabled", surface(PANEL, padding))
	node.add_theme_stylebox_override("focus", surface(Color.TRANSPARENT, padding, 0, 8, LINK))

static func button(parent: Control, caption: String, callback: Callable, kind := "neutral", symbol := "", padding := 13) -> Button:
	var btn := Button.new()
	btn.text = caption
	if not symbol.is_empty(): btn.icon = icon(symbol)
	style_button(btn, kind, padding)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

static func field(parent: Control, key: String, hint: String) -> LineEdit:
	var field_node := LineEdit.new()
	field_node.name = key
	field_node.placeholder_text = hint
	field_node.clear_button_enabled = true
	field_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_node.custom_minimum_size.y = 42
	field_node.add_theme_font_size_override("font_size", 14)
	field_node.add_theme_stylebox_override("normal", surface(SIDE, 12, 0, 8, LINE))
	field_node.add_theme_stylebox_override("focus", surface(SIDE, 12, 0, 8, LINK))
	parent.add_child(field_node)
	return field_node

static func picture(parent: Control, path: String, height: int, template := "") -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rect.custom_minimum_size.y = height
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	if not path.is_empty() and FileAccess.file_exists(path):
		var raw := Image.load_from_file(path)
		if raw != null and not raw.is_empty():
			rect.texture = ImageTexture.create_from_image(raw)
	if rect.texture != null: return rect
	match template:
		"Baseplate": rect.texture = preload("res://assets/studio_templates/modern_baseplate.jpg")
		"Classic Baseplate": rect.texture = preload("res://assets/studio_templates/classic_baseplate.jpg")
		_:
			var art := ART.new()
			art.template = template if not template.is_empty() else "Workspace"
			rect.add_child(art)
			art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect

static func clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func stamp(unix: int) -> String:
	if unix <= 0: return "Unknown date"
	var local := unix + int(Time.get_time_zone_from_system().bias) * 60
	return Time.get_datetime_string_from_unix_time(local, true).left(16)
