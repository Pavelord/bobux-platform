extends VBoxContainer
## Read-only snapshot of an already requested classic Toolbox list. Opening
## this panel never requests models, downloads media or calls the asset loader.
const Index = preload("res://addons/roblox_studio/toolbox_public_model_index.gd")
const Store = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const BOX = preload("res://assets/studio/icons/lucide/box.svg")
signal dismissed
enum State { NOT_LOADED, LOADING, FAILED, EMPTY, UNVERIFIED, READY }
var _state := State.NOT_LOADED
var _ticket := 0
var _session := ""
var _cards := {}
var _selected_id := ""
var _back: Button
var _search: LineEdit
var _authors: OptionButton
var _status: Label
var _scroll: ScrollContainer
var _list: VBoxContainer


func _ready() -> void:
	set_process(false)
	name = "PublishedModels"
	size_flags_vertical = SIZE_EXPAND_FILL
	_back = Button.new()
	_back.name = "BackFromPublished"
	_back.clip_text = true
	_back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_back.pressed.connect(_return)
	add_child(_back)
	_search = LineEdit.new()
	_search.name = "PublishedSearch"
	_search.placeholder_text = "Название, автор или id:…"
	_search.accessibility_name = "Поиск по загруженным публичным моделям"
	_search.max_length = 170
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_value: String): _render())
	_search.text_submitted.connect(func(_value: String):
		if _list.get_child_count() and _list.get_child(0) is Button: _list.get_child(0).grab_focus())
	add_child(_search)
	_authors = OptionButton.new()
	_authors.name = "PublishedAuthorFilter"
	_authors.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_authors.accessibility_name = "Имя автора"
	_authors.tooltip_text = "Точное имя в этой выборке. У разных авторов имена могут совпадать."
	_authors.fit_to_longest_item = false
	_authors.clip_text = true
	_authors.item_selected.connect(func(_index: int):
		if _authors.is_visible_in_tree() and _check_session(): _render())
	add_child(_authors)
	_status = _label(self, "PublishedStatus", "", 12)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "PublishedCards"
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	visibility_changed.connect(_refresh_visible)
	_render()


func _label(parent: Control, key: String, caption: String, points: int) -> Label:
	var label := Label.new()
	label.name = key
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", points)
	parent.add_child(label)
	return label


func open_snapshot() -> void:
	_selected_id = ""
	_search.text = ""
	if _authors.item_count: _authors.select(0)
	show()
	if _search.visible: _search.grab_focus()
	else: _back.grab_focus()


func _refresh_visible() -> void:
	if not is_instance_valid(_list): return
	_check_session()
	_render()


func _process(_delta: float) -> void:
	_check_session()


func _check_session() -> bool:
	if _session.is_empty() or _session == Store.session_key(): return true
	_ticket += 1
	_session = ""
	set_process(false)
	_reset(State.NOT_LOADED)
	return false


func _reset(state: State) -> void:
	if _authors.get_popup().visible: _authors.get_popup().hide()
	_authors.clear()
	_cards.clear()
	_state = state
	_selected_id = ""
	_search.text = ""
	_render()


func observe_loading() -> int:
	_ticket += 1
	_session = Store.session_key()
	set_process(not _session.is_empty())
	_reset(State.LOADING if not _session.is_empty() else State.UNVERIFIED)
	return _ticket


func observe_result(ticket: int, reply: Dictionary) -> void:
	if not is_inside_tree() or ticket != _ticket or _state != State.LOADING or not _check_session(): return
	if not reply.get("ok") is bool or not reply.ok:
		_reset(State.FAILED)
		return
	if not reply.get("status") is int or reply.status != 200 or not reply.get("endpoint") is String \
			or reply.endpoint != "fetch_marketplace_models" or not reply.get("data") is Array:
		_reset(State.UNVERIFIED)
		return
	_cards = Index.project(reply.data)
	_state = State.READY if not _cards.is_empty() else (State.EMPTY if reply.data.is_empty() else State.UNVERIFIED)
	if _state == State.READY:
		# Only projected display names, never raw owner IDs or unfiltered rows.
		var unique := {}
		for card: Dictionary in _cards.values():
			unique[card.author] = true
		var names := unique.keys()
		names.sort()
		_authors.add_item("Все имена авторов")
		for author: String in names:
			_authors.add_item(author)
	_render()


func _return() -> void:
	if _selected_id.is_empty():
		dismissed.emit()
		return
	var prior := _selected_id
	_selected_id = ""
	_render()
	for card in _list.get_children():
		if card.get_meta("model_id", "") == prior:
			card.grab_focus()
			break


func _inspect(id: String, ticket: int) -> void:
	if ticket != _ticket or not is_visible_in_tree() or not _check_session() or not _cards.has(id): return
	_selected_id = id
	_render()
	_back.grab_focus()


func _render() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	if not is_visible_in_tree():
		_authors.hide()
		_status.text = ""
		return
	_back.text = "‹  Категории" if _selected_id.is_empty() else "‹  Модели сообщества"
	_search.visible = _state == State.READY and _selected_id.is_empty()
	_authors.visible = _search.visible
	match _state:
		State.NOT_LOADED: _status.text = "Список не загружен. Здесь появятся публичные карточки из окна «Примитивы и мои модели…»."
		State.LOADING: _status.text = "Загружается список моделей…"
		State.FAILED: _status.text = "Список недоступен. Повторить загрузку можно в окне «Примитивы и мои модели…»."
		State.EMPTY: _status.text = "В последней выборке нет моделей."
		State.UNVERIFIED: _status.text = "Нет карточек с однозначным публичным статусом."
		State.READY:
			if _selected_id.is_empty(): _results()
			else: _details(_cards[_selected_id])
	if _selected_id.is_empty(): _status.text = "Модели сообщества\n" + _status.text


func _results() -> void:
	var query := _search.text.strip_edges()
	var exact := query.to_lower().begins_with("id:")
	var author := _authors.get_item_text(_authors.selected) if _authors.selected > 0 else ""
	for id: String in _cards:
		var data: Dictionary = _cards[id]
		if not author.is_empty() and data.author != author: continue
		if exact:
			if id != query.substr(3).strip_edges(): continue
		elif not query.is_empty() and query.to_lower() not in (data.name + " " + data.author).to_lower():
			continue
		var button := Button.new()
		button.name = "PublishedCard" + str(_list.get_child_count())
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.text = data.name + "\n" + data.author
		button.tooltip_text = "ID: " + id
		button.accessibility_name = data.name + ", " + data.author + ", ID: " + id
		button.clip_text = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 48
		button.icon = BOX
		button.add_theme_constant_override("icon_max_width", 18)
		button.add_theme_color_override("icon_normal_color", Color("#176ac5"))
		button.set_meta("model_id", id)
		button.pressed.connect(_inspect.bind(id, _ticket))
		_list.add_child(button)
	_status.text = "В последней выборке: %d из %d · Только сведения" % [_list.get_child_count(), _cards.size()]
	if not _list.get_child_count(): _status.text = "Совпадений нет. Измените запрос."


func _details(data: Dictionary) -> void:
	_status.text = "Из последней выборки · Без вставки"
	_label(_list, "ModelTitle", data.name, 16)
	_label(_list, "ModelAuthor", "Автор: " + data.author, 13)
	_label(_list, "ModelId", "ID: " + data.id, 12)
	_label(_list, "ModelSummary", data.description if not data.description.is_empty() else "Без описания", 13)
	if not data.tags.is_empty(): _label(_list, "ModelTags", "Метки: " + ", ".join(data.tags), 12)
	if data.has("likes_count"): _label(_list, "ModelLikes", "Нравится: %d" % data.likes_count, 12)
	if data.has("uses_count"): _label(_list, "ModelUses", "Использований: %d" % data.uses_count, 12)
