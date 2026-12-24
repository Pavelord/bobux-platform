extends Node
## Desktop workspace. Keep live tabs, windows and commands owned by Studio;
## this layer only adapts the available space and routes existing actions.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const Desktop := preload("res://addons/roblox_studio/studio_desktop_chrome.gd")
const GLYPHS := {
	"toolbox": "M2 5h10v7H2zM5 5V3h4v2M2 8h10M7 8v1",
	"explorer": "M2 2h3v3H2zM3.5 5v6H8M3.5 7H8M8 5.5h4v3H8zM8 10h4v3H8z",
	"properties": "M2 3h10M2 7h10M2 11h10M5 1.5v3M9 5.5v3M6 9.5v3",
	"focus": "M2 5V2h3M9 2h3v3M12 9v3H9M5 12H2V9",
	"restore": "M5 2v3H2M12 5H9V2M9 12V9h3M2 9h3v3",
	"fold": "M2 9l5-5 5 5", "unfold": "M2 5l5 5 5-5",
	"previous": "M9 2L4 7l5 5", "next": "M5 2l5 5-5 5",
	"map": "M1.5 4L7 1l5.5 3v6L7 13l-5.5-3zM1.5 4L7 7l5.5-3M7 7v6",
	"code": "M4 4L1 7l3 3M10 4l3 3-3 3M8 2L6 12",
}
var host: Node
var layout: Node
var ribbon: Control
var search: HBoxContainer
var documents: HBoxContainer
var toolbar_options: MenuButton
var view_options: MenuButton
var buttons := {}
var icons := {}
var tab_scroll: ScrollContainer
var tab_rail: HBoxContainer
var previous: Button
var next: Button
var fold: Button
var focus: Button
var assistant: Button
var ribbon_folded := false
var _focus_tools := false
var _last_focus := false
var _reveal_pending := false

func configure(studio: Node, state: Node) -> void:
	host = studio
	layout = state
	ribbon = host.main_container.get_node("ToolbarContainer")
	for key in GLYPHS:
		icons[key] = Chrome.svg('<path d="%s" fill="none" stroke="#32638E" stroke-width="1.45" stroke-linejoin="round" stroke-linecap="round"/>' % GLYPHS[key])
	_build_dock_controls()
	search = preload("res://addons/roblox_studio/studio_workspace_search.gd").new()
	search.configure(host)
	documents = preload("res://addons/roblox_studio/studio_document_switcher.gd").new()
	documents.configure(host)
	_build_documents()
	Desktop.install(host,self)
	toolbar_options = preload("res://addons/roblox_studio/studio_toolbar_options.gd").new()
	toolbar_options.configure(host, layout, self)
	view_options = preload("res://addons/roblox_studio/studio_view_options.gd").new()
	view_options.configure(host, layout)
	# Long names and messages must not push the inspector off the screen.
	for label: Label in [host.properties_title_label, host.toolbar_status_label]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.mouse_entered.connect(func(): label.tooltip_text = label.text)
	host.toolbar_status_label.custom_minimum_size.x = 240
	host.explorer_search_edit.clear_button_enabled = true
	host.properties_filter_edit.clear_button_enabled = true
	for key in host.ribbon_tab_buttons:
		if key not in ["Learn", "+"]: host.ribbon_tab_buttons[key].pressed.connect(_expand_tools)
	host.main_container.resized.connect(_fit_chrome)
	_fit_chrome()
	# Both sides must participate in the split, otherwise the first ~250 px
	# of drag merely cancel the old implicit offset of the minimum-width dock.
	host.right_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.toolbox_dock_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for split_name in ["MainSplit", "WorkspaceAndDocksSplit"]:
		var split: SplitContainer = layout.splits[split_name]
		split.resized.connect(_fit_dock.bind(split))
		split.minimum_size_changed.connect(_fit_dock.bind(split))
		_fit_dock(split)
	sync()
	reveal_active_tab()

func _fit_dock(split: SplitContainer) -> void:
	if not is_inside_tree() or split.size.x <= 0 or split.get_child_count() < 2: return
	var left: bool = split == layout.splits.MainSplit
	var dock: Control = host.toolbox_dock_panel if left else host.right_side
	if not dock.visible or dock.get_parent() != split: return
	var other: Control = split.get_child(1 if left else 0)
	var separation := split.get_theme_constant("separation")
	var usable := maxf(split.size.x - separation, 1.0)
	# The wide Explorer reflects a personal layout, never force it on all
	# users. Keep at least a practical viewport on smaller displays.
	var preferred := 280.0 if left else clampf(usable * 0.21, 264, 350)
	if not left and layout.wide_explorer:
		preferred = clampf(usable - 440.0, 264, 554)
	var target := maxf(dock.get_combined_minimum_size().x + 6, preferred)
	# With two expanding panes Godot 4.7 positions the separator's center
	# on the full width then floors the first pane. Aim for the middle
	# of that pixel, leaving any subsequent user drag as a real offset.
	var span := roundf(target) + 0.5 * separation + (0.5 if left else -0.5)
	var ratio := other.size_flags_stretch_ratio * span / maxf(1, split.size.x - span)
	if not is_equal_approx(dock.size_flags_stretch_ratio, ratio):
		dock.size_flags_stretch_ratio = ratio

func fit_docks() -> void:
	_fit_dock(layout.splits.MainSplit)
	_fit_dock(layout.splits.WorkspaceAndDocksSplit)

func _fit_chrome() -> void:
	var width: float = host.main_container.size.x
	# The mezzanine shortcuts are icon-only; tooltips and Home retain each name.
	for key in buttons:
		buttons[key].text = ""
	host.toolbar_status_label.custom_minimum_size.x = clampf(width * 0.16, 120, 240)


func _tool(key: String, hint: String) -> Button:
	var button := Button.new()
	button.name = key.capitalize() + "Button"
	button.tooltip_text = hint
	button.icon = icons[key]
	button.custom_minimum_size = Vector2(26, 24)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var active: bool = state in ["pressed", "hover_pressed"]
		var style := Chrome.tool_style(false, state == "hover")
		if active:
			style.bg_color = Color("#CADFF4") if state == "hover_pressed" else Color("#DDEBFB")
			style.border_color = Color("#2677C5")
			style.border_width_bottom = 2
		style.content_margin_left = 6
		style.content_margin_right = 6
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_pressed_color", Color("#135D9C"))
	button.add_theme_color_override("font_hover_pressed_color", Color("#135D9C"))
	button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.35))
	return button

func _build_dock_controls() -> void:
	var menu: HBoxContainer = host.main_container.get_node("MenuBar").get_child(0)
	for key in ["toolbox", "explorer", "properties"]:
		var btn := _tool(key, key.capitalize())
		btn.name = "Toggle" + key.capitalize()
		btn.toggle_mode = true
		btn.pressed.connect(_toggle_panel.bind(key))
		menu.add_child(btn)
		buttons[key] = btn
		var panel: Control = layout.panels[key]
		var float_button: Button = panel.find_child("FloatDockButton", true, false)
		var header: HBoxContainer = float_button.get_parent()
		_style_inspector_header(header)
		layout.docks._refresh_button(key)

func _style_inspector_header(header: HBoxContainer) -> void:
	header.custom_minimum_size.y = 24
	header.add_theme_constant_override("separation", 1)
	# Toolbox has a leading view selector, other docks start with the title.
	var title: Label
	for child in header.get_children():
		if child is Label:
			title = child
			break
	if not is_instance_valid(title): return
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color("#232629"))
	title.add_theme_font_size_override("font_size", 12)
	header.draw.connect(func(): header.draw_rect(Rect2(Vector2.ZERO, header.size), Desktop.BAND))
	header.resized.connect(header.queue_redraw)
	var padding := Control.new()
	padding.name = "TitleInset"
	padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var balance := 0.0
	for child in header.get_children():
		if not child is Button: continue
		if child.name != "SwitchToolboxAssistant":
			child.custom_minimum_size = Vector2(22, 21)
		child.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		child.add_theme_color_override("icon_normal_color", Color("#666B73"))
		var width: float = child.get_combined_minimum_size().x + 1
		balance += width if child.get_index() > title.get_index() else -width
	if absf(balance) > 1:
		padding.custom_minimum_size.x = absf(balance) - 1
		header.add_child(padding)
		if balance > 0: header.move_child(padding, 0)

func _toggle_panel(key: String) -> void:
	var show_panel: bool = host._script_focus_mode or not layout.panels[key].visible
	if key == "toolbox" and host.toolbox_content_tabs.current_tab != 0: show_panel = true
	if host._script_focus_mode: host._set_script_focus_mode(false)
	host._set_tool_window_visible(key, show_panel)

func _build_documents() -> void:
	var tabs: HBoxContainer = host.document_tabs_container
	var background: PanelContainer = tabs.get_parent()
	tab_rail = HBoxContainer.new()
	tab_rail.name = "DocumentRail"
	tab_rail.add_theme_constant_override("separation", 2)
	background.add_child(tab_rail)
	previous = _tool("previous", "Earlier documents")
	previous.pressed.connect(func(): tab_scroll.scroll_horizontal -= 140)
	tab_rail.add_child(previous)
	tab_scroll = ScrollContainer.new()
	tab_scroll.name = "OpenDocuments"
	tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.scroll_horizontal_by_default = true
	tab_scroll.follow_focus = true
	tab_rail.add_child(tab_scroll)
	tabs.reparent(tab_scroll, false)
	# Keep the insertion marker for Studio, but not a phantom two pixels
	# after the last tab which would keep the Next arrow enabled.
	host.document_tab_spacer.hide()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for child in tabs.get_children(): _prepare_tab(child)
	tabs.child_entered_tree.connect(_prepare_tab)
	next = _tool("next", "Later documents")
	next.pressed.connect(func(): tab_scroll.scroll_horizontal += 140)
	tab_rail.add_child(next)
	tab_rail.add_child(documents)
	documents.minimum_size_changed.connect(_fit_documents)
	fold = _tool("fold", "Collapse ribbon")
	fold.pressed.connect(_toggle_fold)
	tab_rail.add_child(fold)
	focus = _tool("focus", "Focus workspace")
	focus.toggle_mode = true
	focus.pressed.connect(_toggle_focus)
	tab_rail.add_child(focus)
	tab_rail.resized.connect(_fit_documents)
	tabs.minimum_size_changed.connect(_fit_documents)
	tab_scroll.resized.connect(reveal_active_tab)
	var bar := tab_scroll.get_h_scroll_bar()
	bar.changed.connect(_sync_arrows)
	bar.value_changed.connect(func(_value): _sync_arrows())
	_fit_documents()

func _prepare_tab(node: Node) -> void:
	if not node is Button: return
	var tab := node as Button
	tab.custom_minimum_size.y = 26
	tab.clip_text = true
	tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var map: bool = tab == host.document_tab_button
	tab.icon = icons.map if map else icons.code
	if map: tab.mouse_entered.connect(func(): tab.tooltip_text = tab.text)
	else: tab.gui_input.connect(documents.tab_input.bind(tab))

func _fit_documents() -> void:
	# Base overflow on the rail, not the scroll viewport: the two arrows
	# themselves consume space and must disappear when all tabs fit again.
	if not is_instance_valid(focus) or not is_instance_valid(fold): return
	var extra := documents.get_combined_minimum_size().x + 2 if documents.visible else 0.0
	var overflow: bool = host.document_tabs_container.get_combined_minimum_size().x + fold.get_combined_minimum_size().x + focus.get_combined_minimum_size().x + 4 + extra > tab_rail.size.x
	previous.visible = overflow
	next.visible = overflow
	_sync_arrows()

func _sync_arrows() -> void:
	var bar := tab_scroll.get_h_scroll_bar()
	previous.disabled = bar.value <= 0
	next.disabled = bar.value >= bar.max_value - bar.page - 1

func reveal_active_tab() -> void:
	if _reveal_pending or not is_inside_tree(): return
	_reveal_pending = true
	get_tree().process_frame.connect(_reveal, CONNECT_ONE_SHOT)

func _reveal() -> void:
	_reveal_pending = false
	if not is_instance_valid(host): return
	documents.sync()
	_fit_documents()
	var id: int = host.active_document_script_id
	var tab: Button = host.script_document_buttons.get(id) if id else host.document_tab_button
	if not id:
		# A very long place name can exceed the remaining width after Focus.
		# Show the beginning of that tab instead of aligning its clipped tail.
		tab_scroll.scroll_horizontal = 0
	elif is_instance_valid(tab) and not tab.is_queued_for_deletion():
		tab_scroll.ensure_control_visible(tab)
	if id and host.open_scripts.has(id):
		_fit_script_actions(host.open_scripts[id])
	_sync_arrows()

func _fit_script_actions(page: Control) -> void:
	var actions := page.get_node_or_null("ScriptActions") as HBoxContainer
	if actions == null: return
	# Keep per-tab validation/messages distinct from the workspace-wide Output.
	for action in actions.get_children():
		if action is Button and action.text == "Output":
			action.text = "Script Log"
			action.tooltip_text = "Show validation and messages for this script only"
	var scroll := ScrollContainer.new()
	scroll.name = "ScriptActionsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_horizontal_by_default = true
	scroll.follow_focus = true
	page.add_child(scroll)
	page.move_child(scroll, 0)
	actions.reparent(scroll, false)
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _toggle_focus() -> void:
	host._set_script_focus_mode(not host._script_focus_mode)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode != KEY_F11 or not event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return
	if not host.is_visible_in_tree() or host.studio_playtest_active or host._is_text_input_focused(): return
	_toggle_focus()
	get_viewport().set_input_as_handled()

func _toggle_fold() -> void:
	if host._script_focus_mode:
		_focus_tools = not _focus_tools
		sync()
	else:
		ribbon_folded = not ribbon_folded
		layout.changed()

func _expand_tools() -> void:
	if (ribbon_folded and not host._script_focus_mode) or not ribbon.tools_scroll.get_parent().visible:
		_toggle_fold()

func sync() -> void:
	var focused: bool = host._script_focus_mode
	if focused != _last_focus:
		_focus_tools = false
		_last_focus = focused
		for page in host.open_scripts.values():
			if not is_instance_valid(page): continue
			var action := page.find_child("ScriptFocusButton", true, false) as Button
			if action: action.text = "Restore Docks" if focused else "Focus Editor"
	var chatting: bool = layout.panels.toolbox.visible and not focused and host.toolbox_content_tabs.current_tab == 1
	assistant.set_pressed_no_signal(chatting)
	for key in buttons:
		var shown: bool = layout.panels[key].visible and not focused and not (key == "toolbox" and chatting)
		buttons[key].set_pressed_no_signal(shown)
		buttons[key].tooltip_text = ("Hide " if shown else "Show ") + key.capitalize()
	focus.set_pressed_no_signal(focused)
	focus.icon = icons.restore if focused else icons.focus
	focus.text = "Restore" if focused else "Focus"
	focus.tooltip_text = ("Restore workspace" if focused else "Maximize workspace") + " (Shift+F11)"
	var folded := not _focus_tools if focused else ribbon_folded
	ribbon.set_folded(folded)
	fold.icon = icons.unfold if folded else icons.fold
	fold.tooltip_text = "Expand ribbon" if folded else "Collapse ribbon"
	_fit_documents()
