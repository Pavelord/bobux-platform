extends RefCounted
## Style only the docked desktop input. Keep the existing prompt, focus,
## transcript and actual Create-in-Studio action; do not make a request here.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")


static func install(host: Node) -> void:
	var panel: PanelContainer = host.studio_ai_dock
	var prompt: TextEdit = host.studio_ai_prompt_edit
	var action: Button = host.studio_ai_submit_button
	var log_view: RichTextLabel = host.studio_ai_result_label
	if not panel.is_ancestor_of(prompt): return
	var tabs: TabContainer = host.toolbox_content_tabs
	var margin: MarginContainer = panel.get_child(0)
	var column: VBoxContainer = margin.get_child(0)
	var title: Label = column.get_child(0)
	panel.add_theme_stylebox_override("panel", _surface(Color.WHITE))
	var page_style := _surface(Color.WHITE)
	var fit_page := func(index: int) -> void:
		if index == 1: tabs.add_theme_stylebox_override("panel", page_style)
		else: tabs.remove_theme_stylebox_override("panel")
	tabs.tab_changed.connect(fit_page)
	fit_page.call(tabs.current_tab)
	margin.add_theme_constant_override("margin_left", 19)
	margin.add_theme_constant_override("margin_right", 19)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 8)
	column.add_theme_constant_override("separation", 8)
	title.custom_minimum_size.y = 32
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#363D46"))
	var text_area := _surface(Color.WHITE)
	text_area.content_margin_top = 18
	log_view.add_theme_stylebox_override("normal", text_area)
	log_view.add_theme_font_size_override("normal_font_size", 13)
	log_view.add_theme_font_size_override("bold_font_size", 13)
	log_view.selection_enabled = true
	log_view.text = "[color=#343B44]What would you like to build?[/color]"
	var form := PanelContainer.new()
	form.name = "AssistantComposer"
	form.custom_minimum_size.y = 90
	var outline := _surface(Color.WHITE, 16)
	outline.set_border_width_all(1)
	outline.border_color = Color("#D6D9DE")
	outline.content_margin_left = 14
	outline.content_margin_right = 10
	outline.content_margin_top = 12
	outline.content_margin_bottom = 8
	form.add_theme_stylebox_override("panel", outline)
	column.add_child(form)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	form.add_child(stack)
	prompt.reparent(stack, false)
	prompt.custom_minimum_size.y = 36
	prompt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	prompt.add_theme_font_size_override("font_size", 13)
	prompt.add_theme_color_override("font_placeholder_color", Color("#5D6671"))
	for state in ["normal", "focus"]:
		prompt.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	prompt.placeholder_text = "Describe a build or script"
	prompt.accessibility_name = "Ask Bobux AI"
	prompt.focus_entered.connect(func(): outline.border_color = Color("#4C82D2"))
	prompt.focus_exited.connect(func(): outline.border_color = Color("#D6D9DE"))
	action.reparent(stack, false)
	action.size_flags_horizontal = Control.SIZE_SHRINK_END
	action.custom_minimum_size = Vector2(0, 28)
	action.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	action.icon = Chrome.svg('<path d="M7 12V2M2.5 6.5 7 2l4.5 4.5" stroke="white" fill="none" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>')
	action.add_theme_font_size_override("font_size", 11)
	for key in ["normal", "hover", "pressed", "disabled"]:
		var fill: Color = {"normal": Color("#2366CB"), "hover": Color("#1959BE"), "pressed": Color("#104CA8"), "disabled": Color("#EDEFF1")}[key]
		var pill := _surface(fill, 14)
		pill.content_margin_left = 12
		pill.content_margin_right = 10
		action.add_theme_stylebox_override(key, pill)
		var ink := Color("#575E68") if key == "disabled" else Color.WHITE
		action.add_theme_color_override("font_color" if key == "normal" else "font_" + key + "_color", ink)
		action.add_theme_color_override("icon_" + key + "_color", ink)
	var focus := _surface(Color.TRANSPARENT, 14)
	focus.set_border_width_all(2)
	focus.border_color = Color("#132E68")
	action.add_theme_stylebox_override("focus", focus)
	action.add_theme_color_override("font_focus_color", Color.WHITE)
	action.add_theme_color_override("icon_focus_color", Color.WHITE)
	var note := Label.new()
	note.name = "AssistantNotice"
	note.text = "AI may send scripts and place details.\nReview changes before you play."
	note.custom_minimum_size.y = 36
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", Color("#646B75"))
	column.add_child(note)


static func _surface(color: Color, radius: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(0)
	return style
