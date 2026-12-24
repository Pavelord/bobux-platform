extends RefCounted
## Publish window only. Its local dark palette must not recolor the rest of Studio.
const INK := Color("#F7F7F8")
const MUTED := Color("#B6B7C0")
const ERROR := Color("#FF9C98")
const LINE := Color("#41414A")
const SURFACE := Color("#232327")
const INPUT := Color("#18191D")
const BLUE := Color("#335FFF")

static func label(message: String, color := INK, size := 14) -> Label:
	var component := Label.new()
	component.text = message
	component.add_theme_color_override("font_color", color)
	component.add_theme_font_size_override("font_size", size)
	return component

static func note(parent: Control, message: String, color := MUTED, size := 13) -> Label:
	var line := label(message, color, size)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)
	return line

static func panel(color: Color, padding := 8, radius := 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(float(padding))
	return style

static func outline(color: Color, edge: Color, padding := 8) -> StyleBoxFlat:
	var style := panel(color, padding)
	style.set_border_width_all(1)
	style.border_color = edge
	return style

static func rule(parent: Control) -> void:
	var line := ColorRect.new()
	line.custom_minimum_size.y = 1
	line.color = LINE
	parent.add_child(line)

static func paint(button: Button, primary := false) -> void:
	var states := ["normal", "hover", "pressed", "disabled", "hover_pressed"]
	var fills := ["#36373D", "#464851", "#505260", "#2B2C31", "#4B4D58"]
	if primary: fills = ["#335FFF", "#4670FF", "#214ADE", "#323E66", "#214ADE"]
	for i in states.size():
		var style := panel(Color(fills[i]), 6)
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
		button.add_theme_stylebox_override(states[i], style)
		var font := "font_color" if i == 0 else "font_" + str(states[i]) + "_color"
		var color := MUTED if states[i] == "disabled" else INK
		button.add_theme_color_override(font, color)
	button.add_theme_stylebox_override("focus", outline(Color.TRANSPARENT, Color("#91ADFF"), 0))
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_font_size_override("font_size", 13)
	button.custom_minimum_size.y = 32

static func button(parent: Control, caption: String, primary := false, node_name := "") -> Button:
	var component := Button.new()
	if not node_name.is_empty(): component.name = node_name
	component.text = caption
	paint(component, primary)
	parent.add_child(component)
	return component

static func tab(parent: Control, caption: String, node_name: String) -> Button:
	var tab_button := button(parent, caption, false, node_name)
	tab_button.toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var active: bool = state in ["pressed", "hover_pressed"]
		var bg := panel(Color("#333438") if "hover" in state else Color.TRANSPARENT, 8, 0)
		bg.border_width_bottom = 2 if active else 0
		bg.border_color = Color("#6989FF")
		tab_button.add_theme_stylebox_override(state, bg)
	tab_button.add_theme_font_size_override("font_size", 15)
	return tab_button

static func text_style(control: Control) -> void:
	for state in ["normal", "read_only"]:
		control.add_theme_stylebox_override(state, outline(INPUT, LINE, 9))
	control.add_theme_stylebox_override("focus", outline(Color.TRANSPARENT, Color("#86A6FF"), 0))
	control.add_theme_color_override("font_color", INK)
	control.add_theme_color_override("font_readonly_color", MUTED)
	control.add_theme_color_override("font_uneditable_color", MUTED)
	control.add_theme_color_override("caret_color", INK)
	control.add_theme_color_override("selection_color", Color("#3757AD"))
	control.add_theme_color_override("font_selected_color", Color.WHITE)
	control.add_theme_color_override("font_placeholder_color", Color("#989AA4"))
	control.add_theme_font_size_override("font_size", 14)
	if control is TextEdit:
		control.add_theme_color_override("background_color", Color.TRANSPARENT)

static func field(parent: VBoxContainer, caption: String, control: Control, limit: int) -> Label:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	parent.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var title := label(caption)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var counter := label("", MUTED, 12)
	row.add_child(counter)
	column.add_child(control)
	text_style(control)
	var validation := note(column, "", ERROR, 12)
	validation.name = str(control.name) + "Validation"
	var refresh := func(_value := ""):
		var length: int = control.text.length()
		counter.text = "%d / %d" % [length, limit]
		counter.add_theme_color_override("font_color", ERROR if length > limit else MUTED)
		var message := ""
		if length > limit:
			message = "Remove %d more character%s." % [length - limit, "" if length == limit + 1 else "s"]
		elif control is LineEdit and control.text.strip_edges().is_empty():
			message = "Enter a game name."
		validation.text = message
		validation.visible = not message.is_empty()
		control.add_theme_stylebox_override("normal", outline(INPUT, ERROR if validation.visible else LINE, 9))
	control.text_changed.connect(refresh)
	refresh.call()
	return validation

static func card(parent: Control, key: String, caption: String, dimensions: Vector2i) -> Dictionary:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	parent.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var name_label := label(caption)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	header.add_child(label("%d × %d" % [dimensions.x, dimensions.y], MUTED, 12))
	var well := PanelContainer.new()
	well.name = key.capitalize() + "ImageWell"
	well.add_theme_stylebox_override("panel", outline(INPUT, LINE, 4))
	column.add_child(well)
	var empty := label("No preview", MUTED, 13)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	well.add_child(empty)
	var preview := TextureRect.new()
	preview.name = caption + "Preview"
	preview.custom_minimum_size = Vector2(90, 106 if key == "icon" else 130)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	well.add_child(preview)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	column.add_child(actions)
	var choose := button(actions, "Choose Image…", false, "Choose" + caption)
	var reset := button(actions, "Use Automatic", false, "Reset" + caption)
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return {"preview": preview, "choose": choose, "reset": reset, "empty": empty}

static func footer(body: VBoxContainer) -> Dictionary:
	var bar := BoxContainer.new()
	bar.name = "PublishFooter"
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 10)
	body.add_child(bar)
	var draft := button(bar, "Save Local Draft", false, "SaveDraft")
	draft.tooltip_text = "Keep a local copy. No files are uploaded."
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	bar.add_child(actions)
	var back := button(actions, "Back", false, "BackToDetailsFromReview")
	back.hide()
	var cancel := button(actions, "Cancel", false, "CancelPublish")
	var primary := button(actions, "Next", true, "PrimaryAction")
	primary.custom_minimum_size.x = 96
	return {"bar": bar, "spacer": spacer, "draft": draft, "back": back, "cancel": cancel, "primary": primary}
