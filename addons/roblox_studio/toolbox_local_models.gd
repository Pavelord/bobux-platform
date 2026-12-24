extends VBoxContainer
## Studio > Toolbox > Creations > Models. Read only the active profile's
## local drafts. Insertion never goes through the cloud asset resolver.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const LocalInsert := preload("res://addons/roblox_studio/studio_local_model_insert.gd")
const Selection := preload("res://scripts/creation_hub/creator_selection.gd")
var _snapshot := {}
var _form := VBoxContainer.new()
var _name := LineEdit.new()
var host: Node
var _items := ItemList.new()
var _search := LineEdit.new()
var _details := Label.new()
var _insert := Button.new()
var _owner := ""
var _entries: Array[Dictionary] = []

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	add_child(row)
	_search.name = "ModelSearch"
	_search.placeholder_text = "Поиск моделей"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_search)
	_search.text_changed.connect(func(_value: String): _populate())
	_search.text_submitted.connect(func(_value: String):
		_items.grab_focus()
		_items.ensure_current_is_visible())
	var reload := Button.new()
	reload.text = "↻"
	reload.tooltip_text = "Обновить черновики"
	reload.name = "RefreshLocalModels"
	reload.pressed.connect(func(): open_local(_selected_id()))
	row.add_child(reload)
	_items.name = "LocalModelDrafts"
	_items.size_flags_vertical = SIZE_EXPAND_FILL
	_items.custom_minimum_size.y = 56
	_items.max_columns = 1
	_items.max_text_lines = 2
	_items.add_theme_constant_override("v_separation", 6)
	add_child(_items)
	_items.item_selected.connect(func(_index: int): _selection())
	_items.item_activated.connect(func(index: int):
		_items.select(index)
		_selection()
		_insert_selected())
	_details.name = "LocalModelStatus"
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.add_theme_font_size_override("font_size", 12)
	_details.max_lines_visible = 4
	add_child(_details)
	_insert.name = "InsertLocalModel"
	_insert.text = "Вставить в карту"
	_insert.disabled = true
	_insert.pressed.connect(_insert_selected)
	add_child(_insert)
	var capture := Button.new()
	capture.text = "Сохранить выделение…"
	capture.name = "CaptureLocalModel"
	capture.tooltip_text = "Сохранить только выбранные простые детали как новый локальный черновик"
	capture.pressed.connect(_capture)
	add_child(capture)
	_form.name = "NewLocalModel"
	_form.hide()
	add_child(_form)
	_name.name = "LocalModelName"
	_name.max_length = 80
	_name.placeholder_text = "Название модели"
	_form.add_child(_name)
	var buttons := HBoxContainer.new()
	_form.add_child(buttons)
	var save := Button.new()
	save.name = "SaveSelectionDraft"
	save.text = "Сохранить копию"
	save.size_flags_horizontal = SIZE_EXPAND_FILL
	save.pressed.connect(_save_selection)
	buttons.add_child(save)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.name = "CancelSelectionDraft"
	cancel.pressed.connect(_cancel)
	buttons.add_child(cancel)
	visibility_changed.connect(_visibility)
	_visibility()

func _cancel() -> void:
	_form.hide()
	_name.clear()
	_snapshot.clear()
	_selection()

func _capture() -> void:
	if not is_visible_in_tree() or _owner != LocalInsert.profile(): return
	_cancel()
	var record := Selection.capture(host)
	if record.has("error"):
		_details.text = str(record.error)
		_details.tooltip_text = _details.text
		return
	_snapshot = record
	_form.show()
	_name.text = str(record.name).left(80)
	_name.grab_focus()
	_name.select_all()
	_details.text = "%d дет. · Новый черновик на устройстве." % record.parts.size()

func _save_selection() -> void:
	if not _form.visible or _snapshot.is_empty() or _owner != LocalInsert.profile(): return
	var current := Selection.capture(host)
	if current != _snapshot:
		_cancel()
		_details.text = "Выделение изменилось. Нажмите «Сохранить выделение» заново."
		return
	current.erase("_selection_session")
	current["name"] = _name.text.strip_edges()
	current["created_at"] = Time.get_datetime_string_from_system(true)
	var result := Drafts.save("models", current)
	if not result.get("ok", false):
		_details.text = str(result.get("error", "Не удалось записать модель."))
		return
	_cancel()
	open_local(str(result.draft_id))
	_details.text = "Сохранено в Develop › My Creations › Models: " + str(result.name)

func _visibility() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		if _owner.is_empty(): open_local()
	else:
		_cancel()
		_owner = ""
		_entries.clear()
		_items.clear()
		_details.text = ""
		_search.clear()
		_insert.disabled = true

func _process(_delta: float) -> void:
	if _owner != LocalInsert.profile():
		_reset_profile()

func _reset_profile() -> void:
	open_local()
	_items.deselect_all()
	_insert.disabled = true
	_details.text = "Профиль изменился. Выберите модель."

func open_local(id := "") -> void:
	_cancel()
	_owner = LocalInsert.profile()
	_search.clear()
	_entries = Drafts.list_local("models", true)
	_populate(id)

func _selected_id() -> String:
	var selected := _items.get_selected_items()
	return str(_items.get_item_metadata(selected[0]).draft_id) if not selected.is_empty() else ""

func _populate(id := "") -> void:
	_items.clear()
	_insert.disabled = true
	var query := _search.text.strip_edges().to_lower()
	var selected := -1
	for item in _entries:
		if not query.is_empty() and not query in str(item.name).to_lower(): continue
		var index := _items.add_item("%s\n%d дет. · %s" % [item.name, item.part_count, Time.get_date_string_from_unix_time(int(item._modified))])
		_items.set_item_metadata(index, item)
		_items.set_item_tooltip(index, item.name)
		if item.draft_id == id: selected = index
	if not id.is_empty() and selected == -1:
		_details.text = "Этот черновик недоступен. Выберите другую модель."
	elif _items.item_count == 0:
		_details.text = "Совпадений нет." if not query.is_empty() else "Сохраните модель в Develop › Create Model."
	else:
		_items.select(maxi(0, selected))
		_items.ensure_current_is_visible()
		_selection()

func _selection() -> void:
	_insert.disabled = _selected_id().is_empty()
	if _insert.disabled: return
	var record: Dictionary = _items.get_item_metadata(_items.get_selected_items()[0])
	_details.text = "%s · %d дет.\nЛокальная копия. Исходная модель не изменится." % [record.name, record.part_count]

func _insert_selected() -> void:
	if not is_instance_valid(host) or not is_visible_in_tree() or _insert.disabled: return
	if _owner != LocalInsert.profile():
		_reset_profile()
		return
	var result := LocalInsert.insert(host, _owner, _selected_id())
	match result.get("error", ""):
		"":
			_details.text = "Вставлено: %s. Отменить: Ctrl+Z." % str(result.name)
		LocalInsert.BUSY:
			_details.text = "Завершите тестирование или текущую операцию."
		LocalInsert.MISSING:
			_details.text = "Не удалось открыть модель. Обновите список."
			_insert.disabled = true
		LocalInsert.DAMAGED:
			_details.text = "Не удалось добавить модель. Проверьте геометрию."
		_:
			_details.text = "Файл модели недоступен. Сохраните её заново в Develop."
	_details.tooltip_text = _details.text
