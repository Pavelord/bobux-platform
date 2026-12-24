class_name GamesBuilder
extends MarginContainer

# A single flow of real lobby cards replaces three overlapping lists. Keep
# the search and selected chart when navigating back from a game's details.
enum Chart { ALL, LIVE, VISITS, CREATORS }
const CHART_NAMES := ["All", "Playing now", "Most visits", "From Bobux"]
const PAGE_SIZE := 36
const INK := Color("#212831")
const MUTED := Color("#505b66")
const ACCENT := Color("#0074bd")

var _lobby
var _chart: int = Chart.ALL
var _records: Array[Dictionary] = []
var _matches: Array[Dictionary] = []
var _revision := 0
var _next := 0
var _refresh := Button.new()
var _search := LineEdit.new()
var _count := Label.new()
var _empty := Label.new()
var _cards := HFlowContainer.new()
var _more := Button.new()


static func build(lobby) -> void:
	var view := lobby.get_node_or_null("%MainTabs/GamesView") as ScrollContainer
	if view == null:
		return
	var browser := view.get_node_or_null("GamesBrowser") as GamesBuilder
	if browser == null:
		for child in view.get_children():
			view.remove_child(child)
			child.queue_free()
		view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		view.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		browser = GamesBuilder.new()
		browser.name = "GamesBrowser"
		browser._mount(lobby)
		view.add_child(browser)
	browser._reload()


func _mount(lobby) -> void:
	_lobby = lobby
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("margin_left", 16)
	add_theme_constant_override("margin_right", 16)
	add_theme_constant_override("margin_top", 10)
	add_theme_constant_override("margin_bottom", 20)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	add_child(content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	var title := Label.new()
	title.text = "Games"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", INK)
	header.add_child(title)
	_count.name = "GamesCount"
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_count.add_theme_font_size_override("font_size", 14)
	_count.add_theme_color_override("font_color", MUTED)
	header.add_child(_count)
	_refresh.name = "GamesRefresh"
	_style_button(_refresh, "Refresh")
	_refresh.pressed.connect(_reload)
	header.add_child(_refresh)

	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 8)
	filters.add_theme_constant_override("v_separation", 8)
	content.add_child(filters)
	_search.name = "GamesSearch"
	_search.placeholder_text = "Search games or creators"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(214, 38)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.add_theme_font_size_override("font_size", 14)
	_search.add_theme_color_override("font_color", INK)
	_search.add_theme_color_override("caret_color", INK)
	_search.add_theme_color_override("font_placeholder_color", MUTED)
	_search.add_theme_stylebox_override("normal", _surface(Color.WHITE))
	_search.add_theme_stylebox_override("focus", _surface(Color.WHITE, ACCENT))
	_search.text_changed.connect(func(_value: String): _filter())
	filters.add_child(_search)
	var group := ButtonGroup.new()
	for i in CHART_NAMES.size():
		var tab := Button.new()
		tab.name = "GamesChart" + str(i)
		_style_button(tab, CHART_NAMES[i])
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = _chart == i
		tab.pressed.connect(_select_chart.bind(i))
		filters.add_child(tab)

	_empty.name = "GamesEmpty"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.add_theme_color_override("font_color", MUTED)
	_empty.hide()
	content.add_child(_empty)
	_cards.name = "GamesCards"
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	content.add_child(_cards)
	_more.name = "GamesMore"
	_style_button(_more, "Show more")
	_more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_more.pressed.connect(func(): _show_page(_next))
	_more.hide()
	content.add_child(_more)


func _reload() -> void:
	if _refresh.disabled:
		return
	_refresh.disabled = true
	_count.text = "Loading…"
	_revision += 1
	_more.hide()
	_empty.hide()
	for card in _cards.get_children():
		_cards.remove_child(card)
		card.queue_free()
	_records.clear()
	var entries: Array = await _lobby._build_discover_entries()
	if not is_inside_tree() or not is_instance_valid(_lobby): return
	var ordered: Array = _lobby._get_all_home_entries(entries)
	for entry: Dictionary in _lobby._fill_home_entries_to_limit(ordered, [], ordered.size()):
		var terms := PackedStringArray()
		for key in ["name", "owner_name", "creator", "creator_name", "owner_username", "username", "author", "created_by_username"]:
			if entry.has(key):
				terms.append(str(entry[key]).to_lower())
		_records.append({
			"entry": entry, "search": "\n".join(terms), "rank": _records.size(),
			"live": int(entry.get("active_players", 0)), "visits": _lobby._get_game_entry_visits(entry),
			"creator": _lobby._is_bobux_creator_entry(entry), "card": null,
		})
	_refresh.disabled = false
	_select_chart(_chart)


func _select_chart(index: int) -> void:
	_chart = index
	if _refresh.disabled:
		return
	_records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if _chart == Chart.LIVE and a.live != b.live:
			return a.live > b.live
		if _chart == Chart.VISITS and a.visits != b.visits:
			return a.visits > b.visits
		return a.rank < b.rank
	)
	_filter()


func _filter() -> void:
	if _refresh.disabled:
		return
	_revision += 1
	_matches.clear()
	var term := _search.text.strip_edges().to_lower()
	for record in _records:
		if record.card != null:
			record.card.hide()
		if _chart == Chart.LIVE and record.live <= 0:
			continue
		if _chart == Chart.CREATORS and not record.creator:
			continue
		if term.is_empty() or term in record.search:
			_matches.append(record)
	_count.text = "%d game%s" % [_matches.size(), "" if _matches.size() == 1 else "s"]
	_empty.visible = _matches.is_empty()
	if _records.is_empty():
		_empty.text = "No games available. Try refreshing."
	elif not term.is_empty():
		_empty.text = "No matches here. Try another name or choose All."
	elif _chart == Chart.LIVE:
		_empty.text = "Nobody is playing right now. Choose All to start a game."
	else:
		_empty.text = "No games from Bobux creators yet."
	_show_page(0)


# Only create cards (and request their thumbnails) when they are shown.
# A later search or reload cancels the previous frame-by-frame batch.
func _show_page(start: int) -> void:
	var revision := _revision
	_more.hide()
	var end := mini(start + PAGE_SIZE, _matches.size())
	var created := 0
	for i in range(start, end):
		var record := _matches[i]
		var card := record.card as Control
		if card == null:
			card = _lobby._create_smart_play_card(record.entry, record.live > 0)
			record.card = card
			_cards.add_child(card)
			created += 1
		if card.get_index() != i:
			_cards.move_child(card, i)
		card.show()
		if created == 2:
			created = 0
			await get_tree().process_frame
			if not is_inside_tree() or revision != _revision:
				return
	_next = end
	_more.visible = end < _matches.size()


static func _surface(fill: Color, edge := Color("#cbd0d5")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style


static func _style_button(button: Button, caption: String) -> void:
	button.text = caption
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", ACCENT)
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _surface(Color.WHITE))
	button.add_theme_stylebox_override("hover", _surface(Color("#ecf6fe"), ACCENT))
	button.add_theme_stylebox_override("pressed", _surface(ACCENT, ACCENT))
	button.add_theme_stylebox_override("hover_pressed", _surface(ACCENT, ACCENT))
