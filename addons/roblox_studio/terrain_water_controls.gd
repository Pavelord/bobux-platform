@tool
extends VBoxContainer
## Sea Level volume and water appearance are independent. Appearance writes
## only these five Terrain properties and records one undoable transaction.
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
const FIELDS := [
	["WaterTransparency","Transparency",1.0,0.01],
	["WaterReflectance","Reflectance",1.0,0.01],
	["WaterWaveSize","Wave size",1.0,0.01],
	["WaterWaveSpeed","Wave speed",100.0,0.5],
]
var _editor
var _body: Control
var _color: ColorPickerButton
var _values := {}


func configure(editor, ui) -> void:
	name = "WaterAppearance"
	_editor = editor
	var fold: Button = ui._choice(editor, self, "Water appearance", "ShowWaterAppearance", _toggle, true)
	fold.tooltip_text = "Water settings affect every region in this place."
	_body = VBoxContainer.new()
	add_child(_body)
	_body.hide()
	var fields: GridContainer = ui._grid(_body,2)
	editor._add_label(fields,"Color")
	_color = ColorPickerButton.new()
	_color.name = "WaterColor"
	_color.edit_alpha = false
	_color.custom_minimum_size = Vector2(68,24)
	_color.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_child(_color)
	for spec in FIELDS:
		editor._add_label(fields,spec[1])
		var field: SpinBox = editor._make_generator_spin(0.0,spec[2],0.0)
		field.name = spec[0]
		field.step = spec[3]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.get_line_edit().add_theme_font_size_override("font_size",12)
		fields.add_child(field)
		_values[spec[0]] = field
	ui._note(_body,"Applies to all terrain water in this place.")
	var actions: GridContainer = ui._grid(_body,2)
	ui._choice(editor, actions, "Defaults", "WaterDefaults", _populate.bind({}))
	ui._choice(editor, actions, "Apply", "ApplyWaterAppearance", _apply, false, true)
	editor.terrain_context_changed.connect(_reload)
	editor.water_appearance_changed.connect(_sync_changed)
	visibility_changed.connect(_reload)
	_populate({})


func _toggle() -> void:
	_body.visible = not _body.visible
	(get_child(0) as Button).set_pressed_no_signal(_body.visible)
	_reload()


func _reload() -> void:
	if is_visible_in_tree() and _body.visible:
		_populate(_editor._properties())


func _populate(props: Dictionary) -> void:
	var values := Palette.water_values(props)
	_color.color = values.WaterColor
	for key in _values:
		_values[key].set_value_no_signal(values[key])


func _apply() -> void:
	if not _body.is_visible_in_tree() or not _editor._can_edit():
		return
	var source: Dictionary = _editor._properties()
	var current := Palette.water_values(source)
	var changes := {}
	var rgb := _color.color
	if not rgb.is_equal_approx(current.WaterColor):
		changes.WaterColor = [rgb.r, rgb.g, rgb.b]
	for key in _values:
		if not is_equal_approx(_values[key].value, current[key]):
			changes[key] = _values[key].value
	if changes.is_empty():
		_editor._update_status("Water appearance unchanged")
		return
	apply_changes(_editor,changes)


func _sync_changed(keys: Array) -> void:
	if not is_visible_in_tree() or not _body.visible: return
	var values := Palette.water_values(_editor._properties())
	for key in keys:
		if key == "WaterColor":
			_color.color = values[key]
		elif _values.has(key):
			_values[key].set_value_no_signal(values[key])


# The dock and Inspector commit to one property source. Do not clone Cells
# or remesh the terrain just because a color or a wave parameter changed.
static func apply_changes(editor, changes: Dictionary) -> bool:
	if changes.is_empty() or editor._stroke_active or not editor._ensure_editable_grid():
		return false
	var before: Dictionary = editor._properties()
	var after := before.duplicate(false)
	after.merge(changes,true)
	if Palette.water_values(after) == Palette.water_values(before): return false
	editor._terrain_root.set_meta("roblox_properties",after)
	if is_instance_valid(editor._surface):
		editor._surface._update_materials(editor._grid)
	else:
		editor._refresh_surface()
	editor._notify_changed("Water appearance", before)
	editor._update_status("Water appearance applied")
	editor.water_appearance_changed.emit(changes.keys())
	return true
