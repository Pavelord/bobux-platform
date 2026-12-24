extends RefCounted

const Builtin := "res://addons/rbxl_importer/builtin_assets"
const Cache := "user://rbxl_assets"
const ExactExtensions := ["asset.png", "asset.jpg", "asset.jpeg", "asset.webp", "exact.png", "exact.jpg", "exact.webp"]
const PreviewExtensions := ["png", "jpg", "jpeg", "webp"]


static func uri(value: Variant) -> String:
	if value is String or value is int: return str(value).strip_edges()
	if value is Dictionary:
		for key in ["uri", "Uri", "value", "url", "path", "asset_id", "id"]:
			if value.get(key) is String and not value[key].strip_edges().is_empty():
				return value[key].strip_edges()
	return ""


static func asset_id(content: String) -> String:
	var id := content.trim_prefix("rbxassetid://")
	if id.is_valid_int() and id != "0": return id
	if content.begins_with("https://") or content.begins_with("http://"):
		id = content.get_slice("id=", 1).get_slice("&", 0)
		if id.is_valid_int() and id != "0": return id
	return ""


static func image_path(value: Variant, use_preview := false) -> String:
	var reference := uri(value)
	if reference.is_empty(): return ""
	if reference.begins_with("rbxasset://"):
		var relative := reference.trim_prefix("rbxasset://")
		if relative.to_lower() == "textures/face.png": return "res://assets/avatar/default_face.png"
		if relative.split("/").has(".."): return ""
		var bundled := Builtin.path_join(relative)
		return bundled if _available(bundled) else ""
	if reference.begins_with("res://") or reference.begins_with("user://"):
		return reference if _available(reference) else ""
	var normalized := reference.replace("\\", "/").simplify_path()
	var user_folder := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/") + "/"
	if normalized.begins_with(user_folder):
		return normalized if _available(normalized) else ""
	var id := asset_id(reference)
	if id.is_empty(): return ""
	var extensions := ExactExtensions + PreviewExtensions if use_preview else ExactExtensions
	for extension in extensions:
		for base in [Builtin, Cache, preload("res://addons/rbxl_importer_v2/studio_cache.gd").LOCAL_ASSETS]:
			var candidate: String = base.path_join(id+"."+extension)
			if _available(candidate): return candidate
	return ""


static func image(path: String) -> Texture2D:
	if path.is_empty(): return null
	if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	var media := _media()
	return media.request_texture(path) if media != null else null


static func _available(path: String) -> bool:
	var media := _media()
	return ResourceLoader.exists(path, "Texture2D") or (media.can_stream(path) if media != null else FileAccess.file_exists(path))


static func _media() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("MapMediaStream") if tree != null else null
