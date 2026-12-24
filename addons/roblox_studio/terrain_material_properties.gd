@tool
extends RefCounted

## One set of controls for the selected Terrain only. The ordinary
## Color3 dialog owns accept/cancel; a cancelled preview never alters a map.
const Shades := preload("res://addons/roblox_runtime/terrain_material_colors.gd")
const Tiles := preload("res://addons/roblox_studio/terrain_material_tiles.gd")
const Base := preload("res://addons/roblox_runtime/terrain_materials.gd")
const WATER := 5
var _binding
var _properties
var _slots := {}
var _textures := {}
var _active := {}
var _defaults: Button
var _writable := false


func build(properties, container: VBoxContainer, binding) -> void:
	_binding = binding
	_properties = properties
	if not properties._collapsed_sections.has("MaterialColors"):
		properties._collapsed_sections["MaterialColors"] = true
	var section: VBoxContainer = properties._add_section(container,"MaterialColors")
	section.name = "TerrainMaterialColors"
	var header := section.get_meta("header") as Button
	header.tooltip_text = "Color all editable voxels of a material. Water uses WaterColor."
	var raw: Dictionary = binding._target.get_meta("roblox_properties",{})
	_writable = binding._attached() and binding._editor._can_edit() and raw.get(Shades.KEY,{}) is Dictionary
	_defaults = Button.new()
	_defaults.name = "ResetTerrainColors"
	_defaults.text = "Reset all"
	_defaults.tooltip_text = "Restore defaults for 21 terrain materials. Undo restores your palette."
	_defaults.pressed.connect(_reset)
	var titles := HBoxContainer.new()
	var color_title := Label.new()
	color_title.name = "TerrainColorHeading"
	color_title.text = "Color"
	color_title.add_theme_font_size_override("font_size",11)
	color_title.add_theme_color_override("font_color",Color("#34373B"))
	color_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(color_title)
	_defaults.add_theme_font_size_override("font_size",10)
	titles.add_child(_defaults)
	properties._row(section,"Material",titles)
	var order: Array[int] = []
	for i in Base.LIST.size():
		if i != WATER:
			order.append(i)
	order.sort_custom(func(a: int,b: int) -> bool: return Base.LIST[a].name < Base.LIST[b].name)
	for i in order:
		var label: String = Base.LIST[i].name
		var slot := HBoxContainer.new()
		slot.add_theme_constant_override("separation",2)
		properties._row(section,label,slot)
		_slots[i] = slot
		var line := slot.get_parent() as HBoxContainer
		var caption := line.get_child(0) as Label
		if caption == null: continue
		var sample := TextureRect.new()
		sample.name = "TerrainTexture"+label
		sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sample.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sample.stretch_mode = TextureRect.STRETCH_SCALE
		sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sample.custom_minimum_size = Vector2(20,16)
		caption.custom_minimum_size.x = maxf(80.0,caption.custom_minimum_size.x-24.0)
		caption.clip_text = true
		caption.tooltip_text = label
		line.add_child(sample)
		line.move_child(sample,0)
		_textures[i] = sample
	sync()


func sync() -> void:
	var props: Dictionary = _binding._target.get_meta("roblox_properties",{})
	var palette := Shades.resolve(props)
	var any := false
	for i in _slots:
		var color := Shades.authored(props,i)
		var standard := Shades.neutral(i)
		var label: String = Base.LIST[i].name
		var changed := not standard.is_equal_approx(color)
		any = any or changed
		if _active.has(i) and _active[i].is_equal_approx(color):
			continue
		_active[i] = color
		if _textures.has(i): _textures[i].texture = Tiles._chip(label,palette[i].color)
		var holder: HBoxContainer = _slots[i]
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
		var button: Button = _properties.make_color_value_button(_binding._target,color,
			_pick.bind(i,color) if _writable else Callable())
		button.name = "TerrainTint"+label
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.tooltip_text = label+" "+button.text
		button.add_theme_font_size_override("font_size",11)
		holder.add_child(button)
		if changed:
			var reset := Button.new()
			reset.name = "ResetTint"+label
			reset.disabled = not _writable
			reset.text = "Reset"
			reset.add_theme_font_size_override("font_size",10)
			reset.tooltip_text = "Restore "+label+" only."
			reset.pressed.connect(_pick.bind(standard,i,color))
			holder.add_child(reset)
	_defaults.disabled = not any or not _writable


func _pick(next: Color, i: int, old: Color) -> void:
	if not _writable or not _binding._valid(): return
	var before: Dictionary = _binding._editor._properties()
	if not Shades.authored(before,i).is_equal_approx(old): return
	_commit(before,Shades.override_color(before,i,next),"Color "+str(Base.LIST[i].name))


func _reset() -> void:
	if not _writable or not _binding._valid(): return
	var before: Dictionary = _binding._editor._properties()
	_commit(before,Shades.reset_known(before),"Reset terrain colors")


func _commit(before: Dictionary, after: Dictionary, title: String) -> void:
	var editor = _binding._editor
	if before==after or not editor._ensure_editable_grid(): return
	editor._terrain_root.set_meta("roblox_properties",after)
	if is_instance_valid(editor._surface):
		editor._surface._update_materials(editor._grid)
	else:
		editor._refresh_surface()
	sync()
	Tiles.refresh(editor)
	editor._notify_changed(title,before)
	editor._update_status(title)
