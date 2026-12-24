@tool
extends RefCounted

const REGION_PANEL = preload("res://addons/roblox_studio/terrain_region_panel.gd")
const TILES := preload("res://addons/roblox_studio/terrain_material_tiles.gd")
const VOLUME := preload("res://addons/roblox_studio/terrain_volume.gd")
const BRUSH_CONTROLS = preload("res://addons/roblox_studio/terrain_brush_controls.gd")
const BIOME_PANEL := preload("res://addons/roblox_studio/terrain_biome_editor.gd")
const COMMAND_CARDS := preload("res://addons/roblox_studio/terrain_command_cards.gd")
const CHROME = preload("res://addons/roblox_studio/studio_chrome_theme.gd")

static func build(editor, host, parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "TerrainEditorDock"
	panel.custom_minimum_size.x = 282
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#F7F7F7")
	frame.border_color = Color("#C8C8C8")
	frame.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", frame)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 2)
	panel.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "Terrain Editor"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", CHROME.TEXT)
	title.add_theme_font_size_override("font_size", 12)
	header.add_child(title)
	var close: Button = host._create_studio_icon_button("Close", "Close Terrain Editor", Vector2(26, 24))
	close.name = "CloseTerrainEditor"
	close.pressed.connect(editor.close)
	header.add_child(close)

	var tabs := TabContainer.new()
	tabs.name = "TerrainToolsets"
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	for key in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var style := CHROME.tool_style(false, key == "tab_hovered")
		style.content_margin_left = 48
		style.content_margin_right = 48
		style.content_margin_top = 4
		style.content_margin_bottom = 5
		style.border_width_bottom = 2
		style.border_color = Color("#0078D4") if key == "tab_selected" else Color("#D4D9E0")
		tabs.add_theme_stylebox_override(key, style)
	for key in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		tabs.add_theme_color_override(key, CHROME.TEXT)
	tabs.add_theme_font_size_override("font_size", 12)
	root.add_child(tabs)
	var create := _page(tabs, "Create")
	var edit := _page(tabs, "Edit")

	var create_modes := _grid(create, 3)
	var create_panels := _panels(create, editor, true)
	var generate_page: Control = create_panels[0]
	var import_page: Control = create_panels[1]
	var import_tab := _mode(editor, create_modes, "Import", "ShowTerrainImport")
	var generate_tab := _mode(editor, create_modes, "Generate", "ShowTerrainGenerate")
	_modes(editor, generate_page, import_page, generate_tab, import_tab)
	_choice(editor, create_modes, "Clear", "ClearTerrain", func() -> void:
		generate_tab.pressed.emit()
		editor.request_clear()
	)

	COMMAND_CARDS.decorate(create_modes)
	var pages := _grid(generate_page, 2)
	var climate := _mode(editor, pages, "Biomes", "ShowTerrainBiomes")
	var basic := _mode(editor, pages, "Quick Presets", "ShowTerrainQuick")
	var biomes := BIOME_PANEL.new()
	var presets := VBoxContainer.new()
	presets.name = "TerrainQuickPresets"
	presets.hide()
	generate_page.add_child(biomes)
	generate_page.add_child(presets)
	biomes.build(editor, editor.DOCK)
	_modes(editor, biomes, presets, climate, basic)
	generate_tab.pressed.connect(func() -> void: climate.pressed.emit())
	var generator := _grid(presets, 3)
	editor._preset_buttons["flat"] = _choice(editor, generator, "Flat", "", editor.select_preset.bind("flat"), true)
	editor._preset_buttons["hills"] = _choice(editor, generator, "Hills", "", editor.select_preset.bind("hills"), true)
	editor._preset_buttons["islands"] = _choice(editor, generator, "Islands", "", editor.select_preset.bind("islands"), true)
	_fields(presets, editor, [
		["Width (voxels)", "_width_spin", 8, 64, 32], ["Depth (voxels)", "_depth_spin", 8, 64, 32],
		["Max height", "_max_height_spin", 1, 16, 10], ["Seed", "_seed_spin", 0, 999999, 1],
	])
	var surface := _grid(presets, 2)
	editor._add_label(surface, "Surface")
	editor._generator_material = _material(editor, surface)
	var generate := _choice(editor, presets, "Generate", "GenerateTerrain", editor.request_generate, false, true)
	generate.tooltip_text = "Create terrain with the chosen preset and seed."
	var confirm := VBoxContainer.new()
	confirm.name = "TerrainConfirmation"
	confirm.hide()
	generate_page.add_child(confirm)
	generate_page.move_child(confirm, 1)
	editor._confirm_box = confirm
	editor._confirm_text = _note(confirm, "")
	var choices := HBoxContainer.new()
	confirm.add_child(choices)
	_choice(editor, choices, "Cancel", "CancelTerrainChange", editor.cancel_confirmation)
	editor._confirm_button = _choice(editor, choices, "Apply", "ConfirmTerrainChange", editor.confirm_change, false, true)
	_note(presets, "Generation replaces editable voxel terrain only. Parts are not changed.")
	_fields(presets, editor, [["Voxel size", "_cell_size_spin", 0.25, 16, 2]])
	editor._cell_size_spin.step = 0.05
	_choice(editor, presets, "Apply voxel size", "ApplyVoxelSize", editor.request_voxel_size)

	var tools := _grid(edit, 3)
	tools.name = "TerrainEditGrid"
	var edit_modes := _grid(edit, 2)
	var edit_panels := _panels(edit, editor, false)
	var brush_page: Control = edit_panels[0]
	var region_page: Control = edit_panels[1]
	var brush_tab := _mode(editor, edit_modes, "Brushes", "ShowTerrainBrushes")
	var region_tab := _mode(editor, edit_modes, "Region", "ShowTerrainRegion")
	_modes(editor, brush_page, region_page, brush_tab, region_tab)

	var volume := VOLUME.new()
	volume.configure(editor, editor.DOCK, tools, edit_panels, [brush_tab, region_tab])
	COMMAND_CARDS.decorate(tools)
	edit.add_child(volume)
	var brush := _grid(brush_page, 2)
	editor._add_label(brush, "Mode")
	editor._brush_mode_option = _option(editor, brush, ["Add", "Subtract"], "BrushMode")
	editor._add_label(brush, "Shape")
	editor._brush_shape = _option(editor, brush, ["Sphere", "Cube", "Cylinder"], "BrushShape")
	var paint := _grid(brush_page, 2)
	editor._add_label(paint, "Material")
	editor._material_option = _material(editor, paint)
	editor._add_label(paint, "Paint mode")
	editor._paint_mode_option = _option(editor, paint, ["Paint", "Replace"], "PaintMode")
	editor._add_label(paint, "Replace from")
	editor._replace_from = _material(editor, paint)
	editor._replace_from.name = "ReplaceFrom"
	editor._replace_from.disabled = true
	editor._guide = BRUSH_CONTROLS.new()
	brush_page.add_child(editor._guide)
	editor._guide.configure(editor, editor.DOCK)
	var tiles := TILES.new()
	brush_page.add_child(tiles)
	tiles.configure(editor,"BrushTile",editor._material_option)
	var other := _grid(brush_page, 2)
	editor._add_action(other, "Box Stamp", "fill")
	_choice(editor, other, "Stop Brush", "StopTerrainBrush", editor.deactivate)
	editor._guide.attach(tiles, _note(brush_page, ""))

	var status := _note(root, "")
	status.name = "TerrainStatus"
	editor._status_label = status
	tabs.tab_changed.connect(editor.on_tab_changed)
	parent.add_child(panel)
	parent.move_child(panel, 0)
	return panel


static func _panels(parent: Control, editor, is_import: bool) -> Array:
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 6)
	parent.add_child(main)
	var region := REGION_PANEL.new()
	region.hide()
	region.configure(editor, editor.DOCK, is_import)
	parent.add_child(region)
	return [main, region]


static func _mode(editor, parent: Control, title: String, node_name: String) -> Button:
	return _choice(editor, parent, title, node_name, Callable(), true)


static func _modes(editor, main: Control, extra: Control, first: Button, second: Button) -> void:
	first.set_pressed_no_signal(true)
	first.pressed.connect(_switch.bind(editor, main, extra, first, second))
	second.pressed.connect(_switch.bind(editor, extra, main, second, first))


static func _switch(editor, page: Control, other: Control, active: Button, inactive: Button) -> void:
	editor.deactivate()
	editor.cancel_confirmation()
	inactive.set_pressed_no_signal(false)
	active.set_pressed_no_signal(true)
	other.hide()
	page.show()
	editor._update_status("Ready")


static func _page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 6)
	scroll.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)
	return root


static func _grid(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	return grid


static func _fields(parent: Control, editor, specs: Array) -> void:
	var grid := _grid(parent, 2)
	for spec in specs:
		editor._add_label(grid, str(spec[0]))
		var spin: SpinBox = editor._make_generator_spin(spec[2], spec[3], spec[4])
		spin.name = str(spec[1]).trim_prefix("_")
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		editor.set(spec[1], spin)
		grid.add_child(spin)


static func _option(editor, parent: Control, labels: Array, node_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	for label in labels:
		option.add_item(str(label))
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor._style_field(option)
	parent.add_child(option)
	return option


static func _material(editor, parent: Control) -> OptionButton:
	var option := _option(editor, parent, [], "TerrainMaterial")
	option.fit_to_longest_item = false
	option.clip_text = true
	option.custom_minimum_size.x = 74
	for item in editor.MATERIALS:
		var swatch := Image.create_empty(14, 14, false, Image.FORMAT_RGBA8)
		swatch.fill(item.color)
		option.add_icon_item(ImageTexture.create_from_image(swatch), str(item.name))
	option.select(0)
	return option


static func _choice(editor, parent: Control, title: String, node_name: String, action: Callable, toggle: bool = false, accent: bool = false) -> Button:
	var button := Button.new()
	if not node_name.is_empty():
		button.name = node_name
	button.text = title
	button.toggle_mode = toggle
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 25
	editor._style_button(button, accent)
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


static func _note(parent: Control, message: String) -> Label:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color("#5F6368"))
	parent.add_child(label)
	return label
