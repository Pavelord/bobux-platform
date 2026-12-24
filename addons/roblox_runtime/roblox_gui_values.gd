extends RefCounted
## API boundary for authored UI records. A JSON array is the on-disk encoding
## of a Color3 or Vector2, never the value Luau code should receive.
const Catalog := preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const Clip := preload("res://addons/roblox_runtime/roblox_animation_clip.gd")

const MEMBERS := {
	"AnchorPoint": "GuiObject", "BackgroundColor3": "GuiObject", "BorderColor3": "GuiObject",
	"TextColor3": "Text", "TextStrokeColor3": "Text", "TextXAlignment": "Text", "TextYAlignment": "Text",
	"ImageColor3": "Image", "ScreenOrientation": "PlayerGui",
}
const ENUM_DEFAULTS := {"TextXAlignment": 2, "TextYAlignment": 1, "ScreenOrientation": 2}
# Instance.new() defaults, deliberately different from Studio toolbar insertion.
const COLOR_DEFAULTS := {
	"BackgroundColor3": Color(0.639215686, 0.635294118, 0.647058824),
	"BorderColor3": Color(0.105882353, 0.164705882, 0.207843137),
	"TextColor3": Color(0.105882353, 0.164705882, 0.207843137),
	"TextStrokeColor3": Color.BLACK, "ImageColor3": Color.WHITE,
}

static func applies(kind: String, key: String) -> bool:
	match MEMBERS.get(key):
		"Text": return kind in ["TextLabel", "TextButton", "TextBox"]
		"Image": return kind in ["ImageLabel", "ImageButton"]
		"PlayerGui": return kind in ["StarterGui", "PlayerGui"]
		"GuiObject": return Catalog.derives_from(kind, "GuiObject")
	return false

static func _component(value: Variant, fallback: float) -> float:
	if value is int or value is float or (value is String and value.is_valid_float()):
		var number := float(value)
		if is_finite(number): return number
	return fallback

static func read(key: String, raw: Variant) -> Variant:
	if ENUM_DEFAULTS.has(key):
		var index: Variant = Clip.enum_value(key, raw)
		return ENUM_DEFAULTS[key] if index == null else index
	if key == "AnchorPoint":
		if raw is Vector2 and raw.is_finite(): return raw
		if raw is Array and raw.size() >= 2:
			return Vector2(_component(raw[0], 0.0), _component(raw[1], 0.0))
		if raw is Dictionary:
			return Vector2(_component(raw.get("x", raw.get("X")), 0.0), _component(raw.get("y", raw.get("Y")), 0.0))
		return Vector2.ZERO
	var fallback: Color = COLOR_DEFAULTS[key]
	if raw is Color:
		return Color(_component(raw.r, fallback.r), _component(raw.g, fallback.g), _component(raw.b, fallback.b))
	if raw is Array and raw.size() >= 3:
		return Color(_component(raw[0], fallback.r), _component(raw[1], fallback.g), _component(raw[2], fallback.b))
	if raw is Dictionary:
		return Color(_component(raw.get("r", raw.get("R")), fallback.r),
			_component(raw.get("g", raw.get("G")), fallback.g), _component(raw.get("b", raw.get("B")), fallback.b))
	return fallback

static func checked(key: String, value: Variant) -> Variant:
	if ENUM_DEFAULTS.has(key): return Clip.enum_value(key, value)
	if key == "AnchorPoint": return value if value is Vector2 and value.is_finite() else null
	if value is Color and is_finite(value.r) and is_finite(value.g) and is_finite(value.b):
		return Color(value.r, value.g, value.b)
	return null

static func store(node: Node, key: String, value: Variant) -> void:
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if value is Vector2:
		props[key] = [value.x, value.y]
	elif value is Color:
		props[key] = [value.r, value.g, value.b]
	else:
		props[key] = value
	node.set_meta("roblox_properties", props)
	# Some older snapshots also carry a direct metadata override.
	if node.has_meta(key): node.set_meta(key, value)
