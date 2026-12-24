extends "res://scripts/place_editor/studio/controller.gd"

const ScriptTitle := preload("res://addons/roblox_studio/studio_script_title.gd")

func _build_viewport_document_header(parent: VBoxContainer) -> void:
	var background := PanelContainer.new()
	background.name = "DocumentTabsPanel"
	background.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F1F2F4"), Color("#D4D8DD"), 0))
	parent.add_child(background)
	var header := HBoxContainer.new()
	host.document_tabs_container = header
	header.name = "DocumentTabs"
	header.custom_minimum_size = Vector2(0, 30)
	header.add_theme_constant_override("separation", 2)
	background.add_child(header)
	var tab := Button.new()
	host.document_tab_button = tab
	tab.text = "%s" % host.current_map_name
	tab.custom_minimum_size = Vector2(154, 28)
	tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	host._style_white_button(tab)
	tab.pressed.connect(_show_viewport_document)
	header.add_child(tab)
	var spacer := Control.new()
	host.document_tab_spacer = spacer
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_refresh_document_tab_styles()

func _show_viewport_document() -> void:
	host.active_document_script_id = 0
	if host._script_focus_mode:
		host._set_script_focus_mode(false)
	if host.script_editor_tabs != null:
		host.script_editor_tabs.visible = false
	if _is_script_editor_floating() and is_instance_valid(host.script_editor_window):
		host.script_editor_window.hide()
	if host.viewport_frame_panel != null:
		host.viewport_frame_panel.visible = true
	if host.terrain_editor_slot != null:
		host.terrain_editor_slot.show()
	if host.viewport_container_node != null:
		host.viewport_container_node.visible = true
	_refresh_document_tab_styles()
	if host.viewport_container_node != null:
		host.viewport_container_node.call_deferred("grab_focus")

func _show_script_document(instance_id: int) -> void:
	if not host.open_scripts.has(instance_id) or not is_instance_valid(host.open_scripts[instance_id]):
		return
	host.active_document_script_id = instance_id
	var floating := _is_script_editor_floating()
	if host.viewport_frame_panel != null:
		host.viewport_frame_panel.visible = floating
	if host.terrain_editor_slot != null:
		host.terrain_editor_slot.visible = floating
	if not floating and host.roblox_terrain_editor != null:
		host.roblox_terrain_editor.deactivate()
	if host.viewport_container_node != null:
		host.viewport_container_node.visible = floating
	host.script_editor_tabs.visible = true
	var index := host.script_editor_tabs.get_tab_idx_from_control(host.open_scripts[instance_id])
	if index >= 0:
		host.script_editor_tabs.current_tab = index
	if floating and is_instance_valid(host.script_editor_window):
		host.script_editor_window.title = ScriptTitle.window(host.open_scripts[instance_id])
		host.script_editor_window.show()
	_refresh_document_tab_styles()

func _is_script_editor_floating() -> bool:
	return host.script_editor_tabs != null and host.script_editor_window_content != null and host.script_editor_tabs.get_parent() == host.script_editor_window_content

func _toggle_script_editor_window() -> void:
	if _is_script_editor_floating():
		_dock_script_editor_window()
	else:
		_float_script_editor_window()

func _float_script_editor_window() -> void:
	if host.script_editor_tabs == null or host.script_editor_home == null or host.script_editor_tabs.get_child_count() == 0:
		return
	if host.script_editor_window == null or not is_instance_valid(host.script_editor_window):
		host.script_editor_window = Window.new()
		host.script_editor_window.name = "LuauScriptEditorWindow"
		host.script_editor_window.title = "Luau Editor"
		host.script_editor_window.min_size = Vector2i(760, 500)
		host.script_editor_window.unresizable = false
		host.script_editor_window.close_requested.connect(_dock_script_editor_window)
		host.add_child(host.script_editor_window)
		var surface := PanelContainer.new()
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		surface.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#FFFFFF"), Color("#D4D8DD"), 1))
		host.script_editor_window.add_child(surface)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 8)
		margin.add_theme_constant_override("margin_bottom", 8)
		surface.add_child(margin)
		host.script_editor_window_content = margin
	var current_parent := host.script_editor_tabs.get_parent()
	if current_parent != host.script_editor_window_content:
		if current_parent != null:
			current_parent.remove_child(host.script_editor_tabs)
		host.script_editor_window_content.add_child(host.script_editor_tabs)
	host.script_editor_tabs.visible = true
	host.viewport_frame_panel.visible = true
	if host.terrain_editor_slot != null:
		host.terrain_editor_slot.show()
	host.viewport_container_node.visible = true
	for instance_id in host.open_scripts:
		var tab_root := host.open_scripts[instance_id] as Node
		var toggle_button := tab_root.find_child("FloatScriptEditorButton", true, false) as Button if is_instance_valid(tab_root) else null
		if toggle_button != null:
			toggle_button.text = "Встроить окно"
			toggle_button.tooltip_text = "Вернуть редактор в основное окно Studio"
	_refresh_script_editor_window_title()
	host.script_editor_window.popup_centered_ratio(0.9)

func _dock_script_editor_window() -> void:
	if host.script_editor_tabs == null or host.script_editor_home == null:
		if is_instance_valid(host.script_editor_window):
			host.script_editor_window.hide()
		return
	if host.script_editor_tabs.get_parent() != host.script_editor_home:
		var current_parent := host.script_editor_tabs.get_parent()
		if current_parent != null:
			current_parent.remove_child(host.script_editor_tabs)
		host.script_editor_home.add_child(host.script_editor_tabs)
	if is_instance_valid(host.script_editor_window):
		host.script_editor_window.hide()
	for instance_id in host.open_scripts:
		var tab_root := host.open_scripts[instance_id] as Node
		var toggle_button := tab_root.find_child("FloatScriptEditorButton", true, false) as Button if is_instance_valid(tab_root) else null
		if toggle_button != null:
			toggle_button.text = "Отдельное окно"
			toggle_button.tooltip_text = "Открыть редактор в отдельном изменяемом окне"
	if host.active_document_script_id != 0 and host.open_scripts.has(host.active_document_script_id):
		_show_script_document(host.active_document_script_id)

func _refresh_script_editor_window_title() -> void:
	if not is_instance_valid(host.script_editor_window):
		return
	if host.active_document_script_id != 0 and host.open_scripts.has(host.active_document_script_id):
		host.script_editor_window.title = ScriptTitle.window(host.open_scripts[host.active_document_script_id])
	else:
		host.script_editor_window.title = "Luau Editor"

func _ensure_script_document_button(script_node: Node) -> Button:
	var instance_id := script_node.get_instance_id()
	if host.script_document_buttons.has(instance_id) and is_instance_valid(host.script_document_buttons[instance_id]):
		return host.script_document_buttons[instance_id] as Button
	if host.document_tabs_container == null:
		return null
	var button := Button.new()
	button.name = "Document_%d" % instance_id
	button.text = ScriptTitle.caption(script_node)
	button.tooltip_text = "%s (%s)" % [script_node.name, str(script_node.get_meta("script_type", "Script"))]
	button.custom_minimum_size = Vector2(138, 28)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(_show_script_document.bind(instance_id))
	host.document_tabs_container.add_child(button)
	if host.document_tab_spacer != null:
		host.document_tabs_container.move_child(button, host.document_tab_spacer.get_index())
	host.script_document_buttons[instance_id] = button
	_refresh_document_tab_styles()
	return button

func _refresh_document_tab_styles() -> void:
	if host.document_tab_button != null:
		_style_document_tab_button(host.document_tab_button, host.active_document_script_id == 0)
	for id_variant in host.script_document_buttons.keys():
		var id := int(id_variant)
		var button := host.script_document_buttons[id] as Button
		if button != null and is_instance_valid(button):
			_style_document_tab_button(button, id == host.active_document_script_id)
	if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.has_method("reveal_active_tab"):
		host.studio_layout_state.reveal_active_tab()

func _style_document_tab_button(button: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#FFFFFF") if active else Color("#ECEDEF")
	normal.border_color = Color("#C9CDD2")
	normal.border_width_right = 1
	normal.border_width_bottom = 0 if active else 1
	normal.corner_radius_top_left = 4
	normal.corner_radius_top_right = 4
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#F7FAFC")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", normal)
	button.add_theme_color_override("font_color", Color("#202124"))
	button.add_theme_font_size_override("font_size", 12)

func _refresh_studio_title_text() -> void:
	if is_instance_valid(host.main_container):
		var title := host.main_container.find_child("StudioPlaceTitle", true, false) as Label
		if title: title.text = host.current_map_name
	if is_instance_valid(host.data_model): host.data_model.set_meta("Name",host.current_map_name)
	if host.document_tab_button != null and is_instance_valid(host.document_tab_button):
		host.document_tab_button.text = host.current_map_name
		if is_instance_valid(host.studio_layout_state):
			preload("res://addons/roblox_studio/studio_desktop_chrome.gd").size_document(host.document_tab_button)

func _sync_script_document_name(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_in_group("bobux_scripts"):
		return
	var instance_id := node.get_instance_id()
	var tab_root := host.open_scripts.get(instance_id, null) as Control
	var code_edit: CodeEdit = host._find_code_edit(tab_root) if is_instance_valid(tab_root) else null
	var dirty: bool = host._script_editor_has_unsaved_changes(code_edit) if is_instance_valid(code_edit) else false
	if is_instance_valid(tab_root):
		tab_root.name = node.name
	var document_button := host.script_document_buttons.get(instance_id, null) as Button
	if is_instance_valid(document_button):
		document_button.text = ScriptTitle.caption(node, dirty)
		document_button.tooltip_text = "%s (%s)" % [node.name, str(node.get_meta("script_type", "Script"))]
	if host.active_document_script_id == instance_id:
		_refresh_script_editor_window_title()

func _close_script_documents_under(root_node: Node) -> void:
	if not is_instance_valid(root_node):
		return
	var pending: Array[Node] = [root_node]
	while not pending.is_empty():
		var node: Node = pending.pop_back() as Node
		if not is_instance_valid(node):
			continue
		if node.is_in_group("bobux_scripts"):
			var instance_id: int = node.get_instance_id()
			var tab_root := host.open_scripts.get(instance_id, null) as Control
			var code_edit: CodeEdit = host._find_code_edit(tab_root) if is_instance_valid(tab_root) else null
			if is_instance_valid(code_edit):
				host._close_script_tab(code_edit, false)
			else:
				host.open_scripts.erase(instance_id)
				var document_button := host.script_document_buttons.get(instance_id, null) as Button
				if is_instance_valid(document_button):
					document_button.queue_free()
				host.script_document_buttons.erase(instance_id)
				if host.active_document_script_id == instance_id:
					_show_viewport_document()
		pending.append_array(node.get_children())
