extends Button
## Deliberately tiny vector glyphs: survive scaling, keyboard focus and the
## white Studio theme (many of Studio's SVG resources are white masks).
enum Icon { STORE, GRID, CLOCK, IDEA, BOOKMARK, FILTER, MENU, DETAILS }
var glyph: int
var selected := false:
	set(value):
		selected = value
		queue_redraw()


func _init(symbol: int, key: String, hint: String) -> void:
	glyph = symbol
	name = key
	tooltip_text = hint
	accessibility_name = hint
	flat = true
	custom_minimum_size = Vector2(26, 26)
	focus_mode = Control.FOCUS_ALL


func _draw() -> void:
	var c := (size * 0.5).round()
	var ink := Color("#1663E7") if button_pressed or selected else Color("#23282F")
	if is_hovered():
		ink = Color("#164998")
	if disabled:
		ink = Color("#9BA4B1")
	match glyph:
		Icon.STORE:
			draw_arc(c + Vector2(0, -4), 4, PI, TAU, 16, ink, 1.65, true)
			_path(c, [-6,-4, 6,-4, 7,7, -7,7, -6,-4], ink)
			draw_line(c + Vector2(-4,-4),c + Vector2(-4,-1),ink,1.5,true)
			draw_line(c + Vector2(4,-4),c + Vector2(4,-1),ink,1.5,true)
		Icon.GRID:
			for x in [-7, 1]:
				for y in [-7, 1]:
					draw_rect(Rect2(c + Vector2(x,y), Vector2(5.5,5.5)), ink, false, 1.5, true)
		Icon.CLOCK:
			draw_circle(c, 7.5, ink, false, 1.65, true)
			_path(c, [0,-5, 0,0, 4,2], ink)
		Icon.IDEA:
			draw_arc(c + Vector2(0, -2), 5.7, PI * 0.7, PI * 2.3, 26, ink, 1.65, true)
			_path(c, [-3.4,2.6, -2.7,5, 2.7,5, 3.4,2.6], ink)
			draw_line(c+Vector2(-2,7.5), c+Vector2(2,7.5), ink, 1.6,true)
		Icon.BOOKMARK:
			_path(c, [-5,-7, 5,-7, 5,7, 0,4, -5,7, -5,-7], ink)
		Icon.FILTER:
			for i in 3:
				var p := c + Vector2(0, (i - 1) * 5)
				var x := 3 if i == 1 else -3
				draw_line(p + Vector2(-7,0), p + Vector2(7,0), ink, 1.5, true)
				draw_line(p + Vector2(x,-2), p + Vector2(x,2), ink, 2.5, true)
		Icon.MENU:
			for y in [-5,0,5]:
				draw_line(c+Vector2(-7,y), c+Vector2(7,y), ink, 1.7, true)
		Icon.DETAILS:
			draw_circle(c + Vector2(-2, -2), 5.3, ink, false, 1.7, true)
			draw_line(c + Vector2(2, 2), c + Vector2(7, 7), ink, 2.0, true)


func _path(center: Vector2, values: Array, ink: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, values.size(), 2):
		points.append(center + Vector2(values[i], values[i + 1]))
	draw_polyline(points, ink, 1.6, true)
