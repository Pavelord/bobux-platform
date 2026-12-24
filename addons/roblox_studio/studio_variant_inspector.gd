@tool
extends RefCounted
## The existing Part field remains editable. The adjacent drop-down includes
## only definitions with the same base, scoped to this document.
const Render := preload("res://addons/roblox_studio/studio_material_variants.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")


static func _options(name_: String, entries: Dictionary, selected: String) -> OptionButton:
	var menu := OptionButton.new()
	menu.name = name_
	menu.fit_to_longest_item = false
	menu.clip_text = true
	for value in entries:
		var index := menu.item_count
		menu.add_item(str(entries[value]))
		menu.set_item_metadata(index, value)
		if value == selected: menu.select(index)
	if not entries.has(selected):
		menu.add_item("Unresolved")
		menu.select(menu.item_count - 1)
		menu.set_item_disabled(menu.selected, true)
	return menu


static func build(panel: RefCounted, parent: VBoxContainer, node: Node) -> void:
	var host: Node = panel._studio
	var section: VBoxContainer = panel._add_section(parent, "Appearance")
	var bases := {}
	for label in panel.MATERIAL_OPTIONS:
		if Render.Materials.NAMED_MATERIAL_ENUMS.has(label) and label != "Water": bases[label] = label
	var base := _options("VariantBaseMaterial", bases, Render.base_name(Render.get_value(node, Render.BASE)))
	base.tooltip_text = "Only Parts with this material can use the variant."
	base.item_selected.connect(_selected.bind(host, node, Render.BASE, base))
	panel._row(section, Render.BASE, base)
	var pattern := _options("VariantPattern", Render.PATTERNS, str(Render.get_value(node, Render.PATTERN)))
	pattern.tooltip_text = "Local Bobux procedural texture. No external asset or upload."
	pattern.item_selected.connect(_selected.bind(host, node, Render.PATTERN, pattern))
	panel._row(section, "Local Pattern", pattern)
	var field := SpinBox.new()
	field.name = "VariantStudsPerTile"
	field.min_value = 0.1
	field.max_value = 1024.0
	field.step = 0.01
	field.set_value_no_signal(float(Render.get_value(node, Render.TILE)) if Render.valid_tile(Render.get_value(node, Render.TILE)) else 10.0)
	field.tooltip_text = "Width of one repeat, in studs. Larger values repeat less often."
	field.value_changed.connect(_commit.bind(host, node, Render.TILE, field))
	panel._row(section, Render.TILE, field)
	var active := _target(host, node, Render.BASE)
	base.disabled = not active
	pattern.disabled = not active
	field.editable = active
	if not active: base.tooltip_text = "Place this variant under MaterialService to edit it."


static func build_part(panel: RefCounted, parent: VBoxContainer, part: MeshInstance3D) -> bool:
	var host: Node = panel._studio
	if not Render.can_target(host, part): return false
	var current := str(Render.get_value(part, Render.PART_KEY))
	var row := HBoxContainer.new()
	var field := LineEdit.new()
	field.name = "PartVariantName"
	field.text = current
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.tooltip_text = "Exact MaterialVariant name. A missing or conflicting name keeps the base material."
	field.text_submitted.connect(_commit.bind(host, part, Render.PART_KEY, field))
	field.focus_exited.connect(_end_name.bind(host, part, field, current))
	row.add_child(field)
	var entries := {"":"None"}
	var choices: Dictionary = Render.catalog(host).get(str(part.get_meta("material_type", "Plastic")), {})
	for value in choices:
		if is_instance_valid(choices[value]): entries[value] = value
	var menu := _options("PartVariantList", entries, current)
	menu.tooltip_text = "Choose a matching variant from MaterialService."
	menu.custom_minimum_size.x = 28.0
	menu.size_flags_horizontal = Control.SIZE_SHRINK_END
	menu.text = ""
	menu.item_selected.connect(_selected.bind(host, part, Render.PART_KEY, menu))
	row.add_child(menu)
	panel._row(parent, Render.PART_KEY, row)
	return true


static func _end_name(host: Node, part: MeshInstance3D, field: LineEdit, original: String) -> void:
	if is_instance_valid(field) and is_instance_valid(part) and field.text != original and original == Render.get_value(part, Render.PART_KEY):
		_commit(field.text, host, part, Render.PART_KEY, field)


static func _selected(index: int, host: Node, node: Node, key: String, menu: OptionButton) -> void:
	if not _target(host, node, key) or not is_instance_valid(menu) or index < 0 or index >= menu.item_count or menu.is_item_disabled(index): return
	var value: Variant = menu.get_item_metadata(index)
	if key == Render.BASE: value = Render.Materials.NAMED_MATERIAL_ENUMS.get(value)
	if key == Render.PART_KEY and value != "":
		var known: Dictionary = Render.catalog(host).get(str(node.get_meta("material_type", "")), {})
		if not is_instance_valid(known.get(value)): return
	_commit(value, host, node, key, menu)


static func _target(host: Node, node: Node, key: String) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(node) or node.is_queued_for_deletion() or not node.is_inside_tree() \
			or not host.is_ancestor_of(node) or not is_instance_valid(host.data_model) or host.is_restoring_history \
			or host._is_studio_editing_locked(false): return false
	if key == Render.PART_KEY: return Render.can_target(host, node)
	if not Render.DEFAULTS.has(key) or node.get_meta("roblox_class", "") != Render.PART_KEY: return false
	var service: Node = host.data_model.get_service("MaterialService")
	return is_instance_valid(service) and service.get_parent() == host.data_model and service.is_ancestor_of(node)


static func _legal(key: String, value: Variant) -> bool:
	match key:
		Render.BASE: return not Render.base_name(value).is_empty()
		Render.PATTERN: return value is String and Render.PATTERNS.has(value)
		Render.TILE: return Render.valid_tile(value)
		Render.PART_KEY: return value is String and value.length() <= 256 and not value.contains("\n") and not value.contains("\r")
	return false


static func _capture(node: Node, key: String) -> Dictionary:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed(): return {"invalid": true}
	var result := {}
	if props.has(key): result["property"] = props[key]
	if node.has_meta(key): result["metadata"] = node.get_meta(key)
	return result


static func _valid(state: Dictionary, key: String) -> bool:
	for layer in state:
		if layer not in ["property", "metadata"] or not _legal(key, state[layer]): return false
	return true


static func _write(host: Node, node: Node, key: String, state: Dictionary) -> void:
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("property"): props[key] = state.property
	else: props.erase(key)
	node.set_meta("roblox_properties", props)
	if state.has("metadata"): node.set_meta(key, state.metadata)
	elif node.has_meta(key): node.remove_meta(key)
	if key == Render.PART_KEY: Render.track(host, node)
	else: Render.refresh(host)


static func _commit(value: Variant, host: Node, node: Node, key: String, field: Control) -> void:
	if not _target(host, node, key) or not is_instance_valid(field) or not field.is_inside_tree() \
			or not host.inspector_panel.is_ancestor_of(field) or host.editor_selection.get_nodes() != [node]: return
	var before := _capture(node, key)
	if not _legal(key, value) or not _valid(before, key):
		host._on_properties_filter_changed(host.properties_filter_edit.text)
		return
	if Render.get_value(node, key) == value: return
	var after := {"property": value}
	var change := {"target": weakref(node), "ref": host.data_model._ensure_node_ref(node), "key": key,
		"variant_before": before, "after": after}
	_write(host, node, key, after)
	History.append(host, {"label":"Edit " + key, "property_edit":[change]})
	if key == Render.PART_KEY: host._on_properties_filter_changed(host.properties_filter_edit.text)


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or change.size() != 5 or not change.get("target") is WeakRef: return false
	if not change.get("key") is String or not change.get("ref") is String or change.ref.is_empty(): return false
	var key: String = change.key
	var node := change.target.get_ref() as Node
	if not _target(host, node, key) or node.get_meta("roblox_ref", "") != change.ref: return false
	if not change.get("variant_before") is Dictionary or not change.get("after") is Dictionary: return false
	if not _valid(change.variant_before, key) or not _valid(change.after, key) or change.after.size() != 1 or not change.after.has("property"): return false
	if _capture(node, key) != (change.after if direction == "before" else change.variant_before): return false
	_write(host, node, key, change.variant_before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
