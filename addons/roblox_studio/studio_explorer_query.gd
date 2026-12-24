extends RefCounted
## A small, read-only Explorer query language. Parse once per keystroke;
## never evaluate script text or arbitrary properties on a live object.
const Classes := preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const PART_FIELDS := {
	"anchored": ["anchored", "Anchored", true],
	"locked": ["locked", "Locked", false],
	"cancollide": ["can_collide", "CanCollide", true],
	"canquery": ["CanQuery", "CanQuery", true],
	"cantouch": ["CanTouch", "CanTouch", true],
	"massless": ["Massless", "Massless", false],
	"material": ["material_type", "Material", "Plastic"],
	"transparency": ["transparency", "Transparency", 0.0],
	"reflectance": ["Reflectance", "Reflectance", 0.0],
}
# Only these properties and component indices may reach the part readers.
const PART_AXES := {
	"position.x": ["Position", 0], "position.y": ["Position", 1], "position.z": ["Position", 2],
	"size.x": ["Size", 0], "size.y": ["Size", 1], "size.z": ["Size", 2],
	"color.r": ["Color", 0], "color.g": ["Color", 1], "color.b": ["Color", 2],
}
const OPS := [":", "=", "==", "!=", "<", ">", "<=", ">="]
static var _class_names := {}
var read_part_color: Callable
var _tokens: Array[String] = []
var _cursor := 0
var _root := {}
var error := ""

func parse(text: String) -> void:
	_tokens.clear()
	_cursor = 0
	_root = {}
	error = ""
	if text.length() > 1024:
		error = "Query too long"
		return
	_tokenize(text.to_lower())
	if not error.is_empty() or _tokens.is_empty(): return
	_root = _parse_union(0)
	if _cursor < _tokens.size() and error.is_empty(): error = "Unexpected token"

func _tokenize(text: String) -> void:
	var i := 0
	while i < text.length():
		if _tokens.size() >= 192:
			error = "Too many terms"
			return
		var start := i
		var c := text[i]
		i += 1
		if c in [" ", "\t", "\n", "\r"]: continue
		if c == '"':
			while i < text.length() and text[i] != '"': i += 1
			if i == text.length():
				error = "Missing quote"
				return
			i += 1
		elif c in ["=", "!", "<", ">"]:
			if i < text.length() and text[i] == "=": i += 1
		elif c not in ["(", ")", ":"]:
			while i < text.length() and not ' \t\r\n"():=!<>'.contains(text[i]): i += 1
		_tokens.append(text.substr(start, i - start))

func _peek() -> String:
	return _tokens[_cursor] if _cursor < _tokens.size() else ""

func _parse_union(depth: int) -> Dictionary:
	if depth > 16:
		error = "Too many nested groups"
		return {}
	var arms := []
	while error.is_empty():
		var terms := []
		while _peek() not in ["", ")", "or"] and error.is_empty():
			if _peek() == "and" and not terms.is_empty(): _cursor += 1
			if _peek() == "(":
				_cursor += 1
				terms.append(_parse_union(depth + 1))
				if _peek() != ")":
					error = "Missing parenthesis"
					break
				_cursor += 1
			else:
				terms.append(_parse_term())
		if terms.is_empty():
			if error.is_empty(): error = "Missing term"
			return {}
		arms.append(terms[0] if terms.size() == 1 else {"all": terms})
		if _peek() != "or": break
		_cursor += 1
	if arms.is_empty(): return {}
	return arms[0] if arms.size() == 1 else {"any": arms}

func _parse_term() -> Dictionary:
	var token := _peek()
	if token in ["", "and", "or", ")", "!"] or token in OPS:
		error = "Expected a name"
		return {}
	_cursor += 1
	if _peek() not in OPS:
		if token.begins_with('"'): return {"name": token.substr(1, token.length() - 2)}
		if "." in token or token == "*": return {"path": token.split("."), "literal": token}
		return {"text": token}
	var op := _peek()
	_cursor += 1
	var value := _peek()
	if value in ["", "(", ")", "and", "or"] or value in OPS:
		error = "Missing value"
		return {}
	_cursor += 1
	if value.begins_with('"'):
		value = value.substr(1, value.length() - 2)
		if token == "color" and op in ["=", "=="]:
			var rgb := _parse_unit(value)
			if rgb.size() == 3:
				for channel in rgb:
					if channel < 0 or channel > 255 or channel != floorf(channel):
						return {"any": []} # False term; other OR branches remain valid.
				return {"part_unit": "Color", "op": op, "value": rgb}
		if token in ["position", "size"] and op in ["=", "==", ">"]:
			var unit := _parse_unit(value)
			if unit.size() == 3:
				return {"part_unit": "Position" if token == "position" else "Size", "op": op, "value": unit}
	if token == "is" and op == ":":
		if _class_names.is_empty():
			for key in Classes.CLASSES: _class_names[str(key).to_lower()] = key
		return {"is_a": _class_names.get(value, value)}
	if op == ":" and token not in ["name", "class", "tag"]:
		error = "Unknown filter"
		return {}
	if token.begins_with("color.") and PART_AXES.has(token):
		if not value.is_valid_float(): return {"any": []}
		var limit := float(value)
		if not is_finite(limit) or (op in ["=", "=="] and limit != floorf(limit)): return {"any": []}
	return {"key": token, "op": op, "value": value}

# Parse once per query. A malformed triple falls through to the old no-match
# property path; it must not suppress a valid alternative in an OR expression.
func _parse_unit(text: String) -> Array[float]:
	var fields := text.split(",", true)
	if fields.size() != 3: return []
	# Keep scalar precision. A Vector3 literal would round the thresholds first.
	var unit: Array[float] = []
	for i in 3:
		var scalar := fields[i].strip_edges()
		if not scalar.is_valid_float(): return []
		var number := float(scalar)
		if not is_finite(number): return []
		unit.append(number)
	return unit

func matches(node: Node, display: String, kind: String) -> bool:
	return error.is_empty() and not _root.is_empty() and _test(_root, node, display.to_lower(), kind)

func _test(expr: Dictionary, node: Node, display: String, kind: String) -> bool:
	if expr.has("any"):
		for term in expr.any:
			if _test(term, node, display, kind): return true
		return false
	if expr.has("all"):
		for term in expr.all:
			if not _test(term, node, display, kind): return false
		return true
	if expr.has("text"): return display.contains(expr.text)
	if expr.has("name"): return display.contains(expr.name)
	if expr.has("is_a"): return Classes.derives_from(kind, expr.is_a)
	if expr.has("path"): return display.contains(expr.literal) or _path_matches(node, expr.path)
	if expr.has("part_unit"):
		var actual_unit: Variant = _part_vector(node, kind, expr.part_unit)
		if actual_unit == null: return false
		# Every axis must satisfy the scalar comparison, not lexicographic order.
		var expected: Array[float] = expr.value
		for i in 3:
			var component := float(actual_unit[i])
			if expr.op == ">":
				if component <= expected[i]: return false
			elif not is_equal_approx(component, expected[i]):
				return false
		return true
	if expr.key == "tag": return _tagged(node, expr.value)
	if expr.key == "class": return kind.to_lower() == expr.value
	var value: Variant = _property(node, display, kind, expr.key)
	if value == null: return false
	if value is int or value is float:
		if not str(expr.value).is_valid_float(): return false
		var number := float(expr.value)
		match expr.op:
			">": return value > number
			"<": return value < number
			">=": return value >= number
			"<=": return value <= number
			"!=": return not is_equal_approx(float(value), number)
			_: return is_equal_approx(float(value), number)
	if expr.op not in [":", "=", "==", "!="]: return false
	var actual := str(value).to_lower()
	var equal := actual == str(expr.value) if value is bool else actual.contains(expr.value)
	return not equal if expr.op == "!=" else equal

func _part_vector(node: Node, kind: String, field: String) -> Variant:
	if field not in ["Position", "Size", "Color"]: return null
	if not node is MeshInstance3D or not node.is_inside_tree() or not Classes.derives_from(kind, "BasePart"): return null
	if field == "Color":
		if not read_part_color.is_valid(): return null
		var tint: Variant = read_part_color.call(node)
		if not tint is Color: return null
		# Compare the same byte channels shown in Properties, not a material tint.
		var rgb := Vector3(tint.r, tint.g, tint.b)
		if not rgb.is_finite(): return null
		for i in 3:
			if rgb[i] < 0 or rgb[i] > 1: return null
		return Vector3i(roundi(tint.r * 255), roundi(tint.g * 255), roundi(tint.b * 255))
	var engine := node.get_node_or_null("/root/LuaScriptEngine")
	if engine == null: return null
	# Reuse live stud dimensions and world positions (origin and mirrored Z).
	# Unlike wrap(), this temporary reader leaves no wrapper in node metadata.
	var vector: Variant = engine.BobuxInstance.new(node).GetProperty(field)
	return vector if vector is Vector3 and vector.is_finite() else null

func _property(node: Node, display: String, kind: String, key: String) -> Variant:
	match key:
		"name": return display
		"classname": return kind
		"parent":
			var parent := Names.parent(node)
			return Names.name_of(parent) if is_instance_valid(parent) else ""
		"archivable": return node.get_meta("Archivable", node.get_meta("roblox_properties", {}).get("Archivable", true))
		"disabled", "enabled":
			if not Classes.derives_from(kind, "BaseScript"): return null
			var disabled := bool(node.get_meta("disabled", node.get_meta("roblox_properties", {}).get("Disabled", false)))
			return disabled if key == "disabled" else not disabled
	if PART_AXES.has(key):
		var axis: Array = PART_AXES[key]
		var vector: Variant = _part_vector(node, kind, axis[0])
		return vector[axis[1]] if vector != null else null
	if not PART_FIELDS.has(key) or not Classes.derives_from(kind, "BasePart"): return null
	if key == "locked": return preload("res://addons/roblox_studio/studio_viewport_selection.gd").locked(node)
	var field: Array = PART_FIELDS[key]
	return node.get_meta(field[0], node.get_meta("roblox_properties", {}).get(field[1], field[2]))

# Use the same authored and legacy tag sources for search and completion.
static func tags_for(node: Node) -> Variant:
	var tags: Variant = node.get_meta("roblox_tags", node.get_meta("roblox_properties", {}).get("Tags", []))
	if tags is String:
		if tags.begins_with("__bobux_blob__:"): return null
		var clean := ""
		for i in tags.length(): clean += "," if tags.unicode_at(i) == 0 else tags[i]
		tags = clean.split(",", false)
	return tags

func _tagged(node: Node, query: String) -> bool:
	var tags: Variant = tags_for(node)
	if tags is Array or tags is PackedStringArray:
		for tag in tags:
			if str(tag).strip_edges().to_lower() == query: return true
	return false

func _path_matches(node: Node, parts: PackedStringArray) -> bool:
	var last := parts.size() - 1
	if parts[last] != "**":
		return _prefix_ends_at(node, parts, last)
	# .** requires a proper ancestor. A nearer namesake may not match the
	# complete prefix, so keep looking up the logical tree after a miss.
	last -= 1
	if last < 0: return true
	var ancestor := Names.parent(node)
	while ancestor != null:
		if _prefix_ends_at(ancestor, parts, last): return true
		ancestor = Names.parent(ancestor)
	return false

func _prefix_ends_at(candidate: Node, parts: PackedStringArray, last: int) -> bool:
	var cursor := candidate
	for i in range(last, -1, -1):
		if cursor == null or (parts[i] != "*" and Names.name_of(cursor).to_lower() != parts[i]): return false
		if i > 0: cursor = Names.parent(cursor)
	return true
