extends "res://scripts/place_editor/studio/controller.gd"

func _build_main_white_layout() -> void:
	host.viewport_container_node = host.get_node_or_null("SubViewportContainer")
	if host.viewport_container_node:
		host.remove_child(host.viewport_container_node)

	host.main_container = VBoxContainer.new()
	host.main_container.name = "StudioRoot"
	host.main_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.main_container.add_theme_constant_override("separation", 0)
	host.add_child(host.main_container)

	host._build_studio_menu_bar()
	host._build_toolbar_white()

	var split_main := HSplitContainer.new()
	split_main.name = "MainSplit"
	split_main.add_theme_constant_override("separation", 6)
	split_main.add_theme_constant_override("minimum_grab_thickness", 12)
	split_main.touch_dragger_enabled = host._is_mobile_studio_runtime()
	split_main.dragger_visibility = SplitContainer.DRAGGER_VISIBLE
	split_main.add_theme_constant_override("autohide", 0)
	var main_split_bar := StyleBoxFlat.new()
	main_split_bar.bg_color = Color("#D8DDE3")
	split_main.add_theme_stylebox_override("split_bar_background", main_split_bar)
	split_main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.main_container.add_child(split_main)

	host.toolbox_dock_panel = host._build_toolbox_dock()
	host.toolbox_dock_panel.custom_minimum_size = Vector2(220, 0)
	host.toolbox_dock_panel.size_flags_stretch_ratio = 1.0
	split_main.add_child(host.toolbox_dock_panel)
	host.toolbox_dock_panel.visible = false

	var workspace_and_docks := HSplitContainer.new()
	workspace_and_docks.name = "WorkspaceAndDocksSplit"
	workspace_and_docks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_and_docks.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace_and_docks.size_flags_stretch_ratio = 4.2
	workspace_and_docks.add_theme_constant_override("separation", 6)
	workspace_and_docks.add_theme_constant_override("minimum_grab_thickness", 12)
	workspace_and_docks.touch_dragger_enabled = host._is_mobile_studio_runtime()
	workspace_and_docks.dragger_visibility = SplitContainer.DRAGGER_VISIBLE
	workspace_and_docks.drag_nested_intersections = true
	workspace_and_docks.add_theme_constant_override("autohide", 0)
	workspace_and_docks.add_theme_stylebox_override("split_bar_background", main_split_bar)
	split_main.add_child(workspace_and_docks)

	var center_split := VBoxContainer.new()
	center_split.name = "ViewportColumn"
	center_split.custom_minimum_size = Vector2(360, 0)
	center_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_split.size_flags_stretch_ratio = 3.2
	center_split.add_theme_constant_override("separation", 0)
	workspace_and_docks.add_child(center_split)

	host._build_viewport_document_header(center_split)

	host.terrain_editor_slot = HBoxContainer.new()
	host.terrain_editor_slot.name = "ViewportWithTerrainDock"
	host.terrain_editor_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.terrain_editor_slot.add_theme_constant_override("separation", 4)
	center_split.add_child(host.terrain_editor_slot)
	host.viewport_frame_panel = PanelContainer.new()
	host.viewport_frame_panel.name = "ViewportContainer"
	host.viewport_frame_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.viewport_frame_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.viewport_frame_panel.clip_contents = true
	host.viewport_frame_panel.add_theme_stylebox_override("panel", _studio_panel_style(Color("#888888"), Color("#B7B7B7"), 1))
	host.terrain_editor_slot.add_child(host.viewport_frame_panel)


	if host.viewport_container_node:
		host.viewport_container_node.mouse_filter = Control.MOUSE_FILTER_STOP
		host.viewport_container_node.focus_mode = Control.FOCUS_CLICK
		host.viewport_container_node.clip_contents = true
		host.viewport_container_node.stretch = true
		host.viewport_container_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host.viewport_container_node.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if not host.viewport_container_node.gui_input.is_connected(host._on_studio_viewport_gui_input):
			host.viewport_container_node.gui_input.connect(host._on_studio_viewport_gui_input)
		host.viewport_frame_panel.add_child(host.viewport_container_node)
		host.viewport_container_node.call_deferred("grab_focus")

	host.script_editor_tabs = TabContainer.new()
	host.script_editor_tabs.name = "ScriptEditorTabs"
	host.script_editor_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.script_editor_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.script_editor_tabs.tabs_visible = false
	host.script_editor_tabs.visible = false
	center_split.add_child(host.script_editor_tabs)
	host.script_editor_home = center_split

	host.right_side = VSplitContainer.new()
	host.right_side.name = "RightDockSplit"
	host.right_side.custom_minimum_size = Vector2(250, 0)
	host.right_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.right_side.size_flags_stretch_ratio = 1.0
	host.right_side.add_theme_constant_override("separation", 6)
	host.right_side.add_theme_constant_override("minimum_grab_thickness", 12)
	host.right_side.touch_dragger_enabled = host._is_mobile_studio_runtime()
	host.right_side.dragger_visibility = SplitContainer.DRAGGER_VISIBLE
	host.right_side.drag_nested_intersections = true
	host.right_side.add_theme_constant_override("autohide", 0)
	host.right_side.add_theme_stylebox_override("split_bar_background", main_split_bar)
	workspace_and_docks.add_child(host.right_side)
	host.explorer_dock_panel = host._build_explorer_dock()
	host.explorer_dock_panel.custom_minimum_size = Vector2(250, 220)
	host.right_side.add_child(host.explorer_dock_panel)
	host.properties_dock_panel = PanelContainer.new()
	host.properties_dock_panel.name = "PropertiesPanel"
	host.properties_dock_panel.custom_minimum_size = Vector2(250, 180)
	host.properties_dock_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.properties_dock_panel.add_theme_stylebox_override("panel", _studio_panel_style(Color("#F7F7F7"), Color("#C8C8C8"), 1))
	host.right_side.add_child(host.properties_dock_panel)
	var right_inspector_panel := _build_properties_dock(host.properties_dock_panel)
	host.right_side.set_deferred("split_offsets", PackedInt32Array([0]))

	if right_inspector_panel != null:
		host.inspector_panel = right_inspector_panel

	host._build_command_bar()
	host._build_selection_overlay()
	host._ensure_studio_grid()

func _setup_studio_layout() -> void:
	if host._is_mobile_studio_runtime(): return
	host.studio_layout_state = preload("res://addons/roblox_studio/studio_layout_state.gd").new()
	host.add_child(host.studio_layout_state)
	var preferences_path := host.studio_layout_path
	if DisplayServer.get_name() == "headless" and preferences_path == "user://studio/layout-v1.json": preferences_path = ""
	host.studio_layout_state.configure(host, preferences_path)

func _build_properties_dock(parent: Control) -> VBoxContainer:
	var properties_root := VBoxContainer.new()
	properties_root.name = "Properties"
	properties_root.add_theme_constant_override("separation", 0)
	parent.add_child(properties_root)
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 28)
	header.add_theme_constant_override("separation", 4)
	properties_root.add_child(header)
	host.properties_title_label = Label.new()
	host.properties_title_label.text = "Properties"
	host.properties_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.properties_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.properties_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.properties_title_label.add_theme_font_size_override("font_size", 12)
	host.properties_title_label.add_theme_color_override("font_color", Color("#333333"))
	header.add_child(host.properties_title_label)
	_add_dock_float_button(header, "properties")
	var close_btn: Button = host._create_studio_icon_button("Close", "Close Properties", Vector2(26, 24))
	close_btn.pressed.connect(_set_tool_window_visible.bind("properties", false))
	header.add_child(close_btn)
	host.properties_filter_edit = LineEdit.new()
	host.properties_filter_edit.name = "PropertiesFilter"
	host.properties_filter_edit.placeholder_text = "Filter Properties (Ctrl+Shift+P)"
	host.properties_filter_edit.custom_minimum_size = Vector2(0, 26)
	host.properties_filter_edit.add_theme_font_size_override("font_size", 11)
	host.properties_filter_edit.add_theme_color_override("font_color", Color("#333333"))
	host.properties_filter_edit.add_theme_color_override("font_placeholder_color", Color("#858585"))
	host.properties_filter_edit.add_theme_stylebox_override("normal", _studio_line_edit_style())
	host.properties_filter_edit.text_changed.connect(host._on_properties_filter_changed)
	properties_root.add_child(host.properties_filter_edit)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	properties_root.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.name = "PropertiesContent"
	panel.add_theme_constant_override("separation", 4)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)
	return panel

func _studio_panel_style(fill: Color, border: Color, border_width: int = 1, radius: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style

func _studio_line_edit_style() -> StyleBoxFlat:
	var style := _studio_panel_style(Color.WHITE, Color("#CCCCCC"), 1)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

func _add_dock_float_button(header: HBoxContainer, key: String) -> void:
	if host._is_mobile_studio_runtime(): return
	var button := Button.new()
	button.name = "FloatDockButton"
	button.text = "↗"
	button.flat = true
	button.add_theme_font_size_override("font_size", 12)
	button.tooltip_text = "Float " + key.capitalize()
	button.custom_minimum_size = Vector2(26, 24)
	button.add_theme_color_override("font_color", Color("#333333"))
	button.pressed.connect(_toggle_floating_dock.bind(key))
	header.add_child(button)

func _toggle_floating_dock(key: String) -> void:
	if is_instance_valid(host.studio_layout_state): host.studio_layout_state.docks.toggle(key)

func _set_tool_window_visible(window_name: String, visible: bool) -> void:
	if host._script_focus_mode and window_name in ["explorer", "properties", "toolbox"]:
		host._set_script_focus_mode(false)
	match window_name:
		"properties":
			if host.properties_dock_panel:
				host.properties_dock_panel.visible = visible
		"explorer":
			if host.explorer_dock_panel:
				host.explorer_dock_panel.visible = visible
		"toolbox":
			if host.toolbox_dock_panel:
				host.toolbox_dock_panel.visible = visible
			if visible and host.toolbox_content_tabs != null:
				host.toolbox_content_tabs.current_tab = 0
	if is_instance_valid(host.studio_layout_state): host.studio_layout_state.changed()
	if host._is_mobile_studio_runtime():
		if window_name == "toolbox" and visible and host.right_side != null:
			host.right_side.visible = false
		elif window_name in ["properties", "explorer"]:
			if visible and host.toolbox_dock_panel != null:
				host.toolbox_dock_panel.visible = false
			if host.right_side != null:
				host.right_side.visible = (
					(host.explorer_dock_panel != null and host.explorer_dock_panel.visible)
					or (host.properties_dock_panel != null and host.properties_dock_panel.visible)
				)

func _toggle_tool_window(window_name: String) -> void:
	if host._script_focus_mode and window_name in ["explorer", "properties", "toolbox"]:
		_set_tool_window_visible(window_name, true)
		return
	if window_name == "toolbox" and host.toolbox_content_tabs != null and host.toolbox_content_tabs.current_tab != 0:
		_set_tool_window_visible("toolbox", true)
		return
	if host._is_mobile_studio_runtime() and window_name in ["properties", "explorer", "toolbox"]:
		host._toggle_mobile_studio_panel(window_name)
		return
	match window_name:
		"properties":
			if host.properties_dock_panel:
				host.properties_dock_panel.visible = not host.properties_dock_panel.visible
		"explorer":
			if host.explorer_dock_panel:
				host.explorer_dock_panel.visible = not host.explorer_dock_panel.visible
		"toolbox":
			if host.toolbox_dock_panel:
				host.toolbox_dock_panel.visible = not host.toolbox_dock_panel.visible
		"assets":
			host._open_assets_dialog()
	if is_instance_valid(host.studio_layout_state): host.studio_layout_state.changed()
