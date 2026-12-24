@tool
extends RefCounted

## Decode one RBXLX property at a time. Fields are keyed by relative XML
## element path; no Godot object format or user script is ever evaluated.
const Binary := preload("res://addons/rbxl_importer_v2/native/binary.gd")
const Chunk := preload("res://addons/rbxl_importer_v2/native/chunk.gd")
const Prop := preload("res://addons/rbxl_importer_v2/native/properties.gd")

var ids := {}
var duplicate_refs := {}
var shared := {}
var error := ""
var migrations := {}
var unknown := {}
var warnings := []
var _helpers := Binary.new()
var _numbers := Chunk.new(PackedByteArray())
var _warning_cursor := 0
var _decimal := RegEx.create_from_string(r"^-?(?:0|[1-9][0-9]*)(?:[.][0-9]+)?(?:[eE][+-]?[0-9]+)?$")

func fail(reason: String) -> void:
	if error.is_empty():
		error = reason

func warn(reason: String) -> void:
	if warnings.size() < 64:
		warnings.append(reason)
	elif warnings.size() == 64:
		warnings.append("Further conversion warnings omitted.")

static func numeric_id(token: String) -> int:
	var digits := token.trim_prefix("RBX")
	if digits.is_empty() or digits[0] == "+" or not digits.is_valid_int() or digits[0] == "-":
		return -1
	if digits.length() > 16:
		digits = digits.lstrip("0")
		if digits.length() > 16:
			return -1
	var value := digits.to_int()
	return value if value <= Prop.MAX_SAFE_INT else -1

func _ref(token: String) -> int:
	if duplicate_refs.has(token):
		fail("ambiguous XML referent: " + token.left(160))
		return -1
	if ids.has(token):
		return ids[token]
	if token not in ["", "-1", "null", "nil"]:
		warn("Unresolved XML reference: " + token.left(160))
	return -1

func _integer(text: String, unsigned: bool = false) -> Variant:
	if text.is_empty():
		return 0
	if not text.is_valid_int():
		fail("invalid XML integer")
		return 0
	var negative := text[0] == "-"
	var digits := text.trim_prefix("+").trim_prefix("-").lstrip("0")
	if digits.is_empty():
		return 0
	var limit := "18446744073709551615" if unsigned else ("9223372036854775808" if negative else "9223372036854775807")
	if (negative and unsigned) or digits.length() > limit.length() or (digits.length() == limit.length() and digits > limit):
		fail("integer outside XML property range")
		return 0
	if digits.length() > 16 or (digits.length() == 16 and digits > "9007199254740991"):
		return {"__bobux_int64": ("-" if negative else "") + digits}
	return (-1 if negative else 1) * digits.to_int()

func _float(text: String, default: float = 0.0) -> Variant:
	if text.is_empty():
		return default
	if text.is_valid_float():
		var f := text.to_float()
		if f == 0.0 and text.begins_with("-"):
			return Chunk.NEGATIVE_ZERO
		# Godot's decimal reader rounds long mantissas differently from
		# correctly rounded parsers. Keep the original validated number in
		# the intermediate stream, including float32 authored as long XML.
		if is_finite(f) and (text.length() > 14 or "e" in text or "E" in text) and _decimal.search(text) != null:
			var literal := text if "." in text or "e" in text or "E" in text else text + ".0"
			return {"__bobux_decimal": [null, literal]}
		return _numbers.number(f)
	match text.to_lower():
		"inf", "+inf", "infinity", "+infinity":
			return _numbers.number(INF)
		"-inf", "-infinity":
			return _numbers.number(-INF)
		"nan", "+nan", "-nan":
			return _numbers.number(NAN)
	fail("invalid XML floating point value")
	return default

func _field(v: Dictionary, key: String, default: float = 0.0) -> Variant:
	return _float(str(v.get(key, "")).strip_edges(), default)

func _vector(v: Dictionary, prefix: String = "") -> Array:
	return [_field(v, prefix + "X"), _field(v, prefix + "Y"), _field(v, prefix + "Z")]

func _frame(v: Dictionary, prefix: String = "") -> Dictionary:
	var rotation := []
	for i in 3:
		var row := []
		for j in 3:
			row.append(_field(v, prefix + "R%d%d" % [i, j], 1.0 if i == j else 0.0))
		rotation.append(row)
	return {"position": _vector(v, prefix), "rotation": rotation}

func _udim(v: Dictionary, prefix: String) -> Dictionary:
	return {"scale": _field(v, prefix + "S"), "offset": _integer(str(v.get(prefix + "O", "")).strip_edges())}

func _content(v: Dictionary, prefix: String = "") -> Variant:
	var child := prefix + "/" if not prefix.is_empty() else ""
	for k in ["url", "uri", "Ref", "null", "binary", "hash"]:
		if v.has(child + k):
			var value := str(v[child + k]).strip_edges()
			if k == "Ref":
				return {"source": 2, "ref": _ref(value)}
			if k == "binary" or k == "hash":
				# Preserve non-URL references instead of treating them as empty.
				return {k: value} if not value.is_empty() else ""
			return value if k != "null" else ""
	return str(v.get(prefix, "")).strip_edges()

func _sequence(tag: String, text: String) -> Array:
	var stride := 2 if tag == "NumberRange" else (3 if tag == "NumberSequence" else 5)
	var parts := text.replace("\n", " ").replace("\t", " ").split(" ", false, 500001)
	if parts.size() % stride != 0 or parts.size() > stride * 100000 or (stride == 2 and parts.size() != 2):
		fail("invalid XML %s length" % tag)
		return []
	if stride == 2:
		return [_float(parts[0]), _float(parts[1])]
	var result := []
	for i in range(0, parts.size(), stride):
		var item := {"time": _float(parts[i])}
		if stride == 3:
			item["value"] = _float(parts[i + 1])
		else:
			item["color"] = [_float(parts[i + 1]), _float(parts[i + 2]), _float(parts[i + 3])]
		item["envelope"] = _float(parts[i + stride - 1])
		result.append(item)
		if not error.is_empty():
			return []
	return result

func base64_bytes(text: String) -> PackedByteArray:
	var compact := text.replace("\n", "").replace("\r", "").replace("\t", "").replace(" ", "")
	if compact.is_empty():
		return PackedByteArray()
	if compact.length() % 4:
		fail("invalid XML base64 length")
		return PackedByteArray()
	var raw := Marshalls.base64_to_raw(compact)
	if raw.is_empty() or Marshalls.raw_to_base64(raw) != compact:
		fail("invalid XML base64 payload")
		return PackedByteArray()
	return raw

func _asset_map(text: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Array or parser.data.size() > 100000:
		fail("invalid XML AssetContentMap")
		return {}
	var entries := {}
	for item in parser.data:
		if not item is Dictionary or not item.get("key") is String or not item.get("data") is String or entries.has(item.key):
			fail("malformed or duplicate XML AssetContentMap entry")
			return {}
		entries[item.key] = Chunk.binary(base64_bytes(item.data))
		if not error.is_empty():
			return {}
	return {"flags": 2, "bundleAssetId": "", "entries": entries}

func parse(tag: String, values: Dictionary, attributes: Dictionary) -> Variant:
	var text := str(values.get("", "")).strip_edges()
	match tag:
		"string", "ProtectedString":
			return values.get("", "")
		"bool":
			if text.to_lower() not in ["true", "false", "1", "0", ""]:
				fail("invalid XML bool")
			return text.to_lower() in ["true", "1"]
		"int", "int64", "uint64", "token", "Enum", "SecurityCapabilities", "BrickColor":
			return _integer(text, tag in ["uint64", "SecurityCapabilities"])
		"double", "float":
			return _float(text)
		"CoordinateFrame":
			return _frame(values)
		"OptionalCoordinateFrame":
			var present := values.has("CFrame")
			return {"present": present, "cframe": _frame(values, "CFrame/") if present else {
				"position": [0, 0, 0], "rotation": [[1,0,0],[0,1,0],[0,0,1]]}}
		"Vector3", "Vector3int16":
			return _vector(values)
		"Vector2":
			return [_field(values, "X"), _field(values, "Y")]
		"Color3", "Color3uint8":
			if tag == "Color3" and values.has("R"):
				return [_field(values, "R"), _field(values, "G"), _field(values, "B")]
			var src := attributes if attributes.has("R") else values
			if src.has("R"):
				return [int(src.get("R", 0))/255.0, int(src.get("G", 0))/255.0, int(src.get("B", 0))/255.0]
			var packed := text.to_int()
			return [((packed >> 16) & 255) / 255.0, ((packed >> 8) & 255) / 255.0, (packed & 255) / 255.0]
		"Content", "ContentId":
			return _content(values)
		"Ref":
			return _ref(text)
		"UDim":
			return _udim(values, "")
		"UDim2":
			return {"x": _udim(values, "X"), "y": _udim(values, "Y")}
		"NumberRange", "NumberSequence", "ColorSequence":
			return _sequence(tag, text)
		"Ray":
			return {"origin": _vector(values, "origin/"), "direction": _vector(values, "direction/")}
		"Rect", "Rect2D":
			return {"min": [_field(values, "min/X"), _field(values, "min/Y")], "max": [_field(values, "max/X"), _field(values, "max/Y")]}
		"PhysicalProperties":
			var result := {"custom": str(values.get("CustomPhysics", "")).strip_edges().to_lower() == "true"}
			if result.custom:
				for k in ["Density", "Friction", "Elasticity", "FrictionWeight", "ElasticityWeight", "AcousticAbsorption"]:
					result[k.left(1).to_lower() + k.substr(1)] = _field(values, k, 1.0 if k == "AcousticAbsorption" else 0.0)
			return result
		"Font":
			return {
				"family": _content(values, "Family"),
				"weight": _integer(str(values.get("Weight", "400")).strip_edges()),
				"style": int(str(values.get("Style", "")).strip_edges() == "Italic"),
				"cachedFaceId": _content(values, "CachedFaceId"),
			}
		"Faces", "Axes":
			return _integer(str(values.get(tag.to_lower(), "")).strip_edges())
		"SharedString", "NetAssetRef":
			if not shared.has(text):
				fail("unresolved XML SharedString")
			return shared.get(text, "")
		"BinaryString":
			return Chunk.string_value(base64_bytes(text))
		"AssetContentMap":
			return _asset_map(text)
		"UniqueId":
			return text
		_:
			if not unknown.has(tag):
				unknown[tag] = true
				warn("Unknown XML type retained without runtime conversion: " + tag.left(64))
			return null

func assign(out: Dictionary, ref_id: int, prop: String, value: Variant) -> void:
	if prop in ["Tags", "Name", "Source", "AttributesSerialize", "MaterialColors"]:
		var vals := [value]
		var columns := {}
		_helpers._special(prop, [ref_id], vals, columns)
		if not _helpers.last_error.is_empty():
			fail(_helpers.last_error)
			return
		while _warning_cursor < _helpers._warnings.size():
			warn(_helpers._warnings[_warning_cursor])
			_warning_cursor += 1
		value = vals[0]
		for k in columns:
			if not out.has(k):
				out[k] = columns[k][0] if columns[k] is Array else columns[k]
		if _helpers._extras.has(ref_id):
			out.merge(_helpers._extras[ref_id], false)
			_helpers._extras.erase(ref_id)
	out[prop] = value

func migrate(kind: String, props: Dictionary) -> void:
	var aliases: Dictionary = Binary.ALIASES.get(kind, {})
	for old in aliases:
		var current: String = aliases[old]
		if props.has(old) and not props.has(current):
			props[current] = props[old]
			_note(kind + "." + old + "->" + current)
		elif old in ["Image", "SoundId"] and not props.has(old) and props.get(current) is String and not props[current].is_empty():
			props[old] = props[current]
			_note(kind + "." + current + "->" + old)
	if kind in ["TextLabel", "TextButton", "TextBox"] and not props.has("FontFace"):
		var font: Variant = props.get("Font")
		if font is int and font >= 0 and font < Binary.FONT_FAMILIES.size():
			props["FontFace"] = {
				"family": "rbxasset://fonts/families/%s.json" % Binary.FONT_FAMILIES[font],
				"weight": Binary.FONT_WEIGHTS.get(font, 400), "style": int(font == 6), "cachedFaceId": "",
			}
			_note(kind + ".Font->FontFace")
	if kind in ["ScreenGui", "GuiMain"] and not props.has("ScreenInsets") and props.get("IgnoreGuiInset") is bool:
		props["ScreenInsets"] = 1 if props["IgnoreGuiInset"] else 2
		_note(kind + ".IgnoreGuiInset->ScreenInsets")

func _note(key: String) -> void:
	migrations[key] = int(migrations.get(key, 0)) + 1

func finish() -> void:
	var count := _numbers.non_finite + _helpers._non_finite
	if count:
		warn("Preserved %d non-finite value(s) as typed markers." % count)
