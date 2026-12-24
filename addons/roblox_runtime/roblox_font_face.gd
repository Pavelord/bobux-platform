extends RefCounted

const Value = preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")
const Codec = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const EnumValues = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const FAMILY_PREFIX := "rbxasset://fonts/families/"

# Font.fromEnum families from the Studio API in ordinal order.
const LEGACY_FAMILIES := [
	"LegacyArial", "Arial", "Arial", "SourceSansPro", "SourceSansPro", "SourceSansPro", "SourceSansPro",
	"AccanthisADFStd", "Guru", "ComicNeueAngular", "Inconsolata", "HighwayGothic", "Zekton", "PressStart2P",
	"Balthazar", "RomanAntique", "SourceSansPro", "GothamSSm", "GothamSSm", "GothamSSm", "GothamSSm",
	"AmaticSC", "Bangers", "Creepster", "DenkOne", "Fondamento", "FredokaOne", "GrenzeGotisch", "IndieFlower",
	"JosefinSans", "Jura", "Kalam", "LuckiestGuy", "Merriweather", "Michroma", "Nunito", "Oswald", "PatrickHand",
	"PermanentMarker", "Roboto", "RobotoCondensed", "RobotoMono", "Sarpanch", "SpecialElite", "TitilliumWeb",
	"Ubuntu", "BuilderSans", "BuilderSans", "BuilderSans", "BuilderSans", "Arimo", "Arimo",
]
const LEGACY_WEIGHTS := {2: 700, 4: 700, 5: 300, 16: 600, 18: 500, 19: 700, 20: 900, 47: 500, 48: 700, 49: 800, 51: 700}
const SYSTEM_ALIASES := {
	"Arial": "Arial", "Arimo": "Arial", "LegacyArial": "Arial", "GothamSSm": "Montserrat",
	"SourceSansPro": "Source Sans Pro", "BuilderSans": "Segoe UI", "RobotoMono": "Roboto Mono",
	"RobotoCondensed": "Roboto Condensed", "BuilderMono": "Cascadia Mono",
}
const RENDER_CACHE_LIMIT := 128
static var _system_faces: Dictionary = {}


static func libraries() -> Dictionary:
	return {"new": construct, "fromName": from_name, "fromId": from_id, "fromEnum": from_enum}


static func construct(family: Variant, weight: Variant = 400, style: Variant = 0) -> Variant:
	if not family is String or family.length() > 4096:
		return _error("Font.new expects a font family content ID")
	var font_weight: Variant = EnumValues.enum_value("FontWeight", weight)
	var font_style: Variant = EnumValues.enum_value("FontStyle", style)
	if font_weight == null or font_style == null:
		return _error("Expected valid FontWeight and FontStyle values")
	return Value.new("Font", {"family": family, "weight": font_weight, "style": font_style})


static func from_name(name_: Variant, weight: Variant = 400, style: Variant = 0) -> Variant:
	if not name_ is String: return _error("Font.fromName expects a family name")
	return construct(FAMILY_PREFIX + name_ + ".json", weight, style)


static func from_id(id: Variant, weight: Variant = 400, style: Variant = 0) -> Variant:
	if not (id is int or id is float) or not is_finite(float(id)) or id < 0 or float(id) >= 9223372036854775808.0 or id != int(id):
		return _error("Font.fromId expects an asset ID")
	return construct("rbxassetid://%d" % int(id), weight, style)


static func from_enum(value: Variant) -> Variant:
	var id: Variant = EnumValues.enum_value("Font", value)
	if id == null or id < 0 or id >= LEGACY_FAMILIES.size():
		return _error("Font.fromEnum expects a known Enum.Font member")
	return Value.new("Font", _legacy_record(int(id)))


static func _legacy_record(id: int) -> Dictionary:
	return {"family": FAMILY_PREFIX + LEGACY_FAMILIES[id] + ".json", "weight": LEGACY_WEIGHTS.get(id, 400), "style": 1 if id == 6 else 0}


static func legacy_enum(record: Dictionary) -> int:
	var family := str(record.get("family", ""))
	if not family.begins_with(FAMILY_PREFIX): return 100
	var name_ := family.trim_prefix(FAMILY_PREFIX).trim_suffix(".json")
	for id in LEGACY_FAMILIES.size():
		if LEGACY_FAMILIES[id] == name_ and LEGACY_WEIGHTS.get(id, 400) == record.weight and (1 if id == 6 else 0) == record.style:
			return id
	return 100


static func record_from_properties(properties: Dictionary) -> Dictionary:
	var raw: Variant = properties.get("FontFace")
	if raw is Dictionary:
		var record: Variant = raw.get("value") if raw.get("__bobux_attribute_type") == "Font" else raw
		if Codec.valid_record({"__bobux_attribute_type": "Font", "value": record}):
			return {"family": record.family, "weight": int(record.weight), "style": int(record.style)}
	var ordinal: Variant = properties.get("Font", 0)
	if ordinal is String: ordinal = EnumValues.enum_value("Font", ordinal)
	return _legacy_record(int(ordinal) if (ordinal is int or ordinal is float) and ordinal >= 0 and ordinal < LEGACY_FAMILIES.size() else 0)


static func apply_to(control: Control, properties: Dictionary) -> void:
	if not properties.has("FontFace") and not properties.has("Font"):
		return
	var font := system_font(record_from_properties(properties))
	if control.get_theme_font("font") != font:
		control.add_theme_font_override("font", font)


static func system_font(record: Dictionary) -> SystemFont:
	var family := str(record.family).get_file().get_basename()
	var key := "%s:%d:%d" % [record.family, record.weight, record.style]
	var font: SystemFont = _system_faces.get(key)
	if font == null:
		font = SystemFont.new()
		font.font_names = PackedStringArray([str(SYSTEM_ALIASES.get(family, family)), "Arial", "Noto Sans"])
		font.font_weight = int(record.weight)
		font.font_italic = int(record.style) == 1
		if _system_faces.size() >= RENDER_CACHE_LIMIT: _system_faces.erase(_system_faces.keys().front())
		_system_faces[key] = font
	return font


static func _error(message: String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)
