extends PanelContainer
## Responsive editor chrome; action callbacks remain in the document tools.
## Every command remains reachable when a group cannot fit the window.
var tabs_host: VBoxContainer
var tools: HBoxContainer
var tools_scroll: ScrollContainer
var previous: Button
var next: Button
var _tool_row: HBoxContainer
var _sync_pending := false

func _init() -> void:
	name = "ToolbarContainer"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme = _light_controls_theme()
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#FAFAFA")
	surface.border_color = Color("#D4D4D4")
	surface.border_width_bottom = 1
	surface.content_margin_left = 6
	surface.content_margin_right = 6
	surface.content_margin_top = 2
	surface.content_margin_bottom = 2
	add_theme_stylebox_override("panel", surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var tabs_scroll := ScrollContainer.new()
	tabs_scroll.name = "RibbonTabsViewport"
	tabs_scroll.custom_minimum_size.y = 26
	tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(tabs_scroll)
	tabs_host = VBoxContainer.new()
	tabs_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_scroll.add_child(tabs_host)
	_tool_row = HBoxContainer.new()
	_tool_row.add_theme_constant_override("separation", 0)
	column.add_child(_tool_row)
	previous = _arrow("‹", "Show earlier ribbon tools")
	_tool_row.add_child(previous)
	tools_scroll = ScrollContainer.new()
	tools_scroll.name = "RibbonToolsScroll"
	tools_scroll.custom_minimum_size.y = 64
	tools_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tools_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tools_scroll.scroll_deadzone = 12
	_tool_row.add_child(tools_scroll)
	tools = HBoxContainer.new()
	tools.name = "RibbonTools"
	tools.custom_minimum_size.y = 62
	tools.add_theme_constant_override("separation", 3)
	tools_scroll.add_child(tools)
	next = _arrow("›", "Show later ribbon tools")
	_tool_row.add_child(next)
	previous.pressed.connect(func(): tools_scroll.scroll_horizontal -= 220)
	next.pressed.connect(func(): tools_scroll.scroll_horizontal += 220)
	previous.hide()
	next.hide()
	resized.connect(_schedule_sync)
	tools.minimum_size_changed.connect(_schedule_sync)
	tools_scroll.get_h_scroll_bar().changed.connect(_schedule_sync)
	tools_scroll.get_h_scroll_bar().value_changed.connect(func(_value): _schedule_sync())

static func _light_controls_theme() -> Theme:
	var result := Theme.new()
	for kind in ["CheckBox", "LineEdit", "SpinBox"]:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			result.set_color(state, kind, Color("#333333"))
		result.set_color("font_disabled_color", kind, Color("#8A929C"))
	var field := StyleBoxFlat.new()
	field.bg_color = Color("#FFFFFF")
	field.border_color = Color("#C8CDD4")
	field.set_border_width_all(1)
	field.set_corner_radius_all(2)
	field.content_margin_left = 5
	field.content_margin_right = 5
	result.set_stylebox("normal", "LineEdit", field)
	var focused := field.duplicate() as StyleBoxFlat
	focused.border_color = Color("#1686D9")
	result.set_stylebox("focus", "LineEdit", focused)
	return result

func _arrow(label_: String, hint: String) -> Button:
	var button := Button.new()
	button.text = label_
	button.tooltip_text = hint
	button.custom_minimum_size.x = 22
	button.add_theme_font_size_override("font_size", 20)
	button.flat = true
	return button

func set_folded(folded: bool) -> void:
	if _tool_row.visible != folded: return
	_tool_row.visible = not folded
	if not folded: _schedule_sync()

func _schedule_sync() -> void:
	if _sync_pending: return
	_sync_pending = true
	_sync_overflow.call_deferred()

func _sync_overflow() -> void:
	_sync_pending = false
	if not is_inside_tree(): return
	var overflow := tools.get_combined_minimum_size().x > _tool_row.size.x + 1
	previous.visible = overflow
	next.visible = overflow
	var bar := tools_scroll.get_h_scroll_bar()
	previous.disabled = tools_scroll.scroll_horizontal <= 0
	next.disabled = tools_scroll.scroll_horizontal >= bar.max_value - bar.page - 1
