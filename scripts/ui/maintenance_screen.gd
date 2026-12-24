extends CanvasLayer

signal retry_requested

const LOGO := preload("res://assets/branding/bobux_logo_ui.png")
const BACKGROUND := preload("res://assets/branding/login_background.png")

var _retry: Button
var _content: VBoxContainer


static func wait_until_available(host: Node, api_url: String) -> void:
	var origin := api_url.trim_suffix("/").trim_suffix("/api")
	if not origin.begins_with("https://"):
		return
	var health: Dictionary = await _probe(host, origin + "/health")
	if not bool(health.get("maintenance", false)) or not is_instance_valid(host) or not host.is_inside_tree():
		return

	var screen: Variant = (load("res://scripts/ui/maintenance_screen.gd") as Script).new()
	host.add_child(screen)
	screen.set_checking(false)
	while is_instance_valid(host) and host.is_inside_tree():
		await screen.retry_requested
		screen.set_checking(true)
		health = await _probe(host, origin + "/health")
		if bool(health.get("available", false)):
			screen.queue_free()
			return
		screen.set_checking(false)


static func _probe(host: Node, health_url: String) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 3.0
	request.max_redirects = 0
	request.body_size_limit = 8192
	request.max_redirects = 0
	host.add_child(request)
	if request.request(health_url, ["Accept: application/json", "Cache-Control: no-cache"]) != OK:
		request.queue_free()
		return {}
	var result: Array = await request.request_completed
	request.queue_free()
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {}
	var body: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	if not body is Dictionary:
		return {}
	return {
		"maintenance": int(result[1]) == 503 and body.get("status", "") == "maintenance",
		"available": int(result[1]) == 200 and (body.get("status", "") == "ok" or body.get("ok", false) == true),
	}


func _ready() -> void:
	layer = 275
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var image := TextureRect.new()
	image.texture = BACKGROUND
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.075, 0.16, 0.83)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = VBoxContainer.new()
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 20)
	center.add_child(_content)

	var logo := TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(188, 94)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(logo)
	_add_text("Скоро вернёмся", 42, Color.WHITE)
	_add_text("В Bobux идут технические работы. Восстанавливаем карты и защищаем аккаунты.", 20, Color("d7e4ff"))

	_retry = Button.new()
	_retry.custom_minimum_size = Vector2(180, 46)
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.pressed.connect(func(): retry_requested.emit())
	_content.add_child(_retry)
	_retry.grab_focus()

	var timer := Timer.new()
	timer.wait_time = 12.0
	timer.autostart = true
	timer.timeout.connect(func():
		if not _retry.disabled:
			retry_requested.emit())
	add_child(timer)
	root.resized.connect(_resize)
	_resize()


func _add_text(text_value: String, font_size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)


func _resize() -> void:
	_content.custom_minimum_size.x = clampf(get_viewport().get_visible_rect().size.x - 42.0, 180.0, 550.0)


func set_checking(checking: bool) -> void:
	_retry.disabled = checking
	_retry.text = "Проверяем подключение…" if checking else "Проверить снова"
