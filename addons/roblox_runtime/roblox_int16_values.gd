extends RefCounted

## Luau value types for grid and terrain scripts. Keep these out of the attribute
## codec: Roblox accepts only a subset of its data types in SetAttribute.
var lua_metatable: Variant = null
var _kind: String
var _components: Array

static func libraries() -> Dictionary:
	return {
		"Vector2int16": {"new": vector2},
		"Vector3int16": {"new": vector3},
		"Region3int16": {"new": region3},
	}

static func _error(message: String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)

static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

static func _component(value: float) -> int:
	# Round, then wrap to the signed 16-bit range (including negative overflow).
	return posmod(int(fmod(floor(value), 65536.0)) + 32768, 65536) - 32768

static func _vector(kind: String, components: Array) -> Variant:
	var values: Array = []
	for component in components:
		if not _number(component):
			return _error(kind + " expects finite numeric components")
		values.append(_component(component))
	return preload("res://addons/roblox_runtime/roblox_int16_values.gd").new(kind, values)

static func vector2(x: Variant = 0, y: Variant = 0) -> Variant:
	return _vector("Vector2int16", [x, y])

static func vector3(x: Variant = 0, y: Variant = 0, z: Variant = 0) -> Variant:
	return _vector("Vector3int16", [x, y, z])

static func _is_kind(value: Variant, kind: String) -> bool:
	return value is RefCounted and value.get_script() == preload("res://addons/roblox_runtime/roblox_int16_values.gd") and value._kind == kind

static func region3(minimum: Variant, maximum: Variant) -> Variant:
	if not _is_kind(minimum, "Vector3int16") or not _is_kind(maximum, "Vector3int16"):
		return _error("Region3int16.new expects two Vector3int16 corners")
	return preload("res://addons/roblox_runtime/roblox_int16_values.gd").new("Region3int16", [minimum, maximum])

func _init(kind: String, components: Array) -> void:
	_kind = kind
	_components = components

func __index(_lua: Variant, key: Variant) -> Variant:
	var label := str(key)
	if label == "__bobux_attribute_kind":
		return _kind
	if _kind == "Region3int16":
		if label == "Min": return _components[0]
		if label == "Max": return _components[1]
	else:
		if label == "X": return _components[0]
		if label == "Y": return _components[1]
		if label == "Z" and _components.size() == 3: return _components[2]
	return _error(label + " is not a valid member of " + _kind)

func __newindex(_lua: Variant, _key: Variant, _value: Variant) -> Variant:
	return _error(_kind + " values are immutable")

func __eq(_lua: Variant, other: Variant) -> bool:
	if not _is_kind(other, _kind):
		return false
	if _kind == "Region3int16":
		return _components[0]._components == other._components[0]._components and _components[1]._components == other._components[1]._components
	return _components == other._components

func __tostring(_lua: Variant = null) -> String:
	if _kind == "Region3int16":
		return "%s; %s" % [_components[0].__tostring(), _components[1].__tostring()]
	return ", ".join(_components)

func __add(_lua: Variant, other: Variant) -> Variant:
	return _calculate(other, "+")

func __sub(_lua: Variant, other: Variant) -> Variant:
	return _calculate(other, "-")

func __mul(_lua: Variant, other: Variant) -> Variant:
	return _calculate(other, "*")

func __div(_lua: Variant, other: Variant) -> Variant:
	return _calculate(other, "/")

func _calculate(other: Variant, operation: String) -> Variant:
	var scalar := operation in ["*", "/"] and _number(other)
	if _kind == "Region3int16" or (not scalar and not _is_kind(other, _kind)):
		return _error("Invalid " + _kind + " arithmetic operands")
	var result: Array = []
	for i in _components.size():
		var a: float = _components[i]
		var b: float = other if scalar else other._components[i]
		match operation:
			"+": result.append(a + b)
			"-": result.append(a - b)
			"*": result.append(a * b)
			"/":
				if b == 0.0: return _error("Division by zero in " + _kind)
				# Scalar division truncates toward zero; vector division floors.
				result.append(signf(a / b) * floor(absf(a / b)) if scalar else a / b)
	return _vector(_kind, result)
