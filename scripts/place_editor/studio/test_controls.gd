extends "res://scripts/place_editor/studio/controller.gd"

# IDs 0/1 are used by existing desktop and mobile Test/Run callers.
const TEST_MODES := ["Test", "Run", "Test Here"]
var mode_button: OptionButton

func _build_native_test_controls() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "TestControls"
	row.add_theme_constant_override("separation",2)
	var test_mode := OptionButton.new()
	test_mode.name = "TestMode"
	test_mode.custom_minimum_size = Vector2(90, 24)
	mode_button = test_mode
	for name: String in TEST_MODES: test_mode.add_item(host.tr(name))
	test_mode.item_selected.connect(_choose_mode)
	test_mode.add_theme_font_size_override("font_size", 11)
	test_mode.add_theme_color_override("font_color", Color("#33363A"))
	test_mode.add_theme_color_override("font_hover_color", Color("#33363A"))
	test_mode.add_theme_stylebox_override("normal", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false, true))
	test_mode.add_theme_stylebox_override("hover", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false, true))
	row.add_child(test_mode)
	for spec in [
		["Play", Color("#0066CC")],
		["Pause", Color("#777777")],
		["Stop", Color("#CC5555")],
		["Reset", Color("#D4841D")],
		["Record", Color("#888888")]
	]:
		var action_name := str(spec[0])
		var btn := Button.new()
		btn.text = ""
		btn.tooltip_text = host.viewport_capture.HINT if action_name == "Record" else action_name
		btn.custom_minimum_size = Vector2(30, 24)
		btn.add_theme_constant_override("icon_max_width", 14)
		btn.icon = host._get_toolbar_icon(action_name, Color.WHITE if action_name == "Record" else Color("#222222"))
		btn.add_theme_color_override("icon_normal_color", spec[1])
		btn.add_theme_color_override("icon_hover_color", spec[1].lightened(0.12))
		btn.add_theme_color_override("icon_pressed_color", spec[1].darkened(0.12))
		btn.set_meta("accent_color", spec[1])
		btn.add_theme_stylebox_override("normal", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false))
		btn.add_theme_stylebox_override("hover", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false,true))
		btn.add_theme_stylebox_override("pressed", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(true))
		btn.add_theme_stylebox_override("disabled", preload("res://addons/roblox_studio/studio_chrome_theme.gd").tool_style(false))
		btn.add_theme_color_override("icon_disabled_color", Color("#B3B5B8"))
		btn.pressed.connect(func() -> void:
			_on_studio_test_control_pressed(action_name)
		)
		host.studio_test_control_buttons[action_name] = btn
		row.add_child(btn)
	_refresh_studio_test_control_states()
	return row

func _choose_mode(index: int) -> void:
	if index < 0 or index >= TEST_MODES.size(): return
	if not host._is_studio_editing_locked(false) and not host.is_restoring_history and not host._studio_playtest_stopping:
		host.studio_test_mode = TEST_MODES[index]
	_refresh_studio_test_control_states()

func start_mode(mode: String) -> void:
	if not TEST_MODES.has(mode) or host._is_studio_editing_locked() or host.is_restoring_history or host._studio_playtest_stopping: return
	_choose_mode(TEST_MODES.find(mode))
	host._start_studio_playtest()

func handle_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed: return false
	var key := event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	if key not in [KEY_F5, KEY_F8] or (key == KEY_F8 and event.shift_pressed): return false
	if host.studio_operation_busy or host.is_restoring_history or host._studio_playtest_stopping or host._is_text_input_focused(): return false
	var focused: Window = Window.get_focused_window()
	if is_instance_valid(focused) and focused != host.get_window(): return false
	for popup in host.get_window().get_embedded_subwindows():
		if popup.visible and (popup.exclusive or popup is Popup): return false
	# Stop also works while a test is preparing; its generation check
	# prevents the async scene snapshot from resuming the canceled session.
	if event.shift_pressed:
		if not host.studio_playtest_active: return false
		var viewport: SubViewport = host._get_studio_subviewport()
		if viewport:
			var field := viewport.gui_get_focus_owner()
			if field is LineEdit or field is TextEdit or field is SpinBox: return false
		host._on_studio_menu_action(402, "Test")
	elif not host.studio_playtest_active and not host.is_gizmo_dragging and not host.is_box_selecting and not host.is_dragging:
		host._on_studio_menu_action(407 if key == KEY_F8 else 401, "Test")
	else:
		return false
	return true

func _refresh_studio_test_control_states() -> void:
	if is_instance_valid(mode_button):
		mode_button.select(maxi(0, TEST_MODES.find(host.studio_test_mode)))
		mode_button.disabled = host.studio_playtest_active
		mode_button.tooltip_text = host.tr("Test: F5   •   Run: F8   •   Stop: Shift+F5")
	for action_variant in host.studio_test_control_buttons.keys():
		var action_name := str(action_variant)
		var button := host.studio_test_control_buttons[action_variant] as Button
		if button == null or not is_instance_valid(button):
			continue
		button.disabled = (
			not (action_name in ["Pause", "Stop", "Reset", "Record"])
			if host.studio_playtest_active
			else action_name in ["Pause", "Stop", "Reset"]
		)
		if action_name == "Reset" and host.studio_playtest_active and host.studio_test_mode == "Run": button.disabled = true
		if action_name == "Play":
			button.tooltip_text = {"Test": host.tr("Test (F5)"), "Run": host.tr("Run without a player (F8)"), "Test Here": host.tr("Test in front of the current camera")}.get(host.studio_test_mode, "Test")
		elif action_name == "Stop":
			button.tooltip_text = host.tr("Stop (Shift+F5)")
		elif action_name == "Pause":
			button.tooltip_text = host.tr("Resume") if host.studio_playtest_paused else host.tr("Pause")
			var glyph := preload("res://addons/roblox_studio/studio_tool_glyphs.gd")
			button.icon = glyph.texture(host, "Play" if host.studio_playtest_paused else "Pause")
		if host._studio_playtest_preparing and action_name in ["Pause", "Reset"]:
			button.disabled = true
	for action_variant in host.mobile_studio_action_buttons.keys():
		var action_name := str(action_variant)
		var mobile_button := host.mobile_studio_action_buttons[action_variant] as Button
		if mobile_button == null or not is_instance_valid(mobile_button):
			continue
		mobile_button.disabled = (
			not (action_name in ["Stop", "Reset"])
			if host.studio_playtest_active
			else action_name in ["Stop", "Reset"]
		)
		if host._studio_playtest_preparing and action_name == "Reset":
			mobile_button.disabled = true
	if host.mobile_studio_joystick_base != null:
		host.mobile_studio_joystick_base.visible = not host.studio_playtest_active

func _set_studio_playtest_ui_locked(locked: bool) -> void:
	if locked:
		if not host._ribbon_controller.part_key.is_empty(): host._set_shape("Select")
		host.studio_playtest_control_state.clear()
		var controls: Array[Control] = []
		_collect_studio_controls(host.main_container, controls)
		var stop_button := host.studio_test_control_buttons.get("Stop") as Button
		var reset_button := host.studio_test_control_buttons.get("Reset") as Button
		var pause_button := host.studio_test_control_buttons.get("Pause") as Button
		var test_menu: MenuButton = host.main_container.find_child("TestMenu", true, false)
		for control in controls:
			if control == null or not is_instance_valid(control):
				continue
			if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.has_method("is_output_control") and host.studio_layout_state.is_output_control(control):
				continue
			if control == host.viewport_container_node or (host.viewport_container_node != null and host.viewport_container_node.is_ancestor_of(control)):
				continue
			if control == test_menu: continue
			if control == stop_button or control == reset_button or control==pause_button or control == host.studio_test_control_buttons.get("Record"):
				continue
			if host.studio_test_mode=="Run" and control==host.shape_buttons.get("Select"):continue
			if host.studio_test_mode=="Run":
				var appearance:Node=control
				var appearance_control:=false
				while appearance!=null and appearance!=host.main_container:
					if appearance.name in ["RibbonColorControl","RibbonMaterialControl"]:appearance_control=true;break
					appearance=appearance.get_parent()
				if appearance_control:continue
			if (is_instance_valid(host.explorer_dock_panel) and (control==host.explorer_dock_panel or host.explorer_dock_panel.is_ancestor_of(control))) or (is_instance_valid(host.properties_dock_panel) and (control==host.properties_dock_panel or host.properties_dock_panel.is_ancestor_of(control))):
				continue
			var state := {
				"node": control,
				"mouse_filter": control.mouse_filter,
				"focus_mode": control.focus_mode,
			}
			if control is BaseButton:
				state["disabled"] = (control as BaseButton).disabled
				(control as BaseButton).disabled = true
			elif control is LineEdit:
				state["editable"] = (control as LineEdit).editable
				(control as LineEdit).editable = false
			elif control is TextEdit:
				state["editable"] = (control as TextEdit).editable
				(control as TextEdit).editable = false
			elif control is SpinBox:
				state["editable"] = (control as SpinBox).editable
				(control as SpinBox).editable = false
			control.mouse_filter = Control.MOUSE_FILTER_IGNORE
			control.focus_mode = Control.FOCUS_NONE
			host.studio_playtest_control_state.append(state)
		if host.viewport_container_node != null:
			host.viewport_container_node.mouse_filter = Control.MOUSE_FILTER_STOP
			host.viewport_container_node.focus_mode = Control.FOCUS_ALL
			host.viewport_container_node.call_deferred("grab_focus")
		if stop_button != null:
			stop_button.disabled = false
			stop_button.mouse_filter = Control.MOUSE_FILTER_STOP
			stop_button.focus_mode = Control.FOCUS_ALL
		if host.transform_gizmo_root != null:
			host.transform_gizmo_root.visible = false
		host._clear_selection_box_visual()
	else:
		for state in host.studio_playtest_control_state:
			var control_variant: Variant = state.get("node")
			if not is_instance_valid(control_variant) or not (control_variant is Control):
				continue
			var control := control_variant as Control
			control.mouse_filter = int(state.get("mouse_filter", Control.MOUSE_FILTER_STOP))
			control.focus_mode = int(state.get("focus_mode", Control.FOCUS_NONE))
			if control is BaseButton and state.has("disabled"):
				(control as BaseButton).disabled = bool(state["disabled"])
			elif control is LineEdit and state.has("editable"):
				(control as LineEdit).editable = bool(state["editable"])
			elif control is TextEdit and state.has("editable"):
				(control as TextEdit).editable = bool(state["editable"])
			elif control is SpinBox and state.has("editable"):
				(control as SpinBox).editable = bool(state["editable"])
		host.studio_playtest_control_state.clear()
		# Stop restores the scene with no selected objects. Do not retain the
		# enabled state saved for the selected objects from the previous scene.
		host._refresh_part_flags()
	_refresh_studio_test_control_states()

func _collect_studio_controls(root: Node, output: Array[Control]) -> void:
	if root == null:
		return
	for child in root.get_children(true):
		if child is Control:
			output.append(child as Control)
		_collect_studio_controls(child, output)

func _on_studio_test_control_pressed(action_name: String) -> void:
	match action_name:
		"Play":
			start_mode(host.studio_test_mode)
		"Pause":
			host._toggle_studio_playtest_pause()
		"Stop":
			host._stop_studio_playtest()
		"Reset":
			if host.studio_test_mode != "Run": host._reset_studio_playtest_character()
		"Record":
			host.viewport_capture.toggle(host)

func _capture_studio_viewport() -> void:
	host.viewport_capture.screenshot(host)
