@tool
extends RefCounted
## One edit-time checkbox. No geometry snapshots, script callbacks or Play.
## Preserve missing and legacy aliases independently; runtime reads disabled
## first. A source edit or changes elsewhere must not disappear on Undo.
const Execution := preload("res://addons/roblox_runtime/roblox_script_execution.gd")
const Context := preload("res://addons/roblox_studio/studio_script_context.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const META := ["disabled", "enabled", "Disabled", "Enabled"]
const FIELDS := ["Disabled", "Enabled"]


static func build(panel: RefCounted, parent: VBoxContainer, item: Node, callback: Callable) -> void:
	if item.get_meta("roblox_class", "") not in ["Script", "LocalScript"]: return
	var editable := _owned(panel._studio,item) and _valid(_capture(item))
	panel._bool_row(parent, "Enabled", Execution.enabled(item), callback if editable else Callable())


static func _owned(host: Node, item: Node) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(item) or not item.is_inside_tree() \
			or item.is_queued_for_deletion() or not host.is_ancestor_of(item) or not item.is_in_group("bobux_scripts") \
			or host.studio_playtest_active or host.is_restoring_history or host._is_studio_editing_locked(false) \
			or not is_instance_valid(host.data_model): return false
	var kind: String = item.get_meta("roblox_class", "")
	if kind not in ["Script", "LocalScript"] or item.get_meta("script_type", kind) != kind: return false
	var props: Variant = item.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed() or props.is_read_only(): return false
	if kind == "Script" and Context._mode(Context._capture(item)) not in [0,1,2]: return false
	return true


static func _capture(item: Node) -> Dictionary:
	var props: Dictionary = item.get_meta("roblox_properties", {})
	var state := {"meta":{}, "fields":{}}
	for name in META:
		if item.has_meta(name): state.meta[name] = item.get_meta(name)
	for name in FIELDS:
		if props.has(name): state.fields[name] = props[name]
	return state


static func _valid(state: Dictionary) -> bool:
	if state.size() != 2 or not state.get("meta") is Dictionary or not state.get("fields") is Dictionary: return false
	for name in state.meta:
		if name not in META or not state.meta[name] is bool: return false
	for name in state.fields:
		if name not in FIELDS or not state.fields[name] is bool: return false
	return true


static func _toggled(prior: Dictionary, value: bool) -> Dictionary:
	var state := prior.duplicate(true)
	state.meta.disabled = not value
	state.meta.enabled = value
	for key in FIELDS:
		var authored := value if key == "Enabled" else not value
		if state.fields.has(key): state.fields[key] = authored
		if state.meta.has(key): state.meta[key] = authored
	return state


static func _write(host: Node, item: Node, state: Dictionary) -> void:
	for name in META:
		if state.meta.has(name): item.set_meta(name, state.meta[name])
		elif item.has_meta(name): item.remove_meta(name)
	if not state.fields.is_empty():
		var props: Dictionary = item.get_meta("roblox_properties", {}).duplicate(false)
		for key in state.fields: props[key] = state.fields[key]
		item.set_meta("roblox_properties", props)
	if host.open_scripts.has(item.get_instance_id()): host._sync_script_document_name(item)
	# Filter matches may change, but a normal tree needs only its one row.
	if is_instance_valid(host.roblox_explorer) and not host.roblox_explorer.refresh_script_row(item):
		host._refresh_explorer()


static func edit(host: Node, item: Node, value: bool) -> void:
	if not _owned(host, item) or host.editor_selection.get_nodes() != [item] or Execution.enabled(item) == value: return
	var before := _capture(item)
	if not _valid(before): return
	var after := _toggled(before, value)
	var change := {"target":weakref(item), "ref":host.data_model._ensure_node_ref(item), "script_enabled_before":before, "after":after}
	_write(host, item, after)
	History.append(host, {"label":"Edit Script Enabled", "property_edit":[change]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before","after"] or change.size() != 4 or not change.get("target") is WeakRef: return false
	var item := change.target.get_ref() as Node
	if not _owned(host,item) or not change.get("ref") is String or change.ref.is_empty() or item.get_meta("roblox_ref","") != change.ref: return false
	if not change.get("script_enabled_before") is Dictionary or not change.get("after") is Dictionary: return false
	var before: Dictionary = change.script_enabled_before
	if not _valid(before) or not _valid(change.after) or not change.after.meta.has("enabled"): return false
	if change.after != _toggled(before,change.after.meta.enabled): return false
	if _capture(item) != (change.after if direction == "before" else before): return false
	_write(host, item, before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
