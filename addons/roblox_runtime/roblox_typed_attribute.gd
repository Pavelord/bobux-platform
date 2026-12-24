extends RefCounted
## Immutable value for attribute kinds without a native Godot Variant.
var lua_metatable: Variant = null
var _kind: String
var _data: Variant
var font_enum_registry: WeakRef
func _init(kind: String, data: Variant) -> void:
	_kind = kind
	_data = data.duplicate(true) if data is Array or data is Dictionary else data
func _bobux_attribute_payload() -> Dictionary:
	return {"__bobux_attribute_type": _kind, "value": _data.duplicate(true) if _data is Array or _data is Dictionary else _data}
func __index(_lua: Variant, key: Variant) -> Variant:
	var label := str(key)
	if label == "__bobux_attribute_kind": return _kind
	match _kind:
		"UDim":
			if label == "Scale": return _data[0]
			if label == "Offset": return int(_data[1])
		"UDim2":
			if label in ["X", "Width"]: return get_script().new("UDim", [_data[0], _data[1]])
			if label in ["Y", "Height"]: return get_script().new("UDim", [_data[2], _data[3]])
			if label == "Lerp": return Callable(self,"Lerp")
		"NumberRange":
			if label == "Min": return _data[0]
			if label == "Max": return _data[1]
		"Rect":
			if label == "Min": return Vector2(_data[0], _data[1])
			if label == "Max": return Vector2(_data[2], _data[3])
			if label == "Width": return _data[2] - _data[0]
			if label == "Height": return _data[3] - _data[1]
		"BrickColor":
			if label == "Name": return preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES.get(int(_data),["Medium stone grey"])[0]
			if label == "Number": return int(_data)
			if label == "Color": return _brick_color()
			if label in ["r", "g", "b"]:
				var color: Color = _brick_color()
				return {"r":color.r, "g":color.g, "b":color.b}[label]
		"Font":
			if label == "Family": return _data.family
			if label == "Bold": return int(_data.weight) >= 700
			if label == "Weight" or label == "Style":
				var ordinal := int(_data.weight if label == "Weight" else _data.style)
				var registry: Variant = font_enum_registry.get_ref() if font_enum_registry != null else null
				return registry.item_from_value("Font" + label, ordinal) if registry != null else ordinal
		"EnumItem":
			if label == "Value": return int(_data.value)
			if label == "EnumType": return {"Name":_data.enum}
		"NumberSequence", "ColorSequence":
			if label == "Keypoints":
				var points := []
				for point in _data: points.append(get_script().new(_kind + "Keypoint", point))
				return points
		"NumberSequenceKeypoint":
			if label == "Time": return _data[0]
			if label == "Value": return _data[1]
			if label == "Envelope": return _data[2]
		"ColorSequenceKeypoint":
			if label == "Time": return _data[0]
			if label == "Value": return Color(_data[1], _data[2], _data[3])
	return _error(label + " is not a valid member of " + _kind)
func __newindex(_lua: Variant, _key: Variant, _value: Variant) -> Variant:
	return _error(_kind + " values are immutable")
func __eq(_lua: Variant, other: Variant) -> bool:
	return other is RefCounted and other.get_script() == get_script() and _kind == other._kind and _data == other._data
func __add(_lua: Variant, other: Variant) -> Variant:
	return _dimension_arithmetic(other,1)
func __sub(_lua: Variant, other: Variant) -> Variant:
	return _dimension_arithmetic(other,-1)
func _dimension_arithmetic(other: Variant, sign_: int) -> Variant:
	if not _kind in ["UDim","UDim2"] or not other is RefCounted or other.get_script() != get_script() or other._kind != _kind:
		return _error("Dimension arithmetic requires matching UDim or UDim2 values")
	var values := []
	for i in _data.size():
		var component: Variant = _data[i] + sign_*other._data[i]
		values.append(posmod(int(component)+2147483648,4294967296)-2147483648 if i%2 == 1 else _f32(float(component)))
	return get_script().new(_kind,values)
func Lerp(self_or_goal: Variant, goal_or_alpha: Variant = null, maybe_alpha: Variant = null) -> Variant:
	var colon: bool = self_or_goal is RefCounted and self_or_goal == self
	var goal: Variant = goal_or_alpha if colon else self_or_goal
	var alpha: Variant = maybe_alpha if colon else goal_or_alpha
	if _kind != "UDim2" or not goal is RefCounted or goal.get_script() != get_script() or goal._kind != "UDim2" or not (alpha is int or alpha is float):
		return _error("UDim2.Lerp expects a UDim2 and numeric alpha")
	var values := []
	for i in _data.size():
		var first := _f32(float(_data[i]))
		var difference := _f32(_f32(float(goal._data[i]))-first)
		var value := _f32(first+_f32(difference*_f32(float(alpha))))
		values.append(int(round(value)) if i%2 == 1 else value)
	return get_script().new("UDim2",values)
func _font_enum_name(domain: String, ordinal: int) -> String:
	var definitions := preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd").DEFINITIONS
	for entry in definitions[domain]:
		if entry[1] == ordinal: return str(entry[0])
	return str(ordinal)

func __tostring(_lua: Variant = null) -> String:
	if _kind == "Font":
		# This is a display representation only. The save/replication payload
		# keeps its family string and the original numeric enum identifiers.
		return "Font { Family = %s, Weight = %s, Style = %s }" % [
			_data.family, _font_enum_name("FontWeight", int(_data.weight)), _font_enum_name("FontStyle", int(_data.style))]
	if _kind=="BrickColor": return preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES.get(int(_data),["Medium stone grey"])[0]
	if _kind=="Rect":
		var labels:PackedStringArray=[]
		for component in _data: labels.append(_dimension_number(component))
		return ", ".join(labels)
	if _kind in ["NumberRange","NumberSequenceKeypoint","ColorSequenceKeypoint"]:
		var label:=""
		for component in _data: label+=_dimension_number(component)+" "
		return label+("0 " if _kind=="ColorSequenceKeypoint" else "")
	if _kind in ["NumberSequence","ColorSequence"]:
		var label:=""
		for point in _data:
			for component in point: label+=_dimension_number(component)+" "
			if _kind=="ColorSequence": label+="0 "
		return label
	if _kind == "UDim": return "%s, %s" % [_dimension_number(_data[0]),int(_data[1])]
	if _kind == "UDim2": return "{%s, %s}, {%s, %s}" % [_dimension_number(_data[0]),int(_data[1]),_dimension_number(_data[2]),int(_data[3])]
	return _kind + " " + str(_data)
func _to_string() -> String:
	return __tostring()
func _brick_color() -> Color:
	var row:Array=preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES.get(int(_data),preload("res://addons/roblox_runtime/brick_color_reference.gd").ENTRIES[194])
	return Color(row[1],row[2],row[3])
func _dimension_number(value: float) -> String:
	if is_nan(value): return "NAN"
	if is_inf(value): return "INF" if value > 0 else "-INF"
	return str(value).trim_suffix(".0")
func _f32(value: float) -> float:
	return PackedFloat32Array([value])[0]
func _error(message: String) -> Variant:
	var error_: Variant = ClassDB.instantiate("LuaError")
	error_.set_message(message)
	return error_
