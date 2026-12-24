extends ConfirmationDialog
## Compact Insert Object palette. Entries represent supported authoring paths;
## a reflected class existing in the runtime is not by itself authoring support.
const GROUPS := {
	"3D Interfaces": ["ClickDetector", "Decal", "ProximityPrompt", "SurfaceAppearance", "Texture"],
	"Adornments": ["SelectionBox"],
	"Animation": ["Animation", "AnimationController", "Animator", "Bone", "Keyframe", "KeyframeMarker", "KeyframeSequence", "Pose"],
	"Audio": ["Sound", "SoundGroup"],
	"Chat": ["TextChannel", "TextChatCommand"],
	"Containers": ["Configuration", "Folder", "Model", "WorldModel"],
	"Effects": ["Beam", "Fire", "ParticleEmitter", "PointLight", "Smoke", "Sparkles", "SpotLight", "SurfaceLight", "Trail"],
	"Environment": ["Atmosphere", "BloomEffect", "Camera", "ColorCorrectionEffect", "ColorGradingEffect", "MaterialVariant", "Team", "ViewportCamera"],
	"Gameplay": ["BodyColors", "Character", "Humanoid", "Tool"],
	"Geometry": ["CornerWedgePart", "MeshPart", "Part", "Seat", "SpawnLocation", "TrussPart", "VehicleSeat", "WedgePart"],
	"GUI": ["BillboardGui", "CanvasGroup", "Frame", "ImageButton", "ImageLabel", "ScreenGui", "ScrollingFrame", "SurfaceGui", "TextBox", "TextButton", "TextLabel", "ViewportFrame"],
	"GUI Modifiers": ["UIAspectRatioConstraint", "UICorner", "UIDragDetector", "UIGradient", "UIGridLayout", "UIListLayout", "UIPadding", "UIPageLayout", "UIScale", "UISizeConstraint", "UIStroke", "UITableLayout", "UITextSizeConstraint"],
	"Physics": ["Attachment", "BodyAngularVelocity", "BodyForce", "BodyThrust", "BodyVelocity", "HingeConstraint", "Motor6D", "NoCollisionConstraint", "WeldConstraint"],
	"Scripting": ["BindableEvent", "BindableFunction", "LocalScript", "ModuleScript", "RemoteEvent", "RemoteFunction", "Script"],
	"Values": ["BoolValue", "BrickColorValue", "CFrameValue", "Color3Value", "IntValue", "NumberValue", "ObjectValue", "StringValue", "Vector3Value"]
}

# Default suggestions and Explorer's untyped Add Script use the same
# placement. Explicit Insert Object searches and ribbon choices are untouched.
# https://create.roblox.com/docs/scripting/locations
const SCRIPT_TARGETS := {
	"ReplicatedFirst": ["LocalScript", "ModuleScript", "Folder"],
	"StarterPlayerScripts": ["LocalScript", "ModuleScript", "Folder"],
	"StarterCharacterScripts": ["LocalScript", "ModuleScript", "Folder"],
	"ServerScriptService": ["Script", "ModuleScript", "Folder"],
	"ServerStorage": ["ModuleScript", "Folder"],
	"ReplicatedStorage": ["ModuleScript", "RemoteEvent", "RemoteFunction", "Folder"],
}

static func preferred_script(parent_class: String) -> String:
	return SCRIPT_TARGETS[parent_class][0] if SCRIPT_TARGETS.has(parent_class) else ""

var host: Control
var target: Node
var required := false
var previous_ids: Array[int] = []
var restore_previous := false
var closing := false
var list := ItemList.new()
var search := LineEdit.new()
var filter := OptionButton.new()

static func open(studio: Control, parent_node: Node, anchor: Vector2 = Vector2.INF, previous: Variant = null) -> void:
	if studio.data_model == null or studio._is_studio_editing_locked(): return
	var old := studio.get_node_or_null("InsertObjectDialog")
	if is_instance_valid(old) and not old.is_queued_for_deletion(): return
	var dialog := new()
	dialog.name = "InsertObjectDialog"
	dialog.host = studio
	dialog.target = parent_node
	dialog.required = parent_node != null
	if previous is Array:
		dialog.restore_previous = true
		for node in previous:
			if is_instance_valid(node): dialog.previous_ids.append(node.get_instance_id())
	studio.add_child(dialog)
	dialog._build()
	var view: Vector2 = studio.get_viewport_rect().size
	# Don't collapse the result list if a window is being resized or reports a
	# transient tiny viewport. At minimum leave space for six usable rows.
	var popup_size := Vector2(252, 466).min(view * 0.94).max(Vector2(230, 210))
	if anchor == Vector2.INF: anchor = studio.get_viewport().get_mouse_position()
	var point := anchor - Vector2(popup_size.x - 12, 0)
	if point.y + popup_size.y > view.y and anchor.y > popup_size.y + 20: point.y -= popup_size.y + 20
	point = point.clamp(Vector2(2, 24), (view - popup_size - Vector2(2, 2)).max(Vector2(2, 24)))
	dialog.popup_on_parent(Rect2i(Vector2i(point), Vector2i(popup_size)))
	dialog.search.grab_focus()
	dialog.search.grab_focus.call_deferred()

func _build() -> void:
	title = "Insert Object"
	ok_button_text = "Insert"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	add_child(root)
	var tools := HBoxContainer.new()
	root.add_child(tools)
	search.name = "SearchObjects"
	search.placeholder_text = "Search object"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.add_theme_font_size_override("font_size", 13)
	search.add_theme_color_override("font_color", Color("#20252B"))
	search.add_theme_color_override("font_placeholder_color", Color("#737B84"))
	search.add_theme_stylebox_override("normal", host._studio_line_edit_style())
	search.add_theme_stylebox_override("focus", host._studio_panel_style(Color.WHITE, Color("#2174D3"), 1, 4))
	tools.add_child(search)
	filter.name = "ObjectCategory"
	filter.tooltip_text = "Filter by category"
	filter.fit_to_longest_item = false
	filter.custom_minimum_size.x = 64
	filter.add_item("All")
	filter.add_theme_font_size_override("font_size", 12)
	for category in GROUPS: filter.add_item(category)
	tools.add_child(filter)
	list.name = "InsertObjectList"
	list.custom_minimum_size = Vector2(208, 126)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2i(16, 16)
	list.add_theme_constant_override("v_separation", 3)
	list.add_theme_font_size_override("font_size", 12)
	list.add_theme_color_override("font_color", Color("#24292F"))
	list.add_theme_color_override("font_selected_color", Color.WHITE)
	list.add_theme_stylebox_override("panel", host._studio_panel_style(Color.WHITE, Color("#D0D6DD"), 1, 3))
	for state in ["selected", "selected_focus"]:
		list.add_theme_stylebox_override(state, host._studio_panel_style(Color("#317AF4"), Color("#317AF4"), 0, 3))
	list.add_theme_stylebox_override("hovered", host._studio_panel_style(Color("#EDF5FD"), Color("#EDF5FD"), 0, 3))
	root.add_child(list)
	host._style_white_button(get_ok_button(), Color("#1677D2"))
	host._style_white_button(get_cancel_button(), Color("#C9D0D8"))
	search.text_changed.connect(_populate)
	search.text_submitted.connect(func(_value: String): _confirm())
	search.gui_input.connect(_navigate)
	window_input.connect(_window_key)
	search.gui_input.connect(_window_key)
	list.gui_input.connect(_window_key)
	filter.item_selected.connect(func(_idx: int): _populate(search.text); search.grab_focus())
	list.item_activated.connect(_insert)
	list.item_clicked.connect(func(index: int, _at: Vector2, button: int):
		if button == MOUSE_BUTTON_LEFT: _insert(index))
	confirmed.connect(_confirm)
	canceled.connect(_cancel)
	close_requested.connect(_cancel)
	_populate("")

func _recommended() -> Array:
	if target is Control: return ["TextLabel", "TextButton", "Frame", "TextBox", "ImageLabel", "LocalScript", "ImageButton"]
	var scope := str(target.get_meta("roblox_class", "")) if is_instance_valid(target) else ""
	if SCRIPT_TARGETS.has(scope): return SCRIPT_TARGETS[scope]
	match scope:
		"Lighting": return ["Atmosphere", "BloomEffect", "ColorCorrectionEffect", "ColorGradingEffect", "Folder"]
		"TextChatService": return ["TextChannel", "TextChatCommand", "Folder"]
		"StarterGui": return ["ScreenGui", "LocalScript", "Script", "Folder"]
		"Teams": return ["Team", "Folder"]
		"StarterPack": return ["Tool", "LocalScript", "Folder"]
		"MaterialService": return ["MaterialVariant", "Folder"]
		"SoundService", "SoundGroup": return ["Sound", "SoundGroup", "Folder"]
		_: return ["Part", "Folder", "Model", "Script", "LocalScript", "ModuleScript"]

func _section(caption: String) -> void:
	var index := list.add_item(caption)
	list.set_item_selectable(index, false)
	list.set_item_custom_fg_color(index, Color("#595F68"))
	list.set_item_custom_bg_color(index, Color("#F0F2F4"))

func _row(kind: String) -> void:
	var icon := preload("res://addons/roblox_studio/studio_class_icons.gd").texture(kind)
	if icon == null and host.roblox_explorer != null: icon = host.roblox_explorer._get_runtime_icon(kind)
	var index := list.add_item(kind, icon)
	list.set_item_metadata(index, kind)

func _populate(query: String) -> void:
	list.clear()
	var term := query.strip_edges().to_lower().replace(" ", "").replace("_", "")
	var category := filter.get_item_text(filter.selected)
	var hits: Array[String] = []
	if term.is_empty() and filter.selected == 0:
		_section("Frequently Used")
		for kind in _recommended(): _row(kind)
	for group in GROUPS:
		if filter.selected != 0 and group != category: continue
		if term.is_empty(): _section(group)
		for kind in GROUPS[group]:
			if term.is_empty(): _row(kind)
			elif kind.to_lower().contains(term): hits.append(kind)
	hits.sort_custom(func(a: String, b: String):
		if (a.to_lower() == term) != (b.to_lower() == term): return a.to_lower() == term
		# Prefer a matching PascalCase segment over mid-word hits:
		# "Frame" finds CFrameValue/ScrollingFrame before Keyframe.
		var segment := term.substr(0, 1).to_upper() + term.substr(1)
		if a.contains(segment) != b.contains(segment): return a.contains(segment)
		return a < b)
	for kind in hits: _row(kind)
	var empty := list.item_count == 0
	get_ok_button().disabled = empty
	if empty: _section("No matching objects")
	else: list.select(0 if not term.is_empty() else 1)
	list.get_v_scroll_bar().value = 0

func _window_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_cancel()

func _navigate(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.keycode not in [KEY_UP, KEY_DOWN]: return
	search.accept_event()
	var selected := list.get_selected_items()
	if selected.is_empty(): return
	var step := 1 if event.keycode == KEY_DOWN else -1
	var index := selected[0] + step
	while index >= 0 and index < list.item_count:
		if list.get_item_metadata(index) is String:
			list.select(index)
			list.ensure_current_is_visible()
			return
		index += step

func _confirm() -> void:
	var selected := list.get_selected_items()
	if not selected.is_empty(): _insert(selected[0])

func _insert(index: int) -> void:
	if closing or index < 0 or index >= list.item_count or not list.get_item_metadata(index) is String: return
	if required and (not is_instance_valid(target) or target.is_queued_for_deletion() or not host.is_ancestor_of(target)):
		_cancel()
		return
	closing = true
	hide()
	host._insert_roblox_instance(target, list.get_item_metadata(index))
	if host.roblox_explorer != null and not host.explorer_filter_text.is_empty():
		# Don't leave a newly inserted selection invisible behind a search.
		var selected: Node = host._get_selected_editor_node()
		if is_instance_valid(selected) and selected != target and host.roblox_explorer.find_item_for_node(host.explorer_tree, selected) == null:
			host.explorer_search_edit.text = ""
			host._on_explorer_search_changed("")
	queue_free()

func _cancel() -> void:
	if closing: return
	closing = true
	if restore_previous and not host._is_studio_editing_locked(false):
		var nodes: Array[Node] = []
		for id in previous_ids:
			var node := instance_from_id(id) as Node
			if is_instance_valid(node) and host.is_ancestor_of(node): nodes.append(node)
		host._set_editor_selection(nodes)
	hide()
	queue_free()
