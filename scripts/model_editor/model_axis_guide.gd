extends Control
## A screen-space handle above the model's SubViewport. The same geometry
## drives drawing and picking, and never enters exported meshes or thumbnails.
const OUTLINE := Color("#152036")
const PICK_RADIUS := 10.0
const SAMPLES := 56

var pivot := Vector2.ZERO
var direction := Vector2.RIGHT
var units_per_pixel := 0.0
var radius := 72.0
var ring := PackedVector2Array()
var _u := Vector2.RIGHT
var _v := Vector2.DOWN
var _ink := Color.WHITE
var _scale_tool := false
var _rotate_tool := false
var _last_frame: Array = []

func _ready() -> void:
	name = "ModelAxisGuide"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	hide()

func project(camera: Camera3D, origin: Vector3, normal: Vector3, ink: Color, rotate_tool: bool, scale_tool: bool) -> void:
	if not is_inside_tree() or size.x < 2 or size.y < 2 or camera.is_position_behind(origin):
		hide()
		return
	var screen := camera.get_viewport().get_visible_rect().size
	if screen.x < 2 or screen.y < 2:
		hide()
		return
	var frame := [camera.global_transform, camera.fov, origin, normal, ink, rotate_tool, scale_tool, size, screen]
	if visible and _last_frame == frame:
		return
	_last_frame = frame
	_ink = ink
	_rotate_tool = rotate_tool
	_scale_tool = scale_tool
	pivot = camera.unproject_position(origin) * size / screen
	radius = clampf(minf(size.x, size.y) * 0.19, 38.0, 94.0)
	var depth := maxf(camera.near, -camera.to_local(origin).z)
	var world_px := 2.0 * tan(deg_to_rad(camera.fov) * 0.5) * depth / size.y
	var basis := camera.global_basis
	var projected := Vector2(normal.dot(basis.x), -normal.dot(basis.y))
	# When looking directly down the axis, drag up/down instead of dividing
	# by a near-zero projection and making the selected part jump.
	direction = projected.normalized() if projected.length() > 0.15 else Vector2.UP
	units_per_pixel = world_px / projected.length() if projected.length() > 0.15 else world_px
	ring.clear()
	if _rotate_tool:
		var u := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
		var v := normal.cross(u)
		_u = Vector2(u.dot(basis.x), -u.dot(basis.y))
		_v = Vector2(v.dot(basis.x), -v.dot(basis.y))
		for i in SAMPLES + 1:
			var a := TAU * float(i) / float(SAMPLES)
			ring.append(pivot + radius * (_u * cos(a) + _v * sin(a)))
	show()
	queue_redraw()

func handle_at(point: Vector2) -> int:
	if not is_visible_in_tree() or not Rect2(Vector2.ZERO, size).has_point(point):
		return 0
	if _rotate_tool:
		for i in range(1, ring.size()):
			var nearest := Geometry2D.get_closest_point_to_segment(point, ring[i - 1], ring[i])
			if point.distance_to(nearest) <= PICK_RADIUS: return 1
		return 0
	var offset := point - pivot
	var along := direction.dot(offset)
	if absf(along) < 15 or absf(along) > radius + PICK_RADIUS:
		return 0
	if absf(offset.cross(direction)) > PICK_RADIUS: return 0
	return 1 if along > 0 else -1

func ring_angle(point: Vector2) -> float:
	var det := _u.cross(_v)
	if absf(det) < 0.1: return NAN
	var offset := point - pivot
	return atan2(_u.cross(offset) / det, offset.cross(_v) / det)

func _draw() -> void:
	if _rotate_tool:
		if ring.size() < 2: return
		draw_polyline(ring, OUTLINE, 5.0, true)
		draw_polyline(ring, _ink, 2.5, true)
		draw_circle(ring[0], 5.0, _ink)
	else:
		var edge := direction * radius
		draw_line(pivot - edge, pivot + edge, OUTLINE, 5.0, true)
		draw_line(pivot - edge, pivot + edge, _ink, 2.5, true)
		for sign_value in [-1, 1]:
			var tip := pivot + edge * float(sign_value)
			if _scale_tool:
				draw_rect(Rect2(tip - Vector2(7, 7), Vector2(14, 14)), OUTLINE)
				draw_rect(Rect2(tip - Vector2(5, 5), Vector2(10, 10)), _ink)
			else:
				var base := tip - direction * float(sign_value) * 13.0
				var side := direction.orthogonal() * 6.0
				draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), _ink)
	draw_circle(pivot, 5.0, OUTLINE)
	draw_circle(pivot, 3.0, _ink)
