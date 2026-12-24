extends HBoxContainer
## Only the tab labels scroll. Keep test, add, Assistant, dock and options
## controls on screen even when the user has many tabs or long names.
var options: MenuButton
var scroll: ScrollContainer
var items: HBoxContainer
var previous: Button
var following: Button


func install(parent: MenuButton) -> void:
	options = parent
	name = "MezzanineTabRail"
	add_theme_constant_override("separation", 1)
	options.tabs.add_child(self)
	options.tabs.move_child(self, 2)
	previous = _arrow("‹", -1)
	scroll = ScrollContainer.new()
	scroll.name = "TabViewport"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_horizontal_by_default = true
	scroll.follow_focus = true
	add_child(scroll)
	items = HBoxContainer.new()
	items.name = "TabLabels"
	items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 2)
	scroll.add_child(items)
	following = _arrow("›", 1)
	for key in options.order:
		var tab: Button = options.host.ribbon_tab_buttons[key]
		tab.reparent(items, false)
		_style(tab)
	scroll.get_h_scroll_bar().changed.connect(_sync)
	scroll.get_h_scroll_bar().value_changed.connect(func(_value): _sync())


func _arrow(symbol: String, step: int) -> Button:
	var arrow := Button.new()
	arrow.name = "EarlierTabs" if step < 0 else "LaterTabs"
	arrow.text = symbol
	arrow.flat = true
	arrow.custom_minimum_size = Vector2(22, 24)
	arrow.add_theme_font_size_override("font_size", 18)
	arrow.tooltip_text = tr("Earlier tabs") if step < 0 else tr("More tabs")
	arrow.pressed.connect(func(): scroll.scroll_horizontal += step * maxi(64, roundi(scroll.size.x * 0.7)))
	add_child(arrow)
	return arrow


func _style(tab: Button) -> void:
	tab.flat = false
	tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab.custom_minimum_size.y = 29
	tab.add_theme_font_size_override("font_size", 12)
	tab.clip_text = true
	tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tab.tooltip_text = tab.text
	tab.mouse_entered.connect(options._peek_tools)
	tab.pressed.connect(options._refresh_later)


func sync() -> void:
	var buttons: Dictionary = options.host.ribbon_tab_buttons
	for key in buttons.keys():
		if key != "+" and key not in options.order:
			var old: Button = buttons[key]
			items.remove_child(old)
			old.queue_free()
			buttons.erase(key)
	for i in options.order.size():
		var tab_key: String = options.order[i]
		if not buttons.has(tab_key):
			var button := Button.new()
			button.name = "CustomTab"
			button.text = tab_key
			button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			button.pressed.connect(options.host._on_ribbon_tab_pressed.bind(tab_key))
			button.pressed.connect(options.chrome._expand_tools)
			items.add_child(button, true)
			buttons[tab_key] = button
			_style(button)
		var tab: Button = buttons[tab_key]
		items.move_child(tab, i)
		tab.visible = tab_key not in options.hidden_tabs
	fit_tabs()


func fit_tabs() -> void:
	var available: float = options.ribbon.size.x - 16.0
	var plus: Button = options.host.ribbon_tab_buttons["+"]
	plus.custom_minimum_size.x = 82 if options.ribbon.size.x >= 1200 else 38
	for child: Control in options.tabs.get_children():
		if child == self or child == options.left_margin or child == options.right_margin or not child.visible:
			continue
		available -= child.get_combined_minimum_size().x + 2.0
	var count := maxi(options.order.size() - options.hidden_tabs.size(), 1)
	var width := clampf(floorf(available / count) - 2, 60, 82)
	for key in options.order:
		options.host.ribbon_tab_buttons[key].custom_minimum_size.x = width
	var span := count * (width + 2.0) - 2
	var overflow := span > available
	previous.visible = overflow
	following.visible = overflow
	if overflow:
		available -= previous.get_combined_minimum_size().x + following.get_combined_minimum_size().x + 2
	scroll.custom_minimum_size.x = clampf(available, 50.0, span)
	options.left_margin.visible = not options.align_left
	options.left_margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var left_width: float = options.tabs.get_child(0).get_combined_minimum_size().x
	# Center the complete primary train, including Add Tab. Keep the wide
	# test bar and trailing shortcuts outside the scrollable range.
	var train := span + plus.get_combined_minimum_size().x + 2.0
	options.left_margin.custom_minimum_size.x = clampf(floorf((options.ribbon.size.x - train) / 2.0) - left_width - 20.0, 0.0, maxf(0, available - span))
	if is_inside_tree() and not get_tree().process_frame.is_connected(reveal):
		get_tree().process_frame.connect(reveal, CONNECT_ONE_SHOT)


func reveal() -> void:
	if not is_inside_tree(): return
	var active: Button = options.host.ribbon_tab_buttons.get(options.host.active_ribbon_tab)
	if is_instance_valid(active) and active.visible:
		scroll.ensure_control_visible(active)
	_sync()


func _sync() -> void:
	var bar := scroll.get_h_scroll_bar()
	previous.disabled = bar.value <= 0
	following.disabled = bar.value >= bar.max_value - bar.page - 1
