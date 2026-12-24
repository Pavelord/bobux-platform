extends CanvasLayer
## A launch gate, with no underlying login scene to dismiss it into.
signal retry
const Frost := preload("res://scripts/login/winter_screen.gd")
const WEBSITE := "https://bobux.cc.cd/#android"
var _title: Label
var _details: Label
var _action: Button
var _required := false

func _ready() -> void:
	name = "MobileUpdate"
	layer = 300
	process_mode = Node.PROCESS_MODE_ALWAYS
	var background := ColorRect.new()
	background.color = Color("092448")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Frost.in_season():
		background.add_child(Frost.new())
	var center := CenterContainer.new()
	background.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 370
	panel.add_theme_stylebox_override("panel", Frost.card_style())
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	panel.add_child(stack)
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/events/winterfest/app-icon.png") if Frost.in_season() else preload("res://assets/branding/bobux_logo_ui.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size.y = 92
	stack.add_child(icon)
	_title = Frost.label("", 25)
	stack.add_child(_title)
	_details = Frost.label("", 17, Frost.MUTED)
	stack.add_child(_details)
	_action = Button.new()
	Frost.style_action(_action)
	stack.add_child(_action)
	_action.pressed.connect(_pressed)
	panel.modulate.a = 0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.28)

func present(build: int) -> void:
	_required = build > 0
	_action.disabled = false
	if _required:
		_title.text = "Доступно обновление"
		_details.text = "Чтобы продолжить игру, скачай новую версию Bobux с сайта и установи её на телефон."
		_action.text = "Обновить"
	else:
		_title.text = "Нет связи с Bobux"
		_details.text = "Не удалось проверить версию игры. Проверь подключение к интернету и попробуй ещё раз."
		_action.text = "Повторить"

func _pressed() -> void:
	if _required:
		if OS.shell_open(WEBSITE) != OK:
			_details.text = "Не удалось открыть браузер. Открой сайт Bobux вручную и выбери Android."
	else:
		_action.disabled = true
		_action.text = "Проверяем…"
		retry.emit()
