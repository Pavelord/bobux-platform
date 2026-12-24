extends ScrollContainer
## Inline drawer. Filters are evaluated by the catalog before page slicing.
## No creator verification, reviews, price, or duration is made up.
const Library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
signal submitted(filters: Dictionary)
signal dismissed
var _sort: OptionButton
var _title_contains: LineEdit
var _pack: OptionButton
var _duration: OptionButton
var _animated: CheckBox
var _audio := false


func _ready() -> void:
	name = "CatalogFilters"
	follow_focus = true
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	_caption(top, "Фильтры")
	_command(top, "CloseCatalogFilters", "×", func(): dismissed.emit())
	_caption(column, "Сортировка")
	_sort = _option(column, "CatalogSort")
	var title_label := "Название содержит"
	_caption(column, title_label)
	_title_contains = LineEdit.new()
	_title_contains.name = "CatalogTitleContains"
	_title_contains.accessibility_name = title_label
	_title_contains.placeholder_text = "Слово или фраза"
	_title_contains.clear_button_enabled = true
	_title_contains.gui_input.connect(_escape.bind(_title_contains))
	_title_contains.text_submitted.connect(func(_value: String): _apply())
	column.add_child(_title_contains)
	_caption(column, "Набор автора")
	_pack = _option(column, "CatalogPack")
	_animated = CheckBox.new()
	_animated.text = "С анимациями"
	_animated.name = "Animated"
	_animated.gui_input.connect(_escape.bind(_animated))
	_animated.add_theme_color_override("font_color", Color("#243445"))
	_animated.add_theme_color_override("font_hover_color", Color("#1267BA"))
	column.add_child(_animated)
	_duration = _option(column, "AudioDuration")
	for value in ["Любая длительность", "Короче 1 с", "От 1 до 5 с", "От 5 с"]:
		_duration.add_item(value)
	_command(column, "ApplyFilters", "Применить", _apply)
	_command(column, "ResetFilters", "Сбросить фильтры", func(): submitted.emit({}))


func _option(column: Control, label: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = label
	option.accessibility_name = {"CatalogSort": "Сортировка", "CatalogPack": "Набор автора", "AudioDuration": "Длительность"}[label]
	option.gui_input.connect(_escape.bind(option))
	option.fit_to_longest_item = false
	option.clip_text = true
	column.add_child(option)
	return option


func _caption(column: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_child(label)


func _command(column: Control, key: String, text: String, run: Callable) -> void:
	var b := Button.new()
	b.name = key
	b.text = text
	b.accessibility_name = "Закрыть фильтры" if key == "CloseCatalogFilters" else text
	b.gui_input.connect(_escape.bind(b))
	b.pressed.connect(run)
	b.add_theme_color_override("font_color", Color("#1361CA"))
	column.add_child(b)


func edit(audio: bool, selected: Dictionary) -> void:
	_audio = audio
	_title_contains.text = str(selected.get("title_contains", ""))
	_animated.visible = not audio
	_animated.button_pressed = bool(selected.get("animated", false))
	_duration.visible = audio
	_duration.select(int(selected.get("duration", 0)))
	_sort.clear()
	for item in ["По релевантности", "По названию", "Сначала лёгкие файлы"]:
		_sort.add_item(item)
	if audio:
		_sort.add_item("Сначала короткие")
	_sort.select(maxi(0, ["", "name", "size_bytes", "duration"].find(selected.get("sort", ""))))
	_pack.clear()
	_pack.add_item("Все наборы")
	for pack: String in Library.packs("sound" if audio else "model"):
		_pack.add_item(pack.capitalize())
		_pack.set_item_metadata(_pack.item_count - 1, pack)
		if pack == selected.get("pack"):
			_pack.select(_pack.item_count - 1)
	show()
	scroll_vertical = 0
	_sort.grab_focus()


func _escape(event: InputEvent, target: Control) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		target.accept_event()
		dismissed.emit()


func _apply() -> void:
	var options := {}
	var title := _title_contains.text.strip_edges()
	if not title.is_empty():
		options["title_contains"] = title
	if _sort.selected > 0:
		options["sort"] = ["", "name", "size_bytes", "duration"][_sort.selected]
	if _pack.selected > 0:
		options["pack"] = _pack.get_item_metadata(_pack.selected)
	if _audio and _duration.selected > 0:
		options["duration"] = _duration.selected
	if not _audio and _animated.button_pressed:
		options["animated"] = true
	submitted.emit(options)
