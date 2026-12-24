extends RefCounted

## Shared desktop Select/transform gestures for SubViewport.gui_input and the
## platform fallback. We never move anything until the click threshold is crossed.
const Selection := preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const MIN_DOWNWARD_SLOPE := 0.18

static func press(host: Node, point: Vector2, additive: bool) -> void:
	if host._is_studio_editing_locked(false) or host.is_restoring_history:
		return
	if host.current_editor_tool != "select":
		var handle: Node3D = host._get_gizmo_handle_from_ray_result(host._get_ray_intersection(host.GIZMO_RAY_MASK, point))
		if handle:
			host._begin_gizmo_drag(handle, point)
			return
	var hit: Dictionary = host._get_ray_intersection(host.SELECTION_RAY_MASK, point)
	host.viewport_grab_point = hit.get("position", Vector3.ZERO)
	host._begin_box_selection(point, host._get_block_from_ray_result(hit), additive)

static func grab_plane(camera: Camera3D, point: Vector2, grab: Vector3) -> Plane:
	# Keep height on normal building views. Near the horizon a ground plane
	# becomes ill-conditioned, so use a screen-parallel plane instead.
	var ray := camera.project_ray_normal(point)
	var normal := Vector3.UP if absf(ray.y) >= MIN_DOWNWARD_SLOPE else -camera.global_basis.z.normalized()
	return Plane(normal, grab)

static func motion(host: Node, point: Vector2) -> void:
	if host._is_studio_editing_locked(false) or host.is_restoring_history:
		cancel(host)
		return
	if host.is_box_selecting:
		host.box_select_current = point
		var start: Vector2 = host.box_select_start
		if host.current_editor_tool == "select" and not host.box_select_additive and is_instance_valid(host.box_select_pending_block) and start.distance_to(point) >= host.BOX_SELECT_MIN_DRAG:
			var target := Selection.target(host, host.box_select_pending_block)
			if target != null:
				clear_pending(host)
				if not host.editor_selection.get_nodes().has(target):
					host._set_editor_selection([target])
				host._begin_transform_drag("move", "view", 1, start, host.viewport_grab_point)
		if host.is_box_selecting:
			host._update_selection_box_visual()
			return
	if host.is_gizmo_dragging:
		# Don't teleport a part kilometres away when the pointer crosses the horizon.
		if host.current_editor_tool == "select" and host.gizmo_drag_plane.normal == Vector3.UP:
			if absf(host.camera.project_ray_normal(point).y) < MIN_DOWNWARD_SLOPE * 0.5:
				return
		host._update_gizmo_drag(point)

static func release(host: Node) -> void:
	if host.is_box_selecting:
		host._complete_box_selection()
	elif host.is_gizmo_dragging:
		host._end_gizmo_drag()

static func clear_pending(host: Node) -> void:
	host.is_box_selecting = false
	host.box_select_pending_block = null
	host.box_select_additive = false
	host._clear_selection_box_visual()

static func cancel(host: Node) -> void:
	if host.is_box_selecting:
		clear_pending(host)
	if host.is_gizmo_dragging:
		host._cancel_gizmo_drag()
