extends PanelContainer
signal dismissed

var _title := Label.new()
var _file := Label.new()
var _stage := Label.new()
var _progress := ProgressBar.new()
var _action := Button.new()
var _cancel: Callable


func _ready() -> void:
	name = &"StudioOperationProgress"
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#fcfcfd")
	surface.border_color = Color("#c1c6cd")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(5)
	surface.set_content_margin_all(18)
	surface.shadow_color = Color(0.05, 0.09, 0.14, 0.22)
	surface.shadow_size = 12
	add_theme_stylebox_override("panel", surface)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	add_child(layout)
	_title.add_theme_font_size_override("font_size", 19)
	layout.add_child(_title)
	_file.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	layout.add_child(_file)
	_stage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_stage)
	_progress.custom_minimum_size.y = 9
	_progress.show_percentage = false
	for kind in ["background", "fill"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color("#e2e6ec") if kind == "background" else Color("#2980c9")
		track.set_corner_radius_all(4)
		_progress.add_theme_stylebox_override(kind, track)
	layout.add_child(_progress)
	_action.size_flags_horizontal = Control.SIZE_SHRINK_END
	_action.custom_minimum_size = Vector2(98, 32)
	_action.pressed.connect(_on_action)
	layout.add_child(_action)


func begin(title: String, file_name: String, cancel: Callable = Callable()) -> void:
	_title.text = title
	_file.text = file_name
	_file.visible = not file_name.is_empty()
	_progress.show()
	_cancel = cancel
	_action.text = tr("Stop")
	_action.visible = _cancel.is_valid()
	if _action.visible:
		_action.grab_focus()


func show_stage(message: String, done: int = 0, total: int = 0) -> void:
	var counted := total > 1
	_stage.text = message + ("  %d / %d" % [done, total] if counted else "")
	_progress.indeterminate = not counted
	if counted:
		_progress.max_value = total
		_progress.value = done


func show_failure(title: String, detail: String) -> void:
	_title.text = title
	_stage.text = detail
	_progress.hide()
	_cancel = Callable()
	_action.text = tr("Close")
	_action.show()
	_action.grab_focus()


func _on_action() -> void:
	if _cancel.is_valid():
		_cancel.call()
	else:
		dismissed.emit()
