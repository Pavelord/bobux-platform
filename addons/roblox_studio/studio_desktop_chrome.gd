extends RefCounted
## Desktop-only metrics live here. The touch editor keeps its own controls
## and hit targets. Restyle the existing controls, never mirror their state.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const Glyph := preload("res://addons/roblox_studio/studio_tool_glyphs.gd")
const INK := Color("#34373B")
const FILL := Color("#F7F7F8")
const BAND := Color("#ECEDEF")
const DIVIDER := Color("#CFD2D6")
const SELECTION := Color("#DBDEE2")

static func surface(color: Color, radius: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(0)
	return style

static func install(host: Node, bar: Node) -> void:
	var scale := preload("res://addons/roblox_studio/studio_desktop_scale.gd").new()
	scale.name = "EditorScale"
	host.add_child(scale)
	scale.configure(host)
	var menu: PanelContainer = host.main_container.get_node("MenuBar")
	menu.add_theme_stylebox_override("panel", surface(FILL))
	menu.custom_minimum_size.y = 32
	var menu_row: HBoxContainer = menu.get_child(0)
	menu_row.add_theme_constant_override("separation", 0)
	for item in menu_row.get_children():
		if item is MenuButton:
			item.add_theme_font_size_override("font_size", 12)
			item.add_theme_color_override("font_color", INK)
	var native_ribbon: PanelContainer = bar.ribbon
	var panel := surface(FILL)
	panel.border_width_bottom = 1
	panel.border_color = DIVIDER
	panel.content_margin_left = 6
	panel.content_margin_right = 6
	native_ribbon.add_theme_stylebox_override("panel",panel)
	var tabs: HBoxContainer = native_ribbon.find_child("RibbonTabs",true,false)
	tabs.custom_minimum_size.y = 37
	tabs.add_theme_constant_override("separation", 2)
	native_ribbon.tabs_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Keep the toolbar a single band even when the arrow buttons scroll it.
	native_ribbon.tools_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	native_ribbon.tools_scroll.follow_focus = true
	native_ribbon.tools.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for arrow: Button in [native_ribbon.previous,native_ribbon.next]:
		arrow.icon = bar.icons.previous if arrow == native_ribbon.previous else bar.icons.next
		arrow.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		arrow.text = ""
		arrow.add_theme_color_override("icon_disabled_color",Color(1,1,1,.28))
	_style_test(host)
	var assistant := Button.new()
	bar.assistant = assistant
	assistant.name = "OpenAssistant"
	assistant.icon = Chrome.svg('<path d="M7 1L8.7 5.3 13 7 8.7 8.7 7 13 5.3 8.7 1 7 5.3 5.3Z" fill="#466ABA"/><path d="M11 1v3m-1.5-1.5h3" stroke="#466ABA" stroke-width="1.3"/>')
	assistant.flat = true
	assistant.toggle_mode = true
	assistant.add_theme_stylebox_override("pressed",surface(SELECTION,5))
	assistant.add_theme_stylebox_override("hover_pressed",surface(Color("#CDD2D8"),5))
	assistant.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	assistant.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	assistant.custom_minimum_size = Vector2(30,28)
	assistant.tooltip_text = "Assistant · Bobux AI"
	assistant.pressed.connect(host._show_studio_ai_window)
	tabs.add_child(assistant)
	# Keep quick dock shortcuts even when Home is not the selected tab.
	for key in ["explorer","properties","toolbox"]:
		var button: Button = bar.buttons[key]
		button.reparent(tabs,false)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.custom_minimum_size = Vector2(28,28)
		button.add_theme_stylebox_override("pressed",surface(SELECTION,5))
		button.add_theme_stylebox_override("hover_pressed",surface(Color("#CDD2D8"),5))
	_style_workspace(host,bar)
	preload("res://addons/roblox_studio/studio_desktop_assistant.gd").install(host)

static func _style_workspace(host: Node, bar: Node) -> void:
	for split: SplitContainer in bar.layout.splits.values():
		split.dragger_visibility = SplitContainer.DRAGGER_HIDDEN
		# DRAGGER_HIDDEN suppresses painting but reserves the theme icon's
		# width. Remove that invisible width; retain the full mouse target.
		# HSplitContainer/VSplitContainer use grabber, not the h_/v_ icons
		# belonging to SplitContainer with switchable orientation.
		split.add_theme_icon_override("grabber", ImageTexture.new())
		split.add_theme_constant_override("separation",3)
		split.add_theme_constant_override("minimum_grab_thickness",12)
		split.add_theme_stylebox_override("split_bar_background",surface(BAND))
	var document_panel: PanelContainer = host.main_container.find_child("DocumentTabsPanel",true,false)
	document_panel.add_theme_stylebox_override("panel", surface(BAND))
	host.document_tabs_container.custom_minimum_size.y = 26
	host.document_tab_button.custom_minimum_size.y = 26
	size_document(host.document_tab_button)
	var frame := surface(BAND)
	frame.content_margin_left = 3
	frame.content_margin_top = 1
	frame.content_margin_right = 4
	frame.content_margin_bottom = 4
	host.viewport_frame_panel.add_theme_stylebox_override("panel", frame)
	for dock: PanelContainer in [host.explorer_dock_panel,host.properties_dock_panel]:
		var edge := surface(Color.WHITE)
		edge.border_color = DIVIDER
		edge.set_border_width_all(1)
		edge.set_content_margin_all(1)
		dock.add_theme_stylebox_override("panel",edge)
	var inspector_scroll: ScrollContainer = host.inspector_panel.get_parent()
	_style_scroll(inspector_scroll.get_v_scroll_bar())
	# Tree keeps its scroll bars as internal children (not a ScrollContainer).
	for child in host.explorer_tree.get_children(true):
		if child is VScrollBar: _style_scroll(child)
	host.explorer_tree.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	host.explorer_tree.add_theme_stylebox_override("cursor",StyleBoxEmpty.new())
	host.explorer_tree.add_theme_stylebox_override("cursor_unfocused",StyleBoxEmpty.new())
	host.explorer_tree.add_theme_constant_override("item_margin",16)
	_explorer_search(host, bar)
	host.properties_filter_edit.custom_minimum_size.y = 25
	host.properties_filter_edit.add_theme_font_size_override("font_size",12)
	host.properties_filter_edit.add_theme_icon_override("clear",host.explorer_search_edit.get_theme_icon("clear"))
	host.inspector_panel.add_theme_constant_override("separation",1)
	preload("res://addons/roblox_studio/studio_desktop_footer.gd").install(host)

# Keep the entire 25px band clickable. The inset pill is 21px high at
# desktop scale, and the same history menu shares the clear button's slot.
static func _explorer_search(host: Node, bar: Node) -> void:
	var field: LineEdit = host.explorer_search_edit
	var row: HBoxContainer = field.get_parent()
	var history: MenuButton = bar.search.presets
	var more: Button = row.get_node("ExplorerOptions")
	row.add_theme_constant_override("separation", 1)
	var inset := Control.new()
	inset.custom_minimum_size.x = 2
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(inset)
	row.move_child(inset, 0)
	more.custom_minimum_size.x = 28
	field.custom_minimum_size.y = 25
	field.add_theme_font_size_override("font_size", 12)
	field.add_theme_icon_override("clear", Chrome.svg('<path d="M4 4l6 6M10 4l-6 6" stroke="#59616E" stroke-width="1.6"/>'))

	var normal := field.get_theme_stylebox("normal")
	var active := field.get_theme_stylebox("focus")
	var pill := Panel.new()
	pill.name = "ExplorerSearchPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.show_behind_parent = true
	field.add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pill.offset_top = 2
	pill.offset_bottom = -2
	pill.add_theme_stylebox_override("panel", active if field.has_focus() else normal)
	field.focus_entered.connect(pill.add_theme_stylebox_override.bind("panel", active))
	field.focus_exited.connect(pill.add_theme_stylebox_override.bind("panel", normal))
	var content := StyleBoxEmpty.new()
	content.content_margin_left = 23
	content.content_margin_right = 6
	content.content_margin_top = 2
	content.content_margin_bottom = 2
	for key in ["normal", "focus"]: field.add_theme_stylebox_override(key, content)

	var glass := TextureRect.new()
	glass.name = "ExplorerSearchGlass"
	glass.texture = Chrome.svg('<g fill="none" stroke="#606773" stroke-width="1.4"><circle cx="5.6" cy="5.6" r="4.1"/><path d="M8.6 8.6l4 4"/></g>')
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(glass)
	glass.position = Vector2(5, 5)
	glass.size = Vector2(14, 14)

	# LineEdit reserves the right icon's width and replaces it with its own
	# clear affordance while typing. The overlay supplies only the menu hit area.
	field.right_icon = history.icon
	history.icon = null
	history.reparent(field, false)
	history.flat = true
	history.add_theme_font_size_override("font_size", 12)
	history.custom_minimum_size = Vector2(26, 21)
	history.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	for key in ["hover", "pressed", "hover_pressed"]:
		history.add_theme_stylebox_override(key, surface(Color(0.2, 0.4, 0.7, 0.12), 10))
	history.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	history.offset_left = -26
	history.offset_right = 0
	history.offset_top = 2
	history.offset_bottom = -2
	history.visible = field.text.is_empty()
	field.text_changed.connect(func(value: String): history.visible = value.is_empty())
	# Inserting an object may clear the filter without emitting text_changed.
	host.roblox_explorer.search_updated.connect(func(): history.visible = field.text.is_empty())

static func size_document(tab: Button) -> void:
	var width := tab.get_theme_font("font").get_string_size(tab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	tab.custom_minimum_size.x = clampf(width+42,108,288)

static func _style_scroll(scroll: VScrollBar) -> void:
	var rail := surface(Color("#F8F9FA"))
	rail.content_margin_left = 4
	rail.content_margin_right = 4
	scroll.add_theme_stylebox_override("scroll",rail)
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		var thumb := surface(Color("#BDC2C9") if state=="grabber" else Color("#9299A2"),4)
		thumb.content_margin_left = 3
		thumb.content_margin_right = 3
		scroll.add_theme_stylebox_override(state,thumb)

static func _style_test(host: Node) -> void:
	var controls: HBoxContainer = host.main_container.find_child("TestControls",true,false)
	controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	controls.add_theme_constant_override("separation",1)
	var mode: OptionButton = controls.get_node("TestMode")
	var base := surface(Color("#EAEBED"),6)
	base.content_margin_left = 10
	base.content_margin_right = 5
	mode.custom_minimum_size = Vector2(96,28)
	mode.add_theme_stylebox_override("normal",base)
	mode.add_theme_stylebox_override("hover",base)
	mode.add_theme_font_size_override("font_size",12)
	mode.add_theme_icon_override("arrow",chevron())
	for key in host.studio_test_control_buttons:
		var action: Button = host.studio_test_control_buttons[key]
		action.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.custom_minimum_size = Vector2(28,28)
		action.icon = Glyph.texture(host,key)
		action.add_theme_constant_override("icon_max_width",17)
		for state in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:
			action.add_theme_color_override(state,Color.WHITE)
		action.add_theme_color_override("icon_disabled_color",Color(1,1,1,.37))

static func chevron() -> Texture2D:
	return Chrome.svg('<path d="m3.5 5.5 3.5 3.5 3.5-3.5" stroke="#484D56" stroke-width="1.5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
