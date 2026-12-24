extends "res://maps/winterfest/hud.gd"

const Lost := preload("res://maps/lost_star/layout.gd")
const Sled := preload("res://maps/lost_star/sled.gd")
const FIRST_GIFT := "snowman"
const MATCHED := Color("a8e1b3")

var _effect_node: Node3D
var _effect_id := ""
var _balances: Label
var _zone: Label
var _status: PanelContainer
var _first_steps: PanelContainer
var _first_step_title: Label
var _first_step_text: Label
var _spoke_to_bob := false
var _packing_panel: PanelContainer
var _packing_progress: Label
var _packing_hint: Label
var _packing_grid: GridContainer
var _order_values: Array[Label] = []
var _chosen_values: Array[Label] = []
var _station_readouts: Array[Label3D] = []
var _notebook: PanelContainer
var _tabs: VBoxContainer
var _pages: VBoxContainer
var _journal_button: Button
var _reward_button: Button
var _reward_items := {}
var _server_score := -1
var _reward_message := ""
var _syncing := false
var _sync_again := false
var _page := ""
var _hidden_mouse := Input.MOUSE_MODE_VISIBLE
var _view_tick := 0.0
var _countdown_tick := -1
var _round_status: Label
var _sled_tick := 0.0
var _net_seat: Node3D
var _follow_seat: Node3D
var _lake_camera: Camera3D
var _before_lake: Camera3D
var _sled_camera: Camera3D
var _pre_sled_camera: Camera3D
var _sled_position := Vector3.ZERO
var _sled_yaw := 0.0
var _sled_interrupted := false
var _sled_still_time := 0.0
var _sled_anchor := Vector3.ZERO
var _rider_anchor := Vector3.ZERO
var _camera_before: Camera3D
var _camera: Camera3D
var _camera_tween: Tween
var _actor: CharacterBody3D
var _actor_was_processing := false
var _cinema_ui: Control
var _cinema_name := ""
var _pieces: Node3D
var _star_target: Vector3
var _salutes: Node3D
var _greeting: Control
var _finale_coins := 0
var _hud_visible := false
var _hidden_labels: Array[Label3D] = []
var _parcel_held: Node3D
var _waypoint := Vector3.INF
var _meter: Control
var _stride := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_input(false)
		return
	layer = 3
	_is_touch = OS.has_feature("mobile")
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status = _panel(_ui, Vector2(15, 63), Vector2(321, 115), GOLD)
	var status := _content(_status)
	_zone = _label("ВОКЗАЛ", 13, MUTED)
	status.add_child(_zone)
	_count = _label("Коллекция 0/30   ·   Звезда 0/5", 17, ICE)
	status.add_child(_count)
	_balances = _label("❄ 0 снежинок", 15, GOLD)
	status.add_child(_balances)
	_journal_button = _button("Журнал", true)
	var shortcuts := HBoxContainer.new()
	status.add_child(shortcuts)
	shortcuts.add_child(_journal_button)
	_reward_button = _button("Награды", false)
	_reward_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shortcuts.add_child(_reward_button)
	var shop := _button("Лавка ❄", true)
	shop.name = "SnowShop"
	shop.pressed.connect(_toggle_notebook.bind("shop"))
	shortcuts.add_child(shop)
	_reward_button.pressed.connect(_toggle_notebook.bind("lodge"))
	_journal_button.pressed.connect(_toggle_notebook)
	_activity = _panel(_ui, Vector2(15, 224), Vector2(326, 104), MINT_COLOR)
	var details := _content(_activity)
	_mode_title = _label("", 19, GOLD)
	_mode_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_mode_title)
	_round_status = _label("", 14, MINT_COLOR)
	details.add_child(_round_status)
	_mode_detail = _label("", 14, ICE)
	_mode_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_mode_detail)
	_activity.hide()
	_action = _button("Взаимодействие")
	_ui.add_child(_action)
	_action.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_action.offset_left = -142
	_action.offset_right = 142
	_action.offset_top = -75
	_action.offset_bottom = -26
	_action.pressed.connect(_interact)
	_action.hide()
	_cancel = _button("Сбросить  ·  R", true)
	_ui.add_child(_cancel)
	_cancel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_cancel.offset_left = -150
	_cancel.offset_right = -16
	_cancel.offset_top = -58
	_cancel.offset_bottom = -16
	_cancel.pressed.connect(_cancel_round)
	_cancel.hide()
	_notice = _panel(_ui, Vector2.ZERO, Vector2(440, 51), GOLD)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice.offset_left = -220
	_notice.offset_right = 220
	_notice.offset_top = 61 if _is_touch else 18
	_notice.offset_bottom = _notice.offset_top + 52
	_notice_text = _label("", 16, GOLD)
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_child(_notice_text)
	_notice.hide()
	_crosshair = _label("·", 48, ICE)
	_ui.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -6
	_crosshair.offset_top = -32
	_crosshair.hide()
	_meter = preload("res://maps/lost_star/fishing_meter.gd").new()
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_meter)
	_meter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_meter.offset_top = -218
	_meter.offset_bottom = -94
	_meter.hide()
	_build_focus_cards()
	get_viewport().size_changed.connect(_layout_focus_cards)
	_layout_focus_cards()
	_music = Audio.play_music(self, -16)

const MINT_COLOR := Color("82dcd1")

func _build_focus_cards() -> void:
	_first_steps = _panel(_ui, Vector2.ZERO, Vector2.ZERO, GOLD)
	var steps := _content(_first_steps)
	_first_step_title = _label("", 21, GOLD)
	_first_step_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	steps.add_child(_first_step_title)
	_first_step_text = _label("", 15, ICE)
	_first_step_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_first_step_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	steps.add_child(_first_step_text)
	_first_steps.hide()

	_packing_panel = _panel(_ui, Vector2.ZERO, Vector2.ZERO, MINT_COLOR)
	var packing := _content(_packing_panel)
	var heading := HBoxContainer.new()
	packing.add_child(heading)
	var title := _label("Gift Rush", 20, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_packing_progress = _label("", 16, MINT_COLOR)
	heading.add_child(_packing_progress)
	_packing_hint = _label("", 14, ICE)
	_packing_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	packing.add_child(_packing_hint)
	_packing_grid = GridContainer.new()
	_packing_grid.columns = 3
	_packing_grid.add_theme_constant_override("h_separation", 13)
	_packing_grid.add_theme_constant_override("v_separation", 4)
	packing.add_child(_packing_grid)
	for column in ["Деталь", "Заказ", "Выбрано"]:
		var heading_cell := _label(column, 13, MUTED)
		heading_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_packing_grid.add_child(heading_cell)
	for i in 3:
		_packing_grid.add_child(_label(Lost.SORT_NAMES[i], 15, ICE))
		var order := _label("", 15, GOLD)
		_packing_grid.add_child(order)
		_order_values.append(order)
		var chosen := _label("", 15, ICE)
		_packing_grid.add_child(chosen)
		_chosen_values.append(chosen)
	_packing_panel.hide()
	for i in Lost.SORT_PADS.size():
		var position: Vector3 = village.packing_station(i) + Vector3(0, 3.43, -1.21)
		var readout := village._plaque(village, position, "", GOLD, 0.0105, true) as Label3D
		readout.hide()
		_station_readouts.append(readout)

func _layout_focus_cards() -> void:
	var viewport_width := get_viewport().get_visible_rect().size.x
	_meter.offset_left = -minf(228, viewport_width*0.46)
	_meter.offset_right = -_meter.offset_left
	for card in [[_first_steps, 416.0], [_packing_panel, 546.0]]:
		var panel: PanelContainer = card[0]
		var half := minf(card[1], viewport_width - 26.0) * 0.5
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		panel.offset_left = -half
		panel.offset_right = half
		panel.offset_top = 112 if _is_touch else 74
		panel.offset_bottom = panel.offset_top
	var notice_half := minf(440.0, viewport_width - 26.0) * 0.5
	_notice.offset_left = -notice_half
	_notice.offset_right = notice_half
	_update_status_visibility()

func _update_status_visibility() -> void:
	_status.visible = not (is_instance_valid(_notebook) and _notebook.visible) and not _packing_panel.visible and (not _first_steps.visible or get_viewport().get_visible_rect().size.x >= 1110)

func _show_packing(data: Dictionary, order: Array, active: bool) -> void:
	_packing_panel.visible = active
	for readout in _station_readouts: readout.visible = active and order.size() == 3
	if not active: return
	_packing_grid.visible = order.size() == 3
	if order.size() != 3:
		_packing_progress.text = ""
		_packing_hint.text = Lost.MODES.sort.rules
		return
	_packing_progress.text = "%d/%d  ·  %02d:%02d" % [data.step, data.total, int(data.left) / 60, int(data.left) % 60]
	var ready := true
	for i in 3:
		var row: Dictionary = order[i]
		var matched: bool = row.matched
		ready = ready and matched
		_order_values[i].text = row.order
		_chosen_values[i].text = row.chosen + ("  ✓" if matched else "")
		_chosen_values[i].add_theme_color_override("font_color", MATCHED if matched else ICE)
		_station_readouts[i].text = _chosen_values[i].text
		_station_readouts[i].modulate = MATCHED if matched else GOLD
	_station_readouts[3].text = "Посылка готова" if ready else "Сверь заказ"
	_station_readouts[3].modulate = MATCHED if ready else MUTED
	if int(data.countdown) > 0:
		_packing_hint.text = "Старт через %d · сверь образец заказа" % int(data.countdown)
	elif ready:
		_packing_hint.text = "Всё совпало. Подойди к зелёной площадке и отправь посылку."
	else:
		_packing_hint.text = "Подойди к пульту и меняй детали, пока они не совпадут с заказом."

func _refresh_guide() -> void:
	var introducing: bool = last_state.get("loaded", false) and last_state.get("nearby", "") != "round" and int(last_state.get("count", 0)) == 0 and _mode.is_empty() and not _packing_panel.visible
	_first_steps.visible = introducing and not _waypoint.is_finite()
	var marker := _waypoint
	var marker_title := ""
	if _mode == "climb" and int(last_state.step) < Lost.OBBY.size():
		var index := int(last_state.step)
		marker = village.point("platform:%d" % index, Lost.OBBY[index])
		marker_title = str(index + 1)
	elif _mode == "post" and int(last_state.step) < 5:
		marker = village.delivery_point(int(last_state.step))
		marker_title = str(Lost.CABINS[int(last_state.step)][2])
	elif _mode == "fish":
		marker = Lost.FISH_SPOT if last_state.prompt == "" and last_state.fishing == "" else Vector3.INF
		marker_title = "Клюёт!" if last_state.fishing == "bite" else "Прорубь"
	elif _first_steps.visible:
		if _spoke_to_bob:
			_first_step_title.text = "Забери первый подарок"
			_first_step_text.text = "Подойди к коробке за Bob и нажми «Забрать подарок»." if _is_touch else "Подойди к коробке за Bob и нажми E."
			marker = village.gift_point(FIRST_GIFT, Lost.GIFTS[FIRST_GIFT][2])
			marker_title = "Подарок"
		else:
			_first_step_title.text = "Найди Bob у ёлки"
			_first_step_text.text = "Иди по аллее. Подойди к снеговику и поговори с ним." if _is_touch else "Иди по аллее к ёлке. У снеговика нажми E."
			marker = Lost.BOB_APPROACH
			marker_title = "Bob"
	village.mark_point(marker if marker.is_finite() else Vector3.ZERO, marker.is_finite(), marker_title)
	_update_status_visibility()

func present(kind: String, data: Dictionary) -> void:
	if kind == "state":
		var first: bool = not last_state.get("loaded", false)
		if is_instance_valid(_ui) and not first:
			if data.mode == "fish" and data.fishing == "bite" and last_state.fishing != "bite":
				_play_audio("splash.wav", -9, 1.23)
			if data.mode == last_state.mode and int(data.step) > int(last_state.step) and data.mode != "aim":
				var checkpoint: bool = data.mode != "climb" or int(data.step) in Lost.CHECKS
				_play_audio("checkpoint.wav" if checkpoint else "tick.wav", -13 if checkpoint else -18, 1.0 + 0.035 * (int(data.step) % 4))
		var redraw: bool = data.get("effect","") != last_state.get("effect","") or data.coins != last_state.get("coins",-1)
		last_state = data
		if redraw and is_instance_valid(_notebook) and _notebook.visible and _page == "shop":
			_fill_page("shop", false)
		if is_instance_valid(_ui): _show_state(data, first)
		return
	if not is_instance_valid(_ui): return
	match kind:
		"notice": _toast(data.text)
		"found":
			_toast("Подарок найден · %s  +%d ❄" % [data.name, data.coins])
			if visible: _open_parcel(str(data.id))
			if not str(data.id).begins_with("trial_"): _play_audio("chime.wav", -9.0)
		"bell":
			_play_audio("bell.wav", -10, [1.0, 1.2599, 1.4983][clampi(int(data.tone) - 1, 0, 2)])
		"caught": _land_fish(int(data.index))
		"sound":
			if data.id in ["error", "win", "splash", "switch"]:
				_play_audio(str(data.id) + ".wav", -10 if data.id == "win" else -14)
		"gate":
			_play_audio("start.wav", -10)
			village.show_factory_open()
		"bob":
			_spoke_to_bob = true
			_waypoint = Vector3.INF
			_refresh_guide()
			_toggle_notebook("story")
		"shot": _throw_effect(data)
		"sled_start":
			if _sled_interrupted or _mode != "sled" or is_instance_valid(_sled_camera): return
			var body: CharacterBody3D = channel.local_body()
			if not is_instance_valid(body): return
			_sled_position = data.position
			_sled_yaw = data.yaw
			if not preview:
				_net_seat = Sled.mount(village, _sled_position, _sled_yaw)
				ImportedPlaceNetwork.apply_authoritative_seat_pose(body, _net_seat)
			_follow_seat = body.get("_seated_part")
			if is_instance_valid(_follow_seat) and _follow_seat.get_meta("bobux_frozen_rush",false):
				_sled_anchor = _follow_seat.position
				_rider_anchor = body.global_position
				_sled_still_time = 0.0
				_start_sled_camera()
			else:
				_cancel_round()
		"sled_pose":
			# A delayed movement packet cannot start a new ride after Reset.
			if not is_instance_valid(_net_seat): return
			_sled_position = data.position
			_sled_yaw = data.yaw
		"sled_stop": _retire_net_seat()
		"cinema":
			if data.id != "intro":
				_finale_coins = int(data.get("coins",0))
				_start_cinema(data.id)

func _show_state(data: Dictionary, first: bool) -> void:
	var collected := int(data.count)
	if not preview and (first or (_count_before < 8 and collected >= 8) or (_count_before < 15 and collected >= 15)):
		_reconcile_rewards.call_deferred(collected)
	_count_before = collected
	_count.text = "Коллекция %d/30   ·   Звезда %d/5" % [int(data.count), int(data.shards)]
	_balances.text = ("%d ❄   ·   Демо без выдачи" if preview else "%d ❄   ·   Игра на сервере") % int(data.coins)
	var target := 8 if collected < 8 else 15
	_reward_button.text = "Награды  %d/%d" % [mini(collected,target), target]
	var mode: String = data.mode
	if mode != _mode:
		Audio.retire_music(_music)
		_music = Audio.play_music(self, -16.0, Lost.MODES[mode].track if not mode.is_empty() else "")
		_mode = mode
		_countdown_tick = -1
		if mode != "sled":
			_sled_interrupted = false
			_retire_net_seat()
	var order: Array = data.get("packing", [])
	var packing: bool = (mode == "sort" and order.size() == 3) or (mode.is_empty() and data.nearby == "round" and data.nextMode == "sort")
	_show_packing(data, order, packing)
	_activity.visible = not packing and (not mode.is_empty() or data.nearby == "round")
	_round_status.visible = not mode.is_empty()
	if not mode.is_empty():
		var delay := int(data.countdown)
		if delay != _countdown_tick:
			if delay > 0 or _countdown_tick > 0:
				_play_audio("tick.wav" if delay > 0 else "start.wav", -15 if delay > 0 else -9)
			_countdown_tick = delay
		_activity.modulate = Color("f3dcac") if delay > 0 else Color.WHITE
		_mode_title.text = Lost.MODES[mode].title
		_round_status.text = "%d / %d     ·     %02d:%02d" % [data.step, data.total, int(data.left) / 60, int(data.left) % 60]
		_mode_detail.text = ("Старт через %d" % delay) if delay > 0 else data.detail
	elif data.nearby == "round":
		_activity.modulate = Color.WHITE
		_mode_title.text = Lost.MODES[data.nextMode].title
		_mode_detail.text = Lost.MODES[data.nextMode].rules
	_action.visible = not str(data.prompt).is_empty()
	_action.text = str(data.prompt) + ("" if _is_touch else "  ·  E")
	_cancel.visible = not mode.is_empty()
	_crosshair.visible = mode == "aim"
	if first:
		var body: CharacterBody3D = channel.local_body()
		if is_instance_valid(body) and body.global_position.distance_to(village.to_global(village.point("spawn", Lost.SPAWN))) < 4.0:
			var avatar := body.get_node("Visuals") as Node3D
			var path_to_square: Vector3 = village.to_global(Lost.STAR_BOTTOM) - body.global_position
			avatar.global_rotation.y = atan2(path_to_square.x, path_to_square.z)
			avatar.reset_physics_interpolation()
	if data.gate: village.show_factory_open()
	if first and data.finale: village.show_starlight()
	for id: String in village.gift_nodes:
		var found: Dictionary = data.daily if id.begins_with("day_") else data.gifts
		village.gift_nodes[id].visible = not found.has(id) and id not in ["bells", "clock"]
	_meter.update_state(data)
	if mode == "fish" and not str(data.fishing).is_empty() and not is_instance_valid(_lake_camera):
		_before_lake = get_viewport().get_camera_3d()
		_lake_camera = Camera3D.new()
		_lake_camera.fov = 66
		village.add_child(_lake_camera)
		_lake_camera.position = Lost.FISH_SPOT + Vector3(0, 10.1, 5.85)
		_lake_camera.look_at(village.to_global(Lost.FISH_SPOT + Vector3(0,0,0.9)))
		_lake_camera.make_current()
	elif is_instance_valid(_lake_camera) and (mode != "fish" or (data.prompt == "" and data.fishing == "")):
		if is_instance_valid(_before_lake): _before_lake.make_current()
		_lake_camera.queue_free()
		_lake_camera = null
	village.show_fishing(data.fishing)
	_restore_targets(data.hits)
	_refresh_guide()
	var delivering := mode == "post" and int(data.step) < 5
	if not delivering and is_instance_valid(_parcel_held):
		_parcel_held.queue_free()
		_parcel_held = null
	elif delivering and not is_instance_valid(_parcel_held):
		var body: CharacterBody3D = channel.local_body()
		if body != null:
			_parcel_held = village._anchor(body.get_node("Visuals"), Vector3(0.83, 2.5, -0.9))
			village._parcel(_parcel_held, Vector3.ZERO, 0.82, Color("ac4858"), GOLD, 0.0, false)

func _land_fish(index: int) -> void:
	var fish: Node3D = village._anchor(village, Lost.FISH_SPOT)
	var tint := Color(preload("res://maps/lost_star/fishing_meter.gd").SCALES[clampi(index,0,4)])
	for part in [
		[Vector3.ZERO, Vector3(1.48,0.60,0.49), tint],
		[Vector3(0,-0.10,0.04),Vector3(1.33,0.47,0.48),ICE],
		[Vector3(0.42,0.07,0.2),Vector3.ONE*0.14, INK],
		[Vector3(-0.02,0.28,0),Vector3(0.46,0.26,0.14),tint.darkened(0.24)]
	]:
		village._draw(fish,"ball",Transform3D(Basis.from_scale(part[1]),part[0]),part[2],false,false)
	for side in [-1,1]:
		village._beam(fish,Vector3(-0.59,0,0),Vector3(-0.94,side*0.26,0),0.19,tint,false,false,false)
	var jump := fish.create_tween()
	jump.tween_method(func(t: float):
		fish.position = Lost.FISH_SPOT + Vector3(t*1.65,0.24+2.55*4*t*(1-t),0.5*t)
		fish.rotation.z = 0.84 - 1.5*t
		fish.rotation.x = -0.75
		fish.scale = Vector3.ONE*(1.0-0.98*smoothstep(0.66,1.0,t))
	,0.0,1.0,0.94)
	jump.tween_callback(fish.queue_free)
	_burst(Lost.FISH_SPOT+Vector3.UP*0.3,17)

func _winter_step(material: String) -> bool:
	if material not in ["Snow", "Plastic", "Ice"]: return false
	_stride = not _stride
	if not _is_paused_ui() and not is_instance_valid(_follow_seat):
		_play_audio("step.wav", -21.0, (0.94 if _stride else 1.04) * randf_range(0.97, 1.03))
	return true

func _process(delta: float) -> void:
	if _ui == null: return
	var player: CharacterBody3D = channel.local_body()
	if not is_instance_valid(player):
		if is_instance_valid(_sled_camera): _cancel_round()
		return
	_update_effect(player, delta)
	if player.get("surface_step_override") != _winter_step:
		player.set("surface_step_override", _winter_step)
	_view_tick += delta
	_sled_tick += delta
	if _mode == "sled" and not _sled_interrupted and _sled_tick > 0.075:
		_sled_tick = 0.0
		var steering := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if _is_touch:
			var mobile: Vector2 = player.call("_get_mobile_move_vector")
			steering = Vector2(mobile.x, -mobile.y)
		channel.send_steering(steering)
	if is_instance_valid(_sled_camera):
		if not _ride_moving(player, delta):
			_cancel_round()
		else:
			_update_sled_camera(delta)
	if _mode == "climb" and int(last_state.step) < Lost.OBBY.size():
		var index := int(last_state.step)
		if Lost.MOVING.has(index):
			village.mark_point(village.point("platform:%d" % index, Lost.OBBY[index]), true, str(index + 1))
	if _view_tick < 0.24: return
	_view_tick = 0.0
	var position_ := village.to_local(player.global_position)
	village.update_view(position_)
	var nearest := 0
	var distance := INF
	for i in village.DISTRICTS.size():
		var to: Vector3 = position_ - Vector3(village.DISTRICTS[i])
		var flat := Vector2(to.x, to.z).length_squared()
		if flat < distance:
			distance = flat
			nearest = i
	_zone.text = str(village.DISTRICT_NAMES[nearest]).to_upper()

func _physics_process(delta: float) -> void:
	if is_instance_valid(_net_seat):
		_net_seat.position = _net_seat.position.lerp(_sled_position, 1.0 - exp(-17.0 * delta))
		_net_seat.rotation.y = lerp_angle(_net_seat.rotation.y, _sled_yaw, 1.0 - exp(-13.0 * delta))

# Repeated pose messages do not prove that either the seat or rider is moving.
# At full brake even the slowest run covers 0.15 studs in about 50 ms.
func _ride_moving(body: CharacterBody3D, delta: float) -> bool:
	if not is_instance_valid(_follow_seat) or body.get("_seated_part") != _follow_seat:
		return false
	if _follow_seat.position.distance_to(_sled_anchor) >= 0.15 and body.global_position.distance_to(_rider_anchor) >= 0.15:
		_sled_anchor = _follow_seat.position
		_rider_anchor = body.global_position
		_sled_still_time = 0.0
	else:
		_sled_still_time += delta
	return _sled_still_time < 2.0

func _start_sled_camera() -> void:
	_pre_sled_camera = get_viewport().get_camera_3d()
	_sled_camera = Camera3D.new()
	_sled_camera.name = "SledChaseCamera"
	_sled_camera.fov = 69
	_sled_camera.far = 620
	_sled_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	village.add_child(_sled_camera)
	_update_sled_camera(0.0)
	_sled_camera.make_current()

func _update_sled_camera(delta: float) -> void:
	if not is_instance_valid(_follow_seat):
		_retire_net_seat()
		return
	var pose := _follow_seat.get_global_transform_interpolated()
	var forward := pose.basis.z.normalized()
	var target := pose.origin + Vector3.UP * 3.0
	var preferred := pose.origin - forward * 8.4 + Vector3.UP * 5.65 + forward.cross(Vector3.UP) * 1.05
	var query := PhysicsRayQueryParameters3D.create(target, preferred, 1)
	var body: CharacterBody3D = channel.local_body()
	if is_instance_valid(body): query.exclude = [body.get_rid()]
	var wall := village.get_world_3d().direct_space_state.intersect_ray(query)
	if not wall.is_empty():
		preferred = Vector3(wall.position).move_toward(target, 0.25)
	var weight := 1.0 if delta == 0.0 else 1.0 - exp(-delta * 10.0)
	_sled_camera.global_position = _sled_camera.global_position.lerp(preferred, weight)
	_sled_camera.look_at(target + forward * 7.8)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if is_instance_valid(_camera) and event.physical_keycode in [KEY_SPACE, KEY_ESCAPE]:
			_finish_cinema()
		elif event.physical_keycode == KEY_ESCAPE and is_instance_valid(_notebook) and _notebook.visible:
			_toggle_notebook()
		elif event.physical_keycode == KEY_J and not is_instance_valid(_camera):
			_toggle_notebook()
		elif _is_paused_ui() or not channel.input_enabled():
			return
		elif event.physical_keycode == KEY_E and _action.visible:
			_interact()
		elif event.physical_keycode == KEY_R and not _mode.is_empty():
			_cancel_round()
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _mode == "aim" and not _is_paused_ui():
		channel.send_input("throw", event.position if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED else Vector2.INF)
		get_viewport().set_input_as_handled()

func _interact() -> void:
	if not _is_paused_ui(): channel.send_input("throw" if _mode == "aim" else "use")

func _is_paused_ui() -> bool:
	return is_instance_valid(_camera) or (is_instance_valid(_notebook) and _notebook.visible)

func _restore_targets(hits: Dictionary) -> void:
	for index: int in village.targets:
		var shown := _mode != "aim" or not hits.has("t%d" % index) or _shots_in_flight.has(index)
		var target: Node3D = village.targets[index]
		if is_instance_valid(target):
			target.visible = shown

func release_sled() -> void:
	if _mode != "sled" and not is_instance_valid(_sled_camera): return
	_sled_interrupted = true
	_retire_net_seat()

func _cancel_round() -> void:
	if not channel.input_enabled(): return
	release_sled()
	channel.send_input("cancel")

func _retire_net_seat() -> void:
	var forward := _follow_seat.global_basis.z if is_instance_valid(_follow_seat) else Vector3.ZERO
	var body: CharacterBody3D = channel.local_body()
	if is_instance_valid(_net_seat):
		if is_instance_valid(body) and body.get("_seated_part") == _net_seat:
			ImportedPlaceNetwork.apply_authoritative_seat_pose(body, null)
		_net_seat.queue_free()
	_net_seat = null
	_follow_seat = null
	if is_instance_valid(_sled_camera):
		if forward.length_squared() > 0.5 and is_instance_valid(body):
			var pivot := body.get_node_or_null("CameraPivot") as Node3D
			if pivot != null: pivot.global_rotation = Vector3(-0.16, atan2(-forward.x, -forward.z), 0)
		if is_instance_valid(_pre_sled_camera) and _pre_sled_camera.is_inside_tree():
			_pre_sled_camera.make_current()
		elif is_instance_valid(body) and is_instance_valid(body.get("player_camera")):
			body.player_camera.make_current()
		_sled_camera.queue_free()
	_sled_camera = null
	_pre_sled_camera = null

func _open_parcel(id: String) -> void:
	var original: Node3D = village.gift_nodes.get(id)
	if original == null: return
	_lift_gift(id)
	var at := village.to_local(original.global_position)
	_burst(at + Vector3.UP * 0.8, 31)
	var lid: Node3D = village._anchor(village, at + Vector3.UP * 1.17)
	village._box(lid, Vector3.ZERO, Vector3(1.30, 0.17, 1.30), GOLD, false, 0.0, true, true, false, "Wrapping")
	var tween := create_tween().set_parallel()
	tween.tween_property(lid, "position:y", lid.position.y + 1.8, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(lid, "rotation:z", -1.15, 0.6)
	tween.tween_property(lid, "scale", Vector3.ONE * 0.01, 0.38).set_delay(0.3)
	tween.chain().tween_callback(lid.queue_free)

func _toggle_notebook(page := "collection") -> void:
	if is_instance_valid(_notebook) and _notebook.visible:
		_notebook.hide()
		_update_status_visibility()
		Input.mouse_mode = _hidden_mouse
		return
	if not is_instance_valid(_notebook): _build_notebook()
	_hidden_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_notebook.show()
	_status.hide()
	_fill_page(page)

func _build_notebook() -> void:
	_notebook = _panel(_ui, Vector2.ZERO, Vector2(690, 510), GOLD)
	_notebook.mouse_filter = Control.MOUSE_FILTER_STOP
	_notebook.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var size := get_viewport().get_visible_rect().size
	_notebook.offset_left = -minf(345, size.x * 0.46)
	_notebook.offset_right = -_notebook.offset_left
	_notebook.offset_top = -minf(253, size.y * 0.43)
	_notebook.offset_bottom = -_notebook.offset_top
	_tabs = _content(_notebook)
	var header := HFlowContainer.new()
	_tabs.add_child(header)
	for option in [["Тайники", "collection"], ["Испытания", "rounds"], ["Награды", "lodge"], ["Лавка ❄", "shop"], ["Bob", "story"]]:
		var button := _button(option[0], true)
		header.add_child(button)
		button.pressed.connect(_fill_page.bind(option[1]))
	var close := _button("Закрыть", true)
	header.add_child(close)
	close.pressed.connect(_toggle_notebook)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.add_child(scroll)
	_pages = VBoxContainer.new()
	_pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_pages)

func _fill_page(page: String, refresh := true) -> void:
	_page = page
	for node in _pages.get_children():
		_pages.remove_child(node)
		node.queue_free()
	if refresh: _pages.get_parent().scroll_vertical = 0
	if page == "shop":
		_shop_page()
	elif page == "collection":
		var found: Dictionary = last_state.get("gifts", {})
		_page_line("Коллекция города", "В городе 20 тайников, ещё 4 подарка дают загадки, 6 — испытания. Подарки с датами лежат отдельно во вкладке «Награды».")
		for table: Dictionary in [Lost.GIFTS, Lost.SECRETS]:
			for id: String in table:
				_page_line(("✓ " if found.has(id) else "○ ") + table[id][0], table[id][1])
		for id: String in Lost.MODES:
			_page_line(("✓ " if found.has("trial_" + id) else "○ ") + Lost.MODES[id].title, "Пройди испытание")
	elif page == "rounds":
		for id: String in Lost.MODES:
			_page_line(Lost.MODES[id].title, Lost.MODES[id].rules)
			var button := _button("Поставить маяк", true)
			button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_pages.add_child(button)
			button.pressed.connect(_guide_to.bind(village.point("activity:" + id, Lost.MODES[id].point)))
		var quests: Dictionary = last_state.get("questFlags", {})
		var missions := [["round", "Завершить испытание"], ["variety", "Пройти второе, другое испытание"]]
		var found: Dictionary = last_state.get("gifts", {})
		if (Lost.GIFTS.keys() + Lost.SECRETS.keys()).any(func(id): return not found.has(id)):
			missions.append(["gift", "Найти новый тайник"])
		if int(last_state.get("shards", 0)) < 5:
			missions.append(["star", "Вернуть осколок"])
		for mission: Array in missions:
			_page_line(("✓ " if quests.has(mission[0]) else "○ ") + mission[1], "+50 ❄")
	elif page == "lodge":
		_rewards_page()
		if refresh and not preview and not _syncing:
			_reconcile_rewards.call_deferred(int(last_state.count))
		_page_line("Календарь домика", "Эти коробки пополняют только запас снежинок.")
		var opened: Dictionary = last_state.get("daily", {})
		for day: int in Lost.DAILY_CURRENCY:
			var label := "Открыт" if opened.has("day_%d" % day) else ("Доступен с %d декабря" % (day + 17))
			_page_line("%d декабря" % (day + 17), "%s · %d ❄" % [label, Lost.DAILY_CURRENCY[day]])
	else:
		_page_line("Bob · The Lost Star", "Буря разбила звезду на ёлке. Первый тайник за мной. Подойди к коробке и забери её. Собери 20 подарков и осколки за пять разных испытаний. Потом вернись к пьедесталу.")

func _reconcile_rewards(count: int) -> void:
	if preview: return
	if _syncing:
		_sync_again = true
		return
	_syncing = true
	_reward_message = "Проверяем инвентарь…"
	_redraw_rewards()
	var result: Dictionary = await CloudAPI.fetch_winterfest_event()
	if not is_inside_tree(): return
	_syncing = false
	var payload: Variant = result.get("data")
	if not result.get("ok",false) or not payload is Dictionary or not payload.get("items") is Array:
		_reward_message = "Сервер не ответил. Открой «Награды» ещё раз, чтобы проверить выдачу."
	else:
		_reward_items.clear()
		_server_score = int(payload.get("count",0))
		_reward_message = "Подтверждено сервером · %d / 15" % _server_score
		if _server_score < mini(count,15):
			_reward_message += "   ·   Часть прогресса ещё не подтверждена."
		for item: Dictionary in payload.items:
			var id := str(item.get("id",""))
			if id.is_empty(): continue
			_reward_items[str(item.get("winterfest_kind",""))] = item
			if item.get("owned",false) and not UserSession.inventory_items.has(id):
				UserSession.inventory_items.append(id)
				_toast("В инвентаре · " + str(item.get("name","Winterfest")))
	_redraw_rewards()
	if _sync_again:
		_sync_again = false
		_reconcile_rewards.call_deferred(int(last_state.count))

func _redraw_rewards() -> void:
	if is_instance_valid(_notebook) and _notebook.visible and _page == "lodge":
		_fill_page("lodge",false)

func _rewards_page() -> void:
	if preview:
		_page_line("Предпросмотр  ·  без выдачи", "Здесь прогресс хранится на устройстве. Для первых двух наград пройди карту на игровом сервере. Для третьей достаточно войти в свой аккаунт Бобукса.")
	else:
		_page_line("Аксессуары аватара", _reward_message if not _reward_message.is_empty() else "Проверяем инвентарь…")
	_page_line("Что засчитывается", "Каждый новый тайник, решённая загадка и первое прохождение испытания дают по одной отметке. Снежинки и ежедневные коробки не считаются.")
	for row in [["snowman",8,"Снеговик"], ["christmas",15,"Рождественский подарок"], ["head",0,"Украшение «2027»"]]:
		var item: Dictionary = _reward_items.get(row[0],{})
		var secret: bool = row[0] == "head" and not item.get("owned",false)
		var title := "Тайный подарок" if secret else str(item.get("name",row[2]))
		var score := int(last_state.count) if preview or _server_score < 0 else _server_score
		var text := "Войди в Бобукс в любой день с 1 по 7 января. Сюрприз добавится в инвентарь автоматически, даже с нулём отметок."
		if row[1] > 0:
			text = "%d из %d  ·  На сервере добавляется в инвентарь автоматически." % [mini(score,row[1]),row[1]]
		if not preview and item.get("owned",false):
			text = "✓ В инвентаре. Надень предмет в редакторе аватара."
		elif not preview and _server_score >= 0 and item.is_empty():
			text += " Предмет отсутствует в ответе сервера."
		var card := HBoxContainer.new()
		card.add_theme_constant_override("separation",12)
		_pages.add_child(card)
		if secret:
			var question := _label("?",40,GOLD)
			question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			question.custom_minimum_size = Vector2(65,65)
			card.add_child(question)
		else:
			var thumbnail := TextureRect.new()
			var key := "2027" if row[0] == "head" else str(row[0])
			thumbnail.texture = load(Layout.ASSETS + "/reward-" + key + ".png")
			thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumbnail.custom_minimum_size = Vector2(65,65)
			card.add_child(thumbnail)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_child(info)
		var heading := HFlowContainer.new()
		info.add_child(heading)
		heading.add_child(_label(title,16,GOLD))
		heading.add_child(CatalogBuilder.limited_badge(false,true,true))
		var detail := _label(text,14,ICE)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(detail)
	_page_line("Звезда и полная коллекция", "20 отметок и 5 разных испытаний открывают финал у ёлки (+200 ❄). За 30 из 30 получишь ещё 300 ❄. Для аксессуаров финал не нужен.")

func _page_line(title: String, detail: String) -> void:
	_pages.add_child(_label(title, 16, GOLD))
	var copy := _label(detail, 14, ICE)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pages.add_child(copy)

func _guide_to(point: Vector3) -> void:
	_waypoint = point
	_refresh_guide()
	_toggle_notebook()

func _start_cinema(cue: String) -> void:
	if _is_paused_ui(): return
	_camera_before = get_viewport().get_camera_3d()
	_actor = channel.local_body()
	if is_instance_valid(_actor):
		_actor_was_processing = _actor.is_physics_processing()
		_actor.set_physics_process(false)
		# Stand on clear paving south of the plinth. The server has already moved the body.
		_actor.velocity = Vector3.ZERO
		_actor.global_position = village.to_global(Lost.STAR_BOTTOM + Vector3(0,0.065,3.47))
		var avatar := _actor.get_node("Visuals") as Node3D
		avatar.position = Vector3.ZERO
		avatar.global_rotation.y = PI
		_actor.reset_physics_interpolation()
		for label in _actor.find_children("*","Label3D",true,false):
			if label.visible:
				_hidden_labels.append(label)
				label.hide()
	_hidden_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cinema_name = cue
	_ui.hide()
	_camera = Camera3D.new()
	_camera.fov = 55
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.far = 580
	village.add_child(_camera)
	_camera.make_current()
	var native_hud := get_tree().current_scene.get_node_or_null("HUD") as CanvasLayer
	if native_hud != null:
		_hud_visible = native_hud.visible
		native_hud.hide()
	_cinema_ui = Control.new()
	_cinema_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cinema_ui)
	_cinema_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_greeting = _panel(_cinema_ui, Vector2.ZERO, Vector2.ZERO, GOLD)
	_greeting.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	var half := minf(282, get_viewport().get_visible_rect().size.x*0.46)
	_greeting.offset_left = -half
	_greeting.offset_right = half
	_greeting.offset_top = -184
	_greeting.offset_bottom = -71
	var copy := _content(_greeting)
	var line := "Пять осколков снова вместе. Спасибо за свет!"
	var tally := "%d/30 подарков   ·   5/5 осколков" % int(last_state.count)
	if _finale_coins > 0: tally += "   ·   +%d ❄" % _finale_coins
	for row in [["С Новым годом!",28,GOLD],[line,16,ICE],[tally,15,MINT_COLOR]]:
		var label := _label(row[0], row[1], row[2])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		copy.add_child(label)
	_greeting.modulate.a = 0.0
	var skip := _button("Пропустить  ·  Space", true)
	_cinema_ui.add_child(skip)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.offset_left = -215
	skip.offset_right = -22
	skip.offset_top = -68
	skip.offset_bottom = -20
	skip.pressed.connect(_finish_cinema)
	_star_target = village.point("star",Lost.STAR_TOP)
	_pieces = village._anchor(village,Vector3.ZERO)
	_salutes = village._anchor(village,Vector3.ZERO)
	# Reset only the local presentation for a replay.
	for role: String in village._objects:
		if role == "star" or role.begins_with("star_light:"): village._objects[role].hide()
		if role == "star_socket": village._objects[role].show()
	for i in 5:
		var fragment: Node3D = village._anchor(_pieces, Vector3.ZERO)
		village._star(fragment, Vector3.ZERO, 1.12)
		for j in 6:
			village._draw(fragment,"ball",Transform3D(Basis.from_scale(Vector3.ONE * (0.18-j*0.019)),Vector3.DOWN*(0.62+j*0.26)),GOLD,true,false)
	_flight(0)
	_camera_tween = create_tween()
	_camera_tween.tween_method(_flight,0.0,1.0,6.6)
	_camera_tween.tween_callback(_light_tree)
	_camera_tween.tween_method(_outro,0.0,1.0,5.6)
	_camera_tween.tween_callback(_finish_cinema)
	_play_audio("chime.wav",-10,0.8)

func _flight(t: float) -> void:
	var lift := smoothstep(0.0,0.37,t)
	var rise := smoothstep(0.26,1.0,t)
	var close := smoothstep(0.79,1.0,t)
	var focus := Lost.STAR_BOTTOM.lerp(_star_target,rise)
	focus.y += (3.4+3.8*lift)*(1.0-rise)
	# Stay over the centre aisle for the entire sweep, always south of the branches.
	_camera.position = Vector3(-5.1+9.0*sin(t*PI),4.6+4.0*lift+24.8*rise,27.8+1.9*lift-13.2*rise)
	_camera.look_at(village.to_global(focus))
	for i in 5:
		var node := _pieces.get_child(i) as Node3D
		var angle := TAU*i/5.0 + 1.8*lift+rise*TAU
		var radius := (1.72+3.4*lift)*(1-close)
		var position_ := focus + Vector3(cos(angle)*radius, sin(angle*2.0)*radius*0.48, sin(angle)*radius*0.31)
		position_.z += 5.2*sin(PI*rise)
		node.position = position_
		node.rotation.y = t*TAU*1.6+i
		node.scale = Vector3.ONE*(1.0-0.8*close)

func _light_tree() -> void:
	village.show_starlight()
	_pieces.queue_free()
	_burst(_star_target,58)
	_play_audio("win.wav",-6)
	for i in 8:
		var launch := _salutes.create_tween()
		launch.tween_interval(0.16+i*0.56)
		launch.tween_callback(_firework.bind(i))

func _firework(index: int) -> void:
	if not is_instance_valid(_salutes): return
	var side := 1.0 if index % 2 == 0 else -1.0
	var center := _star_target + Vector3(side*(10+index*1.4),[0,4,-3,2][index%4],-6)
	var color: Color = [MINT_COLOR,GOLD,Color("ff809e"),Color("b9a2ff")][index%4]
	var shell: Node3D = village._anchor(_salutes,center)
	for i in 26:
		var angle := TAU*i/26.0
		var arm: Node3D = village._anchor(shell,Vector3.ZERO)
		arm.rotation.z = angle
		var length_ := 1.0 if i%2 == 0 else 0.69
		for j in 4:
			var size := 0.049-j*0.009
			village._draw(arm,"ball",Transform3D(Basis.from_scale(Vector3.ONE*size),Vector3(0,length_-j*0.095,0)),GOLD if j==0 else color,true,false)
	shell.scale = Vector3.ONE*0.01
	var expansion := shell.create_tween().set_parallel()
	expansion.tween_property(shell,"scale",Vector3.ONE*(4.1+0.29*index),1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	expansion.tween_property(shell,"position:y",center.y-2.85,1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for arm: Node3D in shell.get_children():
		expansion.tween_property(arm,"scale:x",0.02,0.58).set_delay(0.68)
	expansion.chain().tween_callback(shell.queue_free)
	_play_audio("bell.wav",-18.0,[1.0,1.26,1.5,2.0][index%4])

func _outro(t: float) -> void:
	var pull := smoothstep(0,1,t)
	_camera.position = Vector3(-5.1,33.4,16.5).lerp(Vector3(5,22,47),pull)
	_camera.look_at(village.to_global(_star_target - Vector3.UP*10.0*pull))
	_greeting.modulate.a = smoothstep(0.18,0.31,t)

func _finish_cinema() -> void:
	if not is_instance_valid(_camera): return
	_camera_tween.kill()
	if is_instance_valid(_camera_before): _camera_before.make_current()
	_camera.queue_free()
	_camera = null
	_cinema_ui.queue_free()
	if is_instance_valid(_salutes): _salutes.queue_free()
	for label in _hidden_labels:
		if is_instance_valid(label): label.show()
	_hidden_labels.clear()
	if is_instance_valid(_actor):
		_actor.velocity = Vector3.ZERO
		_actor.reset_physics_interpolation()
		_actor.set_physics_process(_actor_was_processing)
	var native_hud := get_tree().current_scene.get_node_or_null("HUD") as CanvasLayer
	if native_hud != null: native_hud.visible = _hud_visible
	Input.mouse_mode = _hidden_mouse
	_ui.show()
	if _cinema_name == "finale":
		village.show_starlight()
		if is_instance_valid(_pieces): _pieces.queue_free()
		_toast("Звезда зажглась!  +%d ❄" % _finale_coins if _finale_coins > 0 else "Звезда над площадью снова сияет!")
	_cinema_name = ""

func _shop_page() -> void:
	var coins := int(last_state.get("coins",0))
	_page_line("Снежная лавка     ·     %d ❄" % coins,"За тайники и испытания ты получаешь снежинки. Купленные эффекты остаются у тебя в The Lost Star. Включай по одному и меняй бесплатно.")
	var owned: Dictionary = last_state.get("purchases",{})
	for product in [["trail","❄","Морозная поступь","За шагами остаётся шлейф ледяных искр.","86ddff"],["halo","✦","Полярная корона","Золотые звёзды кружат над головой.","ffcf70"],["wisp","★","Звёздный спутник","Маленькая звезда летит рядом с тобой.","98ffca"]]:
		var id: String = product[0]
		var cost := int(last_state.get("prices",{}).get(id,0))
		var selected: bool = last_state.get("effect","") == id
		var bought: bool = owned.get(id,false)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",_style(Color("16334c"),12,Color(product[4])))
		_pages.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		row.add_theme_constant_override("separation",12)
		var icon := _label(product[1],34,Color(product[4]))
		icon.custom_minimum_size.x = 46
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(icon)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		details.add_child(_label(product[2],17,Color(product[4])))
		var info := _label(product[3],14,ICE)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_child(info)
		var buy := _button(("Снять" if selected else "Включить") if bought else "Купить · %d ❄" % cost, bought)
		buy.name = "Buy_" + id
		buy.custom_minimum_size = Vector2(164,48)
		buy.disabled = cost <= 0 or (not bought and coins < cost) or not str(last_state.get("mode","")).is_empty()
		if not bought and coins < cost: buy.text = "Нужно %d ❄" % cost
		buy.pressed.connect(channel.send_input.bind("off" if selected else id))
		row.add_child(buy)
	if not str(last_state.get("mode","")).is_empty():
		_pages.add_child(_label("Заверши испытание, чтобы открыть покупки.",15,GOLD))

func _update_effect(body: CharacterBody3D, delta: float) -> void:
	var id := str(last_state.get("effect",""))
	if _effect_id != id or (not id.is_empty() and not is_instance_valid(_effect_node)):
		if is_instance_valid(_effect_node): _effect_node.queue_free()
		_effect_id = id
		if id.is_empty(): return
		_effect_node = Node3D.new()
		body.add_child(_effect_node)
		_effect_node.name = "SnowCosmetic"
		if id == "trail":
			var sparks := CPUParticles3D.new()
			sparks.amount = 28
			sparks.lifetime = 0.7
			sparks.local_coords = false
			sparks.direction = Vector3.UP
			sparks.gravity = Vector3(0,-1.1,0)
			sparks.initial_velocity_min = 0.6
			sparks.initial_velocity_max = 1.55
			sparks.spread = 55
			var crystal := PrismMesh.new()
			crystal.size = Vector3(0.1,0.17,0.1)
			var ice := StandardMaterial3D.new()
			ice.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ice.albedo_color = Color("7cf1ff")
			crystal.material = ice
			sparks.mesh = crystal
			sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_effect_node.add_child(sparks)
		elif id == "halo":
			var nameplate := body.get_node_or_null("Visuals/NameLabel") as Label3D
			if is_instance_valid(nameplate):
				var initial_y := nameplate.position.y
				nameplate.position.y = maxf(initial_y,7.05)
				_effect_node.tree_exiting.connect(func():
					if is_instance_valid(nameplate): nameplate.position.y = initial_y
				, CONNECT_ONE_SHOT)
			for i in 6:
				var pivot := Node3D.new()
				_effect_node.add_child(pivot)
				pivot.rotation.y = i * TAU / 6.0
				village._star(pivot,Vector3(0,0,0.98),0.48)
		elif id == "wisp":
			village._star(_effect_node,Vector3.ZERO,1.25)
	if id.is_empty(): return
	var t := Time.get_ticks_msec()*0.001
	if id == "trail":
		_effect_node.position = Vector3(0,0.18,0)
		_effect_node.get_child(0).emitting = body.velocity.length_squared() > 1.0
	elif id == "halo":
		_effect_node.position.y = 5.95+sin(t*2)*0.09
		_effect_node.rotation.y += delta*0.9
	else:
		_effect_node.position = Vector3(2.25,4.25+sin(t*2.6)*0.35,0.72)
		_effect_node.rotation = Vector3(0,sin(t)*0.55,sin(2*t)*0.22)
