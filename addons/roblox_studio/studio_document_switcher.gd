extends HBoxContainer
## Menu indices are transient. Keep 64-bit instance IDs in metadata, not in
## PopupMenu's 32-bit item IDs or in names that multiple scripts can share.
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Style := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
var host: Node
var picker: MenuButton
var close: Button

func configure(studio: Node) -> void:
	host = studio
	name = "DocumentSwitcher"
	add_theme_constant_override("separation", 0)
	picker = MenuButton.new()
	picker.name = "DocumentList"
	picker.icon = _icon("M1 3h12M1 7h8M1 11h6M9 10l2 2 2-2")
	picker.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picker.tooltip_text = "Open documents (Ctrl+Tab / Ctrl+Shift+Tab)"
	picker.custom_minimum_size = Vector2(26, 24)
	add_child(picker)
	host._style_studio_popup(picker.get_popup())
	picker.get_popup().about_to_popup.connect(_list)
	picker.get_popup().id_pressed.connect(_choose)
	close = Button.new()
	close.name = "CloseActiveDocument"
	close.icon = _icon("M3 3l8 8M3 11l8-8")
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.flat = true
	close.custom_minimum_size = Vector2(26, 24)
	close.tooltip_text = "Close current script (Ctrl+W)"
	close.pressed.connect(func(): _request_close(host.active_document_script_id))
	add_child(close)
	sync()

func _icon(path: String) -> Texture2D:
	return Style.svg('<path d="%s" stroke="#32638E" fill="none" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>' % path)

func sync() -> void:
	visible = not host.open_scripts.is_empty()
	close.visible = host.active_document_script_id != 0

func _ids() -> Array[int]:
	var ids: Array[int] = [0]
	for id in host.open_scripts:
		var page: Control = host.open_scripts[id]
		if is_instance_valid(page) and not page.is_queued_for_deletion(): ids.append(id)
	return ids

func _list() -> void:
	var menu := picker.get_popup()
	menu.clear()
	for id in _ids():
		var tab: Button = host.script_document_buttons.get(id) if id else host.document_tab_button
		if not is_instance_valid(tab) or tab.is_queued_for_deletion(): continue
		var title := tab.text
		if id:
			if title.ends_with(" *"): title = "* " + title.trim_suffix(" *")
			var node := instance_from_id(id) as Node
			if is_instance_valid(node):
				var parent := Names.parent(node)
				if parent != null: title += "   /   " + Names.name_of(parent)
		var index := menu.item_count
		var short := title if title.length() <= 68 else title.left(46) + "..." + title.right(19)
		menu.add_radio_check_item(short, index)
		menu.set_item_checked(index, host.active_document_script_id == id)
		menu.set_item_tooltip(index, title)
		menu.set_item_metadata(index, id)

func _choose(index: int) -> void:
	var menu := picker.get_popup()
	if index >= 0 and index < menu.item_count:
		_show(int(menu.get_item_metadata(index)))

func _show(id: int) -> void:
	if host._is_studio_editing_locked(false): return
	if id == 0:
		host._show_viewport_document()
	elif host.open_scripts.has(id) and is_instance_valid(host.open_scripts[id]):
		host._show_script_document(id)
		var code: CodeEdit = host._find_code_edit(host.open_scripts[id])
		if code != null: code.grab_focus.call_deferred()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or host._is_studio_editing_locked(false): return
	if not event is InputEventKey or not event.pressed or event.echo or event.alt_pressed: return
	if event.keycode != KEY_TAB or not (event.ctrl_pressed or event.meta_pressed): return
	var target := get_viewport().gui_get_focus_owner()
	if target is LineEdit or (target is TextEdit and not target is CodeEdit): return
	var ids := _ids()
	if ids.size() <= 1: return
	var pos := ids.find(host.active_document_script_id)
	_show(ids[posmod(pos + (-1 if event.shift_pressed else 1), ids.size())])
	get_viewport().set_input_as_handled()

func tab_input(event: InputEvent, tab: Button) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_MIDDLE or not event.pressed: return
	for id in host.script_document_buttons:
		if host.script_document_buttons[id] == tab:
			tab.accept_event()
			_request_close(id)
			return

func _request_close(id: int) -> void:
	if not id or not host.open_scripts.has(id) or host._is_studio_editing_locked(false): return
	var page: Control = host.open_scripts[id]
	if not is_instance_valid(page) or page.is_queued_for_deletion(): return
	var code: CodeEdit = host._find_code_edit(page)
	if code != null: host._request_close_script_tab(code)
