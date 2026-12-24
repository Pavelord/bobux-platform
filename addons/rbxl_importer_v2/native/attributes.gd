@tool
extends "res://addons/rbxl_importer_v2/native/chunk.gd"

## Attributes use a separate set of type IDs and little-endian scalar fields.
## Their raw AttributesSerialize bytes remain alongside these decoded values.

func _init(bytes: PackedByteArray) -> void:
	super(bytes)

static func _typed(kind: String, value: Variant) -> Dictionary:
	return {"__bobux_attribute_type": kind, "value": value}

func _string_value() -> Variant:
	var value: Variant = string_value(blob())
	if value is Dictionary:
		return _typed("LuaString", value["__bobux_binary_base64"])
	return value

func _keypoints(color: bool) -> Array:
	var result := []
	for i in count(20 if color else 12):
		var envelope: Variant = f32()
		var t: Variant = f32()
		result.append([t, f32(), f32(), f32()] if color else [t, f32(), envelope])
	return result

func read_attributes() -> Dictionary:
	var result := {}
	if data.is_empty():
		return result
	for i in count(5):
		var key := text()
		if result.has(key):
			fail("duplicate attribute")
		var kind := u8()
		match kind:
			0x02:
				result[key] = _string_value()
			0x03:
				result[key] = u8() != 0
			0x04:
				result[key] = s32()
			0x05:
				result[key] = f32()
			0x06:
				result[key] = f64()
			0x09:
				result[key] = _typed("UDim", [f32(), s32()])
			0x0a:
				result[key] = _typed("UDim2", [f32(), s32(), f32(), s32()])
			0x0e:
				result[key] = _typed("BrickColor", u32())
			0x0f:
				result[key] = _typed("Color3", vec3())
			0x10:
				result[key] = _typed("Vector2", [f32(), f32()])
			0x11:
				result[key] = _typed("Vector3", vec3())
			0x14:
				var p := vec3()
				var r := rotation()
				if r.size() == 3:
					result[key] = _typed("CFrame", p + r[0] + r[1] + r[2])
			0x15:
				result[key] = _typed("EnumItem", {"enum": _string_value(), "value": u32()})
			0x17:
				result[key] = _typed("NumberSequence", _keypoints(false))
			0x19:
				result[key] = _typed("ColorSequence", _keypoints(true))
			0x1b:
				result[key] = _typed("NumberRange", [f32(), f32()])
			0x1c:
				result[key] = _typed("Rect", [f32(), f32(), f32(), f32()])
			0x21:
				var weight := u16()
				var style := u8()
				result[key] = _typed("Font", {
					"family": _string_value(), "weight": weight,
					"style": style, "cachedFaceId": _string_value(),
				})
			_:
				fail("unsupported attribute type 0x%02X" % kind)
		if not error.is_empty():
			return {}
	if pos != data.size():
		fail("trailing attribute bytes")
	return result
