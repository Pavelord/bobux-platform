extends Control
## Shared seasonal artwork. Only the flakes redraw, at 24 Hz.
const Winter := preload("res://maps/winterfest/menu.gd")
const INK := Color("102f51")
const MUTED := Color("416480")
var _time := 0.0
var _frame := 0.0
var _flakes: Control

static func in_season() -> bool:
	return Winter.enabled()

static func box(fill: Color, radius: int, stroke := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	if stroke.a > 0:
		style.set_border_width_all(2)
		style.border_color = stroke
	return style

static func card_style() -> StyleBoxFlat:
	var style := box(Color("fffffffa"), 5, Color("d1d6db"))
	style.shadow_color = Color("02163665")
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 9)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 23
	style.content_margin_bottom = 22
	return style

static func label(copy: String, points: int, color := INK) -> Label:
	var item := Label.new()
	item.text = copy
	item.add_theme_font_size_override("font_size", points)
	item.add_theme_color_override("font_color", color)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item

static func style_action(button: Button, primary := true) -> void:
	button.custom_minimum_size.y = 53 if primary else 46
	button.add_theme_font_size_override("font_size", 18 if primary else 16)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "disabled"]:
		var color := Color("00b34f") if primary else Color("dfedfa")
		if state == "pressed": color = color.darkened(0.12)
		if state == "hover": color = color.lightened(0.08)
		if state == "disabled": color = Color("8ba8c4")
		button.add_theme_stylebox_override(state, box(color, 3))
	for key in ["font_color", "font_pressed_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.WHITE if primary else Color("164e83"))

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var art := TextureRect.new()
	art.texture = preload("res://assets/events/winterfest/the-lost-star.jpg")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dusk := GradientTexture2D.new()
	dusk.gradient = Gradient.new()
	dusk.gradient.colors = PackedColorArray([Color("061f4a80"), Color("0824560a"), Color("031938d0")])
	dusk.gradient.offsets = PackedFloat32Array([0, 0.45, 1])
	dusk.fill_to = Vector2.DOWN
	var shade := TextureRect.new()
	shade.texture = dusk
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_flakes = Control.new()
	add_child(_flakes)
	_flakes.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for child in get_children(): child.mouse_filter = MOUSE_FILTER_IGNORE
	_flakes.draw.connect(_snowfall)

func _process(delta: float) -> void:
	_frame += delta
	if _frame >= 1.0 / 24.0:
		_time += _frame
		_frame = 0
		_flakes.queue_redraw()

func _snowfall() -> void:
	for i in range(54):
		var x := fposmod(i * 173.4 + sin(i + _time * 0.55) * 19, size.x + 1)
		var y := fposmod(i * 79.6 + _time * (12 + i % 6 * 6), size.y + 1)
		_flakes.draw_circle(Vector2(x,y), 0.9 + i % 4 * 0.52, Color(1,1,1,0.37 + i % 3 * 0.2), true, -1, true)
