@tool
extends RefCounted
## One reversible player-service setting. No avatar geometry snapshot, no
## global player preference and no changes to connected players.
const Timing := preload("res://addons/roblox_runtime/roblox_preview_respawn.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const KEY := Timing.KEY


static func build(panel: RefCounted, parent: VBoxContainer, people: Node) -> void:
	var field := SpinBox.new()
	field.name = "PlayersRespawnTime"
	field.tooltip_text = "Seconds after death in local Studio Test with automatic character loading. Unset places retain their original Bobux delay. Online matches are unchanged."
	field.min_value = 0.0
	field.max_value = Timing.MAX_SECONDS
	field.step = 0.01
	field.set_value_no_signal(Timing.authored(people))
	field.value_changed.connect(_edit.bind(panel._studio, people, field))
	panel._row(panel._add_section(parent, "Behavior"), KEY, field)


static func _owns(host: Node, people: Node) -> bool:
	return is_instance_valid(host) and is_instance_valid(people) and people.is_inside_tree() \
		and not people.is_queued_for_deletion() and host.is_ancestor_of(people) \
		and is_instance_valid(host.data_model) and host.data_model.get_service("Players") == people \
		and people.get_parent() == host.data_model and people.get_meta("roblox_class", "") == "Players" \
		and is_same(people.get_meta("is_roblox_service", false), true) and not host.is_restoring_history \
		and not host._is_studio_editing_locked(false)


static func _capture(people: Node) -> Dictionary:
	var props: Variant = people.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed(): return {"invalid": true}
	var result := {}
	if props.has(KEY): result["property"] = props[KEY]
	if people.has_meta(KEY): result["metadata"] = people.get_meta(KEY)
	return result


static func _valid(state: Dictionary) -> bool:
	for key in state:
		if key not in ["property", "metadata"] or not Timing.valid(state[key]): return false
	return true


static func _write(people: Node, state: Dictionary) -> void:
	var props: Dictionary = people.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("property"): props[KEY] = state.property
	else: props.erase(KEY)
	# Keep an empty bag after Undo: prior saved manifest data is not authoritative.
	people.set_meta("roblox_properties", props)
	if state.has("metadata"): people.set_meta(KEY, state.metadata)
	elif people.has_meta(KEY): people.remove_meta(KEY)


static func _edit(value: float, host: Node, people: Node, field: SpinBox) -> void:
	if not _owns(host, people) or not is_instance_valid(field) or not field.is_inside_tree() \
			or not host.inspector_panel.is_ancestor_of(field) or host.editor_selection.get_nodes() != [people]: return
	var before := _capture(people)
	if not _valid(before) or not Timing.valid(value):
		field.set_value_no_signal(Timing.authored(people))
		return
	if is_equal_approx(value, Timing.authored(people)): return
	var after := {"property": value}
	var change := {"target": weakref(people), "ref": host.data_model._ensure_node_ref(people), "respawn_before": before, "after": after}
	_write(people, after)
	History.append(host, {"label": "Edit " + KEY, "property_edit": [change]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or change.size() != 4 or not change.get("target") is WeakRef: return false
	var people := change.target.get_ref() as Node
	if not _owns(host, people) or not change.get("ref") is String or change.ref.is_empty() or people.get_meta("roblox_ref", "") != change.ref: return false
	if not change.get("respawn_before") is Dictionary or not change.get("after") is Dictionary: return false
	if not _valid(change.respawn_before) or not _valid(change.after) or change.after.size() != 1 or not change.after.has("property"): return false
	if _capture(people) != (change.after if direction == "before" else change.respawn_before): return false
	_write(people, change.respawn_before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
