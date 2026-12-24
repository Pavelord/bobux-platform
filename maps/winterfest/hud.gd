extends CanvasLayer

const Layout := preload("res://maps/winterfest/layout.gd")
const Audio := preload("res://maps/winterfest/audio.gd")
const INK := Color("101d35")
const ICE := Color("d6e9ff")
const MUTED := Color("a7c1dc")
const GOLD := Color("ffd083")
const GREEN := Color("86e1ce")
const CRANBERRY := Color("a24356")
const ROUND_COLORS := {"obby": Color("b2d9ff"), "delivery": Color("ffd195"), "snowball": GREEN}
const NAMES := {"obby": "Frost Obby", "delivery": "Christmas Delivery", "snowball": "Snowball Challenge"}

var channel: Node
var village: Node3D
var preview := false
var last_state: Dictionary = {}
var _ui: Control
var _count: Label
var _bar: ProgressBar
var _mode_title: Label
var _mode_detail: Label
var _activity: PanelContainer
var _action: Button
var _cancel: Button
var _crosshair: Label
var _notice: PanelContainer
var _notice_text: Label
var _notice_tween: Tween
var _progress_tween: Tween
var _listener: AudioListener3D
var _music: AudioStreamPlayer
var _music_output := &"Master"
var _shots_in_flight: Dictionary = {}
var _target_visible: Dictionary = {}
var _mode := ""
var _count_before := -1
var _is_touch := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process_unhandled_input(false)
		set_process(false)
		return
	layer = 1
	_is_touch = bool(MobileRuntime.call("is_mobile_beta"))
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var hunt := _panel(_ui, Vector2(16, 65), Vector2(302, 96), GOLD)
	var content := _content(hunt)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 6)
	header.add_child(_flake(17))
	header.add_child(_label("CHRISTMAS GIFT HUNT", 14, ICE))
	_count = _label("0 / 15", 23, GOLD)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_count)
	content.add_child(header)
	_bar = ProgressBar.new()
	_bar.max_value = 15
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 5
	_bar.add_theme_stylebox_override("background", _style(Color("38536e"), 4))
	_bar.add_theme_stylebox_override("fill", _style(GOLD, 4))
	content.add_child(_bar)
	content.add_child(_label("8  Snowman    ·    15  Christmas Gift", 13, MUTED))

	_activity = _panel(_ui, Vector2(16, 172), Vector2(302, 85))
	var details := _content(_activity)
	var round_header := HBoxContainer.new()
	round_header.add_theme_constant_override("separation", 7)
	round_header.add_child(_flake(16))
	_mode_title = _label("", 17, GOLD)
	round_header.add_child(_mode_title)
	_mode_detail = _label("", 14, ICE)
	details.add_child(round_header)
	details.add_child(_mode_detail)
	_mode_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size.x = 255
	_activity.hide()

	_action = _button("Начать")
	_ui.add_child(_action)
	_action.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_action.offset_left = -153
	_action.offset_right = 153
	_action.offset_top = -95
	_action.offset_bottom = -50
	_action.pressed.connect(_activate)
	_action.hide()

	_cancel = _button("Сбросить" if _is_touch else "R  ·  Сбросить", true)
	_ui.add_child(_cancel)
	_cancel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cancel.offset_left = -169
	_cancel.offset_right = -28
	_cancel.offset_top = -174 if _is_touch else -65
	_cancel.offset_bottom = _cancel.offset_top + 35
	_cancel.pressed.connect(func(): channel.send_input("cancel"))
	_cancel.hide()

	_crosshair = _label("+", 27, Color.WHITE)
	_ui.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -11
	_crosshair.offset_right = 11
	_crosshair.offset_top = -18
	_crosshair.offset_bottom = 18
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair.add_theme_color_override("font_outline_color", INK)
	_crosshair.add_theme_constant_override("outline_size", 5)
	_crosshair.hide()

	_notice = _panel(_ui, Vector2.ZERO, Vector2(460, 52), GOLD)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice.offset_left = -230
	_notice.offset_right = 230
	_notice.offset_top = 25
	_notice.offset_bottom = 77
	_notice_text = _label("", 18, GOLD)
	_notice_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var notice_row := HBoxContainer.new()
	notice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	notice_row.add_theme_constant_override("separation", 10)
	notice_row.add_child(_flake(17))
	notice_row.add_child(_notice_text)
	_notice.add_child(notice_row)
	_notice.hide()
	_ui.resized.connect(_layout_hud)
	_layout_hud()
	_music = Audio.play_music(self, -15.0)

func set_music_output(bus: StringName) -> void:
	_music_output = bus
	if is_instance_valid(_music):
		_music.bus = bus

func _process(_delta: float) -> void:
	var player: CharacterBody3D = channel.local_body()
	if player == null:
		return
	var pivot := player.get_node_or_null("CameraPivot") as Node3D
	if pivot == null:
		return
	var own_name := player.get_node_or_null("Visuals/NameLabel") as Label3D
	if own_name != null:
		own_name.hide()
	# For third-person play, listen from the avatar instead of orbiting with
	# the camera. The pivot keeps left and right aligned with the view.
	_listener = AudioListener3D.new()
	_listener.name = "WinterfestListener"
	pivot.add_child(_listener)
	_listener.make_current()
	_listener.tree_exited.connect(func():
		if is_inside_tree(): set_process(true)
	)
	set_process(false)

func _exit_tree() -> void:
	if is_instance_valid(_listener):
		_listener.clear_current()
		_listener.queue_free()

func _layout_hud() -> void:
	var narrow := _ui.size.x < 690
	_notice.offset_left = -170 if narrow else -230
	_notice.offset_right = -_notice.offset_left
	_notice.offset_top = 272 if narrow else 26
	_notice.offset_bottom = _notice.offset_top + 52

func present(kind: String, data: Dictionary) -> void:
	if kind == "state":
		last_state = data.duplicate(true)
	if not is_instance_valid(_ui):
		return
	match kind:
		"state": _draw_state(data)
		"notice": _toast(data.text)
		"gift":
			_toast("Gift Found!" if Layout.GIFTS.has(data.id) else "Gift Found!  ·  Испытание пройдено")
			_play_audio("chime.wav", -7)
			_lift_gift(str(data.id))
			var body: CharacterBody3D = channel.local_body()
			if body != null:
				var origin := Layout.gift_center(str(data.id)) if Layout.GIFTS.has(data.id) else village.to_local(body.global_position) + Vector3.UP * 2.0
				_burst(origin, 34)
		"delivery":
			_play_audio("tick.wav", -15)
		"throw": _throw_effect(data)

func _draw_state(data: Dictionary) -> void:
	var count := int(data.count)
	_count.text = "%d / 15" % count if data.get("loaded", false) else "… / 15"
	if count != _count_before:
		var previous := _count_before
		_count_before = count
		if _progress_tween != null:
			_progress_tween.kill()
		_progress_tween = create_tween()
		_progress_tween.tween_property(_bar, "value", count, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		for id in village.gift_nodes:
			village.gift_nodes[id].visible = not data.gifts.get(id, false)
		if not preview and ((previous < 8 and count >= 8) or (previous < 15 and count == 15)):
			_reconcile_rewards.call_deferred(count)
	var step := int(data.step)
	var round_name: String = data.mode
	if _mode != round_name:
		_mode = round_name
		var accent: Color = ROUND_COLORS.get(_mode, ICE)
		_mode_title.add_theme_color_override("font_color", accent)
		_activity.add_theme_stylebox_override("panel", _panel_style(accent))
		Audio.retire_music(_music)
		_music = Audio.play_music(self, -15.0, _mode, 0.64)
		if is_instance_valid(_music):
			_music.bus = _music_output
	_activity.visible = not _mode.is_empty()
	_cancel.visible = _activity.visible
	_crosshair.visible = _mode == "snowball" and (_is_touch or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	_mode_title.text = NAMES.get(_mode, "")
	_restore_targets(data.hits)
	village.highlight_door(step if _mode == "delivery" else -1)
	match _mode:
		"delivery": _mode_detail.text = "%d / 5  ·  %d с\n%s" % [step, data.left, Layout.HOUSES[step].name]
		"obby": _mode_detail.text = "%d / 14  ·  Прыгайте по порядку" % step
		"snowball": _mode_detail.text = "%d / 10  ·  %d с\n%s" % [step, data.left, "Прицелитесь и нажмите «Бросить»" if _is_touch else "Кликните по мишени с линии"]
	_action.visible = not str(data.prompt).is_empty() or (_is_touch and _mode == "snowball")
	var verb := "Доставить подарок" if data.prompt == "drop" else "Начать " + str(NAMES.get(data.prompt, ""))
	_action.text = "Бросить снежок" if _mode == "snowball" else (verb if _is_touch else "E  ·  " + verb)

func _reconcile_rewards(count: int) -> void:
	var result: Dictionary = await CloudAPI.fetch_winterfest_event()
	if not is_inside_tree() or not bool(result.get("ok", false)):
		return
	var payload: Variant = result.get("data")
	if not payload is Dictionary:
		return
	var earned := "christmas" if count >= 15 else "snowman"
	for item: Dictionary in payload.get("items", []):
		var id := str(item.get("id", ""))
		if not item.get("owned", false) or UserSession.inventory_items.has(id):
			continue
		UserSession.inventory_items.append(id)
		if item.get("winterfest_kind", "") == earned:
			var item_name := str(item.get("name", "Winterfest"))
			await get_tree().create_timer(2.8).timeout
			if is_inside_tree(): _toast("%s добавлен в инвентарь" % item_name)

func _unhandled_input(event: InputEvent) -> void:
	if not channel.input_enabled():
		return
	if event.is_action_pressed("interact", false):
		if is_instance_valid(_action) and _action.visible and _mode != "snowball":
			channel.send_input("use")
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R and not _mode.is_empty():
		channel.send_input("cancel")
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _mode == "snowball" and not _is_touch:
		channel.send_input("throw", event.position if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED else Vector2.INF)
		get_viewport().set_input_as_handled()

func _activate() -> void:
	channel.send_input("throw" if _mode == "snowball" else "use")

func _restore_targets(hits: Dictionary) -> void:
	for index in village.targets:
		var shown: bool = _mode != "snowball" or not hits.get("t%d" % index, false) or _shots_in_flight.has(index)
		if _target_visible.get(index) == shown:
			continue
		_target_visible[index] = shown
		var target: Node3D = village.targets[index]
		for child in target.get_children():
			if child is MeshInstance3D:
				child.visible = shown

func _throw_effect(data: Dictionary) -> void:
	var body: CharacterBody3D = channel.local_body()
	if body == null:
		return
	_play_audio("throw.wav", -13)
	var point: Array = data.impact
	var at := Vector3(point[0], point[1], point[2])
	var hit_index := int(data.target) if data.hit else 0
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	ball.mesh = mesh
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	village.add_child(ball)
	var start := village.to_local(body.global_position) + Vector3.UP * 3.55
	ball.position = start
	if hit_index > 0:
		_shots_in_flight[hit_index] = ball
	var flight := create_tween()
	flight.tween_method(func(t: float):
		ball.position = start.lerp(at, t) + Vector3.UP * 1.92 * t * (1.0 - t)
	, 0.0, 1.0, clampf(start.distance_to(at) / 44.0, 0.12, 0.31))
	flight.tween_callback(_land_snowball.bind(ball, hit_index, at))

func _land_snowball(ball: MeshInstance3D, hit_index: int, at: Vector3) -> void:
	ball.queue_free()
	if hit_index <= 0:
		return
	if _shots_in_flight.get(hit_index) == ball:
		_shots_in_flight.erase(hit_index)
		_restore_targets(last_state.get("hits", {}))
	_burst(at, 19)
	_play_audio("hit.wav", -11)

func _burst(at: Vector3, amount: int) -> void:
	var particles: GPUParticles3D = village.snowflakes(village, at, amount, 0.25, true)
	if particles == null:
		return
	particles.preprocess = 0.0
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.finished.connect(particles.queue_free)
	particles.restart()

func _lift_gift(id: String) -> void:
	var original: Node3D = village.gift_nodes.get(id)
	if original == null:
		return
	var animation := original.duplicate(0) as Node3D
	animation.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	village.add_child(animation)
	animation.global_transform = original.global_transform
	animation.show()
	var tween := create_tween().set_parallel()
	tween.tween_property(animation, "position:y", animation.position.y + 1.52, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(animation, "rotation:y", animation.rotation.y + 0.71, 0.58).set_trans(Tween.TRANS_SINE)
	tween.tween_property(animation, "scale", Vector3.ONE * 0.03, 0.38).set_delay(0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(animation.queue_free)

func _toast(message: String) -> void:
	if _notice_tween != null:
		_notice_tween.kill()
	if not _notice.visible:
		_notice.modulate.a = 0.0
	_notice_text.text = message
	_notice.show()
	_notice_tween = create_tween()
	_notice_tween.tween_property(_notice, "modulate:a", 1.0, 0.19).set_trans(Tween.TRANS_SINE)
	_notice_tween.tween_interval(2.48)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.31).set_trans(Tween.TRANS_SINE)
	_notice_tween.tween_callback(_notice.hide)

func _play_audio(file: String, volume: float, pitch := 1.0) -> void:
	var path := Layout.ASSETS + "/" + file
	if not ResourceLoader.exists(path):
		return
	var player := AudioStreamPlayer.new()
	player.stream = load(path)
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	player.volume_db = volume
	add_child(player)
	player.play()

static func _panel(parent: Control, at: Vector2, dimensions: Vector2, accent := ICE) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = at
	panel.size = dimensions
	panel.add_theme_stylebox_override("panel", _panel_style(accent))
	parent.add_child(panel)
	return panel

static func _content(panel: PanelContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 7)
	panel.add_child(box)
	return box

static func _panel_style(accent: Color) -> StyleBoxFlat:
	var frame := _style(Color(0.055, 0.106, 0.181, 0.94), 11, Color(accent, 0.54))
	frame.border_width_top = 2
	frame.shadow_color = Color(0.015, 0.042, 0.085, 0.34)
	frame.shadow_size = 4
	frame.shadow_offset = Vector2(0, 2)
	return frame

static func _flake(side: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/events/winterfest/snowflake.png")
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * side
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

static func _button(text: String, secondary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", Color("fff6de"))
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	var base := Color("284662") if secondary else CRANBERRY
	var trim := Color("9bb8cb") if secondary else Color("efd295")
	button.add_theme_stylebox_override("normal", _style(base, 9, trim))
	button.add_theme_stylebox_override("hover", _style(base.lightened(0.15), 9, trim))
	button.add_theme_stylebox_override("pressed", _style(base.darkened(0.15), 9, trim))
	return button

static func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

static func _style(color: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0 else 0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style
