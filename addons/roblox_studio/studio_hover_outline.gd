extends Node3D
## Passive Select feedback in the editor's world, never the map. Only a
## pointer event can schedule a pick. No physics bodies or input capture.
const Pick := preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const MAX_BRANCH_NODES := 256
const MAX_BOXES := 64

var _studio: Node
var _lines: ImmediateMesh
var _material: StandardMaterial3D
var _queued := false
var _pixel := Vector2.INF
var _part: MeshInstance3D
var _part_pose: Transform3D
var _camera_pose: Transform3D
var _revision: Dictionary


func configure(studio: Node, lines: ImmediateMesh) -> void:
	_studio = studio
	_lines = lines
	_material = studio.selection_highlight_material.duplicate() as StandardMaterial3D
	_material.albedo_color = Color(0.38, 0.79, 1.0, 0.82)
	_material.render_priority = 0 # Draw the committed selection above the preview.
	name = "ViewportHoverOutline"
	hide()
	studio.selection_highlight_root.get_parent().add_child(self)
	var panel: SubViewportContainer = studio.viewport_container_node
	panel.gui_input.connect(_pointer)
	panel.mouse_exited.connect(clear_preview)
	panel.focus_exited.connect(clear_preview)
	panel.visibility_changed.connect(clear_preview)
	panel.resized.connect(clear_preview)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_inside_tree():
		clear_preview()


func clear_preview() -> void:
	if not visible and not _pixel.is_finite():
		return
	_pixel = Vector2.INF
	_part = null
	_revision = {}
	hide()


func _available() -> bool:
	if is_instance_valid(_studio.studio_layout_state) and not _studio.studio_layout_state.show_hover_over:
		return false
	if _studio.current_editor_tool != "select" or _studio.current_shape != "Select" or not _studio._ribbon_controller.part_key.is_empty():
		return false
	if _studio.is_dragging or _studio.is_orbit_dragging or _studio.is_gizmo_dragging or _studio.is_box_selecting:
		return false
	if _studio._is_studio_editing_locked(false) or _studio.is_restoring_history or _studio._is_mobile_studio_runtime():
		return false
	return is_instance_valid(_studio.camera) and _studio.viewport_container_node.is_visible_in_tree()


func _usable(item: MeshInstance3D) -> bool:
	return is_instance_valid(item) and not item.is_queued_for_deletion() and item.is_visible_in_tree() and item.mesh != null and not Pick.locked(item)


func validate_context() -> void:
	# Constant-time invalidation of an existing preview, no idle ray or walk.
	if not _available() or not _usable(_part) or _part.global_transform != _part_pose or _studio.camera.global_transform != _camera_pose:
		clear_preview()
	elif not _studio.undo_history.is_empty() and not is_same(_revision, _studio.undo_history.back()):
		clear_preview()


func _pointer(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or event.button_mask != 0 or not _available():
		clear_preview()
		return
	var point: Vector2 = _studio._navigation_controller._viewport_container_to_subviewport_position(event.position)
	if _pixel.is_finite() and _pixel.floor() == point.floor():
		return
	_pixel = point
	if not _queued:
		_queued = true
		_pick.call_deferred()


func _pick() -> void:
	_queued = false
	if not _pixel.is_finite() or not _available():
		clear_preview()
		return
	var hit: Dictionary = _studio._get_ray_intersection(_studio.SELECTION_RAY_MASK, _pixel)
	var part := _studio._get_block_from_ray_result(hit) as MeshInstance3D
	if not _usable(part) or not _studio.placement_parent.is_ancestor_of(part):
		clear_preview()
		return
	if visible and part == _part:
		return
	var target := Pick.target(_studio, part)
	var selected: Array = _studio.editor_selection.get_nodes()
	if target == null or selected.has(target) or selected.has(part):
		clear_preview()
		return
	_part = part
	_part_pose = part.global_transform
	_camera_pose = _studio.camera.global_transform
	_revision = _studio.undo_history.back() if not _studio.undo_history.is_empty() else {}
	var parts := _preview_parts(target, part)
	for i in parts.size():
		_show_box(i, parts[i])
	for i in range(parts.size(), get_child_count()):
		(get_child(i) as MeshInstance3D).hide()
	show()


func _preview_parts(target: Node3D, hit: MeshInstance3D) -> Array[MeshInstance3D]:
	# Never ask for all map geometry. If the branch exceeds the budget,
	# preview the actual hit alone rather than an arbitrary partial model.
	var parts: Array[MeshInstance3D] = [hit]
	if target == hit:
		return parts
	var pending: Array[Node] = [target]
	var remaining := MAX_BRANCH_NODES - 1
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		if item != hit and item is MeshInstance3D and item.is_in_group("studio_parts") and _usable(item):
			parts.append(item)
		remaining -= item.get_child_count()
		if remaining < 0 or parts.size() > MAX_BOXES:
			parts.resize(1)
			return parts
		for i in item.get_child_count():
			pending.append(item.get_child(i))
	return parts


func _show_box(index: int, part: MeshInstance3D) -> void:
	var box: MeshInstance3D
	if index == get_child_count():
		box = MeshInstance3D.new()
		box.mesh = _lines
		box.material_override = _material
		box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(box)
	else:
		box = get_child(index) as MeshInstance3D
	var bounds := part.mesh.get_aabb()
	box.global_transform = Transform3D(part.global_basis.scaled_local(bounds.size.max(Vector3.ONE * 0.0001)), part.to_global(bounds.get_center()))
	box.show()
