extends RefCounted
## Shared constructors and the boundary between Luau values and legacy GUI records.
const Value = preload("res://addons/roblox_runtime/roblox_typed_attribute.gd")

static func libraries() -> Dictionary:
	return {
		"UDim": {"new": new_udim},
		"UDim2": {"new": new_udim2, "fromScale": from_scale, "fromOffset": from_offset},
	}

static func new_udim(scale_: Variant = 0, offset: Variant = 0) -> Variant:
	if not _number(scale_) or not _number(offset): return _error("UDim.new expects numeric scale and offset")
	return Value.new("UDim", [_scale(float(scale_)), _offset(float(offset))])

static func new_udim2(x_scale: Variant = 0, x_offset: Variant = 0, y_scale: Variant = 0, y_offset: Variant = 0) -> Variant:
	if is_kind(x_scale,"UDim") and is_kind(x_offset,"UDim"):
		return Value.new("UDim2", x_scale._data + x_offset._data)
	if not _number(x_scale) or not _number(x_offset) or not _number(y_scale) or not _number(y_offset): return _error("UDim2.new expects four numbers or two UDim values")
	return Value.new("UDim2", [_scale(float(x_scale)), _offset(float(x_offset)), _scale(float(y_scale)), _offset(float(y_offset))])

static func from_scale(x: Variant = 0, y: Variant = 0) -> Variant:
	return new_udim2(x,0,y,0)
static func from_offset(x: Variant = 0, y: Variant = 0) -> Variant:
	return new_udim2(0,x,0,y)

static func is_kind(value: Variant, kind: String) -> bool:
	return value is RefCounted and value.get_script() == Value and value._kind == kind

static func to_gui_record(value: Variant) -> Variant:
	if is_kind(value,"UDim2"):
		return {"x":{"scale":value._data[0],"offset":value._data[1]},"y":{"scale":value._data[2],"offset":value._data[3]}}
	if is_kind(value,"UDim"):
		return {"scale":value._data[0],"offset":value._data[1]}
	return value

static func from_gui_record(value: Variant, resolved := Vector2.ZERO) -> Variant:
	if is_kind(value,"UDim2"): return value
	if value is Array and value.size() == 4: return new_udim2(value[0],value[1],value[2],value[3])
	if value is Dictionary:
		if value.get("__bobux_attribute_type") == "UDim2":
			return preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(value)
		var x: Variant = value.get("x",value.get("X",{}))
		var y: Variant = value.get("y",value.get("Y",{}))
		if x is Dictionary and y is Dictionary:
			return new_udim2(x.get("scale",x.get("Scale",0)),x.get("offset",x.get("Offset",0)),y.get("scale",y.get("Scale",0)),y.get("offset",y.get("Offset",0)))
	return from_offset(resolved.x,resolved.y)

static func udim_from_gui_record(value: Variant, default_offset: int = 0) -> Variant:
	if is_kind(value, "UDim"):
		return value
	if value is Array and value.size() >= 2:
		return new_udim(value[0], value[1])
	if value is Dictionary:
		return new_udim(value.get("scale", value.get("Scale", 0)), value.get("offset", value.get("Offset", default_offset)))
	return new_udim(0, default_offset)

static func _number(value: Variant) -> bool:
	return value is int or value is float or (value is String and value.is_valid_float())
static func _scale(value: float) -> float:
	return PackedFloat32Array([value])[0]
static func _offset(value: float) -> int:
	# Measured Studio 0.745: out-of-range/NaN/Inf all become INT32_MIN.
	if not is_finite(value) or value >= 2147483648 or value <= -2147483649: return -2147483648
	return int(value)
static func _error(message: String) -> Variant:
	var error_: Variant = ClassDB.instantiate("LuaError")
	error_.set_message(message)
	return error_
