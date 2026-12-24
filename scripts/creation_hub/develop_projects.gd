extends VBoxContainer
## Context-specific project surfaces. The archive intentionally has no open
## action; a restore changes only the profile index, never a project file.
const UI := preload("res://scripts/creation_hub/develop_ui.gd")
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const Scripts := preload("res://addons/roblox_studio/toolbox_script_store.gd")
const PAGE_SIZE := 14
var _shell: Control
var _source: Array
var _archived := false
var _stack: VBoxContainer
var _count: Label
var _message: Label
var _search: LineEdit
var _offset := 0
var _hero: BoxContainer
var _actions: GridContainer
var _front: PanelContainer
var _detail: BoxContainer
var _rows: Array[Control] = []
var _grid_view := false
var _tiles: GridContainer
var _as_grid: Button
var _as_list: Button

func setup(shell: Control, page: String) -> void:
	_shell = shell
	_archived = page == "Archive"
	_source = _shell.projects(_archived)
	add_theme_constant_override("separation", 20)
	if page == "Home":
		_home()
	else:
		_list()

func _home() -> void:
	name = "HomeOverview"
	UI.label(self, "Welcome, " + _shell.display_name, 27).tooltip_text = _shell.display_name
	_hero = UI.box(self, false, 18)
	_front = UI.card(_hero, UI.PANEL, 0)
	_front.size_flags_stretch_ratio = 1.65
	var tile := UI.box(_front, true, 0)
	var empty := _source.is_empty()
	var latest: Dictionary = {} if empty else _source.front()
	var art := UI.picture(tile, str(latest.get("preview", "")), 206, str(latest.get("template_source", "")))
	art.name = "FeaturedPreview"
	art.size_flags_vertical = SIZE_EXPAND_FILL
	var copy := UI.box(UI.card(tile, UI.PANEL, 15), true, 6)
	var title := "Start your first experience" if empty else str(latest.name)
	UI.label(copy, "GET STARTED" if empty else "LAST EDITED", 11, UI.LINK)
	UI.label(copy, title, 21).tooltip_text = title
	_detail = UI.box(copy, false, 8)
	UI.label(_detail, "A new local place in Studio" if empty else UI.stamp(int(latest.modified)), 13, UI.MUTED)
	if empty:
		UI.button(_detail, "Choose a template", _shell.navigate.bind("Templates"), "primary").name = "ChooseTemplate"
	else:
		UI.button(_detail, "Continue in Studio", _shell.open_project.bind(str(latest.folder)), "primary").name = "ContinueProject"
	var summary := UI.box(UI.card(_hero), true, 9)
	summary.name = "DeviceSummary"
	UI.label(summary, "On this device", 19)
	var fields := ["Experiences", "Models", "Avatar Items", "Scripts"]
	var icons := ["mountain", "box", "person-standing", "file-code-2"]
	var values := [_source.size(), Drafts.list_local("models", true).size(), Drafts.list_local("avatar_items", true).size(), Scripts.list_local().size()]
	for i in fields.size():
		var jump := UI.button(summary, "%s    %d" % [fields[i], values[i]], _shell.open_library.bind(fields[i]), "quiet", icons[i], 9)
		jump.name = "Inventory%d" % i
		jump.custom_minimum_size.y = 46
		jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if i != fields.size() - 1: summary.add_child(HSeparator.new())
	UI.label(self, "Quick actions", 20)
	_actions = GridContainer.new()
	_actions.add_theme_constant_override("h_separation", 14)
	_actions.add_theme_constant_override("v_separation", 12)
	add_child(_actions)
	_action("Create Model", "Build with parts or import a 3D file.", "box", 1, Color("#6d98ff"))
	_action("Create Avatar Item", "Fit an accessory or preview clothing.", "person-standing", 2, Color("#bf96fc"))
	_action("Open Scripts", "Work with local scripts in Toolbox.", "file-code-2", 3, Color("#48cdb2"))

func _action(title: String, description: String, symbol: String, index: int, accent: Color) -> void:
	var panel := UI.card(_actions, UI.PANEL, 15)
	var column := UI.box(panel, true, 6)
	var action := UI.button(column, title, _shell.create.bind(index), "quiet", symbol, 5)
	action.name = "QuickAction%d" % index
	action.alignment = HORIZONTAL_ALIGNMENT_LEFT
	action.add_theme_font_size_override("font_size", 17)
	action.add_theme_color_override("icon_normal_color", accent)
	action.add_theme_constant_override("icon_max_width", 22)
	var hint := UI.label(column, description, 14, UI.MUTED, true)
	hint.mouse_filter = MOUSE_FILTER_IGNORE
	column.mouse_filter = MOUSE_FILTER_IGNORE
	panel.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_shell.create(index))

func _list() -> void:
	name = "ProjectArchive" if _archived else "RecentTimeline"
	UI.label(self, "Archive" if _archived else "Recents", 27)
	_message = UI.label(self, "Restore a hidden experience to My Creations. No files are moved or deleted." if _archived else "Continue working on this device, ordered by last edit.", 15, UI.MUTED, true)
	var bar := UI.box(self, false, 8)
	_search = UI.field(bar, "ProjectFilter", "Find archived experiences" if _archived else "Find recent experiences")
	if not _archived:
		_as_list = UI.button(bar, "", _view_mode.bind(false), "active", "list-tree")
		_as_list.name = "RecentList"
		_as_list.tooltip_text = "Timeline"
		_as_grid = UI.button(bar, "", _view_mode.bind(true), "quiet", "panels-top-left")
		_as_grid.name = "RecentGrid"
		_as_grid.tooltip_text = "Grid"
	_search.text_changed.connect(func(_value: String):
		_offset = 0
		_render())
	_count = UI.label(self, "", 13, UI.MUTED)
	_stack = VBoxContainer.new()
	_stack.add_theme_constant_override("separation", 8)
	add_child(_stack)
	_render()

func _view_mode(use_grid: bool) -> void:
	_grid_view = use_grid
	UI.style_button(_as_grid, "active" if use_grid else "quiet")
	UI.style_button(_as_list, "quiet" if use_grid else "active")
	_render()

func _step(change: int) -> void:
	_offset += change
	_render()
	_shell.scroll_top()

func _restore(folder: String) -> void:
	if not _shell.current() or not is_inside_tree(): return
	if not Drafts.archive_project(folder, false):
		_message.text = "This project could not be restored. Its local files have not been changed."
		return
	_message.text = "Restored to My Creations: " + folder.get_file()
	_source = _shell.projects(true)
	_render()

func _render() -> void:
	_rows.clear()
	_tiles = null
	UI.clear(_stack)
	var found: Array = []
	var query := _search.text.strip_edges().to_lower()
	for record in _source:
		if query.is_empty() or query in str(record.name).to_lower(): found.append(record)
	_search.get_parent().visible = not _source.is_empty()
	if _offset >= found.size(): _offset = maxi(0, _offset - PAGE_SIZE)
	var end := mini(_offset + PAGE_SIZE, found.size())
	_count.visible = not found.is_empty()
	_count.text = "%d–%d of %d" % [_offset + 1, end, found.size()]
	if found.is_empty():
		var state := UI.box(UI.card(_stack, UI.SIDE, 24), true, 14)
		if not query.is_empty():
			UI.label(state, "No matching experiences.", 17, UI.MUTED, true)
			UI.button(state, "Clear search", func():
				_search.clear()
				_render()).name = "ClearProjectFilter"
		elif _archived:
			UI.label(state, "Nothing is archived on this device.", 17, UI.MUTED, true)
			UI.button(state, "Manage experiences", _shell.open_library.bind("Experiences")).name = "ManageExperiences"
		else:
			UI.label(state, "Your saved experiences will appear here.", 17, UI.MUTED, true)
			UI.button(state, "Choose a template", _shell.navigate.bind("Templates"), "primary").name = "ChooseTemplate"
		return
	var last := ""
	if _grid_view:
		_tiles = GridContainer.new()
		_tiles.name = "RecentCards"
		_tiles.add_theme_constant_override("h_separation", 14)
		_tiles.add_theme_constant_override("v_separation", 14)
		_stack.add_child(_tiles)
	for i in range(_offset, end):
		var record: Dictionary = found[i]
		if _grid_view:
			var column := UI.box(UI.card(_tiles, UI.PANEL, 11), true, 9)
			UI.picture(column, str(record.preview), 155, str(record.get("template_source", "")))
			UI.label(column, str(record.name), 16).tooltip_text = str(record.name)
			UI.label(column, UI.stamp(int(record.modified)), 13, UI.MUTED)
			UI.button(column, "Continue", _shell.open_project.bind(str(record.folder)), "neutral").name = "ContinueProject"
			continue
		var date := UI.stamp(int(record.modified)).left(10)
		if not _archived and date != last:
			UI.label(_stack, date, 13, UI.LINK)
			last = date
		var row := UI.box(UI.card(_stack, UI.PANEL, 11), false, 14)
		row.name = "ArchivedItem" if _archived else "RecentItem"
		_rows.append(row)
		var art := UI.picture(row, str(record.preview), 56, str(record.get("template_source", "")))
		art.size_flags_horizontal = SIZE_SHRINK_BEGIN
		art.custom_minimum_size.x = 94
		var copy := UI.box(row, true, 5)
		UI.label(copy, str(record.name), 16).tooltip_text = str(record.name)
		UI.label(copy, "Last edit: " + UI.stamp(int(record.modified)) if _archived else UI.stamp(int(record.modified)).right(5) + "   /   On device", 13, UI.MUTED)
		if _archived:
			UI.button(row, "Restore", _restore.bind(str(record.folder)), "neutral", "undo-2").name = "RestoreProject"
		else:
			UI.button(row, "Continue", _shell.open_project.bind(str(record.folder)), "neutral").name = "ContinueProject"
	if found.size() > PAGE_SIZE:
		var footer := UI.box(_stack, false)
		UI.button(footer, "Previous", _step.bind(-PAGE_SIZE)).disabled = _offset == 0
		UI.button(footer, "Next", _step.bind(PAGE_SIZE)).disabled = end >= found.size()
	layout(_shell.work_width())

func layout(width: float) -> void:
	if _hero != null:
		_hero.vertical = width < 735
		_detail.vertical = width < 386
		_actions.columns = 3 if width >= 792 else 1
	if is_instance_valid(_tiles): _tiles.columns = clampi(floori((width + 14) / 239), 1, 5)
	for row in _rows:
		row.get_child(0).visible = width >= 460
