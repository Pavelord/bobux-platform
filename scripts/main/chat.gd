extends CanvasLayer

@onready var chat_panel: Panel = $ChatPanel
@onready var chat_container: VBoxContainer = $ChatPanel/Margin/VBox
@onready var message_scroll: ScrollContainer = $ChatPanel/Margin/VBox/ScrollContainer
@onready var message_list: VBoxContainer = $ChatPanel/Margin/VBox/ScrollContainer/MessageList
@onready var chat_input: LineEdit = $ChatPanel/Margin/VBox/ChatInput

var studio_local_only := false
var studio_input_enabled := true
var studio_player_name := "Player"
var studio_window_props: Dictionary = {}
var studio_input_props: Dictionary = {}

var chat_active: bool = false
var chat_visible: bool = false
var _fade_timer: float = 0.0
const FADE_DELAY: float = 10.0
const FADE_ALPHA_IDLE: float = 0.0
const FADE_ALPHA_ACTIVE: float = 1.0
const CHAT_ICON_PATH: String = "res://assets/ui/chat_icon.png"

var toggle_button: Button = null
var notification_dot: ColorRect = null
var _toolbar_badge: Label = null
var _built_in_badge: Label = null
var _unread_count := 0
var _pending_latest_count := 0
var _latest_button: Button = null
var _composer: HBoxContainer = null
var _send_button: Button = null
var _scroll_update_pending := false
var _scroll_to_latest := false
var _scroll_trim := 0
var _layout_left := 72.0
var _layout_top := 64.0
var _layout_right := 12.0
var _layout_mobile := false
var _touch_target := 44.0
const MAX_MESSAGES := 100
const NAME_COLORS: Array[Color] = [
	Color("82c7ff"), Color("f6a7b1"), Color("9de2a1"), Color("e4c2ff"),
	Color("ffe19b"), Color("92e1dc"), Color("ffc19a"), Color("c5c9ff"),
]

func _is_headless_runtime() -> bool:
	return DisplayServer.get_name().to_lower() == "headless"

func _ready() -> void:
	if not studio_local_only and _is_headless_runtime():
		visible = false
		set_process(false)
		set_process_unhandled_input(false)
		return
	chat_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	chat_panel.clip_contents = true
	_build_chat_chrome()
	chat_input.visible = false
	chat_input.keep_editing_on_text_submit = false
	chat_input.max_length = 200 if studio_local_only else maxi(1, 240 - _local_username().length() - 4)
	chat_input.gui_input.connect(_on_composer_input)
	chat_input.text_changed.connect(func(_text: String) -> void: _sync_send_button())
	message_scroll.gui_input.connect(_on_history_input)
	message_scroll.get_v_scroll_bar().value_changed.connect(_on_history_scroll)
	message_scroll.scroll_started.connect(func() -> void:
		_scroll_to_latest = false
		_fade_timer = FADE_DELAY
	)
	chat_panel.modulate.a = FADE_ALPHA_IDLE
	chat_panel.visible = false
	chat_input.text_submitted.connect(_on_text_submitted)
	chat_input.focus_entered.connect(func() -> void:
		chat_active = true
		chat_visible = true
		chat_panel.visible = true
		chat_panel.modulate.a = FADE_ALPHA_ACTIVE
		_fade_timer = FADE_DELAY
	)
	chat_input.focus_exited.connect(func() -> void:
		chat_active = false
		_fade_timer = FADE_DELAY
	)
	if not studio_local_only and not NetworkManager.chat_message_received.is_connected(_on_chat_message_received):
		NetworkManager.chat_message_received.connect(_on_chat_message_received)
	_fade_timer = 0.0
	var mobile_runtime = get_node_or_null("/root/MobileRuntime")
	var is_mobile_platform: bool = mobile_runtime != null and bool(mobile_runtime.call("is_mobile_beta"))
	var layout_offset: float = 104.0 if is_mobile_platform else 72.0
	_layout_mobile = is_mobile_platform
	_create_toggle_button()
	apply_top_left_layout(layout_offset)
	get_viewport().size_changed.connect(_on_chat_viewport_resized)
	set_process(false)
	_sync_send_button()
	if studio_local_only:
		_apply_studio_appearance()

func _apply_studio_appearance() -> void:
	var panel_style := chat_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if panel_style != null:
		panel_style.bg_color = _studio_color(studio_window_props, "BackgroundColor3", panel_style.bg_color)
		panel_style.bg_color.a = 1.0 - _studio_number(studio_window_props, "BackgroundTransparency", 0.4, 0.0, 1.0)
		chat_panel.add_theme_stylebox_override("panel", panel_style)
	var input_style := chat_input.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	if input_style != null:
		input_style.bg_color = _studio_color(studio_input_props, "BackgroundColor3", input_style.bg_color)
		input_style.bg_color.a = 1.0 - _studio_number(studio_input_props, "BackgroundTransparency", 0.2, 0.0, 1.0)
		chat_input.add_theme_stylebox_override("normal", input_style)
		chat_input.add_theme_stylebox_override("focus", input_style.duplicate())
	chat_input.add_theme_font_size_override("font_size", int(_studio_number(studio_input_props, "TextSize", 14.0, 8.0, 40.0)))
	chat_input.add_theme_color_override("font_color", _studio_color(studio_input_props, "TextColor3", Color.WHITE))
	chat_input.add_theme_color_override("font_placeholder_color", _studio_color(studio_input_props, "PlaceholderColor3", Color(0.7, 0.7, 0.7)))

func _studio_number(props: Dictionary, key: String, fallback: float, low: float, high: float) -> float:
	var value: Variant = props.get(key)
	if not (value is float or value is int) or not is_finite(float(value)): return fallback
	return clampf(float(value), low, high)

func _studio_color(props: Dictionary, key: String, fallback: Color) -> Color:
	var raw: Variant = props.get(key)
	if raw is Color and is_finite(raw.r) and is_finite(raw.g) and is_finite(raw.b): return Color(clampf(raw.r, 0.0, 1.0), clampf(raw.g, 0.0, 1.0), clampf(raw.b, 0.0, 1.0), fallback.a)
	if not raw is Array or raw.size() < 3: return fallback
	var result := fallback
	for channel in 3:
		var value: Variant = raw[channel]
		if not (value is float or value is int) or not is_finite(float(value)): return fallback
		result[channel] = clampf(float(value), 0.0, 1.0)
	return result

func _flat_style(color: Color, border: Color = Color.TRANSPARENT, radius: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1 if border.a > 0.0 else 0)
	style.border_color = border
	style.set_content_margin_all(5.0)
	return style

func _style_small_button(button: Button, primary: bool = false) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color("f4f5f7"))
	button.add_theme_color_override("font_disabled_color", Color("89919c"))
	button.add_theme_stylebox_override("normal", _flat_style(Color("376b9c") if primary else Color(0.18, 0.20, 0.23, 0.5)))
	button.add_theme_stylebox_override("hover", _flat_style(Color("487fac") if primary else Color(0.30, 0.33, 0.37, 0.7)))
	button.add_theme_stylebox_override("pressed", _flat_style(Color("285981") if primary else Color(0.38, 0.40, 0.44, 0.7)))
	button.add_theme_stylebox_override("disabled", _flat_style(Color(0.15, 0.17, 0.19, 0.5)))

func _build_chat_chrome() -> void:
	# Build owned UI around the existing scene's input node (Studio overrides
	# and legacy paths keep the same LineEdit instance).
	chat_container.add_theme_constant_override("separation", 6)
	message_list.add_theme_constant_override("separation", 5)
	message_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	message_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var header := HBoxContainer.new()
	header.name = "ChatToolbar"
	header.add_theme_constant_override("separation", 6)
	chat_container.add_child(header)
	chat_container.move_child(header, 0)
	var title := Label.new()
	title.text = "Chat"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("eef1f5"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title)
	_latest_button = Button.new()
	_latest_button.name = "LatestMessages"
	_latest_button.visible = false
	_style_small_button(_latest_button, true)
	_latest_button.pressed.connect(func() -> void:
		_scroll_to_latest = true
		_schedule_scroll_update()
		_fade_timer = FADE_DELAY
	)
	header.add_child(_latest_button)
	var close_button := Button.new()
	close_button.name = "CloseChat"
	close_button.text = "×"
	close_button.tooltip_text = "Close chat"
	close_button.custom_minimum_size = Vector2(30.0, 26.0)
	_style_small_button(close_button)
	close_button.add_theme_font_size_override("font_size", 20)
	close_button.pressed.connect(close_chat_panel)
	header.add_child(close_button)

	_composer = HBoxContainer.new()
	_composer.name = "ChatComposer"
	_composer.add_theme_constant_override("separation", 5)
	chat_container.add_child(_composer)
	chat_input.reparent(_composer, false)
	chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_input.custom_minimum_size = Vector2(0.0, 34.0)
	chat_input.add_theme_font_size_override("font_size", 14)
	chat_input.placeholder_text = "Type a message..."
	chat_input.add_theme_color_override("font_placeholder_color", Color("a8b0ba"))
	chat_input.add_theme_stylebox_override("focus", _flat_style(Color(0.09, 0.12, 0.15, 0.95), Color("85b4da")))
	_send_button = Button.new()
	_send_button.name = "SendChat"
	_send_button.text = "Send"
	_send_button.tooltip_text = "Send message"
	_send_button.custom_minimum_size = Vector2(56.0, 34.0)
	_style_small_button(_send_button, true)
	_send_button.pressed.connect(func() -> void: _on_text_submitted(chat_input.text))
	_composer.add_child(_send_button)
	_composer.visible = false

func _sync_send_button() -> void:
	if is_instance_valid(_send_button):
		_send_button.disabled = not studio_input_enabled or chat_input.text.strip_edges().is_empty()

func _on_composer_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_chat_panel()
		chat_input.accept_event()

func _on_history_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag:
		_fade_timer = FADE_DELAY
		if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll_to_latest = false
		elif event is InputEventScreenDrag:
			_scroll_to_latest = false

func _on_history_scroll(_value: float) -> void:
	if chat_visible:
		_fade_timer = FADE_DELAY
	if _at_latest():
		_pending_latest_count = 0
		_sync_latest_button()

func _at_latest() -> bool:
	var bar := message_scroll.get_v_scroll_bar()
	return bar.value >= maxf(0.0, bar.max_value - bar.page) - 6.0

func _sync_latest_button() -> void:
	if not is_instance_valid(_latest_button): return
	_latest_button.visible = _pending_latest_count > 0
	_latest_button.text = "New (%d)" % _pending_latest_count if _pending_latest_count < 100 else "New (99+)"

func _make_badge(button: Button) -> Label:
	var label := Label.new()
	label.name = "ChatUnreadBadge"
	label.visible = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color.WHITE)
	var badge_style := _flat_style(Color("bf3943"), Color.TRANSPARENT, 6)
	badge_style.content_margin_left = 4.0
	badge_style.content_margin_right = 4.0
	badge_style.content_margin_top = 1.0
	badge_style.content_margin_bottom = 1.0
	label.add_theme_stylebox_override("normal", badge_style)
	label.custom_minimum_size = Vector2(20.0, 18.0)
	button.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	button.resized.connect(_layout_badge.bind(label))
	_layout_badge(label)
	return label

func _layout_badge(badge: Label) -> void:
	if not is_instance_valid(badge): return
	var parent := badge.get_parent() as Button
	if parent == null: return
	badge.size = badge.get_combined_minimum_size().max(Vector2(20.0, 18.0))
	badge.position = Vector2(maxf(0.0, parent.size.x - badge.size.x - 2.0), 2.0)

func bind_topbar_chat_button(button: Button) -> void:
	if not is_instance_valid(button): return
	if is_instance_valid(_toolbar_badge) and _toolbar_badge.get_parent() == button: return
	_toolbar_badge = _make_badge(button)
	_sync_unread_badge()

func _sync_unread_badge() -> void:
	var count_text := "99+" if _unread_count > 99 else str(_unread_count)
	for badge in [_built_in_badge, _toolbar_badge]:
		if is_instance_valid(badge):
			badge.visible = _unread_count > 0
			badge.text = count_text
			_layout_badge(badge)
	# Preserve the old public indicator node for existing callers.
	if is_instance_valid(notification_dot):
		notification_dot.visible = false

func _local_username() -> String:
	if studio_local_only: return studio_player_name
	return UserSession.username if UserSession.is_logged_in else "Player"

func _create_toggle_button() -> void:
	toggle_button = Button.new()
	toggle_button.text = ""
	var mobile_runtime = get_node_or_null("/root/MobileRuntime")
	var is_mobile_platform: bool = mobile_runtime != null and bool(mobile_runtime.call("is_mobile_beta"))
	var btn_size: float = 72.0 if is_mobile_platform else 56.0
	var x_pos: float = 104.0 if is_mobile_platform else 72.0
	toggle_button.custom_minimum_size = Vector2(btn_size, btn_size)
	toggle_button.size = Vector2(btn_size, btn_size)
	toggle_button.tooltip_text = "Chat"
	toggle_button.position = Vector2(x_pos, 16)
	toggle_button.z_index = 10
	toggle_button.focus_mode = Control.FOCUS_NONE
	var icon_texture := load(CHAT_ICON_PATH) as Texture2D
	if icon_texture != null:
		toggle_button.icon = icon_texture
		toggle_button.expand_icon = true
	else:
		toggle_button.text = "Chat"
	# Style
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.15, 0.18, 0.75)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_right = 8
	style.corner_radius_bottom_left = 8
	var hover_style := StyleBoxFlat.new()
	hover_style.bg_color = Color(0.25, 0.25, 0.3, 0.85)
	hover_style.corner_radius_top_left = 8
	hover_style.corner_radius_top_right = 8
	hover_style.corner_radius_bottom_right = 8
	hover_style.corner_radius_bottom_left = 8
	toggle_button.add_theme_stylebox_override("normal", style)
	toggle_button.add_theme_stylebox_override("hover", hover_style)
	toggle_button.add_theme_stylebox_override("pressed", hover_style)
	toggle_button.add_theme_font_size_override("font_size", 12)
	toggle_button.pressed.connect(_on_toggle_pressed)
	add_child(toggle_button)

	notification_dot = ColorRect.new()
	notification_dot.name = "ChatNotificationDot"
	notification_dot.visible = false
	notification_dot.color = Color(0.95, 0.1, 0.05, 1.0)
	notification_dot.anchor_left = 1.0
	notification_dot.anchor_right = 1.0
	notification_dot.offset_left = -16.0
	notification_dot.offset_top = 4.0
	notification_dot.offset_right = -4.0
	notification_dot.offset_bottom = 16.0
	notification_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggle_button.add_child(notification_dot)
	_built_in_badge = _make_badge(toggle_button)

func apply_top_left_layout(x_offset: float = 72.0) -> void:
	if toggle_button:
		toggle_button.position = Vector2(x_offset, 16)
	_layout_left = x_offset
	_on_chat_viewport_resized()

func apply_runtime_chat_layout(safe_left: float, top: float, safe_right: float, mobile: bool, toolbar_button_size: float = 48.0) -> void:
	# Core HUD owns layout in actual play. Keep chat above overlapping
	# authored/player list layers on exceptionally small screens.
	layer = 131
	_touch_target = maxf(44.0, ceilf(toolbar_button_size * 0.92)) if mobile else 34.0
	_layout_left = safe_left
	_layout_top = top
	_layout_right = safe_right
	_layout_mobile = mobile
	_on_chat_viewport_resized()

func _on_chat_viewport_resized() -> void:
	var keep_latest := chat_visible and (_scroll_to_latest or _at_latest())
	var viewport_size := get_viewport().get_visible_rect().size
	var available_width := maxf(1.0, viewport_size.x - _layout_left - _layout_right)
	var width := minf(available_width, clampf(viewport_size.x * 0.34, 300.0, 452.0))
	if _layout_mobile and viewport_size.x < 540.0:
		width = available_width
	var available_height := maxf(1.0, viewport_size.y - _layout_top - 12.0)
	var height := minf(available_height, clampf(viewport_size.y * (0.45 if _layout_mobile else 0.38), 214.0 if _layout_mobile else 156.0, 292.0))
	chat_panel.anchor_left = 0.0
	chat_panel.anchor_right = 0.0
	chat_panel.anchor_top = 0.0
	chat_panel.anchor_bottom = 0.0
	chat_panel.offset_left = _layout_left
	chat_panel.offset_top = _layout_top
	chat_panel.offset_right = _layout_left + width
	chat_panel.offset_bottom = _layout_top + height
	if is_instance_valid(_send_button):
		var touch_height := _touch_target if _layout_mobile else 34.0
		_send_button.custom_minimum_size = Vector2(maxf(58.0, touch_height), touch_height)
		chat_input.custom_minimum_size = Vector2(0.0, touch_height)
		var close_button := chat_container.get_node_or_null("ChatToolbar/CloseChat") as Button
		if close_button != null:
			close_button.custom_minimum_size = Vector2(touch_height, touch_height) if _layout_mobile else Vector2(30.0, 26.0)
		if _latest_button != null:
			_latest_button.custom_minimum_size.y = touch_height if _layout_mobile else 26.0
	if keep_latest:
		_scroll_to_latest = true
		_schedule_scroll_update()

func _on_toggle_pressed() -> void:
	var next_visible := not chat_visible
	if next_visible:
		var main_node := get_tree().current_scene
		if main_node and main_node.has_method("close_game_menu"):
			main_node.call("close_game_menu")
	set_chat_visible_state(next_visible, false)
	if next_visible:
		_sync_unread_badge()

func _process(delta: float) -> void:
	if not chat_visible:
		return
	if chat_active:
		return
	# A player reading history or moving the pointer over the panel is still
	# interacting with chat; never fade a panel out under an active pointer.
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _layout_mobile and chat_panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
		_fade_timer = FADE_DELAY
	if _fade_timer > 0.0:
		_fade_timer -= delta
		if _fade_timer <= 0.0:
			_fade_timer = 0.0
	var target_alpha: float = FADE_ALPHA_ACTIVE if _fade_timer > 0.0 else FADE_ALPHA_IDLE
	chat_panel.modulate.a = lerpf(chat_panel.modulate.a, target_alpha, clampf(4.0 * delta, 0.0, 1.0))
	if target_alpha == FADE_ALPHA_IDLE and chat_panel.modulate.a < 0.025:
		# Hiding also releases the invisible GUI hitbox and makes the toolbar
		# correctly open (rather than toggle-close) after an idle fade.
		set_chat_visible_state(false, false)

func _unhandled_input(event: InputEvent) -> void:
	if studio_input_enabled and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_SLASH]:
		var focused := get_viewport().gui_get_focus_owner()
		if focused is LineEdit or focused is TextEdit: return
		if not chat_active and not chat_input.has_focus():
			var main_node := get_tree().current_scene
			if main_node and main_node.has_method("close_game_menu"):
				main_node.call("close_game_menu")
			set_chat_visible_state(true, true)
			get_viewport().set_input_as_handled()

func _on_text_submitted(text: String) -> void:
	if not studio_input_enabled: return
	var clean_text := text.strip_edges()
	if studio_local_only:
		if not clean_text.is_empty():
			_on_chat_message_received("[%s]: %s" % [studio_player_name, clean_text.left(200)], 0)
		chat_input.clear()
		set_chat_visible_state(true, false)
		get_viewport().set_input_as_handled()
		return
	if clean_text.is_empty():
		set_chat_visible_state(true, false)
		return
	var username: String = _local_username()
	var msg: String = "[%s]: %s" % [username, clean_text]
	NetworkManager.broadcast_message(msg)
	# Trigger chat bubble on our player
	_trigger_chat_bubble(clean_text)
	chat_input.text = ""
	set_chat_visible_state(true, false)
	_fade_timer = FADE_DELAY
	get_viewport().set_input_as_handled()

func _trigger_chat_bubble(text: String) -> void:
	var main_node = get_tree().current_scene
	if main_node == null:
		return
	var players_node = main_node.get_node_or_null("World/Players")
	if players_node == null:
		return
	var my_id_int: int = multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
	if my_id_int <= 0:
		return
	var my_player = players_node.get_node_or_null(str(my_id_int))
	# AUDIT FIX VULN-2: Route chat bubbles through the server-side relay
	# instead of calling rpc("show_chat_bubble") directly. This lets the
	# server validate content length and enforce rate-limiting.
	if my_player and my_player.has_method("request_chat_bubble_local"):
		my_player.call("request_chat_bubble_local", text)
	elif main_node.has_method("_relay_chat_bubble_to_server"):
		main_node.call("_relay_chat_bubble_to_server", my_id_int, text)

func _on_chat_message_received(msg: String, sender_id: int) -> void:
	if not is_instance_valid(message_list): return
	var follows_latest := not chat_visible or _scroll_to_latest or _at_latest()
	var clean := msg
	var username := ""
	var body := clean
	if clean.begins_with("["):
		var separator := clean.find("]: ")
		if separator > 1 and separator <= 100:
			username = clean.substr(1, separator - 1)
			body = clean.substr(separator + 3)
	# The wire payload is plain text, not BBCode. Where available, prefer the
	# room's server-assigned sender name over the untrusted text prefix.
	if not studio_local_only and sender_id > 0:
		var profiles := NetworkManager.get_cached_room_peer_profiles()
		var metadata: Variant = profiles.get(str(sender_id), {})
		if metadata is Dictionary:
			var authoritative := str(metadata.get("username", "")).strip_edges()
			if not authoritative.is_empty():
				username = authoritative
	var is_own := sender_id > 0 and sender_id == NetworkManager.get_unique_id()
	if studio_local_only or (sender_id == 0 and not NetworkManager.is_session_active()):
		is_own = sender_id == 0 and not username.is_empty() and username == _local_username()
	var row := RichTextLabel.new()
	row.name = "ChatMessage"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.fit_content = true
	row.scroll_active = false
	row.bbcode_enabled = false
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override("normal_font_size", int(_studio_number(studio_window_props, "TextSize", 14.0, 8.0, 40.0)) if studio_local_only else 14)
	row.add_theme_color_override("default_color", _studio_color(studio_window_props, "TextColor3", Color("f2f4f6")) if studio_local_only else Color("f2f4f6"))
	row.set_meta("sender_id", sender_id)
	row.set_meta("own_message", is_own)
	if not username.is_empty():
		var index := posmod(sender_id if sender_id > 0 else username.to_lower().hash(), NAME_COLORS.size())
		row.push_color(Color("bce5ff") if is_own else NAME_COLORS[index])
		row.add_text("[" + username + "]: ")
		row.pop()
	row.add_text(body)
	message_list.add_child(row)
	if not chat_visible:
		_unread_count = mini(_unread_count + 1, 999)
		_sync_unread_badge()
	elif not follows_latest:
		_pending_latest_count = mini(_pending_latest_count + 1, 999)
		_sync_latest_button()
	chat_panel.modulate.a = FADE_ALPHA_ACTIVE
	_fade_timer = FADE_DELAY
	while message_list.get_child_count() > MAX_MESSAGES:
		var oldest := message_list.get_child(0) as Control
		if not follows_latest:
			_scroll_trim += int(ceilf(oldest.size.y)) + message_list.get_theme_constant("separation")
		message_list.remove_child(oldest)
		oldest.queue_free()
	_scroll_to_latest = follows_latest
	_schedule_scroll_update()

func _schedule_scroll_update() -> void:
	if _scroll_update_pending or not is_inside_tree(): return
	_scroll_update_pending = true
	_flush_scroll_update.call_deferred()

func _flush_scroll_update() -> void:
	var tree := get_tree()
	if tree == null: return
	await tree.process_frame
	if not is_inside_tree(): return
	await tree.process_frame
	if not is_inside_tree(): return
	_scroll_update_pending = false
	if _scroll_to_latest:
		message_scroll.scroll_vertical = int(message_scroll.get_v_scroll_bar().max_value)
		_pending_latest_count = 0
	elif _scroll_trim > 0:
		message_scroll.scroll_vertical = maxi(0, message_scroll.scroll_vertical - _scroll_trim)
	_scroll_trim = 0
	_scroll_to_latest = false
	_sync_latest_button()

func close_chat_panel() -> void:
	set_chat_visible_state(false, false)

func set_chat_visible_state(should_show: bool, focus_input: bool) -> void:
	chat_visible = should_show
	chat_panel.visible = should_show
	set_process(should_show)
	if should_show:
		_unread_count = 0
		_sync_unread_badge()
		chat_panel.modulate.a = FADE_ALPHA_ACTIVE
		_fade_timer = FADE_DELAY
		chat_active = focus_input and studio_input_enabled
		chat_input.visible = studio_input_enabled
		if is_instance_valid(_composer):
			_composer.visible = studio_input_enabled
		_scroll_to_latest = true
		_schedule_scroll_update()
		if focus_input and studio_input_enabled:
			chat_input.grab_focus()
		else:
			chat_input.release_focus()
	else:
		chat_active = false
		chat_input.visible = false
		if is_instance_valid(_composer):
			_composer.visible = false
		chat_input.release_focus()
		_pending_latest_count = 0
		_sync_latest_button()
	_sync_send_button()
