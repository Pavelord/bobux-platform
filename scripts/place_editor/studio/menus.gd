extends "res://scripts/place_editor/studio/controller.gd"
const LightDefaults := preload("res://addons/roblox_studio/studio_light_defaults.gd")
var _light_target_id := 0

func _build_studio_menu_bar() -> void:
	var menu_panel := PanelContainer.new()
	menu_panel.name = "MenuBar"
	menu_panel.custom_minimum_size = Vector2(0, 24)
	menu_panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F9FBFE"), Color("#DCE6EF"), 1))
	host.main_container.add_child(menu_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	if host._is_mobile_studio_runtime():
		var menu_scroll := ScrollContainer.new()
		menu_scroll.name = "MenuBarScroll"
		menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		menu_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		menu_scroll.scroll_deadzone = 12
		menu_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
		menu_panel.add_child(menu_scroll)
		menu_scroll.add_child(row)
	else:
		menu_panel.add_child(row)
	for menu_name in ["File", "Edit", "View", "Plugins", "Test", "Window", "Help"]:
		row.add_child(_create_studio_menu_button(menu_name))
	if not host._is_mobile_studio_runtime():
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
		var title := Label.new()
		title.name = "StudioPlaceTitle"
		title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.text = host.current_map_name
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 12)
		title.add_theme_color_override("font_color", Color("#363A42"))
		spacer.add_child(title)
		title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		spacer.item_rect_changed.connect(func() -> void:
			# Balance the menu's width when space allows. Never cover its buttons.
			var trailing := row.size.x - spacer.position.x - spacer.size.x
			title.offset_right = -clampf(spacer.position.x - trailing, 0, maxf(0, spacer.size.x - 170))
		)

func _create_studio_menu_button(menu_name: String) -> MenuButton:
	var menu := MenuButton.new()
	menu.switch_on_hover = false
	menu.name = "%sMenu" % menu_name
	menu.text = menu_name
	menu.flat = true
	menu.custom_minimum_size = Vector2({"File":36,"Edit":34,"View":40,"Plugins":52,"Test":36,"Window":58,"Help":40}.get(menu_name,48), 24)
	menu.add_theme_font_size_override("font_size", 11)
	menu.add_theme_color_override("font_color", Color("#364454"))
	menu.add_theme_color_override("font_hover_color", Color("#0878D1"))
	menu.add_theme_color_override("font_pressed_color", Color("#0878D1"))
	var menu_normal: StyleBoxFlat = host._studio_panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4)
	var menu_hover: StyleBoxFlat = host._studio_panel_style(Color("#EAF5FF"), Color("#C6E2FA"), 1, 4)
	var menu_pressed: StyleBoxFlat = host._studio_panel_style(Color("#DCEEFF"), Color("#88C5F3"), 1, 4)
	menu.add_theme_stylebox_override("normal", menu_normal)
	menu.add_theme_stylebox_override("hover", menu_hover)
	menu.add_theme_stylebox_override("pressed", menu_pressed)
	menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var popup := menu.get_popup()
	_style_studio_popup(popup)
	match menu_name:
		"File":
			popup.add_item("New", 101)
			popup.add_item("New from Template...", 111)
			popup.add_item("Open Bobux Place...", 118)
			popup.add_item("Open Local Place...", 107)
			popup.add_separator()
			popup.add_item("Import Roblox Place (V2)...", 110)
			popup.add_item("Import Assets...", 102)
			popup.add_item("Image on Part...", 121)
			popup.add_separator()
			popup.add_item("Save Bobux Place", 103)
			popup.add_item("Save Bobux Place As File...", 104)
			popup.add_item("Save Local Copy As...", 119)
			popup.add_item("Publish to Bobux", 105)
			popup.add_item("Publish As…", 120)
			if not host._is_mobile_studio_runtime():
				popup.set_item_accelerator(popup.get_item_index(105), KEY_MASK_ALT | KEY_P)
				popup.set_item_accelerator(popup.get_item_index(120), KEY_MASK_ALT | KEY_MASK_SHIFT | KEY_P)
			popup.add_separator()
			popup.add_item(host.tr("Avatar Settings"), 122)
			popup.add_item("Capture Viewport", 109)
			popup.add_item("Open Maps Folder", 108)
			popup.add_item("Open Auto Saves", 112)
			popup.add_separator()
			popup.add_item("Exit", 106)
		"Edit":
			popup.add_item("Undo", 201)
			popup.add_item("Redo", 202)
			popup.add_separator()
			popup.add_item("Cut", 203)
			popup.add_item("Copy", 204)
			popup.add_item("Paste", 205)
			popup.add_item("Paste Into", 215)
			popup.add_item(host.tr("Paste at Original Location"), 225)
			popup.add_item(host.tr("Paste Into at Original Location"), 226)
			popup.add_item("Duplicate", 208)
			popup.add_item("Delete", 206)
			popup.add_separator()
			popup.add_item(host.tr("Group as Model"), 209)
			popup.add_item(host.tr("Create Starter Tool from Selection"), 240)
			popup.add_item("Group as a Folder", 219)
			popup.add_item("Ungroup", 210)
			popup.add_item("Rotate 90°", 217)
			popup.add_item("Tilt 90°", 218)
			popup.add_separator()
			popup.add_item("Lock Selection", 211)
			popup.add_item("Unlock Selection", 212)
			popup.add_check_item(host.tr("Lock Tool"), 221)
			popup.add_item(host.tr("Unlock All"), 220)
			popup.add_item("Anchor Selection", 213)
			popup.add_item("Unanchor Selection", 214)
			popup.add_check_item(host.tr("Anchor Tool"), 222)
			popup.add_item("Toggle CanCollide", 216)
			popup.add_separator()
			popup.add_item("Select All", 207)
			if not host._is_mobile_studio_runtime():
				popup.add_separator()
				popup.add_item("Save as Default Light", LightDefaults.SAVE)
				popup.add_item("Reset Default Light", LightDefaults.RESET)
		"View":
			popup.add_item("Zoom In", 305)
			popup.add_item("Zoom Out", 306)
			popup.add_check_item("Full Screen", 307)
			popup.set_item_checked(popup.get_item_index(307), DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
			popup.add_separator()
			popup.add_item("Reset Camera", 301)
			host._grid_terrain_controller.install_grid_menu(popup)
			popup.add_check_item("Wireframe Rendering", 308)
			popup.set_item_checked(popup.get_item_index(308), host.studio_wireframe_enabled)
			popup.add_check_item("Show Game UI", 309)
			popup.set_item_checked(popup.get_item_index(309), host.studio_gui_preview_enabled)
			popup.add_check_item("Show Colliders", 303)
			popup.set_item_checked(popup.get_item_index(303), host.show_colliders_enabled)
			popup.add_item("Focus Selection", 304)
			popup.add_separator()
			popup.add_item("Expand Explorer", 312)
			popup.add_item("Collapse Explorer", 313)
			popup.add_item("Screenshot", 310)
			popup.add_check_item("Mute Audio", 311)
			popup.set_item_checked(popup.get_item_index(311), host.studio_audio_muted)
		"Plugins":
			popup.add_item("Plugin Manager", 601)
			popup.add_item("Plugins Folder", 602)
			popup.add_item("AI Workbench (Local)...", 603)
		"Test":
			popup.add_item(host.tr("Test"), 401)
			popup.add_item(host.tr("Test Here"), 408)
			popup.add_item(host.tr("Run"), 407)
			popup.add_separator()
			popup.add_item("Pause Test", 403)
			popup.add_item("Stop Test", 402)
			popup.add_item("Reset Character", 405)
			popup.add_item("Record Viewport", 404)
			popup.add_item("Open Captures Folder", 406)
		"Window":
			popup.add_check_item("Toolbox", 503)
			popup.set_item_checked(popup.get_item_index(503), true)
			popup.add_check_item("Properties", 502)
			popup.set_item_checked(popup.get_item_index(502), true)
			popup.add_check_item("Explorer", 501)
			popup.set_item_checked(popup.get_item_index(501), true)
			if not host._is_mobile_studio_runtime():
				# Show the accelerator, but let StudioEdit enforce focus and drag guards.
				# Window has no other shortcuts; File and Edit are separate buttons.
				menu.set_disable_shortcuts(true)
				popup.set_item_accelerator(popup.get_item_index(501), KEY_MASK_ALT | KEY_X)
			popup.add_separator()
			popup.add_item("Output", 506)
			popup.add_item("Asset Manager", 504)
			popup.add_item("Insert Object...", 508)
			popup.add_item("Command Bar", 507)
			popup.add_separator()
			if not host._is_mobile_studio_runtime():
				popup.add_item("Float / Dock Explorer", 511)
				popup.add_item("Float / Dock Properties", 512)
				popup.add_item("Float / Dock Toolbox", 513)
				popup.add_separator()
				popup.add_item("Assistant + Wide Explorer", 514)
				popup.add_item("Viewport + Properties", 515)
			popup.add_item("Reset Layout", 509)
		"Help":
			popup.add_item("Bobux Studio Guide", 701)
			popup.add_item("Technical Architecture Notes", 703)
			popup.add_separator()
			popup.add_item("About Bobux Studio", 702)
	popup.id_pressed.connect(_on_studio_menu_action.bind(menu_name))
	popup.about_to_popup.connect(_refresh_studio_menu_state.bind(popup))
	return menu

func _refresh_studio_menu_state(popup: PopupMenu) -> void:
	if host.explorer_selection_pending and (popup.get_item_index(211) >= 0 or popup.get_item_index(121) >= 0):
		host._apply_explorer_selection()
	for index in popup.item_count:
		if popup.is_item_separator(index): continue
		var state := preload("res://addons/roblox_studio/studio_command_state.gd").evaluate(host, popup.get_item_id(index))
		popup.set_item_disabled(index, not state.enabled)
		var id := popup.get_item_id(index)
		popup.set_item_tooltip(index, str(State.StudioEdit.HINTS.get(id, "")) if state.enabled else str(state.reason))
		if id in [LightDefaults.SAVE, LightDefaults.RESET]:
			popup.set_item_text(index, str(state.caption))
			_light_target_id = int(state.target)
		if id == 302:
			popup.set_item_checked(index, host.show_grid_enabled)
			popup.set_item_tooltip(index, "Editor guide only. Does not change the surface or movement snapping.")
		if id == 209 and popup != host.explorer_popup:
			popup.set_item_text(index, host.tr("Group as Frame") if State.StudioGroups.Frames.is_gui_selection(host) else host.tr("Group as Model"))
		if id in [221, 222]:
			popup.set_item_checked(index, host._ribbon_controller.part_key == ("Locked" if id == 221 else "Anchored"))
		if id == 403:
			popup.set_item_text(index, host.tr("Resume Test") if host.studio_playtest_paused else host.tr("Pause Test"))
		if id == 404:
			popup.set_item_text(index, "Stop Recording and Save AVI" if host.viewport_capture.active else "Record Viewport")
			popup.set_item_tooltip(index, "Stop recording and save AVI" if host.viewport_capture.active else host.viewport_capture.HINT)
		if id in [501,502,503]:
			var panel: Control = {501: host.explorer_dock_panel, 502: host.properties_dock_panel, 503: host.toolbox_dock_panel}[id]
			popup.set_item_checked(index, panel != null and panel.is_visible_in_tree() and (id != 503 or host.toolbox_content_tabs.current_tab == 0))

func _style_studio_popup(popup: PopupMenu) -> void:
	var panel: StyleBoxFlat = host._studio_panel_style(Color("#FFFFFF"), Color("#D5E1EC"), 1, 6)
	panel.shadow_color = Color(0.08, 0.16, 0.26, 0.18)
	panel.shadow_size = 8
	panel.shadow_offset = Vector2(0, 3)
	panel.content_margin_left = 5
	panel.content_margin_right = 5
	panel.content_margin_top = 5
	panel.content_margin_bottom = 5
	var hover: StyleBoxFlat = host._studio_panel_style(Color("#E9F4FF"), Color("#D4E9FA"), 0, 4)
	var separator := StyleBoxFlat.new()
	separator.bg_color = Color("#E3EAF1")
	separator.content_margin_top = 1
	separator.content_margin_bottom = 1
	popup.add_theme_stylebox_override("panel", panel)
	popup.add_theme_stylebox_override("hover", hover)
	popup.add_theme_stylebox_override("separator", separator)
	popup.add_theme_color_override("font_color", Color("#25364A"))
	popup.add_theme_color_override("font_hover_color", Color("#086FC1"))
	popup.add_theme_color_override("font_accelerator_color", Color("#718197"))
	popup.add_theme_color_override("font_disabled_color", Color("#A3AFBC"))
	popup.add_theme_color_override("font_separator_color", Color("#718197"))
	popup.add_theme_constant_override("v_separation", 4)

func _on_studio_menu_action(id: int, _menu_name: String = "") -> void:
	if id == 226 and host.explorer_selection_pending and not host._is_studio_editing_locked(false) and not host.is_restoring_history:
		host._apply_explorer_selection()
	if id in [240, 121, 209, 210, 211, 212, 213, 214, 216, 219, LightDefaults.SAVE, LightDefaults.RESET] and host.explorer_selection_pending:
		host._apply_explorer_selection()
	var command_state := preload("res://addons/roblox_studio/studio_command_state.gd").evaluate(host, id)
	if not command_state.enabled:
		if host.toolbar_status_label: host.toolbar_status_label.text = str(command_state.reason)
		return
	match id:
		101:
			host._on_studio_file_menu_id_pressed(1)
		102:
			host._on_import_rbxl_pressed()
		121:
			host._local_assets_controller.pick_image_on_part()
		103:
			host._on_save_button_pressed()
		104:
			host._choose_bobux_place_file(true)
		105:
			host._on_publish_pressed()
		120:
			host._on_publish_pressed(true)
		122:
			host._open_avatar_settings_dialog()
		106:
			host._on_back_pressed()
		107:
			host._open_local_place_dialog()
		118:
			host._choose_bobux_place_file(false)
		119:
			host._open_save_place_as_dialog()
		108:
			host._open_maps_folder()
		109:
			host._capture_studio_viewport()
		110:
			host._on_import_rbxl_v2_pressed()
		111:
			preload("res://addons/roblox_studio/studio_place_templates.gd").show_picker(host)
		112:
			var autosave_dir := State.STUDIO_AUTOSAVE_FOLDER.get_base_dir()
			host._ensure_directory_path(autosave_dir)
			OS.shell_open(ProjectSettings.globalize_path(autosave_dir))
		201:
			host._undo_editor_action()
		202:
			host._redo_editor_action()
		203:
			State.StudioClipboard.copy(host, true)
		204:
			host._copy_selected_blocks()
		205:
			host._paste_clipboard_blocks()
		206:
			host._delete_selected_blocks()
		207:
			host._select_all_blocks()
		208:
			host._duplicate_selected_blocks()
		240:
			var message := preload("res://scripts/place_editor/studio/starter_tool_authoring.gd").create(host)
			if host.toolbar_status_label: host.toolbar_status_label.text = message
		209:
			host._group_selected_blocks()
		219:
			State.StudioGroups.group(host, true)
		210:
			host._ungroup_selected_models()
		220:
			State.StudioEdit.unlock_all(host)
		LightDefaults.SAVE, LightDefaults.RESET:
			var message := LightDefaults.execute(host, id, _light_target_id)
			if host.toolbar_status_label: host.toolbar_status_label.text = message
		221, 222:
			host._ribbon_controller.toggle_part_key("Locked" if id == 221 else "Anchored")
		211:
			host._set_selected_locked(true)
		212:
			host._set_selected_locked(false)
		213:
			host._set_selected_anchored(true)
		214:
			host._set_selected_anchored(false)
		215:
			State.StudioClipboard.paste_into_selection(host)
		225:
			# An explicit Workspace preserves the copied world pose; null is ordinary offset Paste.
			State.StudioClipboard.paste(host, host.block_clipboard, host.placement_parent)
		226:
			State.StudioClipboard.paste_into_selection(host)
		216:
			host._toggle_selected_can_collide()
		217:
			State.StudioEdit.quarter_turn(host, Vector3.UP)
		218:
			State.StudioEdit.quarter_turn(host, Vector3.RIGHT)
		301:
			host._reset_studio_camera()
		302:
			host.show_grid_enabled = not host.show_grid_enabled
			host._toggle_grid_visibility(host.show_grid_enabled)
			_set_studio_menu_item_checked(_menu_name, id, host.show_grid_enabled)
		303:
			host.show_colliders_enabled = not host.show_colliders_enabled
			host._toggle_collision_preview(host.show_colliders_enabled)
			_set_studio_menu_item_checked(_menu_name, id, host.show_colliders_enabled)
		304:
			host._focus_camera_on_selection()
		305:
			host._zoom_camera_to_mouse(true, _studio_viewport_center())
		306:
			host._zoom_camera_to_mouse(false, _studio_viewport_center())
		307:
			_toggle_studio_fullscreen()
			_set_studio_menu_item_checked(_menu_name, id, DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
		308:
			_toggle_studio_wireframe()
			_set_studio_menu_item_checked(_menu_name, id, host.studio_wireframe_enabled)
		309:
			_toggle_studio_gui_preview()
			_set_studio_menu_item_checked(_menu_name, id, host.studio_gui_preview_enabled)
		310:
			host._capture_studio_viewport()
		311:
			_toggle_studio_audio_mute()
			_set_studio_menu_item_checked(_menu_name, id, host.studio_audio_muted)
		312:
			host._set_explorer_collapsed_recursive(false)
		313:
			host._set_explorer_collapsed_recursive(true)
		401, 407, 408:
			host._test_controls_controller.start_mode({401: "Test", 407: "Run", 408: "Test Here"}[id])
		402:
			host._stop_studio_playtest()
		403:
			host._toggle_studio_playtest_pause()
		404:
			host.viewport_capture.toggle(host)
		406:
			host.viewport_capture.open_folder(host)
		405:
			host._reset_studio_playtest_character()
		501:
			host._toggle_tool_window("explorer")
			_set_studio_menu_item_checked(_menu_name, id, host.explorer_dock_panel != null and host.explorer_dock_panel.visible)
		502:
			host._toggle_tool_window("properties")
			_set_studio_menu_item_checked(_menu_name, id, host.properties_dock_panel != null and host.properties_dock_panel.visible)
		503:
			host._toggle_tool_window("toolbox")
			_set_studio_menu_item_checked(_menu_name, id, host.toolbox_dock_panel != null and host.toolbox_dock_panel.visible)
		504:
			host._open_assets_dialog()
		506:
			host._open_output_panel()
		507:
			host._focus_command_bar()
		508:
			host._open_insert_object_dialog()
		509:
			if is_instance_valid(host.studio_layout_state): host.studio_layout_state.reset_layout()
			elif host._is_mobile_studio_runtime(): host._apply_mobile_studio_layout()
		511,512,513:
			host._toggle_floating_dock({511: "explorer", 512: "properties", 513: "toolbox"}[id])
		514,515:
			if is_instance_valid(host.studio_layout_state): host.studio_layout_state.workspace_preset(id == 514)
		601:
			host._open_plugin_manager_dialog()
		603:
			host._local_ai_workbench.open()
		602:
			host._open_plugins_folder()
		701:
			host._open_studio_user_guide()
		702:
			host._show_studio_about_dialog()
		703:
			host._open_studio_architecture_guide()

func _set_studio_menu_item_checked(menu_name: String, id: int, checked: bool) -> void:
	if host.main_container == null or menu_name.is_empty():
		return
	var menu := host.main_container.find_child("%sMenu" % menu_name, true, false) as MenuButton
	if menu == null:
		return
	var popup := menu.get_popup()
	var index := popup.get_item_index(id)
	if index >= 0 and popup.is_item_checkable(index):
		popup.set_item_checked(index, checked)

func _studio_viewport_center() -> Vector2:
	if host.viewport_container_node != null and is_instance_valid(host.viewport_container_node):
		return host.viewport_container_node.size * 0.5
	return Vector2(host.get_viewport().size) * 0.5

func _toggle_studio_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Full screen is unavailable in headless mode"
		return
	var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Full screen %s" % ("disabled" if fullscreen else "enabled")

func _toggle_studio_wireframe() -> void:
	var viewport: SubViewport = host._get_studio_subviewport()
	if viewport == null:
		return
	host.studio_wireframe_enabled = not host.studio_wireframe_enabled
	viewport.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if host.studio_wireframe_enabled else Viewport.DEBUG_DRAW_DISABLED
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Wireframe %s" % ("enabled" if host.studio_wireframe_enabled else "disabled")

func _toggle_studio_gui_preview() -> void:
	host.studio_gui_preview_enabled = not host.studio_gui_preview_enabled
	if not host.studio_playtest_active and host.data_model != null:
		var starter := host.data_model.get_service("StarterGui")
		if starter != null:
			var settings := preload("res://addons/roblox_studio/studio_gui_design.gd").starter_properties(starter)
			settings.ShowDevelopmentGui = host.studio_gui_preview_enabled
			starter.set_meta("roblox_properties", settings)
			if host.explorer_selected_node == starter:
				host._show_properties_for_node(starter)
	if host.studio_gui_preview_enabled or host.studio_playtest_active:
		await host._refresh_roblox_gui_preview()
	else:
		host._clear_roblox_gui_preview()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "GUI overlay %s" % ("shown" if host.studio_gui_preview_enabled else "hidden")

func _toggle_studio_audio_mute() -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus < 0:
		return
	host.studio_audio_muted = not host.studio_audio_muted
	AudioServer.set_bus_mute(master_bus, host.studio_audio_muted)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Studio audio %s" % ("muted" if host.studio_audio_muted else "enabled")
