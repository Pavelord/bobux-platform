extends RefCounted
## Lazy, bounded asset resources shared by actors and social portraits.
## Nodes/poses/morph values remain instance-local. Cached asset Mesh/Texture and
## immutable materials are shared; actor FX materials are created by controllers.
const MAX_CACHED_SCENES := 3
const MAX_ERROR_RECORDS := 8
static var _cache: Dictionary = {}
static var _in_flight: Dictionary = {}
static var _errors: Dictionary = {}
static var _serial := 0
static var _cache_hits := 0
static var _coalesced_requests := 0
static var _raw_parses := 0
static var _imported_loads := 0
static var _evictions := 0

static func request_scene(path: String, tree: SceneTree) -> PackedScene:
	var key := path.simplify_path()
	if not key.begins_with("res://") and not key.begins_with("user://"):
		_record_error(key,"Skeletal assets must use a res:// or user:// path")
		return null
	var stamp := _source_stamp(key)
	var source_changed := false
	if _cache.has(key):
		var cached: Dictionary = _cache[key]
		if cached.stamp == stamp:
			_serial += 1
			cached.used = _serial
			_cache_hits += 1
			return cached.scene as PackedScene
		_cache.erase(key)
		source_changed = true
	if _in_flight.has(key):
		_coalesced_requests += 1
		var pending: Dictionary = _in_flight[key]
		while not pending.done:
			if not is_instance_valid(tree): return null
			await tree.process_frame
		return pending.scene as PackedScene
	if not is_instance_valid(tree):
		_record_error(key,"Skeletal asset request has no active SceneTree")
		return null
	var job := {"done":false,"scene":null,"error":""}
	_in_flight[key] = job
	# Coalesce calls issued while a page creates several portraits in one frame.
	# No model loading or HTTP occurs merely by preloading this module.
	await tree.process_frame
	if not is_instance_valid(tree):
		_finish_request(key,stamp,job,null,"SceneTree closed before loading the skeletal asset")
		return null
	var scene: PackedScene = null
	var extension := key.get_extension().to_lower()
	var is_gltf := extension in ["glb","gltf"]
	# Exported games use imported resources even when the source file is omitted
	# from the PCK. In an editor checkout a raw GLB may precede its .import file.
	var use_import := not is_gltf or not OS.has_feature("editor") or FileAccess.file_exists(key+".import")
	if use_import and ResourceLoader.exists(key,"PackedScene"):
		var request := ResourceLoader.load_threaded_request(key,"PackedScene",false,ResourceLoader.CACHE_MODE_REPLACE if source_changed else ResourceLoader.CACHE_MODE_REUSE)
		if request == OK:
			_imported_loads += 1
			var status := ResourceLoader.load_threaded_get_status(key)
			while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
				if not is_instance_valid(tree):
					_finish_request(key,stamp,job,null,"SceneTree closed while loading the skeletal asset")
					return null
				status = ResourceLoader.load_threaded_get_status(key)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				scene = ResourceLoader.load_threaded_get(key) as PackedScene
	if scene == null and is_gltf and FileAccess.file_exists(key):
		_raw_parses += 1
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var import_error := document.append_from_file(key,state)
		if import_error == OK:
			var prototype := document.generate_scene(state)
			if prototype != null:
				# PackedScene stores only owned descendants. Own every authored
				# child, including bones' attachment markers and AnimationPlayer.
				_assign_owners(prototype,prototype)
				var packed := PackedScene.new()
				var pack_error := packed.pack(prototype)
				prototype.free()
				if pack_error == OK: scene = packed
	var error := "" if scene != null else "Skeletal scene could not be loaded: "+key
	_finish_request(key,stamp,job,scene,error)
	return scene

static func error_for(path: String) -> String:
	return str(_errors.get(path.simplify_path(),""))

static func clear_cache() -> bool:
	# Callers holding a PackedScene or instantiated actor keep their resources.
	# Never invalidate pending waiters while a shared request is completing.
	if not _in_flight.is_empty(): return false
	_cache.clear()
	_errors.clear()
	return true

static func diagnostics() -> Dictionary:
	return {"cached_scenes":_cache.size(),"capacity":MAX_CACHED_SCENES,
		"pending_requests":_in_flight.size(),"cache_hits":_cache_hits,
		"coalesced_requests":_coalesced_requests,"raw_parses":_raw_parses,
		"imported_loads":_imported_loads,"evictions":_evictions,
		"paths":_cache.keys(),"errors":_errors.duplicate(true)}

static func _source_stamp(path: String) -> int:
	return FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0

static func _assign_owners(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		_assign_owners(child,owner_root)

static func _record_error(path: String, message: String) -> void:
	_errors.erase(path)
	_errors[path] = message
	while _errors.size() > MAX_ERROR_RECORDS: _errors.erase(_errors.keys()[0])

static func _finish_request(path: String, stamp: int, job: Dictionary, scene: PackedScene, error: String) -> void:
	if scene != null:
		_serial += 1
		_cache[path] = {"scene":scene,"stamp":stamp,"used":_serial}
		_errors.erase(path)
		while _cache.size() > MAX_CACHED_SCENES:
			var oldest := ""
			var age := _serial+1
			for candidate in _cache:
				if int(_cache[candidate].used) < age:
					oldest = candidate
					age = int(_cache[candidate].used)
			_cache.erase(oldest)
			_evictions += 1
	else:
		_record_error(path,error)
	job.scene = scene
	job.error = error
	job.done = true
	_in_flight.erase(path)
