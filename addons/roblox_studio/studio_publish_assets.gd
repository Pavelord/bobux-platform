extends RefCounted
## Pure map manifest collection, independent from cloud transport.
const ManifestAssets := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
const TextureAssets := preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
const STORAGE_TYPES := ["png", "jpg", "jpeg", "webp", "ogg", "wav", "mp3", "glb", "json"]
const JSON_LIMIT := 128 * 1024 * 1024
const MEDIA_LIMIT := 24 * 1024 * 1024

static func collect(payload: Dictionary, playlist: Array, folder: String = "") -> Array[String]:
	var result: Array[String] = []
	var manifest: Dictionary = payload.get("roblox_manifest", {}) if payload.get("roblox_manifest") is Dictionary else {}
	for section in ["instances", "tools", "gui", "storage_libraries"]:
		if not manifest.get(section) is Array: continue
		for entry in manifest[section]:
			if not entry is Dictionary or not entry.get("properties") is Dictionary: continue
			for key in ManifestAssets.CONTENT_KEYS:
				_append(result, TextureAssets.uri(entry.properties.get(key)))
	if payload.get("mode_settings") is Dictionary:
		_append(result, str(payload.mode_settings.get("skybox_file", "")))
	for file_variant in playlist:
		_append(result, str(file_variant).strip_edges())
	var runtime_objects: Array = payload.get("runtime_objects", []) if payload.get("runtime_objects", []) is Array else []
	for object_variant in runtime_objects:
		if not (object_variant is Dictionary):
			continue
		var data: Dictionary = object_variant
		for key in ["file", "resolved_path", "path"]:
			_append(result, str(data.get(key, "")).strip_edges())
	var blocks: Array = payload.get("blocks", []) if payload.get("blocks", []) is Array else []
	for block_variant in blocks:
		if not (block_variant is Dictionary):
			continue
		var block_data: Dictionary = block_variant
		for key in ["bobux_mesh_resource_asset", "roblox_mesh_json_asset", "roblox_texture_asset_file"]:
			_append(result, str(block_data.get(key, "")).strip_edges())
	# The importer can introduce additional SurfaceAppearance, GUI, skybox,
	# animation and mesh resources without placing them in the three legacy
	# block fields above. The map folder is the publication boundary, so include
	# every supported asset actually stored there. This keeps the cloud package
	# complete as the import format grows.
	if not folder.strip_edges().is_empty():
		_scan(result, folder)
	return result

static func missing_visuals(payload: Dictionary, folder: String) -> Array[String]:
	var missing: Array[String] = []
	var manifest: Dictionary = payload.get("roblox_manifest", {}) if payload.get("roblox_manifest", {}) is Dictionary else {}
	var visual_content_keys := ["Image", "Texture", "TextureID", "TextureId", "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap"]
	for section in ["instances", "tools", "gui", "storage_libraries"]:
		var entries: Array = manifest.get(section, []) if manifest.get(section, []) is Array else []
		for entry_variant in entries:
			if not (entry_variant is Dictionary):
				continue
			var entry: Dictionary = entry_variant
			var properties: Dictionary = entry.get("properties", {}) if entry.get("properties", {}) is Dictionary else {}
			for property_name in visual_content_keys:
				var value: String = TextureAssets.uri(properties.get(property_name)).strip_edges()
				if value.is_empty():
					continue
				var bundled_name := value.get_file() if value.contains(":") or value.is_absolute_path() else value
				if not FileAccess.file_exists(folder.path_join(bundled_name)):
					missing.append("%s.%s (ref %s)" % [str(entry.get("class", "Instance")), property_name, str(entry.get("ref", "?"))])
	return missing

static func _append(result: Array[String], value: String) -> void:
	value = value.strip_edges()
	if value.is_empty():
		return
	if ManifestAssets.is_asset_reference(value):
		return
	if value.begins_with("res://") or value.begins_with("user://") or value.find(":") == 1:
		value = value.get_file()
	value = value.replace("\\", "/")
	while value.begins_with("./"):
		value = value.substr(2)
	if value.contains("../") or value.begins_with("/"):
		value = value.get_file()
	# Old saves prefixed failed web downloads with user://<map>/ or ./.
	# Re-check after stripping that obsolete local prefix, not only before it.
	if ManifestAssets.is_asset_reference(value):
		return
	if value.is_empty() or result.has(value) or value.get_file().to_lower() in ["meta.json", "map_data.json", "icon.png", "thumbnail.png"]:
		return
	result.append(value)

static func _scan(result: Array[String], folder: String, relative_folder: String = "") -> void:
	var scan_path := folder if relative_folder.is_empty() else folder.path_join(relative_folder)
	var directory := DirAccess.open(scan_path)
	if directory == null:
		return
	directory.list_dir_begin()
	while true:
		var entry := directory.get_next()
		if entry.is_empty():
			break
		if entry.begins_with(".") or directory.is_link(entry):
			continue
		var relative_path := entry if relative_folder.is_empty() else relative_folder.path_join(entry)
		if directory.current_is_dir():
			_scan(result, folder, relative_path)
			continue
		if _publishable(relative_path):
			_append(result, relative_path)
	directory.list_dir_end()

static func _publishable(relative_path: String) -> bool:
	var file_name := relative_path.get_file().to_lower()
	if file_name in ["map_data.json", "meta.json", "icon.png", "thumbnail.png"]:
		return false
	return relative_path.get_extension().to_lower() in [
		"png", "jpg", "jpeg", "webp", "bmp", "tga", "svg", "dds", "ktx",
		"ogg", "mp3", "wav",
		"json", "mesh", "res", "tres", "glb", "gltf", "fbx", "obj",
		"lua", "luau"
	]

static func file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var length: int = file.get_length()
	file.close()
	return length

# Resolve each path inside the place folder. Never follow a symlink/junction
# into another project, and reject reserved or hidden path components.
static func validate_file(folder: String, relative_path: String) -> String:
	if relative_path.is_empty() or relative_path.is_absolute_path() or ":" in relative_path or "\\" in relative_path:
		return "invalid local path"
	var parent := folder
	for segment in relative_path.split("/"):
		if segment.is_empty() or segment.begins_with("."): return "invalid local path"
		var directory := DirAccess.open(parent)
		if directory == null: return "parent folder not found"
		if directory.is_link(segment): return "linked files cannot be published"
		parent = parent.path_join(segment)
	var ext := relative_path.get_extension().to_lower()
	if ext not in STORAGE_TYPES: return "format .%s is not accepted by Bobux storage" % ext
	var bytes := file_size(parent)
	if bytes <= 0: return "file is missing or empty"
	var limit := JSON_LIMIT if ext == "json" else MEDIA_LIMIT
	if bytes > limit: return "file exceeds the %d MiB storage limit" % (limit >> 20)
	if ext != "json" and not _matches_type(parent, ext):
		return "the file header does not match .%s; re-import this file" % ext
	return ""

# Match Bobux storage's allow-list before sending even the first file.
static func _matches_type(path: String, extension: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var header := file.get_buffer(mini(12, file.get_length()))
	file.close()
	match extension:
		"png": return header.slice(0, 8) == PackedByteArray([137,80,78,71,13,10,26,10])
		"jpg", "jpeg": return header.slice(0, 3) == PackedByteArray([255,216,255])
		"webp", "wav":
			var signature := "WAVE" if extension == "wav" else "WEBP"
			return header.size() == 12 and header.slice(0, 4) == "RIFF".to_ascii_buffer() and header.slice(8, 12) == signature.to_ascii_buffer()
		"mp3": return header.slice(0, 3) == "ID3".to_ascii_buffer() or (header.size() >= 2 and header[0] == 255 and (header[1] & 224) == 224)
		"ogg": return header.slice(0, 4) == "OggS".to_ascii_buffer()
		"glb": return header.slice(0, 4) == "glTF".to_ascii_buffer()
	return false
