extends MarginContainer
## One selection key across both views. The grid only decodes visible local
## thumbnails and does not touch files during filtering or sorting.
signal selected(row: Dictionary)
signal activate
signal menu_requested
signal sort_requested(field: String)

const TEXT := Color("#34373C")
const BLUE := Color("#156BCC")
const COLS := ["label", "type", "source", "ref"]
const TITLES := ["Name", "Type", "Source", "ID / Path"]
var studio: Control
var grid := ItemList.new()
var list := Tree.new()
var empty := Label.new()
var rows: Array = []
var chosen: Dictionary = {}
var as_grid := true
var _covers := preload("res://scripts/place_editor/studio/asset_covers.gd").new()
var _thumbs := {}
var _cursor := -1

func setup(owner_control: Control) -> void:
	studio = owner_control
	name = "Results"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var white: StyleBoxFlat = studio._studio_panel_style(Color.WHITE, Color.WHITE, 0)
	var highlight: StyleBoxFlat = studio._studio_panel_style(Color("#DBECFF"), Color("#82B9F7"), 1, 4)
	var hover: StyleBoxFlat = studio._studio_panel_style(Color("#F0F3F8"), Color("#E0E7EE"), 1, 4)
	for view: Control in [grid, list]:
		add_child(view)
		view.add_theme_stylebox_override("panel", white)
		view.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
			view.add_theme_stylebox_override(state, highlight)
		view.add_theme_stylebox_override("hovered", hover)
		for state in ["font_color", "font_hovered_color", "title_button_color"]:
			view.add_theme_color_override(state, TEXT)
		for state in ["font_selected_color", "font_hovered_selected_color"]:
			view.add_theme_color_override(state, BLUE)
		view.add_theme_constant_override("v_separation", 7)
		view.add_theme_constant_override("h_separation", 6)
	grid.name = "Grid"
	grid.max_columns = 0
	grid.max_text_lines = 2
	grid.icon_mode = ItemList.ICON_MODE_TOP
	grid.allow_rmb_select = true
	grid.add_theme_constant_override("icon_margin", 5)
	grid.item_selected.connect(_select_index)
	grid.item_activated.connect(func(index: int) -> void:
		_select_index(index)
		activate.emit()
	)
	grid.item_clicked.connect(func(index: int, _at: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_RIGHT:
			grid.select(index)
			_select_index(index)
			menu_requested.emit()
	)
	grid.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _schedule())
	grid.resized.connect(_schedule)
	resize_tiles(84)
	list.name = "List"
	list.columns = COLS.size()
	list.column_titles_visible = true
	list.hide_root = true
	list.select_mode = Tree.SELECT_ROW
	list.allow_rmb_select = true
	list.set_column_expand_ratio(0, 3)
	list.set_column_expand_ratio(3, 3)
	for col in range(COLS.size()):
		list.set_column_custom_minimum_width(col, [95, 72, 81, 96][col])
		list.set_column_title_alignment(col, HORIZONTAL_ALIGNMENT_LEFT)
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		list.add_theme_stylebox_override(state, hover)
	list.column_title_clicked.connect(func(col: int, button: int) -> void:
		if button == MOUSE_BUTTON_LEFT:
			sort_requested.emit(COLS[col])
	)
	list.item_selected.connect(_select_list)
	list.item_activated.connect(func() -> void: activate.emit())
	list.item_mouse_selected.connect(func(_at: Vector2, button: int) -> void:
		if button == MOUSE_BUTTON_RIGHT:
			_select_list()
			menu_requested.emit()
	)
	empty.name = "NoAssets"
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty.add_theme_color_override("font_color", Color("#646973"))
	add_child(empty)
	set_process(false)

func resize_tiles(size_: float) -> void:
	grid.fixed_icon_size = Vector2i(int(size_), int(size_))
	grid.fixed_column_width = int(size_) + 30
	_schedule()

func _select_index(index: int) -> void:
	chosen = rows[index] if index >= 0 and index < rows.size() else {}
	selected.emit(chosen)

func _select_list() -> void:
	if list.get_selected() != null:
		_select_index(int(list.get_selected().get_metadata(0)))

func display(data: Array, use_grid: bool, key: String, reverse: bool, no_match: String) -> void:
	var previous := str(chosen.get("id", ""))
	rows = data
	as_grid = use_grid
	chosen = {}
	grid.clear()
	list.clear()
	grid.visible = use_grid
	list.visible = not use_grid
	empty.text = no_match
	empty.visible = rows.is_empty()
	var base := list.create_item()
	for col in range(COLS.size()):
		var suffix := ("  v" if reverse else "  ^") if key == COLS[col] else ""
		list.set_column_title(col, TITLES[col] + suffix)
	var target := -1
	for index in rows.size():
		var row: Dictionary = rows[index]
		if previous == row.id:
			target = index
		var icon: Texture2D = studio._get_toolbar_icon(row.icon, TEXT)
		var hint := "%s  /  %s\n%s" % [row.label, row.type, row.ref]
		if use_grid:
			var preview: Texture2D = _thumbs.get(row.ref)
			if preview == null:
				icon = _covers.cover(row, icon)
			grid.add_item(str(row.label) + "\n" + str(row.type), preview if preview != null else icon)
			grid.set_item_tooltip(index, hint)
			grid.set_item_metadata(index, row)
		else:
			var item := list.create_item(base)
			item.set_icon(0, icon)
			item.set_icon_max_width(0, 16)
			item.set_metadata(0, index)
			for col in range(COLS.size()):
				item.set_text(col, str(row[COLS[col]]))
				item.set_tooltip_text(col, hint)
	if target >= 0:
		if use_grid:
			grid.select(target)
			grid.ensure_current_is_visible()
		else:
			base.get_child(target).select(0)
			list.ensure_cursor_is_visible()
	_select_index(target)
	_schedule()

func _schedule() -> void:
	_cursor = -1
	set_process(as_grid and not rows.is_empty())

func _process(_delta: float) -> void:
	if not grid.is_visible_in_tree() or not studio.is_inside_tree() or rows.is_empty():
		set_process(false)
		return
	if _cursor == -1:
		_cursor = maxi(0, grid.get_item_at_position(Vector2(4, 4), false))
	var end := mini(rows.size(), grid.get_item_at_position(grid.size - Vector2(18, 3), false) + 1)
	while _cursor < end:
		var index := _cursor
		_cursor += 1
		var row: Dictionary = rows[index]
		if row.entry.get("action") != "image_file" or _thumbs.has(row.ref):
			continue
		var thumb := _preview(str(row.entry.path))
		_thumbs[row.ref] = thumb
		if thumb != null:
			grid.set_item_icon(index, thumb)
		return
	set_process(false)

func _preview(path: String) -> Texture2D:
	var snapshot := preload("res://addons/roblox_studio/studio_image_file.gd").read(path, 6 * 1024 * 1024)
	if snapshot.has("error"): return null
	var image: Image = snapshot.image
	# Letterbox instead of distorting non-square images to fit ItemList.
	var ratio := 112.0 / float(maxi(image.get_width(), image.get_height()))
	image.resize(maxi(1, roundi(image.get_width() * ratio)), maxi(1, roundi(image.get_height() * ratio)), Image.INTERPOLATE_BILINEAR)
	image.convert(Image.FORMAT_RGBA8)
	var square := Image.create_empty(112, 112, false, Image.FORMAT_RGBA8)
	square.fill(Color("#F3F5F8"))
	square.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (square.get_size() - image.get_size()) / 2)
	return ImageTexture.create_from_image(square)
