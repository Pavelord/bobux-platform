extends ConfirmationDialog
## Quick inserts follow the Avatar / Character flow. The preview is detached:
## selecting a shape, trying a color or closing the panel never writes a map.
const Rig = preload("res://addons/roblox_studio/roblox_character_factory.gd")
const Preview = preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Wardrobe := preload("res://addons/roblox_studio/studio_rig_wardrobe.gd")
const Clothing := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const Extras := preload("res://addons/roblox_studio/studio_rig_extras.gd")
const Outfit := preload("res://addons/roblox_studio/studio_rig_outfit_editor.gd")
const CHANNELS := ["Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"]
var host: Node
var preview := Preview.new()
var types := ButtonGroup.new()
var shapes := ButtonGroup.new()
var description := Label.new()
var _swatches := {}
var _mine := {}
var _destination: Node3D
var _map: String
var _buttons: Array[Button] = []
var _wardrobe: Wardrobe
var _extras: Extras
var _panels: Array[Dictionary] = []


func open(studio: Node) -> void:
	host = studio
	if host._is_studio_editing_locked() or host.is_restoring_history or not host.placement_parent is Node3D \
			or host.active_document_script_id != 0 or host._script_focus_mode:
		queue_free()
		return
	var current := host.get_node_or_null("StudioRigGenerator") as Window
	if current != null and not current.is_queued_for_deletion():
		current.grab_focus()
		queue_free()
		return
	_destination = host.placement_parent
	_map = host.current_map_folder
	_mine = _current_colors()
	name = "StudioRigGenerator"
	title = "Generate Rig"
	exclusive = true
	dialog_hide_on_ok = false
	theme = studio.theme
	ok_button_text = "Insert Custom Rig"
	host.add_child(self, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var custom := VBoxContainer.new()
	custom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(custom)
	custom.add_child(preview)
	_custom_colors(custom)
	_caption(custom, "Classic Clothing")
	_wardrobe = Wardrobe.new()
	custom.add_child(_wardrobe)
	_wardrobe.configure()
	_wardrobe.outfit_changed.connect(_clothing_preview)
	_extras = Extras.new()
	custom.add_child(_extras)
	_extras.configure()
	_extras.changed.connect(_clothing_preview)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 228
	column.add_theme_constant_override("separation", 6)
	row.add_child(column)
	_choices(column, "Rig Type", types, ["R15", "R6"])
	_choices(column, "Body Shape", shapes, ["Masculine", "Feminine"])
	_caption(column, "Quick Insert")
	_quick(column, "Mannequin", "Mannequin", "Mannequin")
	column.add_child(HSeparator.new())
	_quick(column, "MyAvatar", "My Avatar", "My Avatar")
	_quick(column, "BlockAvatar", "Block Avatar", "Block")
	_quick(column, "BobuxAvatar", "Bobux Avatar", "Bobux")
	var selected := Outfit.selected(host)
	if selected != null:
		var edit := Button.new()
		edit.name = "EditSelectedOutfit"
		edit.text = "Edit Selected Outfit…"
		edit.tooltip_text = "Change classic clothing on %s instead of creating a new rig." % selected.name
		edit.pressed.connect(_edit_existing.bind(weakref(selected)))
		column.add_child(edit)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(220, 65)
	description.add_theme_font_size_override("font_size", 12)
	column.add_child(description)
	confirmed.connect(_insert)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	_refresh()
	popup_centered_clamped(Vector2i(556, 458), 0.96)


func _current_colors() -> Dictionary:
	# This is the lobby's already resolved, in-memory Bobux appearance. Do
	# not read a profile file, contact a server, or bake any account ID.
	var state := host.get_node_or_null("/root/GameState")
	if state == null: return {}
	var result := {}
	for limb in CHANNELS:
		var value: Variant = state.get(Rig.Geometry.LIMBS[limb][1] + "_color")
		if not value is Color or not is_finite(value.r) or not is_finite(value.g) or not is_finite(value.b):
			return {}
		result[limb] = Color(clampf(value.r, 0, 1), clampf(value.g, 0, 1), clampf(value.b, 0, 1))
	return result


func _custom_colors(parent: Control) -> void:
	var line := HBoxContainer.new()
	parent.add_child(line)
	_caption(line, "Custom Colors")
	var mine := Button.new()
	mine.name = "UseMyColors"
	mine.text = "Use My Outfit"
	mine.disabled = _mine.is_empty()
	mine.tooltip_text = "Preview your Bobux body colors, local classic clothing and supported hats without inserting."
	mine.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	mine.pressed.connect(_load_colors)
	line.add_child(mine)
	var row := HBoxContainer.new()
	parent.add_child(row)
	var base := Rig.Geometry.parts()
	for limb in CHANNELS:
		var swatch := ColorPickerButton.new()
		swatch.name = limb.replace(" ", "") + "Swatch"
		swatch.edit_alpha = false
		swatch.tooltip_text = limb
		swatch.custom_minimum_size = Vector2(32, 26)
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if base.has(limb): swatch.color = base[limb].color
		swatch.color_changed.connect(_repaint)
		row.add_child(swatch)
		_swatches[limb] = swatch


func _load_colors() -> void:
	if _mine.is_empty(): return
	if not _wardrobe.use_equipped():
		description.text = _wardrobe.issue
		return
	_extras.use_equipped()
	for limb in CHANNELS:
		_swatches[limb].color = _mine[limb]
	_repaint()
	_clothing_preview()


func _clothing_preview() -> void:
	var kind := (types.get_pressed_button() as Button).text
	_panels = Clothing.panels(kind, _wardrobe.selected)
	_extras.show_outfit(host, preview, kind, _panels)
	if not _wardrobe.issue.is_empty(): description.text = _wardrobe.issue


func _colors() -> Dictionary:
	var values := {}
	for limb in CHANNELS: values[limb] = _swatches[limb].color
	return values


func _caption(column: Control, heading: String) -> void:
	var label := Label.new()
	label.text = heading
	label.add_theme_font_size_override("font_size", 13)
	column.add_child(label)


func _choices(column: Control, heading: String, group: ButtonGroup, labels: Array) -> void:
	_caption(column, heading)
	var row := HBoxContainer.new()
	column.add_child(row)
	for label in labels:
		var button := Button.new()
		button.name = label
		button.text = label
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size.y = 30
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		if label == labels[0]: button.button_pressed = true
	group.pressed.connect(_refresh)


func _quick(column: Control, id: String, caption: String, style: String) -> void:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 30
	button.set_meta("style_id", style)
	button.tooltip_text = "Insert immediately using the selected rig type and shape."
	if style == "My Avatar":
		button.tooltip_text = "Insert your Bobux colors, local classic clothes and supported block hats. Chest badge is opt-in. No external models or 3D skins."
	button.pressed.connect(_insert.bind(style))
	button.mouse_entered.connect(_repaint.bind(style))
	button.mouse_exited.connect(_repaint)
	column.add_child(button)
	_buttons.append(button)


func _refresh(_selection: Variant = null) -> void:
	var kind := (types.get_pressed_button() as Button).text
	var slender := (shapes.get_pressed_button() as Button).text == "Feminine"
	var parts := Rig.Layout.parts(kind, slender, "Bobux", _colors())
	get_ok_button().disabled = parts.is_empty()
	for button in _buttons:
		button.disabled = parts.is_empty() or (button.get_meta("style_id") == "My Avatar" and _mine.is_empty())
	if parts.is_empty():
		description.text = "Local player geometry is unavailable."
		return
	preview.show_profile(parts)
	_repaint()
	_clothing_preview()


func _repaint(hover: Variant = null) -> void:
	# Never mutate shared geometry, even while dragging a picker. Only the
	# preview's private materials change; the custom swatches stay intact.
	if preview._meshes.is_empty() or not is_instance_valid(preview._screen) or is_queued_for_deletion(): return
	var style := str(hover) if hover is String else "Custom"
	var colors := _colors()
	if style == "My Avatar" and not _mine.is_empty():
		colors = _mine
	elif style in Rig.Layout.PALETTES:
		var preset := Rig.Layout.parts("R6", false, style)
		for limb in preset: colors[limb] = preset[limb].color
	for label in preview._meshes:
		var mesh: MeshInstance3D = preview._meshes[label]
		mesh.material_override.albedo_color = colors[Rig.Geometry.mesh_source(label)]
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	description.text = "My Avatar: Bobux colors, classic clothes and hats. Badge is optional. " + _extras.summary()
	if not _wardrobe.issue.is_empty(): description.text = _wardrobe.issue


func _insert(style := "Custom") -> void:
	if not visible or is_queued_for_deletion() or get_ok_button().disabled: return
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion() \
			or host._is_studio_editing_locked(false) or host.is_restoring_history \
			or host.active_document_script_id != 0 or host._script_focus_mode \
			or not is_instance_valid(_destination) or _destination.is_queued_for_deletion() \
			or host.placement_parent != _destination or host.current_map_folder != _map:
		queue_free()
		return
	if style == "My Avatar" and (_mine.is_empty() or _mine != _current_colors()):
		description.text = "Appearance changed. Reopen Character to refresh."
		return
	var kind := (types.get_pressed_button() as Button).text
	var slender := (shapes.get_pressed_button() as Button).text == "Feminine"
	var palette := "Bobux" if style in ["My Avatar", "Custom"] else style
	var colors := _mine if style == "My Avatar" else (_colors() if style == "Custom" else {})
	if style == "My Avatar":
		if not _wardrobe.use_equipped():
			description.text = _wardrobe.issue
			return
		_extras.use_equipped()
		_clothing_preview()
	if not _extras.unchanged(style == "My Avatar"):
		description.text = "Equipped items changed or badge unavailable. Reopen Character."
		return
	if not _wardrobe.unchanged():
		_wardrobe.issue = "Clothing changed. Reselect it or reopen Character."
		description.text = _wardrobe.issue
		return
	if not Clothing.cache(_extras.layers(_panels)):
		_wardrobe.issue = "Local clothing could not be stored. Nothing was added."
		description.text = _wardrobe.issue
		return
	var model := Rig.create_rig(host, _destination, host._get_editor_drop_position(8.0), "Rig", kind, slender, palette, colors)
	if model == null:
		description.text = "Could not create an editable rig. No parts were inserted."
		return
	_extras.attach(host, model, _panels)
	hide()
	queue_free()
	host._set_editor_selection([model])
	host._refresh_explorer()
	host._show_properties_for_node(model)
	Rig.record_insert(host, model)
	var detail := _extras.summary() if style == "My Avatar" else "Select Clip Editor to pose the joints."
	Rig._status(host, "Added %s / %s. %s" % [model.name, kind, detail])



func _edit_existing(selection: WeakRef) -> void:
	if not visible or is_queued_for_deletion() or not is_instance_valid(host): return
	var picked := Outfit.selected(host)
	if picked == null or picked != selection.get_ref() or host.current_map_folder != _map or host.placement_parent != _destination:
		description.text = "Character changed. Reselect it in Explorer."
		return
	hide()
	queue_free()
	Outfit.new().open(host, picked)