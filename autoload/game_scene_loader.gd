extends Node
## Keep the first game's resource/script loading off the interactive UI thread.
const MAIN_PATH := "res://scenes/main/main.tscn"
const LOBBY_PATH := "res://scenes/lobby/lobby.tscn"
var _main: PackedScene
var _requested := false
var _lobby: PackedScene
var _lobby_requested := false
var _map_handoff: Dictionary = {}
var _meshes: Dictionary = {}
var _mesh_queue: Dictionary = {}
var _mesh_jobs: Dictionary = {}
var _mesh_bytes := 0
const MESH_CACHE_BYTES := 48 * 1024 * 1024
const MESH_WORKERS := 3
# Only files shipped with the game may be opportunistically preloaded.
const TRUSTED_IDLE_MESH_FOLDER := "res://maps/lost_star/place"
const IDLE_MESH_FILE_BUDGET := 12 * 1024 * 1024
const IDLE_MESH_MAX_FILE := 1024 * 1024
var _idle_lobby_id := 0
var _idle_due_msec := 0
var _idle_memory_checked_msec := 0
var _idle_can_warm_meshes := false
var _idle_main_attempted := false
var _idle_mesh_scanned := false
var _idle_mesh_names := PackedStringArray()
var _idle_mesh_cursor := 0
var _idle_mesh_bytes := 0
var _idle_mesh_active := ""
var _idle_mesh_resident: Dictionary = {}
var _main_idle_only := false

func _ready() -> void:
	# Headless tools/servers never enter the app shell; loading its whole UI
	# tree during a short validation can otherwise outlive the SceneTree.
	# A custom SceneTree owns its scenario (Studio capture, validators, server).
	# Loading the unrelated lobby from a deferred startup callback can compete
	# with its first frame and threaded graphics resources.
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--script"):
		_warm_lobby_for_app.call_deferred()

func _warm_lobby_for_app() -> void:
	# The startup scene is assigned after autoloads enter the tree. Opening
	# Studio directly must not race a threaded lobby load against quick exit.
	# Explicit calls to open_lobby() still load it normally when needed.
	if not is_inside_tree(): return
	if _should_warm_lobby(get_tree().current_scene, OS.get_cmdline_user_args()):
		prepare_lobby()

static func _should_warm_lobby(scene: Node, args: PackedStringArray) -> bool:
	if args.has("--winterfest-preview") and not args.has("--winterfest-menu"):
		return false
	if scene == null: return true
	if scene.scene_file_path == "res://scenes/place_editor/studio.tscn": return false
	# Inherited scenes have their own scene path but the same editor script.
	var root_script := scene.get_script() as Script
	return root_script == null or root_script.resource_path != "res://scripts/place_editor/studio.gd"

func prepare_lobby() -> void:
	if _lobby != null or _lobby_requested: return
	_lobby_requested = ResourceLoader.load_threaded_request(LOBBY_PATH, "PackedScene", true) == OK

func get_lobby() -> PackedScene:
	if _lobby != null: return _lobby
	prepare_lobby()
	if not _lobby_requested: return null
	while ResourceLoader.load_threaded_get_status(LOBBY_PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if _lobby != null: return _lobby
	if ResourceLoader.load_threaded_get_status(LOBBY_PATH) != ResourceLoader.THREAD_LOAD_LOADED:
		_lobby_requested = false
		return null
	_lobby = ResourceLoader.load_threaded_get(LOBBY_PATH) as PackedScene
	return _lobby

func open_lobby() -> Error:
	_map_handoff = {}
	var scene := await get_lobby()
	return get_tree().change_scene_to_packed(scene) if scene != null else ERR_CANT_OPEN

func _mesh_key(path: String) -> String:
	return "%s:%d:%d" % [path, FileAccess.get_modified_time(path), _file_size(path)]

func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0

func cached_mesh(path: String) -> Mesh:
	var key := _mesh_key(path)
	if not _meshes.has(key): return null
	var entry: Dictionary = _meshes[key]
	_meshes.erase(key)
	_meshes[key] = entry
	_idle_mesh_resident.erase(key)
	return entry.mesh

func prepare_meshes(paths: Array[String]) -> void:
	# Active play always wins over speculative work. A single already running
	# resource request may finish; no queued background requests are started.
	_cancel_lobby_warmup(false)
	# The dummy renderer used by dedicated servers does not initialize mesh
	# RIDs safely across loader workers. Keep resource creation on its main
	# thread, with the same cache and frame budget as the graphical client.
	if DisplayServer.get_name() == "headless":
		var slice_started := Time.get_ticks_usec()
		for path in paths:
			var key := _mesh_key(path)
			if _meshes.has(key): continue
			var mesh := ResourceLoader.load(path, "Mesh", ResourceLoader.CACHE_MODE_IGNORE) as Mesh
			if mesh != null: _store_mesh(key, path, mesh)
			if Time.get_ticks_usec() - slice_started >= 3000:
				await get_tree().process_frame
				slice_started = Time.get_ticks_usec()
		return
	var waiting: Array[String] = []
	for path in paths:
		var key := _mesh_key(path)
		if _meshes.has(key): continue
		waiting.append(key)
		if _idle_mesh_active == key: _idle_mesh_active = ""
		if not _mesh_jobs.has(key): _mesh_queue[key] = path
	while not waiting.is_empty():
		await get_tree().process_frame
		for key in waiting.duplicate():
			if not _mesh_jobs.has(key) and not _mesh_queue.has(key): waiting.erase(key)

func _process(_delta: float) -> void:
	if not _map_handoff.is_empty() and Time.get_ticks_msec() >= int(_map_handoff["expires"]):
		_map_handoff = {}
	if _lobby_requested and _lobby == null:
		var status := ResourceLoader.load_threaded_get_status(LOBBY_PATH)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_lobby = ResourceLoader.load_threaded_get(LOBBY_PATH) as PackedScene
			_lobby_requested = false
		elif status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_lobby_requested = false
	# Collect a finished common-scene request even if the player hasn't clicked
	# Play yet. get_main() tolerates this being completed by the idle collector.
	if _requested and _main == null:
		var main_status := ResourceLoader.load_threaded_get_status(MAIN_PATH)
		if main_status == ResourceLoader.THREAD_LOAD_LOADED:
			var loaded := ResourceLoader.load_threaded_get(MAIN_PATH) as PackedScene
			if not _main_idle_only or _idle_lobby_valid():
				_main = loaded
			_requested = false
		elif main_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_requested = false
	for key in _mesh_jobs.keys():
		var path: String = _mesh_jobs[key]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_mesh_jobs.erase(key)
		var speculative: bool = _idle_mesh_active == str(key)
		if speculative: _idle_mesh_active = ""
		if status != ResourceLoader.THREAD_LOAD_LOADED: continue
		var mesh := ResourceLoader.load_threaded_get(path) as Mesh
		if mesh == null: continue
		if not speculative:
			_store_mesh(key, path, mesh)
		elif _idle_lobby_valid() and _idle_can_warm_meshes:
			_store_mesh(key, path, mesh)
			if _meshes.has(key): _idle_mesh_resident[key] = true
	while _mesh_jobs.size() < MESH_WORKERS and not _mesh_queue.is_empty():
		var key: String = _mesh_queue.keys()[0]
		var path: String = _mesh_queue[key]
		_mesh_queue.erase(key)
		if ResourceLoader.load_threaded_request(path, "Mesh", false, ResourceLoader.CACHE_MODE_IGNORE) == OK:
			_mesh_jobs[key] = path
	_advance_idle_warmup()

# Call once after lobby bootstrap completed. No speculative tasks in Studio,
# tests, dedicated server, login screen or low-memory devices.
func schedule_lobby_warmup(lobby: Node) -> void:
	if DisplayServer.get_name() == "headless" or lobby == null: return
	if OS.get_cmdline_user_args().has("--no-lobby-prewarm"): return
	_idle_lobby_id = lobby.get_instance_id()
	_idle_due_msec = Time.get_ticks_msec() + 750
	_idle_memory_checked_msec = 0
	_idle_can_warm_meshes = false
	_idle_main_attempted = false
	_idle_mesh_scanned = false
	_idle_mesh_names.clear()
	_idle_mesh_cursor = 0
	_idle_mesh_bytes = 0

func _idle_lobby_valid() -> bool:
	var scene := get_tree().current_scene
	return _idle_lobby_id != 0 and is_instance_valid(scene) and scene.get_instance_id() == _idle_lobby_id

func _cancel_lobby_warmup(release_idle_main: bool) -> void:
	_idle_lobby_id = 0
	_idle_mesh_names.clear()
	_idle_mesh_cursor = 0
	if release_idle_main:
		if _main_idle_only: _main = null
		_drop_idle_meshes()

func _drop_idle_meshes() -> void:
	for key in _idle_mesh_resident:
		if not _meshes.has(key): continue
		_mesh_bytes = maxi(_mesh_bytes - int(_meshes[key].bytes), 0)
		_meshes.erase(key)
	_idle_mesh_resident.clear()

static func _idle_memory_allows(info: Dictionary, mobile: bool, mesh: bool) -> bool:
	# Unknown is not permission to speculate. The actual requested Play path
	# is unaffected by this gate, even on low-end hardware.
	var physical := int(info.get("physical", -1))
	var available := int(info.get("available", -1))
	var free := int(info.get("free", -1))
	if physical < 0 or available < 0 or free < 0: return false
	if mesh:
		return physical >= (4 if mobile else 3) * 1024 * 1024 * 1024 and available >= 1536 * 1024 * 1024 and free >= 256 * 1024 * 1024
	return physical >= (2 if mobile else 2) * 1024 * 1024 * 1024 and available >= 512 * 1024 * 1024 and free >= 64 * 1024 * 1024

func _advance_idle_warmup() -> void:
	if _idle_lobby_id == 0: return
	if not _idle_lobby_valid():
		_cancel_lobby_warmup(true)
		return
	var now := Time.get_ticks_msec()
	if now < _idle_due_msec: return
	if _idle_memory_checked_msec == 0 or now - _idle_memory_checked_msec > 1000:
		_idle_memory_checked_msec = now
		var info := OS.get_memory_info()
		var mobile := OS.has_feature("android") or OS.has_feature("ios")
		if not _idle_memory_allows(info, mobile, false):
			_cancel_lobby_warmup(true)
			return
		_idle_can_warm_meshes = _idle_memory_allows(info, mobile, true)
		if not _idle_can_warm_meshes: _drop_idle_meshes()
	if _main == null:
		if not _requested and not _idle_main_attempted:
			_idle_main_attempted = true
			_request_main(true)
		return
	# Mesh prewarming uses just one resource-loader worker, after common scene
	# completion, and stops immediately when an active join queues resources.
	if not _idle_can_warm_meshes or not _mesh_queue.is_empty() or not _mesh_jobs.is_empty(): return
	if not _idle_mesh_scanned:
		_idle_mesh_scanned = true
		_idle_mesh_names = ResourceLoader.list_directory(TRUSTED_IDLE_MESH_FOLDER)
		_idle_mesh_names.sort()
	if _idle_mesh_cursor >= _idle_mesh_names.size() or _idle_mesh_bytes >= IDLE_MESH_FILE_BUDGET: return
	var name := _idle_mesh_names[_idle_mesh_cursor]
	_idle_mesh_cursor += 1
	if not name.begins_with("winter_") or name.get_extension() != "res" or name.get_file() != name: return
	var path := TRUSTED_IDLE_MESH_FOLDER.path_join(name)
	var size := _file_size(path)
	if size <= 0 or size > IDLE_MESH_MAX_FILE or _idle_mesh_bytes + size > IDLE_MESH_FILE_BUDGET: return
	var key := _mesh_key(path)
	if _meshes.has(key): return
	if ResourceLoader.load_threaded_request(path, "Mesh", false, ResourceLoader.CACHE_MODE_IGNORE) == OK:
		_idle_mesh_bytes += size
		_idle_mesh_active = key
		_mesh_jobs[key] = path

func _store_mesh(key: String, path: String, mesh: Mesh) -> void:
	preload("res://addons/roblox_runtime/roblox_shader_cache.gd").share_mesh_programs(mesh)
	var size := _file_size(path)
	if size > MESH_CACHE_BYTES: return
	if _meshes.has(key):
		_mesh_bytes -= int(_meshes[key].bytes)
		_meshes.erase(key)
	_idle_mesh_resident.erase(key)
	while _mesh_bytes + size > MESH_CACHE_BYTES and not _meshes.is_empty():
		var oldest: String = _meshes.keys()[0]
		_mesh_bytes -= int(_meshes[oldest].bytes)
		_meshes.erase(oldest)
		_idle_mesh_resident.erase(oldest)
	_meshes[key] = {"mesh": mesh, "bytes": size}
	_mesh_bytes += size

func _request_main(speculative: bool) -> void:
	if _main != null or _requested: return
	_main_idle_only = speculative
	_requested = ResourceLoader.load_threaded_request(MAIN_PATH, "PackedScene", not speculative) == OK

func prepare_main() -> void:
	# Promote any in-flight speculative request to the active Play request.
	_main_idle_only = false
	_cancel_lobby_warmup(false)
	_request_main(false)

func get_main() -> PackedScene:
	prepare_main()
	if _main != null: return _main
	if not _requested: return null
	while ResourceLoader.load_threaded_get_status(MAIN_PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		if _main != null: return _main
	if _main != null: return _main
	if ResourceLoader.load_threaded_get_status(MAIN_PATH) != ResourceLoader.THREAD_LOAD_LOADED:
		_requested = false
		return null
	_main = ResourceLoader.load_threaded_get(MAIN_PATH) as PackedScene
	_requested = false
	return _main

func open_main(map_result: Dictionary = {}) -> Error:
	var scene := await get_main()
	if scene == null:
		return ERR_CANT_OPEN
	_stage_map_document(map_result)
	var error := get_tree().change_scene_to_packed(scene)
	if error != OK:
		_map_handoff = {}
	return error


func _stage_map_document(map_result: Dictionary) -> void:
	_map_handoff = {}
	var document: Variant = map_result.get("map_document")
	var folder := str(map_result.get("folder", "")).strip_edges()
	var version := str(map_result.get("cloud_version_id", "")).strip_edges()
	if folder.is_empty() or not document is Dictionary or document.is_empty():
		return
	# The downloader has already verified and decoded this exact version.
	# Keep ownership for a single immediate gameplay load across the scene
	# change. Future joins read their own committed version as before.
	var stamp := _map_file_stamp(folder, version)
	if stamp.is_empty():
		return
	_map_handoff = {"folder": folder, "version": version, "stamp": stamp, "document": document, "expires": Time.get_ticks_msec() + 60_000}


func take_map_document(folder: String) -> Dictionary:
	if _map_handoff.get("folder") != folder:
		return {}
	var handoff := _map_handoff
	_map_handoff = {}
	if Time.get_ticks_msec() >= int(handoff["expires"]) or _map_file_stamp(folder, handoff["version"]) != handoff["stamp"]:
		return {}
	return handoff["document"]


func _map_file_stamp(folder: String, version: String) -> Array:
	var path := folder.path_join("map_data.json")
	var version_path := folder.path_join("version.txt")
	if not FileAccess.file_exists(version_path) or FileAccess.get_file_as_string(version_path).strip_edges() != version:
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	return [file.get_length(), FileAccess.get_modified_time(path)]
