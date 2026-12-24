extends RefCounted
## A user-selected raster is a snapshot of bytes, not a path for a place to
## reopen. Keep original encoding/alpha, including for repeated Save As.
const Headers := preload("res://addons/roblox_studio/terrain_heightmap.gd")
const Cache := preload("res://addons/roblox_studio/toolbox_cache.gd")
const MAX_BYTES := 24 * 1024 * 1024
const MAX_SIDE := 4096
const EXTENSIONS := ["png", "jpg", "jpeg", "webp"]
const PREFIX := "bobux_image_v1_"
const FOLDER := "user://studio_images"


static func local_path(path: String) -> bool:
	# Do this before FileAccess.file_exists or simplify_path, which can turn
	# a UNC prefix into an ordinary slash. No URL, device, ADS or linked file.
	path = path.replace("\\", "/")
	if path.begins_with("user://"):
		if ".." in path.split("/"): return false
		path = ProjectSettings.globalize_path(path).replace("\\", "/")
	if not path.is_absolute_path() or path.begins_with("//"):
		return false
	var base := "/"
	if OS.get_name() == "Windows":
		if path.length() < 4 or path[1] != ":" or path[2] != "/" or path[0].to_lower() not in "abcdefghijklmnopqrstuvwxyz":
			return false
		base = path.left(3)
	elif not path.begins_with("/"):
		return false
	for segment in path.substr(base.length()).split("/"):
		if segment in ["", ".", ".."] or ":" in segment or segment.ends_with(" ") or segment.ends_with("."):
			return false
		if OS.get_name() == "Windows":
			var stem := segment.get_slice(".", 0).strip_edges().to_upper()
			if stem in ["CON", "NUL", "AUX", "PRN", "CONIN$", "CONOUT$"] or \
					(stem.length() == 4 and stem.left(3) in ["COM", "LPT"] and stem[3].is_valid_int()):
				return false
		var parent := DirAccess.open(base)
		if parent == null or parent.is_link(segment):
			return false
		base = base.path_join(segment)
	return true


static func read(path: String, byte_limit := MAX_BYTES) -> Dictionary:
	if path.begins_with("res://"):
		# Only pre-imported project art (including bundled SVG icons), never
		# ResourceLoader on a selected file or location read out of a map.
		if not path.get_extension().to_lower() in EXTENSIONS + ["svg"] or ".." in path.split("/") or not ResourceLoader.exists(path, "Texture2D"):
			return {"error": "Unsupported built-in image."}
		var texture := load(path) as Texture2D
		if texture == null or texture.get_width() > MAX_SIDE or texture.get_height() > MAX_SIDE:
			return {"error": "Built-in image is unavailable or too large."}
		var art := texture.get_image()
		if art == null or art.is_empty() or (art.is_compressed() and art.decompress() != OK):
			return {"error": "Could not read the built-in image."}
		return {"image": art, "resource": path, "texture": texture, "ext": "png"}
	var ext := path.get_extension().to_lower()
	if ext not in EXTENSIONS or not local_path(path):
		return {"error": "Choose a local PNG, JPEG or WebP file (not a link)."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Cannot open the selected image."}
	var length := file.get_length()
	if length < 24 or length > mini(byte_limit, MAX_BYTES):
		file.close()
		return {"error": "Invalid image or larger than 24 MiB."}
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length:
		return {"error": "Could not read the entire image."}
	var size := Vector2i.ZERO
	match ext:
		"png": size = Headers._png_dimensions(bytes)
		"jpg", "jpeg": size = Headers._jpeg_dimensions(bytes)
		"webp": size = _webp_dimensions(bytes)
	if size.x <= 0 or size.y <= 0:
		return {"error": "Invalid image header or unsupported format. Use a still PNG, JPEG or WebP."}
	if size.x > MAX_SIDE or size.y > MAX_SIDE:
		return {"error": "Maximum image size: 4096 × 4096."}
	var image := Image.new()
	var result := ERR_FILE_UNRECOGNIZED
	match ext:
		"png": result = image.load_png_from_buffer(bytes)
		"jpg", "jpeg": result = image.load_jpg_from_buffer(bytes)
		"webp": result = image.load_webp_from_buffer(bytes)
	if result != OK or image.is_empty() or image.get_size() != size:
		return {"error": "Could not decode the selected image."}
	return {"image": image, "bytes": bytes, "ext": ext}


static func _webp_dimensions(bytes: PackedByteArray) -> Vector2i:
	# VP8X canvas and the actual VP8(L) frame must agree before allocating
	# pixels. See developers.google.com/speed/webp/docs/riff_container.
	if bytes.size() < 24 or bytes.slice(0, 4) != "RIFF".to_ascii_buffer() or bytes.slice(8, 12) != "WEBP".to_ascii_buffer() or bytes.decode_u32(4) != bytes.size() - 8:
		return Vector2i.ZERO
	var i := 12
	var canvas := Vector2i.ZERO
	var frame := Vector2i.ZERO
	for chunk in 128:
		if i + 8 > bytes.size():
			break
		var kind := bytes.slice(i, i + 4).get_string_from_ascii()
		var length := bytes.decode_u32(i + 4)
		i += 8
		if i + length > bytes.size() or kind in ["ANIM", "ANMF"]:
			return Vector2i.ZERO
		match kind:
			"VP8X":
				if chunk != 0 or length != 10 or (bytes[i] & 2) != 0: return Vector2i.ZERO
				canvas.x = 1 + bytes.decode_u16(i + 4) + (bytes[i + 6] << 16)
				canvas.y = 1 + bytes.decode_u16(i + 7) + (bytes[i + 9] << 16)
			"VP8L":
				if length < 5 or bytes[i] != 0x2f or frame != Vector2i.ZERO: return Vector2i.ZERO
				var bits := bytes.decode_u32(i + 1)
				frame = Vector2i((bits & 16383) + 1, ((bits >> 14) & 16383) + 1)
			"VP8 ":
				if length < 10 or frame != Vector2i.ZERO or bytes.slice(i + 3, i + 6).hex_encode() != "9d012a": return Vector2i.ZERO
				frame = Vector2i(bytes.decode_u16(i + 6) & 16383, bytes.decode_u16(i + 8) & 16383)
		i += length + (length & 1)
	if i != bytes.size() or (canvas != Vector2i.ZERO and frame != canvas):
		return Vector2i.ZERO
	return frame


static func cache(snapshot: Dictionary) -> String:
	var data: PackedByteArray
	if snapshot.has("resource"):
		data = snapshot.image.save_png_to_buffer()
	else:
		data = snapshot.bytes
	if data.is_empty() or data.size() > MAX_BYTES or snapshot.ext not in EXTENSIONS:
		return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	var digest := hash.finish().hex_encode()
	var path := FOLDER.path_join(PREFIX + digest + "." + str(snapshot.ext))
	if not local_path(FOLDER) or Cache._ensure_folder(FOLDER) != OK or not local_path(path):
		return ""
	if FileAccess.file_exists(path):
		return path if _matches(path, digest) else ""
	return path if Cache.write_file(path, data, digest) == OK else ""


static func _matches(path: String, digest: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return false
	file.close()
	return FileAccess.get_sha256(path) == digest


static func marker(content: String) -> String:
	var leaf := content.get_file()
	if not leaf.begins_with(PREFIX) or leaf.get_extension() not in EXTENSIONS:
		return ""
	var digest := leaf.get_basename().trim_prefix(PREFIX)
	return leaf if Cache.valid_hash(digest) else ""


static func bundle(content: String, folder: String, current: String) -> bool:
	# A matching leaf never authorizes reading an arbitrary parent path.
	# Sources are the explicit picker cache or the already-open place only.
	var leaf := marker(content)
	if leaf.is_empty(): return false
	var digest := leaf.get_basename().trim_prefix(PREFIX)
	var target := folder.path_join(leaf)
	if not local_path(target): return false
	if FileAccess.file_exists(target):
		return _matches(target, digest)
	for root in [current, FOLDER]:
		if root.is_empty(): continue
		var src: String = root.path_join(leaf)
		if content != leaf and content != src and content != ProjectSettings.globalize_path(src):
			continue
		if not local_path(src) or not _matches(src, digest): continue
		var temp := target + "." + str(OS.get_process_id()) + "." + str(Time.get_ticks_usec()) + ".part"
		if not local_path(temp) or FileAccess.file_exists(temp): return false
		if DirAccess.copy_absolute(src, temp) != OK: return false
		if _matches(temp, digest) and not FileAccess.file_exists(target) and DirAccess.rename_absolute(temp, target) == OK:
			return true
		DirAccess.remove_absolute(temp)
		return false
	return false
