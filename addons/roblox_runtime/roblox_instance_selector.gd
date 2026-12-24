extends RefCounted
## Compile a bounded selector once, then carry prefix matches down the logical
## Roblox hierarchy. No scene paths or arbitrary native methods are evaluated.
const MAX_LENGTH := 2048
const SCALAR_PROPERTIES := ["Name", "ClassName", "Anchored", "CanCollide", "CanQuery", "CanTouch", "Transparency", "Visible", "Enabled", "Value", "Text"]
const MAX_COMPONENTS := 24
const TOKEN_PATTERN := "\\s*(?:([A-Za-z_][A-Za-z0-9_-]*)|([+-]?(?:[0-9]+(?:\\.[0-9]+)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?)|(\"(?:[^\"\\\\]|\\\\[\"\\\\nrt])*\")|(>>|[>.*#,$=\\[\\]]))"

static func compile(source: String) -> Dictionary:
	if source.length() > MAX_LENGTH:
		return {"error": "selector is too long"}
	var regex := RegEx.create_from_string(TOKEN_PATTERN)
	var tokens: Array[Dictionary] = []
	var offset := 0
	while offset < source.length():
		if source.substr(offset).strip_edges().is_empty():
			break
		var match_ := regex.search(source, offset)
		if match_ == null or match_.get_start() != offset:
			return {"error": "invalid or unsupported selector"}
		for group in range(1, 5):
			if match_.get_start(group) >= 0:
				tokens.append({"kind": group, "value": match_.get_string(group)})
				break
		offset = match_.get_end()
	if tokens.is_empty():
		return {"error": "selector cannot be empty"}
	var parser := SelectorParser.new()
	parser.tokens = tokens
	return parser.parse()

class SelectorParser extends RefCounted:
	var tokens: Array[Dictionary]
	var cursor := 0

	func peek() -> String:
		return tokens[cursor].value if cursor < tokens.size() else ""

	func eat(value: String) -> bool:
		if peek() != value:
			return false
		cursor += 1
		return true

	func take_kind(kind: int) -> String:
		if cursor < tokens.size() and tokens[cursor].kind == kind:
			var result: String = tokens[cursor].value
			cursor += 1
			return result
		return ""

	func name_token() -> String:
		var ident := take_kind(1)
		if not ident.is_empty():
			return ident
		var quoted := take_kind(3)
		return str(JSON.parse_string(quoted)) if not quoted.is_empty() else ""

	func parse() -> Dictionary:
		var branches: Array = []
		var components := 0
		while true:
			var branch: Array = []
			var relation := ">" if eat(">") else ">>"
			if relation == ">>":
				eat(">>")
			while true:
				var tests := compound()
				if tests.is_empty():
					return {"error": "expected a supported selector component"}
				components += 1
				if components > MAX_COMPONENTS:
					return {"error": "selector has too many components"}
				branch.append({"relation": relation, "tests": tests})
				if peek() != ">" and peek() != ">>":
					break
				relation = peek()
				cursor += 1
			branches.append(branch)
			if not eat(","):
				break
		if cursor != tokens.size():
			return {"error": "invalid or unsupported selector"}
		return {"branches": branches}

	func compound() -> Array:
		var tests: Array = []
		if eat("*"):
			tests.append(["any"])
		else:
			var class_name_ := take_kind(1)
			if not class_name_.is_empty():
				tests.append(["class", class_name_])
		while true:
			if peek() == "#" or peek() == ".":
				var prefix := peek()
				cursor += 1
				var label := name_token()
				if label.is_empty():
					return []
				tests.append(["name" if prefix == "#" else "tag", label])
			elif eat("["):
				var attribute := eat("$")
				var label := name_token()
				if label.is_empty() or (not attribute and label not in SCALAR_PROPERTIES):
					return []
				var equality := eat("=")
				var value: Variant = null
				if equality:
					var number := take_kind(2)
					if not number.is_empty():
						value = number.to_float()
						if not is_finite(value):
							return []
					elif eat("true"):
						value = true
					elif eat("false"):
						value = false
					else:
						var quoted := take_kind(3)
						if not quoted.is_empty():
							value = JSON.parse_string(quoted)
						else:
							var literal := take_kind(1)
							if literal.is_empty() or literal == "nil":
								return []
							value = literal
				if not eat("]"):
					return []
				tests.append(["attribute" if attribute else "property", label, equality, value])
			else:
				break
		return tests

# A direct relation consumes exactly one logical hierarchy edge.
# An implicit initial selector is a descendant relation, not a direct one.
static func _direct_depth_limit(branches: Array) -> int:
	var limit := 0
	for branch in branches:
		for component in branch:
			if component.relation != ">":
				return 0
		limit = maxi(limit, branch.size())
	return limit


# With a single descendant component per branch, no ancestor/prefix
# state is needed. The same predicate and logical tree define membership.
static func _simple_descendant_query(branches: Array) -> bool:
	for branch in branches:
		if branch.size() != 1 or branch[0].relation != ">>":
			return false
	return not branches.is_empty()


static func _run_simple_descendants(root: Node, branches: Array, children_of: Callable, predicate: Callable) -> Array[Node]:
	var tests: Array = []
	for branch in branches:
		tests.append(branch[0].tests)
	var result: Array[Node] = []
	var stack: Array[Node] = []
	var parent := root
	while true:
		var children: Array = children_of.call(parent)
		for i in range(children.size() - 1, -1, -1):
			stack.append(children[i])
		if stack.is_empty():
			return result
		parent = stack.pop_back()
		for term in tests:
			if bool(predicate.call(parent, term)):
				result.append(parent)
				break
	return result


static func run(root: Node, branches: Array, children_of: Callable, predicate: Callable) -> Array[Node]:
	var result: Array[Node] = []
	if not is_instance_valid(root):
		return result
	if _simple_descendant_query(branches):
		return _run_simple_descendants(root, branches, children_of, predicate)
	var depth_limit := _direct_depth_limit(branches)
	var stack: Array = [[root, [], [], true, 0] if depth_limit > 0 else [root, [], [], true]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var parent_hits: Array = entry[1]
		var inherited_hits: Array = entry[2]
		var is_root_: bool = entry[3]
		var hits: Array = []
		var cumulative: Array = []
		var selected := false
		if not is_root_:
			for bi in range(branches.size()):
				var branch: Array = branches[bi]
				var group: Array[bool] = []
				var ancestors: Array[bool] = []
				for ci in range(branch.size()):
					var direct: bool = branch[ci].relation == ">"
					var eligible: bool
					if ci == 0:
						eligible = not direct or parent_hits.is_empty()
					elif direct:
						eligible = not parent_hits.is_empty() and parent_hits[bi][ci - 1]
					else:
						eligible = not inherited_hits.is_empty() and inherited_hits[bi][ci - 1]
					var hit := eligible and bool(predicate.call(node, branch[ci].tests))
					group.append(hit)
					ancestors.append(hit or (not inherited_hits.is_empty() and inherited_hits[bi][ci]))
				hits.append(group)
				cumulative.append(ancestors)
				selected = selected or group.back()
			if selected:
				result.append(node)
		if depth_limit > 0:
			var depth: int = entry[4]
			if depth == depth_limit:
				continue
			var children: Array = children_of.call(node)
			for i in range(children.size() - 1, -1, -1):
				stack.append([children[i], hits, cumulative, false, depth + 1])
		else:
			var children: Array = children_of.call(node)
			for i in range(children.size() - 1, -1, -1):
				stack.append([children[i], hits, cumulative, false])
	return result
