extends ConfirmationDialog
## Editing is transactional: mutate only local copies until Apply. The tab
## editor never touches a place, the network, user scripts or undo history.
const Catalog := preload("res://addons/roblox_studio/studio_ribbon_catalog.gd")
const Chrome := preload("res://addons/roblox_studio/studio_desktop_chrome.gd")
var options: MenuButton
var content: VBoxContainer
var key := ""
var rename_existing := false
var field: LineEdit
var hint: Label
var chosen: Array = []
var choices: VBoxContainer
var draft: Dictionary
var tab_list: Tree
var move_up: Button
var move_down: Button
var remove: Button
var alignment: OptionButton


func init_dialog(parent: MenuButton, label: String) -> void:
	options = parent
	title = label
	name = "RibbonEditor"
	ok_button_text = tr("Apply")
	cancel_button_text = tr("Cancel")
	exclusive = true
	theme = options.host.theme
	var panel := Chrome.surface(Color("#F7F7F8"), 4)
	panel.set_content_margin_all(14)
	add_theme_stylebox_override("panel", panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	add_child(content)
	canceled.connect(queue_free)
	confirmed.connect(queue_free)
	options.host.add_child(self)


func _field(label: String) -> LineEdit:
	var box := LineEdit.new()
	box.name = "RibbonField"
	box.placeholder_text = label
	box.clear_button_enabled = true
	box.custom_minimum_size.y = 30
	content.add_child(box)
	return box


func _note() -> Label:
	var label := Label.new()
	label.name = "RibbonHint"
	label.add_theme_color_override("font_color", Color("#536174"))
	label.clip_text = true
	label.custom_minimum_size.y = 19
	content.add_child(label)
	return label


func edit_name(parent: MenuButton, source: String, renaming: bool) -> void:
	key = source
	rename_existing = renaming
	init_dialog(parent, tr("Rename tab") if renaming else (tr("Duplicate tab") if source != "" else tr("New tab")))
	ok_button_text = tr("Rename") if renaming else tr("Create")
	field = _field(tr("Tab name"))
	field.max_length = 24
	if renaming:
		field.text = source
	elif source != "":
		var candidate := source.left(19) + " Copy"
		var count := 2
		while not Catalog.valid_name(candidate, options.order):
			candidate = source.left(16) + " Copy " + str(count)
			count += 1
		field.text = candidate
	hint = _note()
	field.text_changed.connect(_validate_name)
	_validate_name(field.text)
	# Invalid names must not close the dialog when Enter is pressed.
	field.text_submitted.connect(func(_value: String):
		if not get_ok_button().disabled:
			confirmed.emit()
			hide()
	)
	confirmed.connect(func():
		if not get_ok_button().disabled:
			options.name_tab(key, field.text.strip_edges(), rename_existing)
	)
	popup_centered_clamped(Vector2i(362, 142))
	field.grab_focus()
	field.select_all()


func _validate_name(value: String) -> void:
	var others: Array = options.order.duplicate()
	if rename_existing:
		others.erase(key)
	var title_text := value.strip_edges()
	var valid := Catalog.valid_name(title_text, others)
	get_ok_button().disabled = not valid or (rename_existing and title_text == key)
	hint.text = tr("Use a unique name, up to 24 characters.") if valid or title_text.is_empty() else tr("Use a different tab name.")
	hint.add_theme_color_override("font_color", Color("#536174") if valid or title_text.is_empty() else Color("#AE322D"))


func edit_tools(parent: MenuButton, source: String) -> void:
	key = source
	chosen = parent.custom[key].duplicate()
	init_dialog(parent, tr("Add tools") + " · " + key)
	field = _field(tr("Search tools"))
	var scroll := ScrollContainer.new()
	scroll.name = "AvailableTools"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var background := Chrome.surface(Color.WHITE, 4)
	background.set_content_margin_all(4)
	scroll.add_theme_stylebox_override("panel", background)
	content.add_child(scroll)
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 1)
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(choices)
	var tools := Catalog.available()
	for id: String in tools:
		var row := HBoxContainer.new()
		row.set_meta(&"tool_id", id)
		choices.add_child(row)
		var check := CheckBox.new()
		check.name = "Selected"
		check.custom_minimum_size.y = 27
		check.text = options.host.tr(Catalog.TITLES.get(id, id))
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.button_pressed = id in chosen
		check.tooltip_text = options.host.tr(Catalog.HINTS.get(id, Catalog.GUI.get(id, id)))
		check.toggled.connect(_toggle.bind(id))
		row.add_child(check)
		var group := Label.new()
		group.text = options.host.tr(tools[id])
		group.add_theme_color_override("font_color", Color("#667384"))
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(group)
		row.set_meta(&"search", " ".join([check.text, id, group.text, check.tooltip_text]).to_lower())
	hint = _note()
	field.text_changed.connect(_filter)
	_filter("")
	confirmed.connect(func(): options.set_tools(key, chosen))
	popup_centered_clamped(Vector2i(386, 455), 0.9)
	field.grab_focus()


func _toggle(enabled: bool, id: String) -> void:
	if enabled and not id in chosen:
		chosen.append(id)
	elif not enabled:
		chosen.erase(id)
	_filter(field.text)


func _filter(query: String) -> void:
	var needle := query.strip_edges().to_lower()
	var found := 0
	for row in choices.get_children():
		row.visible = needle.is_empty() or needle in str(row.get_meta(&"search"))
		if row.visible: found += 1
		var check: CheckBox = row.get_child(0)
		check.disabled = not check.button_pressed and chosen.size() >= Catalog.ITEMS_LIMIT
	hint.text = tr("No matching tools") if found == 0 else tr("%d / %d slots used") % [chosen.size(), Catalog.ITEMS_LIMIT]


func manage(parent: MenuButton, selected: String) -> void:
	init_dialog(parent, tr("Manage tabs"))
	draft = parent.capture()
	var header := HBoxContainer.new()
	content.add_child(header)
	var label := Label.new()
	label.text = tr("Tab alignment")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	alignment = OptionButton.new()
	alignment.name = "Alignment"
	alignment.add_item(tr("Center"))
	alignment.add_item(tr("Left"))
	alignment.select(int(draft.left))
	alignment.custom_minimum_size = Vector2(114, 28)
	header.add_child(alignment)
	tab_list = Tree.new()
	tab_list.name = "TabList"
	tab_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_list.hide_root = true
	tab_list.select_mode = Tree.SELECT_ROW
	tab_list.add_theme_constant_override("v_separation", 8)
	tab_list.add_theme_color_override("font_color", Chrome.INK)
	tab_list.add_theme_color_override("font_selected_color", Color("#124E91"))
	tab_list.add_theme_stylebox_override("panel", Chrome.surface(Color.WHITE, 4))
	for state in ["selected", "selected_focus"]:
		tab_list.add_theme_stylebox_override(state, Chrome.surface(Color("#DCEAFF"), 3))
	for state in ["checked", "unchecked"]:
		tab_list.add_theme_icon_override(state, options.host.get_theme_icon(state, "CheckBox"))
	content.add_child(tab_list)
	var actions := HBoxContainer.new()
	content.add_child(actions)
	move_up = _action(actions, "MoveUp", tr("Move up"), _move.bind(-1))
	move_down = _action(actions, "MoveDown", tr("Move down"), _move.bind(1))
	remove = _action(actions, "RemoveTab", tr("Delete tab"), _remove)
	hint = _note()
	hint.text = tr("Changes take effect when you click Apply.")
	tab_list.item_selected.connect(_sync_tools)
	tab_list.item_edited.connect(_toggle_visible)
	_refresh_list(maxi(draft.tabs.find(selected), 0))
	confirmed.connect(func():
		draft.left = alignment.selected == 1
		options.commit(draft)
	)
	popup_centered_clamped(Vector2i(399, 459), 0.9)
	tab_list.grab_focus()


func _action(row: HBoxContainer, id: String, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.custom_minimum_size.y = 27
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	row.add_child(button)
	return button


func _refresh_list(selected: int) -> void:
	tab_list.clear()
	var root := tab_list.create_item()
	for i in draft.tabs.size():
		var tab: String = draft.tabs[i]
		var item := tab_list.create_item(root)
		item.set_metadata(0, tab)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, tab != "Home")
		item.set_checked(0, not tab in draft.hidden_tabs)
		item.set_text(0, tab + ("   · " + tr("Custom") if draft.custom.has(tab) else ""))
	root.get_child(selected).select(0)
	tab_list.scroll_to_item(root.get_child(selected))
	_sync_tools()


func _sync_tools() -> void:
	var item := tab_list.get_selected()
	move_up.disabled = item == null or item.get_prev() == null
	move_down.disabled = item == null or item.get_next() == null
	remove.disabled = item == null or not draft.custom.has(item.get_metadata(0))


func _toggle_visible() -> void:
	var item := tab_list.get_edited()
	if not item: return
	var tab: String = item.get_metadata(0)
	draft.hidden_tabs.erase(tab)
	if tab != "Home" and not item.is_checked(0):
		draft.hidden_tabs.append(tab)


func _move(step: int) -> void:
	var selected := tab_list.get_selected()
	if selected == null: return
	var i := selected.get_index()
	if i + step < 0 or i + step >= draft.tabs.size(): return
	draft.tabs.insert(i + step, draft.tabs.pop_at(i))
	_refresh_list(i + step)


func _remove() -> void:
	var item := tab_list.get_selected()
	if not item: return
	var tab: String = item.get_metadata(0)
	if not draft.custom.has(tab): return
	var i := item.get_index()
	draft.custom.erase(tab)
	draft.tabs.erase(tab)
	draft.hidden_tabs.erase(tab)
	_refresh_list(mini(i, draft.tabs.size() - 1))
