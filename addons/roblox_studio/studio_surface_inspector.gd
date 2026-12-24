@tool
extends RefCounted
## Bind the existing edit-time SurfaceGui projection, not the HUD or a second
## renderer. A logical Part parent and an explicit Adornee are distinct.
## https://create.roblox.com/docs/reference/engine/classes/SurfaceGuiBase
## https://create.roblox.com/docs/reference/engine/classes/SurfaceGui
const Preview := preload("res://addons/roblox_studio/studio_surface_preview.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const FACE := ["Right", "Top", "Back", "Left", "Bottom", "Front"]
const MODE := ["FixedSize", "PixelsPerStud"]
const PICK_LIMIT := 96


static func build(panel: RefCounted, root: VBoxContainer, surface: Control) -> void:
	var host: Node = panel._studio
	var props: Dictionary = surface.get_meta("roblox_properties", {})
	var section: VBoxContainer = panel._add_section(root, "Surface")
	var enabled := CheckBox.new()
	enabled.name = "SurfaceEnabled"
	enabled.set_pressed_no_signal(bool(props.get("Enabled", true)))
	enabled.toggled.connect(_commit.bind(host, surface, "Enabled", enabled))
	panel._row(section, "Enabled", enabled)
	var top := CheckBox.new()
	top.name = "SurfaceAlwaysOnTop"
	top.set_pressed_no_signal(is_same(props.get("AlwaysOnTop", false), true))
	top.tooltip_text = "Draw this face over other 3D objects in the editor."
	top.toggled.connect(_commit.bind(host, surface, "AlwaysOnTop", top))
	panel._row(section, "AlwaysOnTop", top)
	var mode := Preview._enum_index(props.get("SizingMode", 1), MODE)
	_enum(panel, section, surface, "Face", FACE, Preview._enum_index(props.get("Face", 5), FACE))
	_targets(panel, section, surface, props.get("Adornee"))
	_enum(panel, section, surface, "SizingMode", MODE, mode)
	if mode == 0:
		var dimensions := _dimensions(props)
		var row := HBoxContainer.new()
		for i in 2:
			var id: String = "CanvasSize" + ("X" if i == 0 else "Y")
			var number := _spin(id, dimensions[i], 2.0, Preview.MAX_CANVAS, 1.0)
			number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			number.tooltip_text = "Logical width, pixels" if i == 0 else "Logical height, pixels"
			number.value_changed.connect(_resize.bind(host, surface, i, number))
			row.add_child(number)
		panel._row(section, "CanvasSize", row)
	elif mode == 1:
		_number(panel, section, surface, props, "PixelsPerStud", 50.0, 0.1, 4096.0, "Logical pixels per stud. Preview scales large textures to fit.")
	_number(panel, section, surface, props, "MaxDistance", 1000.0, 0.0, 1000000.0, "Visibility range in studs. Zero disables distance culling.")
	panel._build_common_data(root, surface)


static func _dimensions(props: Dictionary) -> Vector2:
	var value := Preview.Runtime._vector2_from_variant(props.get("CanvasSize", [800,600]), Vector2.ZERO)
	if not value.is_finite() or value.x <= 0.0 or value.y <= 0.0: return Vector2(800,600)
	return value


static func _spin(key: String, value: float, lower: float, upper: float, increment: float) -> SpinBox:
	var field := SpinBox.new()
	field.name = "Surface" + key
	field.min_value = lower
	field.max_value = upper
	field.step = increment
	field.set_value_no_signal(value)
	return field


static func _number(panel: RefCounted, section: VBoxContainer, surface: Control, props: Dictionary, key: String, fallback: float, lower: float, upper: float, hint: String) -> void:
	var raw: Variant = props.get(key)
	var initial := float(raw) if (raw is int or raw is float) and is_finite(float(raw)) else fallback
	var field := _spin(key, initial, lower, upper, .01)
	field.tooltip_text = hint
	field.value_changed.connect(_commit.bind(panel._studio, surface, key, field))
	panel._row(section, key, field)


static func _enum(panel: RefCounted, section: VBoxContainer, surface: Control, key: String, options: Array, current: int) -> void:
	var field := OptionButton.new()
	field.name = "Surface" + key
	field.fit_to_longest_item = false
	field.clip_text = true
	for i in options.size():
		field.add_item(options[i])
		field.set_item_metadata(i, i)
	field.select(current)
	field.item_selected.connect(_commit.bind(panel._studio, surface, key, field))
	panel._row(section, key, field)


static func _target_ref(raw: Variant) -> String:
	if raw is Dictionary: raw = raw.get("ref")
	if raw is Node: raw = raw.get_meta("roblox_ref", "") if is_instance_valid(raw) else ""
	var id := Preview.Runtime._normalize_ref(raw)
	return "" if id == "-1" else id


static func _targets(panel: RefCounted, section: VBoxContainer, surface: Control, raw: Variant) -> void:
	var field := OptionButton.new()
	field.name = "SurfaceAdornee"
	field.fit_to_longest_item = false
	field.clip_text = true
	field.tooltip_text = "Project onto a box Part. Clearing the override uses the physical parent without moving this SurfaceGui."
	var current := _target_ref(raw)
	var parts := Preview._parts(panel._studio)
	var shown := 0
	for obj in parts.values():
		if Preview._planar(obj): shown += 1
	if shown > PICK_LIMIT:
		var search := LineEdit.new()
		search.name = "SurfaceTargetFilter"
		search.placeholder_text = "Name or reference"
		search.clear_button_enabled = true
		search.text_changed.connect(_fill_targets.bind(field, parts, current))
		panel._row(section, "Find Part", search)
	_fill_targets("", field, parts, current)
	field.item_selected.connect(_pick_target.bind(panel._studio, surface, field))
	panel._row(section, "Adornee", field)


static func _fill_targets(query: String, field: OptionButton, parts: Dictionary, current: String) -> void:
	if not is_instance_valid(field): return
	field.clear()
	field.add_item("None (parent)")
	field.set_item_metadata(0, "")
	var selected := 0
	var filter := query.to_lower().strip_edges()
	for id in parts:
		if not is_instance_valid(parts[id]): continue
		var obj := parts[id] as MeshInstance3D
		if not Preview._planar(obj): continue
		var label := Names.name_of(obj) + " [" + str(id) + "]"
		if current != id and (field.item_count > PICK_LIMIT or (not filter.is_empty() and not label.to_lower().contains(filter))): continue
		var index := field.item_count
		if current == id: selected = index
		field.add_item(label)
		field.set_item_metadata(index, id)
	if selected == 0 and not current.is_empty():
		selected = field.item_count
		field.add_item("Unresolved [" + current + "]")
		field.set_item_disabled(selected, true)
	field.select(selected)


static func _can_edit(host: Node, surface: Control, field: Control) -> bool:
	return is_instance_valid(host) and is_instance_valid(surface) and is_instance_valid(field) and not host.is_restoring_history \
		and not host._is_studio_property_editing_locked() and not surface.is_queued_for_deletion() \
		and surface.is_inside_tree() and surface.get_meta("roblox_class", "") == "SurfaceGui" \
		and field.is_inside_tree() and host.inspector_panel.is_ancestor_of(field) and host.editor_selection.get_nodes() == [surface] \
		and is_instance_valid(host.data_model) and (host.placement_parent.is_ancestor_of(surface) or host.data_model.get_service("StarterGui").is_ancestor_of(surface))


static func _pick_target(i: int, host: Node, surface: Control, menu: OptionButton) -> void:
	if not _can_edit(host, surface, menu) or i < 0 or i >= menu.item_count or menu.is_item_disabled(i): return
	var id: Variant = menu.get_item_metadata(i)
	if not id is String: return
	if not id.is_empty() and not Preview._planar(Preview._parts(host).get(id)):
		host._on_properties_filter_changed(host.properties_filter_edit.text)
		return
	_commit(id, host, surface, "Adornee", menu)


static func _resize(value: float, host: Node, surface: Control, axis: int, field: SpinBox) -> void:
	if not _can_edit(host, surface, field) or not is_finite(value) or value < 2.0 or value > Preview.MAX_CANVAS: return
	var size := _dimensions(surface.get_meta("roblox_properties", {}))
	size[axis] = roundf(value)
	_commit([size.x, size.y], host, surface, "CanvasSize", field)


static func _commit(value: Variant, host: Node, surface: Control, key: String, field: Control) -> void:
	if not _can_edit(host, surface, field): return
	match key:
		"Face", "SizingMode":
			if not value is int or value < 0 or value >= (FACE.size() if key == "Face" else MODE.size()): return
		"PixelsPerStud", "MaxDistance":
			if not value is float or not is_finite(value) or value < field.min_value or value > field.max_value: return
		"Enabled", "AlwaysOnTop":
			if not value is bool: return
		"CanvasSize", "Adornee": pass
		_: return
	if History.edit(host, surface, {key:value}, "Edit SurfaceGui " + key) and key == "SizingMode":
		host._on_properties_filter_changed(host.properties_filter_edit.text)
