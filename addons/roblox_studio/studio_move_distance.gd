extends LineEdit
## One-shot distance editor on the viewport chrome, not in the authored map.
## A correction is measured from the press and gets its own undo step. The
## original gesture can be recovered independently, including its snap.
const Selection := preload("res://addons/roblox_studio/studio_viewport_selection.gd")

var _studio: Node
var _part: MeshInstance3D
var _release: Transform3D
var _origin: Vector3
var _outward: Vector3
var _unit: float
var _revision: Dictionary
var _camera_pose: Transform3D
var _frame_size: Vector2
var _number: String


static func present(studio: Node, changes: Array[Dictionary], pixel: Vector2) -> void:
	if studio.current_editor_tool != "move" or studio.active_gizmo_mode != "move" or studio.active_gizmo_axis not in ["x", "y", "z"]:
		return
	if changes.size() != 1 or studio._is_mobile_studio_runtime() or studio._is_studio_editing_locked(false) or studio.is_restoring_history:
		return
	var part := changes[0].target.get_ref() as MeshInstance3D
	if not is_instance_valid(part) or part.get_parent() != studio.placement_parent or part.get_meta("roblox_class", "") != "Part":
		return
	if studio.editor_selection.get_nodes() != [part] or Selection.locked(part) or part.transform != changes[0].after_transform:
		return
	var chrome := studio.viewport_frame_panel.get_node_or_null("ViewportChrome") as Control
	if chrome == null or not chrome.is_visible_in_tree() or not studio.gizmo_drag_start_positions.has(part.get_instance_id()):
		return
	var viewport_size := Vector2(studio.camera.get_viewport().size)
	if viewport_size.x < 1 or viewport_size.y < 1 or chrome.size.x < 110 or chrome.size.y < 40:
		return
	if not pixel.is_finite() or not studio.gizmo_drag_axis_world.is_normalized() or studio._get_workspace_stud_scale() <= 0.0:
		return
	var field := new()
	field._studio = studio
	field._part = part
	field._release = part.global_transform
	# Copy the completed gesture, never consult mutable drag state on submit.
	field._origin = studio.gizmo_drag_start_positions[part.get_instance_id()]
	field._outward = studio.gizmo_drag_axis_world * float(studio.active_gizmo_sign)
	field._unit = studio._get_workspace_stud_scale()
	field._revision = studio.undo_history.back()
	field._camera_pose = studio.camera.global_transform
	field._frame_size = chrome.size
	chrome.add_child(field)
	field._show_value(pixel * chrome.size / viewport_size)


func _show_value(point: Vector2) -> void:
	name = "MoveDistance"
	focus_mode = Control.FOCUS_CLICK
	keep_editing_on_text_submit = true
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number = String.num((_release.origin - _origin).dot(_outward) / _unit, 6)
	text = _number + " studs"
	tooltip_text = tr("Edit movement in studs. Enter to apply, Esc to cancel.")
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.10, 0.125, 0.16, 0.94)
	panel.set_corner_radius_all(4)
	add_theme_stylebox_override("normal", panel)
	add_theme_color_override("font_color", Color.WHITE)
	add_theme_color_override("caret_color", Color.WHITE)
	add_theme_font_size_override("font_size", 14)
	size = Vector2(102, 26)
	if not _place_beside(point):
		_dismiss()
		return
	focus_entered.connect(_begin_edit)
	focus_exited.connect(_dismiss)
	gui_input.connect(_handle_key)
	text_submitted.connect(_apply)
	_studio.viewport_container_node.gui_input.connect(_viewport_event)


func _place_beside(point: Vector2) -> bool:
	# Same offset as the drag label where possible. Check the three chrome
	# controls once, not every frame; keep the release point clear, too.
	var controls := get_parent().get_children()
	var inset := Vector2(3, 3)
	for x in [16.0, -size.x - 16.0]:
		for y in [-32.0, 16.0]:
			var corner := (point + Vector2(x, y)).clamp(inset, _frame_size - size - inset)
			var area := Rect2(corner, size).grow(4.0)
			if area.has_point(point):
				continue
			var available := true
			for item in controls:
				if item != self and item is Control and item.visible and item.get_rect().intersects(area):
					available = false
					break
			if available:
				position = corner
				return true
	return false


func _begin_edit() -> void:
	text = _number
	select_all.call_deferred()


func _handle_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		accept_event()
		_dismiss()


func _viewport_event(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_dismiss() # Do not consume the next drag, wheel or camera event.


func _current() -> bool:
	if is_queued_for_deletion() or not is_visible_in_tree() or not is_instance_valid(_part) or _part.is_queued_for_deletion():
		return false
	if _studio.current_editor_tool != "move" or _studio.is_gizmo_dragging or _studio.is_box_selecting or _studio._is_studio_editing_locked(false) or _studio.is_restoring_history:
		return false
	if _studio.selected_block != _part or _studio.selected_blocks.size() != 1 or _studio.explorer_selected_node != null:
		return false
	if not _part.is_visible_in_tree() or _part.get_parent() != _studio.placement_parent or _part.global_transform != _release or Selection.locked(_part):
		return false
	if _studio.undo_history.is_empty() or not is_same(_revision, _studio.undo_history.back()):
		return false
	return is_instance_valid(_studio.camera) and _studio.camera.global_transform == _camera_pose and (get_parent() as Control).size == _frame_size


func _process(_delta: float) -> void:
	# Constant-time lifetime checks only; never walk the scene or selection.
	var owner_control := get_viewport().gui_get_focus_owner()
	if not _current() or (owner_control != null and owner_control != self and owner_control != _studio.viewport_container_node):
		_dismiss()


func _apply(raw: String) -> void:
	if not _current() or not has_focus() or _studio.editor_selection.get_nodes() != [_part]:
		_dismiss()
		return
	var value := raw.strip_edges().replace(",", ".")
	var studs := value.to_float() if value.is_valid_float() else NAN
	if not is_finite(studs) or not (_origin + _outward * (studs * _unit)).is_finite():
		add_theme_color_override("font_color", Color("#ffbdb5"))
		tooltip_text = tr("Enter a finite number of studs.")
		select_all()
		return
	var destination := _origin + _outward * (studs * _unit)
	if value == _number or destination == _release.origin:
		_dismiss()
		return
	var before := _part.transform
	_part.global_position = destination
	_dismiss()
	_studio._update_block_collision(_part)
	_studio._update_inspector()
	_studio._update_transform_gizmo()
	_studio._commit_editor_history("Move distance")
	_studio.undo_history[-1]["property_edit"] = [{
		"target": weakref(_part), "ref": _studio.data_model._ensure_node_ref(_part), "key": "Transform",
		"before_transform": before, "after_transform": _part.transform,
	}]


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_inside_tree():
		_dismiss()


func _dismiss() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	hide()
