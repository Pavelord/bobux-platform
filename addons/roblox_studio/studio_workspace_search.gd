extends HBoxContainer
## Result navigation sits in the Explorer dock itself, so keyboard commands
## still belong to that window when the user floats the panel.
const ThemeHelpers := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const TagIndex := preload("res://addons/roblox_studio/studio_explorer_tag_index.gd")
const PRESETS := [
	["All parts", "is:BasePart"], ["Models", "is:Model"], ["Scripts", "is:LuaSourceContainer"],
	["Unanchored parts", "Anchored = false"], ["Non-colliding parts", "CanCollide = false"],
	["Locked parts", "Locked = true"], ["Transparent parts", "Transparency > 0"],
	["Tagged objects", 'tag:"Example"'], ["Workspace descendants", "Workspace.**"], ["Clear search", ""],
]
var host: Node
var tree: Tree
var field: LineEdit
var presets: MenuButton
var sections: MenuButton
var count: Label
var earlier: Button
var later: Button
var all_matches: Button
var refresh: Button
var _cursor := -1
var _tag_row: HBoxContainer
var _tag_delay: Timer
var _tag_query := ""
# Session-only history: searches can contain instance names and script text.
const MAX_RECENT := 12
const RECENT_BASE := 100
const CLEAR_RECENT := 99
var recent: Array[String] = []

func configure(studio: Node) -> void:
	host = studio
	tree = studio.explorer_tree
	field = studio.explorer_search_edit
	name = "ExplorerResults"
	var search_row: HBoxContainer = field.get_parent()
	search_row.get_parent().add_child(self)
	search_row.get_parent().move_child(self, search_row.get_index() + 1)
	add_theme_constant_override("separation", 1)
	field.tooltip_text = 'Search by name, is:BasePart, tag:"Light Source", Workspace.* or Anchored = true.\nCombine terms with and / or. Enter: next, Shift+Enter: previous, Esc: clear.'
	presets = _menu("SearchPresets", "Recent searches and filters", "M11 7a5 5 0 1 1-1.6-3.6 M6 4v3l2 1 M10 3h-2V1 M11 10l1.5 2 1.5-2")
	search_row.add_child(presets)
	search_row.move_child(presets, field.get_index() + 1)
	presets.get_popup().about_to_popup.connect(_list_searches)
	_list_searches()

	presets.get_popup().id_pressed.connect(_preset)
	count = Label.new()
	count.name = "Count"
	count.clip_text = true
	count.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_theme_font_size_override("font_size", 11)
	count.add_theme_color_override("font_color", Color("#375A79"))
	add_child(count)
	earlier = _action("Previous", "Previous result (Shift+Enter)", "M2 9l5-5 5 5", step.bind(-1))
	later = _action("Next", "Next result (Enter)", "M2 5l5 5 5-5", step.bind(1))
	all_matches = _action("SelectMatches", "Select all matches (Ctrl+A in tree)", "M1 2h8v8H1zM4 5h9v8H4z", select_matches)
	refresh = _action("RefreshMatches", "Refresh search", "M12 5A5 5 0 1 0 12 9M12 2v3H9", host._refresh_explorer)
	_build_tag_choices()
	host.roblox_explorer.search_updated.connect(_update_results)
	tree.multi_selected.connect(_picked)
	_update_results()
	_build_sections()

func _build_tag_choices() -> void:
	_tag_row = HBoxContainer.new()
	_tag_row.name = "ExplorerTagSuggestions"
	_tag_row.visible = false
	_tag_row.add_theme_constant_override("separation", 2)
	get_parent().add_child(_tag_row)
	get_parent().move_child(_tag_row, get_index() + 1)
	for i in TagIndex.MAX_CHOICES:
		var button := Button.new()
		button.name = "TagChoice%d" % (i + 1)
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(16, 24)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_font_size_override("font_size", 11)
		button.pressed.connect(_complete_tag.bind(button))
		button.focus_exited.connect(func(): _check_tag_focus.call_deferred())
		_tag_row.add_child(button)
	_tag_delay = Timer.new()
	_tag_delay.one_shot = true
	_tag_delay.wait_time = 0.11
	_tag_delay.timeout.connect(_show_tags)
	add_child(_tag_delay)
	field.focus_entered.connect(_queue_tags)
	field.focus_exited.connect(func(): _check_tag_focus.call_deferred())


func _check_tag_focus() -> void:
	if not is_inside_tree(): return
	var owner_control := get_viewport().gui_get_focus_owner()
	if owner_control != field and (owner_control == null or owner_control.get_parent() != _tag_row):
		_hide_tags()


func _hide_tags() -> void:
	_tag_delay.stop()
	_tag_row.hide()
	_tag_query = ""


func _queue_tags() -> void:
	_hide_tags()
	if not field.has_focus() or not field.is_visible_in_tree() or host.studio_playtest_active or host.studio_operation_busy: return
	if not host.roblox_explorer.tag_index.accepts(field.text): return
	_tag_query = field.text
	_tag_delay.start()


func _show_tags() -> void:
	if not field.has_focus() or not field.is_visible_in_tree() or _tag_query != field.text: return
	if host.studio_playtest_active or host.studio_operation_busy: return
	var labels: Array[String] = host.roblox_explorer.tag_index.choices(_tag_query)
	for i in _tag_row.get_child_count():
		var button := _tag_row.get_child(i) as Button
		button.visible = i < labels.size()
		button.text = labels[i] if button.visible else ""
		button.tooltip_text = button.text
	_tag_row.visible = not labels.is_empty()


func _complete_tag(button: Button) -> void:
	if not button.is_visible_in_tree() or field.text != _tag_query: return
	if host.studio_playtest_active or host.studio_operation_busy: return
	if button.text not in host.roblox_explorer.tag_index.choices(_tag_query): return
	var query := 'tag:"' + button.text + '"'
	_hide_tags()
	_search(query)
	field.grab_focus()
	field.caret_column = field.text.length()

func _icon(path: String) -> Texture2D:
	return ThemeHelpers.svg('<path d="%s" fill="none" stroke="#32638E" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/>' % path)

func _menu(key: String, hint: String, path: String) -> MenuButton:
	var button := MenuButton.new()
	button.name = key
	button.tooltip_text = hint
	button.icon = _icon(path)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(26, 24)
	host._style_studio_popup(button.get_popup())
	return button

func _action(key: String, hint: String, path: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.name = key
	btn.tooltip_text = hint
	btn.icon = _icon(path)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.custom_minimum_size = Vector2(26, 24)
	btn.flat = true
	btn.add_theme_color_override("icon_disabled_color", Color(1,1,1,0.3))
	btn.pressed.connect(callback)
	add_child(btn)
	return btn

func _remember_query() -> void:
	var query := field.text.strip_edges()
	if query.is_empty() or not host.roblox_explorer.search_query.error.is_empty(): return
	recent.erase(query)
	recent.push_front(query)
	if recent.size() > MAX_RECENT: recent.pop_back()

func _list_searches() -> void:
	var popup := presets.get_popup()
	popup.clear()
	if not recent.is_empty():
		popup.add_separator("Recent searches")
		for i in recent.size():
			var query := recent[i]
			var label := query if query.length() <= 44 else query.left(41) + "..."
			popup.add_item(label, RECENT_BASE + i)
			popup.set_item_tooltip(popup.get_item_index(RECENT_BASE + i), query)
		popup.add_item("Clear recent searches", CLEAR_RECENT)
		popup.add_separator("Filters")
	for i in PRESETS.size():
		if i == PRESETS.size() - 1: popup.add_separator()
		popup.add_item(PRESETS[i][0], i)
		popup.set_item_tooltip(popup.get_item_index(i), PRESETS[i][1])

func _preset(id: int) -> void:
	if id == CLEAR_RECENT:
		recent.clear()
		return
	if id >= RECENT_BASE and id - RECENT_BASE < recent.size():
		_search(recent[id - RECENT_BASE])
	elif id >= 0 and id < PRESETS.size():
		_search(PRESETS[id][1])
	else:
		return
	_remember_query()
	field.grab_focus()
	field.caret_column = field.text.length()
	if field.text.begins_with("tag:"): field.select(5, field.text.length() - 1)

func _search(text_: String) -> void:
	field.text = text_
	field.text_changed.emit(text_)

func _update_results() -> void:
	visible = not field.text.strip_edges().is_empty()
	_cursor = -1
	var total: int = host.roblox_explorer.matched_ids.size()
	var error: String = host.roblox_explorer.search_query.error
	count.text = "  " + (error if not error.is_empty() else ("No results" if total == 0 else "%d result%s" % [total, "" if total == 1 else "s"]))
	for btn in [earlier, later, all_matches]: btn.disabled = total == 0
	_queue_tags()

func _picked(item: TreeItem, _column: int, selected: bool) -> void:
	if not selected or not visible or host.syncing_explorer_selection: return
	var ids: Array = host.roblox_explorer.matched_ids
	_cursor = ids.find(item.get_metadata(0))
	count.text = "  %d / %d" % [_cursor + 1, ids.size()] if _cursor >= 0 else "  %d results" % ids.size()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo: return
	if host.studio_playtest_active or host.studio_operation_busy: return
	var owner_control := get_viewport().gui_get_focus_owner()
	if owner_control == field and not event.ctrl_pressed and not event.meta_pressed:
		match event.keycode:
			KEY_KP_ENTER, KEY_ENTER, KEY_DOWN: step(-1 if event.shift_pressed else 1)
			KEY_UP: step(-1)
			KEY_ESCAPE: _search("")
			KEY_TAB:
				if event.shift_pressed or event.alt_pressed or not _tag_row.is_visible_in_tree() or field.text != _tag_query: return
				(_tag_row.get_child(0) as Button).grab_focus()
			_: return
	elif owner_control == tree and (event.ctrl_pressed or event.meta_pressed) and not event.shift_pressed and not event.alt_pressed and (event.keycode == KEY_A or event.physical_keycode == KEY_A):
		select_matches()
	else:
		return
	get_viewport().set_input_as_handled()

func step(direction: int) -> void:
	_remember_query()
	var ids: Array = host.roblox_explorer.matched_ids
	if ids.is_empty() or host._is_studio_editing_locked(false): return
	for attempt in ids.size():
		if _cursor < 0: _cursor = 0 if direction > 0 else ids.size() - 1
		else: _cursor = posmod(_cursor + direction, ids.size())
		var node := instance_from_id(ids[_cursor]) as Node
		if not is_instance_valid(node) or node.is_queued_for_deletion(): continue
		var item: TreeItem = host.roblox_explorer.find_item_for_node(tree, node)
		if item == null: continue
		var ancestor := item.get_parent()
		while ancestor != null and ancestor != tree.get_root():
			ancestor.collapsed = false
			ancestor = ancestor.get_parent()
		host._set_editor_selection([node])
		tree.scroll_to_item(item)
		count.text = "  %d / %d" % [_cursor + 1, ids.size()]
		return

func select_matches() -> void:
	_remember_query()
	if host._is_studio_editing_locked(false): return
	var hits: Array[Node] = []
	for id in host.roblox_explorer.matched_ids:
		var node := instance_from_id(id) as Node
		if is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion(): hits.append(node)
	if hits.is_empty(): return
	host._set_editor_selection(hits)
	count.text = "  %d selected" % hits.size()
	_cursor = -1

func _build_sections() -> void:
	var filter: LineEdit = host.properties_filter_edit
	var column: Control = filter.get_parent()
	var row := HBoxContainer.new()
	row.name = "PropertyNavigation"
	row.add_theme_constant_override("separation", 3)
	column.add_child(row)
	column.move_child(row, filter.get_index())
	filter.reparent(row, false)
	filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections = _menu("JumpToSection", "Jump to a property section", "M1 3h1m3 0h8M1 7h1m3 0h8M1 11h1m3 0h8")
	row.add_child(sections)
	sections.get_popup().about_to_popup.connect(_list_sections)
	sections.get_popup().id_pressed.connect(_section)

func _list_sections() -> void:
	var popup := sections.get_popup()
	popup.clear()
	for body in host.inspector_panel.get_children():
		if not body.has_meta("section_title") or not body.get_meta("header").visible: continue
		var title: String = body.get_meta("section_title")
		popup.add_item(title, body.get_index() + 10)
	if popup.item_count == 0:
		popup.add_item("No sections", 0)
		popup.set_item_disabled(0, true)
		return
	popup.add_separator()
	popup.add_item("Expand all", 1)
	popup.add_item("Collapse all", 2)

func _section(id: int) -> void:
	if id < 1 or host._is_studio_editing_locked(false): return
	for body in host.inspector_panel.get_children():
		if not body.has_meta("section_title"): continue
		var header: Button = body.get_meta("header")
		if not header.visible or (id > 2 and body.get_index() + 10 != id): continue
		if body.visible != (id != 2): header.pressed.emit()
		if id > 2:
			# Wait for the opened body to contribute to the scroll range.
			get_tree().process_frame.connect(_scroll_to_section.bind(header), CONNECT_ONE_SHOT)
			break

func _scroll_to_section(header: Button) -> void:
	if not is_instance_valid(header) or not header.is_inside_tree(): return
	var scroll := host.inspector_panel.get_parent() as ScrollContainer
	if scroll != null: scroll.scroll_vertical = int(header.position.y)
