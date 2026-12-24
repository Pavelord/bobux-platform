extends ConfirmationDialog
## The list always reflects real, currently registered DataModel services.
## Visibility is merely a view preference: it never creates/removes a service.
const Explorer := preload("res://addons/roblox_studio/roblox_explorer.gd")
const Icons := preload("res://addons/roblox_studio/studio_class_icons.gd")
var host: Control
var rows := {}
var summary: Label
var no_results: Label
var search: LineEdit

static func open(studio: Control) -> void:
	var existing := studio.get_node_or_null("ExplorerServices")
	if is_instance_valid(existing) and not existing.is_queued_for_deletion():
		existing.grab_focus()
		return
	var dialog := new()
	dialog.name = "ExplorerServices"
	dialog.host = studio
	studio.add_child(dialog)
	dialog._build()
	dialog.popup_centered_clamped(Vector2i(362, 480), 0.9)
	dialog.search.grab_focus.call_deferred()

static func save(studio: Control) -> void:
	studio._refresh_explorer()
	if is_instance_valid(studio.studio_layout_state):
		studio.studio_layout_state.changed()

func _build() -> void:
	title = "Show Services"
	ok_button_text = "Apply"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	search = LineEdit.new()
	search.name = "FilterServices"
	search.placeholder_text = "Filter services"
	search.clear_button_enabled = true
	search.text_changed.connect(_filter)
	column.add_child(search)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 1)
	scroll.add_child(list)
	var registered: Array = host.data_model.get_service_names()
	for kind in registered:
		if not kind.is_valid_identifier() or kind.length() > 128: continue
		var service: Node = host.data_model.get_service(kind)
		if not is_instance_valid(service): continue
		var row := CheckBox.new()
		row.name = "Service_" + kind
		row.text = kind
		row.icon = Icons.texture(kind)
		row.add_theme_constant_override("icon_max_width", 16)
		row.custom_minimum_size.y = 25
		row.button_pressed = host.roblox_explorer.shows_service(kind)
		row.toggled.connect(func(_value: bool): _update_count())
		rows[kind] = row
		list.add_child(row)
	no_results = Label.new()
	no_results.text = "No matching services"
	no_results.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	no_results.visible = false
	list.add_child(no_results)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	summary = Label.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_color_override("font_color", Color("#55647A"))
	footer.add_child(summary)
	var defaults := Button.new()
	defaults.name = "ServiceDefaults"
	defaults.text = "Restore Defaults"
	defaults.pressed.connect(_reset)
	footer.add_child(defaults)
	_update_count()
	confirmed.connect(_apply)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)

func _filter(text: String) -> void:
	var found := 0
	for kind in rows:
		var show_row: bool = kind.to_lower().contains(text.strip_edges().to_lower())
		rows[kind].visible = show_row
		if show_row: found += 1
	no_results.visible = found == 0

func _update_count() -> void:
	var shown := 0
	for row in rows.values():
		if row.button_pressed: shown += 1
	summary.text = "%d of %d shown" % [shown, rows.size()]

func _reset() -> void:
	for kind in rows:
		rows[kind].set_pressed_no_signal(kind not in Explorer.API_ONLY_SERVICES)
	_update_count()

func _apply() -> void:
	if is_instance_valid(host) and is_instance_valid(host.roblox_explorer):
		for kind in rows:
			host.roblox_explorer.set_service_visible(kind, rows[kind].button_pressed)
		save(host)
	queue_free()
