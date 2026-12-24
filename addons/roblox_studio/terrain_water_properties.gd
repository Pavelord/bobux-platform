@tool
extends Node
## Bound to one inspector lifetime. The dock, editor projection and undo stack
## all read the selected Workspace Terrain's existing roblox_properties.
const Appearance := preload("res://addons/roblox_studio/terrain_water_controls.gd")
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
var _target: Node
var _studio: Node
var _editor
var _tint: Color
var _fields := {}
var _colors := preload("res://addons/roblox_studio/terrain_material_properties.gd").new()
var _decoration := preload("res://addons/roblox_studio/terrain_decoration_properties.gd").new()


static func build(properties, container: VBoxContainer, node: Node, studio: Node) -> void:
	var section: VBoxContainer = properties._add_section(container, "Water")
	var binding = new()
	binding._studio = studio
	binding._target = node
	binding._editor = studio.get("roblox_terrain_editor") if is_instance_valid(studio) else null
	binding._make(properties,section)
	binding._decoration.build(properties,container,binding)
	binding._colors.build(properties,container,binding)


func _make(properties, section: VBoxContainer) -> void:
	var values := Palette.water_values(_target.get_meta("roblox_properties",{}))
	var writable: bool = _attached() and _editor._can_edit()
	_tint = values.WaterColor
	var button: Button = properties.make_color_value_button(_target,_tint,_color if writable else Callable())
	button.name = "TerrainWaterColor"
	button.add_child(self)
	properties._row(section,"WaterColor",button)
	for spec in Appearance.FIELDS:
		var key: String = spec[0]
		var field := SpinBox.new()
		field.name = "Terrain" + key
		field.min_value = 0.0
		field.max_value = spec[2]
		field.step = spec[3]
		field.value = values[key]
		field.editable = writable
		field.value_changed.connect(_number.bind(key))
		properties._row(section,key,field)
		_fields[key] = field
	if _editor != null:
		_editor.terrain_context_changed.connect(_sync)
		_editor.water_appearance_changed.connect(_sync)


func _attached() -> bool:
	return is_instance_valid(_studio) and is_instance_valid(_target) and not _target.is_queued_for_deletion() \
		and _editor != null and _editor._terrain_root == _target and _target.get_parent() == _studio.placement_parent


func _current() -> bool:
	return is_inside_tree() and _attached() and _studio.editor_selection.get_nodes() == [_target]


func _sync(_keys: Array = []) -> void:
	if not _current(): return
	_decoration.sync()
	if _keys.is_empty(): _colors.sync()
	var values := Palette.water_values(_editor._properties())
	for key in _fields:
		_fields[key].set_value_no_signal(values[key])
	# The standard Color3 control captures the initial swatch for its picker.
	# Rebuild only for an actual RGB change, after the callback returns.
	if not _tint.is_equal_approx(values.WaterColor):
		_rebuild.call_deferred()


func _rebuild() -> void:
	if _current():
		_studio._show_properties_for_node(_target)


func _valid() -> bool:
	return _current() and not _studio._is_studio_property_editing_locked() and _editor._can_edit() and not _editor._stroke_active


func _number(next: float, key: String) -> void:
	if not _valid() or not is_finite(next):
		_sync()
		return
	var values := Palette.water_values(_editor._properties())
	if not is_equal_approx(values[key],next):
		Appearance.apply_changes(_editor,{key:next})


func _color(rgb: Color) -> void:
	if not _valid() or not Vector3(rgb.r,rgb.g,rgb.b).is_finite(): return
	var values := Palette.water_values(_editor._properties())
	if _tint.is_equal_approx(values.WaterColor) and not _tint.is_equal_approx(rgb):
		Appearance.apply_changes(_editor,{"WaterColor":[rgb.r,rgb.g,rgb.b]})
