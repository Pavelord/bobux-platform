extends RefCounted
## Live Tags/Attributes controls. Mutation is always bound to the opened target.
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Brick := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
const Numbers := preload("res://addons/roblox_runtime/roblox_sequence_types.gd")
const SequenceEditor := preload("res://addons/roblox_studio/studio_sequence_editor.gd")
var properties: RefCounted

static func _dialog_theme() -> Theme:
	var result: Theme = preload("res://addons/roblox_studio/studio_ribbon_bar.gd")._light_controls_theme()
	for kind in ["Label", "Button", "OptionButton", "PopupMenu", "ItemList"]:
		result.set_font_size("font_size", kind, 12)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			result.set_color(state, kind, Color("#333333"))
		result.set_color("font_disabled_color", kind, Color("#888888"))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#FFFFFF")
	panel.border_color = Color("#C8CDD4")
	panel.set_border_width_all(1)
	panel.content_margin_left = 8
	panel.content_margin_right = 8
	panel.content_margin_top = 8
	panel.content_margin_bottom = 8
	for kind in ["AcceptDialog", "PopupPanel", "PopupMenu", "ItemList"]:
		result.set_stylebox("panel", kind, panel)
	var button: StyleBoxFlat = panel.duplicate()
	button.bg_color = Color("#F5F5F5")
	for kind in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "disabled"]: result.set_stylebox(state, kind, button)
	return result

func _init(builder: RefCounted) -> void:
	properties = builder

static func attribute_name_error(value: String) -> String:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").name_error(value)

func build(tags: VBoxContainer, attributes: VBoxContainer, node: Node) -> void:
	var target_ref := weakref(node)
	_header_button(tags, "AddTagButton", "Add tag", func(): _open_tag_picker(tags, target_ref.get_ref()))
	_header_button(attributes, "AddAttributeButton", "Add attribute", func(): _open_attribute_dialog(attributes, target_ref.get_ref()))
	var tag_values: Array = properties._get_node_tags(node)
	if tag_values.is_empty(): _empty(tags, "No Tags have been added yet")
	else:
		var flow := HFlowContainer.new()
		flow.name = "TagChips"
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 3)
		tags.add_child(flow)
		for value in tag_values:
			var chip := HBoxContainer.new()
			var text_ := Label.new()
			text_.text = str(value)
			text_.add_theme_font_size_override("font_size", 11)
			text_.add_theme_color_override("font_color", Color("#333333"))
			chip.add_child(text_)
			var remove := Button.new()
			remove.text = "×"
			remove.flat = true
			remove.tooltip_text = "Remove tag " + str(value)
			remove.set_meta("tag", value)
			remove.add_theme_color_override("font_color", Color("#555555"))
			remove.pressed.connect(func():
				var target: Node = target_ref.get_ref()
				if not _can_edit(target): return
				var remaining: Array = properties._get_node_tags(target)
				remaining.erase(value)
				properties._set_node_tags(target, remaining)
				properties._refresh_property_editor(target))
			chip.add_child(remove)
			flow.add_child(chip)
	var values: Dictionary = properties._get_node_attributes(node)
	var keys: Array = values.keys()
	keys.sort()
	if keys.is_empty(): _empty(attributes, "No Attribute has been added yet")
	for key in keys: _attribute_row(attributes, node, str(key), values[key])

func _header_button(body: VBoxContainer, name_: String, hint: String, action: Callable) -> void:
	var header: Button = body.get_meta("header")
	var button := Button.new()
	button.name = name_
	button.text = "+"
	button.tooltip_text = hint
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", Color("#555555"))
	button.flat = true
	header.add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	button.offset_left = -23
	button.offset_right = -3
	button.offset_top = 1
	button.offset_bottom = -1
	button.pressed.connect(action)

func _empty(body: VBoxContainer, text_: String) -> void:
	var label_ := Label.new()
	label_.name = "MetadataEmptyState"
	label_.text = text_
	label_.custom_minimum_size.y = 22
	label_.add_theme_font_size_override("font_size", 11)
	label_.add_theme_color_override("font_color", Color("#777777"))
	body.add_child(label_)

func _can_edit(node: Variant) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion() and node.is_inside_tree() and is_instance_valid(properties._studio) and not properties._studio.is_restoring_history and not properties._studio._is_studio_editing_locked(false)

# Reopened attributes may still be serialized records, while live Luau
# writes and decoded mirrors are typed values. Never infer a range from a pair.
static func _range_record(value: Variant) -> Dictionary:
	if value is RefCounted and value.get_script() == Codec.Value:
		value = value._bobux_attribute_payload()
	if value is Dictionary and value.get(Codec.MARKER) == "NumberRange" and Codec.valid_record(value):
		return value
	return {}

static func _bound_text(value: float) -> String:
	var short := String.num(value, 6).trim_suffix(".0")
	if Numbers.f32(short) == value: return short
	return String.num_scientific(value)

static func _parse_range(text_: String, original: Array) -> Dictionary:
	var tokens := text_.split(",", true, 2)
	if tokens.size() != 2: return {}
	var bounds := []
	for i in 2:
		var token := tokens[i].strip_edges()
		if not token.is_valid_float(): return {}
		# Keep untouched imported precision, even if the display was rounded.
		bounds.append(original[i] if token == _bound_text(original[i]) else token.to_float())
	var record := Codec.record("NumberRange", bounds)
	# Reject inverted values before rounding, even if float32 would mask it.
	if not Codec.valid_record(record): return {}
	for i in 2:
		if bounds[i] != original[i]: bounds[i] = Numbers.f32(bounds[i])
	return record if Codec.valid_record(record) else {}

func _range_editor(target_ref: WeakRef, key: String, record: Dictionary) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = "Min, Max"
	var saved := record.duplicate(true)
	var sync := func():
		field.text = _bound_text(saved.value[0]) + ", " + _bound_text(saved.value[1])
		field.tooltip_text = "NumberRange: Min, Max"
		field.add_theme_color_override("font_color", Color("#34373B"))
	var commit := func(text_: String):
		var target: Node = target_ref.get_ref()
		if not field.is_inside_tree() or not field.editable or not _can_edit(target) \
				or properties._studio._get_selected_editor_node() != target: return
		# Never recreate a renamed/deleted attribute from an old focus event.
		if _range_record(properties._get_node_attributes(target).get(key)) != saved: return
		var next := _parse_range(text_, saved.value)
		if next.is_empty():
			field.tooltip_text = "Enter two finite numbers: Min, Max (Min ≤ Max). Esc restores the last value."
			field.add_theme_color_override("font_color", Color("#B53A32"))
			return
		if next != saved:
			saved.value = next.value
			properties._set_node_attribute(target, key, Codec.decode(next))
		sync.call()
	field.text_submitted.connect(commit)
	field.focus_exited.connect(func(): commit.call(field.text))
	field.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			sync.call()
			field.release_focus()
			field.accept_event())
	sync.call()
	return field

static func _brick_id(value: Variant) -> int:
	# A number, Color3 or unknown serialized ID is not a named swatch.
	if value is RefCounted and value.get_script() == Codec.Value:
		value = value._bobux_attribute_payload()
	if value is Dictionary and value.get(Codec.MARKER) == "BrickColor" and Codec.valid_record(value):
		var id := int(value.value)
		if Brick.Data.ENTRIES.has(id): return id
	return -1

func _brick_editor(target_ref: WeakRef, key: String, id: int) -> Button:
	var button := Button.new()
	button.text = str(Brick.Data.ENTRIES[id][0])
	button.tooltip_text = "BrickColor %d: %s" % [id, button.text]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(Brick.color(id))
	button.icon = ImageTexture.create_from_image(image)
	var button_ref: WeakRef = weakref(button)
	var current := func() -> Button:
		var target: Node = target_ref.get_ref()
		if not _can_edit(target) or properties._studio.editor_selection.get_nodes() != [target]: return null
		var field := button_ref.get_ref() as Button
		if not is_instance_valid(field) or field.is_queued_for_deletion() or not field.is_visible_in_tree(): return null
		return field if _brick_id(properties._get_node_attributes(target).get(key)) == id else null
	button.pressed.connect(func():
		var swatch: Button = current.call()
		if swatch == null: return
		var origin := Vector2i(swatch.global_position + Vector2(0, swatch.size.y))
		var host: Node = properties._studio
		if host.get_node_or_null("StudioBrickColorPalette") != null: return
		var palette := preload("res://addons/roblox_studio/studio_brick_color_editor.gd").new()
		host.add_child(palette)
		# Property callback only: no Part paint targets, no preview mutation.
		palette.configure(host, [], false, func(chosen: int):
			if chosen == id or current.call() == null: return
			var target: Node = target_ref.get_ref()
			properties._set_node_attribute(target, key, Codec.decode(Codec.record("BrickColor", chosen)))
			properties._refresh_property_editor(target))
		palette.position = origin
		palette.popup())
	return button

func _attribute_row(body: VBoxContainer, node: Node, key: String, value: Variant) -> void:
	var target_ref := weakref(node)
	var editor: HBoxContainer
	var input_: Control
	var sequence_record := SequenceEditor.record_for(value)
	if not sequence_record.is_empty():
		var sequence := SequenceEditor.new()
		var write := func(before: Dictionary, next: Dictionary) -> bool:
			var target: Node = target_ref.get_ref()
			if not _can_edit(target) or properties._studio._get_selected_editor_node() != target: return false
			if SequenceEditor.record_for(properties._get_node_attributes(target).get(key)) != before: return false
			if next != before: properties._set_node_attribute(target, key, Codec.decode(next))
			return true
		sequence.configure(key, sequence_record, properties, write)
		body.add_child(sequence)
		_add_settings(sequence.get_child(0), body, target_ref, key)
		return
	var range_record := _range_record(value)
	var brick_id := _brick_id(value)
	if not range_record.is_empty():
		input_ = _range_editor(target_ref, key, range_record)
	elif brick_id >= 0:
		input_ = _brick_editor(target_ref, key, brick_id)
	elif value is Vector2 or value is Vector3:
		var vector := preload("res://addons/roblox_studio/studio_vector_property.gd").new()
		vector.configure(key, value, properties, 0.1, -3.4028234663852886e38, 3.4028234663852886e38)
		vector.value_changed.connect(func(next):
			var target: Node = target_ref.get_ref()
			if _can_edit(target): properties._set_node_attribute(target, key, next))
		body.add_child(vector)
		input_ = vector
		# Settings follows the same Rename/Delete route as scalar attributes.
		_add_settings(vector.get_child(0), body, target_ref, key)
		return
	elif value is Color:
		var commit := func(next):
			var target: Node = target_ref.get_ref()
			if _can_edit(target): properties._set_node_attribute(target, key, next)
		input_ = properties.make_color_value_button(node,value,commit)
	elif value is bool:
		var checkbox := CheckBox.new()
		checkbox.button_pressed = value
		checkbox.toggled.connect(func(next):
			var target: Node = target_ref.get_ref()
			if _can_edit(target): properties._set_node_attribute(target, key, next))
		input_ = checkbox
	elif value is int or value is float:
		var number := SpinBox.new()
		number.step = 0
		number.custom_arrow_step = 1
		number.allow_greater = true
		number.allow_lesser = true
		number.value = value
		number.value_changed.connect(func(next):
			var target: Node = target_ref.get_ref()
			if is_finite(next) and _can_edit(target): properties._set_node_attribute(target, key, next))
		input_ = number
	else:
		var text_ := LineEdit.new()
		text_.text = properties._attribute_value_text(value)
		text_.editable = value is String or preload("res://addons/roblox_runtime/roblox_lua_string.gd").is_value(value)
		if text_.editable:
			# Merely accepting the displayed prefix must preserve hidden Lua bytes.
			# Keep the latest display so a real edit back to the original prefix
			# still writes the user's new text, rather than resurrecting old bytes.
			var display_state := {"text": text_.text}
			text_.text_changed.connect(func(next):
				if next == display_state.text: return
				display_state.text = next
				var target: Node = target_ref.get_ref()
				if _can_edit(target): properties._set_node_attribute(target, key, next))
		else: text_.tooltip_text = "Type: " + type_string(typeof(value))
		input_ = text_
	input_.name = "AttributeValue"
	input_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	properties._style_property_control(input_)
	editor = HBoxContainer.new()
	editor.add_child(input_)
	_add_settings(editor, body, target_ref, key)
	# Metadata remains visible independently of the standard Properties filter.
	var filter: String = properties._filter_text
	properties._filter_text = ""
	properties._row(body, key, editor)
	properties._filter_text = filter

func _add_settings(parent: Node, body: VBoxContainer, target_ref: WeakRef, key: String) -> void:
	var settings := MenuButton.new()
	settings.name = "AttributeSettings"
	settings.icon = preload("res://assets/textures/icons/settings_white.svg")
	settings.add_theme_constant_override("icon_max_width", 14)
	settings.add_theme_color_override("icon_normal_color", Color("#777777"))
	settings.add_theme_color_override("icon_hover_color", Color("#444444"))
	settings.add_theme_color_override("icon_pressed_color", Color("#444444"))
	settings.tooltip_text = "Edit attribute " + key
	settings.add_theme_color_override("font_color", Color("#555555"))
	settings.get_popup().add_item("Rename", 1)
	settings.get_popup().add_item("Delete", 2)
	settings.get_popup().id_pressed.connect(func(id):
		var target: Node = target_ref.get_ref()
		if not _can_edit(target): return
		if id == 1: _open_attribute_dialog(body, target, key)
		elif id == 2:
			properties._remove_node_attribute(target, key)
			properties._refresh_property_editor(target))
	parent.add_child(settings)

func _open_attribute_dialog(anchor: Control, node: Node, old_name := "") -> void:
	if not _can_edit(node): return
	var target_ref := weakref(node)
	var dialog := ConfirmationDialog.new()
	dialog.name = "StudioAttributeDialog"
	dialog.title = "Add Attribute" if old_name.is_empty() else "Rename Attribute"
	dialog.ok_button_text = "Save"
	dialog.dialog_hide_on_ok = false
	dialog.theme = _dialog_theme()
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 280
	dialog.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var label_ := Label.new()
	label_.text = "Name"
	label_.custom_minimum_size.x = 45
	row.add_child(label_)
	var name_ := LineEdit.new()
	name_.name = "AttributeName"
	name_.text = old_name
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_)
	var count := Label.new()
	count.add_theme_font_size_override("font_size", 11)
	column.add_child(count)
	var types := OptionButton.new()
	types.name = "AttributeType"
	for kind in ["string", "boolean", "number", "Vector2", "Vector3", "Color3", "NumberRange", "NumberSequence", "ColorSequence", "BrickColor"]: types.add_item(kind)
	if old_name.is_empty():
		var type_row := HBoxContainer.new()
		column.add_child(type_row)
		var type_label := Label.new()
		type_label.text = "Type"
		type_label.custom_minimum_size.x = 45
		type_row.add_child(type_label)
		types.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		type_row.add_child(types)
	else:
		types.free()
		types = null
	var error_ := Label.new()
	error_.custom_minimum_size.x = 260
	error_.name = "AttributeError"
	error_.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_.add_theme_color_override("font_color", Color("#B53A32"))
	column.add_child(error_)
	var validate := func(_text = ""):
		var target: Node = target_ref.get_ref()
		count.text = "%d/100" % name_.text.length()
		var message := attribute_name_error(name_.text)
		if not _can_edit(target): message = "This object can no longer be edited."
		elif properties._studio._get_selected_editor_node() != target: message = "Selection changed. Reopen the attribute editor."
		elif name_.text != old_name and properties._get_node_attributes(target).has(name_.text): message = "An attribute with this name already exists."
		error_.text = message
		dialog.get_ok_button().disabled = not message.is_empty()
		return message.is_empty()
	name_.text_changed.connect(validate)
	dialog.confirmed.connect(func():
		if not validate.call(): return
		var target: Node = target_ref.get_ref()
		if old_name.is_empty():
			var defaults: Array = ["", false, 0.0, Vector2.ZERO, Vector3.ZERO, Color.WHITE,
				Codec.decode(Codec.record("NumberRange", [0.0, 0.0])),
				Numbers.number_sequence(0.0), Numbers.color_sequence(Color.WHITE), Brick.construct()]
			properties._set_node_attribute(target, name_.text, defaults[types.selected])
		elif name_.text != old_name:
			properties._rename_node_attribute(target, old_name, name_.text)
		properties._refresh_property_editor(target)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	anchor.get_window().add_child(dialog)
	validate.call()
	dialog.popup_centered(Vector2i(300, 170))
	name_.grab_focus()

func _open_tag_picker(anchor: Control, node: Node) -> void:
	if not _can_edit(node): return
	var target_ref := weakref(node)
	var popup := PopupPanel.new()
	popup.name = "StudioTagPicker"
	popup.theme = _dialog_theme()
	var column := VBoxContainer.new()
	popup.add_child(column)
	var search := LineEdit.new()
	search.name = "TagSearch"
	search.placeholder_text = "Search for or create a tag"
	column.add_child(search)
	var list := ItemList.new()
	list.name = "TagChoices"
	list.custom_minimum_size = Vector2(240, 140)
	column.add_child(list)
	var known := {}
	for tag in properties._get_node_tags(node): known[tag] = true
	var refresh := func(_text = ""):
		list.clear()
		var names: Array = known.keys()
		names.sort()
		var query := search.text.strip_edges()
		if not query.is_empty() and not known.has(query):
			list.add_item('Create "' + query + '"')
			list.set_item_metadata(0, query)
		for tag in names:
			if query.is_empty() or str(tag).to_lower().contains(query.to_lower()):
				list.add_item(str(tag))
				list.set_item_metadata(list.item_count - 1, tag)
	var choose := func(index: int):
		var target: Node = target_ref.get_ref()
		if not _can_edit(target) or properties._studio._get_selected_editor_node() != target: return
		if index < 0 or index >= list.item_count: return
		var tag := str(list.get_item_metadata(index))
		if tag.is_empty() or tag.to_utf8_buffer().has(0): return
		var tags: Array = properties._get_node_tags(target)
		if not tags.has(tag):
			tags.append(tag)
			properties._set_node_tags(target, tags)
			properties._refresh_property_editor(target)
		popup.hide()
	search.text_changed.connect(refresh)
	search.text_submitted.connect(func(_text): choose.call(0))
	list.item_clicked.connect(func(index, _pos, _button): choose.call(index))
	popup.popup_hide.connect(popup.queue_free)
	anchor.get_window().add_child(popup)
	refresh.call()
	popup.popup_centered(Vector2i(260, 180))
	search.grab_focus()
	_collect_tags(weakref(popup), known, refresh)

func _collect_tags(popup_ref: WeakRef, known: Dictionary, refresh: Callable) -> void:
	if not is_instance_valid(properties._studio): return
	var queue: Array[Node] = [properties._studio.data_model]
	var seen := {}
	var batch := 0
	while not queue.is_empty():
		var popup: PopupPanel = popup_ref.get_ref()
		if not is_instance_valid(popup) or popup.is_queued_for_deletion(): return
		var current: Node = queue.pop_back()
		if not is_instance_valid(current) or current.is_queued_for_deletion() or seen.has(current.get_instance_id()): continue
		seen[current.get_instance_id()] = true
		for tag in properties._get_node_tags(current): known[tag] = true
		queue.append_array(InstanceTree.children(current))
		batch += 1
		if batch % 512 == 0:
			await popup.get_tree().process_frame
	var popup: PopupPanel = popup_ref.get_ref()
	if is_instance_valid(popup) and not popup.is_queued_for_deletion(): refresh.call()
