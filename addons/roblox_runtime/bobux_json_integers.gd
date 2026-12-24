## Preserve JSON-number compatibility for older clients. Only a record with
## integers outside the exact double range receives a decimal sidecar. When
## reading, a sidecar can refine a rounded number but never override edits.
extends RefCounted

const KEY := "__bobux_exact_integers"
const MAX_EXACT := 9007199254740991


static func encode_record(entry: Dictionary) -> Dictionary:
	var properties: Variant = entry.get("roblox_properties", entry.get("properties"))
	if not properties is Dictionary:
		return entry
	var saved := {}
	for key in properties:
		var value: Variant = properties[key]
		if value is Dictionary and value.has("hex"):
			value = value.get("random") # Binary UniqueId
		if value is int and (value > MAX_EXACT or value < -MAX_EXACT):
			saved[key] = str(value)
	if saved.is_empty():
		return entry
	var record := entry.duplicate(false)
	record[KEY] = saved
	return record


static func decode_record(entry: Dictionary) -> void:
	var saved: Variant = entry.get(KEY)
	if not saved is Dictionary:
		return
	entry.erase(KEY)
	var properties: Variant = entry.get("roblox_properties", entry.get("properties"))
	if not properties is Dictionary:
		return
	for key in saved:
		var decimal: Variant = saved[key]
		if not decimal is String or not decimal.is_valid_int() or not properties.has(key):
			continue
		var number := parse_signed(decimal)
		if str(number) != decimal or (number >= -MAX_EXACT and number <= MAX_EXACT):
			continue
		var old: Variant = properties[key]
		if old is Dictionary and old.has("hex"):
			if _matches(old.get("random"), number):
				old["random"] = number
		elif _matches(old, number):
			properties[key] = number


static func _matches(old: Variant, number: int) -> bool:
	return (old is int and old == number) or (old is float and old == float(number))


static func parse_signed(decimal: String) -> int:
	var negative := decimal.begins_with("-")
	var magnitude := decimal.substr(1) if negative else decimal
	var bound := "9223372036854775808" if negative else "9223372036854775807"
	if magnitude.length() > 19 or (magnitude.length() == 19 and magnitude > bound):
		return 0
	if decimal == "-9223372036854775808":
		return -9223372036854775807 - 1
	return decimal.to_int() if decimal.is_valid_int() else 0
