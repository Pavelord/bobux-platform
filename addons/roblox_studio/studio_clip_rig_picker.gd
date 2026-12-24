extends PanelContainer
## Native reference: Avatar > Clip Editor can precede rig selection.
## A temporary footer follows the current 3D document; the normal selection
## handlers still own Explorer and viewport clicks, no input interception.
const Layout = preload("res://addons/roblox_studio/studio_rig_layout.gd")
const PANEL := "StudioClipRigPicker"
const GUIDE := "Select one rig in the viewport or Explorer, or add one with Avatar > Character."

var host: Control
var view: Control
var workspace: Node3D
var hint: Label
var previous := 0
var dock_toggle: CheckBox


static func compatible(model: Node3D) -> bool:
	if not is_instance_valid(model) or model.is_queued_for_deletion() or not model.has_node("Humanoid/Animator"):
		return false
	for spec in Layout.joints(model):
		var part := model.get_node_or_null(spec[2]) as MeshInstance3D
		var motor := model.get_node_or_null(Layout.motor_path(spec))
		if part == null or part.mesh == null or motor == null or motor.get_meta("roblox_class", "") != "Motor6D":
			return false
	return true


func open(studio: Control, offer_dock := false) -> void:
	host = studio
	view = studio.viewport_container_node
	workspace = studio.placement_parent
	name = PANEL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	var style: StyleBoxFlat = host._studio_panel_style(Color.WHITE, Color("#BFC3C8"), 1, 2)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	add_child(body)
	var row := HBoxContainer.new()
	body.add_child(row)
	var heading := Label.new()
	heading.text = "Animation Editor"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	if offer_dock:
		dock_toggle = CheckBox.new()
		dock_toggle.name = "DockClipTimeline"
		dock_toggle.text = "Dock timeline"
		dock_toggle.tooltip_text = "Open the timeline under the viewport after selecting your rig"
		row.add_child(dock_toggle)
	var close: Button = host._create_studio_icon_button("Close", "Close Animation Editor", Vector2(24, 24))
	close.name = "CloseClipPicker"
	close.accessibility_name = "Close Animation Editor"
	close.pressed.connect(dismiss)
	row.add_child(close)
	hint = Label.new()
	hint.text = GUIDE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Never measure wrapped paragraphs at the initial zero-width layout.
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.tooltip_text = GUIDE
	hint.add_theme_color_override("font_color", Color("#444D5B"))
	body.add_child(hint)
	host.add_child(self)
	view.tree_exiting.connect(dismiss)
	view.item_rect_changed.connect(_place)
	host.resized.connect(_place)
	view.visibility_changed.connect(_place)
	minimum_size_changed.connect(_place)
	_place()


func _place() -> void:
	if is_queued_for_deletion() or not is_inside_tree(): return
	if not is_instance_valid(view) or not view.is_visible_in_tree():
		dismiss()
		return
	var area := view.get_global_rect().intersection(host.get_global_rect()).intersection(host.get_viewport_rect())
	var minimum := get_combined_minimum_size()
	if area.size.x < maxf(184.0, minimum.x) or area.size.y < minimum.y + 80.0:
		dismiss()
		return
	if hint.tooltip_text == GUIDE:
		hint.text = _guide(area.size.x)
	size = Vector2(area.size.x, maxf(82.0, minimum.y))
	global_position = Vector2(area.position.x, area.end.y - size.y)


func _guide(width: float) -> String:
	if width >= 570: return GUIDE
	if width >= 300: return "Select a rig in the viewport or Explorer."
	return "Select a rig."


func _process(_delta: float) -> void:
	if is_queued_for_deletion(): return
	if host.is_queued_for_deletion() or host.is_restoring_history or host._is_studio_editing_locked(false) \
			or workspace != host.placement_parent or view != host.viewport_container_node \
			or not is_instance_valid(workspace) or not workspace.is_inside_tree() \
			or host.active_document_script_id != 0 or host._script_focus_mode:
		dismiss()
		return
	if host.is_box_selecting or host.is_gizmo_dragging or host.is_dragging_block or host.is_orbit_dragging \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	# StudioSelection is a weak list without a change signal. Check the cheap
	# selection first and inspect the motor chain only when the rig changes.
	var model: Node3D = host._get_selected_character_root()
	if model == null or not workspace.is_ancestor_of(model):
		if previous != 0:
			hint.tooltip_text = GUIDE
			hint.text = _guide(size.x)
		previous = 0
		return
	if model.get_instance_id() == previous: return
	previous = model.get_instance_id()
	if not compatible(model):
		hint.tooltip_text = "This rig is incomplete. Use Avatar > Adapt, then select it again."
		hint.text = hint.tooltip_text
		return
	# The editor reads the requested mode before dismissing this picker.
	host._open_clip_editor()


func dismiss() -> void:
	if is_queued_for_deletion(): return
	hide()
	queue_free()
