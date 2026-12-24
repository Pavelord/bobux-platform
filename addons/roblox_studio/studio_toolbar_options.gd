extends MenuButton
## Adapt the live ribbon instead of cloning actions or keeping a second
## command registry. Rebuilt tabs reuse the same local preferences.
const Catalog := preload("res://addons/roblox_studio/studio_ribbon_catalog.gd")
const Editor := preload("res://addons/roblox_studio/studio_toolbar_editor.gd")
const DEFAULT_ORDER := ["Home", "Avatar", "UI", "Script", "Model", "Plugins", "Misc", "Learn"]
# Stable IDs for existing menus, independent of user-defined ordering.
const MENU_KEYS := ["Home", "Model", "Avatar", "UI", "Script", "Plugins", "Misc", "Learn"]
var rail := preload("res://addons/roblox_studio/studio_tab_rail.gd").new()
var custom: Dictionary = {}
var editor: ConfirmationDialog
var host: Node
var layout: Node
var chrome: Node
var ribbon: Control
var tabs: HBoxContainer
var left_margin: Control
var right_margin: Control
var compact := false
var labels := true
var align_left := false
var order: Array = DEFAULT_ORDER.duplicate()
# Learn opens the same library as Script > Templates rather than a tab.
# It remains available via Visible tabs. Explicit saved layouts take priority.
var hidden_tabs: Array = ["Learn"]
var _target := ""
var _pending := false
var _peek := false

func configure(studio: Node, state: Node, workspace: Node) -> void:
	host = studio
	layout = state
	chrome = workspace
	ribbon = workspace.ribbon
	tabs = ribbon.find_child("RibbonTabs", true, false)
	left_margin = tabs.get_child(1)
	right_margin = tabs.get_child(host.ribbon_tab_buttons["+"].get_index() + 1)
	name = "ToolbarOptions"
	icon = preload("res://addons/roblox_studio/studio_chrome_theme.gd").svg('<path d="M1 3h12M1 7h12M1 11h12M5 1v4M10 5v4M6 9v4" stroke="#43576e" stroke-width="1.5"/>')
	tooltip_text = "Customize toolbar (or right-click a tab)"
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	custom_minimum_size = Vector2(30, 24)
	tabs.add_child(self)
	var menu := get_popup()
	host._style_studio_popup(menu)
	menu.hide_on_checkable_item_selection = false
	menu.add_item(tr("Manage tabs..."), 8)
	menu.add_item(tr("New tab..."), 9)
	menu.add_item(tr("Duplicate tab..."), 10)
	menu.add_item(tr("Rename tab..."), 11)
	menu.add_separator()
	menu.add_check_item("Collapse toolbar", 1)
	menu.add_check_item("Compact toolbar", 2)
	menu.add_check_item("Show labels", 3)
	menu.add_check_item("Align tabs left", 4)
	menu.add_separator()
	menu.add_item("Move left", 5)
	menu.add_item("Move right", 6)
	menu.add_separator("Visible tabs")
	for tab_name in DEFAULT_ORDER: menu.add_check_item(tab_name, 20 + MENU_KEYS.find(tab_name))
	menu.add_separator()
	menu.add_item("Reset toolbar", 7)
	menu.id_pressed.connect(_invoke)
	menu.about_to_popup.connect(_sync)
	menu.popup_hide.connect(func(): _reset_target.call_deferred())
	host.ribbon_tab_buttons["+"].tooltip_text = tr("New tab")
	rail.install(self)
	ribbon.tools_scroll.scroll_horizontal_by_default = true
	ribbon.tools.child_order_changed.connect(_refresh_later)
	ribbon.resized.connect(rail.fit_tabs)
	_apply_tabs()
	_refresh()

func _reset_target() -> void:
	if not get_popup().visible:
		_target = ""

func _input(event: InputEvent) -> void:
	if not ribbon.is_visible_in_tree() or host.studio_playtest_active or host.studio_operation_busy: return
	if event is InputEventMouseMotion and _peek and not ribbon.get_global_rect().has_point(event.position):
		_peek = false
		chrome.sync()
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT or not event.pressed: return
	if not ribbon.get_global_rect().has_point(event.position): return
	if is_instance_valid(editor) and editor.visible: return
	get_viewport().set_input_as_handled()
	_target = ""
	if rail.scroll.get_global_rect().has_point(event.position):
		for key in order:
			var tab: Button = host.ribbon_tab_buttons[key]
			if tab.visible and tab.get_global_rect().has_point(event.position):
				_target = key
				break
	if custom.has(host.active_ribbon_tab) and ribbon.tools_scroll.is_visible_in_tree() and ribbon.tools_scroll.get_global_rect().has_point(event.position):
		_tool_context(host.active_ribbon_tab, event.position)
		return
	show_popup()

func _tool_context(tab_name: String, point: Vector2) -> void:
	var slot := -1
	for group in ribbon.tools.get_children():
		if group.has_meta(&"custom_slot") and group.get_global_rect().grow(3).has_point(point):
			slot = int(group.get_meta(&"custom_slot"))
			break
		if not group.has_node("Buttons"): continue
		for tool in group.get_node("Buttons").get_children():
			if tool.has_meta(&"custom_slot") and tool.get_global_rect().has_point(point):
				slot = int(tool.get_meta(&"custom_slot"))
				break
	var popup := PopupMenu.new()
	popup.name = "RibbonCommandMenu"
	host._style_studio_popup(popup)
	popup.add_item(tr("Add tools..."), 1)
	popup.add_item(tr("Add divider"), 2)
	popup.set_item_disabled(1, custom[tab_name].size() >= Catalog.ITEMS_LIMIT)
	if slot >= 0:
		popup.add_separator()
		popup.add_item(tr("Move left"), 3)
		popup.add_item(tr("Move right"), 4)
		popup.add_item(tr("Remove divider") if custom[tab_name][slot] == Catalog.DIVIDER else tr("Remove tool"), 5)
		popup.set_item_disabled(popup.get_item_index(3), slot == 0)
		popup.set_item_disabled(popup.get_item_index(4), slot == custom[tab_name].size() - 1)
	popup.id_pressed.connect(_edit_slot.bind(tab_name, slot))
	popup.popup_hide.connect(popup.queue_free)
	host.add_child(popup)
	popup.position = Vector2i(point) if get_viewport().gui_embed_subwindows else DisplayServer.mouse_get_position()
	popup.popup()

func _edit_slot(id: int, key: String, slot: int) -> void:
	if not custom.has(key) or host._is_studio_editing_locked(): return
	if id == 1:
		open_tools(key)
		return
	var entries: Array = custom[key].duplicate()
	if id == 2:
		entries.insert(slot + 1 if slot >= 0 else entries.size(), Catalog.DIVIDER)
	elif slot >= 0 and slot < entries.size():
		if id == 5:
			entries.remove_at(slot)
		elif id in [3, 4]:
			var next := slot + (-1 if id == 3 else 1)
			if next < 0 or next >= entries.size(): return
			entries.insert(next, entries.pop_at(slot))
	set_tools(key, entries)

func _peek_tools() -> void:
	if host.studio_playtest_active or host._script_focus_mode or not chrome.ribbon_folded: return
	_peek = true
	ribbon.set_folded(false)

func _sync() -> void:
	var menu := get_popup()
	for id in range(1, 5):
		menu.set_item_checked(menu.get_item_index(id), [chrome.ribbon_folded, compact, labels, align_left][id - 1])
	var key := _target if _target != "" else str(host.active_ribbon_tab)
	var pos := order.find(key)
	menu.set_item_text(menu.get_item_index(5), "Move %s left" % key)
	menu.set_item_text(menu.get_item_index(6), "Move %s right" % key)
	menu.set_item_disabled(menu.get_item_index(5), _neighbor(pos, -1) == -1)
	menu.set_item_disabled(menu.get_item_index(6), _neighbor(pos, 1) == -1)
	menu.set_item_disabled(menu.get_item_index(9), custom.size() >= Catalog.CUSTOM_LIMIT)
	menu.set_item_disabled(menu.get_item_index(10), key == "Learn" or custom.size() >= Catalog.CUSTOM_LIMIT)
	menu.set_item_disabled(menu.get_item_index(11), not custom.has(key))
	for i in MENU_KEYS.size():
		menu.set_item_checked(menu.get_item_index(20 + i), not MENU_KEYS[i] in hidden_tabs)
		menu.set_item_disabled(menu.get_item_index(20 + i), MENU_KEYS[i] == "Home")

func _neighbor(pos: int, step: int) -> int:
	if pos < 0: return -1
	pos += step
	while pos >= 0 and pos < order.size():
		if order[pos] not in hidden_tabs: return pos
		pos += step
	return -1

func _invoke(id: int) -> void:
	if host.studio_playtest_active or host.studio_operation_busy: return
	if host._script_focus_mode: host._set_script_focus_mode(false)
	_peek = false
	match id:
		1: chrome.ribbon_folded = not chrome.ribbon_folded
		2: compact = not compact
		3: labels = not labels
		4: align_left = not align_left
		5, 6:
			var key := _target if _target != "" else str(host.active_ribbon_tab)
			var pos := order.find(key)
			var dest := _neighbor(pos, -1 if id == 5 else 1)
			if dest < 0: return
			order[pos] = order[dest]
			order[dest] = key
		7:
			chrome.ribbon_folded = false
			apply(with_custom({}))
		8, 9, 10, 11:
			var key := _target if _target != "" else str(host.active_ribbon_tab)
			if id == 8: open_manage(key)
			else: open_name("" if id == 9 else key, id == 11)
			return
		_:
			if id <= 20 or id >= 20 + MENU_KEYS.size(): return
			var key: String = MENU_KEYS[id - 20]
			if key in hidden_tabs:
				hidden_tabs.erase(key)
			else:
				hidden_tabs.append(key)
				if key == host.active_ribbon_tab: host._on_ribbon_tab_pressed("Home")
	_apply_tabs()
	_refresh()
	layout.changed()
	_sync()

func _apply_tabs() -> void:
	rail.sync()

func _refresh_later() -> void:
	if _pending or not is_inside_tree(): return
	_pending = true
	_refresh.call_deferred()

func _refresh() -> void:
	_pending = false
	if not is_inside_tree() or not is_instance_valid(host): return
	for key in order:
		var tab: Button = host.ribbon_tab_buttons[key]
		var active: bool = key == host.active_ribbon_tab
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#DCDEE1") if active else Color.TRANSPARENT
		style.set_corner_radius_all(6)
		tab.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.bg_color = Color("#E7E8EB")
		tab.add_theme_stylebox_override("hover", hover)
		tab.add_theme_color_override("font_color", Color("#22262B") if active else Color("#3E434A"))
	preload("res://addons/roblox_studio/studio_ribbon_style.gd").decorate(host,ribbon,compact,labels)
	rail.reveal()

func capture() -> Dictionary:
	return {"compact": compact, "labels": labels, "left": align_left, "tabs": order.duplicate(),
		"hidden_tabs": hidden_tabs.duplicate(), "custom": custom.duplicate(true)}

func with_custom(defaults: Dictionary) -> Dictionary:
	# Resetting the layout must never delete user-created actions.
	var result := defaults.duplicate(true)
	if not result.has("hidden_tabs"): result.hidden_tabs = ["Learn"]
	result.custom = custom.duplicate(true)
	result.tabs = DEFAULT_ORDER + custom.keys()
	return result

static func valid(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key in ["compact", "labels", "left"]:
		if value.has(key) and not value[key] is bool: return false
	var pages: Variant = value.get("custom", {})
	if not Catalog.valid_tabs(pages, DEFAULT_ORDER): return false
	var known: Array = DEFAULT_ORDER + pages.keys()
	for key in ["tabs", "hidden_tabs"]:
		if not value.has(key): continue
		if not value[key] is Array or value[key].size() > known.size(): return false
		if key == "tabs" and value[key].size() != known.size(): return false
		for tab in value[key]:
			if not tab is String or tab not in known or value[key].count(tab) != 1: return false
			if key == "hidden_tabs" and tab == "Home": return false
	return true

func apply(value: Dictionary) -> void:
	if not valid(value): return
	compact = value.get("compact", false)
	labels = value.get("labels", true)
	align_left = value.get("left", false)
	custom = value.get("custom", {}).duplicate(true)
	order = value.get("tabs", DEFAULT_ORDER + custom.keys()).duplicate()
	hidden_tabs = value.get("hidden_tabs", []).duplicate()
	if host.active_ribbon_tab in hidden_tabs or not host.active_ribbon_tab in order:
		host._on_ribbon_tab_pressed("Home")
	_apply_tabs()
	if custom.has(host.active_ribbon_tab):
		host._on_ribbon_tab_pressed(host.active_ribbon_tab)
	_refresh()

func _may_edit() -> bool:
	if host._is_studio_editing_locked() or (is_instance_valid(editor) and editor.visible): return false
	if host._script_focus_mode: host._set_script_focus_mode(false)
	return true

func open_name(source := "", rename_existing := false) -> void:
	if not _may_edit(): return
	if source != "" and not custom.has(source) and not Catalog.TABS.has(source): return
	if rename_existing and not custom.has(source): return
	if not rename_existing and custom.size() >= Catalog.CUSTOM_LIMIT:
		if host.toolbar_status_label: host.toolbar_status_label.text = tr("Remove a custom tab in Manage tabs first.")
		return
	editor = Editor.new()
	editor.edit_name(self, source, rename_existing)

func open_manage(source: String) -> void:
	if not _may_edit(): return
	editor = Editor.new()
	editor.manage(self, source)

func open_tools(key: String) -> void:
	if not custom.has(key) or not _may_edit(): return
	editor = Editor.new()
	editor.edit_tools(self, key)

func commit(value: Dictionary) -> void:
	if host._is_studio_editing_locked() or not valid(value): return
	apply(value)
	layout.changed()

func name_tab(source: String, title: String, rename_existing: bool) -> void:
	var value := capture()
	var entries: Array = value.custom.get(source, Catalog.contents(source))
	if rename_existing:
		if not custom.has(source): return
		value.tabs[value.tabs.find(source)] = title
		value.hidden_tabs.erase(source)
		value.custom.erase(source)
	else:
		value.tabs.append(title)
	value.custom[title] = entries.duplicate()
	if not valid(value) or host._is_studio_editing_locked(): return
	commit(value)
	host._on_ribbon_tab_pressed(title)
	ribbon.tools_scroll.scroll_horizontal = 0
	chrome._expand_tools()
	_refresh_later()

func set_tools(key: String, entries: Array) -> void:
	if not custom.has(key): return
	var value := capture()
	value.custom[key] = entries
	commit(value)
