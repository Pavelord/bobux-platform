extends RefCounted
## Versioned JSON-safe attribute values. Never infer kinds from an untagged array.
const MARKER := "__bobux_attribute_type"
const Value = preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")
const LuaString=preload("res://addons/roblox_runtime/roblox_lua_string.gd")
const KINDS := ["Vector2", "Vector3", "Color3", "CFrame", "UDim", "UDim2", "BrickColor", "NumberRange", "Rect", "NumberSequence", "ColorSequence", "Font", "EnumItem","InstanceHandle","LuaString"]

static func kind(value: Variant) -> String:
	if LuaString.is_value(value):return "string"
	if value is Vector2: return "Vector2"
	if value is Vector3: return "Vector3"
	if value is Color: return "Color3"
	if value is Transform3D: return "CFrame"
	if value is Dictionary and value.has(MARKER): return "string" if value[MARKER]=="LuaString" else str(value[MARKER])
	if value is Object and is_instance_valid(value) and value.has_method("_bobux_attribute_payload"): return str(value._bobux_attribute_payload().get(MARKER, ""))
	return {TYPE_STRING:"string", TYPE_BOOL:"boolean", TYPE_INT:"number", TYPE_FLOAT:"number"}.get(typeof(value), "")

static func encode(value: Variant, depth := 0) -> Variant:
	if depth > 20: return null
	if LuaString.is_value(value):return record("LuaString",Marshalls.raw_to_base64(value.get_bytes()))
	if value is Vector2: return record("Vector2", [value.x, value.y])
	if value is Vector3: return record("Vector3", [value.x, value.y, value.z])
	if value is Color: return record("Color3", [value.r, value.g, value.b])
	if value is Transform3D:
		var b: Basis = value.basis
		return record("CFrame", [value.origin.x,value.origin.y,value.origin.z,b.x.x,b.y.x,b.z.x,b.x.y,b.y.y,b.z.y,b.x.z,b.y.z,b.z.z])
	if value is Object and is_instance_valid(value) and value.has_method("_bobux_attribute_payload"): return value._bobux_attribute_payload()
	if value is Dictionary:
		var result := {}
		for key in value: result[key] = encode(value[key], depth + 1)
		return result
	if value is Array:
		var result := []
		for entry in value: result.append(encode(entry, depth + 1))
		return result
	return value

static func record(type_: String, payload: Variant) -> Dictionary:
	return {MARKER: type_, "value": payload}

static func decode(value: Variant) -> Variant:
	if value is RefCounted and value.get_script()==preload("res://addons/roblox_runtime/roblox_instance_handle.gd"): return value
	if value is Object and is_instance_valid(value) and value.has_method("_bobux_attribute_payload"): value = value._bobux_attribute_payload()
	if not value is Dictionary or not value.has(MARKER): return value
	if not valid_record(value): return null
	var data: Variant = value.value
	match str(value[MARKER]):
		"LuaString":return LuaString.from_bytes(Marshalls.base64_to_raw(data))
		"InstanceHandle": return preload("res://addons/roblox_runtime/roblox_instance_handle.gd").new(str(data.ref))
		"Vector2": return Vector2(data[0],data[1])
		"Vector3": return Vector3(data[0],data[1],data[2])
		"Color3": return Color(data[0],data[1],data[2])
		"CFrame": return Transform3D(Basis(Vector3(data[3],data[6],data[9]),Vector3(data[4],data[7],data[10]),Vector3(data[5],data[8],data[11])),Vector3(data[0],data[1],data[2]))
	return Value.new(str(value[MARKER]), data)

static func valid_record(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2 or not value.has("value") or not value.get(MARKER) in KINDS: return false
	var data: Variant = value.value
	match str(value[MARKER]):
		"LuaString":return LuaString.valid_base64(data)
		"InstanceHandle": return data is Dictionary and data.size()==1 and data.get("ref") is String and data.ref.length()<=512
		"Vector2": return _numbers(data, 2)
		"Vector3", "Color3": return _numbers(data, 3)
		"CFrame": return _numbers(data, 12)
		"UDim": return _numbers(data, 2) and _offset(data[1])
		"UDim2": return _numbers(data, 4) and _offset(data[1]) and _offset(data[3])
		"BrickColor": return (data is float or data is int) and is_finite(float(data)) and data == int(data) and data >= 0 and data <= 65535
		"NumberRange": return _numbers(data, 2) and data[0] <= data[1]
		"Rect": return _numbers(data, 4)
		"NumberSequence", "ColorSequence":
			if not data is Array or data.size() < 2 or data.size() > 1024: return false
			var previous := -1.0
			for point in data:
				if not _numbers(point, 3 if value[MARKER] == "NumberSequence" else 4) or point[0] < previous or point[0] < 0 or point[0] > 1: return false
				if value[MARKER] == "NumberSequence" and point[2] < 0: return false
				previous = point[0]
			return data[0][0] == 0 and data[-1][0] == 1
		"Font":
			return data is Dictionary and data.get("family") is String and data.family.length() <= 4096 and (data.get("weight") is int or data.get("weight") is float) and data.weight == int(data.weight) and int(data.weight) in [100,200,300,400,500,600,700,800,900] and (data.get("style") is int or data.get("style") is float) and data.style == int(data.style) and int(data.style) in [0,1]
		"EnumItem": return data is Dictionary and data.get("enum") is String and (data.get("value") is int or data.get("value") is float) and is_finite(float(data.value)) and data.value == int(data.value)
	return false

static func _numbers(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count: return false
	for number in value:
		if not (number is int or number is float) or not is_finite(float(number)) or absf(float(number)) > 3.4028234663852886e38: return false
	return true
static func _offset(value: Variant) -> bool:
	return value == int(value) and value >= -2147483648 and value <= 2147483647

static func encode_map(attributes: Dictionary) -> Dictionary:
	var result := {}
	for key in attributes: result[key] = encode(attributes[key])
	return result
static func decode_map(attributes: Dictionary) -> Dictionary:
	var result := {}
	for key in attributes: result[key] = decode(attributes[key])
	return result

static func prepare_document(value: Variant, depth := 0) -> Variant:
	if depth > 128: return null
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = encode_map(value[key]) if str(key) == "Attributes" and value[key] is Dictionary else prepare_document(value[key], depth + 1)
		return result
	if value is Array:
		var result := []
		for entry in value: result.append(prepare_document(entry, depth + 1))
		return result
	return value
