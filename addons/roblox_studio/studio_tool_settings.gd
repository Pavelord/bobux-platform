extends RefCounted
## A Tool is not a viewport block. Never rebuild the scene to undo a flag.
## Preserve both authored properties and any separate direct overrides.
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const DEFAULTS := {"CanBeDropped": true, "Enabled": true, "ManualActivationOnly": false, "RequiresHandle": true, "ToolTip": ""}


static func _ours(host: Node, node: Node) -> bool:
	return is_instance_valid(host) and is_instance_valid(node) and node.is_inside_tree() \
		and not node.is_queued_for_deletion() and host.is_ancestor_of(node) \
		and is_instance_valid(host.data_model) and node.is_in_group("roblox_tools") \
		and node.get_meta("roblox_class", "") in ["Tool", "HopperBin"]


static func _valid(key: String, state: Dictionary) -> bool:
	if not DEFAULTS.has(key) or not state.get("had_props") is bool: return false
	if state.has("prop") and not state.had_props: return false
	for field in ["prop", "meta"]:
		if state.has(field) and typeof(state[field]) != typeof(DEFAULTS[key]): return false
	return state.size() == 1 + int(state.has("prop")) + int(state.has("meta"))


static func _capture(node: Node, key: String) -> Dictionary:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed(): return {}
	var state := {"had_props": node.has_meta("roblox_properties")}
	if props.has(key): state["prop"] = props[key]
	if node.has_meta(key): state["meta"] = node.get_meta(key)
	return state if _valid(key, state) else {}


static func _write(node: Node, key: String, state: Dictionary) -> void:
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("prop"): props[key] = state.prop
	else: props.erase(key)
	if state.has("meta"): node.set_meta(key, state.meta)
	elif node.has_meta(key): node.remove_meta(key)
	if state.had_props or not props.is_empty(): node.set_meta("roblox_properties", props)
	elif node.has_meta("roblox_properties"): node.remove_meta("roblox_properties")


static func commit(value: Variant, host: Node, node: Node, key: String) -> void:
	if not _ours(host, node) or host._is_studio_property_editing_locked(): return
	if host.editor_selection.get_nodes() != [node] or not DEFAULTS.has(key) or typeof(value) != typeof(DEFAULTS[key]): return
	var prior := _capture(node, key)
	if prior.is_empty(): return
	var visible: Variant = prior.get("meta", "") if key == "ToolTip" else DEFAULTS[key]
	if prior.get("prop", visible) == value: return
	var edited := {"had_props": true, "prop": value, "meta": value}
	_write(node, key, edited)
	if host.studio_playtest_active: return
	var edit := {"tool_before": prior, "after": edited, "key": key,
			"target": weakref(node), "ref": host.data_model._ensure_node_ref(node),
			"kind": node.get_meta("roblox_class"), "model": weakref(host.data_model)}
	History.append(host, {"label": "Edit Tool." + key, "property_edit": [edit]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or not change.get("target") is WeakRef: return false
	if not is_instance_valid(host) or host._is_studio_editing_locked(false) or host.is_restoring_history: return false
	if not change.get("model") is WeakRef or change.model.get_ref() != host.data_model: return false
	if not change.get("ref") is String or change.ref.is_empty() or not change.get("key") is String: return false
	if not change.get("tool_before") is Dictionary or not change.get("after") is Dictionary: return false
	var target := change.target.get_ref() as Node
	if not is_instance_valid(target): target = Resolver._resolve_ref(host, change.ref)
	if not _ours(host, target) or target.get_meta("roblox_class", "") != change.get("kind"): return false
	if target.get_meta("roblox_ref", "") != change.ref: return false
	var key: String = change.key
	var prior: Dictionary = change.tool_before
	var edited: Dictionary = change.after
	if not _valid(key, prior) or not _valid(key, edited): return false
	if not edited.has("prop") or edited.prop != edited.get("meta"): return false
	var current := _capture(target, key)
	if current.is_empty(): return false
	if direction == "after" and not prior.had_props and not target.get_meta("roblox_properties", {}).is_empty():
		current.had_props = false
	if current != (edited if direction == "before" else prior): return false
	_write(target, key, prior if direction == "before" else edited)
	if host.editor_selection.get_nodes() == [target]:
		host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
