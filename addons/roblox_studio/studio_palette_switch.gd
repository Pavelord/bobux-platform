extends Button
## Compact palette switch; state is tool activation, not a saved document edit.
func _ready()->void:
	toggle_mode=true
	custom_minimum_size=Vector2(40,24)
	for state in ["normal","hover","pressed","focus","disabled"]:add_theme_stylebox_override(state,StyleBoxEmpty.new())
	toggled.connect(func(_enabled:bool):queue_redraw())
func _draw()->void:
	var track:=StyleBoxFlat.new()
	track.bg_color=Color("#00B7AD") if button_pressed else Color("#B8BABC")
	track.set_corner_radius_all(12)
	draw_style_box(track,Rect2(Vector2.ZERO,size))
	draw_circle(Vector2(size.x-12 if button_pressed else 12,size.y*.5),9,Color.WHITE,true,-1,true)
