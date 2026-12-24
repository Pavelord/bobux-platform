extends Button
var swatch:=Color.WHITE
var selected:=false
func _ready()->void:
	flat=true
	for state in ["normal","hover","pressed","focus","disabled"]:add_theme_stylebox_override(state,StyleBoxEmpty.new())
	focus_mode=Control.FOCUS_NONE
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
func polygon()->PackedVector2Array:
	return PackedVector2Array([Vector2(size.x*.5,0),Vector2(size.x,size.y*.25),Vector2(size.x,size.y*.75),Vector2(size.x*.5,size.y),Vector2(0,size.y*.75),Vector2(0,size.y*.25)])
func _has_point(point:Vector2)->bool:
	return Geometry2D.is_point_in_polygon(point,polygon())
func _draw()->void:
	var points:=polygon()
	draw_colored_polygon(points,swatch)
	points.append(points[0])
	draw_polyline(points,Color("#FDD835") if selected else (Color.WHITE if is_hovered() else Color("#353535")),2 if selected or is_hovered() else 1,true)
