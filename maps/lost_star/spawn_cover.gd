extends ColorRect
## In-world GUI, independent of the Bobux connection page and progress bar.
var _flake := TextureRect.new()
var _status := Label.new()

func _ready() -> void:
	name = "LostStarSpawnCover"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	color = Color("0a203b")
	var art := TextureRect.new()
	art.texture = preload("res://assets/events/winterfest/the-lost-star.jpg")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color("bbdafa")
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var strip := ColorRect.new()
	strip.color = Color("071b34ed")
	add_child(strip)
	strip.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	strip.offset_top = -94
	_flake.texture = preload("res://assets/events/winterfest/snowflake.png")
	_flake.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flake.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flake.size = Vector2(46,46)
	_flake.position = Vector2(40,24)
	_flake.pivot_offset = _flake.size * 0.5
	strip.add_child(_flake)
	_status.text = "Загрузка материалов…"
	_status.add_theme_font_size_override("font_size", 24)
	_status.position = Vector2(110,29)
	strip.add_child(_status)
	var title := Label.new()
	title.text = "THE LOST STAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.add_theme_color_override("font_color", Color("ffda9b"))
	title.add_theme_font_size_override("font_size", 23)
	strip.add_child(title)
	title.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	title.offset_left = -380
	title.offset_right = -42
	title.offset_top = -17

func spawning() -> void:
	_status.text = "Подготовка персонажа…"

func _process(delta: float) -> void:
	_flake.rotation += 1.8 * delta
