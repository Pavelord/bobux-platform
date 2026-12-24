extends Node2D
## Anti-aliased editor geometry and picking share the exact same SubViewport
## coordinates. In particular, transparent parts of a rotation ring don't own
## a hit volume and switching tools does not require waiting for a physics tick.

const State := preload("res://scripts/place_editor/studio/studio_state.gd")
const SEGMENTS := 64
const INK := Color(0.055, 0.075, 0.10, 0.32)

var shapes: Array[Dictionary] = []
var _layout_key: Array = []
var _center: Vector2
var _pointer := Vector2.INF
var _hover: Node3D
var _active: Node3D
var _label := ""
var _label_position := Vector2.ZERO
var _local_move := false

func update_layout(host: State, camera: Camera3D, mode: String, pivot: Vector3,
		basis: Basis, extents: Vector3, radius: float, unit: float, local_move := false) -> void:
	var key := [mode, pivot, basis, extents, radius, unit, local_move, camera.global_transform,
			camera.get_camera_projection(), camera.get_viewport().get_visible_rect().size]
	var changed := key != _layout_key
	if changed:
		_layout_key = key
		_local_move = local_move
		_center = camera.unproject_position(pivot)
		shapes.clear()
		var rear: Array[Dictionary] = []
		var front: Array[Dictionary] = []
		var arrows: Array[Dictionary] = []
		var balls: Array[Dictionary] = []
		for child in get_parent().get_children():
			if not child is Node3D:
				continue
			var handle := child as Node3D
			var tool: String = handle.get_meta("gizmo_mode")
			handle.visible = mode == "transform" or mode == tool
			if not handle.visible:
				continue
			var axis: String = handle.get_meta("gizmo_axis")
			if axis == "view":
				balls.append({"kind": "pivot", "handle": handle, "point": _center, "r": 5.0})
				continue
			var index := "xyz".find(axis)
			var direction: Vector3 = basis[index] * float(handle.get_meta("gizmo_sign"))
			if tool == "rotate":
				_ring(camera, pivot, direction, radius * unit, handle, rear, front)
			else:
				var raw_end := camera.unproject_position(pivot + direction * radius * unit) - _center
				# Hide a handle pointing straight down the lens rather than
				# letting it steal the free-drag pivot and the opposite handle.
				if raw_end.length() < radius * 0.12:
					handle.visible = false
					continue
				var along := raw_end.normalized()
				if tool == "move":
					var combined := mode == "transform"
					var length_px := clampf(raw_end.length(), radius * 0.46, radius * 1.16)
					length_px *= 0.75 if combined else 1.12
					var weight := clampf(radius / 94.0, 0.7, 1.0) * (0.72 if combined else 1.0)
					var tip := _center + along * length_px
					var neck := tip - along * minf(32.0 * weight, length_px * 0.45)
					arrows.append({"kind": "arrow", "handle": handle, "point": tip,
						"start": _center + along * (length_px * 0.30), "neck": neck,
						"r": 14.0 * weight, "width": 9.0 * weight})
				else:
					var face := pivot + direction * extents[index]
					if camera.is_position_behind(face):
						handle.visible = false
						continue
					handle.set_meta("scale_face_world", face)
					var face_dist := _center.distance_to(camera.unproject_position(face))
					# In combined mode keep the ball beyond both the cone and
					# the rotation ring, even if the selection is very small.
					var pad := radius * 1.31 + 9.0 if mode == "transform" else 32.0
					var point := _center + along * maxf(pad, face_dist + 22.0)
					balls.append({"kind": "ball", "handle": handle, "point": point,
						"r": 9.0 if mode == "transform" else 12.0})
		shapes.append_array(rear)
		shapes.append_array(front)
		shapes.append_array(arrows)
		shapes.append_array(balls)
		queue_redraw()

	var mouse := Vector2.INF
	if (not host.is_gizmo_dragging and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
			and is_instance_valid(host.viewport_container_node)
			and host.viewport_container_node.get_global_rect().has_point(host.get_viewport().get_mouse_position())):
		mouse = host._get_studio_mouse_position()
	if changed or mouse != _pointer:
		_pointer = mouse
		var hovered := hit_test(mouse) if mouse.is_finite() else null
		if _hover != hovered:
			_hover = hovered
			queue_redraw()
	var active: Node3D = null
	if host.is_gizmo_dragging:
		for shape in shapes:
			var item: Node3D = shape.handle
			if (item.get_meta("gizmo_mode") == host.active_gizmo_mode
					and item.get_meta("gizmo_axis") == host.active_gizmo_axis
					and item.get_meta("gizmo_sign") == host.active_gizmo_sign):
				active = item
				break
		if active:
			_label = host._gizmo_drag_controller.drag_label
			_label_position = host._gizmo_drag_controller.drag_pointer
			queue_redraw()
	if _active != active:
		_active = active
		queue_redraw()

func _ring(camera: Camera3D, pivot: Vector3, axis: Vector3, size: float, item: Node3D,
		rear: Array[Dictionary], front: Array[Dictionary]) -> void:
	var eye := camera.global_basis.z.normalized()
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		eye = (camera.global_position - pivot).normalized()
	var seam := axis.cross(eye)
	var head_on := seam.length_squared() < 0.0001
	if head_on:
		seam = axis.cross(camera.global_basis.y)
	seam = seam.normalized()
	var toward := seam.cross(axis).normalized()
	for side in [-1, 1]:
		var points := PackedVector2Array()
		points.resize(SEGMENTS + 1)
		for i in range(SEGMENTS + 1):
			var angle := PI * float(i) / float(SEGMENTS)
			var radial := seam * cos(angle) + toward * sin(angle) * float(side)
			points[i] = camera.unproject_position(pivot + radial * size)
		var is_front: bool = head_on or side > 0
		var arc := {"kind": "ring", "handle": item, "points": points, "front": is_front,
			"width": 7.0 if is_front else 3.0}
		if is_front:
			front.append(arc)
		else:
			rear.append(arc)

func hit_test(point: Vector2) -> Node3D:
	var best := INF
	var result: Node3D = null
	# Later shapes are on top. Rank by distance so a large hit tolerance
	# doesn't swallow a neighbouring, visibly closer axis.
	for shape in shapes:
		var distance := INF
		match shape.kind:
			"ring":
				var path: PackedVector2Array = shape.points
				for i in range(1, path.size()):
					var closest := Geometry2D.get_closest_point_to_segment(point, path[i - 1], path[i])
					distance = minf(distance, point.distance_squared_to(closest))
				distance = sqrt(distance) - float(shape.width) * 0.5
			"arrow":
				var polygon := _arrow_path(shape, false)
				if Geometry2D.is_point_in_polygon(point, polygon):
					distance = 0.0
				else:
					for i in range(polygon.size()):
						var edge := Geometry2D.get_closest_point_to_segment(point, polygon[i - 1], polygon[i])
						distance = minf(distance, point.distance_to(edge))
			_:
				distance = point.distance_to(shape.point) - float(shape.r)
		# Within painted areas the uppermost primitive wins, independent of width.
		distance = maxf(distance, 0.0)
		if distance <= 5.0 and distance <= best:
			best = distance
			result = shape.handle
	return result

func _draw() -> void:
	# Creator Hub /docs/parts#transform-parts: L indicates local axes. It is
	# not a handle: keep it out of hit testing and behind the actual arrows.
	if _local_move:
		var badge := _center + Vector2(8, -21)
		draw_rect(Rect2(badge, Vector2(13, 14)), Color(0.10, 0.125, 0.16, 0.92))
		draw_string(ThemeDB.fallback_font, badge + Vector2(3, 11), "L", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color.WHITE)
	for shape in shapes:
		var handle: Node3D = shape.handle
		var color: Color = handle.get_meta("gizmo_color")
		var hot := handle == _active or (not _active and handle == _hover)
		if hot:
			color = color.lightened(0.27)
		elif _active:
			color.a = 0.40
		match shape.kind:
			"ring":
				var width := float(shape.width) + (2.0 if hot else 0.0)
				draw_polyline(shape.points, Color(INK, 0.21 * color.a), width + 1.5, true)
				draw_polyline(shape.points, color, width, true)
			"arrow":
				_draw_arrow(shape, color, hot)
			"ball":
				var r := float(shape.r) + (1.5 if hot else 0.0)
				draw_circle(shape.point, r + 0.85, Color(INK, 0.37 * color.a), true, -1.0, true)
				draw_circle(shape.point, r, color, true, -1.0, true)
			"pivot":
				draw_circle(_center, 6.0 if hot else 5.0, Color("#455662"), true, -1.0, true)
				draw_circle(_center, 5.0 if hot else 4.0, color, true, -1.0, true)
	if _active and not _label.is_empty():
		var font := ThemeDB.fallback_font
		var size := font.get_string_size(_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14) + Vector2(16, 6)
		var pos := (_label_position + Vector2(16, -32)).min(get_viewport_rect().size - size - Vector2.ONE * 3).max(Vector2.ZERO)
		draw_rect(Rect2(pos, size), Color(0.10, 0.125, 0.16, 0.92))
		draw_string(font, pos + Vector2(8, font.get_ascent(14) + 3), _label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color.WHITE)

func _arrow_path(shape: Dictionary, hot: bool) -> PackedVector2Array:
	var normal: Vector2 = (shape.point - shape.start).normalized().orthogonal()
	var shaft := normal * (float(shape.width) * 0.5 + (1.0 if hot else 0.0))
	var flare := normal * (float(shape.r) + (1.5 if hot else 0.0))
	return PackedVector2Array([shape.start - shaft, shape.neck - shaft,
		shape.neck - flare, shape.point, shape.neck + flare, shape.neck + shaft, shape.start + shaft])

func _draw_arrow(shape: Dictionary, color: Color, hot: bool) -> void:
	var points := _arrow_path(shape, hot)
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, Color(color, color.a * 0.82), 1.0, true)
