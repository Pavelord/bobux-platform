extends VBoxContainer
## Toolbox > Creations > Scripts. Only explicit account actions use the network.
const Store = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const Dialog = preload("res://addons/roblox_studio/toolbox_script_dialog.gd")
const Scene = preload("res://addons/roblox_studio/toolbox_script_scene.gd")
const Cloud = preload("res://addons/roblox_studio/toolbox_script_cloud.gd")
var host: Node
var remote: RefCounted
var _items: ItemList
var _search: LineEdit
var _location: OptionButton
var _status: Label
var _review: Button
var _edit: Button
var _sync: Button
var _tools: HBoxContainer
var _remove: Button
var _list: Array = []
var _owner := ""
var _serial := 0
var _waiting := false
var _dialog: Window


func _ready() -> void:
	remote = Cloud.new(self)
	add_theme_constant_override("separation", 6)
	var switch_row := HBoxContainer.new()
	add_child(switch_row)
	_location = OptionButton.new()
	_location.name = "ScriptLocation"
	_location.add_item("Скрипты · на устройстве")
	_location.add_item("Скрипты · мой аккаунт")
	_location.size_flags_horizontal = SIZE_EXPAND_FILL
	_location.clip_text = true
	_location.fit_to_longest_item = false
	switch_row.add_child(_location)
	_location.item_selected.connect(_switch)
	_button(switch_row, "RefreshScripts", "↻", "Обновить список", _refresh)
	_search = LineEdit.new()
	_search.name = "ScriptSearch"
	_search.placeholder_text = "Поиск по названию или типу"
	_search.clear_button_enabled = true
	add_child(_search)
	_search.text_changed.connect(func(_text: String): _populate())
	_search.text_submitted.connect(func(_text: String):
		if _items.item_count:
			_items.grab_focus()
			_items.ensure_current_is_visible())
	_tools = HBoxContainer.new()
	add_child(_tools)
	var create := _button(_tools, "NewScript", "+ Новый", "Создать черновик Luau", _show.bind("edit", {}))
	create.size_flags_horizontal = SIZE_EXPAND_FILL
	_button(_tools, "SelectionScript", "Из Explorer", "Скопировать выбранный скрипт из проекта", _capture)
	_button(_tools, "ImportScript", "Файл", "Открыть текст .luau или .lua", _choose_file)
	_items = ItemList.new()
	_items.name = "ScriptDrafts"
	_items.size_flags_vertical = SIZE_EXPAND_FILL
	_items.custom_minimum_size.y = 54
	_items.add_theme_font_size_override("font_size", 12)
	_items.max_columns = 1
	_items.max_text_lines = 2
	_items.add_theme_constant_override("v_separation", 6)
	add_child(_items)
	_items.item_selected.connect(func(_i: int): _selection())
	_items.item_activated.connect(func(i: int):
		_items.select(i)
		_open("review"))
	_status = Label.new()
	_status.name = "ScriptStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.max_lines_visible = 4
	add_child(_status)
	var actions := HBoxContainer.new()
	add_child(actions)
	_review = _button(actions, "ReviewScript", "Просмотр", "Проверить текст перед вставкой", _open.bind("review"))
	_review.size_flags_horizontal = SIZE_EXPAND_FILL
	_edit = _button(actions, "EditScript", "Изменить", "Редактировать черновик", _open.bind("edit"))
	_sync = _button(self, "UploadScript", "Загрузить в мой аккаунт…", "Личная копия, не публичный каталог", _open.bind("upload"))
	_remove = _button(self, "RemoveCloudScript", "Удалить из аккаунта…", "Только личная облачная копия", _confirm_remove)
	_remove.hide()
	set_process(false)
	visibility_changed.connect(_visibility)


func _button(parent: Node, key: String, caption: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.tooltip_text = hint
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _message(text: String) -> void:
	_status.text = text
	_status.tooltip_text = text


func _visibility() -> void:
	if not is_visible_in_tree():
		_forget_account()
		set_process(false)
		return
	set_process(true)
	open_local()


func _process(_delta: float) -> void:
	if _owner != Store.session_key():
		_forget_account()
		open_local()


func _forget_account() -> void:
	_serial += 1
	_waiting = false
	_owner = ""
	if is_instance_valid(_dialog):
		if _dialog is Dialog:
			_dialog.clear_private_text()
		else:
			_dialog.hide()
		_dialog.queue_free()
		_dialog = null
	_list.clear()
	_items.clear()
	_search.clear()
	_message("")


func open_local(id := "") -> void:
	_location.select(0)
	_search.clear()
	_switch(0, id)


func _switch(index: int, id := "") -> void:
	_serial += 1
	_waiting = false
	_owner = Store.session_key()
	_search.clear()
	_tools.visible = index == 0
	_sync.visible = index == 0
	_remove.visible = index == 1
	_edit.text = "Изменить" if index == 0 else "Копия"
	_edit.tooltip_text = "Редактировать черновик" if index == 0 else "Создать локальный черновик из облачной копии"
	if _owner.is_empty():
		_list.clear()
		_items.clear()
		_selection()
		_message("Подождите смены аккаунта.")
		return
	_refresh(id)


func _refresh(id := "") -> void:
	if _waiting or _owner.is_empty() or _owner != Store.session_key():
		return
	if _location.selected == 0:
		_list = Store.list_local()
	else:
		_list = []
		_items.clear()
		var ticket := _start("Загружаем личные скрипты…")
		var result: Dictionary = await remote.list_scripts()
		if not _finish(ticket, result):
			return
		_list = result.scripts
	_populate(id)


func _populate(id := "") -> void:
	_items.clear()
	var query := _search.text.strip_edges().to_lower()
	var selected := 0 if id.is_empty() else -1
	for doc: Dictionary in _list:
		if not query.is_empty() and not query in (doc.title + " " + doc.script_type).to_lower():
			continue
		var text := "%s  ·  %s" % [doc.title, doc.script_type]
		var i := _items.add_item(text)
		_items.set_item_metadata(i, doc)
		_items.set_item_tooltip(i, text + "\n" + str(doc.size_bytes) + " Б · SHA-256 " + str(doc.sha256))
		if doc.id == id:
			selected = i
	if selected == -1:
		_selection()
		_message("Этот черновик недоступен в текущем профиле.")
		return
	if _items.item_count:
		_items.select(selected)
		_items.ensure_current_is_visible()
	_selection()


func _selected() -> Dictionary:
	var selected := _items.get_selected_items()
	return {} if selected.is_empty() else _items.get_item_metadata(selected[0])


func _selection() -> void:
	var doc := _selected()
	for button in [_review, _edit, _sync, _remove]:
		button.disabled = _waiting or doc.is_empty()
	if _waiting:
		return
	if doc.is_empty():
		_message("Нет совпадений." if not _search.text.is_empty() else ("Здесь появятся ваши черновики Luau." if _location.selected == 0 else "В вашем аккаунте пока нет скриптов."))
	else:
		var origin := "Личная копия" if _location.selected == 1 else "Черновик · v%d" % doc.revision
		_message("%s · %d Б\n%s" % [origin, doc.size_bytes, doc.title])


func _start(message: String) -> int:
	_serial += 1
	_waiting = true
	_selection()
	_message(message)
	return _serial


func _finish(ticket: int, result: Dictionary) -> bool:
	if not is_inside_tree() or ticket != _serial or _owner.is_empty() or _owner != Store.session_key():
		return false
	_waiting = false
	_selection()
	if not result.get("ok", false):
		_message(str(result.get("error", "Личное хранилище недоступно.")))
		return false
	return true


func _capture() -> void:
	var doc := Scene.selection(host)
	if doc.is_empty():
		_message("Выберите один скрипт в Explorer.")
		return
	_show("edit", doc)


func _choose_file() -> void:
	if is_instance_valid(_dialog) or _owner.is_empty() or _owner != Store.session_key():
		return
	var picker := FileDialog.new()
	_dialog = picker
	picker.name = "SelectScriptFile"
	picker.title = "Открыть исходный текст Luau"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.luau, *.lua", "Luau / Lua")
	picker.file_selected.connect(func(path: String):
		picker.queue_free()
		_dialog = null
		if _owner.is_empty() or _owner != Store.session_key() or not is_visible_in_tree():
			return
		var doc := Store.read_luau(path)
		if doc.has("error"):
			_message(doc.error)
			return
		_show("edit", doc))
	picker.canceled.connect(picker.queue_free)
	add_child(picker)
	picker.popup_centered_clamped(Vector2i(700, 480), 0.94)


func _open(action: String) -> void:
	var entry := _selected()
	if entry.is_empty() or _waiting or _owner.is_empty() or _owner != Store.session_key():
		return
	var doc: Dictionary
	if _location.selected == 0:
		doc = Store.read_local(entry.id)
	else:
		if action == "upload":
			return
		var ticket := _start("Проверяем исходный текст…")
		var result: Dictionary = await remote.fetch_script(entry.id)
		if not _finish(ticket, result) or _selected().get("id") != entry.id:
			return
		doc = result.script
		if action == "edit":
			doc = {"title": doc.title, "script_type": doc.script_type, "source": doc.source, "sha256": doc.sha256}
	if doc.is_empty() or doc.sha256 != entry.sha256 or doc.title != entry.title or doc.script_type != entry.script_type:
		_message("Скрипт изменился. Обновите список.")
		return
	_show(action, doc)


func _show(action: String, doc: Dictionary) -> void:
	if not is_instance_valid(host) or not is_visible_in_tree() or _owner.is_empty() or _owner != Store.session_key() or is_instance_valid(_dialog):
		return
	if not doc.is_empty():
		var error := Store.validate(str(doc.title), str(doc.script_type), str(doc.source))
		if not error.is_empty():
			_message(error)
			return
	var window := Dialog.new()
	_dialog = window
	window.saved.connect(func(id: String): open_local(id))
	window.inserted.connect(func(label: String): _message("Вставлен отключённый скрипт: " + label))
	window.upload_requested.connect(_upload)
	add_child(window)
	window.show_document(host, action, doc)


func _upload(payload: Dictionary) -> void:
	if _waiting or _owner.is_empty() or _owner != Store.session_key() or not is_visible_in_tree():
		return
	var ticket := _start("Отправляем личную копию…")
	var result: Dictionary = await remote.upload_script(payload)
	if not _finish(ticket, result):
		return
	var copy: Dictionary = result.script
	if copy.sha256 != payload.source.sha256_text() or copy.script_type != payload.script_type or copy.title != payload.title:
		_message("Сервер подтвердил другой текст. Проверьте копию в аккаунте.")
		return
	_message("Сохранено в вашем аккаунте. Не опубликовано.")


func _confirm_remove() -> void:
	var entry := _selected()
	if _location.selected != 1 or entry.is_empty() or _waiting or is_instance_valid(_dialog):
		return
	var confirm := ConfirmationDialog.new()
	_dialog = confirm
	confirm.name = "RemoveScriptConfirmation"
	confirm.title = "Удалить личную копию?"
	confirm.dialog_text = "Из аккаунта будет удалён скрипт «%s». Локальные черновики останутся." % entry.title
	confirm.ok_button_text = "Удалить"
	confirm.canceled.connect(confirm.queue_free)
	confirm.confirmed.connect(func():
		confirm.queue_free()
		if _waiting or _owner.is_empty() or _owner != Store.session_key() or _location.selected != 1 or _selected().get("id") != entry.id:
			return
		var ticket := _start("Удаляем личную копию…")
		var result: Dictionary = await remote.remove_script(entry.id)
		if _finish(ticket, result):
			_list.erase(entry)
			_populate())
	add_child(confirm)
	confirm.popup_centered_clamped(Vector2i(420, 160), 0.94)
