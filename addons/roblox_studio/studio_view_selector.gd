extends Control
## Orientation widget over the viewport, never in the place. Only painted
## faces intercept mouse input so empty corners still begin a selection.
const NAMES := ["Front","Right","Top","Back","Left","Bottom"]
const RGB := [Color("#ED595E"), Color("#46AC71"), Color("#4389DE")]
const RADIUS := 17.0
const CENTER := Vector2(47,44)
var options: MenuButton
var orientation := Basis.IDENTITY
var polygons := {}
var hovered := -1
var enabled := true

func configure(menu: MenuButton) -> void:
	options = menu
	name = "ViewSelector"
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -103
	offset_right = -9
	offset_top = 43
	offset_bottom = 131
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_exited.connect(_clear)
	_update_orientation()

func _clear() -> void:
	hovered = -1
	queue_redraw()

func _process(_delta: float) -> void:
	var camera: Camera3D = options.host.camera
	var show_cube: bool = enabled and not options.host.studio_playtest_active and is_instance_valid(camera) and get_parent().size.y >= 240
	if visible != show_cube: visible = show_cube
	if show_cube and is_visible_in_tree() and not orientation.is_equal_approx(camera.global_basis.transposed()):
		_update_orientation()

func _project(p: Vector3) -> Vector2:
	var local := orientation * p
	return CENTER + Vector2(local.x,-local.y)

func _update_orientation() -> void:
	var camera: Camera3D = options.host.camera
	if not is_instance_valid(camera): return
	orientation = camera.global_basis.transposed()
	polygons.clear()
	for i in NAMES.size():
		var normal: Vector3 = -options.AXES[i]
		if (orientation * normal).z < 0.045: continue
		var up := Vector3.RIGHT if absf(normal.y) > 0.9 else Vector3.UP
		var right := normal.cross(up)
		var points := PackedVector2Array()
		for sign_ in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			points.append(_project((normal + right * sign_.x + up * sign_.y) * RADIUS))
		polygons[i] = points
	hovered = _pick(get_local_mouse_position())
	queue_redraw()

func _pick(p: Vector2) -> int:
	for i in polygons:
		if Geometry2D.is_point_in_polygon(p, polygons[i]): return i
	return -1

func _has_point(point: Vector2) -> bool:
	return _pick(point) >= 0

func _get_tooltip(at_position: Vector2) -> String:
	var face := _pick(at_position)
	return NAMES[face] + " view" if face >= 0 else ""

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	var face := _pick(event.position)
	if face != hovered:
		hovered = face
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and face >= 0:
		accept_event()
		options._invoke(400+face)

func _axis_tips() -> Dictionary:
	# Projection foreshortens a ray on diagonal views. Put its label on a
	# fixed ring outside the farthest corner, not behind one of the faces.
	var result := {}
	for i in 3:
		var axis: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
		var projected := _project(axis) - CENTER
		if projected.length_squared() < 0.1: continue
		var candidate := CENTER + projected.normalized() * 37.0
		var overlap := false
		for previous: Vector2 in result.values():
			if candidate.distance_squared_to(previous) < 14.0 * 14.0: overlap = true
		if not overlap: result[i] = candidate
	return result

func _draw() -> void:
	var font := get_theme_default_font()
	var tips := _axis_tips()
	for i in tips:
		var tip: Vector2 = tips[i]
		draw_line(CENTER,tip,RGB[i],2,true)
		draw_circle(tip,6,RGB[i],true,-1.0,true)
		draw_string(font,tip+Vector2(-6,3),["X","Y","Z"][i],HORIZONTAL_ALIGNMENT_CENTER,12,9,Color.WHITE)
	for i in polygons:
		var face: PackedVector2Array = polygons[i]
		var n: Vector3 = -options.AXES[i]
		var fill: Color = Color("#D1DFE9") if n.x != 0 else (Color("#FAFCFE") if n.y != 0 else Color("#E6EEF4"))
		if i == hovered: fill = Color("#78B7FF")
		draw_colored_polygon(face,fill)
		for edge in 4:
			draw_line(face[edge],face[(edge+1)%4],Color("#718299"),1,true)
		if (orientation * n).z > 0.8:
			var center := _project(n*RADIUS)
			var label: String = NAMES[i] if i != 5 else "Bot"
			draw_string(font,center+Vector2(-17,3),label,HORIZONTAL_ALIGNMENT_CENTER,34,9,Color("#2D3C50"))
