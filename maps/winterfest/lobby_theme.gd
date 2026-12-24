extends Node
## Keep event access and gift entitlement independent of the player's theme.
const Audio := preload("res://maps/winterfest/audio.gd")
var _music: AudioStreamPlayer
var _paper: ColorRect
var _top: Panel
var _tabs: TabContainer
var _logo: TextureRect
var _original_bar: StyleBox
var _original_logo: Texture2D
var _original_filter: CanvasItem.TextureFilter
var _tab_bg: StyleBoxFlat
var _active := false

func _ready() -> void:
	var lobby := get_parent()
	_top = lobby.get_node("TopBar")
	_tabs = lobby.get_node("Body/HBox/MainTabs")
	_logo = _top.get_node_or_null("HBox/Logo/BobuxLogoTexture")
	_original_bar = _top.get_theme_stylebox("panel")
	_tab_bg = _tabs.get_theme_stylebox("panel") as StyleBoxFlat
	if _logo != null:
		_original_logo = _logo.texture
		_original_filter = _logo.texture_filter
	var prefs := get_node("/root/ClientPreferences")
	prefs.changed.connect(_preferences_changed)
	_preferences_changed("app_theme", prefs.values.app_theme)

func _preferences_changed(key: String, value: Variant) -> void:
	if key != "app_theme" or _active == (value == "winter"): return
	_active = value == "winter"
	if _active:
		var art := load("res://maps/winterfest/menu.gd") as Script
		var bar := StyleBoxFlat.new()
		bar.bg_color = Color("489cc5")
		_top.add_theme_stylebox_override("panel", bar)
		if _logo != null:
			_logo.texture = art.wordmark()
			_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_paper = ColorRect.new()
		_paper.color = Color("e3e8ec")
		_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		get_parent().get_node("Background").add_child(_paper)
		_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.add_snow_pattern(_paper, 0.28)
		_tabs.resized.connect(_align)
		_align.call_deferred()
		_music = Audio.play_music(get_parent(), -19, Audio.LOBBY)
	else:
		_top.add_theme_stylebox_override("panel", _original_bar)
		if _logo != null:
			_logo.texture = _original_logo
			_logo.texture_filter = _original_filter
		_tabs.resized.disconnect(_align)
		_paper.hide()
		_paper.queue_free()
		Audio.retire_music(_music)
	if _logo != null:
		_logo.offset_top = -4 if _active else 0
		_logo.offset_bottom = 4 if _active else 0
	if _tab_bg != null: _tab_bg.draw_center = not _active

func _align() -> void:
	if _active and is_instance_valid(_paper):
		_paper.offset_left = _tabs.global_position.x
		_paper.offset_top = _top.size.y
