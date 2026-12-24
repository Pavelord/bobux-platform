extends RefCounted

const Textures = preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const ManifestAssets = preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
const StatusMeta := &"_bobux_content_provider_status"
const PendingMeta := &"_bobux_content_provider_pending"
const AssetKeys := {
	"Animation": ["AnimationId"], "Sound": ["SoundId"],
	"Decal": ["Texture"], "Texture": ["Texture"],
	"ImageLabel": ["Image"], "ImageButton": ["Image", "HoverImage", "PressedImage"],
	"MeshPart": ["MeshId", "TextureID"], "SpecialMesh": ["MeshId", "TextureId"],
	"ParticleEmitter": ["Texture"], "Beam": ["Texture"], "Trail": ["Texture"],
	"Shirt": ["ShirtTemplate"], "Pants": ["PantsTemplate"], "ShirtGraphic": ["Graphic"],
	"Tool": ["TextureId"], "Sky": ["SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "MoonTextureId", "SunTextureId"],
}


static func collect(items: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var content_seen := {}
	var nodes_seen := {}
	var pending := items.duplicate()
	pending.reverse()
	while not pending.is_empty():
		var item: Variant = pending.pop_back()
		if item is String:
			_add(result, content_seen, item, item, "")
			continue
		if not item is Node or not is_instance_valid(item): continue
		var node_id: int = item.get_instance_id()
		if nodes_seen.has(node_id): continue
		nodes_seen[node_id] = true
		var class_: String = item.get_meta("roblox_class", "")
		var properties: Dictionary = item.get_meta("roblox_properties", {})
		var originals: Dictionary = properties.get(ManifestAssets.ORIGINALS, {})
		for key in AssetKeys.get(class_, []):
			var source := Textures.uri(item.get_meta(key, properties.get(key)))
			var uri := Textures.uri(originals.get(key, source))
			_add(result, content_seen, uri, source, key)
		var children := InstanceTree.children(item)
		children.reverse()
		pending.append_array(children)
	return result


static func _add(result: Array[Dictionary], seen: Dictionary, uri: String, source: String, key: String) -> void:
	if uri.is_empty() or seen.has(uri): return
	seen[uri] = true
	result.append({"uri": uri, "source": source, "key": key})


static func begin(service: Node, entry: Dictionary) -> Dictionary:
	var request := entry.duplicate(false)
	var source: String = entry.source
	var status := 1
	if entry.key in ["SoundId", "MeshId", "AnimationId"]:
		status = _local_asset_status(source, entry.key)
	else:
		var path := Textures.image_path(source, entry.key not in ["TextureID", "TextureId"])
		var texture := Textures.image(path)
		if texture != null:
			request["texture"] = texture
			status = int(texture.get_meta("_bobux_fetch_status", 0))
	request["status"] = status
	_set_status(service, request.uri, status)
	return request


static func _local_asset_status(source: String, property: String) -> int:
	var importer := preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
	if property == "SoundId":
		return 0 if not importer._resolve_sound_content_to_local_path(source).is_empty() else 1
	if property == "MeshId":
		var id := Textures.asset_id(source)
		if not id.is_empty() and not importer._find_cached_mesh_json_asset(id).is_empty(): return 0
	if (source.begins_with("res://") or source.begins_with("user://")) and FileAccess.file_exists(source):
		return 0
	return 1


static func finish(service: Node, request: Dictionary) -> int:
	var texture: Texture2D = request.get("texture")
	var status: int = int(texture.get_meta("_bobux_fetch_status", 0)) if texture != null else int(request.status)
	_set_status(service, request.uri, status)
	return status


static func get_status(service: Node, uri: String) -> int:
	return int(service.get_meta(StatusMeta, {}).get(uri, 2))


static func _set_status(service: Node, uri: String, status: int) -> void:
	var statuses: Dictionary = service.get_meta(StatusMeta, {})
	statuses[uri] = status
	service.set_meta(StatusMeta, statuses)
	var pending: Dictionary = service.get_meta(PendingMeta, {})
	if status == 3: pending[uri] = true
	else: pending.erase(uri)
	service.set_meta(PendingMeta, pending)
