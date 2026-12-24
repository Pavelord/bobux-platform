extends Control
## Offline sample of the real Bobux catalog virtualization module. All 640
## item records, swatches and labels are generated here. No accounts or purchases.
const VirtualGrid := preload("res://catalog_virtual_grid.gd")
const COUNT := 640
var _grid: Control
var _scroll: ScrollContainer
var _stats: Label
var _items: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var base := ColorRect.new()
	base.color = Color("#ededed")
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)
	page.add_child(_label("Bobux | Offline catalog component", 24, Color("#303030")))
	page.add_child(_label("640 generated examples. No service connection, account, currency or real assets.", 15, Color("#555555")))
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 8)
	page.add_child(navigation)
	for spec in [["Top", 0.0], ["Middle", 0.5], ["Bottom", 1.0]]:
		var button := Button.new()
		button.text = str(spec[0])
		button.custom_minimum_size = Vector2(82, 40)
		var fraction := float(spec[1])
		button.pressed.connect(func(): _jump(fraction))
		navigation.add_child(button)
	_stats = _label("", 14, Color("#006ca6"))
	_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.add_child(_stats)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_scroll)
	for i in range(COUNT):
		_items.append({"name":"Generated item %03d" % (i + 1), "id":i, "event_item":i % 19 == 0})
	_grid = VirtualGrid.new()
	_grid.configure(_items, _scroll, _create_card, _bind_card, _unbind_card)
	_scroll.add_child(_grid)
	var timer := Timer.new()
	timer.wait_time = 0.2
	timer.timeout.connect(_refresh_stats)
	add_child(timer)
	timer.start()
	_refresh_stats()

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _create_card() -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_color = Color("#cccccc")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	var swatch := ColorRect.new()
	swatch.name = "Swatch"
	swatch.custom_minimum_size.y = 138
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(swatch)
	var title := _label("", 15, Color("#0074bd"))
	title.name = "Title"
	body.add_child(title)
	var detail := _label("Synthetic design record", 12, Color("#666666"))
	detail.name = "Detail"
	body.add_child(detail)
	body.add_child(_label("Offline only / not for sale", 11, Color("#505050")))
	return panel

func _bind_card(card: Control, item: Dictionary) -> void:
	var id := int(item["id"])
	var swatch := card.get_node("Body/Swatch") as ColorRect
	swatch.color = Color.from_hsv(float((id * 17) % 360) / 360.0, 0.40, 0.90)
	(card.get_node("Body/Title") as Label).text = str(item["name"])
	(card.get_node("Body/Detail") as Label).text = "Generated winter example" if bool(item["event_item"]) else "Synthetic design record"
	card.set_meta("sample_id", id)

func _unbind_card(card: Control) -> void:
	card.remove_meta("sample_id")

func _jump(fraction: float) -> void:
	var range_bar := _scroll.get_v_scroll_bar()
	_scroll.scroll_vertical = roundi(maxf(0.0, range_bar.max_value - range_bar.page) * fraction)

func _refresh_stats() -> void:
	var active: Dictionary = _grid.get("_active")
	var pool: Array = _grid.get("_pool")
	_stats.text = "%d logical items | %d mounted | %d recycled" % [COUNT, active.size(), pool.size()]
