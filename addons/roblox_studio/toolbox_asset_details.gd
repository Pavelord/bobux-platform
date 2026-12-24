extends ScrollContainer
## Read-only catalog facts. No loading a model, fetching code, or invoking
## a prefab when the user asks to inspect the selection.
signal dismissed
signal requested(id: String)
var asset_id := ""
var _name: Label
var _picture: TextureRect
var _preview_status: Label
var _preview_page := -1
var _facts: Label
var _description: Label
var _identity: Label
var _back: Button


func _ready() -> void:
	name = "CatalogDetails"
	follow_focus = true
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_back = _action(buttons, "CloseAssetDetails", "‹ Назад", func(): dismissed.emit())
	_action(buttons, "InsertFromDetails", "Добавить", func(): requested.emit(asset_id))
	_name = _label(column, "AssetTitle", 15)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.custom_minimum_size.y = 144
	column.add_child(_picture)
	_preview_status = _label(column, "AssetPreviewStatus", 12)
	_facts = _label(column, "AssetFacts", 12)
	_description = _label(column, "AssetSummary", 12)
	_identity = _label(column, "AssetIdentifier", 11)
	_identity.add_theme_color_override("font_color", Color("#556175"))


func _action(row: Control, key: String, caption: String, run: Callable) -> Button:
	var b := Button.new()
	b.name = key
	b.text = caption
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(run)
	b.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			b.accept_event()
			dismissed.emit())
	row.add_child(b)
	return b


func _label(column: Control, key: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = key
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	column.add_child(label)
	return label


func receive_thumbnail(id: String, page: int, icon: Texture2D) -> void:
	if not is_visible_in_tree() or page != _preview_page or id != asset_id or not _preview_status.visible: return
	if icon == null:
		_preview_status.text = "Не удалось загрузить миниатюру."
		return
	_picture.texture = icon
	_picture.show()
	_preview_status.hide()


func inspect(entry: Dictionary, icon: Texture2D, page: int) -> void:
	asset_id = str(entry.id)
	_name.text = str(entry.name)
	_identity.text = "ID: " + asset_id
	_description.text = str(entry.get("description", ""))
	_picture.texture = icon
	_picture.visible = icon != null
	_preview_page = page
	_preview_status.visible = entry.type == "model" and icon == null
	_preview_status.text = "Миниатюра пока недоступна."
	var facts := PackedStringArray()
	if entry.type in ["model", "sound"]:
		facts.append("%s · %s" % [entry.get("source", ""), entry.get("license", "")])
		var pack := str(entry.get("source_asset_id", "")).get_slice("/", 0)
		if not pack.is_empty():
			facts.append("Набор: " + pack.capitalize())
		facts.append("Категория: " + str(entry.category))
		if entry.has("format") and entry.has("size_bytes"):
			facts.append("%s · %d Б" % [str(entry.format).to_upper(), int(entry.size_bytes)])
		if entry.type == "sound" and entry.has("duration"):
			facts.append("Длительность: %.2f с" % float(entry.duration))
		if entry.type == "model" and entry.has("animations"):
			facts.append("Анимации: %d" % int(entry.animations))
	elif entry.type == "prefab":
		facts.append("Механика Bobux · " + str(entry.category))
		facts.append("Перед добавлением откроются настройки.")
	else:
		facts.append("Проект Studio · " + str(entry.category))
	_facts.text = "\n".join(facts)
	scroll_vertical = 0
	_back.grab_focus()
