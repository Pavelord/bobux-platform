@tool
extends GridContainer
## Compact picker shared by Draw/Paint and Fill. Thumbnails are small,
## deterministic procedural hints, not imported or downloaded assets.
var _target: OptionButton
var _items: Array[Button] = []


func configure(editor, prefix: String, target: OptionButton) -> void:
	name = "VolumeMaterials" if prefix == "Swatch" else "BrushMaterials"
	columns = 4
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	_target = target
	for i in editor.MATERIALS.size():
		var entry: Dictionary = editor.MATERIALS[i]
		var tile: Button = editor.DOCK._choice(editor, self, "", prefix + str(entry.name), _pick.bind(i), true)
		tile.tooltip_text = str(entry.name)
		tile.custom_minimum_size = Vector2(38, 32)
		tile.icon = _chip(entry.name,entry.color)
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var rim := tile.get_theme_stylebox("pressed").duplicate() as StyleBoxFlat
		rim.border_color = Color("#0879de")
		rim.set_border_width_all(2)
		tile.add_theme_stylebox_override("pressed",rim)
		_items.append(tile)
	if prefix == "BrushTile":
		editor.terrain_context_changed.connect(_restore.bind(weakref(editor)))
	_target.item_selected.connect(_pick)
	_pick(_target.selected)


func _restore(editor_ref: WeakRef) -> void:
	var editor: Variant = editor_ref.get_ref()
	if editor != null: refresh(editor)


func _pick(index: int) -> void:
	_target.select(index)
	_target.tooltip_text = _target.get_item_text(index)
	for i in _items.size():
		_items[i].set_pressed_no_signal(i == index)


static func _chip(material: String, color: Color) -> Texture2D:
	var img := Image.create_empty(34,20,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = material.hash()
	for y in 20:
		for x in 34:
			var c := color
			var value := 0.94 + rng.randf_range(-0.1,0.1) + 0.11 * sin(x*0.23+y*0.19)
			match material:
				"Water", "Glacier", "Ice":
					value += 0.17 * cos(y * 1.4 + sin(x * 0.52))
				"CrackedLava":
					if absf(cos(x * 0.55 + y * 0.2) + sin(y * 0.5)) < 0.13: c = Color("#FD7B17")
				"Brick", "Pavement", "Cobblestone":
					if y % 5 == 2 or (x + 5 * floori(y/5.0)) % 11 == 2: c = c.lerp(Color("#3D3531"), 0.48)
				"WoodPlanks":
					value += 0.16 * cos(y * 1.4)
					if y % 6 == 0: value *= 0.58
			img.set_pixel(x,y,Color(c.r * value,c.g * value,c.b * value,1))
	return ImageTexture.create_from_image(img)



# Only refresh indicators whose color actually changed. The LUT used for
# importing external heightmap/colormap pairs is intentionally unaffected.
static func refresh(editor) -> void:
	var panel: PanelContainer = editor._dock
	if not is_instance_valid(panel): return
	var props: Dictionary = editor._properties()
	var colors: Array = preload("res://addons/roblox_runtime/terrain_material_colors.gd").resolve(props)
	var previous: Array = panel.get_meta("terrain_swatch_palette",editor.MATERIALS)
	if previous==colors: return
	var targets := panel.find_children("*","OptionButton",true,false)
	var brush := panel.find_child("BrushMaterials",true,false)
	var fill := panel.find_child("VolumeMaterials",true,false)
	for i in colors.size():
		if colors[i].color.is_equal_approx(previous[i].color): continue
		var label: String = colors[i].name
		var color: Color = colors[i].color
		var sample := Image.create_empty(14,14,false,Image.FORMAT_RGBA8)
		sample.fill(color)
		var icon := ImageTexture.create_from_image(sample)
		for target: OptionButton in targets:
			if target.item_count==colors.size() and target.get_item_text(i)==label:
				target.set_item_icon(i,icon)
		var chip := _chip(label,color)
		for group in [brush,fill]:
			if group!=null and group.get_child_count()==colors.size():
				(group.get_child(i) as Button).icon = chip
	panel.set_meta("terrain_swatch_palette",colors)
