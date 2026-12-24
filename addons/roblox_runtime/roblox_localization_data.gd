extends RefCounted

## Checked, copy-on-write storage for LocalizationTable. The durable copy is
## legacy 'Contents' JSON so a clone or an authored map does not depend on
## live translator instances. Only validated strings cross this boundary.
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const CACHE := &"_bobux_localization_cache"
const LIMIT := 2097152
const MAX_ROWS := 4096
const FIELDS := {"Key":"key", "Source":"source", "Context":"context", "Example":"examples"}
const MUTATORS := {
	"RemoveEntry":3, "RemoveEntryValue":4, "RemoveKey":1, "RemoveTargetLocale":1,
	"SetEntry":3, "SetEntryContext":4, "SetEntryExample":4, "SetEntryKey":4,
	"SetEntrySource":4, "SetEntryValue":5,
}
static var _locale_pattern := RegEx.create_from_string("^[a-z]{2,3}(-[a-z0-9]{2,8})*$")

static func locale(value: Variant) -> String:
	if not value is String or value.length() > 36: return ""
	var canonical := str(value).replace("_", "-").to_lower()
	return canonical if _locale_pattern.search(canonical) != null else ""

static func locale_for(node: Node, field: String, fallback: String) -> String:
	var raw: Variant = node.get_meta(field, node.get_meta("roblox_properties", {}).get(field, fallback))
	var result := locale(raw)
	return fallback if result.is_empty() else result

static func source_locale(node: Node) -> String:
	return locale_for(node, "SourceLocaleId", "en-us")

static func _normalize(entries: Variant, legacy: bool) -> Variant:
	if entries is Dictionary and not legacy and entries.is_empty(): return []
	if not entries is Array or entries.size() > MAX_ROWS: return "Expected a bounded array of localization entries"
	var output := []
	var seen := {}
	var remaining := LIMIT
	for input in entries:
		if not input is Dictionary: return "Each localization entry must be a dictionary"
		var row := {"Values":{}}
		for field in FIELDS:
			var value: Variant = input.get(FIELDS[field] if legacy else field, "")
			if not value is String: return field + " must be a string"
			remaining -= value.length()
			if remaining < 0: return "Localization table is too large"
			row[field] = value
		if row.Key.is_empty() and row.Source.is_empty(): return "Expected non-empty Key or Source"
		var identity := "k:" + str(row.Key) if not row.Key.is_empty() else "s:" + JSON.stringify([row.Source,row.Context])
		if seen.has(identity): return "Duplicate localization entry"
		seen[identity] = true
		var values: Variant = input.get("values" if legacy else "Values", {})
		if values is Array and values.is_empty(): values = {}
		if not values is Dictionary or values.size() > 256: return "Values must be a locale-to-text dictionary"
		for tag in values:
			var id := locale(tag)
			if id.is_empty() or row.Values.has(id) or not values[tag] is String: return "Invalid locale or duplicate translation"
			remaining -= id.length() + values[tag].length()
			if remaining < 0: return "Localization table is too large"
			if not values[tag].is_empty(): row.Values[id] = values[tag]
		output.append(row)
	return output

static func _encode(rows: Array) -> String:
	var payload := []
	for row in rows:
		var encoded := {"values":row.Values}
		for k in FIELDS:
			if not row[k].is_empty(): encoded[FIELDS[k]] = row[k]
		payload.append(encoded)
	return JSON.stringify(payload)

static func _index(rows: Array, raw: String) -> Dictionary:
	var by_key := {}
	var by_source := {}
	for row in rows:
		if not row.Key.is_empty(): by_key[row.Key] = row
		if not row.Source.is_empty():
			if not by_source.has(row.Source): by_source[row.Source] = []
			by_source[row.Source].append(row)
	return {"rows":rows, "keys_by_name":by_key, "sources":by_source, "raw":raw}

static func _decode(raw: String) -> Variant:
	# Malformed user input must become a catchable Luau error, not an
	# unconditional Godot error logged by JSON.parse_string().
	var parser := JSON.new()
	if parser.parse(raw) != OK: return null
	return parser.data

static func snapshot(node: Node) -> Dictionary:
	var raw: Variant = node.get_meta("roblox_properties", {}).get("Contents", "[]")
	if not raw is String or raw.length() > LIMIT: raw = "[]"
	var cached: Dictionary = node.get_meta(CACHE, {})
	if cached.get("raw") == raw: return cached
	var checked: Variant = _normalize(_decode(raw), true)
	var data := _index(checked if checked is Array else [], raw if checked is Array else "[]")
	node.set_meta(CACHE, data)
	return data

static func replace(node: Node, input: Variant, legacy: bool = false) -> Variant:
	if legacy:
		if not input is String or input.length() > LIMIT: return Policy.error_value("Expected localization JSON")
		input = _decode(input)
	var entries: Variant = _normalize(input, legacy)
	if entries is String: return Policy.error_value(entries)
	var raw := _encode(entries)
	if raw.to_utf8_buffer().size() > LIMIT: return Policy.error_value("Localization table is too large")
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	props.Contents = raw
	node.set_meta("roblox_properties", props)
	node.set_meta(CACHE, _index(entries, raw))
	return null

static func _find(rows: Array, key: String, source: String, context: String) -> int:
	for i in rows.size():
		var row: Dictionary = rows[i]
		if key != "":
			if key == row.Key: return i
		elif row.Key == "" and source == row.Source and context == row.Context: return i
	return -1

static func edit(node: Node, method: String, args: Array) -> Variant:
	for i in int(MUTATORS[method]):
		if not args[i] is String or args[i].length() > LIMIT:
			return Policy.error_value("%s expects string argument #%d" % [method, i+1])
	# Never edit the indexed copy in place: a rejected conflict leaves both
	# the live translator and serialized data untouched.
	var rows: Array = snapshot(node).rows.duplicate(true)
	if method == "RemoveTargetLocale":
		var target := locale(args[0])
		if target.is_empty(): return Policy.error_value("Invalid target locale")
		for row in rows: row.Values.erase(target)
		return replace(node, rows)
	var key: String = args[0]
	var direct := method in ["RemoveKey", "SetEntry"]
	var source: String = "" if direct else args[1]
	var context: String = "" if direct else args[2]
	var index := _find(rows, key, source, context)
	if method.begins_with("Remove") and index < 0: return null
	if method in ["RemoveKey", "RemoveEntry"]:
		rows.remove_at(index)
		return replace(node, rows)
	var row: Dictionary = rows[index] if index >= 0 else {"Key":key,"Source":source,"Context":context,"Example":"","Values":{}}
	if index < 0: rows.append(row)
	if method in ["SetEntry", "SetEntryValue", "RemoveEntryValue"]:
		var id := locale(args[1] if direct else args[3])
		if id.is_empty(): return Policy.error_value("Invalid target locale")
		var value: String = "" if method == "RemoveEntryValue" else (args[2] if direct else args[4])
		if value.is_empty(): row.Values.erase(id)
		else: row.Values[id] = value
		if direct and id == source_locale(node): row.Source = value
	else:
		row[method.trim_prefix("SetEntry")] = args[3]
	return replace(node, rows)
