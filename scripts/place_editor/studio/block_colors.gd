extends "res://scripts/place_editor/studio/controller.gd"

func _color_to_array(color: Color) -> Array[float]:
	return [color.r, color.g, color.b]

func _color_from_array(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw
	if raw is String:
		var clean := (raw as String).strip_edges()
		if clean.begins_with("#"):
			clean = clean.substr(1)
		if clean.length() == 6 or clean.length() == 8:
			return Color.html(clean)
	if raw is Array:
		var arr := raw as Array
		var r := float(arr[0]) if arr.size() > 0 else fallback.r
		var g := float(arr[1]) if arr.size() > 1 else fallback.g
		var b := float(arr[2]) if arr.size() > 2 else fallback.b
		var a := float(arr[3]) if arr.size() > 3 else fallback.a
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		return Color(r, g, b, a)
	if raw is Dictionary:
		var dict := raw as Dictionary
		var r := float(dict.get("r", dict.get("R", dict.get("x", dict.get("X", fallback.r)))))
		var g := float(dict.get("g", dict.get("G", dict.get("y", dict.get("Y", fallback.g)))))
		var b := float(dict.get("b", dict.get("B", dict.get("z", dict.get("Z", fallback.b)))))
		var a := float(dict.get("a", dict.get("A", fallback.a)))
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		return Color(r, g, b, a)
	return fallback

func _color_from_block_data(block_data: Dictionary, fallback: Color) -> Color:
	var has_roblox_color := _block_data_has_roblox_color(block_data)
	var roblox_color := _roblox_color_from_block_data(block_data, fallback) if has_roblox_color else fallback
	for key in ["color", "Color", "colour", "albedo", "albedo_color", "Color3", "Color3uint8"]:
		if block_data.has(key):
			var direct_color := _color_from_array(block_data.get(key), fallback)
			if has_roblox_color and _is_default_white_color(direct_color) and not _is_default_white_color(roblox_color):
				return roblox_color
			return direct_color
	if block_data.has("cr") or block_data.has("cg") or block_data.has("cb"):
		var r := float(block_data.get("cr", fallback.r))
		var g := float(block_data.get("cg", fallback.g))
		var b := float(block_data.get("cb", fallback.b))
		var a := float(block_data.get("ca", fallback.a))
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		var rgba_color := Color(r, g, b, a)
		if has_roblox_color and _is_default_white_color(rgba_color) and not _is_default_white_color(roblox_color):
			return roblox_color
		return rgba_color
	if has_roblox_color:
		return roblox_color
	return fallback

func _block_data_has_roblox_color(block_data: Dictionary) -> bool:
	if not (block_data.get("roblox_properties", {}) is Dictionary):
		return false
	var props: Dictionary = block_data.get("roblox_properties", {})
	for key in ["Color", "Color3", "Color3uint8", "BrickColor", "BrickColorId", "brick_color"]:
		for candidate in props.keys():
			if str(candidate).to_lower() == key.to_lower():
				return true
	return false

func _roblox_color_from_block_data(block_data: Dictionary, fallback: Color) -> Color:
	if not (block_data.get("roblox_properties", {}) is Dictionary):
		return fallback
	return State.RbxlMaterialCache.part_color_from_properties(block_data.get("roblox_properties", {}))

func _is_default_white_color(color: Color) -> bool:
	return color.r >= 0.985 and color.g >= 0.985 and color.b >= 0.985

func _should_apply_saved_roblox_block_material(block_data: Dictionary) -> bool:
	if not (block_data.get("roblox_properties", {}) is Dictionary):
		return false
	# Studio-created Bobux parts also carry `roblox_class=Part` so they can live
	# in the DataModel. That identity alone is not an imported Roblox material.
	# Feeding an empty property bag to RbxlMaterialCache produces Roblox's
	# default medium-gray and used to overwrite the part's saved Bobux color.
	var properties: Dictionary = block_data.get("roblox_properties", {})
	if properties.is_empty():
		return false
	if _block_data_has_explicit_roblox_identity(block_data):
		return true
	if _block_data_has_legacy_bobux_color(block_data):
		return false
	return true

func _block_data_has_explicit_roblox_identity(block_data: Dictionary) -> bool:
	for key in [
		"roblox_ref", "roblox_class", "roblox_material_id",
		"roblox_mesh_id", "roblox_texture_id",
		"roblox_mesh_exact_asset", "roblox_mesh_json_asset",
		"roblox_texture_asset_file", "roblox_proxy_geometry",
		"roblox_mesh_deferred", "roblox_special_mesh"
	]:
		if not block_data.has(key):
			continue
		var value: Variant = block_data.get(key)
		if value is Dictionary:
			if not (value as Dictionary).is_empty():
				return true
		elif value is Array:
			if not (value as Array).is_empty():
				return true
		elif not str(value).strip_edges().is_empty():
			return true
	var source_text: String = str(block_data.get("source", block_data.get("import_source", ""))).strip_edges().to_lower()
	return source_text.contains("roblox") or source_text.contains("rbxl")

func _block_data_has_legacy_bobux_color(block_data: Dictionary) -> bool:
	if block_data.has("cr") or block_data.has("cg") or block_data.has("cb"):
		return true
	for key in ["color", "colour", "albedo", "albedo_color"]:
		if block_data.has(key):
			return true
	return false

func _get_bobux_block_color(block: Node, fallback: Color = Color.WHITE) -> Color:
	if block == null:
		return fallback
	if block.has_meta("bobux_color"):
		var meta_color: Variant = block.get_meta("bobux_color")
		if meta_color is Color:
			return meta_color
		return _color_from_array(meta_color, fallback)
	if block is MeshInstance3D:
		var material := (block as MeshInstance3D).get_active_material(0) as StandardMaterial3D
		if material != null:
			if material.has_meta("bobux_neon_source_color"): return material.get_meta("bobux_neon_source_color")
			return Color(material.albedo_color.r, material.albedo_color.g, material.albedo_color.b, material.albedo_color.a)
	return fallback
