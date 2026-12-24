@tool
extends RefCounted
## Chat alignment uses numeric Roblox enum IDs, not the visual menu index.
## Keep Left/Top implicit so that no default service row enters a save.
const Preview := preload("res://addons/roblox_studio/studio_chat_window_preview.gd")
const Resolver := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")


static func build(ui: RefCounted, section: VBoxContainer, node: Node) -> void:
	if section == null or section.get_meta("section_title","") != "Data": return
	var at := _readout(ui, section, "AbsolutePosition")
	var size_field := _readout(ui, section, "AbsoluteSize")
	_alignment_row(ui, section, node, "HorizontalAlignment", ["Left", "Center", "Right"])
	_alignment_row(ui, section, node, "VerticalAlignment", ["Top", "Center", "Bottom"])
	var host: Node = ui._studio
	var button := Button.new()
	button.name = "LayoutPreview"
	button.text = "Preview"
	button.toggle_mode = true
	button.tooltip_text = "Preview the chat panel and text over the viewport. No messages are sent. Select another object to close."
	button.disabled = host.studio_playtest_active or not is_instance_valid(host.viewport_frame_panel)
	button.toggled.connect(_toggle.bind(weakref(host),weakref(node),weakref(button),weakref(at),weakref(size_field)))
	ui._row(section,"Layout Preview",button)
	section.get_child(-1).name = "Chat_LayoutPreview"
	if button.disabled: return
	var existing: Node = host.viewport_frame_panel.get_node_or_null("StudioChatWindowPreview")
	if existing is Preview and existing.owns(node):
		existing.bind_inspector(button,at,size_field)


static func _readout(ui: RefCounted, section: VBoxContainer, key: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = key
	field.editable = false
	field.text = "0, 0"
	field.tooltip_text = "Pixels in Layout Preview. Remains zero when the preview is off."
	ui._row(section,key,field)
	section.get_child(-1).name = "Chat_" + key
	return field


static func _toggle(value: bool, host_ref: WeakRef, item_ref: WeakRef, button_ref: WeakRef, at_ref: WeakRef, size_ref: WeakRef) -> void:
	var host := host_ref.get_ref() as Node
	var node := item_ref.get_ref() as Node
	var button := button_ref.get_ref() as Button
	var at := at_ref.get_ref() as LineEdit
	var size_field := size_ref.get_ref() as LineEdit
	if not is_instance_valid(host) or not is_instance_valid(button) or not is_instance_valid(node): return
	if not is_instance_valid(at) or not is_instance_valid(size_field) or host.studio_playtest_active: return
	if not host.inspector_panel.is_ancestor_of(button) or button.disabled or button.button_pressed != value: return
	if host.editor_selection.get_nodes() != [node] or host.roblox_properties._target != node: return
	var frame := host.viewport_frame_panel as PanelContainer
	if not is_instance_valid(frame) or not frame.is_visible_in_tree():
		button.set_pressed_no_signal(false)
		return
	var active: Node = frame.get_node_or_null("StudioChatWindowPreview")
	if active is Preview:
		if not value:
			active.dismiss()
			return
		if active.owns(node):
			active.bind_inspector(button,at,size_field)
			return
		button.set_pressed_no_signal(false)
		return
	if not value or active != null: return
	var session := Preview.new()
	session.setup(host,node)
	frame.add_child(session)
	session.bind_inspector(button,at,size_field)


static func _alignment_row(ui: RefCounted, section: VBoxContainer, config: Node, key: String, labels: Array) -> void:
	var picker := OptionButton.new()
	picker.name = key
	picker.fit_to_longest_item = false
	picker.add_item(labels[0], 1)
	picker.add_item(labels[1], 0)
	picker.add_item(labels[2], 2)
	var prior := chat_axis_state(ui._studio, config, key)
	picker.disabled = prior.is_empty() or ui._studio.studio_playtest_active
	picker.select(picker.get_item_index(int(prior.get("prop", 1))))
	picker.item_selected.connect(_change_alignment.bind(weakref(ui._studio), weakref(config), weakref(picker), key))
	ui._row(section, key, picker)
	section.get_child(-1).name = "Chat_" + key


static func _change_alignment(index: int, owner_ref: WeakRef, config_ref: WeakRef, picker_ref: WeakRef, key: String) -> void:
	var host := owner_ref.get_ref() as Node
	var config := config_ref.get_ref() as Node
	var picker := picker_ref.get_ref() as OptionButton
	if not is_instance_valid(host) or not is_instance_valid(config) or not is_instance_valid(picker): return
	if picker.is_queued_for_deletion() or not picker.is_visible_in_tree() or picker.disabled or index < 0 or index >= picker.item_count: return
	if index != picker.selected or picker.item_count != 3 or picker.get_item_id(index) != [1,0,2][index] or picker.is_item_disabled(index): return
	if host.studio_playtest_active or host.editor_selection.get_nodes() != [config] or host.roblox_properties._target != config: return
	var row: Node = host.inspector_panel.find_child("Chat_" + key, true, false)
	if row == null or row.is_queued_for_deletion() or not row.is_ancestor_of(picker) or host.undo_history.is_empty(): return
	var prior := chat_axis_state(host,config,key)
	var value := picker.get_item_id(index)
	if prior.is_empty() or value == prior.get("prop",1): return
	var change := {"target":weakref(config), "ref":host.data_model._ensure_node_ref(config),
		"key":key, "chat_alignment_before":prior, "after":value}
	if apply(host,change,"after"):
		History.append(host, {"label":"Edit " + key, "property_edit":[change]})


static func chat_axis_state(host: Node, node: Node, key: String) -> Dictionary:
	if key not in ["HorizontalAlignment", "VerticalAlignment"] or not is_instance_valid(host.data_model): return {}
	if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node): return {}
	var service := node.get_parent()
	if not is_instance_valid(service) or service.get_parent() != host.data_model or service.is_queued_for_deletion(): return {}
	if service.get_meta("roblox_class", "") != "TextChatService" or not service.get_meta("is_roblox_service", false): return {}
	if node.get_meta("roblox_class", "") != "ChatWindowConfiguration": return {}
	for sibling_service in host.data_model.get_children():
		if sibling_service != service and not sibling_service.is_queued_for_deletion() and sibling_service.get_meta("roblox_class", "") == "TextChatService": return {}
	for sibling in service.get_children():
		if sibling != node and not sibling.is_queued_for_deletion() and sibling.get_meta("roblox_class", "") == "ChatWindowConfiguration": return {}
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_read_only() or props.is_typed(): return {}
	var prior := {"had_props":node.has_meta("roblox_properties")}
	if props.has(key): prior["prop"] = props[key]
	if node.has_meta(key): prior["meta"] = node.get_meta(key)
	return prior if _valid_chat_axis_state(prior) else {}


static func _valid_chat_axis_state(prior: Dictionary) -> bool:
	if not prior.get("had_props") is bool or (not prior.had_props and prior.has("prop")): return false
	if prior.size() != 1 + int(prior.has("meta")) + int(prior.has("prop")): return false
	for field in ["meta", "prop"]:
		if not prior.has(field): continue
		var value: Variant = prior[field]
		if not (value is int or value is float) or not (value == 0 or value == 1 or value == 2): return false
	if prior.has("prop") and prior.has("meta") and int(prior.prop) != int(prior.meta): return false
	return true


static func apply(host: Node, change: Dictionary, state: String) -> bool:
	if host._is_studio_property_editing_locked() or host.is_restoring_history or host.studio_playtest_active: return false
	if change.size() != 5 or state not in ["before", "after"] or not change.get("target") is WeakRef or not change.get("ref") is String: return false
	if not change.get("chat_alignment_before") is Dictionary or not change.get("key") is String: return false
	if not change.get("after") is int or change.after not in [0, 1, 2]: return false
	var node := change.target.get_ref() as Node
	var key: String = change.key
	var prior: Dictionary = change.chat_alignment_before
	if not _valid_chat_axis_state(prior) or prior.get("prop", 1) == change.after: return false
	var current := chat_axis_state(host, node, key)
	if current.is_empty() or change.ref.is_empty() or Resolver._resolve_ref(host, change.ref) != node: return false
	var edited := {"had_props":true, "prop":change.after, "meta":change.after}
	if state == "after" and not prior.had_props and not node.get_meta("roblox_properties", {}).is_empty():
		current.had_props = false
	if current != (edited if state == "before" else prior): return false
	var next := prior if state == "before" else edited
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if next.has("prop"): props[key] = next.prop
	else: props.erase(key)
	if next.has("meta"): node.set_meta(key, next.meta)
	elif node.has_meta(key): node.remove_meta(key)
	if next.had_props or not props.is_empty(): node.set_meta("roblox_properties", props)
	else: node.remove_meta("roblox_properties")
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true


