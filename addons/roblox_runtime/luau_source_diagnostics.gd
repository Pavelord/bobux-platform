extends RefCounted

## Convert Luau's prepared-chunk positions back to editor lines. A mapping
## is tiny: do not retain entire prepared sources or the Lua VM in a runtime.
const SOURCE_MARKER := "-- BOBUX_AUTHORED_SOURCE\n"

static func describe(coroutine: Object, prepared: String, source_name: String, wrapped: bool) -> Dictionary:
	var named := coroutine.has_method("load_named_string")
	var label := source_name.strip_edges().replace("\r", " ").replace("\n", " ").replace("\t", " ").right(56)
	if label.is_empty() or not named:
		label = "Bobux"
	var offset := 0
	if wrapped:
		var marker := prepared.find(SOURCE_MARKER)
		if marker >= 0:
			offset = prepared.count("\n", 0, marker) + 1
	return {"named": named, "label": label, "offset": offset}

static func load_chunk(coroutine: Object, prepared: String, location: Dictionary) -> Variant:
	if bool(location.get("named", false)):
		return coroutine.call("load_named_string", prepared, location.label)
	return coroutine.call("load_string", prepared)

static func diagnostic(raw: String, location: Dictionary) -> Dictionary:
	if raw.is_empty() or location.is_empty():
		return {"message": raw, "line": 0}
	var prefix := str(location.label) + ":"
	var lines := raw.split("\n")
	var first := 0
	var offset := int(location.offset)
	for index in lines.size():
		var entry := lines[index]
		if not entry.begins_with(prefix):
			continue
		var text := entry.substr(prefix.length())
		var number := text.get_slice(":", 0)
		if not number.is_valid_int():
			continue
		var authored_line := int(number) - offset
		if authored_line < 1:
			# Preserve native prelude failures instead of blaming line one.
			continue
		if first == 0:
			first = authored_line
		lines[index] = prefix + str(authored_line) + text.substr(number.length())
	return {"message": "\n".join(lines), "line": first}
