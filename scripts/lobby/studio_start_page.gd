extends PanelContainer
## Develop has one shell. A page chooses the job; new files and archived
## records can never be opened by merely changing a tab.
signal template_selected(template_name: String, title: String)
signal project_selected(folder: String)
signal model_requested
signal avatar_requested
signal studio_requested
signal scripts_requested
signal back_requested

const UI := preload("res://scripts/creation_hub/develop_ui.gd")
const Projects := preload("res://scripts/creation_hub/develop_projects.gd")
const Templates := preload("res://scripts/creation_hub/develop_templates.gd")
const Library := preload("res://scripts/creation_hub/creator_library.gd")
const Guide := preload("res://scripts/creation_hub/develop_guide.gd")
const NAV := ["Home", "Recents", "Templates", "My Creations", "Archive", "Studio Guide"]
const ICONS := ["panels-top-left", "history", "boxes", "folder-open", "list-tree", "mouse-pointer-2"]
const CREATION := ["New Experience", "Create Model", "Create Avatar Item", "Open Scripts"]
const CREATE_ICONS := ["mountain", "box", "person-standing", "file-code-2"]
var display_name := ""
var _host: Node
var _account := ""
var _version := 0
var _page := ""
var _folded := false
var _desktop := true
var _tabs: Array[Button] = []
var _rail := PanelContainer.new()
var _hamburger := MenuButton.new()
var _create := MenuButton.new()
var _header := Label.new()
var _creator: Label
var _title: Label
var _fold: Button
var _studio: Button
var _brand: Button
var _find: Button
var _work := MarginContainer.new()
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()
var _view: Control
var _palette := PanelContainer.new()
var _search: LineEdit
var _results: BoxContainer

func setup(lobby: Node, username: String, first_page: String, category := "Experiences") -> void:
	_host = lobby
	_version = int(lobby._creator_page_generation)
	_account = _identity()
	display_name = username
	add_theme_stylebox_override("panel", UI.surface(UI.BASE, 0, 0, 0))
	var root := UI.box(self, true, 0)
	_top(root)
	_jump_box(root)
	var columns := UI.box(root, false, 0)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	_sidebar(columns)
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	columns.add_child(_scroll)
	_work.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(_work)
	_content.name = "DashboardContent"
	_content.add_theme_constant_override("separation", 18)
	_work.add_child(_content)
	resized.connect(_layout)
	_layout()
	navigate(first_page, category)

func _top(root: Control) -> void:
	var header := PanelContainer.new()
	var bg := UI.surface(UI.SIDE, 12, 8, 0, UI.LINE)
	bg.set_border_width_all(0)
	bg.border_width_bottom = 1
	header.add_theme_stylebox_override("panel", bg)
	root.add_child(header)
	var bar := UI.box(header, false, 7)
	_brand = UI.button(bar, "‹  Bobux", func(): back_requested.emit(), "quiet", "", 6)
	_brand.name = "BackToBobux"
	_hamburger.name = "DashboardMenu"
	_hamburger.text = "Menu"
	UI.style_button(_hamburger, "quiet", 6)
	for i in NAV.size(): _hamburger.get_popup().add_icon_item(UI.icon(ICONS[i]), NAV[i], i)
	_hamburger.get_popup().add_icon_item(UI.icon("search"), "Find a page or action", NAV.size())
	_hamburger.get_popup().id_pressed.connect(func(i: int):
		if i == NAV.size(): _toggle_search()
		elif i >= 0 and i < NAV.size(): navigate(NAV[i]))
	bar.add_child(_hamburger)
	_header.add_theme_font_size_override("font_size", 17)
	_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(_header)
	_find = UI.button(bar, "Search    Ctrl K", _toggle_search, "quiet", "search", 8)
	_find.name = "SearchDevelop"
	_create.name = "NewCreationMenu"
	_create.text = "Create"
	_create.icon = UI.icon("plus")
	UI.style_button(_create, "neutral")
	for i in CREATION.size(): _create.get_popup().add_icon_item(UI.icon(CREATE_ICONS[i]), CREATION[i], i)
	_create.get_popup().id_pressed.connect(create)
	bar.add_child(_create)
	_studio = UI.button(bar, "Open Studio", func(): studio_requested.emit(), "primary")
	_studio.name = "OpenStudio"

func _sidebar(parent: Control) -> void:
	_rail.name = "DevelopSidebar"
	var bg := UI.surface(UI.SIDE, 12, 16, 0, UI.LINE)
	bg.set_border_width_all(0)
	bg.border_width_right = 1
	_rail.add_theme_stylebox_override("panel", bg)
	parent.add_child(_rail)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rail.add_child(scroll)
	var sidebar := UI.box(scroll, true, 8)
	sidebar.size_flags_vertical = SIZE_EXPAND_FILL
	_title = UI.label(sidebar, "CREATOR", 11, UI.MUTED)
	_creator = UI.label(sidebar, display_name, 18)
	_creator.tooltip_text = display_name
	_creator.custom_minimum_size.y = 36
	for i in NAV.size():
		if i == 3 or i == 5: sidebar.add_child(HSeparator.new())
		var tab := UI.button(sidebar, NAV[i], navigate.bind(NAV[i]), "quiet", ICONS[i])
		tab.name = "Nav" + NAV[i].replace(" ", "")
		tab.tooltip_text = NAV[i]
		_tabs.append(tab)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	sidebar.add_child(spacer)
	_fold = UI.button(sidebar, "Hide sidebar", _toggle_rail, "quiet", "panels-top-left")
	_fold.name = "FoldSidebar"

func _toggle_rail() -> void:
	_folded = not _folded
	_layout()

func _layout() -> void:
	_desktop = size.x >= 790
	_rail.visible = _desktop
	_hamburger.visible = not _desktop
	_rail.custom_minimum_size.x = 68 if _folded else 225
	_title.visible = not _folded
	_creator.visible = not _folded
	_header.text = "Creator Dashboard" if size.x >= 642 else ""
	_studio.text = "Open Studio" if size.x >= 495 else "Studio"
	_find.visible = _desktop
	_brand.text = "‹  Bobux" if size.x >= 350 else "‹"
	_create.icon = UI.icon("plus") if size.x >= 420 else null
	_fold.text = "" if _folded else "Hide sidebar"
	_fold.tooltip_text = "Show sidebar" if _folded else "Hide sidebar"
	_fold.alignment = HORIZONTAL_ALIGNMENT_CENTER if _folded else HORIZONTAL_ALIGNMENT_LEFT
	for i in _tabs.size():
		var tab := _tabs[i]
		var active: bool = _page == NAV[i]
		tab.text = "" if _folded else NAV[i]
		tab.alignment = HORIZONTAL_ALIGNMENT_CENTER if _folded else HORIZONTAL_ALIGNMENT_LEFT
		UI.style_button(tab, "active" if active else "quiet", 9 if _folded else 12)
		tab.custom_minimum_size.y = 48
		tab.add_theme_constant_override("icon_max_width", 22)
		tab.add_theme_constant_override("h_separation", 13)
		tab.add_theme_font_size_override("font_size", 15)
	for edge in ["top", "bottom", "left", "right"]:
		_work.add_theme_constant_override("margin_" + edge, 25 if _desktop else 14)
	if is_instance_valid(_view) and _view.has_method("layout"): _view.layout(work_width())

func work_width() -> float:
	var rail := _rail.custom_minimum_size.x if _desktop else 0.0
	return maxf(245, size.x - rail - (66 if _desktop else 44))

func scroll_top() -> void:
	_scroll.scroll_vertical = 0

func navigate(page: String, section := "Experiences") -> void:
	if not current() or page not in NAV: return
	_close_search()
	_page = page
	_view = null
	UI.clear(_content)
	scroll_top()
	if page == "My Creations":
		_view = Library.new()
		_content.add_child(_view)
		_view.setup(_host, section)
	elif page == "Templates" or page == "Studio Guide":
		_view = Templates.new() if page == "Templates" else Guide.new()
		_content.add_child(_view)
		_view.setup(self)
	else:
		_view = Projects.new()
		_content.add_child(_view)
		_view.setup(self, page)
	_layout()

func create(id: int) -> void:
	if not current(): return
	_close_search()
	match id:
		0: navigate("Templates")
		1: model_requested.emit()
		2: avatar_requested.emit()
		3: scripts_requested.emit()

func projects(archived: bool) -> Array:
	return _host._studio_recent_projects(archived) if current() else []

func open_project(folder: String) -> void:
	if current(): project_selected.emit(folder)

func valid_project_name(title: String) -> bool:
	return current() and _host._valid_creator_project_name(title)

func start_template(option: String, title: String) -> void:
	if valid_project_name(title): template_selected.emit(option, title)

func open_library(category: String) -> void:
	navigate("My Creations", category)

func _identity() -> String:
	return "%s/%s" % [UserSession.user_id, UserSession.username]

func current() -> bool:
	return is_inside_tree() and is_instance_valid(_host) and _version == _host._creator_page_generation and _account == _identity()

func _process(_delta: float) -> void:
	if is_visible_in_tree() and is_instance_valid(_host) and _version == _host._creator_page_generation and _account != _identity():
		hide()
		_host._show_studio_start_page()

func _jump_box(parent: Control) -> void:
	_palette.name = "QuickSwitch"
	_palette.add_theme_stylebox_override("panel", UI.surface(UI.SIDE, 18, 12))
	_palette.hide()
	parent.add_child(_palette)
	var stack := UI.box(_palette, true, 6)
	var row := UI.box(stack, false)
	_search = UI.field(row, "PageSearch", "Find a page or action")
	_search.text_changed.connect(_filter)
	_search.text_submitted.connect(func(_value: String):
		if _results.get_child_count() > 0 and _results.get_child(0) is Button: _results.get_child(0).pressed.emit())
	UI.button(row, "", _close_search, "quiet", "x").name = "ClosePageSearch"
	_results = UI.box(stack, true, 3)

func _toggle_search() -> void:
	if _palette.visible:
		_close_search()
		return
	_palette.show()
	_search.clear()
	_filter("")
	_search.grab_focus()

func _filter(needle: String) -> void:
	UI.clear(_results)
	needle = needle.strip_edges().to_lower()
	for i in NAV.size() + CREATION.size():
		var page := i < NAV.size()
		var label: String = NAV[i] if page else CREATION[i - NAV.size()]
		if not needle.is_empty() and not needle in label.to_lower(): continue
		var callback := navigate.bind(label) if page else create.bind(i - NAV.size())
		UI.button(_results, label, callback, "quiet").alignment = HORIZONTAL_ALIGNMENT_LEFT
		if _results.get_child_count() >= 4: break
	if _results.get_child_count() == 0: UI.label(_results, "No matching pages or actions.", 14, UI.MUTED, true)

func _close_search() -> void:
	_palette.hide()
	UI.clear(_results)

func _input(event: InputEvent) -> void:
	if not current() or not is_visible_in_tree() or not event is InputEventKey: return
	if not event.pressed or event.echo: return
	if (event.ctrl_pressed or event.meta_pressed) and (event.keycode == KEY_K or event.physical_keycode == KEY_K):
		_toggle_search()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _palette.visible:
		_close_search()
		get_viewport().set_input_as_handled()
