@tool
extends RefCounted
## An authored Script property, not a request to execute its source. The
## existing runtime owns all placement, replication and execution decisions.
## https://create.roblox.com/docs/reference/engine/enums/RunContext
## https://create.roblox.com/docs/scripting/locations
const Execution := preload("res://addons/roblox_runtime/roblox_script_execution.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const MODES := ["Legacy", "Server", "Client"]
# Display order is independent of serialized enum values. Plugin is read-only.
const CHOICES := [2, 0, 1]
const KEY := "RunContext"


static func build(panel: RefCounted, parent: VBoxContainer, item: Node) -> void:
	if item.get_meta("roblox_class", "") != "Script": return
	var value := _mode(_capture(item))
	if value < 0 or value >= MODES.size():
		# Do not silently replace imported Plugin or unknown values with Legacy.
		var locked := LineEdit.new()
		locked.name = "ScriptContextReadOnly"
		locked.editable = false
		locked.text = "Plugin" if value == 3 else "Unsupported"
		locked.tooltip_text = "Preserved as saved. This context is not supported in Bobux."
		panel._row(parent, KEY, locked)
		return
	var menu := OptionButton.new()
	menu.name = "ScriptRunContext"
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.tooltip_text = "Legacy uses the existing container rules. Client scripts must be visible to clients. Editing does not start a script."
	for id in CHOICES:
		menu.add_item(MODES[id], id)
		menu.set_item_metadata(menu.item_count - 1, id)
	menu.select(CHOICES.find(value))
	menu.disabled = not _owned(panel._studio, item)
	menu.item_selected.connect(_edit.bind(panel._studio, item, menu))
	panel._row(parent, KEY, menu)


static func _owned(host: Node, item: Node) -> bool:
	return is_instance_valid(host) and is_instance_valid(item) and item.is_inside_tree() \
		and not item.is_queued_for_deletion() and host.is_ancestor_of(item) and item.is_in_group("bobux_scripts") \
		and item.get_meta("roblox_class", "") == "Script" and item.get_meta("script_type", "Script") == "Script" \
		and not host.studio_playtest_active and not host.is_restoring_history and not host._is_studio_editing_locked(false) \
		and is_instance_valid(host.data_model)


static func _capture(item: Node) -> Dictionary:
	var props: Variant = item.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed() or props.is_read_only(): return {"invalid":true}
	var state := {}
	if props.has(KEY): state.property = props[KEY]
	if item.has_meta(KEY): state.metadata = item.get_meta(KEY)
	return state


static func _decode(raw: Variant) -> int:
	if raw is int or raw is float:
		if not is_finite(float(raw)) or raw < 0 or raw > 3 or raw != int(raw): return -1
	elif not raw is String or raw.length() > 32:
		return -1
	return Execution.run_context({KEY: raw})


static func _mode(state: Dictionary) -> int:
	if state.size() != int(state.has("property")) + int(state.has("metadata")): return -1
	var mode := _decode(state.get("property", 0))
	if state.has("metadata") and _decode(state.metadata) != mode: return -1
	return mode


static func _write(item: Node, state: Dictionary) -> void:
	var props: Dictionary = item.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("property"): props[KEY] = state.property
	else: props.erase(KEY)
	item.set_meta("roblox_properties", props)
	if state.has("metadata"): item.set_meta(KEY, state.metadata)
	elif item.has_meta(KEY): item.remove_meta(KEY)


static func _edit(index: int, host: Node, item: Node, menu: OptionButton) -> void:
	if not _owned(host, item) or not is_instance_valid(menu) or menu.disabled or not menu.is_inside_tree() \
			or not host.inspector_panel.is_ancestor_of(menu) or host.editor_selection.get_nodes() != [item]: return
	var before := _capture(item)
	var old := _mode(before)
	if old < 0 or old >= MODES.size(): return
	if index < 0 or index >= CHOICES.size() or index >= menu.item_count or index != menu.selected:
		menu.select(CHOICES.find(old))
		return
	var mode: int = CHOICES[index]
	if menu.is_item_disabled(index) or menu.get_item_id(index) != mode \
			or not is_same(menu.get_item_metadata(index), mode) or menu.get_item_text(index) != MODES[mode]:
		menu.select(CHOICES.find(old))
		return
	if mode == old: return
	var after := {"property": mode}
	var change := {"target": weakref(item), "ref": host.data_model._ensure_node_ref(item), "context_before":before, "after":after}
	_write(item, after)
	History.append(host, {"label": "Edit " + KEY, "property_edit": [change]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or change.size() != 4 or not change.get("target") is WeakRef: return false
	var item := change.target.get_ref() as Node
	if not _owned(host, item) or not change.get("ref") is String or change.ref.is_empty() or item.get_meta("roblox_ref", "") != change.ref: return false
	if not change.get("context_before") is Dictionary or not change.get("after") is Dictionary: return false
	var prior := _mode(change.context_before)
	var next := _mode(change.after)
	if prior < 0 or prior >= MODES.size() or next < 0 or next >= MODES.size() or next == prior: return false
	if change.after.size() != 1 or not change.after.get("property") is int: return false
	if _capture(item) != (change.after if direction == "before" else change.context_before): return false
	_write(item, change.context_before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
