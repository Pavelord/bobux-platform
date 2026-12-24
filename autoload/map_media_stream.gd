extends Node

# A shared ImageTexture survives material/GUI cloning. Decode off the scene
# thread, then replace its pixels once; every consumer sees the finished image.
signal texture_ready(path: String)
var _textures: Dictionary = {}
var _expected: Dictionary = {}
var _queued: Dictionary = {}
var _worker: Thread
var _working_path := ""
var _working_texture_id := 0
var _working_generation := 0
var _upload_count := 0
var _identical_skip_count := 0

func _ready() -> void:
	# Autoload Nodes do not process by default. Without this, streamed images
	# download correctly but their shared ImageTextures remain white placeholders.
	set_process(true)

static func service() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("MapMediaStream")

func expect_file(path: String) -> void:
	_expected[_key(path)] = true

func can_stream(path: String) -> bool:
	return _expected.has(_key(path)) or FileAccess.file_exists(path)

func request_texture(path: String, placeholder := Color.WHITE) -> Texture2D:
	var key := _key(path)
	if _textures.has(key):
		var existing: Variant = _textures[key]
		if existing is WeakRef: existing = existing.get_ref()
		if existing != null: return existing
		_textures.erase(key)
	if not can_stream(path): return null
	var pixels := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	pixels.fill(placeholder)
	var texture := ImageTexture.create_from_image(pixels)
	texture.set_meta("_bobux_fetch_status", 3)
	texture.set_meta("_bobux_media_generation", 0)
	_textures[key] = texture
	if FileAccess.file_exists(key): _queued[key] = true
	return texture

func file_available(path: String) -> void:
	var key := _key(path)
	_expected.erase(key)
	var texture: Variant = _textures.get(key)
	if texture is WeakRef: texture = texture.get_ref()
	if texture != null:
		texture.set_meta("_bobux_media_generation", int(texture.get_meta("_bobux_media_generation",0))+1)
		texture.set_meta("_bobux_fetch_status", 3)
		_queued[key] = true

func file_failed(path: String) -> void:
	# Audio waits until an announced download finishes. Release the pending
	# marker on failure too, so a removed or unavailable asset cannot poll forever.
	var key := _key(path)
	_expected.erase(key)
	if not FileAccess.file_exists(key):
		_queued.erase(key)
		_fail_texture(key)

func _fail_texture(key: String) -> void:
	var texture: Variant = _textures.get(key)
	if texture is WeakRef: texture = texture.get_ref()
	if texture != null:
		texture.set_meta("_bobux_media_generation", int(texture.get_meta("_bobux_media_generation",0))+1)
		texture.set_meta("_bobux_fetch_status", 1)
		_textures[key] = weakref(texture)

func _process(_delta: float) -> void:
	if _worker != null:
		if _worker.is_alive(): return
		var decoded: Dictionary = _worker.wait_to_finish()
		_worker = null
		var texture: Variant = _textures.get(_working_path)
		if texture is WeakRef: texture = texture.get_ref()
		# A newer atomic file replacement or a new texture for the same path
		# supersedes an old decode. Do not publish old pixels or status.
		if is_instance_valid(texture) and texture.get_instance_id() == _working_texture_id and int(texture.get_meta("_bobux_media_generation",0)) == _working_generation:
			var image: Variant = decoded.get("image")
			var unchanged := bool(decoded.get("unchanged",false))
			if unchanged or (image is Image and not image.is_empty()):
				if unchanged:
					_identical_skip_count += 1
				else:
					(texture as ImageTexture).set_image(image)
					_upload_count += 1
					texture.set_meta("_bobux_media_digest", str(decoded.get("digest","")))
				texture.set_meta("_bobux_fetch_status",0)
				texture_ready.emit(_working_path)
			else:
				texture.set_meta("_bobux_fetch_status",1)
			# Material consumers own completed textures; no strong cache.
			_textures[_working_path] = weakref(texture)
		_working_path = ""
		_working_texture_id = 0
	# At most one upload per frame; read/hash/decode/mipmap only on worker.
	if _queued.is_empty(): return
	for path in _queued:
		_working_path = str(path)
		break
	_queued.erase(_working_path)
	var texture: Variant = _textures.get(_working_path)
	if texture is WeakRef: texture = texture.get_ref()
	if not is_instance_valid(texture):
		_working_path = ""
		return
	_working_texture_id = texture.get_instance_id()
	_working_generation = int(texture.get_meta("_bobux_media_generation",0))
	var prior_digest := str(texture.get_meta("_bobux_media_digest",""))
	_worker = Thread.new()
	if _worker.start(_decode.bind(_working_path,prior_digest)) != OK:
		_worker = null
		_fail_texture(_working_path)
		_working_path = ""
		_working_texture_id = 0

static func _decode(path: String, prior_digest: String = "") -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty(): return {} # removed/empty asset is a normal terminal failure
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	var png := bytes.size() >= 8 and bytes.slice(0,8) == PackedByteArray([137,80,78,71,13,10,26,10])
	var jpeg := bytes.size() >= 3 and bytes[0]==255 and bytes[1]==216
	var webp := bytes.size() >= 12 and bytes.slice(8,12).get_string_from_ascii()=="WEBP"
	var digest := ""
	if png or jpeg or webp:
		# Hash exactly the bytes decoded below, never path/mtime/size alone.
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(bytes)
		digest = ctx.finish().hex_encode()
		if not prior_digest.is_empty() and prior_digest == digest:
			return {"unchanged":true,"digest":digest}
	if png: error = image.load_png_from_buffer(bytes)
	elif jpeg: error = image.load_jpg_from_buffer(bytes)
	elif webp: error = image.load_webp_from_buffer(bytes)
	else: error = image.load(path) # no byte-digest cache for separate path decode
	if error != OK: return {}
	image.generate_mipmaps()
	return {"image":image,"digest":digest}

static func _key(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()

func _exit_tree() -> void:
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
