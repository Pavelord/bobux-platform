extends RefCounted
## Godot enforces unique Node names. Studio's logical Name can repeat and
## must never become the object identity. Number only newly created roots.
const TreeNames := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")

static func suggest(host: Node, parent: Node, requested: String, batch: Variant = null) -> String:
	if host.get("roblox_explorer") == null or not host.roblox_explorer.increment_names_for_new_instances:
		return requested
	if batch == null: batch = {}
	if not batch.has(parent):
		var used := {}
		for sibling in TreeNames.children(parent):
			used[TreeNames.name_of(sibling)] = true
		batch[parent] = {"used": used, "next": {}}
	var state: Dictionary = batch[parent]
	var result := requested
	if state.used.has(requested):
		var pivot := requested.length()
		while pivot > 0 and requested.unicode_at(pivot - 1) >= 48 and requested.unicode_at(pivot - 1) <= 57:
			pivot -= 1
		# Never overflow / round a long numeric asset or user-defined ID.
		if pivot == 0 or requested.length() - pivot > 15: pivot = requested.length()
		var stem := requested.left(pivot)
		var tail := requested.substr(pivot)
		var width := tail.length() if tail.begins_with("0") else 0
		var number := 1 if tail.is_empty() else tail.to_int() + 1
		number = maxi(number, int(state.next.get(requested, number)))
		result = stem + str(number).pad_zeros(width)
		while state.used.has(result):
			number += 1
			result = stem + str(number).pad_zeros(width)
		state.next[requested] = number + 1
	state.used[result] = true
	return result

static func prepare(host: Node, parent: Node, node: Node, requested: String, batch: Variant = null) -> void:
	var title := suggest(host, parent, requested, batch)
	var internal_name := title.validate_node_name()
	node.name = internal_name if not internal_name.is_empty() else "Instance"
	node.set_meta("Name", title)
	node.set_meta("block_name", title)
	if node.has_meta("roblox_properties"):
		var props: Dictionary = node.get_meta("roblox_properties")
		if props.has("Name"): props["Name"] = title
