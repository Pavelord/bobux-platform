extends Node
## Device settings plus account-scoped receipts of authenticated event rewards.
const PATH := "user://client_preferences.cfg"
const THEME_POLICY = preload("res://scripts/ui/seasonal_theme_policy.gd")
const WINTERFEST := preload("res://maps/winterfest/layout.gd")
signal changed(key: String, value: Variant)
const MUSIC_BUS := "BobuxMusic"
const DEFAULTS := {"volume": 1.0, "music_volume": 0.7, "mouse_sensitivity": 1.0, "invert_y": false, "fullscreen": false, "vsync": true, "app_theme": "auto", "hud_style": "classic", "interface_animations": true, "shift_lock_switch": true}
var config_path := PATH
# values.app_theme stays the effective theme for all existing
# chrome/HUD consumers. The saved choice is separate so auto can end by itself.
var values := DEFAULTS.duplicate()
var _theme_choice := "auto"
var _theme_receipts: Dictionary = {}
var _applied_window_icon_path := ""
var _policy_elapsed := 0.0
var _last_theme_available := false
var _last_winter_available := false
var _last_theme_account := ""
var _last_theme_unlocked := false
var _server_clock_unix := 0.0
var _server_clock_ticks := 0

func _ready() -> void:
	load_preferences()

func load_preferences() -> void:
	var config := ConfigFile.new()
	values = DEFAULTS.duplicate()
	_theme_choice = "auto"
	_theme_receipts.clear()
	if config.load(config_path) == OK:
		for key in DEFAULTS:
			values[key] = _validated(key,config.get_value("client",key,DEFAULTS[key]))
		_theme_choice = str(values.app_theme)
		# Old versions saved the hardcoded Halloween default when changing even
		# unrelated settings. Migrate that implicit permanent theme to seasonal.
		if int(config.get_value("client","theme_choice_version",0)) < 1 and _theme_choice == "halloween": _theme_choice = "auto"
		var receipts: Variant = config.get_value("seasonal","halloween_2026_receipts",{})
		if receipts is Dictionary:
			for key in receipts:
				if key is String and key.length() <= 128 and THEME_POLICY.has_receipt(receipts,key): _theme_receipts[key] = receipts[key].duplicate()
	apply()

func _validated(key: String, value: Variant) -> Variant:
	if key == "app_theme": return value if value is String and value in ["auto","halloween","classic","winter"] else DEFAULTS[key]
	if key == "hud_style": return value if value is String and value in ["classic", "compact"] else DEFAULTS[key]
	if key in ["volume", "music_volume"]: return clampf(float(value), 0.0, 1.0) if value is float or value is int else DEFAULTS[key]
	if key == "mouse_sensitivity": return clampf(float(value), 0.25, 3.0) if value is float or value is int else 1.0
	return value if value is bool else DEFAULTS[key]

func update(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key): return
	if key == "app_theme":
		var requested := str(_validated(key,value))
		if requested == "halloween" and not can_use_halloween_theme(): return
		if requested == "winter" and not can_use_winter_theme(): return
		_theme_choice = requested
	else: values[key] = _validated(key,value)
	apply()
	_save_preferences()
	changed.emit(key,values[key])

func _save_preferences() -> void:
	var config := ConfigFile.new()
	for setting in values: config.set_value("client",setting,_theme_choice if setting == "app_theme" else values[setting])
	config.set_value("client","theme_choice_version",1)
	config.set_value("seasonal","halloween_2026_receipts",_theme_receipts)
	config.save(config_path)

func theme_choice() -> String: return _theme_choice

func _account_id() -> String:
	var session := get_node_or_null("/root/UserSession")
	var cloud := get_node_or_null("/root/CloudAPI")
	if session == null or cloud == null or not bool(session.is_logged_in): return ""
	var account := str(session.user_id)
	return account if account == str(cloud.get_current_user_id()) else ""

func _theme_time() -> float:
	return _server_clock_unix + float(Time.get_ticks_msec()-_server_clock_ticks)/1000.0 if _server_clock_unix > 0 else Time.get_unix_time_from_system()

func has_halloween_theme_reward() -> bool:
	return THEME_POLICY.has_receipt(_theme_receipts,_account_id())

func can_use_winter_theme() -> bool:
	return THEME_POLICY.winter_active(_theme_time()) or WINTERFEST.preview()

func can_use_halloween_theme() -> bool:
	return THEME_POLICY.can_select_halloween(_theme_time(),has_halloween_theme_reward())

func accept_halloween_event_state(state: Dictionary, account_id: String) -> bool:
	if account_id.is_empty() or account_id != _account_id() or state.get("development_preview",false) != false: return false
	if state.get("event_id") != THEME_POLICY.EVENT_ID or (state.has("user_id") and state.user_id != account_id): return false
	var stamp := str(state.get("server_time","")).trim_suffix("Z").get_slice(".",0)
	if not stamp.is_empty():
		var server_time := Time.get_unix_time_from_datetime_string(stamp)
		if server_time > 0:
			_server_clock_unix = server_time
			_server_clock_ticks = Time.get_ticks_msec()
	var receipt := THEME_POLICY.receipt_from_state(state,account_id)
	var newly_earned := not receipt.is_empty() and not THEME_POLICY.has_receipt(_theme_receipts,account_id)
	if newly_earned:
		_theme_receipts[account_id] = receipt
		_save_preferences()
	refresh_theme_policy()
	return newly_earned

func _process(delta: float) -> void:
	_policy_elapsed += delta
	if _policy_elapsed >= 1.0:
		_policy_elapsed = 0.0
		refresh_theme_policy()

func refresh_theme_policy() -> void:
	var unlocked := has_halloween_theme_reward()
	var account := _account_id()
	var effective := THEME_POLICY.effective_theme(_theme_choice,_theme_time(),unlocked)
	var winter := can_use_winter_theme()
	if _theme_choice == "winter" and not winter:
		_theme_choice = "auto"
		_save_preferences()
	if winter and _theme_choice in ["auto", "winter"]:
		effective = "winter"
	var theme_changed := str(values.app_theme) != effective
	values.app_theme = effective
	if DisplayServer.get_name() != "headless":
		_apply_window_icon()
	if theme_changed:
		changed.emit("app_theme",effective)
	if _last_winter_available != winter:
		_last_winter_available = winter
		changed.emit("winter_theme_access", winter)
	var available := can_use_halloween_theme()
	if available != _last_theme_available or unlocked != _last_theme_unlocked or account != _last_theme_account:
		_last_theme_available = available
		_last_theme_unlocked = unlocked
		_last_theme_account = account
		changed.emit("halloween_theme_access",available)

func apply() -> void:
	refresh_theme_policy()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(values.volume, 0.0001)))
	var music := AudioServer.get_bus_index(MUSIC_BUS)
	if music < 0:
		music = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(music, MUSIC_BUS)
		AudioServer.set_bus_send(music, "Master")
	AudioServer.set_bus_volume_db(music, linear_to_db(maxf(values.music_volume, 0.0001)))
	AudioServer.set_bus_mute(music, values.music_volume <= 0.0)
	if DisplayServer.get_name() == "headless": return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	if not OS.has_feature("mobile"):
		var desired := DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != desired: DisplayServer.window_set_mode(desired)

func _apply_window_icon() -> void:
	var path: String = "res://assets/branding/halloween/bobux_app_icon.png" if values.app_theme == "halloween" else "res://icon.svg"
	if values.app_theme == "winter":
		path = WINTERFEST.APP_ICON
	if path == _applied_window_icon_path: return
	var image: Image
	if ResourceLoader.exists(path, "Texture2D"):
		var texture := load(path) as Texture2D
		if texture != null: image = texture.get_image()
	elif FileAccess.file_exists(path):
		image = Image.new()
		if image.load(path) != OK: image = null
	if image == null or image.is_empty(): return
	DisplayServer.set_icon(image)
	_applied_window_icon_path = path
