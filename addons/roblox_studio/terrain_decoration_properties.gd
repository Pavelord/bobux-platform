@tool
extends RefCounted

## Part of the Terrain inspector. The owner validates target identity, editor
## locks and stale controls; history and save use the same Terrain properties.
const Grass := preload("res://addons/roblox_runtime/terrain_grass.gd")
var _binding
var _toggle: CheckBox
var _height: SpinBox
var _writable: bool


func build(properties, container: VBoxContainer, binding) -> void:
	_binding = binding
	var section: VBoxContainer = properties._add_section(container,"Appearance")
	_writable = _binding._attached() and _binding._editor._can_edit()
	_toggle = CheckBox.new()
	_toggle.name = "TerrainDecoration"
	_toggle.tooltip_text = "Draw gently swaying blades on exposed Grass terrain near the camera."
	_toggle.disabled = not _writable
	properties._row(section,"Decoration",_toggle)
	_height = SpinBox.new()
	_height.name = "TerrainGrassLength"
	_height.min_value = 0.1
	_height.max_value = 1.0
	_height.step = 0.01
	_height.tooltip_text = "Blade length (0.1–1). Enable Decoration to see grass."
	properties._row(section,"GrassLength",_height)
	sync()
	_toggle.toggled.connect(_apply.bind("Decoration"))
	_height.value_changed.connect(_apply.bind("GrassLength"))


func sync() -> void:
	var values := Grass.settings(_binding._target.get_meta("roblox_properties",{}))
	_toggle.set_pressed_no_signal(values.Decoration)
	_height.set_value_no_signal(values.GrassLength)
	_height.editable = _writable and values.Decoration


func _apply(value: Variant, key: String) -> void:
	if not _binding._current(): return
	var editor = _binding._editor
	if not _binding._valid() or not _writable or not editor._ensure_editable_grid():
		sync()
		return
	var before: Dictionary = editor._properties()
	var previous := Grass.settings(before)
	if key == "GrassLength":
		if not previous.Decoration or not is_finite(float(value)):
			sync()
			return
		value = clampf(float(value),0.1,1.0)
	if previous[key] == value: return
	var after := before.duplicate(false)
	after[key] = value
	if key == "Decoration": after[Grass.OPT_IN] = true
	editor._terrain_root.set_meta("roblox_properties",after)
	if is_instance_valid(editor._surface):
		editor._surface._update_materials(editor._grid)
	else:
		editor._refresh_surface()
	sync()
	editor._notify_changed("Terrain "+key,before)
	editor._update_status("Grass appearance applied")
