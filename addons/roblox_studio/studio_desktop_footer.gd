extends RefCounted
## Desktop only. The command editor keeps its own draft/history and submit
## handlers. The footer is separate from document tabs and the player's UI.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")


static func install(host: Node) -> void:
	var status: PanelContainer = host.main_container.get_node("StatusBar")
	var info: HBoxContainer = status.get_child(0)
	var field: CodeEdit = host.command_line_edit
	var run: Button = info.get_node("RunCommand")
	var save: Button = info.get_node("BookmarkCommand")
	var recent: Button = info.get_node("CommandHistoryButton")
	var commands := PanelContainer.new()
	commands.name = "CommandBar"
	host.main_container.add_child(commands)
	host.main_container.move_child(commands, status.get_index())
	var strip := _box(Color.WHITE)
	strip.border_width_top = 1
	strip.border_color = Color("#D4D7DC")
	strip.content_margin_left = 11
	strip.content_margin_right = 6
	strip.content_margin_top = 5
	strip.content_margin_bottom = 5
	commands.add_theme_stylebox_override("panel", strip)
	var row := HBoxContainer.new()
	row.name = "CommandActions"
	row.add_theme_constant_override("separation", 6)
	commands.add_child(row)
	for action: Control in [field, save, recent, run]:
		action.reparent(row, false)
	field.add_theme_font_size_override("font_size", 12)
	for state in ["normal", "focus", "read_only"]:
		var panel := _box(Color.WHITE, 4)
		panel.set_border_width_all(1)
		panel.border_color = Color("#4682DC") if state == "focus" else Color("#D6D9DE")
		panel.content_margin_left = 7
		panel.content_margin_right = 6
		panel.content_margin_top = 3
		panel.content_margin_bottom = 3
		field.add_theme_stylebox_override(state, panel)
	var glyphs := [
		'<path d="M3 1.5h8V13L7 9.8 3 13Z" stroke="#525961" fill="none" stroke-width="1.45" stroke-linejoin="round"/>',
		'<path d="M1.5 2v3.7H5M1.8 5a5.4 5.4 0 1 1 .3 4.7M7 3.8V7l2.4 1.6" fill="none" stroke="#454B54" stroke-width="1.3" stroke-linejoin="round" stroke-linecap="round"/>',
		'<path d="M3 1.5 12 7 3 12.5Z" fill="#343B48"/>',
	]
	var actions := [save, recent, run]
	for i in actions.size():
		var action: Button = actions[i]
		action.custom_minimum_size = Vector2(58 if action == run else 28, 28)
		action.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		action.text = "Run" if action == run else ""
		action.icon = Chrome.svg(glyphs[i])
		action.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if action == run else HORIZONTAL_ALIGNMENT_CENTER
		action.accessibility_name = action.tooltip_text
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			action.add_theme_color_override(state, Color.WHITE)
		action.add_theme_color_override("icon_disabled_color", Color(1,1,1,.48))
		for state in ["normal", "hover", "pressed", "disabled"]:
			var fill := Color("#ECEDEF") if action != save else Color.TRANSPARENT
			if state == "hover": fill = Color("#E0E2E6")
			if state == "pressed": fill = Color("#D0D4DA")
			var style := _box(fill, 6)
			if action == run:
				style.content_margin_left = 6
				style.content_margin_right = 5
			action.add_theme_stylebox_override(state, style)
	var base := _box(Color.WHITE)
	base.border_width_top = 1
	base.border_color = Color("#D4D7DC")
	base.content_margin_left = 11
	base.content_margin_right = 6
	status.add_theme_stylebox_override("panel", base)
	status.custom_minimum_size.y = 32
	info.add_theme_constant_override("separation", 6)
	host.toolbar_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.toolbar_status_label.add_theme_font_size_override("font_size", 12)
	for button in info.get_children():
		if not button is Button: continue
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.custom_minimum_size = Vector2(70, 24)
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", Chrome.tool_style(false, true))
	# Keep short laptop windows usable, including multi-line command drafts.
	var fit := func() -> void:
		var short: bool = host.main_container.size.y < 760 or field.custom_minimum_size.y > 64
		# A tall command draft must not push the bottom off a short window.
		host.explorer_dock_panel.custom_minimum_size.y = 124 if short else 220
		host.properties_dock_panel.custom_minimum_size.y = 120 if short else 180
		var height := 24 if short else 32
		if status.custom_minimum_size.y == height: return
		status.custom_minimum_size.y = height
		strip.content_margin_top = 2 if short else 5
		strip.content_margin_bottom = 2 if short else 5
	host.main_container.resized.connect(fit)
	field.minimum_size_changed.connect(fit)
	fit.call()


static func _box(color: Color, radius := 0) -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = color
	panel.set_corner_radius_all(radius)
	panel.set_content_margin_all(0)
	return panel
