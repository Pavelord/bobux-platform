extends RefCounted

# Upgrade the placement-only files saved by the first editor build.
# The native JSON is written only when the author explicitly saves the place.
const SOURCE := "res://maps/lost_star/place"
const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")
const Details := preload("res://addons/roblox_runtime/authored_part_details.gd")

static func supports(data: Dictionary) -> bool:
	var legacy: Variant = data.get("lost_star")
	return legacy is Dictionary and legacy.get("version") == 1 and legacy.get("scenery") is Dictionary

static func upgrade(data: Dictionary, folder: String) -> Dictionary:
	var result: Variant = MapJson.read_document(SOURCE.path_join("map_data.json"))
	if not result is Dictionary or not result.get("blocks") is Array:
		return {}
	var edits: Dictionary = data.lost_star.scenery
	var sounds := {}
	for part: Dictionary in result.blocks:
		var details: Dictionary = part.get(Details.KEY, {})
		var edit: Variant = edits.get(details.get("placement", ""))
		if edit is Dictionary:
			var position: Variant = edit.get("position")
			if position is Array and position.size() == 3 and position.all(_number) and _number(edit.get("yaw")):
				part.px = position[0]
				part.py = position[1]
				part.pz = position[2]
				part.ry = edit.yaw
			if edit.get("visible") == false:
				details.visible = false
				part.can_collide = false
				part.can_query = false
		if part.has("bobux_mesh_resource_asset"):
			part.bobux_mesh_resource_asset = SOURCE.path_join(part.bobux_mesh_resource_asset)
		for extra: Dictionary in details.get("decoration", []):
			if extra.get("class") != "AmbientSound": continue
			var name := str(extra.get("file", ""))
			if not sounds.has(name):
				var original := SOURCE.path_join(name)
				var local_name := name
				if FileAccess.file_exists(folder.path_join(name)) and FileAccess.get_sha256(original) != FileAccess.get_sha256(folder.path_join(name)):
					local_name = FileAccess.get_sha256(original) + "." + name.get_extension()
				if not FileAccess.file_exists(folder.path_join(local_name)):
					var src := FileAccess.open(original, FileAccess.READ)
					var dst := FileAccess.open(folder.path_join(local_name), FileAccess.WRITE)
					if not src or not dst: return {}
					dst.store_buffer(src.get_buffer(src.get_length()))
					if dst.get_error() != OK: return {}
				sounds[name] = local_name
			extra.file = sounds[name]
	result.blocks.append_array(data.get("blocks", []))
	for field in ["runtime_objects", "roblox_manifest", "player_settings", "editor_camera", "time_of_day"]:
		if data.has(field):
			result[field] = data[field]
	if data.get("mode_settings") is Dictionary:
		result.mode_settings.merge(data.mode_settings, false)
	return result

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

