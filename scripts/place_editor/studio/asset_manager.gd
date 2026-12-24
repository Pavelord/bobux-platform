extends Window
## Home > Assets and Window > Asset Manager share this single local browser.
## It never opens a place, publishes, or runs a script as part of importing.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const ImageDialog := preload("res://addons/roblox_studio/studio_image_dialog.gd")
const LocalInsert := preload("res://addons/roblox_studio/studio_local_model_insert.gd")
const SCOPE_BUTTONS := [
	["Project", "Project", "Open"], ["Places", "Places in Experience", "Explorer"],
	["Inventory", "My Inventory", "Assets"], ["Recent", "Recent Imports", "History"],
	["Bundled", "Bundled Assets", "Group"], ["Tools", "Templates", "Part"],
]
const INK := Color("#34373C")
const BLUE := Color("#166BCC")
var studio: Control
var catalog := preload("res://scripts/place_editor/studio/asset_inventory.gd").new()
var results := preload("res://scripts/place_editor/studio/asset_results.gd").new()
var scope := ""
var kind := ""
var order := "label"
var descending := false
var as_grid := true
var sidebar := VBoxContainer.new()
var project := Label.new()
var nav := {}
var search := LineEdit.new()
var filters := MenuButton.new()
var sort_button := MenuButton.new()
var chip := Button.new()
var status := Label.new()
var context := PopupMenu.new()
var _model_target := {}
var picker := FileDialog.new()
var slider := HSlider.new()
var grid_button: Button
var list_button: Button
var insert: Button
var on_part: Button
var reveal: Button
var copy: Button

func setup(owner_control: Control) -> void:
	studio = owner_control
	name = "StudioAssetManager"
	title = "Asset Manager"
	theme = studio.theme
	visible = false
	transient = true
	exclusive = false
	min_size = Vector2i(562, 320)
	close_requested.connect(hide)
	window_input.connect(_key)
	var surface := PanelContainer.new()
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame: StyleBoxFlat = studio._studio_panel_style(Color.WHITE, Color("#BCC2CB"), 1)
	frame.set_content_margin_all(7)
	surface.add_theme_stylebox_override("panel", frame)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	surface.add_child(root)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_build_sidebar(body)
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(main)
	_build_toolbar(main)
	results.setup(studio)
	results.selected.connect(_selection)
	results.activate.connect(_primary)
	results.menu_requested.connect(_context)
	results.sort_requested.connect(_sort)
	main.add_child(results)
	_build_footer(root)
	context.name = "QuickActions"
	context.id_pressed.connect(_action)
	add_child(context)
	picker.name = "ImportFiles"
	picker.title = "Import into this Studio session"
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	picker.use_native_dialog = true
	picker.filters = PackedStringArray([
		"*.png, *.jpg, *.jpeg, *.webp, *.ogg, *.wav, *.mp3, *.obj, *.fbx, *.glb, *.gltf, *.ogv ; Supported assets",
		"*.png, *.jpg, *.jpeg, *.webp ; Images", "*.ogg, *.wav, *.mp3 ; Audio",
		"*.obj, *.fbx, *.glb, *.gltf ; 3D models", "*.ogv ; Video",
	])
	picker.files_selected.connect(_import_files)
	add_child(picker)

func open() -> void:
	_refresh()
	if not visible:
		if not has_meta("opened"):
			set_meta("opened", true)
			popup_centered_clamped(Vector2i(896, 492), 0.94)
		else:
			show()
	else:
		grab_focus()
	search.grab_focus()
	search.select_all()

func _button(parent: Control, id: String, text: String, callback: Callable, icon: String = "") -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.custom_minimum_size = Vector2(26, 26)
	if not icon.is_empty():
		button.icon = studio._get_toolbar_icon(icon, INK)
		button.add_theme_constant_override("icon_max_width", 15)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _build_sidebar(body: HBoxContainer) -> void:
	sidebar.name = "InventoryNavigation"
	sidebar.custom_minimum_size.x = 178
	body.add_child(sidebar)
	project.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	project.custom_minimum_size.y = 25
	project.add_theme_font_size_override("font_size", 13)
	sidebar.add_child(project)
	for spec in SCOPE_BUTTONS:
		var id := str(spec[0])
		if id in ["Inventory", "Bundled"]:
			sidebar.add_child(HSeparator.new())
		var button := _button(sidebar, id, spec[1], _switch.bind(id), spec[2])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nav[id] = button
	nav.Inventory.tooltip_text = "Local drafts, cached files and files linked in this session"
	nav.Recent.tooltip_text = "Linked files stay available until you close Studio. Insert them to use them in your place."
	nav.Places.tooltip_text = "The open local place"
	var divider := VSeparator.new()
	sidebar.visibility_changed.connect(func() -> void: divider.visible = sidebar.visible)
	body.add_child(divider)

func _build_toolbar(main: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	main.add_child(bar)
	search.name = "Search"
	search.placeholder_text = "Search assets"
	search.tooltip_text = 'Search names, types or paths. Use "exact phrases", -terms, or asset_id:123.'
	search.custom_minimum_size = Vector2(94, 29)
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.clear_button_enabled = true
	search.text_changed.connect(func(_value: String) -> void: _render())
	search.text_submitted.connect(func(_text: String) -> void:
		if results.rows.size() == 1:
			results._select_index(0)
			_primary()
	)
	bar.add_child(search)
	filters.name = "Filter"
	filters.tooltip_text = "Filter by asset type"
	filters.icon = studio._get_toolbar_icon("Properties", INK)
	filters.add_theme_constant_override("icon_max_width", 16)
	filters.get_popup().id_pressed.connect(_filter)
	bar.add_child(filters)
	sort_button.name = "Sort"
	sort_button.tooltip_text = "Sort assets"
	sort_button.icon = Chrome.svg('<path d="M4 12V2m-3 3 3-3 3 3m3-3v10m-3-3 3 3 3-3" fill="none" stroke="#34373C" stroke-width="1.45"/>')
	for text_ in results.TITLES:
		sort_button.get_popup().add_radio_check_item(text_)
	sort_button.get_popup().add_separator()
	sort_button.get_popup().add_check_item("Descending", 10)
	sort_button.get_popup().id_pressed.connect(func(id: int) -> void:
		_sort(order if id == 10 else results.COLS[id])
	)
	bar.add_child(sort_button)
	var refresh := _button(bar, "Refresh", "", _refresh, "Refresh")
	refresh.tooltip_text = "Refresh local inventories"
	var import_btn := _button(bar, "Import", "Import", _choose_files)
	import_btn.tooltip_text = "Link one or more files locally. Nothing is uploaded or inserted automatically."
	for state in ["normal", "hover", "pressed"]:
		var color := BLUE if state == "normal" else Color("#105BB0")
		var style: StyleBoxFlat = studio._studio_panel_style(color, color, 0, 5)
		style.content_margin_left = 13
		style.content_margin_right = 13
		import_btn.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		import_btn.add_theme_color_override(state, Color.WHITE)
	chip.name = "TypeFilter"
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.pressed.connect(_filter.bind(0))
	main.add_child(chip)

func _build_footer(root: VBoxContainer) -> void:
	root.add_child(HSeparator.new())
	var bar := HBoxContainer.new()
	root.add_child(bar)
	var toggle := _button(bar, "ToggleSidebar", "", func() -> void: sidebar.visible = not sidebar.visible)
	toggle.icon = Chrome.svg('<path d="M1 2h12v10H1zM5 2v10" fill="none" stroke="#34373C" stroke-width="1.4"/>')
	toggle.tooltip_text = "Show or hide inventory navigation"
	status.name = "Status"
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(status)
	reveal = _button(bar, "Find", "Find in Explorer", _reveal)
	copy = _button(bar, "Copy", "", _copy, "Copy")
	on_part = _button(bar, "ImageOnPart", "On Part…", _on_part)
	on_part.tooltip_text = "Select a rectangular Part, then insert a Decal or repeating Texture on one face."
	on_part.hide()
	insert = _button(bar, "Insert", "Insert", _primary.bind(true))
	bar.add_child(VSeparator.new())
	list_button = _button(bar, "ListView", "", _view.bind(false))
	list_button.icon = Chrome.svg('<path d="M1 3h12M1 7h12M1 11h12" fill="none" stroke="#34373C" stroke-width="1.6"/>')
	list_button.tooltip_text = "List"
	grid_button = _button(bar, "GridView", "", _view.bind(true))
	grid_button.icon = Chrome.svg('<path fill="#34373C" d="M1 1h5v5H1zm7 0h5v5H8zM1 8h5v5H1zm7 0h5v5H8z"/>')
	grid_button.tooltip_text = "Grid"
	slider.name = "TileSize"
	slider.min_value = 48
	slider.max_value = 136
	slider.value = 84
	slider.step = 4
	slider.custom_minimum_size.x = 76
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = "Tile size"
	slider.value_changed.connect(results.resize_tiles)
	bar.add_child(slider)

func _refresh() -> void:
	catalog.rebuild(studio)
	results._thumbs.clear()
	if scope == "":
		scope = "Project" if not catalog.inventories.Project.is_empty() else ("Inventory" if not catalog.inventories.Inventory.is_empty() else "Bundled")
	_switch(scope, false)

func _switch(id: String, reset: bool = true) -> void:
	scope = id
	if reset:
		kind = ""
		search.clear()
		if scope in ["Project", "Places"]:
			catalog.refresh_project(studio)
	project.text = studio.current_map_name
	project.tooltip_text = project.text
	for key in nav:
		var style := Chrome.tool_style(false)
		var hover := Chrome.tool_style(false, true)
		hover.content_margin_left = 7
		nav[key].add_theme_stylebox_override("hover", hover)
		nav[key].add_theme_stylebox_override("pressed", hover)
		style.bg_color = Color("#DDEBFF") if key == id else Color.TRANSPARENT
		style.content_margin_left = 7
		nav[key].add_theme_stylebox_override("normal", style)
		nav[key].add_theme_color_override("font_color", BLUE if key == id else INK)
	var types: Array[String] = []
	for row: Dictionary in catalog.inventories[scope]:
		if not row.type in types:
			types.append(row.type)
	types.sort()
	if not kind in types:
		kind = ""
	var popup := filters.get_popup()
	popup.clear()
	popup.add_radio_check_item("All types", 0)
	for i in types.size():
		popup.add_radio_check_item(types[i], i + 1)
	_render()

func _filter(id: int) -> void:
	kind = filters.get_popup().get_item_text(id) if id > 0 else ""
	_render()

func _sort(field: String) -> void:
	descending = not descending if order == field else false
	order = field
	_render()

func _view(grid: bool) -> void:
	as_grid = grid
	_render()

func _render() -> void:
	var popup := filters.get_popup()
	for i in popup.item_count:
		popup.set_item_checked(i, popup.get_item_text(i) == kind if i > 0 else kind == "")
	chip.visible = kind != ""
	chip.text = kind + "  ×"
	chip.tooltip_text = "Remove type filter"
	for i in results.COLS.size():
		sort_button.get_popup().set_item_checked(i, results.COLS[i] == order)
	sort_button.get_popup().set_item_checked(sort_button.get_popup().get_item_index(10), descending)
	grid_button.add_theme_stylebox_override("normal", Chrome.tool_style(as_grid))
	list_button.add_theme_stylebox_override("normal", Chrome.tool_style(not as_grid))
	slider.visible = as_grid
	var empty := "No matching assets. Try a different search or remove the filter."
	if catalog.inventories[scope].is_empty():
		empty = "No assets linked yet. Import files or browse Bundled Assets."
		if scope == "Project":
			empty = "No asset references in this place. Insert a file from My Inventory or Bundled Assets."
	results.display(catalog.results(scope, search.text, kind, order, descending), as_grid, order, descending, empty)

func _selection(row: Dictionary) -> void:
	var action := str(row.get("entry", {}).get("action", ""))
	reveal.visible = not row.get("users", []).is_empty()
	copy.disabled = str(row.get("ref", "")).is_empty()
	copy.tooltip_text = _copy_label()
	insert.text = "Manage Plugins" if action == "plugin" else "Insert"
	on_part.visible = action == "image_file"
	if on_part.visible:
		insert.text = "ImageLabel"
		insert.tooltip_text = "Insert as screen UI in StarterGui"
	else:
		insert.tooltip_text = ""
	insert.visible = not action.is_empty() or row.is_empty()
	insert.disabled = action.is_empty()
	var detail := str(row.get("label", nav[scope].text))
	if reveal.visible and scope != "Places":
		detail += " (%d uses)" % row.users.size()
	_note("%d items   /   %s" % [results.rows.size(), detail])

func _note(message: String) -> void:
	status.text = message
	status.tooltip_text = message

func _choose_files() -> void:
	if not studio._is_studio_editing_locked():
		picker.popup_centered_clamped(Vector2i(790, 520), 0.92)
	else:
		_note("Stop Play or wait for Studio to finish before importing.")

func _import_files(paths: PackedStringArray) -> void:
	if studio._is_studio_editing_locked():
		return
	var count := catalog.index_files(paths)
	catalog.rebuild(studio)
	results._thumbs.clear()
	_switch("Recent")
	_note("Linked: %d   Existing: %d   Skipped: %d   /   Session only" % [count.added, count.existing, count.skipped])

func _on_part() -> void:
	var entry: Dictionary = results.chosen.get("entry", {})
	if entry.get("action") != "image_file": return
	if not studio._local_assets_controller.request_image(str(entry.path), "part"):
		_note(studio.toolbar_status_label.text if studio.toolbar_status_label else ImageDialog.SELECT_HINT)

func _primary(from_button := false) -> void:
	var row := results.chosen
	if row.is_empty():
		return
	if row.entry.is_empty():
		_reveal()
		return
	if studio._is_studio_editing_locked() or studio.is_restoring_history:
		_note("Stop Play or wait for Studio to finish before inserting.")
		return
	if row.entry.action == "image_file":
		if not studio._local_assets_controller.request_image(str(row.entry.path), "gui" if from_button else "auto"):
			_note(studio.toolbar_status_label.text if studio.toolbar_status_label else "Cannot insert this image.")
		return
	if row.entry.has("path") and row.entry.action != "plugin" and not FileAccess.file_exists(row.entry.path) and not ResourceLoader.exists(row.entry.path):
		_note("File no longer available. Refresh the inventory.")
		return
	if row.entry.action == "plugin":
		hide()
	studio._activate_toolbox_entry(row.entry)
	if scope == "Project":
		catalog.refresh_project(studio)
		_switch("Project", false)
	if row.entry.has("local_model_profile") and is_instance_valid(studio.toolbar_status_label):
		_note(studio.toolbar_status_label.text)

func _reveal() -> void:
	var users := []
	for id in results.chosen.get("users", []):
		var node := instance_from_id(id) as Node
		if is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion():
			users.append(node)
	if users.is_empty():
		_note("The reference is no longer in this place. Refresh to rescan.")
		return
	studio._set_editor_selection(users)
	hide()

func _copy_label() -> String:
	var ref := str(results.chosen.get("ref", ""))
	if ref.is_valid_int() or ref.begins_with("rbxassetid://"):
		return "Copy Asset ID"
	return "Copy Path" if ref.contains("/") else "Copy Reference"

func _copy() -> void:
	if copy.disabled:
		return
	DisplayServer.clipboard_set(str(results.chosen.ref).trim_prefix("rbxassetid://"))
	_note(_copy_label() + "  /  Copied")

func _local_draft_target() -> Dictionary:
	var row := results.chosen
	var entry: Dictionary = row.get("entry", {})
	if entry.get("action") != "model_draft" or not entry.get("local_model_profile") is String: return {}
	var payload: Variant = entry.get("payload")
	if not payload is Dictionary or not payload.get("draft_id") is String or payload.draft_id != row.get("ref"): return {}
	return {"owner": entry.local_model_profile, "id": payload.draft_id}

func _context() -> void:
	context.clear()
	_model_target = {}
	if insert.visible and not insert.disabled:
		var target := _local_draft_target()
		if not target.is_empty() and LocalInsert.has_asset_position(target.owner, target.id):
			_model_target = target
			context.add_item("Insert at Camera", 5)
			context.add_item("Insert at Asset Position", 6)
			context.set_item_tooltip(context.item_count - 1, "Use the positions saved in this draft. Captured selections are centered when saved.")
		else:
			context.add_item(insert.text, 1)
	if reveal.visible:
		context.add_item(reveal.text, 2)
	if not copy.disabled:
		context.add_item(_copy_label(), 3)
	if on_part.visible and ImageDialog.target(studio) != null:
		context.add_item(on_part.text, 4)
	if context.item_count > 0:
		context.position = Vector2i(get_mouse_position()) + (Vector2i.ZERO if gui_embed_subwindows else position)
		context.reset_size()
		context.popup()

func _action(id: int) -> void:
	var target := _model_target
	_model_target = {}
	match id:
		1: _primary(true)
		2: _reveal()
		3: _copy()
		4: _on_part()
		5, 6:
			# A menu cannot transfer to another selection or another profile.
			if target.is_empty() or target != _local_draft_target():
				_note(LocalInsert.MISSING)
				return
			if id == 5:
				_primary(true)
				return
			var result := LocalInsert.insert(studio, target.owner, target.id, true)
			if result.has("ok") and scope == "Project":
				catalog.refresh_project(studio)
				_switch("Project", false)
			if is_instance_valid(studio.toolbar_status_label):
				_note(studio.toolbar_status_label.text)

func _key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		hide()
	elif event.keycode == KEY_F and event.is_command_or_control_pressed():
		search.grab_focus()
		search.select_all()
	elif event.keycode == KEY_C and event.is_command_or_control_pressed() and not search.has_focus():
		_copy()
	else:
		return
	set_input_as_handled()
