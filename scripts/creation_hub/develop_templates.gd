extends VBoxContainer
## One selection, one explicit create action. Browsing, filtering or changing
## a name must never allocate a project or replace a file.
const UI := preload("res://scripts/creation_hub/develop_ui.gd")
const OPTIONS := [
	["Baseplate", "Blank", "Grid and spawn pad", "A large flat world with a grid and a spawn location. Start building anywhere."],
	["Classic Baseplate", "Blank", "Studded floor", "A single classic baseplate. Add your own spawn and set the scale of the world."],
	["Water World", "Themed", "Ocean and island", "A water plane with a small island to build on. Add scenery or extend the shore."],
	["Town", "Themed", "Street layout", "Two crossing roads, a field and simple buildings for a town you can expand."],
	["Obby 1", "Gameplay", "Obstacle course", "A starter obstacle course with a spawn. Open the place to inspect its layout."],
	["Obby 2", "Gameplay", "Platforming route", "A second obstacle course and spawn with a different scale and route."]
]
var _shell: Control
var _items: Array[Button] = []
var _filters: Array[Button] = []
var _grid := GridContainer.new()
var _body := BoxContainer.new()
var _title: Label
var _description: Label
var _input: LineEdit
var _state: Label
var _create: Button
var _summary: PanelContainer
var _selected := 0
var _mobile := false
var _preview: PanelContainer
var _header: Label
var _current_filter := 0
var _submitted := false

func setup(shell: Control) -> void:
	_shell = shell
	name = "TemplateChooser"
	add_theme_constant_override("separation", 14)
	_header = UI.label(self, "Templates", 27)
	var choices := HFlowContainer.new()
	choices.add_theme_constant_override("h_separation", 6)
	choices.add_theme_constant_override("v_separation", 6)
	add_child(choices)
	var groups := ["All", "Blank", "Gameplay", "Themed"]
	for i in groups.size():
		var tab := UI.button(choices, groups[i], _choose.bind(i), "quiet", "", 10)
		tab.name = "TemplateFilter%d" % i
		_filters.append(tab)
	add_child(_body)
	_body.add_theme_constant_override("separation", 18)
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.size_flags_vertical = SIZE_SHRINK_BEGIN
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_body.add_child(_grid)
	for i in OPTIONS.size():
		var info: Array = OPTIONS[i]
		var item := UI.button(_grid, "", _select.bind(i), "quiet", "", 0)
		item.name = "TemplateOption%d" % i
		item.tooltip_text = str(info[0])
		item.custom_minimum_size = Vector2(110, 178)
		item.size_flags_horizontal = SIZE_EXPAND_FILL
		_items.append(item)
		var inset := MarginContainer.new()
		for edge in ["top", "left", "right", "bottom"]: inset.add_theme_constant_override("margin_" + edge, 9)
		inset.mouse_filter = MOUSE_FILTER_IGNORE
		item.add_child(inset)
		inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var stack := UI.box(inset, true, 6)
		stack.mouse_filter = MOUSE_FILTER_IGNORE
		UI.picture(stack, "", 72, str(info[0])).size_flags_vertical = SIZE_EXPAND_FILL
		UI.label(stack, str(info[0]), 15).mouse_filter = MOUSE_FILTER_IGNORE
	_summary = UI.card(_body, UI.PANEL, 15)
	_summary.name = "TemplateDetails"
	_summary.size_flags_vertical = SIZE_SHRINK_BEGIN
	var details := UI.box(_summary, true, 12)
	_preview = UI.card(details, UI.SIDE, 0)
	_title = UI.label(details, "", 19)
	_description = UI.label(details, "", 14, UI.MUTED, true)
	UI.label(details, "Experience name", 14)
	_input = UI.field(details, "NewExperienceName", "")
	_input.max_length = 60
	_input.text_changed.connect(func(_value: String): _validate())
	_input.text_submitted.connect(func(_value: String): _submit())
	_state = UI.label(details, "", 13, UI.MUTED, true)
	_state.name = "TemplateState"
	_create = UI.button(details, "Create in Studio", _submit, "primary", "plus")
	_create.name = "ConfirmNewExperience"
	_choose(0)

func _choose(index: int) -> void:
	_current_filter = index
	_header.text = "All Templates" if index == 0 else _filters[index].text
	for i in _filters.size(): UI.style_button(_filters[i], "active" if i == index else "quiet", 10)
	var first := -1
	for i in _items.size():
		_items[i].visible = index == 0 or OPTIONS[i][1] == _filters[index].text
		if _items[i].visible and first == -1: first = i
	_select(_selected if _items[_selected].visible else maxi(0, first))
	layout(_shell.work_width())

func _select(index: int) -> void:
	if _submitted: return
	_selected = index
	for i in _items.size():
		var selected := index == i
		var frame := UI.surface(UI.ACTIVE if selected else UI.PANEL, 0, 0, 9, UI.LINK if selected else UI.LINE)
		if selected: frame.set_border_width_all(2)
		_items[i].add_theme_stylebox_override("normal", frame)
		_items[i].add_theme_stylebox_override("hover", UI.surface(UI.ELEVATED, 0, 0, 9, UI.LINK))
		_items[i].add_theme_stylebox_override("pressed", frame)
	var info: Array = OPTIONS[index]
	UI.clear(_preview)
	UI.picture(_preview, "", 146, str(info[0]))
	_title.text = str(info[0])
	_description.text = str(info[3])
	_input.placeholder_text = str(info[0]) + " (automatic)"
	_validate()

func _validate() -> void:
	var chosen := _input.text.strip_edges()
	var valid: bool = _shell.valid_project_name(chosen)
	_create.disabled = not valid or _submitted
	_state.text = "Local draft. Existing places stay unchanged." if valid else "Use a short name without reserved file characters."
	_state.add_theme_color_override("font_color", UI.MUTED if valid else Color("#ffb1a0"))

func _submit() -> void:
	if _submitted or _create.disabled or not _shell.current() or not is_inside_tree(): return
	_submitted = true
	_create.disabled = true
	_shell.start_template(str(OPTIONS[_selected][0]), _input.text.strip_edges())
	# A failed open leaves the chooser mounted, ready for a correction.
	if is_inside_tree():
		_submitted = false
		_validate()

func layout(width: float) -> void:
	_mobile = width < 724
	_body.vertical = _mobile
	_summary.custom_minimum_size.x = 0 if _mobile else clampf(width * 0.31, 261, 330)
	_summary.size_flags_horizontal = SIZE_EXPAND_FILL if _mobile else SIZE_SHRINK_BEGIN
	_preview.visible = not _mobile
	var area := width if _mobile else width - _summary.custom_minimum_size.x - 18
	_grid.columns = clampi(floori((area + 12.0) / (145 if _mobile else 212)), 1, 3)
	if _current_filter > 0: _grid.columns = mini(_grid.columns, 2)
	for item in _items: item.custom_minimum_size.y = 136 if _mobile else clampf(area / _grid.columns + 15, 173, 248)
