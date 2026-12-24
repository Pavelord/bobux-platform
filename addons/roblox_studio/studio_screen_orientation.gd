@tool
extends RefCounted
## ScreenOrientation is authored on StarterGui. The explicit phone preview
## is local to the inspector and never changes the desktop or OS orientation.
## https://create.roblox.com/docs/reference/engine/enums/ScreenOrientation
const Phone := preload("res://addons/roblox_studio/studio_device_preview.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const KEY := "ScreenOrientation"
const LABELS := ["LandscapeLeft","LandscapeRight","LandscapeSensor","Portrait","Sensor"]
const OPTIONS := [0,1,2,3,4]


static func build(ui: RefCounted, section: VBoxContainer, starter: Node) -> void:
	var host: Node = ui._studio
	var value := _mode(_capture(starter))
	var picker := OptionButton.new()
	picker.name = "StarterOrientation"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	for id in OPTIONS:
		picker.add_item(LABELS[id],id)
	if value < 0:
		picker.add_item("Unsupported",5)
		picker.select(OPTIONS.size())
		picker.tooltip_text = "Original value preserved. This orientation cannot be previewed."
	else:
		picker.select(picker.get_item_index(value))
		picker.tooltip_text = "Initial screen orientation for this place. The phone preview uses a fixed 800 × 360 display."
	picker.disabled = value < 0 or not _owned(host,starter)
	picker.item_selected.connect(_edit.bind(weakref(host),weakref(starter),weakref(picker)))
	ui._row(section,KEY,picker)
	var button := Button.new()
	button.name = "StarterPhonePreview"
	button.text = "Preview"
	button.tooltip_text = "Fit authored ScreenGuis to a phone canvas. Sensor allows rotation. No game session or device connection."
	button.toggle_mode = true
	button.disabled = value < 0 or host.studio_playtest_active or not is_instance_valid(host.viewport_frame_panel)
	button.toggled.connect(_toggle.bind(weakref(host),weakref(starter),weakref(button)))
	ui._row(section,"Phone Preview",button)
	if not is_instance_valid(host.viewport_frame_panel): return
	var live: Node = host.viewport_frame_panel.get_node_or_null("StudioPhonePreview")
	if live is Phone and live.owns(starter):
		if button.disabled: live.dismiss()
		else: live.bind_inspector(button,value)


static func _owned(host: Node, starter: Node) -> bool:
	return is_instance_valid(host) and is_instance_valid(starter) and starter.is_inside_tree() \
		and not starter.is_queued_for_deletion() and host.is_ancestor_of(starter) \
		and is_instance_valid(host.data_model) and host.data_model.get_service("StarterGui") == starter \
		and starter.get_parent() == host.data_model and starter.get_meta("roblox_class","") == "StarterGui" \
		and is_same(starter.get_meta("is_roblox_service",false),true) and not host.studio_playtest_active \
		and not host.is_restoring_history and not host._is_studio_editing_locked(false)


static func _active(host: Node, starter: Node, control: Control) -> bool:
	return _owned(host,starter) and is_instance_valid(control) and control.is_visible_in_tree() \
		and not control.is_queued_for_deletion() and host.inspector_panel.is_ancestor_of(control) \
		and host.inspector_panel.find_child(str(control.name),true,false) == control \
		and host.editor_selection.get_nodes() == [starter] and host.roblox_properties._target == starter


static func _toggle(enabled: bool, owner_ref: WeakRef, target_ref: WeakRef, button_ref: WeakRef) -> void:
	var host := owner_ref.get_ref() as Node
	var starter := target_ref.get_ref() as Node
	var button := button_ref.get_ref() as Button
	if not _active(host,starter,button) or button.disabled or button.button_pressed != enabled: return
	var value := _mode(_capture(starter))
	var frame := host.viewport_frame_panel as PanelContainer
	if value < 0 or not is_instance_valid(frame) or not frame.is_visible_in_tree():
		button.set_pressed_no_signal(false)
		return
	var existing: Node = frame.get_node_or_null("StudioPhonePreview")
	if existing != null:
		if existing is Phone and existing.owns(starter) and not enabled: existing.dismiss()
		else: button.set_pressed_no_signal(false)
		return
	if not enabled: return
	var preview := Phone.new()
	preview.setup(host,starter)
	frame.add_child(preview)
	preview.bind_inspector(button,value)


static func _capture(starter: Node) -> Dictionary:
	var props: Variant = starter.get_meta("roblox_properties",{})
	if not props is Dictionary or props.is_read_only() or props.is_typed(): return {"unsupported":true}
	var state := {}
	if props.has(KEY): state.property = props[KEY]
	if starter.has_meta(KEY): state.metadata = starter.get_meta(KEY)
	return state


static func _decode(raw: Variant) -> int:
	if raw is float or raw is int:
		if is_finite(float(raw)) and raw >= 0 and raw <= 4 and raw == int(raw): return int(raw)
	if raw is String and raw.length() <= 48:
		return LABELS.find(raw.trim_prefix("Enum.ScreenOrientation."))
	return -1


static func _mode(state: Dictionary) -> int:
	if state.size() != int(state.has("property")) + int(state.has("metadata")): return -1
	var id := _decode(state.get("property",2))
	if state.has("metadata") and _decode(state.metadata) != id: return -1
	return id


static func _write(starter: Node, state: Dictionary) -> void:
	var props: Dictionary = starter.get_meta("roblox_properties",{}).duplicate(false)
	if state.has("property"): props[KEY] = state.property
	else: props.erase(KEY)
	starter.set_meta("roblox_properties",props)
	if state.has("metadata"): starter.set_meta(KEY,state.metadata)
	elif starter.has_meta(KEY): starter.remove_meta(KEY)


static func _edit(index: int, owner_ref: WeakRef, target_ref: WeakRef, picker_ref: WeakRef) -> void:
	var host := owner_ref.get_ref() as Node
	var starter := target_ref.get_ref() as Node
	var picker := picker_ref.get_ref() as OptionButton
	if not _active(host,starter,picker) or picker.disabled or picker.item_count != OPTIONS.size(): return
	if index < 0 or index >= OPTIONS.size() or picker.selected != index or picker.is_item_disabled(index): return
	if picker.get_item_id(index) != OPTIONS[index] or host.undo_history.is_empty(): return
	var previous := _capture(starter)
	if _mode(previous) < 0 or _mode(previous) == OPTIONS[index]: return
	var change := {"target":weakref(starter), "ref":host.data_model._ensure_node_ref(starter),
		"orientation_before":previous, "after":{"property":OPTIONS[index]}}
	if apply(host,change,"after"):
		History.append(host,{"label":"Edit " + KEY,"property_edit":[change]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before","after"] or change.size() != 4 or not change.get("target") is WeakRef: return false
	var starter := change.target.get_ref() as Node
	if not _owned(host,starter) or not change.get("ref") is String or change.ref.is_empty() or starter.get_meta("roblox_ref","") != change.ref: return false
	if not change.get("orientation_before") is Dictionary or not change.get("after") is Dictionary: return false
	var before: Dictionary = change.orientation_before
	var after: Dictionary = change.after
	if after.size() != 1 or not after.get("property") is int or _mode(before) < 0 or _mode(after) < 0 or _mode(after) == _mode(before): return false
	if _capture(starter) != (after if direction == "before" else before): return false
	_write(starter,before if direction == "before" else after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
