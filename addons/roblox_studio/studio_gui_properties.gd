extends RefCounted
## Compact Roblox UDim2 fields keep offsets and scale independent, including
## negative offsets such as {1,-16},{1,-16} inside a padded panel.
const Design = preload("res://addons/roblox_studio/studio_gui_design.gd")
const History = preload("res://addons/roblox_studio/studio_gui_history.gd")
const Runtime = Design.Runtime
const EnumApi = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")

static func build(ui, container: VBoxContainer, node: Node, kind: String) -> void:
	var host: Node = ui._studio
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var data: VBoxContainer = ui._add_section(container, "Data")
	ui._string_row(data, "Name", preload("res://addons/roblox_runtime/roblox_instance_tree.gd").name_of(node), ui._on_node_name_changed.bind(node))
	var write := func(value: Variant, key: String) -> void:
		if not is_instance_valid(node): return
		var changes := {key: value}
		if value is Color:
			changes[key] = [value.r, value.g, value.b]
		if key == "IgnoreGuiInset":
			changes.ScreenInsets = 1 if value else 2
		if History.edit(host, node, changes, "Edit " + key) and value is Color and is_instance_valid(host):
			host._show_properties_for_node(node)
	if kind == "UIScale":
		ui._spinbox_row(data, "Scale", float(props.get("Scale", 1.0)), .01, .01, 1000, write.bind("Scale"))
		return
	if kind == "UICorner":
		var radius := Runtime._udim_from_variant(props.get("CornerRadius"), {"scale": 0.0, "offset": 8.0})
		_metric(ui, data, "CornerRadius", [radius.scale, radius.offset], write.bind("CornerRadius"))
		return
	if kind == "UIStroke":
		_color(ui, data, node, props, "Color", Color.BLACK, write)
		ui._spinbox_row(data, "Thickness", float(props.get("Thickness", 1.0)), 1.0, 0, 16, write.bind("Thickness"))
		ui._spinbox_row(data, "Transparency", float(props.get("Transparency", 0.0)), .01, 0, 1, write.bind("Transparency"))
		return
	if kind == "UIAspectRatioConstraint":
		ui._spinbox_row(data, "AspectRatio", float(props.get("AspectRatio", 1.0)), .01, .01, 1000, write.bind("AspectRatio"))
		_alignment(ui, data, props, "DominantAxis", ["Width", "Height"], 0, write)
		return
	if kind == "UITextSizeConstraint":
		ui._spinbox_row(data, "MinTextSize", float(props.get("MinTextSize", 1)), 1, 1, 256, write.bind("MinTextSize"))
		ui._spinbox_row(data, "MaxTextSize", float(props.get("MaxTextSize", 100)), 1, 1, 256, write.bind("MaxTextSize"))
		return
	if kind == "UISizeConstraint":
		for key in ["MinSize", "MaxSize"]:
			var bounds := Runtime._vector2_from_variant(props.get(key), Vector2.ZERO)
			_metric(ui, data, key, [bounds.x, bounds.y], write.bind(key))
		return
	if kind == "UIListLayout":
		var gap := Runtime._udim_from_variant(props.get("Padding"), {"scale": 0.0, "offset": 0.0})
		_metric(ui, data, "Padding", [gap.scale, gap.offset], write.bind("Padding"))
		_alignment(ui, data, props, "FillDirection", ["Horizontal", "Vertical"], 1, write)
		return
	if kind == "UIGridLayout":
		for key in ["CellSize", "CellPadding"]:
			var fallback := Vector2(100, 100) if key == "CellSize" else Vector2(6, 6)
			var cell := Runtime._udim2_from_variant(props.get(key), Design.record(fallback))
			_metric(ui, data, key, [cell.x.scale, cell.x.offset, cell.y.scale, cell.y.offset], write.bind(key))
		return
	if kind == "UIPadding":
		for key in ["PaddingLeft", "PaddingTop", "PaddingRight", "PaddingBottom"]:
			var v := Runtime._udim_from_variant(props.get(key), {"scale": 0.0, "offset": 0.0})
			_metric(ui, data, key, [v.scale, v.offset], write.bind(key))
		return
	var ctrl := node as Control
	if ctrl == null: return
	if kind in Design.ROOTS:
		ui._bool_row(data, "Enabled", bool(props.get("Enabled", ctrl.visible)), write.bind("Enabled"))
		if kind == "ScreenGui":
			ui._spinbox_row(data, "DisplayOrder", float(props.get("DisplayOrder", 0)), 1.0, -2147483648, 2147483647, write.bind("DisplayOrder"))
			ui._bool_row(data, "IgnoreGuiInset", bool(props.get("IgnoreGuiInset", false)), write.bind("IgnoreGuiInset"))
			ui._bool_row(data, "ResetOnSpawn", bool(props.get("ResetOnSpawn", true)), write.bind("ResetOnSpawn"))
		return
	ui._bool_row(data, "Visible", ctrl.visible, write.bind("Visible"))
	var layout: VBoxContainer = ui._add_section(container, "Layout")
	for key in ["Position", "Size"]:
		var v := Design.dimension(ctrl, key)
		_metric(ui, layout, key, [v.x.scale, v.x.offset, v.y.scale, v.y.offset], write.bind(key))
	var anchor := Runtime._vector2_from_variant(props.get("AnchorPoint", []), Vector2.ZERO)
	_metric(ui, layout, "AnchorPoint", [anchor.x, anchor.y], write.bind("AnchorPoint"))
	ui._spinbox_row(layout, "Rotation", ctrl.rotation_degrees, 1.0, -36000, 36000, write.bind("Rotation"))
	ui._spinbox_row(layout, "ZIndex", float(props.get("ZIndex", ctrl.z_index)), 1.0, -4096, 4096, write.bind("ZIndex"))
	ui._spinbox_row(layout, "LayoutOrder", float(props.get("LayoutOrder", 0)), 1, -2147483648, 2147483647, write.bind("LayoutOrder"))
	ui._bool_row(layout, "ClipsDescendants", bool(props.get("ClipsDescendants", false)), write.bind("ClipsDescendants"))
	if ctrl is Label or ctrl is Button or ctrl is LineEdit:
		var text: VBoxContainer = ui._add_section(container, "Text")
		ui._string_row(text, "Text", ctrl.get("text"), write.bind("Text"))
		_color(ui, text, ctrl, props, "TextColor3", Color.WHITE, write)
		ui._spinbox_row(text, "TextSize", float(props.get("TextSize", 18)), 1, 8, 72, write.bind("TextSize"))
		_alignment(ui, text, props, "TextXAlignment", ["Left", "Right", "Center"], 2, write)
		if ctrl is Label:
			_alignment(ui, text, props, "TextYAlignment", ["Top", "Center", "Bottom"], 1, write)
			ui._bool_row(text, "TextWrapped", bool(props.get("TextWrapped", false)), write.bind("TextWrapped"))
			ui._bool_row(text, "TextScaled", bool(props.get("TextScaled", false)), write.bind("TextScaled"))
			ui._spinbox_row(text, "TextTransparency", float(props.get("TextTransparency", 0.0)), .01, 0, 1, write.bind("TextTransparency"))
	if kind in ["ImageLabel", "ImageButton"]:
		var image: VBoxContainer = ui._add_section(container, "Image")
		ui._string_row(image, "Image", Runtime.image_source(props), write.bind("Image"))
		_color(ui, image, ctrl, props, "ImageColor3", Color.WHITE, write)
		ui._spinbox_row(image, "ImageTransparency", float(props.get("ImageTransparency", 0.0)), .01, 0, 1, write.bind("ImageTransparency"))
	if kind == "ScrollingFrame":
		var scrolling: VBoxContainer = ui._add_section(container, "Scrolling")
		var canvas := Runtime._udim2_from_variant(props.get("CanvasSize"), Design.record(Vector2.ZERO, Vector2(0, 2)))
		_metric(ui, scrolling, "CanvasSize", [canvas.x.scale, canvas.x.offset, canvas.y.scale, canvas.y.offset], write.bind("CanvasSize"))
		ui._bool_row(scrolling, "ScrollingEnabled", bool(props.get("ScrollingEnabled", true)), write.bind("ScrollingEnabled"))
		ui._spinbox_row(scrolling, "ScrollBarThickness", float(props.get("ScrollBarThickness", 12)), 1, 0, 1024, write.bind("ScrollBarThickness"))
	var appearance: VBoxContainer = ui._add_section(container, "Appearance")
	_color(ui, appearance, ctrl, props, "BackgroundColor3", Color.WHITE, write)
	ui._spinbox_row(appearance, "BackgroundTransparency", float(props.get("BackgroundTransparency", 0.0)), .01, 0, 1, write.bind("BackgroundTransparency"))
	_color(ui, appearance, ctrl, props, "BorderColor3", Color("#1b2a35"), write)
	ui._spinbox_row(appearance, "BorderSizePixel", float(props.get("BorderSizePixel", 1)), 1, 0, 255, write.bind("BorderSizePixel"))
	if kind == "ViewportFrame":
		ui._build_viewport_frame_properties(appearance, ctrl)

static func _alignment(ui, section: VBoxContainer, props: Dictionary, key: String, names: Array, fallback: int, write: Callable) -> void:
	var id: Variant = EnumApi.enum_value(key, props.get(key, fallback))
	var index: int = id if id is int and id >= 0 and id < names.size() else fallback
	ui._option_row(section, key, names, names[index], func(selected: String): write.call(names.find(selected), key))

static func _color(ui, section: VBoxContainer, ctrl: Node, props: Dictionary, key: String, fallback: Color, write: Callable) -> void:
	var color := Runtime._color_from_variant(props.get(key), fallback)
	ui._row(section, key, ui.make_color_value_button(ctrl, color, write.bind(key)))

static func _metric(ui, parent: VBoxContainer, key: String, values: Array, write: Callable) -> void:
	var edit := LineEdit.new()
	edit.select_all_on_focus = true
	edit.text = _format(values)
	edit.tooltip_text = "X scale, X offset, Y scale, Y offset" if values.size() == 4 else "X, Y" if key in ["AnchorPoint", "MinSize", "MaxSize"] else "Scale, Offset"
	var last := [edit.text]
	var commit := func(raw: String) -> void:
		if raw == last[0]: return
		var parsed := _parse(raw, values.size())
		if parsed.is_empty():
			edit.text = last[0]
			return
		var value: Variant = parsed
		if parsed.size() == 4:
			parsed[1] = round(parsed[1])
			parsed[3] = round(parsed[3])
			value = Design.record(Vector2(parsed[1], parsed[3]), Vector2(parsed[0], parsed[2]))
		elif key == "AnchorPoint":
			parsed[0] = clampf(parsed[0], 0, 1)
			parsed[1] = clampf(parsed[1], 0, 1)
		elif key in ["MinSize", "MaxSize"]:
			parsed[0] = maxf(0.0, parsed[0])
			parsed[1] = maxf(0.0, parsed[1])
		else:
			parsed[1] = round(parsed[1])
			value = {"scale": parsed[0], "offset": parsed[1]}
		edit.text = _format(parsed)
		if edit.text != last[0]:
			last[0] = edit.text
			write.call(value)
	edit.text_submitted.connect(commit)
	edit.focus_exited.connect(func(): commit.call(edit.text))
	ui._row(parent, key, edit)

static func _format(values: Array) -> String:
	var tokens: Array[String] = []
	for value in values:
		tokens.append(str(value).trim_suffix(".0"))
	return ("{%s, %s}, {%s, %s}" if values.size() == 4 else "%s, %s") % tokens

static func _parse(text: String, count: int) -> Array:
	var result := []
	var raw := text.replace("{", "").replace("}", "").replace("(", "").replace(")", "")
	for token in raw.split(","):
		var word := token.strip_edges()
		if not word.is_valid_float() or not is_finite(word.to_float()) or absf(word.to_float()) > 1e7:
			return []
		result.append(word.to_float())
	return result if result.size() == count else []
