extends RefCounted

const Layout := preload("res://maps/winterfest/layout.gd")
const Audio := preload("res://maps/winterfest/audio.gd")
const Lost := preload("res://maps/lost_star/layout.gd")

static func enabled() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var prefs := tree.root.get_node_or_null("ClientPreferences") if tree else null
	if prefs != null: return prefs.values.app_theme == "winter"
	return Layout.preview() or preload("res://scripts/ui/seasonal_theme_policy.gd").winter_active(Time.get_unix_time_from_system())

static func mount(lobby: Control, play_lost_star: Callable) -> void:
	var content := lobby.get_node_or_null("Body/HBox/MainTabs/HomeView/Content") as VBoxContainer
	var background := lobby.get_node_or_null("Background") as Panel
	var top := lobby.get_node_or_null("TopBar") as Panel
	if content == null or background == null or top == null: return
	var skin := preload("res://maps/winterfest/lobby_theme.gd").new()
	skin.name = "WinterLobbyTheme"
	lobby.add_child(skin)
	if not Layout.preview() and not Layout.active(): return
	var greeting := content.get_node_or_null("HomeGreeting")
	var index := greeting.get_index() + 1 if greeting != null else 0
	if play_lost_star.is_valid():
		var key_art := load(Lost.COVER) as Texture2D if ResourceLoader.exists(Lost.COVER) else hero()
		_add_card(content, index, "LostStarCard", "WINTERFEST 2026 · THE LOST STAR", "Bobux · 6 испытаний", key_art, play_lost_star)
		var welcome := preload("res://maps/winterfest/welcome.gd").new()
		welcome.name = "WinterfestWelcome"
		welcome.play = play_lost_star
		lobby.add_child(welcome)
		var card := content.get_node("LostStarCard")
		var gifts := Button.new()
		gifts.name = "WinterfestRewards"
		gifts.text = "Три награды"
		gifts.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.add_child(gifts)
		gifts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		gifts.offset_left = -146
		gifts.offset_right = -12
		gifts.offset_top = -45
		gifts.offset_bottom = -10
		gifts.pressed.connect(welcome.open)
		var replay := Button.new()
		replay.name = "ReplayWinterfestTrailer"
		replay.text = "▶  Трейлер"
		replay.tooltip_text = "Пересмотреть The Lost Star"
		replay.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.add_child(replay)
		replay.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		replay.offset_left = -284
		replay.offset_right = -154
		replay.offset_top = -45
		replay.offset_bottom = -10
		replay.pressed.connect(lobby.get_node("/root/UpdateTrailer").replay_winterfest.bind(lobby))

static func _add_card(content: VBoxContainer, index: int, card_name: String, title: String, detail: String, artwork: Texture2D, play: Callable) -> void:
	var card := Button.new()
	card.name = card_name
	card.custom_minimum_size.y = 110
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = title
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("15304c")
	card_style.set_corner_radius_all(8)
	card_style.set_border_width_all(1)
	card_style.border_color = Color("a98e6e")
	card.add_theme_stylebox_override("normal", card_style)
	var hover := card_style.duplicate() as StyleBoxFlat
	hover.bg_color = Color("224564")
	hover.border_color = Color("96c5dc")
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.clip_contents = true
	card.pressed.connect(play)
	content.add_child(card)
	content.move_child(card, index)

	var art := TextureRect.new()
	art.texture = artwork
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.modulate.a = 0.88
	card.add_child(art)
	art.anchor_left = 0.47
	art.anchor_right = 1.0
	art.anchor_bottom = 1.0
	var tint := TextureRect.new()
	tint.texture = gradient(Color("15304c"), Color(0.04, 0.11, 0.26, 0.16), Vector2(0.44, 0.0))
	tint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(tint)
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(copy)
	copy.position = Vector2(19, 12)
	copy.add_theme_constant_override("separation", 3)
	copy.add_child(_label(title, 24, Color("f2f8ff")))
	copy.add_child(_label(detail, 13, Color("c3dcef")))
	copy.add_child(_label("Играть   ›", 16, Color("ffd489")))

static func hero() -> Texture2D:
	var card := Layout.ASSETS + "/village-card.png"
	return load(card) if ResourceLoader.exists(card) else preload("res://assets/events/winterfest/menu_snow.png")

static func add_snow_pattern(parent: Control, opacity: float) -> TextureRect:
	var snow := TextureRect.new()
	snow.name = "WinterfestSnowBackdrop"
	snow.texture = preload("res://assets/events/winterfest/menu_snow.png")
	snow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	snow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	snow.modulate = Color(0.83, 0.93, 1.0, opacity)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(snow)
	snow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return snow

static func gradient(first: Color, last: Color, direction: Vector2) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([first, last])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_from = Vector2.ZERO
	texture.fill_to = direction
	texture.width = 192
	texture.height = 96
	return texture

static func wordmark() -> AtlasTexture:
	var texture := AtlasTexture.new()
	var source_path := Layout.ASSETS + "/wordmark.png"
	if ResourceLoader.exists(source_path):
		texture.atlas = load(source_path) as Texture2D
		texture.region = Rect2(0, 497, 2048, 923)
	else:
		# Public neutral resources do not reproduce the original event wordmark.
		var neutral_path := "res://assets/branding/bobux_logo_ui.png"
		if ResourceLoader.exists(neutral_path):
			texture.atlas = load(neutral_path) as Texture2D
		else:
			var gradient := GradientTexture2D.new()
			gradient.gradient = Gradient.new()
			gradient.gradient.colors = PackedColorArray([Color("#294060"), Color("#9fb8cb")])
			gradient.width = 192
			gradient.height = 96
			texture.atlas = gradient
		texture.region = Rect2(Vector2.ZERO, texture.atlas.get_size())
	return texture

static func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("172d44"))
	label.add_theme_constant_override("outline_size", 3)
	return label
