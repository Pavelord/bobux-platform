extends VBoxContainer

const Library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
const Profile = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const Creations = preload("res://addons/roblox_studio/toolbox_creations_panel.gd")
const Models = preload("res://addons/roblox_studio/toolbox_local_models.gd")
const Published = preload("res://addons/roblox_studio/toolbox_published_models.gd")
const Glyph = preload("res://addons/roblox_studio/toolbox_glyph.gd")
const Navigation = preload("res://addons/roblox_studio/toolbox_catalog_navigation.gd")
var host: Node
var _catalog: VBoxContainer
var _results: VBoxContainer
var _routing := Navigation.new()
var _creations: Creations
var _models: Models
var _published: Published
var _personal: HBoxContainer
var _personal_buttons: Array[Button] = []
var _nav: Array[Button] = []
var _previous_kind := 0
signal asset_requested(asset_id: String)
signal prefab_requested(prefab_id: String)
signal legacy_requested
var items: ItemList
var _search: LineEdit
var _kind: OptionButton
var _category: OptionButton
var _info: Label
var _page_label: Label
var _previous: Button
var _next: Button
var _preview: Button
var _audio: AudioStreamPlayer
var _timer: Timer
var _offset := 0
var _page_generation := 0
var _thumbnail_jobs := {}
const PAGE_SIZE := 24

const Page = preload("res://addons/roblox_studio/toolbox_catalog_page.gd")
const Shelf = preload("res://addons/roblox_studio/toolbox_shelf.gd")
var _shelf := Shelf.new()
var _scope := Shelf.Scope.ALL
var _entries: Array = []
var _reload: Button
var _insert: Button
var _favorite: Button
var _details: Glyph
var _notice: Label
var _menu: PopupMenu
var _menu_id := ""
var _server_started := false
var _audio_request := 0

static func library_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 13
	for type_ in ["Button", "OptionButton", "LineEdit", "Label", "ItemList", "TabContainer"]:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_selected_color"]:
			result.set_color(key, type_, Color("#263238"))
		result.set_color("font_unselected_color", type_, Color("#596579"))
		result.set_color("font_placeholder_color", type_, Color("#778397"))
		result.set_color("font_disabled_color", type_, Color("#929cac"))
	for type_ in ["Button", "OptionButton", "LineEdit", "ItemList"]:
		result.set_stylebox("normal" if type_ != "ItemList" else "panel", type_, _surface("#ffffff", "#d5dde8", 7))
		result.set_stylebox("focus", type_, _surface("#00000000", "#3985eb", 7))
		if type_ in ["Button", "OptionButton"]:
			result.set_stylebox("hover", type_, _surface("#edf4ff", "#b1cff4", 7))
			result.set_stylebox("pressed", type_, _surface("#dceaff", "#8db8ef", 7))
			result.set_stylebox("disabled", type_, _surface("#f2f4f7", "#e2e7ee", 7))
	result.set_stylebox("selected", "ItemList", _surface("#e6f0ff", "#b1cff4", 3))
	result.set_stylebox("selected_focus", "ItemList", _surface("#dceaff", "#8db8ef", 3))
	result.set_stylebox("panel", "TabContainer", _surface("#f5f7fa", "#d5dde8", 6))
	result.set_stylebox("tab_selected", "TabContainer", _surface("#ffffff", "#d5dde8", 9))
	result.set_stylebox("tab_unselected", "TabContainer", _surface("#edf0f5", "#d5dde8", 9))
	result.set_stylebox("tab_hovered", "TabContainer", _surface("#e6f0ff", "#b1cff4", 9))
	return result

static func _surface(fill: String, border: String, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(border)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	_build_navigation()
	_catalog = VBoxContainer.new()
	_catalog.name = "ToolboxCatalog"
	_catalog.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalog.add_theme_constant_override("separation", 5)
	add_child(_catalog)
	_personal = HBoxContainer.new()
	_personal.name = "CreationTypes"
	_personal.hide()
	add_child(_personal)
	var personal_group := ButtonGroup.new()
	for i in 2:
		var b := _button(_personal, ["CreationScripts", "CreationModels"][i], ["Скрипты", "Модели"][i], "Мои материалы")
		b.toggle_mode = true
		b.button_group = personal_group
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.button_pressed = i == 0
		b.pressed.connect(_show_personal.bind(i))
		_personal_buttons.append(b)
	_creations = Creations.new()
	_creations.host = host
	_creations.name = "ToolboxCreations"
	_creations.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_creations.hide()
	add_child(_creations)
	_models = Models.new()
	_models.host = host
	_models.name = "ToolboxLocalModels"
	_models.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_models.hide()
	add_child(_models)
	_published = Published.new()
	_published.hide()
	_published.dismissed.connect(_set_scope.bind(Shelf.Scope.ALL))
	add_child(_published)
	var search_row := HBoxContainer.new()
	_catalog.add_child(search_row)
	_search = LineEdit.new()
	_search.name = "ToolboxSearch"
	_search.accessibility_name = "Поиск по названию или идентификатору"
	_search.tooltip_text = "Enter: перейти к результатам. id:… — только точное совпадение."
	_search.placeholder_text = "Поиск по названию или ID"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_row.add_child(_search)
	_reload = _button(search_row, "RefreshCatalog", "↻", "Обновить каталог Toolbox")
	_reload.pressed.connect(_refresh_server_catalog.bind(true))
	var filters := HBoxContainer.new()
	_catalog.add_child(filters)
	_kind = OptionButton.new()
	_kind.name = "AssetKind"
	_kind.accessibility_name = "Тип материала"
	_kind.add_item("Модели")
	_kind.add_item("Звуки")
	_kind.add_item("Механики")
	_kind.add_item("Мои скрипты")
	_kind.add_item("Эффекты")
	_kind.add_item("2D Assets")
	_kind.fit_to_longest_item = false
	_kind.clip_text = true
	_kind.custom_minimum_size.x = 100
	filters.add_child(_kind)
	_category = OptionButton.new()
	_category.accessibility_name = "Категория"
	_category.fit_to_longest_item = false
	_category.clip_text = true
	_category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filters.add_child(_category)
	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_color_override("font_color", Color("#985113"))
	_notice.add_theme_font_size_override("font_size", 11)
	_notice.hide()
	_catalog.add_child(_notice)
	_results = VBoxContainer.new()
	_results.name = "CatalogResults"
	_results.size_flags_vertical = SIZE_EXPAND_FILL
	_results.add_theme_constant_override("separation", 4)
	_catalog.add_child(_results)
	items = ItemList.new()
	items.name = "LibraryItems"
	items.accessibility_name = "Результаты поиска"
	items.accessibility_description = "Enter: добавить. F3: подробности. Page Up и Page Down: смена страницы. Esc: к поиску."
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items.max_text_lines = 2
	items.allow_rmb_select = true
	items.add_theme_font_size_override("font_size", 11)
	_results.add_child(items)
	items.resized.connect(_fit_items)
	_menu = PopupMenu.new()
	add_child(_menu)
	_menu.id_pressed.connect(_context_action)
	var pages := HBoxContainer.new()
	_results.add_child(pages)
	_previous = _button(pages, "PreviousPage", "‹", "Предыдущая страница")
	_page_label = Label.new()
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.add_theme_font_size_override("font_size", 11)
	pages.add_child(_page_label)
	_next = _button(pages, "NextPage", "›", "Следующая страница")
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.max_lines_visible = 2
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info.add_theme_font_size_override("font_size", 11)
	_results.add_child(_info)
	var actions := HBoxContainer.new()
	_results.add_child(actions)
	_details = Glyph.new(Glyph.Icon.DETAILS, "InspectAsset", "Подробнее · F3")
	_details.pressed.connect(_routing.inspect)
	actions.add_child(_details)
	_favorite = _button(actions, "FavoriteAsset", "☆", "Добавить в избранное")
	_favorite.pressed.connect(_toggle_favorite)
	_preview = _button(actions, "PreviewSound", "▶", "Прослушать / остановить звук")
	_preview.pressed.connect(_preview_sound)
	_insert = _button(actions, "InsertAsset", "Добавить", "Добавить в сцену · Enter")
	_insert.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_insert.pressed.connect(_insert_selected)
	var legacy := _button(_results, "LocalAssets", "Примитивы и мои модели…", "Классический Toolbox: открывает личные модели и загружает облачный список, если он доступен")
	legacy.clip_text = true
	legacy.pressed.connect(func(): legacy_requested.emit())
	_audio = AudioStreamPlayer.new()
	_audio.finished.connect(_stop_preview)
	add_child(_audio)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = 0.18
	add_child(_timer)
	_timer.timeout.connect(refresh)
	_search.text_changed.connect(_queue_search)
	_search.text_submitted.connect(_focus_results)
	_kind.item_selected.connect(_change_kind)
	_category.item_selected.connect(func(_index): _offset = 0; refresh())
	_previous.pressed.connect(func(): _offset = maxi(0, _offset - PAGE_SIZE); refresh())
	_next.pressed.connect(func(): _offset += PAGE_SIZE; refresh())
	items.item_selected.connect(_select)
	items.item_activated.connect(_insert_item)
	items.item_clicked.connect(_context_menu)
	items.gui_input.connect(_results_key)
	_routing.build(self, search_row, filters)
	_routing.front.published_requested.connect(_show_published)
	visibility_changed.connect(_visibility)
	_update_categories()
	_open_catalog_if_visible.call_deferred()


func _build_navigation() -> void:
	var row := HBoxContainer.new()
	row.name = "ToolboxCollections"
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	var group := ButtonGroup.new()
	var labels := ["Creator Store · Каталог Bobux", "Избранное на этом устройстве", "Недавние на этом устройстве", "Creations · Мои скрипты и модели"]
	for i in 4:
		var b := Glyph.new(i, ["All", "Favorites", "Recent", "Creations"][i], labels[i])
		b.flat = false
		row.add_child(b)
		b.custom_minimum_size.y = 35
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 0
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var active: bool = state in ["pressed", "hover_pressed"]
			var style := StyleBoxFlat.new()
			style.bg_color = Color("#EAF3FF") if active else (Color("#EDF1F5") if state == "hover" else Color("#FFFFFF"))
			style.border_width_bottom = 2 if active else 1
			style.border_color = Color("#226DE4") if active else Color("#D9DEE5")
			b.add_theme_stylebox_override(state, style)
		b.pressed.connect(_set_scope.bind(i))
		b.gui_input.connect(_tab_key.bind(i))
		_nav.append(b)


func _tab_key(event: InputEvent, index: int) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return
	if event.keycode not in [KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END]:
		return
	_nav[index].accept_event()
	var next := wrapi(index + (1 if event.keycode == KEY_RIGHT else -1), 0, _nav.size())
	if event.keycode in [KEY_HOME, KEY_END]:
		next = 0 if event.keycode == KEY_HOME else _nav.size() - 1
	_nav[next].button_pressed = true
	_nav[next].grab_focus()
	_set_scope(next)


func _change_kind(index: int) -> void:
	if index == Page.Kind.SCRIPTS:
		_kind.select(_previous_kind)
		open_script()
		return
	_previous_kind = index
	_offset = 0
	_routing.change_kind(index)
	_update_categories()
	refresh()


func open_script(id := "") -> void:
	_show_personal(0)
	if not id.is_empty():
		_creations.open_local(id)


func open_model(id := "") -> void:
	_show_personal(1)
	if not id.is_empty():
		_models.open_local(id)


func _show_published() -> void:
	if not _routing.front.is_visible_in_tree(): return
	_page_generation += 1
	_timer.stop()
	_stop_preview()
	_catalog.hide()
	_published.open_snapshot()


func _show_personal(index: int) -> void:
	_published.hide()
	_nav[3].button_pressed = true
	_personal_buttons[index].button_pressed = true
	_page_generation += 1
	_timer.stop()
	_stop_preview()
	_catalog.hide()
	_personal.show()
	_models.visible = index == 1
	_creations.visible = index == 0


func _button(parent: Node, key: String, caption: String, hint: String) -> Button:
	var button := Button.new()
	button.name = key
	button.text = caption
	button.tooltip_text = hint
	button.accessibility_name = hint
	button.custom_minimum_size = Vector2(26, 24)
	parent.add_child(button)
	return button


func _fit_items() -> void:
	var cards := _kind.selected == Page.Kind.MODELS
	var available := maxi(80, int(items.size.x) - 30)
	var columns := clampi(floori(available / 75.0), 1, 6) if cards else 1
	var width := maxi(62, floori(float(available) / columns) - 6)
	var icon := mini(96, width - 8)
	items.max_columns = columns
	items.fixed_column_width = width
	items.icon_mode = ItemList.ICON_MODE_TOP if cards else ItemList.ICON_MODE_LEFT
	items.fixed_icon_size = Vector2i(icon, icon) if cards else Vector2i.ZERO


func _visibility() -> void:
	if not is_visible_in_tree():
		_page_generation += 1
		_thumbnail_jobs.clear()
		_stop_preview()
		return
	_open_catalog_if_visible.call_deferred()


func _open_catalog_if_visible() -> void:
	if not _catalog.is_visible_in_tree() or DisplayServer.get_name() == "headless":
		return
	if not _server_started:
		_server_started = true
		_refresh_server_catalog()
	elif _kind.selected == Page.Kind.MODELS:
		_start_thumbnails()


func _refresh_server_catalog(force: bool = false) -> void:
	if _reload.disabled:
		return
	_reload.disabled = true
	_reload.text = "…"
	var previous_index := Library.loaded_server_index()
	var ok := await ToolboxAssetService.refresh_catalog(force)
	if not is_inside_tree():
		return
	_reload.disabled = false
	_reload.text = "↻"
	_notice.text = "" if ok else ToolboxAssetService.catalog_error
	_notice.visible = not _notice.text.is_empty()
	if _routing.front.visible:
		if ok:
			_update_categories(true)
			_routing.route_catalog_ready()
	elif ok and (force or previous_index != Library.loaded_server_index()):
		var selected := _selected_id()
		_update_categories(true)
		refresh(selected)
	elif _kind.selected == Page.Kind.MODELS and is_visible_in_tree() and DisplayServer.get_name() != "headless":
		_start_thumbnails()


func _update_categories(keep: bool = false) -> void:
	var old := _category.get_item_text(_category.selected) if keep and _category.selected > 0 else ""
	_category.clear()
	_category.add_item("Все категории")
	for category in Page.categories(_kind.selected, _routing.project):
		_category.add_item(category)
		if category == old:
			_category.select(_category.item_count - 1)


func _set_scope(scope: int) -> void:
	if scope == 3:
		_show_personal(1 if _personal_buttons[1].button_pressed else 0)
		return
	_published.hide()
	var return_home := scope == Shelf.Scope.ALL and _scope == Shelf.Scope.ALL and _catalog.visible
	_personal.hide()
	_creations.hide()
	_models.hide()
	_catalog.show()
	_scope = scope
	_offset = 0
	if return_home or (scope == Shelf.Scope.ALL and _routing.front.visible):
		_routing.home()
		_open_catalog_if_visible.call_deferred()
		return
	_routing.results()
	refresh()
	if not _server_started:
		_open_catalog_if_visible.call_deferred()


func _queue_search(text: String) -> void:
	_routing.resolve_search(text)
	_routing.results()
	_offset = 0
	# Don't act on old items during the short debounce or leave old preview
	# callbacks with a valid page token.
	_page_generation += 1
	_menu_id = ""
	_menu.hide()
	items.clear()
	_entries = []
	_page_label.text = "Поиск…"
	_info.text = ""
	_info.tooltip_text = ""
	for action in [_details, _previous, _next, _insert, _favorite]:
		action.disabled = true
	_stop_preview()
	_timer.start()


func _focus_results(_text: String) -> void:
	if not _results.visible:
		_routing.results()
		refresh()
	elif not _timer.is_stopped():
		refresh()
	if items.item_count:
		items.grab_focus()
		items.ensure_current_is_visible()


func _results_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	if event.keycode == KEY_ESCAPE:
		items.accept_event()
		_stop_preview()
		_search.grab_focus()
		_search.select_all()
	elif event.keycode == KEY_F3:
		items.accept_event()
		if not event.echo:
			_routing.inspect()
	elif event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		items.accept_event()
		var page := _previous if event.keycode == KEY_PAGEUP else _next
		if not page.disabled and not event.echo:
			page.pressed.emit()
			items.grab_focus()
	elif event.keycode in [KEY_HOME, KEY_END] and items.item_count > 0:
		items.accept_event()
		var index := 0 if event.keycode == KEY_HOME else items.item_count - 1
		items.select(index)
		items.ensure_current_is_visible()
		_select(index)


func refresh(keep_id: String = "") -> void:
	_timer.stop()
	_page_generation += 1
	items.clear()
	_stop_preview()
	var category := "" if _category.selected <= 0 else _category.get_item_text(_category.selected)
	var ids: Variant = _shelf.ids(_scope)
	var page := Page.query(_kind.selected, _search.text, category, PAGE_SIZE, _offset, ids, _routing.current, _routing.project)
	if _offset > 0 and _offset >= page.total:
		_offset = maxi(0, _offset - PAGE_SIZE)
		page = Page.query(_kind.selected, _search.text, category, PAGE_SIZE, _offset, ids, _routing.current, _routing.project)
	_entries = page.items
	_fit_items()
	var current := 0
	for entry in _entries:
		var icon: Texture2D = null
		if entry.type == "model":
			icon = Page.thumbnail(str(entry.get("thumbnail", "")))
		var index := items.add_item(Page.caption(entry), icon)
		items.set_item_metadata(index, entry.id)
		items.set_item_tooltip(index, "%s\n%s" % [Page.details(entry), entry.id])
		if entry.id == keep_id:
			current = index
	_next.disabled = _offset + PAGE_SIZE >= page.total
	_previous.disabled = _offset == 0
	_page_label.text = "%d–%d из %d" % [_offset + 1, _offset + items.item_count, page.total] if page.total else "Нет результатов"
	_preview.visible = _kind.selected == Page.Kind.SOUNDS
	_insert.disabled = items.item_count == 0
	_details.disabled = _insert.disabled
	_favorite.disabled = _insert.disabled
	_preview.disabled = _insert.disabled
	if items.item_count > 0:
		items.select(current)
		items.ensure_current_is_visible()
		_select(current)
	else:
		_info.text = ["Ничего не найдено. Измените запрос или категорию.", "Здесь появятся отмеченные звёздочкой объекты.", "Здесь появятся последние запросы на добавление."][_scope]
		if _scope == Shelf.Scope.RECENT and _kind.selected == Page.Kind.MODELS:
			_info.text = "Здесь появятся добавленные в сцену модели." if _shelf.recent.is_empty() else "Нет недавних моделей по этим условиям."
		elif _scope == Shelf.Scope.RECENT and _kind.selected == Page.Kind.SOUNDS:
			_info.text = "Здесь появятся добавленные в сцену звуки." if _shelf.recent.is_empty() else "Нет недавних звуков по этим условиям."
		_info.tooltip_text = _info.text
		_favorite.text = "☆"
	if _server_started and _kind.selected == Page.Kind.MODELS and is_visible_in_tree() and DisplayServer.get_name() != "headless":
		_start_thumbnails()


func _start_thumbnails() -> void:
	if not _results.is_visible_in_tree():
		return
	_page_generation += 1
	_thumbnail_jobs.clear()
	for worker in range(mini(4, _entries.size())):
		_thumbnail_worker(_entries, _page_generation, worker)


func _thumbnail_worker(entries: Array, generation: int, worker: int) -> void:
	var profile := Profile.session_key()
	for index in range(worker, entries.size(), 4):
		if generation != _page_generation or not is_visible_in_tree() or profile != Profile.session_key():
			return
		if items.get_item_icon(index) != null:
			continue
		var job := _begin_thumbnail(index, profile)
		if job.is_empty(): continue
		# The existing service verifies the pinned thumbnail checksum before
		# returning a local path. Details never fetch or decode it a second time.
		var path := await ToolboxAssetService.ensure_thumbnail(entries[index])
		if generation != _page_generation or not is_visible_in_tree():
			return
		_finish_thumbnail(job, Page.thumbnail(path) if profile == Profile.session_key() else null)


func _begin_thumbnail(index: int, profile: String) -> Dictionary:
	var entry: Dictionary = _entries[index]
	var checksum := str(entry.get("thumbnail_sha256", ""))
	# Bundled thumbnails without a digest already use refresh's local path.
	if profile.is_empty() or entry.type != "model" or not Library.Cache.valid_hash(checksum): return {}
	var job := {"page":_page_generation, "index":index, "id":entry.id, "checksum":checksum, "profile":profile}
	_thumbnail_jobs[index] = job
	return job


func _finish_thumbnail(job: Dictionary, bitmap: Texture2D) -> void:
	var index: int = job.index
	if not is_same(_thumbnail_jobs.get(index), job): return
	_thumbnail_jobs.erase(index)
	if job.page != _page_generation or not is_visible_in_tree() or job.profile != Profile.session_key(): return
	if index >= _entries.size() or index >= items.item_count or items.get_item_metadata(index) != job.id: return
	var entry: Dictionary = _entries[index]
	if entry.type != "model" or entry.id != job.id or entry.get("thumbnail_sha256") != job.checksum: return
	if bitmap != null: items.set_item_icon(index, bitmap)
	if _selected_id() == job.id: _routing.details.receive_thumbnail(job.id, job.page, bitmap)


func _selected_id() -> String:
	var selected := items.get_selected_items()
	return str(items.get_item_metadata(selected[0])) if not selected.is_empty() else ""


func _select(index: int) -> void:
	_stop_preview()
	if index < 0 or index >= _entries.size():
		return
	var entry: Dictionary = _entries[index]
	_info.text = Page.details(entry)
	_info.tooltip_text = _info.text
	var starred: bool = entry.id in _shelf.favorites
	_favorite.text = "★" if starred else "☆"
	_favorite.tooltip_text = "Убрать из избранного" if starred else "Добавить в избранное"
	_favorite.accessibility_name = _favorite.tooltip_text


func _toggle_favorite() -> void:
	var id := _selected_id()
	if id.is_empty():
		return
	var saved := _shelf.toggle(id)
	if _scope == Shelf.Scope.FAVORITES:
		refresh()
	else:
		_select(items.get_selected_items()[0])
	if not saved:
		_info.text = "Избранное изменено только до закрытия Studio."


func _stop_preview() -> void:
	_audio_request += 1
	_audio.stop()
	_preview.text = "▶"
	_preview.disabled = items.item_count == 0


func _preview_sound() -> void:
	if _audio.playing:
		_stop_preview()
		return
	var id := _selected_id()
	if id.is_empty() or _kind.selected != Page.Kind.SOUNDS:
		return
	_audio_request += 1
	var ticket := _audio_request
	_preview.disabled = true
	var ok := await ToolboxAssetService.ensure_asset(id)
	if ticket != _audio_request or not is_visible_in_tree() or _selected_id() != id:
		return
	_preview.disabled = false
	if not ok:
		_info.text = ToolboxAssetService.last_error
		return
	var entry := Library.get_asset(id)
	_audio.stream = Library.load_sound(str(entry.get("file", "")))
	if _audio.stream != null:
		_audio.play()
		_preview.text = "■"
	else:
		_info.text = "Не удалось воспроизвести звук."


func _insert_selected() -> void:
	var selected := items.get_selected_items()
	if not selected.is_empty():
		_insert_item(selected[0])


func _insert_item(index: int) -> void:
	if not _results.is_visible_in_tree():
		return
	if not _timer.is_stopped():
		refresh()
		return
	if index < 0 or index >= items.item_count:
		return
	_stop_preview()
	var id := str(items.get_item_metadata(index))
	# Only the dock can confirm that a model or sound was inserted into the scene.
	if _kind.selected in [Page.Kind.MODELS, Page.Kind.SOUNDS]:
		var expected := "model" if _kind.selected == Page.Kind.MODELS else "sound"
		if index < _entries.size() and _entries[index].id == id and _entries[index].type == expected and Library.type_for_id(id) == expected:
			asset_requested.emit(id)
		return
	if not _shelf.record(id):
		_info.text = "Недавние сохранены только до закрытия Studio."
	if id.begins_with("project:"):
		if is_instance_valid(host) and index < _entries.size() and _entries[index].id == id:
			host._activate_toolbox_entry(_entries[index].record)
	elif id.begins_with("prefab:"):
		prefab_requested.emit(id.substr(7))
	else:
		asset_requested.emit(id)
	if _scope == Shelf.Scope.RECENT:
		refresh.call_deferred(id)


func record_inserted_asset(id: String, profile: String, page: int) -> void:
	if profile.is_empty() or profile != Profile.session_key() or Library.type_for_id(id) not in ["model", "sound"]:
		return
	var saved := _shelf.record(id)
	# Defer rebuilding ItemList until its activation has returned. A late reply
	# must not replace another results page, selection, or open F3 details.
	_sync_recent_asset.call_deferred(id, profile, page, saved)


func _sync_recent_asset(id: String, profile: String, page: int, saved: bool) -> void:
	if page != _page_generation or profile != Profile.session_key() or not _results.is_visible_in_tree():
		return
	if _kind.selected != Page.lookup_kind(id) or not _timer.is_stopped() or _selected_id() != id:
		return
	if _scope == Shelf.Scope.RECENT:
		refresh(id)
	if not saved:
		_info.text = "Недавние сохранены только до закрытия Studio."


func _context_menu(index: int, pos: Vector2, mouse_button: int) -> void:
	if mouse_button != MOUSE_BUTTON_RIGHT or index < 0 or index >= items.item_count:
		return
	items.select(index)
	_select(index)
	_menu_id = _selected_id()
	_menu.clear()
	_menu.add_item("Подробнее · F3", 5)
	_menu.add_item("Добавить", 1)
	_menu.add_item(_favorite.tooltip_text, 2)
	_menu.add_item("Скопировать ID", 3)
	if _preview.visible:
		_menu.add_item("Прослушать", 4)
	_menu.position = Vector2i(items.get_screen_transform() * pos)
	_menu.reset_size()
	_menu.popup()


func _context_action(action: int) -> void:
	if _selected_id() != _menu_id or _menu_id.is_empty():
		return
	match action:
		1: _insert_selected()
		2: _toggle_favorite()
		3: DisplayServer.clipboard_set(_menu_id)
		4: _preview_sound()
		5: _routing.inspect()
