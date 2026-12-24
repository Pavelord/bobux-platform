extends Control

const LOGO_TEXTURE_PATH: String = "res://assets/branding/bobux_logo_ui.png"
const BACKGROUND_TEXTURE_PATH: String = "res://assets/branding/login_background.png"
const WINTER_MENU := preload("res://maps/winterfest/menu.gd")
const LoginFailure := preload("res://scripts/login/login_failure_text.gd")

var username_input: LineEdit = null
var password_input: LineEdit = null
var login_button: Button = null
var signup_button: Button = null
var status_label: Label = null
var _auto_login_in_flight: bool = false
var _session_cover: Control
const Frost := preload("res://scripts/login/winter_screen.gd")
var _form_scroll: ScrollContainer
var _form_space: Control
var _card: PanelContainer
var _keyboard_height := 0
var _logo: TextureRect
var _caption: Label
var _styled := false

func _ready() -> void:
	_disable_mobile_gameplay_controls()
	MobileRuntime.set_login_layout(true)
	preload("res://scripts/ui/startup_connection_banner.gd").begin(get_tree())
	if _is_mobile_beta() and not await MobileRuntime.require_current_build():
		preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
		return
	await preload("res://scripts/ui/maintenance_screen.gd").wait_until_available(self, CloudAPI.project_url)
	if not is_inside_tree():
		return
	_build_login_screen()
	preload("res://scripts/ui/seasonal_theme.gd").mount(self)
	login_button.pressed.connect(_on_login)
	signup_button.pressed.connect(_on_signup)
	status_label.text = ""

	var remembered_username: String = UserSession.get_last_profile_username()
	if not remembered_username.is_empty():
		username_input.text = remembered_username
		username_input.caret_column = username_input.text.length()

	status_label.text = "" if _styled else "Sign in to continue."
	if not CloudAPI.can_resume_session():
		preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
	status_label.add_theme_color_override("font_color", Color(0.42, 0.42, 0.42, 1.0))
	call_deferred("_try_restore_saved_session", remembered_username)

func _try_restore_saved_session(remembered_username: String) -> void:
	if _auto_login_in_flight or UserSession.explicitly_logged_out or not CloudAPI.can_resume_session():
		return
	_auto_login_in_flight = true
	await get_tree().process_frame
	var auth_result: Dictionary = await CloudAPI.ensure_authenticated_session()
	if not _auto_login_in_flight:
		return
	var failure := auth_result
	if bool(auth_result.get("ok", false)):
		var session_username: String = CloudAPI.get_current_username()
		var preferred_username: String = session_username if not session_username.is_empty() else remembered_username
		var profile_result: Dictionary = await CloudAPI.authenticate_or_create_profile(preferred_username)
		if not _auto_login_in_flight:
			return
		if bool(profile_result.get("ok", false)):
			UserSession.begin_cloud_session(CloudAPI.get_current_user_id(), str(profile_result.get("username", preferred_username)).strip_edges())
			_go_to_lobby()
			return
		failure = profile_result

	_show_auth_failure(failure)
	preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
	status_label.add_theme_color_override("font_color", Color(0.42, 0.42, 0.42, 1.0))
	_auto_login_in_flight = false

func _build_login_screen() -> void:
	for child in get_children():
		child.queue_free()
	_styled = _is_mobile_beta() or Frost.in_season()
	if _styled:
		_build_responsive_form()
		return

	var background := TextureRect.new()
	background.name = "Background"
	background.texture = _load_image_texture(BACKGROUND_TEXTURE_PATH)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var shade := ColorRect.new()
	shade.name = "Atmosphere"
	shade.color = Color(0.02, 0.05, 0.07, 0.16)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var logo := TextureRect.new()
	logo.name = "BobuxLogo"
	logo.texture = _load_image_texture(LOGO_TEXTURE_PATH)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.anchor_left = 0.39
	logo.anchor_top = 0.045
	logo.anchor_right = 0.985
	logo.anchor_bottom = 0.36
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)

	var slogan := Label.new()
	slogan.text = "Play, build, and race with friends"
	slogan.anchor_left = 0.52
	slogan.anchor_top = 0.39
	slogan.anchor_right = 0.94
	slogan.anchor_bottom = 0.48
	slogan.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slogan.add_theme_font_size_override("font_size", 24)
	slogan.add_theme_color_override("font_color", Color.WHITE)
	slogan.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	slogan.add_theme_constant_override("shadow_offset_y", 3)
	slogan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(slogan)

	var card := Panel.new()
	card.name = "LoginCard"
	card.anchor_left = 0.06
	card.anchor_top = 0.18
	card.anchor_right = 0.38
	card.anchor_bottom = 0.82
	card.add_theme_stylebox_override("panel", _make_card_style())
	add_child(card)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_bottom", 28)
	card.add_child(margin)

	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 16)
	margin.add_child(form)
	_add_classic_fields(form)

func _add_classic_fields(form: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "WELCOME TO BOBUX"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.12, 0.14, 0.16, 1.0))
	form.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Log in or create an account to continue."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.42, 0.44, 0.48, 1.0))
	form.add_child(subtitle)

	username_input = _make_input("Username")
	username_input.name = "UsernameInput"
	form.add_child(username_input)

	password_input = _make_input("Password")
	password_input.name = "PasswordInput"
	password_input.secret = true
	password_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	form.add_child(password_input)

	login_button = _make_primary_button("Log In")
	login_button.name = "LoginButton"
	form.add_child(login_button)

	signup_button = _make_secondary_button("Create Account")
	signup_button.name = "SignupButton"
	form.add_child(signup_button)

	status_label = Label.new()
	status_label.name = "LoginStatusLabel"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 13)
	form.add_child(status_label)
	if _styled:
		status_label.visible = false
		status_label.add_theme_color_override("font_color", Color("516877"))
		return

	var footer := Label.new()
	footer.text = "Bobux is an online multiplayer game. Published worlds are loaded from the cloud."
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color(0.55, 0.57, 0.6, 1.0))
	form.add_child(footer)

func _preview_menu() -> void:
	CloudAPI.project_url = "http://127.0.0.1:1/api"
	CloudAPI.base_url = ""
	MobileRuntime.set_login_layout(false)
	if OS.has_feature("mobile"): DisplayServer.virtual_keyboard_hide()
	hide()
	GameSceneLoader.open_lobby.call_deferred()

func _build_responsive_form() -> void:
	var winter := Frost.in_season()
	if winter:
		add_child(Frost.new())
	else:
		var background := ColorRect.new()
		background.color = Frost.INK
		add_child(background)
		background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_logo = TextureRect.new()
	_logo.name = "BobuxLogo"
	_logo.texture = WINTER_MENU.wordmark() if winter else _load_image_texture(LOGO_TEXTURE_PATH)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_logo)
	_caption = Frost.label("W I N T E R F E S T   /   2 0 2 6" if winter else "", 14, Color.WHITE)
	_caption.add_theme_color_override("font_shadow_color", Frost.INK)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_caption)
	_form_scroll = ScrollContainer.new()
	_form_scroll.name = "LoginScroll"
	_form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_form_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(_form_scroll)
	_form_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_form_space = Control.new()
	_form_space.size_flags_horizontal = SIZE_EXPAND_FILL
	_form_scroll.add_child(_form_space)
	_card = PanelContainer.new()
	_card.name = "LoginCard"
	var paper := _make_card_style()
	paper.bg_color = Color("fffffff9")
	paper.content_margin_left = 24
	paper.content_margin_right = 24
	paper.content_margin_top = 22
	paper.content_margin_bottom = 24
	_card.add_theme_stylebox_override("panel", paper)
	_form_space.add_child(_card)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 12)
	_card.add_child(form)
	_add_classic_fields(form)
	for field in [username_input, password_input]:
		field.add_theme_font_size_override("font_size", 17)
		field.add_theme_color_override("caret_color", Color("24292e"))
		field.add_theme_color_override("font_placeholder_color", Color("747f88"))
		field.focus_entered.connect(_reveal_field.call_deferred)
	username_input.text_submitted.connect(func(_text: String): password_input.grab_focus())
	password_input.text_submitted.connect(func(_text: String):
		if not login_button.disabled: login_button.pressed.emit())
	resized.connect(_layout_form)
	_card.minimum_size_changed.connect(_layout_form.call_deferred)
	_layout_form()
	_card.modulate.a = 0
	create_tween().tween_property(_card, "modulate:a", 1.0, 0.32)

func _layout_form() -> void:
	if not is_instance_valid(_card): return
	var stacked := size.x < 840 or size.x <= size.y
	var width := minf(412, size.x - 36 if stacked else size.x * 0.43)
	_card.size = Vector2(width, _card.get_combined_minimum_size().y)
	var left := (size.x - width) * 0.5 if stacked else size.x * 0.068
	var top := maxf(185, size.y - _card.size.y - clampf(size.y * 0.07, 26, 80)) if stacked else maxf(25, (size.y - _card.size.y) * 0.5)
	_card.position = Vector2(left, top).round()
	_form_space.custom_minimum_size.y = maxf(size.y, top + _card.size.y + 30)
	_logo.size = Vector2(minf(size.x * 0.64, 285), 120) if stacked else Vector2(size.x * 0.37, size.y * 0.25)
	_logo.position = Vector2((size.x - _logo.size.x) * 0.5, clampf(top * 0.14, 21, 78)) if stacked else Vector2(size.x * 0.50, size.y * 0.08)
	_caption.position = _logo.position + Vector2(0, _logo.size.y + 4)
	_caption.size = Vector2(_logo.size.x, 24)
	_apply_keyboard(_keyboard_height)

func _process(_delta: float) -> void:
	if not _styled or not is_instance_valid(status_label): return
	status_label.visible = not status_label.text.is_empty()
	if not OS.has_feature("mobile"): return
	var height := maxi(0, DisplayServer.virtual_keyboard_get_height())
	if height == _keyboard_height: return
	_apply_keyboard(height)

func _apply_keyboard(height: int) -> void:
	_keyboard_height = height
	var inset := height * size.y / maxf(1, get_window().size.y)
	_form_scroll.offset_bottom = -inset
	_logo.visible = height == 0
	_caption.visible = height == 0
	if height == 0:
		_form_scroll.scroll_vertical = 0
	else:
		_reveal_field.call_deferred()

func _reveal_field() -> void:
	if _keyboard_height <= 0: return
	var field := get_viewport().gui_get_focus_owner()
	if field == username_input or field == password_input:
		var y := field.global_position.y - _form_space.global_position.y
		var available := _form_scroll.size.y
		var padding := clampf((available - field.size.y) * 0.35, 0, 48)
		_form_scroll.scroll_vertical = int(maxf(0, y - padding))

func _load_image_texture(path: String) -> Texture2D:
	var texture := load(path) as Texture2D
	if texture != null:
		return texture
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)

func _make_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.94)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_right = 4
	style.corner_radius_bottom_left = 4
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.82, 0.84, 0.86, 1)
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 8)
	return style


func _is_mobile_beta() -> bool:
	var mobile_runtime: Node = get_node_or_null("/root/MobileRuntime")
	return mobile_runtime != null and mobile_runtime.has_method("is_mobile_beta") and bool(mobile_runtime.call("is_mobile_beta"))


func _disable_mobile_gameplay_controls() -> void:
	var mobile_runtime: Node = get_node_or_null("/root/MobileRuntime")
	if mobile_runtime != null and mobile_runtime.has_method("disable_gameplay_touch_controls"):
		mobile_runtime.call("disable_gameplay_touch_controls")

func _make_input(placeholder: String) -> LineEdit:
	var input := LineEdit.new()
	input.custom_minimum_size = Vector2(0, 46)
	input.placeholder_text = placeholder
	input.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12, 1))
	input.add_theme_color_override("font_placeholder_color", Color(0.62, 0.62, 0.62, 1))
	input.add_theme_stylebox_override("normal", _make_input_style())
	input.add_theme_stylebox_override("focus", _make_input_focus_style())
	return input

func _make_input_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 1)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.68, 0.68, 0.68, 1)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_right = 3
	style.corner_radius_bottom_left = 3
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style

func _make_input_focus_style() -> StyleBoxFlat:
	var style := _make_input_style()
	style.border_color = Color(0.0, 0.47, 0.74, 1)
	style.border_width_bottom = 2
	return style

func _make_primary_button(button_text: String) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(0, 48)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _make_button_style(Color(0.0, 0.70, 0.31, 1)))
	button.add_theme_stylebox_override("hover", _make_button_style(Color(0.0, 0.78, 0.36, 1)))
	button.add_theme_stylebox_override("pressed", _make_button_style(Color(0.0, 0.58, 0.27, 1)))
	return button

func _make_secondary_button(button_text: String) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color(0.12, 0.14, 0.16, 1))
	button.add_theme_stylebox_override("normal", _make_button_style(Color(0.92, 0.93, 0.94, 1), Color(0.68, 0.7, 0.72, 1)))
	button.add_theme_stylebox_override("hover", _make_button_style(Color(0.97, 0.98, 0.99, 1), Color(0.55, 0.57, 0.6, 1)))
	button.add_theme_stylebox_override("pressed", _make_button_style(Color(0.84, 0.86, 0.88, 1), Color(0.55, 0.57, 0.6, 1)))
	return button

func _make_button_style(bg: Color, border: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_right = 3
	style.corner_radius_bottom_left = 3
	if border.a > 0.0:
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = border
	return style

func _on_login() -> void:
	Analytics.log_button_click("login")
	_auto_login_in_flight = false
	var uname: String = username_input.text.strip_edges()
	var pwd: String = password_input.text
	_set_inputs_enabled(false)
	status_label.text = "Входим…" if _styled else "Signing in..."
	status_label.add_theme_color_override("font_color", Color(0.22, 0.32, 0.42, 1))
	CloudAPI.reset_authenticated_session(true)
	preload("res://scripts/ui/startup_connection_banner.gd").begin(get_tree())
	var result: Dictionary = await CloudAPI.sign_in_with_credentials(uname, pwd)
	if bool(result.get("ok", false)):
		_go_to_lobby()
	else:
		preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
		_set_inputs_enabled(true)
		_show_auth_failure(result)
		status_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))

func _on_signup() -> void:
	Analytics.log_button_click("signup")
	_auto_login_in_flight = false
	var uname: String = username_input.text.strip_edges()
	var pwd: String = password_input.text
	if uname.length() < 3:
		status_label.text = "В имени должно быть хотя бы 3 символа." if _styled else "Username must be at least 3 characters."
		status_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))
		return
	if pwd.strip_edges().length() < CloudAPI.PASSWORD_MIN_LENGTH:
		status_label.text = "В пароле должно быть хотя бы 15 символов." if _styled else "Password must be at least 15 characters."
		status_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))
		return
	_set_inputs_enabled(false)
	status_label.text = "Создаём аккаунт…" if _styled else "Creating account..."
	status_label.add_theme_color_override("font_color", Color(0.22, 0.32, 0.42, 1))
	CloudAPI.reset_authenticated_session(true)
	preload("res://scripts/ui/startup_connection_banner.gd").begin(get_tree())
	var result: Dictionary = await CloudAPI.sign_up_with_credentials(uname, pwd)
	if bool(result.get("ok", false)):
		_go_to_lobby()
	else:
		preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
		_set_inputs_enabled(true)
		_show_auth_failure(result, true)
		status_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))

func _show_auth_failure(result: Dictionary, signup: bool = false) -> void:
	status_label.text = tr(LoginFailure.message(result, signup, TranslationServer.get_locale()))

func _set_inputs_enabled(enabled: bool) -> void:
	username_input.editable = enabled
	password_input.editable = enabled
	login_button.disabled = not enabled
	signup_button.disabled = not enabled

func _go_to_lobby() -> void:
	if _is_mobile_beta():
		DisplayServer.virtual_keyboard_hide()
		MobileRuntime.set_login_layout(false)
	# Run the premiere from the lightweight login shell. Instantiating a lobby
	# full of 3D avatars behind its first frames caused mobile stalls.
	var trailer := get_node_or_null("/root/UpdateTrailer")
	if trailer != null and bool(trailer.call("maybe_play_first_visit", UserSession.user_id)):
		preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
		await trailer.finished
		if not is_inside_tree(): return
	var result: Error = await GameSceneLoader.open_lobby()
	if result == OK or not is_inside_tree(): return
	MobileRuntime.set_login_layout(true)
	preload("res://scripts/ui/startup_connection_banner.gd").finish(get_tree())
	if username_input == null:
		_build_login_screen()
		preload("res://scripts/ui/seasonal_theme.gd").mount(self)
		login_button.pressed.connect(_on_login)
		signup_button.pressed.connect(_on_signup)
		username_input.text = UserSession.username
	_set_inputs_enabled(true)
	show()
	status_label.text = "Could not open the menu. Try signing in again."
