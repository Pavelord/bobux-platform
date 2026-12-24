extends ScrollContainer
## Six real destinations backed by the pinned Bobux catalog and the project.
## No marketplace statistics, prices, badges or script advertising are inferred.
const Library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
const Page = preload("res://addons/roblox_studio/toolbox_catalog_page.gd")
signal category(kind: int)
signal inspect_asset(id: String)
signal plugins_requested
signal local_requested
signal published_requested
const TILES := [
	["BrowseModels", "3D Assets", "Модели из каталога", Page.Kind.MODELS, preload("res://assets/studio/icons/lucide/box.svg"), "#176AC5"],
	["BrowseEffects", "Visual Effects", "Свет и эффекты Studio", Page.Kind.EFFECTS, preload("res://assets/studio/icons/lucide/palette.svg"), "#8D52BB"],
	["BrowseArt", "2D Assets", "UI и изображения проекта", Page.Kind.ART, preload("res://assets/studio/icons/lucide/images.svg"), "#007B81"],
	["BrowseGameplay", "Gameplay", "Настраиваемые механики Bobux", Page.Kind.PREFABS, preload("res://assets/studio/icons/lucide/play.svg"), "#377351"],
	["BrowsePlugins", "Plugins", "Установленные плагины проекта, не онлайн-магазин", -1, preload("res://assets/studio/icons/lucide/boxes.svg"), "#875993"],
	["BrowseAudio", "Audio", "Аудио из каталога", Page.Kind.SOUNDS, preload("res://assets/studio/icons/lucide/audio.svg"), "#AF5623"],
]
var _grid: GridContainer
var _featured: HBoxContainer
var _generation := 0
var _source_key := ""


func _ready() -> void:
	name = "Storefront"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	follow_focus = true
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	_title(column, "Категории")
	var tiles := GridContainer.new()
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 8)
	column.add_child(tiles)
	for spec in TILES:
		var b := Button.new()
		b.name = spec[0]
		b.text = spec[1]
		b.tooltip_text = spec[2]
		b.icon = spec[4]
		b.custom_minimum_size = Vector2(0, 47)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_constant_override("icon_max_width", 16)
		for state in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color"]:
			b.add_theme_color_override(state, Color(spec[5]))
		if spec[3] < 0:
			b.pressed.connect(func(): plugins_requested.emit())
		else:
			b.pressed.connect(_open.bind(spec[3]))
		tiles.add_child(b)
	var community := Button.new()
	community.name = "BrowsePublished"
	community.text = "Модели сообщества  ›"
	community.tooltip_text = "Сведения из ранее загруженного списка. Не загружает объекты или скрипты."
	community.clip_text = true
	community.add_theme_color_override("font_color", Color("#145ec6"))
	community.pressed.connect(func(): published_requested.emit())
	column.add_child(community)
	_featured = HBoxContainer.new()
	column.add_child(_featured)
	_title(_featured, "Подборка")
	var more := Button.new()
	more.text = "Все модели ›"
	more.flat = true
	more.add_theme_color_override("font_color", Color("#145EC6"))
	more.add_theme_font_size_override("font_size", 12)
	more.pressed.connect(_open.bind(Page.Kind.MODELS))
	_featured.add_child(more)
	_grid = GridContainer.new()
	_grid.columns = 3
	column.add_child(_grid)
	var local := Button.new()
	local.name = "BrowseLocal"
	local.text = "Примитивы и мои модели…"
	local.tooltip_text = "Классический Toolbox: открывает личные модели и загружает облачный список, если он доступен"
	local.clip_text = true
	local.pressed.connect(func(): local_requested.emit())
	column.add_child(local)
	visibility_changed.connect(_visibility)


func _title(parent: Node, caption: String) -> void:
	var title := Label.new()
	title.text = caption
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	parent.add_child(title)


func _open(kind: int) -> void:
	category.emit(kind)


func _visibility() -> void:
	if not is_visible_in_tree():
		_generation += 1
	else:
		update_cards.call_deferred()


func update_cards() -> void:
	if not is_visible_in_tree() or not is_instance_valid(_grid):
		return
	var entries := Library.featured_models(6)
	_featured.visible = not entries.is_empty()
	var key: String = JSON.stringify(entries.map(func(e): return e.id))
	if key != _source_key:
		_generation += 1
		_source_key = key
		for old in _grid.get_children():
			_grid.remove_child(old)
			old.queue_free()
		for entry: Dictionary in entries:
			var card := Button.new()
			card.name = "Model" + str(_grid.get_child_count())
			card.text = entry.name
			card.clip_text = true
			card.tooltip_text = Page.details(entry)
			card.size_flags_horizontal = SIZE_EXPAND_FILL
			card.custom_minimum_size.y = 92
			card.expand_icon = true
			card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			card.add_theme_font_size_override("font_size", 10)
			card.pressed.connect(_inspect.bind(entry.id))
			card.icon = Page.thumbnail(str(entry.get("thumbnail", "")))
			_grid.add_child(card)
	if DisplayServer.get_name() == "headless":
		return
	_generation += 1
	var ticket := _generation
	for i in entries.size():
		var card := _grid.get_child(i) as Button
		if card.icon != null:
			continue
		var path := await ToolboxAssetService.ensure_thumbnail(entries[i])
		if ticket != _generation or not is_visible_in_tree() or not is_instance_valid(card):
			return
		card.icon = Page.thumbnail(path)


func _inspect(id: String) -> void:
	inspect_asset.emit(id)
