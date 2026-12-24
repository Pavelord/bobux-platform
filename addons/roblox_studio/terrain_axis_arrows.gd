@tool
extends Node2D
## An editor-only overlay in the camera's own viewport. Only existing
## terrain transforms instantiate this. No collision or saved nodes.
const INK := Color("#303C50")
const COLORS := [Color("#D7382E"), Color("#2EAA48"), Color("#236BDE")]
const LENGTH := 33.0
const HIT_PAD := 4.0
var shapes: Array[Dictionary] = []
var _active := -1


func _ready() -> void:
	set_meta("bobux_editor_only",true)
	add_to_group("bobux_editor_only")


func project(camera: Camera3D, pivot: Vector3, axes: Basis, unit: float,
		grips: Array, rings: Array, selected: int) -> void:
	shapes.clear()
	_active = selected
	queue_redraw()
	if camera.is_position_behind(pivot) or rings.size()!=3: return
	var viewport := camera.get_viewport().get_visible_rect().grow(-10.0)
	var center := camera.unproject_position(pivot)
	if not viewport.has_point(center): return
	# Place the arrows beyond the visible ring silhouette. In perspective
	# a near arc can project beyond the nominal radius at the box center.
	var radius := 52.0
	for hoop in rings:
		if not is_instance_valid(hoop): return
		for sample in 24:
			var angle := TAU*sample/24.0
			var position_3d: Vector3 = hoop.to_global(Vector3(cos(angle),sin(angle),0.0))
			if camera.is_position_behind(position_3d): return
			radius = maxf(radius,center.distance_to(camera.unproject_position(position_3d)))
	var dots := PackedVector2Array()
	for dot in grips:
		if dot.visible: dots.append(camera.unproject_position(dot.global_position))
	for face in 6:
		var direction := axes[face>>1] * (1.0 if face%2 else -1.0)
		var near_point := pivot + direction * (unit * 14.0)
		if camera.is_position_behind(near_point): continue
		var path := camera.unproject_position(near_point)-center
		# A viewing-axis arrow offers no meaningful drag. Leave the center,
		# spheres and arcs accessible rather than stealing their gestures.
		if path.length() < 1.7: continue
		var along := path.normalized()
		var start := center + along*(radius+14.0)
		for lane in 4:
			var tip := start + along*LENGTH
			if not viewport.has_point(tip): break
			if _space(start,tip,dots):
				var polygon := _polygon(start,tip,along)
				shapes.append({"start":start,"tip":tip,"face":face,"polygon":polygon})
				break
			start += along * 22.0


func _space(a: Vector2, b: Vector2, dots: PackedVector2Array) -> bool:
	for p in dots:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < 19.0: return false
	for other in shapes:
		# Each segment points radially outward, so the nearest pair must
		# include an endpoint. A slanted view may project two axes together.
		for p: Vector2 in [other.start,other.tip]:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)) < 19.0: return false
		for p: Vector2 in [a,b]:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,other.start,other.tip)) < 19.0: return false
	return true


func _polygon(a: Vector2, b: Vector2, along: Vector2) -> PackedVector2Array:
	var neck := b - along*16.0
	var shaft := along.orthogonal()*2.2
	var head := along.orthogonal()*7.5
	return PackedVector2Array([a-shaft,neck-shaft,neck-head,b,neck+head,neck+shaft,a+shaft])


func hit(point: Vector2) -> int:
	if not is_visible_in_tree(): return -1
	for shape in shapes:
		var path: PackedVector2Array = shape.polygon
		if Geometry2D.is_point_in_polygon(point,path): return int(shape.face)
		for i in path.size():
			var near := Geometry2D.get_closest_point_to_segment(point,path[i-1],path[i])
			if near.distance_to(point)<=HIT_PAD: return int(shape.face)
	return -1


func _draw() -> void:
	for shape in shapes:
		var face := int(shape.face)
		var ink: Color = COLORS[face>>1] if face!=_active else Color("#FFBD39")
		var path: PackedVector2Array = shape.polygon
		draw_colored_polygon(path,ink)
		path.append(path[0])
		draw_polyline(path,Color(INK,0.68),1.1,true)
