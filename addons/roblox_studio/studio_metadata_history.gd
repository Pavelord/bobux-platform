extends RefCounted
## Instance-scoped metadata deltas coexist with legacy geometry snapshots.
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")

static func capture(node: Node) -> Dictionary:
	var properties: Dictionary = node.get_meta("roblox_properties", {})
	var attributes: Dictionary = {}
	if properties.get("Attributes") is Dictionary: attributes = properties.Attributes.duplicate(true)
	elif node.get_meta("roblox_attributes", {}) is Dictionary: attributes = node.get_meta("roblox_attributes", {}).duplicate(true)
	for key in node.get_meta_list():
		if str(key).begins_with("attribute_"): attributes[str(key).trim_prefix("attribute_")] = node.get_meta(key)
	var raw: Variant = node.get_meta("roblox_tags", properties.get("Tags", []))
	var tags: Array = []
	if raw is Array: tags = raw.duplicate(true)
	elif raw is String:
		if not raw.begins_with("__bobux_blob__:Tags:0:"):
			var text_ := ""
			for index in raw.length(): text_ += "," if raw.unicode_at(index) == 0 else raw.substr(index, 1)
			tags.assign(text_.split(",", false))
	return {"attributes": attributes, "tags": tags}

static func record(host: Node, node: Node, before: Dictionary, label_: String) -> void:
	if host.is_restoring_history: return
	var after := capture(node)
	if before == after: return
	var ref: String = host.data_model._ensure_node_ref(node)
	host._commit_editor_history(label_)
	host.undo_history[-1]["metadata_edit"] = {"target": weakref(node), "ref": ref, "before": before.duplicate(true), "after": after}

static func apply(host: Node, edit: Dictionary, state_key: String) -> bool:
	var target: Node = edit.target.get_ref() if edit.get("target") is WeakRef else null
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not host.is_ancestor_of(target):
		target = _resolve_ref(host, str(edit.get("ref", "")))
	if target == null: return false
	var state: Dictionary = edit[state_key]
	host.is_restoring_history = true
	for key in target.get_meta_list():
		if str(key).begins_with("attribute_") and not state.attributes.has(str(key).trim_prefix("attribute_")): target.remove_meta(key)
	for key in state.attributes: preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(target,str(key),state.attributes[key])
	target.set_meta("roblox_attributes", state.attributes.duplicate(true))
	target.set_meta("roblox_tags", state.tags.duplicate(true))
	var properties: Dictionary = target.get_meta("roblox_properties", {}).duplicate(true)
	properties["Attributes"] = state.attributes.duplicate(true)
	properties["Tags"] = state.tags.duplicate(true)
	target.set_meta("roblox_properties", properties)
	host.is_restoring_history = false
	host._refresh_explorer()
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true

static func _resolve_ref(host: Node, ref: String) -> Node:
	if ref.is_empty(): return null
	var queue: Array[Node] = [host.data_model]
	var seen := {}
	var match_: Node
	while not queue.is_empty():
		var current: Node = queue.pop_back()
		if not is_instance_valid(current) or current.is_queued_for_deletion() or seen.has(current.get_instance_id()): continue
		seen[current.get_instance_id()] = true
		if str(current.get_meta("roblox_ref", "")) == ref:
			if match_ != null: return null # Ambiguous identity must never edit the wrong instance.
			match_ = current
		queue.append_array(InstanceTree.children(current))
	return match_
