extends RefCounted
## The API serves only the map document itself as public JSON. Put sanitized
## geometry inside that document using the existing bounded inline-asset
## contract. The local scene and native model cache always remain untouched.
const Codec := preload("res://addons/roblox_studio/studio_publish_mesh_codec.gd")
const Assets := preload("res://addons/roblox_studio/studio_publish_assets.gd")
const Manifest := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
const Textures := preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
const Cloud := preload("res://autoload/cloud_api.gd")

var blobs := {}
var _used := 0
var _source_names := {}
var _part_aliases := {}

static func _error(file: String, reason: String) -> Dictionary:
	return {"ok": false, "file": file, "error": reason}

func _store(bytes: PackedByteArray, suffix: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > Cloud.MAX_RESTORED_INLINE_ASSET_BYTES:
		return _error(suffix, "A mesh or embedded texture exceeds 2 MiB. Simplify the model or use a smaller texture.")
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	var file := "geometry_" + hash.finish().hex_encode() + suffix
	if not blobs.has(file):
		var encoded := Marshalls.raw_to_base64(bytes)
		# Use the cache's padded estimate, not the pre-base64 byte count.
		var size := int(encoded.length() * 0.75)
		if size > Cloud.MAX_RESTORED_INLINE_ASSET_BYTES or _used + size > Cloud.MAX_RESTORED_INLINE_ASSET_TOTAL_BYTES:
			return _error(file, "Inline model data exceeds 2 MiB per file or 4 MiB per map. Simplify the models or keep a local draft.")
		blobs[file] = encoded
		_used += size
	return {"ok": true, "file": file}

func _mesh_file(folder: String, source: String) -> Dictionary:
	if _source_names.has(source): return _source_names[source]
	if source.get_extension().to_lower() != "json" or source.get_file().to_lower() in ["meta.json", "map_data.json"]:
		return _error(source, "Expected a bundled mesh JSON file.")
	var reason := Assets.validate_file(folder, source)
	if not reason.is_empty(): return _error(source, reason)
	var path := folder.path_join(source)
	if Assets.file_size(path) > Cloud.MAX_RESTORED_INLINE_ASSET_BYTES:
		return _error(source, "Mesh exceeds the 2 MiB limit. Simplify the model before publishing.")
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return _error(source, "Invalid mesh JSON. Re-import the model before publishing.")
	var safe := Codec.normalize(json.data)
	if not safe.ok: return _error(source, safe.error)
	var stored := _store(safe.bytes, ".mesh.json")
	if stored.ok: _source_names[source] = stored
	return stored

func _active_mesh(part: MeshInstance3D, block: Dictionary) -> Dictionary:
	var label := str(block.get("name", "Imported mesh"))
	if part == null or not part.has_meta("bobux_mesh_resource_asset") or part.get_meta("roblox_proxy_geometry", false):
		return _error(label, "The original mesh is unavailable. Reopen the local model before publishing.")
	var ref := str(block.get("roblox_ref", ""))
	if (not ref.is_empty() and ref != str(part.get_meta("roblox_ref", ""))) or str(part.get_meta("block_name", part.name)) != label:
		return _error(label, "The scene changed during publication. Save and try again.")
	if part.mesh == null or part.mesh.get_surface_count() == 0: return _error(label, "The original mesh has no surfaces.")
	var key := [part.mesh.get_instance_id(), part.get_active_material(0)]
	if _source_names.has(key): return _source_names[key]
	var encoded := Codec.from_active_part(part)
	if not encoded.ok: return _error(label, encoded.error)
	var output := _store(encoded.bytes, ".mesh.json")
	if not output.ok: return _error(label, output.error)
	if encoded.has("png"):
		var image := _store(encoded.png, ".png")
		if not image.ok: return _error(label, image.error)
		output["texture"] = image.file
	_source_names[key] = output
	return output

func _properties(properties: Dictionary, alias: Dictionary) -> Dictionary:
	var copy := properties.duplicate(false)
	copy.erase("BobuxMeshResource")
	var key := "MeshID" if copy.has("MeshID") and not copy.has("MeshId") else "MeshId"
	Manifest.bundle_content(copy, key, alias.file)
	if copy.has("MeshId") and copy.has("MeshID"): Manifest.bundle_content(copy, "MeshID", alias.file)
	if alias.has("texture"):
		Manifest.bundle_content(copy, "TextureID", alias.texture)
		if copy.has("TextureId"): Manifest.bundle_content(copy, "TextureId", alias.texture)
	return copy

func prepare(host: Control, payload: Dictionary, folder: String) -> Dictionary:
	var source: Array = payload.get("blocks", []) if payload.get("blocks") is Array else []
	var parts: Array = []
	var output: Array = source
	for i in source.size():
		if not source[i] is Dictionary: continue
		var block: Dictionary = source[i]
		var native := not str(block.get("bobux_mesh_resource_asset", "")).strip_edges().is_empty()
		var json := str(block.get("roblox_mesh_json_asset", "")).strip_edges()
		if not native and json.is_empty(): continue
		var ref := str(block.get("roblox_ref", ""))
		var alias: Dictionary
		if native and json.is_empty():
			if parts.is_empty(): parts = host._get_editor_parts()
			if parts.size() != source.size(): return _error(str(block.get("name", "")), "Reopen the original local scene to publish imported models.")
			alias = _active_mesh(parts[i] as MeshInstance3D, block)
			if ref.is_empty(): ref = str(parts[i].get_meta("roblox_ref", ""))
		else:
			alias = _mesh_file(folder, json)
		if not alias.ok: return alias
		if not ref.is_empty():
			if _part_aliases.has(ref) and _part_aliases[ref] != alias: return _error(ref, "Two meshes have the same object reference.")
			_part_aliases[ref] = alias
		var copy := block.duplicate(false)
		copy.erase("bobux_mesh_resource_asset")
		copy["roblox_mesh_json_asset"] = alias.file
		if alias.has("texture"): copy["roblox_texture_asset_file"] = alias.texture
		if block.get("roblox_properties") is Dictionary:
			copy["roblox_properties"] = _properties(block.roblox_properties, alias)
		if is_same(output, source): output = source.duplicate(false)
		output[i] = copy
	var result := _manifest(payload, folder)
	if not result.ok: return result
	if not is_same(output, source): payload["blocks"] = output
	if not blobs.is_empty(): payload["mode_asset_blobs"] = blobs
	return {"ok": true}

func _manifest(payload: Dictionary, folder: String) -> Dictionary:
	if not payload.get("roblox_manifest") is Dictionary: return {"ok": true}
	var manifest: Dictionary = payload.roblox_manifest.duplicate(false)
	for section in ["instances", "tools", "gui", "storage_libraries"]:
		if not manifest.get(section) is Array: continue
		var rows: Array = manifest[section]
		var updated: Array = rows
		for i in rows.size():
			if not rows[i] is Dictionary or not rows[i].get("properties") is Dictionary: continue
			var row: Dictionary = rows[i]
			var properties: Dictionary = row.properties
			var alias: Dictionary = _part_aliases.get(str(row.get("ref", "")), {})
			if alias.is_empty():
				var path := Textures.uri(properties.get("MeshId", properties.get("MeshID", "")))
				if not Manifest.is_asset_reference(path) and path.get_extension().to_lower() == "json":
					alias = _mesh_file(folder, path)
					if not alias.ok: return alias
				elif not Textures.uri(properties.get("BobuxMeshResource", "")).is_empty():
					return _error(str(row.get("name", "Model")), "Cannot publish a native model without verified scene geometry.")
				else: continue
			if is_same(updated, rows): updated = rows.duplicate(false)
			var copy := row.duplicate(false)
			copy["properties"] = _properties(properties, alias)
			updated[i] = copy
		manifest[section] = updated
	payload["roblox_manifest"] = manifest
	return {"ok": true}
