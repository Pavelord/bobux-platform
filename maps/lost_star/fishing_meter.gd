extends Control

# Predict motion between updates. The server alone decides whether the pull succeeds.
const SCALES := ["a7ebff", "ffb377", "e4bafe", "f68481", "79f8ca"]
var phase := ""
var species := 0
var elapsed := 0.0
var cycle := 1.0
var center := 0.0
var radius := 0.0
var clock := 0.0

func update_state(data: Dictionary) -> void:
	visible = data.mode == "fish" and int(data.countdown) == 0
	if not visible: return
	phase = str(data.fishing)
	species = clampi(int(data.step), 0, 4)
	if phase == "reel":
		var line: Dictionary = data.line
		elapsed = line.elapsed
		cycle = line.cycle
		center = line.center
		radius = line.width
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	elapsed += delta
	clock += delta
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var span := w - 84
	var reel := phase == "reel"
	var bite := phase == "bite"
	var tint := Color(SCALES[species])
	var mint := Color("71ffbb")
	var blue := Color("143854")
	var gold := Color("ffce7e")
	var white := Color("e5f7ff")
	var font := ThemeDB.fallback_font
	var header := "ЗАБРОСЬ УДОЧКУ"
	match phase:
		"wait": header = "СЛЕДИ ЗА ПОПЛАВКОМ"
		"bite": header = "КЛЮЁТ!   ПОДСЕКАЙ"
		"reel": header = "ТЯНИ В ЗЕЛЁНОЙ ЗОНЕ"
	draw_rect(Rect2(0,0,w,124),Color("0a1b32f5"))
	draw_rect(Rect2(0,0,w,2),gold if bite else tint)
	draw_string(font, Vector2(0,24), header, HORIZONTAL_ALIGNMENT_CENTER,w,16,gold if bite else white)
	draw_rect(Rect2(0,37,w,63),blue)
	for j in 18:
		var x := fposmod(j*71.0+clock*5,w)
		var y := 95.0-fposmod(j*37+clock*(7+j%5),52)
		draw_arc(Vector2(x,y),1.2+j%3,0,TAU,10,Color("487698"),1,true)
	var water := PackedVector2Array()
	for i in 81:
		water.append(Vector2(i*w/80,37+1.65*sin(i*0.49+clock*2)))
	draw_polyline(water,Color("82ddea"),1.8,true)
	var pos := 0.5+0.38*sin(clock*1.54)
	var facing := signf(cos(clock*1.54))
	if reel:
		var u := fposmod(elapsed/cycle,2.0)
		pos = 1.0-absf(1.0-u)
		facing = 1 if u < 1 else -1
		var goal := Rect2(42+span*(center-radius),38,span*radius*2,62)
		draw_rect(goal,Color("1e8065"))
		draw_rect(goal,mint,2)
		draw_dashed_line(Vector2(goal.get_center().x,40),Vector2(goal.get_center().x,98),mint,1.3,4)
		draw_rect(Rect2(0,99,w*clampf(1-elapsed/6.5,0,1),2),gold)
	elif not phase.is_empty():
		var float_y := (56 if bite else 37)+sin(clock*(23 if bite else 5))*2
		var bob := Vector2(w/2,float_y)
		draw_line(Vector2(w*0.44,30),bob,white,1.4,true)
		draw_circle(bob,7,Color("ff675e"))
		draw_arc(bob,6.0,0,PI,15,white,4,true)
		if bite:
			pos = 0.5-0.058*sin(clock*11)
			draw_arc(bob,13+fposmod(clock*35,12),0,TAU,32,gold,1.6,true)
	var at := Vector2(42+span*pos,70+sin(clock*5)*3)
	draw_set_transform(at,0,Vector2(facing,1))
	var tail := sin(clock*13)*4
	draw_colored_polygon(PackedVector2Array([Vector2(-13,0),Vector2(-31,-12+tail),Vector2(-28,tail),Vector2(-31,12+tail)]),tint.darkened(0.23))
	draw_colored_polygon(PackedVector2Array([Vector2(-8,-6),Vector2(-6,-16),Vector2(7,-7)]),tint.darkened(0.18))
	draw_set_transform(at,0,Vector2(facing*1.93,1))
	draw_circle(Vector2.ZERO,10,tint,true,-1,true)
	draw_set_transform(at,0,Vector2(facing,1))
	draw_circle(Vector2(11,-2),3.7,white)
	draw_circle(Vector2(12,-2),2.1,Color("0c2543"))
	for j in 3: draw_circle(Vector2(-10+6*j,-3+j%2*4),1.8,tint.darkened(0.28))
	draw_set_transform(Vector2.ZERO)
	if reel:
		draw_line(Vector2(at.x,83),Vector2(at.x,97),white,3)
	for j in 5:
		draw_circle(Vector2(w/2+(j-2)*22,112),4,Color(SCALES[j]) if j <= species else Color("47647a"), j < species, -1 if j < species else 1.6,true)
