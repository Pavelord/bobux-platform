extends RefCounted
## Editor-only chat configuration. No network I/O, message delivery or local
## substitution for a platform's authentication/filtering are performed here.
const Properties := preload("res://addons/roblox_studio/studio_property_commands.gd")
const AUTO := "_studio_inherited_chat_config"
const CONFIGS := ["ChatWindowConfiguration", "ChatInputBarConfiguration", "ChannelTabsConfiguration", "BubbleChatConfiguration"]
const DEFAULTS := {
	"TextChatService": {"CreateDefaultCommands": true, "CreateDefaultTextChannels": true},
	"Chat": {"BubbleChatEnabled": false, "LoadDefaultChat": true},
	"TextChatCommand": {"Enabled": true, "AutocompleteVisible": true, "PrimaryAlias": "", "SecondaryAlias": ""},
	"ChatWindowConfiguration": {
		"Enabled": true, "HeightScale": 1.0, "WidthScale": 1.0, "TextSize": 14,
		"BackgroundColor3": [0.098, 0.106, 0.114], "BackgroundTransparency": 0.3,
		"TextColor3": [1.0, 1.0, 1.0], "TextStrokeTransparency": 0.5
	},
	"ChatInputBarConfiguration": {
		"Enabled": true, "AutocompleteEnabled": true, "TextSize": 18,
		"BackgroundColor3": [0.098, 0.106, 0.114], "BackgroundTransparency": 0.2,
		"PlaceholderColor3": [0.698, 0.698, 0.698], "TextColor3": [1.0, 1.0, 1.0], "TextStrokeTransparency": 0.5
	},
	"ChannelTabsConfiguration": {
		"Enabled": false, "TextSize": 18, "BackgroundColor3": [0.098, 0.106, 0.114],
		"BackgroundTransparency": 0.0, "TextColor3": [0.686, 0.686, 0.686], "TextStrokeTransparency": 1.0
	},
	"BubbleChatConfiguration": {
		"Enabled": true, "BubbleDuration": 15.0, "BubblesSpacing": 6, "MaxBubbles": 3,
		"MaxDistance": 100.0, "MinimizeDistance": 40.0, "TailVisible": true,
		"TextSize": 20, "VerticalStudsOffset": 0.0, "BackgroundColor3": [0.98, 0.98, 0.98],
		"BackgroundTransparency": 0.1, "TextColor3": [0.2235, 0.2314, 0.2392]
	}
}

static func ensure_configurations(model: Node) -> void:
	var service: Node = model.get_service("TextChatService")
	if not is_instance_valid(service): return
	# The old Chat service is addressable, but hidden unless Show Services...
	# explicitly enables it. Never add channel/command run-time folders in Edit.
	if not model.has_service("Chat"):
		model.ensure_service("Chat").set_meta(AUTO, true)
	var actual := {}
	var inherited := {}
	for child in service.get_children():
		if child.is_queued_for_deletion(): continue
		var kind := str(child.get_meta("roblox_class", ""))
		if kind not in CONFIGS: continue
		if untouched(child): inherited[kind] = child
		else: actual[kind] = child
	for kind in CONFIGS:
		if actual.has(kind):
			# Imported records win over unmodified edit defaults.
			if inherited.has(kind):
				service.remove_child(inherited[kind])
				inherited[kind].queue_free()
			continue
		if inherited.has(kind): continue
		var config := Node.new()
		config.name = kind
		config.set_meta("roblox_class", kind)
		config.set_meta(AUTO, true)
		config.set_meta("roblox_properties", DEFAULTS[kind].duplicate(true))
		service.add_child(config, true)

static func untouched(node: Node) -> bool:
	if not node.has_meta(AUTO) or node.get_child_count() != 0: return false
	var kind := str(node.get_meta("roblox_class", ""))
	if kind == "Chat": return node.get_meta("roblox_properties", {}).is_empty()
	return kind in CONFIGS and str(node.name) == kind and str(node.get_meta("Name", kind)) == kind \
		and node.get_meta("roblox_properties", {}) == DEFAULTS[kind]

static func build(ui: RefCounted, container: VBoxContainer, node: Node, kind: String) -> void:
	ui._build_common_data(container, node, kind in ["TextChatService", "Chat"])
	if kind == "ChatWindowConfiguration":
		preload("res://addons/roblox_studio/studio_chat_alignment.gd").build(ui, container.get_child(-1) as VBoxContainer, node)
	if kind == "TextChannel": return
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var section: VBoxContainer = ui._add_section(container, "Chat (legacy)" if kind == "Chat" else "Behavior")
	var appearance: VBoxContainer
	for key in DEFAULTS[kind]:
		var fallback: Variant = DEFAULTS[kind][key]
		var value: Variant = props.get(key, fallback)
		if typeof(value) != typeof(fallback) and not ((value is int or value is float) and (fallback is int or fallback is float)):
			value = fallback
		var row := section
		if key.contains("Color3") or key.ends_with("Transparency") or key == "TextSize":
			if appearance == null: appearance = ui._add_section(container, "Appearance")
			row = appearance
		var callback := _set_property.bind(ui._studio, node, key, fallback)
		if fallback is bool:
			ui._bool_row(row, key, value, callback)
		elif fallback is String:
			ui._string_row(row, key, value, callback)
		elif fallback is Array:
			# _set_property owns the reversible delta. Do not wrap it in a
			# second ColorValueHistory transaction with restoring=true.
			ui._row(row, key, ui.make_color_value_button(node, ui._property_color(value), callback))
		elif key.ends_with("Transparency"):
			ui._spinbox_row(row, key, value, 0.01, 0.0, 1.0, callback)
		elif key.ends_with("Scale"):
			ui._spinbox_row(row, key, value, 0.05, 0.5, 2.0, callback)
		else:
			var minimum := -10000.0 if key == "VerticalStudsOffset" else (1.0 if key in ["TextSize", "MaxBubbles"] else 0.0)
			ui._spinbox_row(row, key, value, 1.0 if fallback is int else 0.1, minimum, 10000.0, callback)
		row.get_child(-1).name = "Chat_" + key
	if kind == "ChatInputBarConfiguration":
		_target_row(ui, section, node, props.get("TargetTextChannel", -1))

static func _target_row(ui: RefCounted, section: VBoxContainer, config: Node, current: Variant) -> void:
	# A name is not an identity: two channels can have the same display name.
	var service: Node = ui._studio.data_model.get_service("TextChatService")
	if not is_instance_valid(service): return
	var select := OptionButton.new()
	select.name = "TargetTextChannel"
	select.fit_to_longest_item = false
	select.add_item("None")
	var count_by_name := {}
	var current_ref := str(current)
	var pending: Array[Node] = [service]
	while not pending.is_empty():
		var parent: Node = pending.pop_back()
		for node in parent.get_children():
			if node.is_queued_for_deletion(): continue
			var kind := str(node.get_meta("roblox_class", ""))
			if kind == "Folder": pending.append(node)
			if kind != "TextChannel": continue
			var title := str(node.get_meta("Name", node.name))
			var count := int(count_by_name.get(title, 0)) + 1
			count_by_name[title] = count
			select.add_item(title if count == 1 else "%s (%d)" % [title, count])
			var index := select.item_count - 1
			select.set_item_metadata(index, weakref(node))
			if not current_ref.is_empty() and str(node.get_meta("roblox_ref", "")) == current_ref:
				select.select(index)
	if select.selected == 0 and current_ref not in ["", "-1", "-1.0", "null", "<null>"]:
		select.add_item("Missing channel")
		select.select(select.item_count - 1)
		select.set_item_disabled(select.selected, true)
	select.item_selected.connect(func(index: int):
		var next: Variant = -1
		if index != 0:
			var ref: WeakRef = select.get_item_metadata(index)
			if ref == null: return
			var channel: Node = ref.get_ref()
			if not is_instance_valid(channel) or not is_instance_valid(service) or not service.is_ancestor_of(channel): return
			next = ui._studio.data_model._ensure_node_ref(channel)
		_set_property(next, ui._studio, config, "TargetTextChannel", -1))
	ui._row(section, "TargetTextChannel", select)
	section.get_child(-1).name = "Chat_TargetTextChannel"

static func _set_property(value: Variant, studio: Node, node: Node, key: String, fallback: Variant) -> void:
	if not is_instance_valid(studio) or not is_instance_valid(node) or node.is_queued_for_deletion(): return
	if studio._is_studio_property_editing_locked() or studio.is_restoring_history or not studio.is_ancestor_of(node): return
	if value is Color: value = [value.r, value.g, value.b]
	elif fallback is int and key != "TargetTextChannel": value = int(value)
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var before: Variant = props.get(key, fallback)
	if typeof(before) == typeof(value) and before == value: return
	var changes: Array[Dictionary] = [{
		"target": weakref(node), "ref": studio.data_model._ensure_node_ref(node),
		"key": key, "before": before, "after": value
	}]
	if not Properties.apply(studio, changes, "after") or studio.studio_playtest_active: return
	if studio.undo_history.is_empty(): return
	# A checkbox must not duplicate every Part in a large imported map.
	preload("res://addons/roblox_studio/studio_gui_history.gd").append(studio, {
		"label": "Edit " + key, "property_edit": changes
	})
