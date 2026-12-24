extends RefCounted

## Roblox format specifiers are NOT Godot String.format patterns; keep
## argument values opaque, use 1-based positions, never evaluate nested data.
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const MAX_TEXT := 1048576
const MAX_ARGS := 1024
static var _token := RegEx.create_from_string("[{]([a-zA-Z0-9_]+)(?::([a-zA-Z0-9]+))?[}]")

static func _decimal(number: float, locale: String, grouped: bool) -> String:
	var raw := "%.2f" % absf(number)
	var split := raw.split(".")
	if split.size() != 2: return raw
	var lang := locale.get_slice("-", 0)
	var separator := ","
	var decimal := "."
	if lang in ["fr", "ru", "pl", "uk", "fi", "sv", "cs", "hu", "nb"]:
		separator = "\u00a0"
		decimal = ","
	elif lang in ["de", "es", "pt", "it", "nl", "da", "tr", "vi", "id"] and locale not in ["es-mx", "es-us", "de-ch"]:
		separator = "."
		decimal = ","
	var digits: String = split[0]
	if grouped:
		var i := digits.length() - 3
		while i > 0:
			digits = digits.insert(i, separator)
			i -= 3
	return ("-" if number < 0 else "") + digits + decimal + split[1]

static func _hex(number: int, upper: bool) -> String:
	var digits := "0123456789ABCDEF" if upper else "0123456789abcdef"
	var output := ""
	for i in 16:
		output = digits[number & 15] + output
		number >>= 4
		if number == 0: break
	return output

static func _render(item: Variant, kind: String, locale: String, translate: Callable) -> Variant:
	if kind == "" and (item is String or item is int or item is float or item is bool): return str(item)
	if kind == "translate" and item is String: return translate.call(item)
	if not (item is float or item is int) or not is_finite(float(item)):
		return Policy.error_value("Invalid localization parameter for " + kind)
	var number := float(item)
	match kind:
		"fixed", "num": return _decimal(number, locale, kind == "num")
		"int", "hex", "HEX":
			if absf(number) >= 9223372036854775808.0: return Policy.error_value("Localization number out of range")
			var integer := roundi(number)
			return str(integer) if kind == "int" else _hex(integer, kind == "HEX")
		"datetime", "iso8601":
			if number < -62135596800.0 or number >= 253402300800.0: return Policy.error_value("Localization timestamp out of range")
			if kind == "iso8601": return Time.get_datetime_string_from_unix_time(int(number)) + "Z"
			return Time.get_datetime_string_from_unix_time(int(number), true)
	return Policy.error_value("Unsupported localization parameter " + kind)

static func apply(template: String, args: Variant, locale: String, translate: Callable) -> Variant:
	if args != null and not (args is Array or args is Dictionary):
		return Policy.error_value("Localization arguments must be a table")
	if template.length() > MAX_TEXT: return Policy.error_value("Localization text too large")
	var at := 0
	var count := 0
	var result := PackedStringArray()
	var remaining := MAX_TEXT - template.length()
	while at < template.length():
		var found := _token.search(template, at)
		if found == null: break
		count += 1
		if count > MAX_ARGS: return Policy.error_value("Too many format parameters")
		var key := found.get_string(1)
		var value: Variant = null
		if args is Dictionary: value = args.get(key)
		if args is Array and key.length() < 10 and key.is_valid_int():
			var index := key.to_int()
			if index > 0 and index <= args.size(): value = args[index-1]
		if value == null: return Policy.error_value("Missing localization parameter " + key.left(80))
		var rendered: Variant = _render(value, found.get_string(2), locale, translate)
		if not rendered is String: return rendered
		remaining -= rendered.length() - found.get_string().length()
		if remaining < 0: return Policy.error_value("Formatted localization text too large")
		result.append(template.substr(at, found.get_start() - at))
		result.append(rendered)
		at = found.get_end()
	result.append(template.substr(at))
	return "".join(result)
