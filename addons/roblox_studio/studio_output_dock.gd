extends PanelContainer
## Session-only Studio output. This dock follows the workspace, not a document;
## scripts need not have an open editor tab. Never interpret Luau strings as BBCode.
const Chrome := preload("res://addons/roblox_studio/studio_chrome_theme.gd")
const LIMIT := 400
const LINE_LIMIT := 4096
const LEVELS := ["Message", "Warning", "Error"]
const COLORS := [Color("#243445"), Color("#975206"), Color("#B72A35")]
const SOURCES := ["All contexts", "Server", "Client", "Command"]
const DEFAULT_HEIGHT := 152.0
enum Detail { TIMESTAMP, CONTEXT, SOURCE }

var host: Node
var column: VBoxContainer
var toggle := Button.new()
var severity := OptionButton.new()
var context_filter := OptionButton.new()
var search := LineEdit.new()
var console := RichTextLabel.new()
var rows: Array[Dictionary] = []
var erase := Button.new()
var title := Label.new()
var _preferred := DEFAULT_HEIGHT
var _dragging := false
var _drag_base := 0.0
var _executing := false
var _command_error := false
var _unread := 0
var _needs_flush := false
var _rendered := 0
var _matched := 0
var _details: PopupMenu
var _clock_second := -1
var _clock_prefix := ""

func configure(studio: Node) -> void:
	host = studio
	name = "StudioOutput"
	hide()
	column = host.script_editor_home as VBoxContainer
	column.add_child(self)
	column.child_order_changed.connect(_dock_last, CONNECT_DEFERRED)
	column.resized.connect(_fit)
	host.script_editor_tabs.visibility_changed.connect(_fit)
	host.script_editor_tabs.minimum_size_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	add_theme_stylebox_override("panel", host._studio_panel_style(Color.WHITE, Color("#C7CCD2"), 1))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 3)
	add_child(body)
	var grip := ColorRect.new()
	grip.name = "Resize"
	grip.custom_minimum_size.y = 5
	grip.mouse_default_cursor_shape = CURSOR_VSIZE
	grip.color = Color("#D6DCE5")
	grip.tooltip_text = "Drag to resize Output. Double-click to reset."
	grip.gui_input.connect(_resize_input)
	grip.mouse_entered.connect(func(): grip.color = Color("#529CE4"))
	grip.mouse_exited.connect(func(): grip.color = Color("#D6DCE5"))
	body.add_child(grip)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 4)
	body.add_child(tools)
	title.text = "  Output"
	title.add_theme_font_size_override("font_size", 12)
	tools.add_child(title)
	_filter(tools, severity, ["All types", "Messages", "Warnings", "Errors"], "Filter by message type")
	_filter(tools, context_filter, SOURCES, "Filter by execution context")
	search.placeholder_text = "Filter output"
	search.add_theme_font_size_override("font_size", 12)
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.text_changed.connect(_refilter)
	tools.add_child(search)
	erase.text = "Clear"
	erase.tooltip_text = "Clear all output (Ctrl+K)"
	erase.pressed.connect(clear)
	tools.add_child(erase)
	_build_details(tools)
	var close := Button.new()
	close.icon = Chrome.svg('<path d="M3 3l8 8M11 3l-8 8" stroke="#3B5368" stroke-width="1.5"/>')
	close.tooltip_text = "Hide Output"
	close.pressed.connect(hide)
	tools.add_child(close)
	console.size_flags_vertical = SIZE_EXPAND_FILL
	console.bbcode_enabled = false
	console.selection_enabled = true
	console.focus_mode = FOCUS_CLICK
	console.scroll_following = true
	console.add_theme_color_override("default_color", Color("#243445"))
	console.add_theme_color_override("font_selected_color", Color.WHITE)
	console.add_theme_color_override("selection_color", Color("#2975BB"))
	console.add_theme_font_size_override("normal_font_size", 12)
	console.add_theme_constant_override("line_separation", 3)
	console.meta_clicked.connect(_open_source)
	body.add_child(console)
	toggle.name = "ToggleOutput"
	toggle.toggle_mode = true
	toggle.tooltip_text = "Show or hide Output"
	toggle.icon = Chrome.svg('<path d="M1 2h12v10H1zM3 5l2 2-2 2M7 9h4" fill="none" stroke="#32638E" stroke-width="1.35"/>')
	toggle.pressed.connect(func(): visible = not visible)
	host.toolbar_status_label.get_parent().add_child(toggle)
	visibility_changed.connect(_visibility)
	_visibility()
	var engine := host.get_node("/root/LuaScriptEngine")
	if engine.has_signal("detailed_script_message"):
		engine.connect("detailed_script_message", record)
	else:
		engine.connect("script_message", _legacy)

func _build_details(bar: HBoxContainer) -> void:
	var button := MenuButton.new()
	button.name = "OutputDetails"
	button.tooltip_text = "Output details"
	button.accessibility_name = button.tooltip_text
	button.focus_mode = FOCUS_ALL
	button.custom_minimum_size = Vector2(26, 22)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.icon = Chrome.svg('<g fill="#3B5368"><circle cx="3" cy="7" r="1.25"/><circle cx="7" cy="7" r="1.25"/><circle cx="11" cy="7" r="1.25"/></g>')
	bar.add_child(button)
	_details = button.get_popup()
	host._style_studio_popup(_details)
	_details.hide_on_checkable_item_selection = false
	for caption in ["Show Timestamp", "Show Context", "Show Source"]:
		_details.add_check_item(caption, _details.item_count)
		_details.set_item_checked(_details.item_count - 1, true)
	_details.id_pressed.connect(_toggle_detail)

func _toggle_detail(id: int) -> void:
	var index := _details.get_item_index(id)
	if index < 0: return
	_details.set_item_checked(index, not _details.is_item_checked(index))
	_refilter()

func _filter(bar: HBoxContainer, field: OptionButton, options: Array, hint: String) -> void:
	for option in options: field.add_item(option)
	field.tooltip_text = hint
	field.add_theme_font_size_override("font_size", 11)
	field.item_selected.connect(_refilter)
	bar.add_child(field)

func _dock_last() -> void:
	# Undocking a script and attaching it again inserts it after this dock.
	if is_inside_tree() and get_index() != column.get_child_count() - 1:
		column.move_child(self, -1)

func _fit() -> void:
	if not visible or not is_inside_tree(): return
	var space := minf(column.size.y, get_viewport_rect().size.y - column.global_position.y - 36)
	for child in column.get_children():
		if child == self or not child is Control or not child.visible: continue
		var required: float = child.get_combined_minimum_size().y
		if child == host.terrain_editor_slot or child == host.script_editor_tabs:
			required = maxf(160, required)
		space -= required
	custom_minimum_size.y = clampf(_preferred, 72.0, maxf(72, space))
	title.visible = column.size.x > 460

func _resize_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and not event.double_click
		_drag_base = event.global_position.y + size.y
		if event.double_click:
			_preferred = DEFAULT_HEIGHT
			_fit()
	elif event is InputEventMouseMotion and _dragging:
		_preferred = clampf(_drag_base - event.global_position.y, 72.0, 620.0)
		_fit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo: return
	if not event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.keycode != KEY_K: return
	var focus := get_viewport().gui_get_focus_owner()
	if focus == toggle or (focus != null and is_ancestor_of(focus)):
		clear()
		get_viewport().set_input_as_handled()

func _visibility() -> void:
	_dragging = false
	if visible:
		_unread = 0
		_fit()
	toggle.set_pressed_no_signal(visible)
	_queue_flush()

func begin_console_command() -> void:
	_executing = true
	_command_error = false

func finish_console_command(result: Dictionary) -> void:
	if not result.get("ok", false) and not _command_error:
		record(host, str(result.get("error", "Command failed")), 3, false)
	_executing = false

func _legacy(context: Node, message: String, is_error: bool) -> void:
	record(context, message, 3 if is_error else 0, false)

func _script(node: Node) -> bool:
	return is_instance_valid(node) and str(node.get_meta("script_type", node.get_meta("roblox_class", ""))) in ["Script", "LocalScript", "ModuleScript"]

func _timestamp() -> String:
	# Capture once, including at a second boundary. Keep timezone conversion
	# out of the hot path when many messages arrive in one second.
	var millis := int(Time.get_unix_time_from_system() * 1000.0)
	var seconds := int(millis / 1000.0)
	if _clock_second != seconds:
		_clock_second = seconds
		var offset := int(Time.get_time_zone_from_system().bias) * 60
		_clock_prefix = Time.get_time_string_from_unix_time(seconds + offset)
	return "%s.%03d" % [_clock_prefix, millis % 1000]

func record(context: Node, message: String, message_type: int, is_server: bool) -> void:
	if not is_instance_valid(context) or not is_instance_valid(host) or not is_inside_tree(): return
	var command: bool = context == host or context == host.data_model
	if not command and not host._is_studio_ai_scene_node(context) and not (
		is_instance_valid(host.studio_playtest_player) and host.studio_playtest_player.is_ancestor_of(context)):
		return
	command = command or _executing
	var origin := 3 if command else (1 if is_server else 2)
	var level := 2 if message_type >= 3 else (1 if message_type == 2 else 0)
	if _executing and level == 2: _command_error = true
	if command and not visible: show()
	if not visible: _unread = mini(100, _unread + 1)
	if rows.size() >= LIMIT:
		# Evict in batches instead of rebuilding hundreds of rows on every print.
		rows = rows.slice(64)
		_rendered = 0
	var source: bool = not command and _script(context)
	rows.append({
		"time": _timestamp(),
		"level": level, "origin": origin,
		"text": message if message.length() <= LINE_LIMIT else message.left(LINE_LIMIT) + "…",
		"name": str(context.name).left(128) if source else "",
		"id": context.get_instance_id() if source else 0,
		"ref": str(context.get_meta("roblox_ref", "")).left(160) if source else "",
		"model": host.data_model.get_instance_id() if is_instance_valid(host.data_model) else 0,
	})
	_queue_flush()

func _open_source(row: Variant) -> void:
	if not row is Dictionary or not row.has("id") or not is_instance_valid(host): return
	if host.studio_playtest_active:
		host.toolbar_status_label.text = "Stop the playtest to open script source."
		return
	var target := instance_from_id(row.id) as Node
	if not _script(target) or not host._is_studio_ai_scene_node(target):
		target = null
		# Resolve a stopped playtest clone only against open authored scripts from
		# this DataModel. Never follow a name/path supplied by untrusted output.
		if not row.ref.is_empty() and is_instance_valid(host.data_model) and row.model == host.data_model.get_instance_id():
			for id in host.open_scripts:
				var candidate := instance_from_id(id) as Node
				if _script(candidate) and host._is_studio_ai_scene_node(candidate) and str(candidate.get_meta("roblox_ref", "")) == row.ref:
					target = candidate
					break
	if not is_instance_valid(target):
		host.toolbar_status_label.text = "Source no longer available."
		return
	host._open_script_in_editor(target)

func clear() -> void:
	rows.clear()
	_unread = 0
	_refilter()

func _refilter(_value: Variant = null) -> void:
	_rendered = 0
	_queue_flush()

func _queue_flush() -> void:
	if _needs_flush: return
	_needs_flush = true
	_flush.call_deferred()

func _flush() -> void:
	_needs_flush = false
	if not is_inside_tree(): return
	toggle.text = "Output" if not _unread else ("Output (99+)" if _unread > 99 else "Output (%d)" % _unread)
	if not visible: return
	erase.disabled = rows.is_empty()
	if _rendered == 0:
		console.clear()
		_matched = 0
	var needle := search.text.strip_edges().to_lower()
	for i in range(_rendered, rows.size()):
		var entry := rows[i]
		if severity.selected and entry.level != severity.selected - 1: continue
		if context_filter.selected and entry.origin != context_filter.selected: continue
		if not needle.is_empty() and not (needle in entry.text.to_lower() or needle in entry.name.to_lower()): continue
		if _matched == 0: console.clear()
		else: console.add_text("\n")
		_matched += 1
		_draw_entry(entry)
	_rendered = rows.size()
	if not _matched:
		console.clear()
		console.push_color(Color("#677A8E"))
		console.add_text("  No matching output. Clear the filters to see every message." if rows else "  No output yet. Run a command or start a playtest.")
		console.pop()
	title.tooltip_text = "%d of %d messages" % [_matched, rows.size()]

func _draw_entry(entry: Dictionary) -> void:
	if _details.is_item_checked(Detail.TIMESTAMP):
		console.push_color(Color("#68778A"))
		console.add_text("  %s   " % entry.time)
		console.pop()
	if _details.is_item_checked(Detail.CONTEXT):
		console.push_color(Color("#28659D"))
		console.add_text("%s   " % SOURCES[entry.origin])
		console.pop()
	console.push_color(COLORS[entry.level])
	if entry.level: console.add_text("%s: " % LEVELS[entry.level])
	console.add_text(entry.text)
	console.pop()
	# Detailed messages provide the source node but no line number.
	if entry.id and _details.is_item_checked(Detail.SOURCE):
		console.push_color(Color("#326AA6"))
		console.add_text("   ")
		console.push_meta(entry)
		console.add_text(entry.name)
		console.pop()
		console.pop()
