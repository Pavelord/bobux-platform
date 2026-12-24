extends "res://scripts/place_editor/studio/controller.gd"

func _open_material_selector() -> void:
	if host._is_studio_property_editing_locked():return
	if host.get_node_or_null("StudioMaterialSelector")!=null:return
	var dialog:=preload("res://addons/roblox_studio/studio_material_gallery.gd").new()
	host.add_child(dialog)
	dialog.configure(host)
	var anchor:Control=host.main_container.find_child("RibbonMaterialControl",true,false)
	if anchor!=null:dialog.position=Vector2i(anchor.global_position+Vector2(0,anchor.size.y))
	dialog.popup()

func _create_ribbon_material_control() -> Control:
	var row:=HBoxContainer.new()
	row.name="RibbonMaterialControl"
	row.add_theme_constant_override("separation",0)
	var apply: Button = host._create_ribbon_button("Material",46)
	host.material_picker=apply
	apply.name="ApplyRibbonMaterial"
	apply.tooltip_text="Apply current material to selection"
	apply.pressed.connect(func():_apply_ribbon_material(host.current_material_type))
	row.add_child(apply)
	var arrow:=Button.new()
	arrow.name="RibbonMaterialPalette"
	arrow.text="▾"
	arrow.flat=true
	arrow.custom_minimum_size=Vector2(14,0)
	arrow.pressed.connect(_open_material_selector)
	row.add_child(arrow)
	_refresh_ribbon_material_swatch()
	return row

func _refresh_ribbon_material_swatch()->void:
	if is_instance_valid(host.material_picker):
		var icon:TextureRect=host.material_picker.find_child("RibbonIcon",true,false)
		if icon!=null:
			var fallback: Texture2D = host.material_picker.get_meta("studio_tool_icon",host._get_toolbar_icon("Material",Color("#55595E")))
			icon.texture=host.studio_material_thumbnails.get(host.current_material_type,fallback)
			icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.self_modulate=Color.WHITE if host.studio_material_thumbnails.has(host.current_material_type) or host.material_picker.has_meta("studio_tool_icon") else host._get_ribbon_icon_color("Material",false)

func _apply_ribbon_material(material_name:String) -> void:
	if host._is_studio_property_editing_locked() or not State.RbxlMaterialCache.NAMED_MATERIAL_ENUMS.has(material_name):return
	host.current_material_type=material_name
	host.studio_material_recent.erase(material_name)
	host.studio_material_recent.push_front(material_name)
	if host.studio_material_recent.size()>12:host.studio_material_recent.resize(12)
	_refresh_ribbon_material_swatch()
	var parts:Array=preload("res://addons/roblox_studio/studio_viewport_selection.gd").geometry(host)
	if not parts.is_empty():preload("res://addons/roblox_studio/studio_property_commands.gd").edit(host,parts,"Material",material_name)

func _open_color_selector() -> void:
	_open_part_color_editor(preload("res://addons/roblox_studio/studio_viewport_selection.gd").geometry(host))

func _create_ribbon_color_control() -> Control:
	var row:=HBoxContainer.new()
	row.name="RibbonColorControl"
	row.add_theme_constant_override("separation",0)
	host.color_picker=host._create_ribbon_button("Color",40)
	host.color_picker.name="ApplyRibbonColor"
	host.color_picker.tooltip_text="Apply current color to selection"
	host.color_picker.pressed.connect(_apply_current_ribbon_color)
	row.add_child(host.color_picker)
	var arrow:=Button.new()
	arrow.name="RibbonColorPalette"
	arrow.text="▾"
	arrow.flat=true
	arrow.custom_minimum_size=Vector2(14,0)
	arrow.tooltip_text="Choose current color"
	arrow.pressed.connect(func():_open_ribbon_color_palette(row))
	row.add_child(arrow)
	_refresh_ribbon_color_swatch()
	return row

func _refresh_ribbon_color_swatch() -> void:
	if is_instance_valid(host.color_picker):
		var icon:TextureRect=host.color_picker.find_child("RibbonIcon",true,false)
		if icon!=null:
			icon.texture=preload("res://addons/roblox_studio/studio_chrome_theme.gd").svg('<circle cx="7" cy="7" r="6" fill="#'+host.current_color.to_html(false)+'" stroke="#666" stroke-width=".6"/>')
			icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.self_modulate=Color.WHITE

func _open_ribbon_color_palette(anchor:Control) -> void:
	if host._is_studio_property_editing_locked() or host.get_node_or_null("StudioBrickColorPalette")!=null:return
	var palette:=preload("res://addons/roblox_studio/studio_brick_color_editor.gd").new()
	host.add_child(palette)
	palette.configure(host,[],true)
	palette.position=Vector2i(anchor.global_position+Vector2(0,anchor.size.y))
	palette.popup()

func _apply_current_ribbon_color() -> void:
	_apply_color_to_parts(preload("res://addons/roblox_studio/studio_viewport_selection.gd").geometry(host))

func _apply_color_to_parts(parts:Array) -> void:
	if host._is_studio_property_editing_locked():return
	var refs:Array[WeakRef]=[]
	var originals:Array[Color]=[]
	for part in parts:
		refs.append(weakref(part))
		originals.append(host._get_bobux_block_color(part,Color.WHITE))
		part.set_meta("block_color",host.current_color)
		part.set_meta("bobux_color",host.current_color)
		host._rebuild_block_material(part)
	preload("res://addons/roblox_studio/studio_color_history.gd").record(host,refs,originals,host.current_color)
	host._on_properties_filter_changed(host.properties_filter_edit.text)

func _open_part_color_editor(nodes: Array) -> void:
	if host._is_studio_property_editing_locked(): return
	var existing := host.get_node_or_null("StudioColorEditor")
	if existing != null: return
	var initial: Color = host._get_bobux_block_color(nodes[0], host.current_color) if not nodes.is_empty() else host.current_color
	var dialog := preload("res://addons/roblox_studio/studio_color_editor.gd").new()
	host.add_child(dialog)
	dialog.configure(host, nodes, initial)
	dialog.popup_centered()
