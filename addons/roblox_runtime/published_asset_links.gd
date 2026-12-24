extends RefCounted
## Recover media links from the established per-map storage directory in old
## publications. Only relative, traversal-free authored content is considered.
static func restore(data: Dictionary, external_url: String) -> bool:
	var marker := external_url.find("/map_data/")
	if marker < 0: return false
	var base := external_url.substr(0, marker)
	var urls: Dictionary = data.get("mode_asset_urls", {}).duplicate()
	var blobs: Dictionary = data.mode_asset_blobs if data.get("mode_asset_blobs") is Dictionary else {}
	var previous := urls.size()
	var manifest: Dictionary = data.get("roblox_manifest", {})
	var names := {}
	for section in ["instances", "gui", "tools", "storage_libraries"]:
		for entry in manifest.get(section, []):
			for key in preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").CONTENT_KEYS:
				var value: Variant = entry.get("properties", {}).get(key, "")
				if value is String and not value.is_empty(): names[value] = true
	for block in data.get("blocks", []):
		for key in ["bobux_mesh_resource_asset", "roblox_mesh_json_asset", "roblox_texture_asset_file"]:
			var value: String = str(block.get(key, ""))
			if not value.is_empty(): names[value] = true
	for file in names:
		# Generated inline geometry has no standalone object in storage.
		# Leave existing URLs and legacy fallback names untouched.
		if file.begins_with("geometry_") and blobs.get(file) is String and not blobs[file].is_empty(): continue
		if urls.has(file) or file.contains(":") or file.begins_with("/") or file.contains("\\") or ".." in file.split("/"): continue
		if file.get_extension().to_lower() not in ["png","jpg","jpeg","webp","json","mesh","res","tres","ogg","mp3","wav"]: continue
		var encoded: PackedStringArray = []
		for segment in file.split("/"): encoded.append(segment.uri_encode())
		urls[file] = base + "/" + "/".join(encoded)
	if urls.size() == previous: return false
	data["mode_asset_urls"] = urls
	return true

## Recognize only Studio's generated, content-addressed public map files.
## Old publications, non-map buckets and arbitrary URLs keep their behavior.
static func bxms_name_digest(name: String) -> String:
	if not name.begins_with("bxms_") or not name.ends_with(".mesh.bxms"):
		return ""
	var digest := name.trim_prefix("bxms_").trim_suffix(".mesh.bxms")
	if digest.length() != 64: return ""
	for c in digest:
		if not c in "0123456789abcdef": return ""
	return digest

static func bxms_url_digest(url: String) -> String:
	var marker := "/storage/v1/object/public/map-assets/"
	if marker not in url or url.contains("?") or url.contains("#") or url.contains("%"): return ""
	var segments := url.get_slice(marker, 1).split("/")
	if segments.size() != 3: return ""
	for i in range(2):
		if segments[i].is_empty() or segments[i].length() > 191: return ""
		for c in segments[i]:
			if not c in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-": return ""
	return bxms_name_digest(segments[2])

static func media_digest(url: String) -> String:
	var typed := bxms_url_digest(url)
	if not typed.is_empty(): return typed
	if "/storage/v1/object/public/map-assets/" not in url: return ""
	var name := url.get_file().get_basename().to_lower()
	for prefix in ["studio-", "icon-", "thumbnail-"]:
		if name.begins_with(prefix):
			var digest := name.trim_prefix(prefix)
			if digest.length() == 64 and digest.is_valid_hex_number(false) and digest[0] not in ["-", "+"]:
				return digest
	return ""

# Run off the main thread once per release. A non-empty file alone does not
# mean that it belongs to this revision: filenames are stable across edits.
static func changed_media(entries: Array[Dictionary]) -> Array[Dictionary]:
	var changed: Array[Dictionary] = []
	for entry in entries:
		var typed := bxms_name_digest(str(entry.target).get_file())
		if (not valid_bxms_file(str(entry.target), typed) if not typed.is_empty() else FileAccess.get_sha256(entry.target) != entry.digest): changed.append(entry)
	return changed

static func valid_bxms_file(path: String, expected: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 132 or file.get_length() > 24 * 1024 * 1024: return false
	var magic := file.get_buffer(4)
	var version := file.get_32()
	if magic.get_string_from_ascii() != "BXMS" or version not in [1, 2, 3] or (version == 2 and file.get_length() < 148) or (version == 3 and file.get_length() < 300): return false
	var surfaces := file.get_32()
	file.close()
	return surfaces >= (2 if version == 3 else 1) and surfaces <= 64 and FileAccess.get_sha256(path) == expected
