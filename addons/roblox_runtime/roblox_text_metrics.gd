extends RefCounted

## Shared local font metrics for TextService, GetTextBoundsParams and text GUI.
## Font substitutions use the same OS faces as the renderer; no asset/network fetch.
const Face := preload("res://addons/roblox_runtime/roblox_font_face.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const PARAMS := ["Text", "Font", "Size", "Width", "RichText"]
const CONTROLS := ["TextLabel", "TextButton", "TextBox"]
const OPTIONS := ["TextSize", "TextWrapped", "TextScaled", "RichText"]
const READ_ONLY := ["TextBounds", "TextFits", "ContentText"]
const MAX_TEXT := 131072
const MAX_SIZE := 512
static var _breaks: RegEx
static var _tags: RegEx

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _valid_font(font: Variant) -> bool:
	return font is RefCounted and font.get_script() == Face.Value and font._kind == "Font"

static func _valid_size(size: Variant) -> bool:
	return _number(size) and size > 0 and size <= MAX_SIZE

static func valid_parameter(key: String, value: Variant) -> bool:
	match key:
		"Font": return _valid_font(value)
		"Text": return value is String and value.length() <= MAX_TEXT
		"Size", "TextSize": return _valid_size(value)
		"Width": return _number(value) and value >= 0
		"RichText", "TextScaled", "TextWrapped": return value is bool
	return false

static func parameter(node: Node, key: String) -> Variant:
	var values: Dictionary = node.get_meta("roblox_properties", {})
	match key:
		"Font": return Face.Value.new("Font", Face.record_from_properties(values))
		"Text": return values.get("Text", "")
		"Size": return values.get("Size", 14)
		"Width": return values.get("Width", 0)
		"RichText": return values.get("RichText", false)
	return null

static func store(node: Node, key: String, value: Variant) -> void:
	var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if key == "Font":
		properties["FontFace"] = value._data.duplicate()
	else:
		properties[key] = value
	node.set_meta("roblox_properties", properties)

static func content(text: String, rich: bool) -> String:
	if not rich or text.is_empty():
		return text
	if _breaks == null:
		_breaks = RegEx.new()
		_breaks.compile("(?i)<br\\s*/?\\s*>")
		_tags = RegEx.new()
		_tags.compile("(?i)</?(?:b|i|u|s|font|stroke|smallcaps|uppercase)(?:\\s+[^<>]*)?\\s*>")
	# Only remove recognised formatting. Escaped brackets stay visible.
	return _tags.sub(_breaks.sub(text, "\n", true), "", true).xml_unescape()

static func _measure(font: Font, text: String, size: int, width: float) -> Vector2:
	if text.is_empty(): return Vector2.ZERO
	var flags := TextServer.BREAK_MANDATORY
	if width > 0:
		flags |= TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var extent := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, minf(width, 1000000.0) if width > 0 else -1.0, size, -1, flags)
	return extent.ceil()

static func get_text_size(text: Variant, size: Variant, legacy: Variant, frame: Variant) -> Variant:
	if not valid_parameter("Text", text) or not _valid_size(size) or not frame is Vector2 or is_nan(frame.x):
		return Policy.error_value("GetTextSize expects text, positive size, Enum.Font and Vector2 bounds")
	var face: Variant = Face.from_enum(legacy)
	if not _valid_font(face): return Policy.error_value("GetTextSize expects a valid Enum.Font")
	return _measure(Face.system_font(face._data), text, maxi(1, roundi(size)), maxf(0.0, frame.x))

static func get_text_bounds(params: Node) -> Variant:
	if not is_instance_valid(params) or params.is_queued_for_deletion() or params.get_meta("roblox_class", "") != "GetTextBoundsParams":
		return Policy.error_value("GetTextBoundsAsync expects GetTextBoundsParams")
	var text: Variant = parameter(params, "Text")
	var size: Variant = parameter(params, "Size")
	var width: Variant = parameter(params, "Width")
	if not valid_parameter("Text", text) or not _valid_size(size) or not valid_parameter("Width", width):
		return Policy.error_value("Invalid GetTextBoundsParams")
	var face: Variant = parameter(params, "Font")
	var plain := content(text, parameter(params, "RichText"))
	return _measure(Face.system_font(face._data), plain, maxi(1, roundi(size)), width)

static func option(control: Control, key: String) -> Variant:
	var properties: Dictionary = control.get_meta("roblox_properties", {})
	if key == "TextSize": return properties.get("TextSize", control.get_theme_font_size("font_size"))
	return properties.get(key, false)

static func apply_option(control: Control, key: String, value: Variant) -> void:
	store(control, key, value)
	if key == "TextSize":
		control.add_theme_font_size_override("font_size", maxi(1, roundi(value)))
	if key in ["TextWrapped", "TextScaled"] and control is Label:
		var wrap: bool = option(control, "TextWrapped") or option(control, "TextScaled")
		control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF

static func read_control(control: Control, key: String) -> Variant:
	var properties: Dictionary = control.get_meta("roblox_properties", {})
	var text := content(str(control.get("text")).left(MAX_TEXT), bool(properties.get("RichText", false)))
	if key == "ContentText": return text
	var font := control.get_theme_font("font")
	var size := clampi(roundi(float(option(control, "TextSize"))), 1, MAX_SIZE)
	var frame := preload("res://addons/rbxl_importer/roblox_gui_runtime.gd").absolute_rect(control).size
	var scaled := bool(properties.get("TextScaled", false))
	var width := frame.x if scaled or bool(properties.get("TextWrapped", false)) else 0.0
	if scaled and frame.x > 0 and frame.y > 0:
		var low := 1
		var high := 100
		while low < high:
			var candidate := (low + high + 1) >> 1
			var trial := _measure(font, text, candidate, width)
			if trial.x <= frame.x and trial.y <= frame.y:
				low = candidate
			else:
				high = candidate - 1
		size = low
	var bounds := _measure(font, text, size, width)
	if key == "TextFits": return bounds.x <= frame.x and bounds.y <= frame.y
	return bounds
