extends "res://scripts/place_editor/studio/controller.gd"

func _open_studio_architecture_guide() -> void:
	var guide_path := "res://docs/ROBLOX_CHARACTER_PARITY_RU.md"
	if not FileAccess.file_exists(guide_path):
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Architecture guide is missing"
		return
	OS.shell_open(ProjectSettings.globalize_path(guide_path))
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Opened Studio architecture guide"

func _open_studio_user_guide() -> void:
	var topics: Array = State.StudioGuideDataClass.get_topics()
	if topics.is_empty():
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Studio guide is unavailable"
		return

	var dialog := AcceptDialog.new()
	dialog.title = "Bobux Studio Guide"
	dialog.ok_button_text = "Close"
	dialog.exclusive = true
	host.add_child(dialog)

	var compact: bool = host._is_mobile_studio_runtime() or host.get_viewport_rect().size.x < 900.0
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(700, 520) if compact else Vector2(1080, 680)
	root.add_theme_constant_override("separation", 10)
	dialog.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var heading := Label.new()
	heading.text = "Bobux Studio: подробное руководство"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 24 if compact else 28)
	heading.add_theme_color_override("font_color", Color("#F4F5F7"))
	header.add_child(heading)
	var progress := Label.new()
	progress.add_theme_color_override("font_color", Color("#B7BBC2"))
	header.add_child(progress)

	var topic_picker: OptionButton = null
	var topic_list: ItemList = null
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = false
	body.scroll_active = true
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 17 if compact else 18)
	body.add_theme_font_size_override("bold_font_size", 17 if compact else 18)
	body.add_theme_font_size_override("mono_font_size", 16 if compact else 17)
	body.add_theme_constant_override("line_separation", 5)
	body.add_theme_color_override("default_color", Color("#E6E8EC"))

	if compact:
		topic_picker = OptionButton.new()
		topic_picker.custom_minimum_size = Vector2(0, 42)
		topic_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for topic_variant in topics:
			var topic: Dictionary = topic_variant if topic_variant is Dictionary else {}
			topic_picker.add_item(str(topic.get("title", "Раздел")))
		root.add_child(topic_picker)
		root.add_child(body)
	else:
		var split := HSplitContainer.new()
		split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		split.split_offset = 300
		root.add_child(split)
		topic_list = ItemList.new()
		topic_list.custom_minimum_size = Vector2(292, 0)
		topic_list.add_theme_font_size_override("font_size", 16)
		topic_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		topic_list.allow_reselect = true
		for topic_variant in topics:
			var topic: Dictionary = topic_variant if topic_variant is Dictionary else {}
			topic_list.add_item(str(topic.get("title", "Раздел")))
		split.add_child(topic_list)
		var body_margin := MarginContainer.new()
		body_margin.add_theme_constant_override("margin_left", 14)
		body_margin.add_child(body)
		split.add_child(body_margin)

	var current_index := [0]
	var show_topic := func(index: int) -> void:
		var safe_index := clampi(index, 0, topics.size() - 1)
		current_index[0] = safe_index
		var topic: Dictionary = topics[safe_index] if topics[safe_index] is Dictionary else {}
		body.text = "[font_size=%d][b]%s[/b][/font_size]\r\n\r\n%s" % [24 if compact else 27, str(topic.get("title", "Studio Guide")), str(topic.get("body", ""))]
		body.scroll_to_line(0)
		progress.text = "%d / %d" % [safe_index + 1, topics.size()]
		if topic_picker != null:
			topic_picker.select(safe_index)
		if topic_list != null:
			topic_list.select(safe_index)

	if topic_picker != null:
		topic_picker.item_selected.connect(show_topic)
	if topic_list != null:
		topic_list.item_selected.connect(show_topic)

	var navigation := HBoxContainer.new()
	navigation.alignment = BoxContainer.ALIGNMENT_END
	navigation.add_theme_constant_override("separation", 8)
	root.add_child(navigation)
	var previous_button := Button.new()
	previous_button.text = "Назад"
	previous_button.custom_minimum_size = Vector2(110, 38)
	previous_button.pressed.connect(func() -> void: show_topic.call(current_index[0] - 1))
	navigation.add_child(previous_button)
	var next_button := Button.new()
	next_button.text = "Далее"
	next_button.custom_minimum_size = Vector2(110, 38)
	next_button.pressed.connect(func() -> void: show_topic.call(current_index[0] + 1))
	navigation.add_child(next_button)

	show_topic.call(0)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(700, 560) if compact else Vector2i(960, 680))
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Opened Bobux Studio guide"

func _show_studio_about_dialog() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "About Bobux Studio"
	dialog.dialog_text = "Bobux Studio\r\nRoblox-style DataModel editor, Luau runtime and play-test environment."
	dialog.ok_button_text = "Close"
	host.add_child(dialog)
	dialog.popup_centered(Vector2i(460, 190))
