extends VBoxContainer
## Publish As selection is always a read-only operation. No map payloads,
## credentials or remote thumbnails are needed just to select a destination.
signal selected(row: Dictionary)
signal back_requested

const View := preload("res://addons/roblox_studio/studio_publish_view.gd")
var _load: Callable
var _refresh: Button
var _use: Button
var _search: LineEdit
var _items: ItemList
var _state: Label
var _rows: Array[Dictionary] = []
var _generation := 0
var _loading := false

func setup(loader: Callable) -> void:
	name = "PublishAsPicker"
	_load = loader
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	add_child(head)
	var title := View.label("My experiences", View.INK, 19)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_refresh = View.button(head, "Refresh", false, "RefreshDestinations")
	_refresh.pressed.connect(_request)
	View.note(self, "Select a published map you own. Nothing changes until you review and choose Overwrite.")
	_search = LineEdit.new()
	_search.name = "DestinationSearch"
	_search.placeholder_text = "Search by name or map ID"
	_search.clear_button_enabled = true
	View.text_style(_search)
	add_child(_search)
	_search.text_changed.connect(_filter)
	_items = ItemList.new()
	_items.name = "DestinationList"
	_items.custom_minimum_size.y = 110
	_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items.allow_reselect = true
	_items.add_theme_stylebox_override("panel", View.outline(View.INPUT, View.LINE, 8))
	_items.add_theme_stylebox_override("selected", View.panel(Color("#304A85"), 5))
	_items.add_theme_stylebox_override("selected_focus", View.panel(Color("#334E95"), 5))
	_items.add_theme_stylebox_override("hovered", View.panel(Color("#353641"), 5))
	_items.add_theme_stylebox_override("focus", View.outline(Color.TRANSPARENT, Color("#6B8DF7"), 0))
	_items.add_theme_color_override("font_color", View.INK)
	_items.add_theme_color_override("font_selected_color", Color.WHITE)
	_items.add_theme_color_override("font_hovered_color", View.INK)
	_items.add_theme_font_size_override("font_size", 14)
	_items.add_theme_constant_override("v_separation", 14)
	_items.item_selected.connect(_select)
	_items.item_activated.connect(func(index: int):
		_select(index)
		_accept())
	add_child(_items)
	_state = View.note(self, "")
	_state.name = "DestinationState"
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	add_child(actions)
	var back := View.button(actions, "Back", false, "BackToDetails")
	back.pressed.connect(func(): back_requested.emit())
	_use = View.button(actions, "Use This Map", true, "UseDestination")
	_use.disabled = true
	_use.pressed.connect(_accept)
	hide()

func open() -> void:
	if not _load.is_valid(): return
	show()
	_search.text = ""
	_search.grab_focus()
	_request()

func dismiss() -> void:
	_generation += 1
	_loading = false
	_use.disabled = true
	_rows.clear()
	_items.clear()
	hide()

func _request() -> void:
	if not visible or _loading or not _load.is_valid(): return
	_generation += 1
	var ticket := _generation
	_loading = true
	_rows.clear()
	_items.clear()
	_use.disabled = true
	_refresh.disabled = true
	_search.editable = false
	_state.text = "Loading your published maps…"
	var result: Variant = await _load.call()
	if ticket != _generation or not visible or not is_inside_tree() or is_queued_for_deletion(): return
	_loading = false
	_refresh.disabled = false
	if not result is Dictionary or not result.get("ok", false) or not result.get("data") is Array:
		var message := str(result.get("error", "")).strip_edges() if result is Dictionary else ""
		_state.text = message.left(250) if not message.is_empty() else "Could not load maps. Try Refresh."
		return
	var owner := str(result.get("owner", ""))
	for row in result.data:
		if not row is Dictionary: continue
		var valid := true
		for field in ["id", "owner_id", "name", "cloud_version_id"]:
			if not row.get(field) is String or str(row[field]).strip_edges().is_empty():
				valid = false
				break
		if not valid or (not owner.is_empty() and row.owner_id != owner): continue
		if row.has("is_published") and row.is_published != true: continue
		_rows.append(row.duplicate(true))
	_search.editable = not _rows.is_empty()
	_filter(_search.text)

func _filter(query: String) -> void:
	if _loading: return
	var term := query.strip_edges().to_lower()
	_items.clear()
	_use.disabled = true
	for row in _rows:
		if not term.is_empty() and not str(row.name).to_lower().contains(term) and not str(row.id).to_lower().contains(term):
			continue
		var index := _items.add_item("%s   ·   %s" % [row.name, row.id])
		_items.set_item_metadata(index, row)
		_items.set_item_tooltip(index, "%s\nMap ID: %s\nVersion: %s" % [row.name, row.id, row.cloud_version_id])
	if _rows.is_empty():
		_state.text = "No eligible published maps. Go back to create a new experience."
	elif _items.item_count == 0:
		_state.text = "No matching maps. Try another name or map ID."
	else:
		_state.text = "%d published map%s" % [_items.item_count, "" if _items.item_count == 1 else "s"]

func _select(index: int) -> void:
	if _loading or index < 0 or index >= _items.item_count: return
	_items.select(index)
	_use.disabled = false
	var row: Dictionary = _items.get_item_metadata(index)
	_state.text = "Map ID: %s   ·   Version: %s" % [row.id, row.cloud_version_id]

func _accept() -> void:
	if not visible or _loading or _use.disabled: return
	var indices := _items.get_selected_items()
	if indices.size() != 1: return
	var row: Dictionary = _items.get_item_metadata(indices[0])
	_use.disabled = true
	selected.emit(row.duplicate(true))
