extends RefCounted
## Empirical native 0.745 Neon byte-color transfer. Capture is JPEG: ±1 byte
## uncertainty remains; HDR bloom and other render backends need separate gates.
const DISPLAY = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 2, 2, 3, 3, 3, 4, 5, 5, 6, 7, 7, 8, 10, 11, 11, 12, 14, 16, 17, 18, 19, 21, 22, 24, 26, 27, 29, 31, 32, 34, 36, 37, 39, 41, 43, 44, 46, 47, 49, 51, 53, 55, 56, 58, 60, 62, 63, 65, 67, 69, 71, 73, 75, 77, 78, 80, 83, 85, 86, 89, 91, 93, 95, 98, 100, 102, 105, 107, 109, 112, 114, 117, 120, 122, 125, 128, 130, 134, 136, 139, 142, 145, 148, 151, 154, 158, 161, 164, 167, 171, 174, 177, 181, 184, 188, 191, 194, 198, 201, 205, 208, 212, 216, 219, 223, 226, 230, 233, 237, 241, 244, 248, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255]
static func color(value: Color) -> Color:
	return Color(DISPLAY[clampi(roundi(value.r*255.0),0,255)]/255.0, DISPLAY[clampi(roundi(value.g*255.0),0,255)]/255.0, DISPLAY[clampi(roundi(value.b*255.0),0,255)]/255.0, value.a)

static func apply_to(material: StandardMaterial3D, value: Color) -> void:
	material.set_meta("bobux_neon_source_color",value)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var display := color(value)
	# GLES3 uses polynomial sRGB decoding followed by a power-only encoding
	# (Godot 4.7 drivers/gles3/shaders/tonemap_inc.glsl). Their round trip
	# crushes dark colors. Invert that decode to retain measured display bytes.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		display = Color(_compatibility_input(display.r), _compatibility_input(display.g), _compatibility_input(display.b), value.a)
	material.albedo_texture = null
	material.albedo_color = display
	# Self-lit albedo avoids adding the environment light to Neon a second time.
	# HDR bloom is a separate renderer contract still awaiting measurement.
	material.emission_enabled = false

static func _compatibility_input(display: float) -> float:
	if display <= 0.0: return 0.0
	var target := pow((display + 0.055) / 1.055, 2.4)
	var low := 0.0
	var high := 1.0
	for iteration in 24:
		var mid := (low + high) * 0.5
		var decoded := mid * (mid * (mid * 0.305306011 + 0.682171111) + 0.012522878)
		if decoded < target: low = mid
		else: high = mid
	return (low + high) * 0.5
