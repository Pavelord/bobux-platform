extends PanelContainer

const MAP_NAME := "build-a-boat.rbxl"
const DOWNLOAD_NAME := "Build a Boat FULLY WORKING (Subscribe to FrenchBread).rbxl"
const STARTUP_TIMEOUT_MS := 45000

var _action: Button
var _status: Label
var _loading: ProgressBar
var _pid := -1
var _ready_file := ""
var _deadline := 0
var _starting := false


func _ready() -> void:
	name = "RustEngineDemo"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#edf5f4")
	style.border_color = Color("#cedfdd")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var message := VBoxContainer.new()
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(message)
	var title := Label.new()
	title.text = "Bobux разрабатывает собственный движок на Rust"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override("font_color", Color("#183632"))
	title.add_theme_font_size_override("font_size", 17)
	message.add_child(title)
	var description := Label.new()
	description.text = "Build a Boat · тестовый режим"
	description.add_theme_color_override("font_color", Color("#496662"))
	description.add_theme_font_size_override("font_size", 13)
	message.add_child(description)

	_action = Button.new()
	_action.name = "TryRustDemo"
	_action.text = "Попробовать"
	_action.custom_minimum_size = Vector2(118, 34)
	_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action.pressed.connect(_launch)
	row.add_child(_action)

	_status = Label.new()
	_status.name = "RustDemoStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("#3e5956"))
	_status.hide()
	box.add_child(_status)
	_loading = ProgressBar.new()
	_loading.name = "RustDemoLoading"
	_loading.indeterminate = true
	_loading.show_percentage = false
	_loading.custom_minimum_size.y = 5
	_loading.hide()
	box.add_child(_loading)
	set_process(false)


func _payload() -> PackedStringArray:
	var install := OS.get_executable_path().get_base_dir().path_join("rust-demo")
	var player := install.path_join("bobux-player.exe")
	var map := install.path_join(MAP_NAME)
	if OS.has_feature("editor"):
		var project_path := ProjectSettings.globalize_path("res://")
		var local_dir := project_path.path_join("rust-demo")
		if not FileAccess.file_exists(player):
			player = project_path.path_join("bobux-rust/target/release/bobux-player.exe")
		if not FileAccess.file_exists(map):
			map = local_dir.path_join(MAP_NAME)
		if not FileAccess.file_exists(map):
			map = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).path_join(DOWNLOAD_NAME)
		if DirAccess.dir_exists_absolute(local_dir.path_join("assets")):
			install = local_dir
	var assets := install.path_join("assets")
	if not DirAccess.dir_exists_absolute(assets):
		assets = ProjectSettings.globalize_path("user://rbxl_assets")
	return PackedStringArray([player, map, assets])


func _launch() -> void:
	if _pid > 0:
		return
	var payload := _payload()
	if not FileAccess.file_exists(payload[0]) or not FileAccess.file_exists(payload[1]):
		_show_status("Демо Build a Boat не установлено. Нужен комплект rust-demo.")
		return
	var directory := ProjectSettings.globalize_path("user://rust_demo")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_show_status("Не удалось подготовить загрузку Rust-демо.")
		return
	_ready_file = directory.path_join("%d-%d.ready" % [OS.get_process_id(), Time.get_ticks_usec()])
	var args := PackedStringArray(["play", payload[1], "--ready-file", _ready_file])
	if DirAccess.dir_exists_absolute(payload[2]):
		args.append_array(PackedStringArray(["--assets", payload[2]]))
	_pid = OS.create_process(payload[0], args, false)
	if _pid <= 0:
		_ready_file = ""
		_show_status("Не удалось запустить Rust-клиент.")
		return
	_deadline = Time.get_ticks_msec() + STARTUP_TIMEOUT_MS
	_starting = true
	_action.disabled = true
	_loading.show()
	_show_status("Загружается Build a Boat…")
	set_process(true)


func _process(_delta: float) -> void:
	if not OS.is_process_running(_pid):
		_finish("Rust-клиент завершился до открытия Build a Boat." if _starting else "")
	elif _starting and FileAccess.file_exists(_ready_file):
		_remove_marker()
		_starting = false
		_loading.hide()
		_show_status("Build a Boat открыт в отдельном окне.")
	elif _starting and Time.get_ticks_msec() >= _deadline:
		OS.kill(_pid)
		_finish("Rust-клиент не успел открыть Build a Boat. Попробуйте ещё раз.")


func _finish(message: String) -> void:
	_remove_marker()
	_pid = -1
	_starting = false
	_loading.hide()
	_action.disabled = false
	_show_status(message)
	set_process(false)


func _show_status(message: String) -> void:
	_status.text = message
	_status.visible = not message.is_empty()


func _remove_marker() -> void:
	if not _ready_file.is_empty():
		if FileAccess.file_exists(_ready_file):
			DirAccess.remove_absolute(_ready_file)
		_ready_file = ""


func _exit_tree() -> void:
	if _starting and _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_remove_marker()
