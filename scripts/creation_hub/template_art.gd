extends Control
## Small, original isometric symbols for the four local templates without
## screenshots. No viewport, network request or 3D scene is created here.
var template := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)

func _draw() -> void:
	if size.x < 1 or size.y < 1: return
	var scale_factor := maxf(size.x / 240.0, size.y / 120.0)
	draw_set_transform(size * 0.5, 0, Vector2.ONE * scale_factor)
	match template:
		"Workspace":
			_land("#293165", "#405b98")
			for i in range(-10, 11):
				draw_line(Vector2(-120, i * 14 - 60), Vector2(120, i * 14 + 60), Color(0.55,0.68,1,0.22), 0.6)
				draw_line(Vector2(-120, i * 14 + 60), Vector2(120, i * 14 - 60), Color(0.55,0.68,1,0.22), 0.6)
			_box(Vector3(0, -6, 0), 83, 83, 8, Color("#6a7ef7"))
			_box(Vector3(-12, 2, -13), 27, 24, 31, Color("#8ee9dc"))
			_box(Vector3(16, 2, 14), 20, 20, 10, Color("#f6cb83"))
			_box(Vector3(19, 2, -17), 14, 14, 20, Color("#ff8e83"))
			_box(Vector3(-11, 2, 16), 27, 16, 6, Color("#b2a1ff"))
		"Water World":
			_land("#2386bd", "#54cae4")
			for i in 12:
				var p := Vector2(-110 + (i * 43) % 211, -46 + (i * 29) % 94)
				draw_line(p, p + Vector2(9, -4.5), Color("#69d2eb"), 1.6, true)
			_box(Vector3(0, 3, 0), 54, 54, 6, Color("#f7d489"))
		"Town":
			_land("#448866", "#92ce78")
			_box(Vector3.ZERO, 34, 400, 0.5, Color("#445268"))
			_box(Vector3.ZERO, 400, 34, 0.5, Color("#445268"))
			for i in range(-5, 6):
				_box(Vector3(i * 16, 0.5, 0), 9, 0.7, 0.1, Color("#fee496"))
				_box(Vector3(0, 0.5, i * 16), 0.7, 9, 0.1, Color("#fee496"))
			_box(Vector3(-32, 0, 34), 25, 25, 17, Color("#5896f4"))
			_box(Vector3(37, 0, 34), 31, 31, 25, Color("#ee7550"))
		_:
			_land("#3c64a4", "#9ad9ef")
			var palette := ["#ec6975", "#ff9d59", "#ffc851", "#9ae997", "#668aed"]
			for i in 5:
				var offset := 0.0 if template == "Obby 1" else (14.0 if i % 2 == 0 else -14.0)
				var axis := float(i - 2) * 18.0
				_box(Vector3(axis + offset, (i - 2) * 13.0, -axis + offset), 17, 17, 6, Color(palette[i]))

func _land(dark: String, light: String) -> void:
	draw_polygon(PackedVector2Array([Vector2(-120,-60), Vector2(120,-60), Vector2(120,60), Vector2(-120,60)]),
		PackedColorArray([Color(light), Color(light), Color(dark), Color(dark)]))

func _box(center: Vector3, width: float, depth: float, height: float, tint: Color) -> void:
	var p := Vector2(center.x - center.z, (center.x + center.z) * 0.5 - center.y)
	var x := Vector2(width * 0.5, width * 0.25)
	var z := Vector2(-depth * 0.5, depth * 0.25)
	var up := Vector2.UP * height
	var a := p - x - z
	var b := p + x - z
	var c := p + x + z
	var d := p - x + z
	draw_colored_polygon(PackedVector2Array([d,c,c+up,d+up]), tint.darkened(0.32))
	draw_colored_polygon(PackedVector2Array([b,c,c+up,b+up]), tint.darkened(0.18))
	draw_colored_polygon(PackedVector2Array([a+up,b+up,c+up,d+up]), tint)
