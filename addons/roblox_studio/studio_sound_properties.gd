@tool
extends RefCounted
## Native workflow: insert SoundGroup in SoundService; choose it on the Sound,
## not by moving the Sound off its emitter. Use local references, never names.
const Mix := preload("res://addons/roblox_runtime/roblox_sound_groups.gd")
const Sounds := preload("res://addons/roblox_runtime/roblox_sound_runtime.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")


static func build(panel: RefCounted, container: VBoxContainer, node: Node) -> void:
	if node.get_meta("roblox_class", "") == "SoundGroup":
		panel._build_common_data(container, node)
		_number(panel, panel._add_section(container, "State"), node, "Volume")
		return
	var emitter: VBoxContainer = panel._add_section(container, "Emitter")
	_number(panel, emitter, node, "RollOffMaxDistance")
	_number(panel, emitter, node, "RollOffMinDistance")
	var playback: VBoxContainer = panel._add_section(container, "Playback")
	_number(panel, playback, node, "Volume")
	var props: Dictionary = node.get_meta("roblox_properties", {})
	preload("res://addons/roblox_studio/studio_sound_speed.gd").build(panel, playback, node)
	panel._bool_row(playback, "Looped", bool(props.get("Looped", false)), panel._on_sound_looped_changed.bind(node))
	panel._bool_row(playback, "Playing", bool(props.get("Playing", false)), panel._on_sound_playing_changed.bind(node))
	_picker(panel, panel._add_section(container, "Routing"), node)


static func _number(panel: RefCounted, parent: VBoxContainer, node: Node, key: String) -> void:
	var control := SpinBox.new()
	control.name = "Audio" + key
	control.step = 0.01
	control.min_value = 0.0
	control.max_value = 10.0 if key == "Volume" else 1000000.0
	control.set_value_no_signal(Mix.number(node, key))
	control.value_changed.connect(_change_number.bind(panel._studio, node, control, key))
	panel._row(parent, key, control)


static func _picker(panel: RefCounted, parent: VBoxContainer, sound: Node) -> void:
	var control := OptionButton.new()
	control.name = "SoundGroupRouting"
	control.fit_to_longest_item = false
	control.clip_text = true
	control.add_item("None")
	control.set_item_metadata(0, 0)
	var catalog := Mix.catalog(panel._studio.data_model)
	var current := Mix.route(sound, catalog)
	var count := {}
	for item in catalog.groups:
		var path := Names.full_name(item).trim_prefix("SoundService.")
		count[path] = int(count.get(path, 0)) + 1
	var sequence := {}
	for item in catalog.groups:
		var path := Names.full_name(item).trim_prefix("SoundService.")
		sequence[path] = int(sequence.get(path, 0)) + 1
		var label := path if count[path] == 1 else "%s (%d)" % [path, sequence[path]]
		control.add_item(label)
		var index := control.item_count - 1
		control.set_item_metadata(index, item.get_instance_id())
		control.set_item_tooltip(index, Names.full_name(item))
		var id := str(item.get_meta("roblox_ref", "")).strip_edges()
		if not id.is_empty() and catalog.refs.get(id) != item:
			control.set_item_disabled(index, true)
		if item == current: control.select(index)
	if current == null and not Mix.ref_string(Mix.raw(sound, "SoundGroup")).is_empty():
		control.add_item("Missing group")
		control.set_item_disabled(control.item_count - 1, true)
		control.select(control.item_count - 1)
	control.item_selected.connect(_change_route.bind(panel._studio, sound, control))
	panel._row(parent, "SoundGroup", control)


static func _ready_for(host: Node, node: Node, control: Control) -> bool:
	return is_instance_valid(host) and is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion() \
		and not host._is_studio_property_editing_locked() and host.inspector_panel.is_ancestor_of(control) \
		and host.editor_selection.get_nodes() == [node] and Mix.model_of(node) == host.data_model


static func _capture(node: Node, key: String) -> Dictionary:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed(): return {}
	var state := {"had": node.has_meta("roblox_properties")}
	if props.has(key): state["prop"] = props[key]
	if node.has_meta(key): state["meta"] = node.get_meta(key)
	return state


static func _record(host: Node, node: Node, key: String, before: Dictionary) -> void:
	var after := _capture(node, key)
	if before == after: return
	Sounds.refresh_levels(node)
	var edit := {"target": weakref(node), "ref": host.data_model._ensure_node_ref(node),
		"kind": node.get_meta("roblox_class"), "key": key, "sound_before": before, "after": after}
	History.append(host, {"label": "Edit " + key, "property_edit": [edit]})


static func _change_number(value: float, host: Node, node: Node, control: SpinBox, key: String) -> void:
	if not _ready_for(host, node, control): return
	var old := Mix.number(node, key)
	if not is_finite(value) or value < 0.0 or (key == "Volume" and value > 10.0) \
			or (key == "RollOffMinDistance" and value > Mix.number(node, "RollOffMaxDistance")) \
			or (key == "RollOffMaxDistance" and value < Mix.number(node, "RollOffMinDistance")):
		control.set_value_no_signal(old)
		return
	if is_equal_approx(old, value): return
	var before := _capture(node, key)
	if before.is_empty() or not Mix.set_value(node, key, value):
		control.set_value_no_signal(old)
		return
	_record(host, node, key, before)


static func _change_route(index: int, host: Node, sound: Node, control: OptionButton) -> void:
	if not _ready_for(host, sound, control) or index < 0 or index >= control.item_count or control.is_item_disabled(index): return
	var item: Node
	if index != 0:
		var id: Variant = control.get_item_metadata(index)
		if id is int and is_instance_id_valid(id): item = instance_from_id(id) as Node
		if not is_instance_valid(item):
			host._on_properties_filter_changed(host.properties_filter_edit.text)
			return
	var before := _capture(sound, "SoundGroup")
	if not before.is_empty() and Mix.assign(sound, item):
		_record(host, sound, "SoundGroup", before)
	else:
		host._on_properties_filter_changed(host.properties_filter_edit.text)


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or host._is_studio_editing_locked(false) or host.is_restoring_history: return false
	if not change.get("target") is WeakRef or not change.get("ref") is String or change.ref.is_empty(): return false
	if not change.get("sound_before") is Dictionary or not change.get("after") is Dictionary: return false
	var key: String = change.get("key", "")
	if key == "PlaybackSpeed": return preload("res://addons/roblox_studio/studio_sound_speed.gd").apply(host, change, direction)
	if key not in ["Volume", "RollOffMinDistance", "RollOffMaxDistance", "SoundGroup"]: return false
	if change.get("kind") not in ["Sound", "SoundGroup"] or (change.kind == "SoundGroup" and key != "Volume"): return false
	var target: Node = change.target.get_ref()
	if not is_instance_valid(target) or not host.is_ancestor_of(target): target = Resolver._resolve_ref(host, change.ref)
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.get_meta("roblox_class", "") != change.kind: return false
	if target.get_meta("roblox_ref", "") != change.ref or Mix.model_of(target) != host.data_model: return false
	var current := _capture(target, key)
	var before: Dictionary = change.sound_before
	var after: Dictionary = change.after
	if current.is_empty() or current != (after if direction == "before" else before): return false
	var state := before if direction == "before" else after
	if not state.get("had") is bool or (not state.had and state.has("prop")): return false
	var props: Dictionary = target.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("prop"): props[key] = state.prop
	else: props.erase(key)
	if state.has("meta"): target.set_meta(key, state.meta)
	elif target.has_meta(key): target.remove_meta(key)
	if state.had or not props.is_empty(): target.set_meta("roblox_properties", props)
	elif target.has_meta("roblox_properties"): target.remove_meta("roblox_properties")
	Sounds.refresh_levels(target)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
