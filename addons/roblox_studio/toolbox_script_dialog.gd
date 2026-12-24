extends ConfirmationDialog
## One-shot preview. No hidden compilation, network request, or Run action.
const Store = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const Scene = preload("res://addons/roblox_studio/toolbox_script_scene.gd")
const MONO = preload("res://assets/fonts/CascadiaMono.ttf")
signal saved(local_id: String)
signal inserted(label: String)
signal upload_requested(payload: Dictionary)
var _host: Node
var _document: Dictionary
var _action := ""
var _owner := ""
var _title: LineEdit
var _kind: OptionButton
var _code: CodeEdit
var _notice: Label
var _ack: CheckBox
var _initial_source := ""
var _presented := ""


func show_document(host: Node, action: String, document: Dictionary) -> void:
	_host = host
	_action = action
	_owner = Store.session_key()
	_document = document.duplicate(true)
	var editing := action == "edit"
	var uploading := action == "upload"
	name = "ToolboxScriptDialog"
	title = "Скрипт · локальный черновик" if editing else ("Загрузить личную копию" if uploading else "Просмотр скрипта")
	ok_button_text = "Сохранить на устройстве" if editing else ("Загрузить в аккаунт" if uploading else "Вставить отключённым")
	get_cancel_button().text = "Отмена" if editing or uploading else "Закрыть"
	dialog_hide_on_ok = false
	exclusive = true
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	_title = LineEdit.new()
	_title.name = "ScriptTitle"
	_title.placeholder_text = "Название"
	_title.text = str(document.get("title", ""))
	_title.editable = editing
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)
	_kind = OptionButton.new()
	_kind.name = "ScriptKind"
	for kind in Store.TYPES:
		_kind.add_item(kind)
	_kind.select(maxi(0, Store.TYPES.find(document.get("script_type", "Script"))))
	_kind.disabled = not editing
	row.add_child(_kind)
	_code = CodeEdit.new()
	_code.name = "SourcePreview"
	_code.editable = editing
	_code.gutters_draw_line_numbers = true
	_code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code.highlight_current_line = true
	_code.draw_tabs = true
	_code.indent_size = 4
	_code.add_theme_font_override("font", MONO)
	_code.add_theme_font_size_override("font_size", 14)
	_code.add_theme_color_override("background_color", Color("#f8f9fc"))
	_code.add_theme_color_override("font_color", Color("#182235"))
	_code.add_theme_color_override("line_number_color", Color("#657488"))
	_code.add_theme_color_override("current_line_color", Color("#e6eefb"))
	_code.add_theme_color_override("selection_color", Color("#aacbfa"))
	_code.custom_minimum_size = Vector2(220, 100)
	_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_initial_source = str(document.get("source", ""))
	_code.text = _initial_source.replace("\r\n", "\n")
	_presented = _code.text
	column.add_child(_code)
	var tools := HBoxContainer.new()
	column.add_child(tools)
	var stats := Label.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_theme_font_size_override("font_size", 12)
	tools.add_child(stats)
	var update := func():
		stats.text = "%d строк · %d / %d Б" % [_code.get_line_count(), _source().to_utf8_buffer().size(), Store.MAX_SOURCE]
	_code.text_changed.connect(update)
	update.call()
	var copy := Button.new()
	copy.name = "CopySource"
	copy.text = "Копировать код"
	copy.pressed.connect(func():
		if not _owner.is_empty() and _owner == Store.session_key() and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(_source())
			copy.text = "Скопировано"
		else:
			_notice.text = "Нет доступа к буферу обмена."
	)
	tools.add_child(copy)
	_notice = Label.new()
	_notice.name = "ScriptHint"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_font_size_override("font_size", 13)
	column.add_child(_notice)
	if editing:
		_notice.text = "Только на этом устройстве. Сохранение не запускает код."
	else:
		var destination := Scene.target(str(document.get("script_type", "")))
		if uploading:
			_notice.text = "Название, тип и весь исходный код будут отправлены на сервер Bobux в ваш аккаунт. Удалите ключи и пароли. Это не публикация."
		elif not destination.is_empty():
			_notice.text = "Копия появится в %s. Проверьте весь код. Включение отдельно: Properties > Enabled." % destination
		else:
			_notice.text = "ModuleScript можно скопировать. Автовставка недоступна: вызов require() не учитывает Disabled."
		var allowed := uploading or not destination.is_empty()
		_ack = CheckBox.new()
		_ack.name = "ReviewAcknowledged"
		_ack.text = "Проверил текст и разрешаю отправку" if uploading else "Я проверил исходный текст"
		_ack.visible = allowed
		column.add_child(_ack)
		get_ok_button().disabled = true
		get_ok_button().visible = allowed
		_ack.toggled.connect(func(value: bool): get_ok_button().disabled = not value or not allowed)
	confirmed.connect(_accept)
	canceled.connect(queue_free)
	popup_centered_clamped(Vector2i(700, 500), 0.94)
	if editing:
		_title.grab_focus()
		_title.select_all()


func _source() -> String:
	# Do not silently rewrite CRLF of an unchanged imported document.
	return _initial_source if _code.text == _presented else _code.text


func clear_private_text() -> void:
	_document.clear()
	_owner = ""
	_initial_source = ""
	_presented = ""
	_title.text = ""
	_code.text = ""
	_code.clear_undo_history()
	hide()


func _accept() -> void:
	if not is_visible() or not is_instance_valid(_host) or _owner.is_empty() or _owner != Store.session_key():
		_notice.text = "Профиль изменился. Откройте библиотеку заново."
		return
	if _action == "edit":
		var result := Store.save_local(_title.text, Store.TYPES[_kind.selected], _source(),
				str(_document.get("id", "")), int(_document.get("revision", 0)))
		if result.has("error"):
			_notice.text = result.error
			return
		saved.emit(result.id)
	else:
		if _ack == null or not _ack.visible or not _ack.button_pressed or _code.text != _presented \
				or _presented != _initial_source.replace("\r\n", "\n") or _initial_source.sha256_text() != _document.get("sha256"):
			_notice.text = "Проверьте полный исходный текст и подтвердите действие."
			return
		if _action == "upload":
			upload_requested.emit({"title": _document.title, "script_type": _document.script_type, "source": _initial_source})
		elif _action == "review":
			var node := Scene.insert_disabled(_host, _document, _document.sha256)
			if node == null:
				_notice.text = "Карта сейчас недоступна для вставки. Завершите Play или дождитесь загрузки."
				return
			inserted.emit(str(node.name))
		else:
			return
	hide()
	queue_free()
