extends CanvasLayer

const Winter := preload("res://maps/winterfest/layout.gd")
const Lost := preload("res://maps/lost_star/layout.gd")
const FILE := "user://winterfest_welcome.cfg"
const CARD := Vector2(798, 560)
const GIFTS := [
	["snowman", "Снеговик", "8 отметок"],
	["christmas", "Рождественский подарок", "15 отметок"],
	["secret", "Тайный подарок", "За вход 1–7 января"]
]
const GOLD := Color("ffda88")
const ICE := Color("d8efff")
var play: Callable
var _cover: ColorRect
var _panel: Panel
var _seen := ConfigFile.new()
var _key: String
var _anim: Tween
var _flakes: Array[TextureRect] = []
var _closing := false

func _ready() -> void:
	layer = 196
	hide()
	set_process(false)
	_key = ("preview_" if Winter.preview() else "live_") + str(UserSession.user_id).sha256_text()
	_seen.load(FILE)
	if not Winter.preview() and CloudAPI.has_authenticated_session():
		_sync_login_gift.call_deferred()
	if not _seen.get_value("winterfest_2026", _key, false):
		_first.call_deferred()

# A remembered session can enter the lobby without posting a password.
func _sync_login_gift() -> void:
	var account := str(UserSession.user_id)
	var response: Dictionary = await CloudAPI.fetch_winterfest_event(true)
	if not is_inside_tree() or str(UserSession.user_id) != account or not response.get("ok",false): return
	var data: Variant = response.get("data")
	if not data is Dictionary: return
	for item: Dictionary in data.get("items",[]):
		var id := str(item.get("id",""))
		if item.get("owned",false) and not id.is_empty() and not UserSession.inventory_items.has(id):
			UserSession.inventory_items.append(id)

func _first() -> void:
	# The startup splash can span login and lobby. Start only after it has gone.
	while get_tree().root.has_node("StartupConnectionBanner") or not get_parent().is_visible_in_tree():
		await get_tree().process_frame
	if not visible: open()

func open() -> void:
	if visible: return
	if not is_instance_valid(_cover): _build()
	_closing = false
	show()
	set_process(true)
	_layout()
	_cover.modulate.a = 0.0
	_panel.modulate.a = 0.0
	var target := _panel.position
	_panel.position.y += 34
	_anim = create_tween().set_parallel()
	_anim.tween_property(_cover,"modulate:a",1.0,0.24)
	_anim.tween_property(_panel,"modulate:a",1.0,0.28)
	_anim.tween_property(_panel,"position",target,0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in GIFTS.size():
		var tile := _panel.get_node("Reward%d" % i) as Control
		tile.scale = Vector2.ONE*0.84
		tile.modulate.a = 0
		_anim.tween_property(tile,"modulate:a",1.0,0.24).set_delay(0.14+i*0.08)
		_anim.tween_property(tile,"scale",Vector2.ONE,0.42).set_delay(0.14+i*0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_panel.get_node("PlayLostStar").grab_focus()
	if not _seen.get_value("winterfest_2026",_key,false):
		_seen.set_value("winterfest_2026",_key,true)
		if _seen.save(FILE) != OK: push_warning("Could not remember Winterfest welcome")

func _close(launch := false) -> void:
	if _closing: return
	_closing = true
	_anim.kill()
	_anim = create_tween()
	_anim.tween_property(_cover,"modulate:a",0.0,0.16)
	_anim.tween_callback(func():
		hide()
		set_process(false)
		if launch and play.is_valid(): play.call()
	)

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _layout() -> void:
	var k := minf(1.0,minf((_cover.size.x-24)/CARD.x,(_cover.size.y-24)/CARD.y))
	_panel.scale = Vector2.ONE*maxf(0.1,k)
	_panel.position = ((_cover.size - CARD*_panel.scale)*0.5).round()

func _process(delta: float) -> void:
	for i in _flakes.size():
		var flake := _flakes[i]
		flake.position.y = fposmod(flake.position.y+12+delta*(11+i%5*6),208)-12
		flake.position.x += sin(flake.position.y*0.04+i)*delta*6.0
		flake.rotation += delta*0.18

func _style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style

func _image(parent: Control, path: String, at: Vector2, bounds: Vector2) -> TextureRect:
	var tex := TextureRect.new()
	tex.texture = load(path)
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.position = at
	tex.size = bounds
	parent.add_child(tex)
	return tex

func _text(parent: Control, title: String, at: Vector2, width: float, font_size: int, color: Color, centered := false) -> void:
	var l := Label.new()
	l.text = title
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	l.position = at
	l.size.x = width
	parent.add_child(l)

func _action(id: String, title: String, at: Vector2, bounds: Vector2, primary: bool) -> Button:
	var b := Button.new()
	b.name = id
	b.text = title
	b.position = at
	b.size = bounds
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var bg := Color("ffcf79") if primary else Color("143357")
	for state in ["normal","hover","pressed","focus"]:
		var color := bg if state == "normal" else bg.lightened(0.14)
		b.add_theme_stylebox_override(state,_style(Color.TRANSPARENT if state=="focus" else color, Color("fff1c7") if primary else Color("5788a6"),12))
		b.add_theme_color_override("font_"+state+"_color",Color("10223c") if primary else ICE)
	b.add_theme_color_override("font_color",Color("10223c") if primary else ICE)
	b.add_theme_font_size_override("font_size",19 if primary else 16)
	_panel.add_child(b)
	return b

func _build() -> void:
	_cover = ColorRect.new()
	_cover.color = Color("020d20cf")
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Panel.new()
	_panel.size = CARD
	_cover.add_child(_panel)
	_cover.resized.connect(_layout)
	var back := _style(Color("0b1d37"),Color("7aafc9"),22)
	back.shadow_size = 24
	back.shadow_color = Color("00091880")
	_panel.add_theme_stylebox_override("panel",back)
	var sky := Control.new()
	sky.size = Vector2(778,192)
	sky.position = Vector2(10,10)
	sky.clip_contents = true
	_panel.add_child(sky)
	var art := _image(sky,Lost.COVER,Vector2(254,0),Vector2(524,260))
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var shade := TextureRect.new()
	var blend := GradientTexture2D.new()
	blend.gradient = Gradient.new()
	blend.gradient.colors = PackedColorArray([Color("0b1d37"),Color("0b1d37eb"),Color("0b1d3700")])
	blend.gradient.offsets = PackedFloat32Array([0.0,0.42,0.78])
	blend.width = 512
	blend.height = 2
	shade.texture = blend
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bottom := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("0b1d3700"),Color("0b1d37")])
	fade.fill_to = Vector2.DOWN
	bottom.texture = fade
	bottom.position = Vector2(0,129)
	bottom.size = Vector2(778,63)
	bottom.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.add_child(bottom)
	for i in 52:
		var flake := _image(sky,Winter.ASSETS+"/snowflake.png",Vector2(284+i*71%502,i*59%194),Vector2.ONE*(5+i%9))
		flake.modulate.a = 0.23+0.10*(i%5)
		_flakes.append(flake)
	_text(_panel,"WINTERFEST   /   THE LOST STAR",Vector2(34,24),496,15,GOLD)
	_text(_panel,"Встречай Новый год
в Бобуксе!",Vector2(32,50),496,36,Color.WHITE)
	_text(_panel,"Зайди на карту и собирай отметки за тайники,\nзагадки и испытания.",Vector2(34,149),620,16,ICE)
	for i in GIFTS.size():
		var tile := Panel.new()
		tile.name = "Reward%d"%i
		tile.position = Vector2(30+i*250,206)
		tile.size = Vector2(238,186)
		tile.pivot_offset = tile.size*0.5
		tile.add_theme_stylebox_override("panel",_style([Color("143955"),Color("362844"),Color("14374a")][i],Color("3a688c"),14))
		_panel.add_child(tile)
		var badge := CatalogBuilder.limited_badge(false,true,true)
		tile.add_child(badge)
		badge.position = Vector2(10,9)
		if GIFTS[i][0] == "secret":
			var snow := _image(tile,Winter.ASSETS+"/snowflake.png",Vector2(65,23),Vector2(108,108))
			snow.modulate = Color("86ddff36")
			_text(tile,"?",Vector2(0,23),238,74,GOLD,true)
			_text(tile,"✦",Vector2(51,69),24,16,ICE,true)
			_text(tile,"✦",Vector2(159,40),24,21,GOLD,true)
		else:
			_image(tile,Winter.ASSETS+"/reward-"+GIFTS[i][0]+".png",Vector2(60,22),Vector2(118,118))
		_text(tile,GIFTS[i][1],Vector2(0,129),238,15,Color.WHITE,true)
		_text(tile,GIFTS[i][2],Vector2(0,154),238,15,GOLD,true)
	_text(_panel,"Заходи в Бобукс в любой день с 1 по 7 января. Сюрприз появится в инвентаре!",Vector2(0,406),798,16,ICE,true)
	_text(_panel,"Предпросмотр • выдача доступна только на игровом сервере" if Winter.preview() else "Все три награды начисляются автоматически. Для сюрприза отметки не нужны.",Vector2(0,434),798,14,Color("9ac4df"),true)
	_action("Later","Позже",Vector2(154,482),Vector2(136,52),false).pressed.connect(_close)
	_action("PlayLostStar","Играть в The Lost Star   ›",Vector2(306,482),Vector2(338,52),true).pressed.connect(_close.bind(true))
