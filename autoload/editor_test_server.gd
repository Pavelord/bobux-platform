extends Node
## Preserve the project's configured server by default, including in forks.
## The current-checkout local server is an explicit editor development option.
const SERVER_SCRIPT := "res://server/editor_test_server.gd"
const START_TIMEOUT_MSEC := 15000
const MODE_SETTING := "bobux/editor/server_mode"
const MODE_CONFIGURED := "configured"
const MODE_LOCAL := "local"
var _child_pid := -1
var _port := 0
var _ready_path := ""
var _launching := false
var _generation := 0
var _lease_written_at := 0
var _status: Label
var session_active := false
var last_error := ""

func is_local_server_process() -> bool:
	return OS.has_feature("editor") and OS.get_cmdline_user_args().has("--bobux-editor-test-server")

func external_debug_endpoint() -> String:
	if not OS.is_debug_build() or OS.get_cmdline_user_args().has("--bobux-live-server"): return ""
	return _debug_endpoint_from_args(OS.get_cmdline_user_args())

static func _debug_endpoint_from_args(arguments: PackedStringArray) -> String:
	for argument in arguments:
		if argument.begins_with("--bobux-dev-server="):
			return _validated_debug_endpoint(argument.trim_prefix("--bobux-dev-server=").strip_edges())
	return ""

static func _validated_debug_endpoint(endpoint: String) -> String:
	if not endpoint.begins_with("ws://"): return ""
	# Check the authority, not a prefix: 127.0.0.1:123@remote.example is
	# user information for a remote host, not a loopback address.
	var authority := endpoint.trim_prefix("ws://").get_slice("/", 0)
	var host_port := authority.split(":")
	if host_port.size() != 2 or host_port[0] not in ["127.0.0.1", "localhost"]: return ""
	if not host_port[1].is_valid_int(): return ""
	var port := int(host_port[1])
	if port < 1 or port > 65535: return ""
	return endpoint

static func _explicit_loopback_endpoint(endpoint: String) -> bool:
	var scheme := endpoint.get_slice("://",0)
	if scheme not in ["ws","wss"]: return false
	var authority := endpoint.trim_prefix(scheme+"://").get_slice("/",0).get_slice("?",0).get_slice("#",0)
	if authority.contains("@"): return false
	if authority == "[::1]": return true
	if authority.begins_with("[::1]:"):
		var ipv6_port := authority.trim_prefix("[::1]:")
		return ipv6_port.is_valid_int() and int(ipv6_port)>0 and int(ipv6_port)<=65535
	var host_port := authority.split(":")
	if host_port.size()>2 or host_port[0].to_lower() not in ["localhost","127.0.0.1"]: return false
	return host_port.size()==1 or (host_port[1].is_valid_int() and int(host_port[1])>0 and int(host_port[1])<=65535)

static func route_for_context(url: String, arguments: PackedStringArray, editor: bool, debug_build: bool, headless: bool, dedicated: bool, configured_mode: String) -> bool:
	if dedicated or (editor and arguments.has("--bobux-editor-test-server")): return false
	# This flag keeps its old purpose even if a project setting or another
	# debug flag asks for local testing.
	if arguments.has("--bobux-live-server"): return false
	if debug_build and not _debug_endpoint_from_args(arguments).is_empty(): return true
	if not editor: return false
	var explicit_client := arguments.has("--bobux-editor-test-client") or arguments.has("--bobux-local-server")
	if configured_mode != MODE_LOCAL and not explicit_client: return false
	if headless and not explicit_client: return false
	# An explicitly selected local fork/fixture already has its own endpoint;
	# preserve both ws and wss rather than silently replacing it with ws.
	return not _explicit_loopback_endpoint(url)

func editor_server_mode() -> String:
	return MODE_LOCAL if str(ProjectSettings.get_setting(MODE_SETTING,MODE_CONFIGURED)) == MODE_LOCAL else MODE_CONFIGURED

func should_route(url: String = "") -> bool:
	return route_for_context(url,OS.get_cmdline_user_args(),OS.has_feature("editor"),OS.is_debug_build(),DisplayServer.get_name()=="headless",GameState.is_dedicated_server_runtime(),editor_server_mode())

func _ready() -> void:
	if is_local_server_process(): return
	var layer := CanvasLayer.new()
	layer.layer = 145
	add_child(layer)
	_status = Label.new()
	_status.text = "Локальный тестовый сервер"
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.position = Vector2(16, 74)
	_status.add_theme_font_size_override("font_size", 14)
	_status.add_theme_color_override("font_color", Color("ffab64"))
	_status.add_theme_color_override("font_shadow_color", Color.BLACK)
	_status.add_theme_constant_override("shadow_offset_x", 1)
	_status.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_status)
	_status.hide()

func _process(_delta: float) -> void:
	if _child_pid > 0 and Time.get_ticks_msec() - _lease_written_at >= 1000:
		_write_parent_lease()
	if _status != null:
		_status.visible = session_active and is_instance_valid(get_tree().current_scene) and get_tree().current_scene.scene_file_path == "res://scenes/main/main.tscn"

func ensure_endpoint() -> String:
	last_error = ""
	var endpoint := external_debug_endpoint()
	if not endpoint.is_empty(): return endpoint
	if not OS.has_feature("editor"):
		last_error = "Тестовый сервер доступен только из проекта Godot."
		return ""
	if not ResourceLoader.exists(SERVER_SCRIPT):
		last_error = "Local Studio test host is not in this client assembly."
		return ""
	if not should_route():
		last_error = "Локальный тестовый сервер выключен. Включите bobux/editor/server_mode=local или запустите с --bobux-local-server."
		return ""
	while _launching:
		await get_tree().process_frame
	if _child_pid > 0 and OS.is_process_running(_child_pid) and FileAccess.file_exists(_ready_path):
		return "ws://127.0.0.1:%d/ws" % _port
	_shutdown_child()
	_launching = true
	_generation += 1
	var token := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var base_port := 19000 + OS.get_process_id() % 10000
	for offset in 64:
		var socket := TCPServer.new()
		if socket.listen(base_port + offset, "127.0.0.1") == OK:
			_port = base_port + offset
			socket.stop()
			break
	if _port == 0:
		last_error = "Не удалось найти свободный порт локального сервера."
		_launching = false
		return ""
	var directory := "user://editor_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	_ready_path = ProjectSettings.globalize_path(directory.path_join(token + ".ready"))
	_write_parent_lease()
	var arguments := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", ProjectSettings.globalize_path(directory.path_join(token + ".log")), "--script", SERVER_SCRIPT, "--", "--bobux-editor-test-server", "--dev-port=%d" % _port, "--dev-parent=%d" % OS.get_process_id(), "--dev-ready=" + _ready_path])
	# Godot open_console=false keeps the child hidden on Windows.
	_child_pid = OS.create_process(OS.get_executable_path(), arguments, false)
	var deadline := Time.get_ticks_msec() + START_TIMEOUT_MSEC
	while _child_pid > 0 and OS.is_process_running(_child_pid) and not FileAccess.file_exists(_ready_path) and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.05).timeout
	_launching = false
	if _child_pid <= 0 or not OS.is_process_running(_child_pid) or not FileAccess.file_exists(_ready_path):
		last_error = "Локальный сервер не запустился. Журнал: user://editor_test/" + token + ".log"
		_shutdown_child()
		return ""
	return "ws://127.0.0.1:%d/ws" % _port

func _shutdown_child() -> void:
	# Only a PID returned by this instance's create_process is ever terminated.
	if _child_pid > 0 and OS.is_process_running(_child_pid): OS.kill(_child_pid)
	_child_pid = -1
	_port = 0
	if not _ready_path.is_empty() and FileAccess.file_exists(_ready_path): DirAccess.remove_absolute(_ready_path)
	if not _ready_path.is_empty() and FileAccess.file_exists(_ready_path + ".lease"): DirAccess.remove_absolute(_ready_path + ".lease")
	_ready_path = ""

func _write_parent_lease() -> void:
	if _ready_path.is_empty(): return
	var lease := FileAccess.open(_ready_path + ".lease", FileAccess.WRITE)
	if lease != null: lease.store_string(str(Time.get_unix_time_from_system()))
	_lease_written_at = Time.get_ticks_msec()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_shutdown_child()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().has_meta(GameState.STUDIO_CLOSE_GUARD):
		_shutdown_child()
