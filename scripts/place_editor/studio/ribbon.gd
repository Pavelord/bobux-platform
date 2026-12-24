extends "res://scripts/place_editor/studio/controller.gd"

const Catalog := preload("res://addons/roblox_studio/studio_ribbon_catalog.gd")
const ModelPivot := preload("res://addons/roblox_studio/studio_model_pivot.gd")

var _part_flag_buttons := {}
var group_button: Button
var pivot_reset_button: Button
var pivot_position_button: Button
var part_key := ""
var _snap_controls: VBoxContainer

func _build_toolbar_white() -> void:
	var toolbar_container := preload("res://addons/roblox_studio/studio_ribbon_bar.gd").new()
	host.main_container.add_child(toolbar_container)
	_build_ribbon_tabs(toolbar_container.tabs_host)
	host.ribbon_tools_container = toolbar_container.tools
	Catalog.build(self, "Home")
	_refresh_toolbar_states()

func _clear_ribbon_tools() -> void:
	State.StudioJoint.cancel_pick(host)
	if host.ribbon_tools_container == null:
		return
	# These are the editor's live snapping settings. Park the controls
	# without deleting them on tabs that don't display them.
	if is_instance_valid(_snap_controls) and _snap_controls.get_parent() != host:
		_snap_controls.hide()
		_snap_controls.reparent(host, false)
	for child in host.ribbon_tools_container.get_children():
		host.ribbon_tools_container.remove_child(child)
		child.queue_free()
	host.shape_buttons.clear()
	host.transform_mode_buttons.clear()
	_part_flag_buttons.clear()
	group_button = null
	pivot_reset_button = null
	pivot_position_button = null

func _transform_control(title: String) -> Button:
	var mode_key := title.to_lower()
	var button: Button = host._create_ribbon_button(title, 48 if mode_key in ["transform", "geometric"] else 42)
	button.toggle_mode = true
	if title == "Select":
		button.pressed.connect(_set_shape.bind("Select"))
		host.shape_buttons["Select"] = button
	else:
		button.set_meta("accent_color", Color("#0066CC"))
		button.pressed.connect(_set_transform_mode.bind(mode_key))
		host.transform_mode_buttons[mode_key] = button
		if mode_key == "scale":
			button.tooltip_text = host.tr("Scale an axis; hold Shift to resize the whole selection uniformly. Model > Resize sets an exact multiplier.")
	return button

func _create_part_insert_control() -> Control:
	var icons := preload("res://addons/roblox_studio/studio_primitive_icons.gd")
	var cluster := HBoxContainer.new()
	cluster.add_theme_constant_override("separation", 0)
	var part_btn: Button = host._create_ribbon_button("Part", 48)
	part_btn.name = "InsertPart"
	icons.select(host, part_btn, str(host.get_meta("studio_default_primitive", "Box")))
	part_btn.pressed.connect(func() -> void:
		host._place_shape_from_ribbon(str(host.get_meta("studio_default_primitive", "Box")))
	)
	host.shape_buttons["Box"] = part_btn
	cluster.add_child(part_btn)
	var menu := MenuButton.new()
	menu.name = "PartShapeMenu"
	menu.icon = host._get_toolbar_icon("ChevronDown", Color("#34373C"))
	menu.add_theme_color_override("icon_normal_color", Color("#34373C"))
	menu.add_theme_color_override("icon_hover_color", Color("#1677D2"))
	menu.tooltip_text = "Choose part shape"
	menu.custom_minimum_size = Vector2(26, 50)
	host._style_white_button(menu)
	var popup := menu.get_popup()
	host._style_studio_popup(popup)
	for shape in icons.LABELS:
		popup.add_icon_item(icons.icon(host, shape), icons.LABELS[shape])
		popup.set_item_metadata(popup.item_count - 1, shape)
	popup.add_separator()
	for extra in ["Truss", "Water", "Spawn", "Checkpoint", "Teleport"]:
		popup.add_item("Truss / Ladder" if extra == "Truss" else extra)
		popup.set_item_metadata(popup.item_count - 1, extra)
	popup.index_pressed.connect(func(index: int) -> void:
		if index < 0 or index >= popup.item_count or popup.is_item_separator(index):
			return
		var shape := str(popup.get_item_metadata(index))
		if icons.LABELS.has(shape):
			icons.select(host, part_btn, shape)
		host._place_shape_from_ribbon(shape)
	)
	cluster.add_child(menu)
	return cluster

func _build_ribbon_tabs(parent: VBoxContainer) -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "RibbonTabs"
	tabs.custom_minimum_size = Vector2(0, 26)
	tabs.add_theme_constant_override("separation", 4)
	tabs.add_child(host._build_native_test_controls())
	if host._is_mobile_studio_runtime():
		var tabs_scroll := ScrollContainer.new()
		tabs_scroll.name = "RibbonTabsScroll"
		tabs_scroll.custom_minimum_size = Vector2(0, 26)
		tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs_scroll.scroll_deadzone = 12
		tabs_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
		parent.add_child(tabs_scroll)
		tabs_scroll.add_child(tabs)
	else:
		parent.add_child(tabs)
		var left_spacer := Control.new()
		left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(left_spacer)
	for tab_name in ["Home", "Avatar", "UI", "Script", "Model", "Plugins", "Misc", "Learn", "+"]:
		var tab := Button.new()
		tab.text = tab_name
		tab.flat = true
		tab.custom_minimum_size = Vector2(92 if tab_name != "+" else 38, 24)
		tab.add_theme_font_size_override("font_size", 11)
		tab.add_theme_color_override("font_color", Color("#333333"))
		tab.add_theme_color_override("font_hover_color", Color("#0066CC"))
		if tab_name == "Home":
			tab.add_theme_stylebox_override("normal", host._studio_panel_style(Color("#E8E8E8"), Color("#E8E8E8"), 0, 4))
		tab.pressed.connect(_on_ribbon_tab_pressed.bind(tab_name))
		host.ribbon_tab_buttons[tab_name] = tab
		tabs.add_child(tab)
	if not host._is_mobile_studio_runtime():
		var right_spacer := Control.new()
		right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(right_spacer)

func _populate_script_ribbon() -> void:
	# Compatibility for the Studio host facade.
	_on_ribbon_tab_pressed("Script")

func _on_ribbon_tab_pressed(tab_name: String) -> void:
	if tab_name == "Learn":
		preload("res://addons/roblox_studio/studio_script_library.gd").open(host, host._apply_studio_ai_actions)
		return
	if tab_name == "+":
		if is_instance_valid(host.studio_layout_state):
			host.studio_layout_state.chrome.toolbar_options.open_name()
		elif host._is_mobile_studio_runtime():
			host._open_plugin_manager_dialog()
		return
	if not host.ribbon_tab_buttons.has(tab_name):
		return
	host.active_ribbon_tab = tab_name
	for name_variant in host.ribbon_tab_buttons.keys():
		var name := str(name_variant)
		var button := host.ribbon_tab_buttons[name] as Button
		if button == null:
			continue
		if name == host.active_ribbon_tab:
			var active_style := preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(true)
			button.add_theme_stylebox_override("normal", active_style)
			button.add_theme_stylebox_override("hover", active_style)
			button.add_theme_color_override("font_color", Color("#33363A"))
		else:
			button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			button.add_theme_stylebox_override("hover", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false,true))
			button.add_theme_color_override("font_color", Color("#33363A"))
	_rebuild_ribbon_for_active_tab()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "%s ribbon" % tab_name

func _rebuild_ribbon_for_active_tab() -> void:
	var tab: String = host.active_ribbon_tab
	if Catalog.TABS.has(tab):
		Catalog.build(self, tab)
	elif is_instance_valid(host.studio_layout_state):
		var pages: Dictionary = host.studio_layout_state.chrome.toolbar_options.custom
		if pages.has(tab):
			Catalog.build(self, tab, pages[tab])
	_refresh_toolbar_states()

func _open_rig_generator() -> void:
	preload("res://addons/roblox_studio/studio_rig_generator.gd").new().open(host)

func _audit_studio_map() -> void:
	if host._is_studio_editing_locked(): return
	var roots: Array = [host.placement_parent]
	for service in ["StarterPack", "StarterGui", "StarterPlayer", "ServerScriptService", "ServerStorage", "ReplicatedStorage"]:
		roots.append(host.data_model.ensure_service(service))
	var issues := preload("res://addons/roblox_studio/studio_map_audit.gd").inspect(roots, host.get_tree().root.get_node("LuaScriptEngine"))
	var dialog := AcceptDialog.new()
	dialog.title = "Проверка карты · Lua и структура"
	var text_ := TextEdit.new()
	text_.editable = false
	text_.custom_minimum_size = Vector2(700, 380)
	text_.text = "Ошибок синтаксиса и проверяемой структуры не найдено. Поведение скриптов проверьте в Play." if issues.is_empty() else "\r\n\r\n".join(issues)
	dialog.add_child(text_)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	host.add_child(dialog)
	dialog.popup_centered()

func _open_boblox_wallet() -> void:
	var dialog := preload("res://addons/roblox_studio/boblox_wallet_dialog.gd").new()
	host.add_child(dialog)
	dialog.popup_centered(Vector2i(460, 320))
	dialog.refresh()

func _create_ribbon_separator() -> VSeparator:
	var sep := VSeparator.new()
	sep.custom_minimum_size = Vector2(1, 50)
	return sep

func _create_snap_controls() -> VBoxContainer:
	if is_instance_valid(_snap_controls):
		if _snap_controls.get_parent() != null:
			_snap_controls.get_parent().remove_child(_snap_controls)
		_snap_controls.show()
		return _snap_controls
	var root := VBoxContainer.new()
	_snap_controls = root
	root.name = "SnapControls"
	root.custom_minimum_size = Vector2(104, 50)
	root.add_theme_constant_override("separation", 1)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 2)
	root.add_child(row1)
	host.snap_enabled_check = CheckBox.new()
	host.snap_enabled_check.text = "Snap"
	host.snap_enabled_check.button_pressed = true
	host.snap_enabled_check.add_theme_font_size_override("font_size", 9)
	row1.add_child(host.snap_enabled_check)
	host.snap_step_spin = SpinBox.new()
	host.snap_step_spin.min_value = 0.1
	host.snap_step_spin.max_value = 64.0
	# Range rounds relative to min_value; a 0.5 step from 0.1 silently made a 0.5 grid into 0.6.
	host.snap_step_spin.step = 0.05
	host.snap_step_spin.value = State.MOVE_GRID_SNAP
	host.snap_step_spin.suffix = " st"
	host.snap_step_spin.custom_minimum_size = Vector2(62, 22)
	host.snap_step_spin.value_changed.connect(func(_value: float) -> void:
		host._rebuild_studio_grid()
	)
	row1.add_child(host.snap_step_spin)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 2)
	root.add_child(row2)
	host.angle_snap_enabled_check = CheckBox.new()
	host.angle_snap_enabled_check.text = "Angle"
	host.angle_snap_enabled_check.button_pressed = true
	host.angle_snap_enabled_check.add_theme_font_size_override("font_size", 9)
	row2.add_child(host.angle_snap_enabled_check)
	host.angle_snap_step_spin = SpinBox.new()
	host.angle_snap_step_spin.min_value = 1.0
	host.angle_snap_step_spin.max_value = 180.0
	host.angle_snap_step_spin.step = 1.0
	host.angle_snap_step_spin.value = 45.0
	host.angle_snap_step_spin.suffix = " deg"
	host.angle_snap_step_spin.custom_minimum_size = Vector2(62, 22)
	row2.add_child(host.angle_snap_step_spin)
	return root

func _style_toolbar_button(button: Button, active: bool) -> void:
	var chrome = preload("res://addons/roblox_studio/studio_chrome_theme.gd")
	button.add_theme_stylebox_override("normal",chrome.tool_style(active))
	button.add_theme_stylebox_override("hover",chrome.tool_style(active,true))
	button.add_theme_stylebox_override("pressed",chrome.tool_style(true))
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	host._set_ribbon_button_content_visual(button,host._get_ribbon_icon_color(host._get_ribbon_button_label(button),active),chrome.TEXT)
	button.button_pressed = active if button.toggle_mode else false

func cancel_part_key() -> void:
	if part_key.is_empty(): return
	part_key = ""
	if is_instance_valid(host.viewport_container_node):
		host.viewport_container_node.mouse_default_cursor_shape = Control.CURSOR_ARROW

func toggle_part_key(key: String) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history or key not in ["Locked", "Anchored"]: return
	var activate := part_key != key
	_set_shape("Select")
	if not activate: return
	part_key = key
	host.viewport_container_node.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_refresh_toolbar_states()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = host.tr("Click a Part to lock or unlock it. Esc exits.") if key == "Locked" else host.tr("Click a Part to anchor or unanchor it. Esc exits.")

func _press_flag(key: String) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	var stop := key == part_key
	if not part_key.is_empty(): _set_shape("Select")
	if not stop: State.StudioEdit.flag(host, key)

func _part_flag_control(label: String) -> Button:
	var locked := label == "Lock"
	var button: Button = host._create_ribbon_button(label, 42 if locked else 48)
	button.toggle_mode = true
	button.pressed.connect(_press_flag.bind("Locked" if locked else "Anchored"))
	_part_flag_buttons["Locked" if locked else "Anchored"] = button
	return button

func _open_model_pivot_position() -> void:
	if host.has_node("StudioPivotPosition"): return
	var context := ModelPivot.position_context(host)
	if context.is_empty() or not host.get_viewport().gui_embed_subwindows:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Set Pivot Position unavailable. " + ModelPivot.HELP
		return
	preload("res://addons/roblox_studio/studio_pivot_position_dialog.gd").new().open(host, context)

func _reset_model_pivot() -> void:
	if not ModelPivot.reset(host) and host.toolbar_status_label:
		host.toolbar_status_label.text = "Reset Pivot unavailable. " + ModelPivot.HELP

func _refresh_part_flags() -> void:
	var pivot_model: Node3D
	if is_instance_valid(pivot_position_button) or is_instance_valid(pivot_reset_button):
		pivot_model = ModelPivot.selected(host)
	if is_instance_valid(pivot_position_button):
		var embedded: bool = host.get_viewport().gui_embed_subwindows
		pivot_position_button.disabled = pivot_model == null or not embedded
		pivot_position_button.modulate.a = 0.45 if pivot_position_button.disabled else 1.0
		pivot_position_button.tooltip_text = "Set the pivot in world studs without moving the model." if pivot_model != null else ModelPivot.HELP
		if not embedded: pivot_position_button.tooltip_text = "This command requires embedded Studio dialogs."
	if is_instance_valid(pivot_reset_button):
		pivot_reset_button.disabled = pivot_model == null
		pivot_reset_button.modulate.a = 0.45 if pivot_model == null else 1.0
		if pivot_model == null:
			pivot_reset_button.tooltip_text = ModelPivot.HELP
		elif pivot_model.has_meta(ModelPivot.Wire.LOCAL):
			pivot_reset_button.tooltip_text = "Recenter the pivot in its current axes without moving the Parts."
		else:
			pivot_reset_button.tooltip_text = "Pin the automatic center. It will no longer follow individual Part edits."
	if host.studio_playtest_active: return
	if is_instance_valid(group_button):
		if State.StudioGroups.Frames.is_gui_selection(host):
			var state := preload("res://addons/roblox_studio/studio_command_state.gd").evaluate(host, 209)
			group_button.disabled = not host.explorer_selection_pending and not state.enabled
			group_button.tooltip_text = "Group as Frame (Ctrl+G)" if state.enabled else state.reason
		else:
			group_button.disabled = not host.explorer_selection_pending and State.StudioGroups.group_targets(host).is_empty()
			group_button.tooltip_text = host.tr("Group into a Model (Ctrl+G)")
		group_button.modulate.a = 0.45 if group_button.disabled else 1.0
	if _part_flag_buttons.is_empty(): return
	if host.explorer_selection_pending:
		# Allow the next click even before Tree finishes its deferred selection.
		for button in _part_flag_buttons.values(): button.disabled = false
		return
	var targets := State.StudioEdit.parts(host)
	for key in _part_flag_buttons:
		var button: Button = _part_flag_buttons[key]
		var count := 0
		for target in targets:
			if State.StudioEdit.Properties.read(host, target, key): count += 1
		var active := count > 0 and count == targets.size()
		button.disabled = targets.is_empty() and part_key != key
		_style_toolbar_button(button, active or part_key == key)
		button.modulate.a = 0.45 if button.disabled else 1.0
		if part_key == key:
			button.tooltip_text = host.tr("Exit click tool (Esc)")
			continue
		if button.disabled:
			button.tooltip_text = "Select a Part or Model in Explorer."
			continue
		var action := "Unlock" if active else "Lock"
		var hint := "Locked parts can only be selected in Explorer."
		if key == "Anchored":
			action = "Unanchor" if active else "Anchor"
			hint = "Controls physics during Play, not selection or dragging."
		button.tooltip_text = "%s selection%s. %s  %s" % [action, " (mixed)" if count > 0 and not active else "", hint, "Alt+L" if key == "Locked" else "Alt+A"]

func _refresh_toolbar_states() -> void:
	if host.current_editor_tool != "select": cancel_part_key()
	_refresh_part_flags()
	for shape_name in host.shape_buttons.keys():
		var shape_active := false
		if shape_name == "Select":
			shape_active = host.current_editor_tool == "select" and part_key.is_empty()
		else:
			shape_active = host.current_editor_tool == "insert" and shape_name == host.current_shape
		_style_toolbar_button(host.shape_buttons[shape_name], shape_active)
	for mode_name in host.transform_mode_buttons.keys():
		_style_toolbar_button(host.transform_mode_buttons[mode_name], mode_name == host.current_editor_tool)

func _set_shape(shape_name: String) -> void:
	cancel_part_key()
	State.StudioJoint.cancel_pick(host)
	State.ViewportDrag.cancel(host)
	if host.current_editor_tool=="color":preload("res://addons/roblox_studio/studio_color_paint.gd").reset_cursor(host)
	if host.roblox_terrain_editor != null and host.current_editor_tool == "terrain":
		host.roblox_terrain_editor.cancel_brush()
	host.current_shape = shape_name
	host.current_editor_tool = "select" if host.current_shape == "Select" else "insert"
	_refresh_toolbar_states()
	host._update_transform_gizmo()
	host._update_selection_status()

func _set_transform_mode(mode_name: String) -> void:
	cancel_part_key()
	State.StudioJoint.cancel_pick(host)
	State.ViewportDrag.cancel(host)
	if host.current_editor_tool=="color":preload("res://addons/roblox_studio/studio_color_paint.gd").reset_cursor(host)
	if host.roblox_terrain_editor != null and host.current_editor_tool == "terrain":
		host.roblox_terrain_editor.cancel_brush()
	host.current_shape = "Select"
	host.current_transform_mode = mode_name
	host.current_editor_tool = mode_name
	_refresh_toolbar_states()
	host._update_transform_gizmo()
	host._update_selection_status()
