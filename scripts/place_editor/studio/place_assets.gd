extends "res://scripts/place_editor/studio/controller.gd"

const AssetPaths := preload("res://addons/rbxl_importer_v2/import_asset_paths.gd")
const AssetPolicy := preload("res://addons/rbxl_importer_v2/import_asset_policy.gd")
const StudioImage := preload("res://addons/roblox_studio/studio_image_file.gd")

func _collect_mode_settings_for_save(folder: String) -> Dictionary:
	var settings: Dictionary = host._get_default_mode_settings()
	settings.merge(host._authored_mode.duplicate(true), true)
	var music_volume_percent := host.studio_music_volume * 100.0
	settings["music_volume"] = clampf(float(music_volume_percent) / 100.0, 0.0, 1.0)
	settings["music_toggle_enabled"] = host.studio_music_toggle_enabled
	settings["music_playlist"] = _store_mode_playlist_files(host.current_music_source_paths, folder)
	settings["roblox_sound_playlist_policy"] = 2
	settings["skybox_file"] = _store_mode_asset_file(host.current_sky_source_path, folder, State.MODE_SKY_FILE_BASENAME)
	settings["roblox_sound_assets"] = host.current_imported_sound_assets.duplicate(true)
	if not host.current_roblox_environment_settings.is_empty():
		settings["roblox_environment"] = host.current_roblox_environment_settings.duplicate(true)
	return settings

func _store_mode_playlist_files(source_paths: Array[String], folder: String) -> Array[String]:
	var stored_files: Array[String] = []
	for i in range(source_paths.size()):
		var stored_file := _store_mode_asset_file(source_paths[i], folder, "%s_%02d" % [State.MODE_MUSIC_FILE_BASENAME, i + 1])
		if not stored_file.is_empty():
			stored_files.append(stored_file)
	return stored_files

func _store_mode_asset_file(source_path: String, folder: String, target_basename: String) -> String:
	var resolved_source := _resolve_existing_file_path_for_folder(source_path, folder)
	if resolved_source.is_empty():
		return ""
	var extension := resolved_source.get_extension().to_lower()
	if extension.is_empty():
		return ""
	var destination_path := folder + "/" + target_basename + "." + extension
	if ProjectSettings.globalize_path(resolved_source).simplify_path().nocasecmp_to(ProjectSettings.globalize_path(destination_path).simplify_path()) == 0:
		return destination_path.get_file()
	var source_file := FileAccess.open(resolved_source, FileAccess.READ)
	if source_file == null:
		return ""
	var data := source_file.get_buffer(source_file.get_length())
	source_file.close()
	var target_file := FileAccess.open(destination_path, FileAccess.WRITE)
	if target_file == null:
		return ""
	target_file.store_buffer(data)
	target_file.close()
	return destination_path.get_file()

func _resolve_existing_file_path_for_folder(path: String, folder: String) -> String:
	if path.is_empty(): return ""
	var resolved_path := _resolve_existing_file_path(path)
	if not resolved_path.is_empty():
		return resolved_path
	if not folder.is_empty():
		var folder_path := folder.path_join(path)
		if FileAccess.file_exists(folder_path):
			return folder_path
	return ""

func _resolve_existing_file_path(path: String) -> String:
	if path.is_empty():
		return ""
	var candidate_paths: Array[String] = [path]
	var global_path := ProjectSettings.globalize_path(path)
	if global_path != path:
		candidate_paths.append(global_path)
	for candidate in candidate_paths:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""

func _store_runtime_object_asset_files(objects: Array[Dictionary], folder: String) -> bool:
	var stored_by_source: Dictionary = {}
	var sound_index: int = 1
	var texture_index: int = 1
	for object_index in range(objects.size()):
		var data: Dictionary = objects[object_index]
		var runtime_class := str(data.get("class", ""))
		match runtime_class:
			"Sound":
				var source_path := _runtime_object_asset_source_path(data, folder)
				if source_path.is_empty():
					continue
				var stored_file := str(stored_by_source.get(source_path, "")).strip_edges()
				if stored_file.is_empty():
					stored_file = _store_mode_asset_file(source_path, folder, "rbxl_sound_%02d" % sound_index)
					if stored_file.is_empty():
						continue
					stored_by_source[source_path] = stored_file
					sound_index += 1
				data["file"] = stored_file
				data["resolved_path"] = stored_file
				data["path"] = stored_file
			"Decal", "Texture":
				# Only new, picker-authored snapshots have a content-addressed
				# leaf. Never renumber or overwrite them when layers reorder.
				var texture := str(data.get("texture", ""))
				var leaf := StudioImage.marker(texture)
				if not leaf.is_empty():
					if not stored_by_source.has(leaf):
						if not StudioImage.bundle(texture, folder, host.current_map_folder):
							return false
						stored_by_source[leaf] = leaf
					for key in ["file", "resolved_path", "path", "texture"]:
						data[key] = leaf
					if data.get("properties") is Dictionary:
						data["properties"]["Texture"] = leaf
					continue
				var source_path := _runtime_object_asset_source_path(data, folder)
				if source_path.is_empty():
					continue
				var stored_file := str(stored_by_source.get(source_path, "")).strip_edges()
				if stored_file.is_empty():
					stored_file = _store_mode_asset_file(source_path, folder, "rbxl_texture_%02d" % texture_index)
					if stored_file.is_empty():
						continue
					stored_by_source[source_path] = stored_file
					texture_index += 1
				data["file"] = stored_file
				data["resolved_path"] = stored_file
				data["path"] = stored_file
			_:
				continue
		if object_index > 0 and object_index % 128 == 0:
			await host.get_tree().process_frame
	return true

func _store_manifest_asset_files(manifest: Dictionary, folder: String) -> bool:
	var stored := {}
	var importer := State.RbxlRuntimeImporterV2.new()
	var lookups := AssetPaths.new()
	lookups.begin()
	var assets := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
	var textures := preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
	for section in ["instances", "tools", "gui", "storage_libraries"]:
		for entry in manifest.get(section, []):
			var props: Dictionary = entry.get("properties", {})
			var klass: String = str(entry.get("class", ""))
			for key in assets.CONTENT_KEYS:
				if not props.has(key): continue
				# An arbitrary string property named like an asset is not a trusted
				# file selection. Preserve it as data without opening it.
				if manifest.has("blocked_asset_fields") and key.to_lower() not in AssetPolicy.FIELDS.get(klass, []):
					continue
				var content: String = textures.uri(props.get(key))
				if content.is_empty(): continue
				if (klass in ["Decal", "Texture"] and key == "Texture") or (klass in ["ImageLabel", "ImageButton"] and key == "Image"):
					var leaf := StudioImage.marker(content)
					if not leaf.is_empty():
						if not stored.has(leaf):
							if not StudioImage.bundle(content, folder, host.current_map_folder): return false
							stored[leaf] = leaf
						assets.bundle_content(props, key, leaf)
						continue
				var kind := "texture"
				if key in ["MeshId", "MeshID"]: kind = "mesh"
				elif key == "SoundId": kind = "sound"
				elif entry.get("class") == "SurfaceAppearance": kind = "surface"
				elif key == "BobuxMeshResource": kind = "local"
				var source := lookups.resolve(kind, content, _manifest_asset_path.bind(folder, kind, importer))
				if source.is_empty(): continue
				if not stored.has(source):
					stored[source] = _store_mode_asset_file(source, folder, "manifest_asset_%04d" % stored.size())
				if not str(stored[source]).is_empty(): assets.bundle_content(props, key, stored[source])
	return true

func _manifest_asset_path(content: String, folder: String, kind: String, importer: State.RbxlRuntimeImporterV2) -> String:
	var id := AssetPolicy.asset_id(content)
	if id.is_empty() and not content.to_lower().begins_with("rbxasset://") and not preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").is_asset_reference(content):
		# Explicit authoring paths still take priority. A V2 source cannot
		# supply one: its active fields were filtered during manifest creation.
		var source := _resolve_existing_file_path_for_folder(content, folder)
		if source.is_empty(): source = _resolve_existing_file_path_for_folder(content, host.current_map_folder)
		if not source.is_empty(): return source
	match kind:
		"mesh": return importer._find_cached_mesh_json_asset(id)
		"sound": return importer._resolve_sound_content_to_local_path(content)
		"surface": return preload("res://addons/roblox_runtime/roblox_texture_assets.gd").image_path(content)
		"texture": return importer._resolve_texture_content_to_local_path(content)
	return ""

func _store_block_asset_files(blocks: Array, folder: String, profile: RefCounted = null) -> void:
	# A save, including an import recovery checkpoint, sees one asset cache.
	# Explicit files still take precedence over a previously seen numeric ID.
	var lookups := AssetPaths.new()
	lookups.begin()
	var stored_by_source: Dictionary = {}
	var mesh_index: int = 1
	var texture_index: int = 1
	if profile != null:
		profile.begin_loop(blocks.size())
	for block_index in range(blocks.size()):
		var block_variant: Variant = blocks[block_index]
		if not (block_variant is Dictionary):
			continue
		var data: Dictionary = block_variant
		var bobux_mesh_source := _resolve_existing_file_path_for_folder(str(data.get("bobux_mesh_resource_asset", "")), folder)
		if not bobux_mesh_source.is_empty():
			var stored_bobux_mesh := str(stored_by_source.get(bobux_mesh_source, "")).strip_edges()
			if stored_bobux_mesh.is_empty():
				var same_folder := ProjectSettings.globalize_path(bobux_mesh_source.get_base_dir()).simplify_path().nocasecmp_to(ProjectSettings.globalize_path(folder).simplify_path()) == 0
				var basename := bobux_mesh_source.get_file().get_basename() if same_folder else "bobux_model_mesh_" + FileAccess.get_sha256(bobux_mesh_source)
				stored_bobux_mesh = _store_mode_asset_file(bobux_mesh_source, folder, basename)
				if not stored_bobux_mesh.is_empty():
					stored_by_source[bobux_mesh_source] = stored_bobux_mesh
			if not stored_bobux_mesh.is_empty():
				data["bobux_mesh_resource_asset"] = stored_bobux_mesh
		var details: Variant = data.get(State.AuthoredPartDetails.KEY)
		if details is Dictionary:
			for extra: Variant in details.get("decoration", []):
				if extra is Dictionary and extra.get("class") == "AmbientSound":
					var source := _resolve_existing_file_path_for_folder(str(extra.get("file", "")), folder)
					if not source.is_empty():
						var stored := _store_mode_asset_file(source, folder, source.get_file().get_basename())
						if not stored.is_empty():
							extra["file"] = stored
		var mesh_source := _block_mesh_asset_source_path(data, folder, lookups)
		if not mesh_source.is_empty():
			var stored_mesh := str(stored_by_source.get(mesh_source, "")).strip_edges()
			if stored_mesh.is_empty():
				stored_mesh = _store_mode_asset_file(mesh_source, folder, "rbxl_mesh_%02d" % mesh_index)
				if not stored_mesh.is_empty():
					stored_by_source[mesh_source] = stored_mesh
					mesh_index += 1
			if not stored_mesh.is_empty():
				data["roblox_mesh_json_asset"] = stored_mesh
		var texture_source := _block_texture_asset_source_path(data, folder, lookups)
		if not texture_source.is_empty():
			var stored_texture := str(stored_by_source.get(texture_source, "")).strip_edges()
			if stored_texture.is_empty():
				stored_texture = _store_mode_asset_file(texture_source, folder, "rbxl_mesh_texture_%02d" % texture_index)
				if not stored_texture.is_empty():
					stored_by_source[texture_source] = stored_texture
					texture_index += 1
			if not stored_texture.is_empty():
				data["roblox_texture_asset_file"] = stored_texture
		if profile.should_pause(block_index, 128) if profile != null else (block_index > 0 and block_index % 128 == 0):
			await host.get_tree().process_frame
			if profile != null:
				profile.resumed()
	if profile != null:
		profile.end_loop("assets")

func _block_mesh_asset_source_path(data: Dictionary, folder: String, lookups: AssetPaths = null) -> String:
	var file_name := str(data.get("roblox_mesh_json_asset", "")).strip_edges()
	if not file_name.is_empty():
		var resolved := _resolve_existing_file_path_for_folder(file_name, folder)
		if not resolved.is_empty():
			return resolved
		var cache_path := preload("res://addons/rbxl_importer_v2/studio_cache.gd").cached_asset(file_name.get_file())
		if not cache_path.is_empty():
			return cache_path
	var mesh_id := _block_mesh_asset_id(data)
	if mesh_id.is_empty(): return ""
	return lookups.resolve("mesh", mesh_id, _cached_block_mesh) if lookups != null else _cached_block_mesh(mesh_id)

func _cached_block_mesh(mesh_id: String) -> String:
	return preload("res://addons/rbxl_importer_v2/studio_cache.gd").cached_asset("%s.mesh.json" % mesh_id)

func _block_texture_asset_source_path(data: Dictionary, folder: String, lookups: AssetPaths = null) -> String:
	var file_name := str(data.get("roblox_texture_asset_file", "")).strip_edges()
	if not file_name.is_empty():
		var resolved := _resolve_existing_file_path_for_folder(file_name, folder)
		if not resolved.is_empty():
			return resolved
	var texture_id := _block_texture_asset_id(data)
	if texture_id.is_empty(): return ""
	return lookups.resolve("texture", texture_id, _cached_block_texture) if lookups != null else _cached_block_texture(texture_id)

func _cached_block_texture(texture_id: String) -> String:
	for ext in ["asset.png", "asset.jpg", "asset.jpeg", "asset.webp", "exact.png", "exact.jpg", "exact.webp", "png", "jpg", "jpeg", "webp"]:
		var cache_texture := preload("res://addons/rbxl_importer_v2/studio_cache.gd").cached_asset("%s.%s" % [texture_id, ext])
		if host._texture_file_has_supported_magic(cache_texture):
			return cache_texture
	return ""

func _sanitize_numeric_asset_id(value: String) -> String:
	var out := ""
	for i in range(value.length()):
		var ch := value.substr(i, 1)
		if ch >= "0" and ch <= "9":
			out += ch
	return out

func _block_mesh_asset_id(data: Dictionary) -> String:
	var mesh_id := _sanitize_numeric_asset_id(str(data.get("roblox_mesh_id", "")).strip_edges())
	if not mesh_id.is_empty():
		return mesh_id
	if data.get("roblox_properties", {}) is Dictionary:
		var props: Dictionary = data.get("roblox_properties", {})
		for key in ["MeshId", "MeshID", "AssetId", "SourceAssetId"]:
			mesh_id = _sanitize_numeric_asset_id(str(props.get(key, "")).strip_edges())
			if not mesh_id.is_empty():
				return mesh_id
	return ""

func _block_texture_asset_id(data: Dictionary) -> String:
	var texture_id := _sanitize_numeric_asset_id(str(data.get("roblox_texture_id", "")).strip_edges())
	if not texture_id.is_empty():
		return texture_id
	if data.get("roblox_properties", {}) is Dictionary:
		var props: Dictionary = data.get("roblox_properties", {})
		for key in ["TextureID", "TextureId", "Texture"]:
			texture_id = _sanitize_numeric_asset_id(str(props.get(key, "")).strip_edges())
			if not texture_id.is_empty():
				return texture_id
	return ""

func _runtime_object_asset_source_path(data: Dictionary, folder: String) -> String:
	for key in ["file", "resolved_path", "path"]:
		var candidate := str(data.get(key, "")).strip_edges()
		if candidate.is_empty():
			continue
		var resolved_path := _resolve_existing_file_path_for_folder(candidate, folder)
		if not resolved_path.is_empty():
			return resolved_path
	var texture_id := str(data.get("texture", "")).strip_edges()
	return AssetPolicy.builtin_texture(texture_id)

func _load_image_from_path(path: String) -> Image:
	var candidate_paths: Array[String] = [path]
	var global_path := ProjectSettings.globalize_path(path)
	if global_path != path:
		candidate_paths.append(global_path)

	for candidate in candidate_paths:
		if not FileAccess.file_exists(candidate):
			continue
		var file := FileAccess.open(candidate, FileAccess.READ)
		if not file:
			continue
		var bytes := file.get_buffer(file.get_length())
		file.close()
		if bytes.size() < 4:
			continue

		var img := Image.new()
		if bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
			if img.load_png_from_buffer(bytes) == OK:
				return img
		if bytes[0] == 0xFF and bytes[1] == 0xD8:
			if img.load_jpg_from_buffer(bytes) == OK:
				return img
		if bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46:
			if img.load_webp_from_buffer(bytes) == OK:
				return img
		if img.load_png_from_buffer(bytes) == OK:
			return img
		if img.load_jpg_from_buffer(bytes) == OK:
			return img
		if img.load_webp_from_buffer(bytes) == OK:
			return img

	return null

func _create_placeholder_spawn_decal() -> Texture2D:
	var placeholder_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	placeholder_img.fill(Color(0.2, 0.8, 0.2, 0.6))
	for i in range(128):
		for j in range(128):
			if j >= 60 and j < 68:
				placeholder_img.set_pixel(i, j, Color(1, 1, 1, 0.9))
			if i >= 60 and i < 68:
				placeholder_img.set_pixel(i, j, Color(1, 1, 1, 0.9))
	return ImageTexture.create_from_image(placeholder_img)

func _load_spawn_decal_texture() -> Texture2D:
	var imported_texture := load(State.SPAWN_DECAL_PATH) as Texture2D
	if imported_texture:
		return imported_texture
	var img := _load_image_from_path(State.SPAWN_DECAL_PATH)
	if img:
		return ImageTexture.create_from_image(img)
	return _create_placeholder_spawn_decal()
