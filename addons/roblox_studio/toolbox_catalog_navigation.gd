extends RefCounted
## Drill-down / back navigation. The underlying result list, metadata indices,
## selection and paging controls remain the single source of truth.
const Page = preload("res://addons/roblox_studio/toolbox_catalog_page.gd")
const Front = preload("res://addons/roblox_studio/toolbox_storefront.gd")
const Filters = preload("res://addons/roblox_studio/toolbox_filters.gd")
const Details = preload("res://addons/roblox_studio/toolbox_asset_details.gd")
const Glyph = preload("res://addons/roblox_studio/toolbox_glyph.gd")
const Shelf = preload("res://addons/roblox_studio/toolbox_shelf.gd")
var browser: Node
var front: Front
var filters: Filters
var details: Details
var bookmark: Glyph
var filter_button: Glyph
var heading: Button
var controls: HBoxContainer
var current: Dictionary = {}
var project: Array[Dictionary] = []
var _from_front := false


func build(panel: Node, search_row: HBoxContainer, filter_row: HBoxContainer) -> void:
	browser = panel
	controls = filter_row
	var title_row := HBoxContainer.new()
	browser._catalog.add_child(title_row)
	browser._catalog.move_child(title_row, 0)
	var menu := Glyph.new(Glyph.Icon.MENU, "BrowseCategories", "Выбрать категорию")
	menu.pressed.connect(home)
	title_row.add_child(menu)
	heading = Button.new()
	heading.name = "CatalogHeading"
	heading.flat = true
	heading.clip_text = true
	heading.alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.pressed.connect(home)
	title_row.add_child(heading)
	# Network refresh is secondary to discovery. Keep it accessible by name.
	browser._reload.reparent(title_row)
	browser._reload.flat = true
	bookmark = Glyph.new(Glyph.Icon.BOOKMARK, "ShowBookmarks", "Избранное на этом устройстве")
	bookmark.pressed.connect(func():
		var tab := Shelf.Scope.ALL if browser._scope == Shelf.Scope.FAVORITES else Shelf.Scope.FAVORITES
		browser._nav[tab].button_pressed = true
		browser._set_scope(tab))
	search_row.add_child(bookmark)
	filter_button = Glyph.new(Glyph.Icon.FILTER, "ShowFilters", "Фильтры и сортировка")
	filter_button.pressed.connect(_toggle_filters)
	search_row.add_child(filter_button)
	front = Front.new()
	browser._catalog.add_child(front)
	front.category.connect(browse)
	front.inspect_asset.connect(func(id: String): browse(Page.Kind.MODELS, id))
	front.local_requested.connect(func(): browser.legacy_requested.emit())
	front.plugins_requested.connect(func():
		if is_instance_valid(browser.host):
			browser.host._open_plugin_manager_dialog())
	filters = Filters.new()
	filters.hide()
	browser._catalog.add_child(filters)
	filters.submitted.connect(_apply)
	filters.dismissed.connect(_dismiss)
	details = Details.new()
	details.hide()
	browser._catalog.add_child(details)
	details.dismissed.connect(_back)
	details.requested.connect(_insert)
	_show(front)


func _show(view: Control) -> void:
	front.visible = view == front
	filters.visible = view == filters
	details.visible = view == details
	browser._results.visible = view == browser._results
	controls.visible = browser._results.visible
	filter_button.visible = view != details and browser._kind.selected in [Page.Kind.MODELS, Page.Kind.SOUNDS]
	filter_button.selected = filters.visible or not current.is_empty()
	bookmark.selected = browser._scope == Shelf.Scope.FAVORITES
	heading.text = ["Creator Store", "Избранное · на устройстве", "Недавние · на устройстве"][browser._scope]
	heading.tooltip_text = "К категориям · Bobux" if browser._scope == Shelf.Scope.ALL else "Локальный список. К категориям"
	browser._search.placeholder_text = "Модели или ID" if front.visible else "Поиск по названию или ID"


func home() -> void:
	browser._nav[0].button_pressed = true
	browser._scope = Shelf.Scope.ALL
	browser._offset = 0
	browser._search.clear()
	browser._timer.stop()
	browser._stop_preview()
	browser._page_generation += 1
	browser._kind.select(Page.Kind.MODELS)
	browser._previous_kind = Page.Kind.MODELS
	project.clear()
	current.clear()
	browser._update_categories()
	_show(front)
	front.scroll_vertical = 0


func browse(kind: int, id := "") -> void:
	browser._kind.select(kind)
	browser._search.text = id
	browser._change_kind(kind)


func change_kind(kind: int) -> void:
	project = Page.project_items(browser.host, kind)
	current.clear()
	results()


func results() -> void:
	_show(browser._results)


func resolve_search(text: String) -> void:
	var kind := Page.lookup_kind(text)
	if kind < 0:
		return
	# Exact ID targets its own type. Preserve the active shelf to avoid
	# suggesting an unfavorited item is already saved on this device.
	if browser._kind.selected != kind or not current.is_empty() or browser._category.selected > 0:
		browser._kind.select(kind)
		browser._previous_kind = kind
		change_kind(kind)
		browser._update_categories()


func inspect() -> void:
	if not browser._results.is_visible_in_tree() or not browser._timer.is_stopped():
		return
	var selection: PackedInt32Array = browser.items.get_selected_items()
	if selection.is_empty() or selection[0] >= browser._entries.size():
		return
	var index := selection[0]
	var entry: Dictionary = browser._entries[index]
	if entry.id != browser._selected_id():
		return
	browser._stop_preview()
	_show(details)
	details.inspect(entry, browser.items.get_item_icon(index), browser._page_generation)


func _back() -> void:
	results()
	if browser.items.item_count > 0:
		browser.items.grab_focus()
		browser.items.ensure_current_is_visible()
	else:
		browser._search.grab_focus()


func _insert(id: String) -> void:
	if not details.is_visible_in_tree() or not browser._timer.is_stopped() or id != browser._selected_id():
		return
	_back()
	browser._insert_selected()


func _toggle_filters() -> void:
	if filters.visible:
		_dismiss()
		return
	_from_front = front.visible
	browser._stop_preview()
	_show(filters)
	filters.edit(browser._kind.selected == Page.Kind.SOUNDS, current)


func _dismiss() -> void:
	if _from_front:
		_show(front)
	else:
		results()
	filter_button.grab_focus()


func _apply(options: Dictionary) -> void:
	current = options.duplicate()
	if current.is_empty():
		browser._category.select(0)
	browser._offset = 0
	results()
	browser.refresh()
	filter_button.grab_focus()


func route_catalog_ready() -> void:
	if front.visible:
		front.update_cards()
