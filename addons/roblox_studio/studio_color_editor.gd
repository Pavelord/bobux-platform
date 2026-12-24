extends ConfirmationDialog
## One editor for ribbon and Part Properties. Preview is not an Undo command.
var host: Node
var targets: Array[WeakRef] = []
var originals: Array[Color] = []
var initial: Color
var current: Color
var finished := false
var picker: ColorPicker
var channels: Array[SpinBox] = []
var hex_field: LineEdit
var updating := false
var value_mode := false
var value_commit: Callable
var value_valid: Callable

func configure_value(studio: Node, color: Color, commit: Callable, valid: Callable) -> void:
	value_mode = true
	value_commit = commit
	value_valid = valid
	configure(studio,[],color)

func configure(studio: Node, nodes: Array, color: Color) -> void:
	host = studio
	initial = color
	current = color
	name = "StudioColorEditor"
	title = "Select Color"
	ok_button_text = "OK"
	dialog_hide_on_ok = false
	cancel_button_text = "Cancel"
	for node in nodes:
		if is_instance_valid(node) and node is MeshInstance3D:
			targets.append(weakref(node))
			originals.append(host._get_bobux_block_color(node, Color.WHITE))
	var theme_ := Theme.new()
	theme_.default_font_size = 13
	for type_ in ["Label", "Button", "LineEdit", "SpinBox", "CheckButton"]:
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_uneditable_color"]:
			theme_.set_color(state, type_, Color("#252525"))
		for state in ["normal", "hover", "pressed", "read_only"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("#FFFFFF") if state != "hover" else Color("#E8F0FC")
			box.border_color = Color("#B8B8B8")
			box.set_border_width_all(1)
			box.content_margin_left = 5
			box.content_margin_right = 5
			theme_.set_stylebox(state, type_, box)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#F0F0F0")
	panel.set_content_margin_all(10)
	theme_.set_stylebox("panel", "AcceptDialog", panel)
	preload("res://addons/roblox_studio/studio_chrome_theme.gd").style_window(theme_)
	theme = theme_
	for button in [get_ok_button(), get_cancel_button()]:
		for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, Color("#252525"))
	picker = ColorPicker.new()
	picker.name = "ColorFields"
	picker.color = color
	picker.edit_alpha = false
	picker.can_add_swatches = false
	picker.color_mode = ColorPicker.MODE_RGB
	picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	picker.color_modes_visible = false
	picker.sliders_visible = false
	picker.hex_visible = false
	picker.presets_visible = false
	picker.custom_minimum_size = Vector2(340, 280)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	body.add_child(picker)
	var fields := GridContainer.new()
	fields.columns = 2
	body.add_child(fields)
	for label_ in ["Red", "Green", "Blue"]:
		var label_node := Label.new()
		label_node.text = label_
		fields.add_child(label_node)
		var field := SpinBox.new()
		field.name = label_
		field.max_value = 255
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fields.add_child(field)
		channels.append(field)
		field.value_changed.connect(func(_value):
			if updating: return
			var next := Color(channels[0].value/255.0, channels[1].value/255.0, channels[2].value/255.0)
			picker.color = next
			preview(next))
	var hex_label := Label.new()
	hex_label.text = "HTML"
	fields.add_child(hex_label)
	hex_field = LineEdit.new()
	hex_field.name = "HTML"
	fields.add_child(hex_field)
	hex_field.text_submitted.connect(func(value):
		var normalized: String = value.trim_prefix("#")
		if normalized.length() == 6 and normalized.is_valid_hex_number(false):
			picker.color = Color.html(normalized)
			preview(picker.color))
	_sync_fields(color)
	picker.color_changed.connect(preview)
	confirmed.connect(accept)
	canceled.connect(cancel)
	close_requested.connect(cancel)
	# Window hidden via Escape must cancel, too.
	visibility_changed.connect(func():
		if not visible and not finished: cancel())

func preview(color: Color) -> void:
	if finished: return
	if not is_instance_valid(host) or host._is_studio_property_editing_locked():
		cancel()
		return
	current = Color(color.r, color.g, color.b, 1.0)
	_sync_fields(current)
	if targets.is_empty() and not value_mode: host.current_color = current
	for target in targets:
		_write(target.get_ref(), current)

func _sync_fields(color: Color) -> void:
	updating = true
	for index in channels.size(): channels[index].set_value_no_signal(roundi(color[index]*255.0))
	if is_instance_valid(hex_field): hex_field.text = "#" + color.to_html(false).to_upper()
	updating = false

func _write(node: Node, color: Color) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion(): return
	node.set_meta("block_color", color)
	node.set_meta("bobux_color", color)
	host._rebuild_block_material(node)

func accept() -> void:
	if finished: return
	if not is_instance_valid(host) or host._is_studio_property_editing_locked():
		cancel()
		return
	finished = true
	if value_mode:
		if value_valid.call() and current != initial: value_commit.call(current)
		hide()
		queue_free()
		return
	preload("res://addons/roblox_studio/studio_color_history.gd").record(host, targets, originals, current)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	hide()
	queue_free()

func cancel() -> void:
	if finished: return
	finished = true
	if is_instance_valid(host):
		if targets.is_empty() and not value_mode: host.current_color = initial
		for index in targets.size(): _write(targets[index].get_ref(), originals[index])
	hide()
	queue_free()
