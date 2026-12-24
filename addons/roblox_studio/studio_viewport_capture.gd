extends RefCounted
## Only the editor's map SubViewport is sampled. Never sample the containing
## window, other apps, or audio. A sibling Stop badge is outside the capture.
const Writer = preload("res://addons/roblox_studio/studio_mjpeg_writer.gd")
const FOLDER := "user://studio_captures"
const HINT := "Record viewport only · silent AVI · up to 960×540, 12 FPS, 2 min / 128 MiB"

var active := false
var last_video := ""
var last_screenshot := ""
var _host: Node
var _source: SubViewport
var _writer: Writer
var _badge: Button
var _start_us := 0
var _next_us := 0

static func _status(studio: Node, message: String) -> void:
	if is_instance_valid(studio) and is_instance_valid(studio.toolbar_status_label):
		studio.toolbar_status_label.text = message
		studio.toolbar_status_label.tooltip_text = message

static func _folder(studio: Node) -> String:
	var folder := ProjectSettings.globalize_path(FOLDER)
	if DirAccess.make_dir_recursive_absolute(folder) not in [OK, ERR_ALREADY_EXISTS]:
		_status(studio, "Cannot create the capture folder: " + folder)
		return ""
	return folder

static func open_folder(studio: Node) -> void:
	var folder := _folder(studio)
	if not folder.is_empty() and OS.shell_open(folder) != OK:
		_status(studio, "Open the capture folder manually: " + folder)

static func _destination(folder: String, extension: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	return folder.path_join("Studio_%s_%d.%s" % [stamp, Time.get_ticks_usec(), extension])

static func _source_ready(studio: Node, viewport: SubViewport) -> bool:
	return is_instance_valid(studio) and studio.is_inside_tree() and is_instance_valid(viewport) and viewport.is_inside_tree() and is_instance_valid(studio.viewport_container_node) and studio.viewport_container_node.is_visible_in_tree() and viewport == studio._get_studio_subviewport()

static func _available(studio: Node) -> bool:
	if DisplayServer.get_name() == "headless":
		_status(studio, "Viewport capture is unavailable in headless mode")
		return false
	if not _source_ready(studio, studio._get_studio_subviewport()):
		_status(studio, "Open the map viewport before capturing")
		return false
	return true

static func _image(viewport: SubViewport) -> Image:
	var texture := viewport.get_texture()
	return texture.get_image() if texture != null else null

func screenshot(studio: Node) -> void:
	if not _available(studio): return
	var viewport: SubViewport = studio._get_studio_subviewport()
	_status(studio, "Capturing viewport…")
	await RenderingServer.frame_post_draw
	if not is_instance_valid(viewport) or not is_instance_valid(studio) or not _source_ready(studio, viewport):
		_status(studio, "Screenshot cancelled: viewport closed")
		return
	var frame := _image(viewport)
	if frame == null or frame.is_empty():
		_status(studio, "Screenshot failed: empty frame")
		return
	var folder := _folder(studio)
	if folder.is_empty(): return
	var target := _destination(folder, "png")
	var error := ERR_ALREADY_EXISTS if FileAccess.file_exists(target) else frame.save_png(target)
	if error == OK:
		last_screenshot = target
		_status(studio, "Screenshot saved: " + target)
	else:
		_status(studio, "Screenshot failed: " + error_string(error))

func toggle(studio: Node) -> void:
	if active:
		stop()
		return
	if not _available(studio): return
	var folder := _folder(studio)
	if folder.is_empty(): return
	var writer := Writer.new()
	var error := writer.open(_destination(folder, "avi"))
	if error != OK:
		_status(studio, "Cannot start recording: " + error_string(error))
		return
	_host = studio
	_source = studio._get_studio_subviewport()
	_writer = writer
	_start_us = Time.get_ticks_usec()
	_next_us = _start_us
	active = true
	_badge = Button.new()
	_badge.name = "StopViewportRecording"
	_badge.text = "■  REC 0:00"
	_badge.tooltip_text = "Stop and save silent AVI: " + writer.path
	_badge.focus_mode = Control.FOCUS_NONE
	_badge.add_theme_font_size_override("font_size", 12)
	_badge.modulate = Color("#ff7272")
	_badge.position = Vector2(10, 10)
	_badge.pressed.connect(stop)
	studio.viewport_container_node.add_child(_badge)
	_toolbar(true)
	_status(studio, "Recording silent AVI: " + writer.path)
	RenderingServer.frame_post_draw.connect(_sample)

func _toolbar(recording: bool) -> void:
	var button := _host.studio_test_control_buttons.get("Record") as Button
	if not is_instance_valid(button): return
	var color := Color("#e43939") if recording else Color("#888888")
	button.icon = _host._get_toolbar_icon("Stop" if recording else "Record", Color.WHITE)
	button.add_theme_color_override("icon_normal_color", color)
	button.add_theme_color_override("icon_hover_color", color.lightened(0.12))
	button.add_theme_color_override("icon_pressed_color", color.darkened(0.12))
	button.tooltip_text = "Stop recording and save AVI" if recording else HINT

func _sample() -> void:
	var now := Time.get_ticks_usec()
	if not active or now < _next_us: return
	if not is_instance_valid(_host) or not is_instance_valid(_source) or not _source_ready(_host, _source):
		stop(true, "Viewport closed")
		return
	var elapsed := now - _start_us
	if elapsed >= Writer.MAX_SECONDS * 1000000:
		stop(true, "2 min limit")
		return
	var seconds := floori(elapsed / 1000000.0)
	_badge.text = "■  REC %d:%02d" % [floori(seconds / 60.0), seconds % 60]
	# At most one readback per draw, no catch-up bursts after a slow frame.
	var period := ceili(1000000.0 / Writer.FPS)
	_next_us += period
	if _next_us <= now: _next_us = now + period
	var result := _writer.append(_image(_source), now)
	if result == ERR_FILE_EOF: stop(true, "128 MiB limit")
	elif result != OK:
		_writer.discard()
		stop(true, "Recording failed: " + error_string(result))

func stop(notify := true, reason := "") -> void:
	if not active: return
	active = false
	RenderingServer.frame_post_draw.disconnect(_sample)
	if is_instance_valid(_badge):
		_badge.hide()
		_badge.queue_free()
	_badge = null
	var error := _writer.finish()
	if error == OK: last_video = _writer.path
	if notify and is_instance_valid(_host):
		_toolbar(false)
		var message := reason + ". " if not reason.is_empty() else ""
		if error == OK: message += "AVI saved: " + last_video
		elif error == ERR_SKIP: message += "Too short: record at least two frames"
		elif error != ERR_UNCONFIGURED: message += "Recording failed: " + error_string(error)
		_status(_host, message)
	_source = null
	_writer = null
	_host = null
