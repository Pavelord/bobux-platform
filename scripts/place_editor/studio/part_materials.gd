extends "res://scripts/place_editor/studio/controller.gd"

func _restore_saved_roblox_block_metadata(block: Node, block_data: Dictionary) -> void:
	if block == null:
		return
	for meta_key in [
		"roblox_ref", "roblox_class", "roblox_material_id",
		"roblox_mesh_id", "roblox_texture_id",
		"roblox_mesh_exact_asset", "roblox_mesh_json_asset",
		"roblox_texture_asset_file",
		"roblox_proxy_geometry", "roblox_mesh_deferred",
		"bobux_mesh_resource_asset", State.AuthoredPartDetails.KEY, "bobux_ai_effects",
		"bobux_ai_interaction", "bobux_physics_mode",
		"bobux_physics_mass", "bobux_physics_friction",
		"bobux_physics_bounce", "bobux_physics_gravity_scale",
		"bobux_physics_linear_damp", "bobux_physics_angular_damp"
	]:
		if block_data.has(meta_key):
			block.set_meta(meta_key, block_data[meta_key])
	if block_data.has("anchored"):
		block.set_meta("anchored", bool(block_data.get("anchored", true)))
	State.DeferredPartProperties.bind_record(block, block_data)
	if block_data.get("roblox_properties", {}) is Dictionary:
		block.set_meta("roblox_properties", (block_data.get("roblox_properties", {}) as Dictionary).duplicate(true))
		var attributes: Dictionary = block_data.get("roblox_properties", {}).get("Attributes", {})
		for attribute in attributes:
			preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(block,str(attribute),preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(attributes[attribute]))
	if block_data.get("roblox_special_mesh", {}) is Dictionary:
		block.set_meta("roblox_special_mesh", (block_data.get("roblox_special_mesh", {}) as Dictionary).duplicate(true))
	if block is MeshInstance3D:
		preload("res://addons/roblox_runtime/roblox_cylinder.gd").restore_saved(block, block_data)
		preload("res://addons/roblox_runtime/bobux_r6_geometry.gd").restore_part(block, block_data)
		host._rebuild_studio_ai_components(block as MeshInstance3D)
		if block_data.get("roblox_properties", {}) is Dictionary and block_data.get("roblox_properties", {}).has("MaterialVariant"):
			preload("res://addons/roblox_studio/studio_material_variants.gd").track(host, block)

func _apply_saved_roblox_part_material(mesh_inst: MeshInstance3D, block_data: Dictionary) -> void:
	if mesh_inst == null:
		return
	if not host._should_apply_saved_roblox_block_material(block_data):
		return
	var props: Dictionary = block_data.get("roblox_properties", {})
	var canonical_color: Color = host._color_from_block_data(block_data, Color.WHITE)
	var material := host.rbxl_material_cache.get_part_material_with_color(props, canonical_color, str(mesh_inst.get_meta("roblox_class", "Part")))
	if material != null:
		mesh_inst.set_surface_override_material(0, material)

func _apply_saved_bobux_mesh_resource(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String) -> void:
	if mesh_inst == null or CloudAPI.is_cloud_cache_folder(folder):
		return
	var file_name := str(block_data.get("bobux_mesh_resource_asset", "")).strip_edges()
	if file_name.is_empty():
		return
	var resource_path: String = host._resolve_existing_file_path_for_folder(file_name, folder)
	if resource_path.is_empty():
		preload("res://addons/roblox_runtime/roblox_bundled_mesh.gd").mark_error(mesh_inst, "ASSET_MISSING", file_name)
		return
	var loaded := ResourceLoader.load(_resource_loader_path(resource_path))
	if not (loaded is Mesh):
		preload("res://addons/roblox_runtime/roblox_bundled_mesh.gd").mark_error(mesh_inst, "DECODE_FAILED", file_name)
		return
	preload("res://addons/roblox_runtime/roblox_bundled_mesh.gd").apply(mesh_inst, loaded as Mesh)
	State.RbxlMaterialCache.enable_embedded_vertex_colors(mesh_inst)
	mesh_inst.set_meta("shape_type", "MeshPart")
	mesh_inst.set_meta("roblox_class", "MeshPart")
	mesh_inst.set_meta("bobux_mesh_resource_asset", resource_path)
	_ensure_mesh_materials_double_sided(mesh_inst)

func _resource_loader_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return path
	var normalized := path.replace("\\", "/")
	var user_root := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	if normalized.begins_with(user_root + "/"):
		return "user://" + normalized.substr(user_root.length() + 1)
	return ProjectSettings.localize_path(path)

func _apply_saved_roblox_mesh_asset(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String, meshes: Dictionary) -> void:
	if mesh_inst == null:
		return
	var mesh_path := _saved_block_mesh_asset_path(block_data, folder)
	if not mesh_path.is_empty() and not meshes.has(mesh_path):
		meshes[mesh_path] = State.RobloxMeshJsonLoader.load_mesh(mesh_path)
	var mesh: Mesh = meshes.get(mesh_path)
	var used_collision_hull := mesh == null
	if used_collision_hull:
		mesh = preload("res://addons/rbxl_importer/roblox_csg_physics_loader.gd").saved_visual(mesh_inst, block_data, meshes)
	if mesh == null:
		return
	var material := mesh_inst.get_active_material(0)
	mesh_inst.mesh = mesh
	if material != null:
		_apply_material_to_missing_mesh_surfaces(mesh_inst, material)
	if not used_collision_hull: mesh_inst.set_meta("shape_type", "MeshPart")
	mesh_inst.set_meta("roblox_mesh_applied", true)
	_apply_saved_roblox_block_texture(mesh_inst, block_data, folder, true)
	State.RbxlMaterialCache.enable_embedded_vertex_colors(mesh_inst)
	_ensure_mesh_materials_double_sided(mesh_inst)

func _saved_block_mesh_asset_path(block_data: Dictionary, folder: String) -> String:
	var file_name := str(block_data.get("roblox_mesh_json_asset", "")).strip_edges()
	if not file_name.is_empty():
		var resolved: String = host._resolve_existing_file_path_for_folder(file_name, folder)
		if not resolved.is_empty():
			return resolved
	var mesh_id: String = host._block_mesh_asset_id(block_data)
	if not mesh_id.is_empty():
		var cache_path := preload("res://addons/rbxl_importer_v2/studio_cache.gd").cached_asset("%s.mesh.json" % mesh_id)
		if not cache_path.is_empty():
			return cache_path
	return ""

func _apply_saved_roblox_block_texture(mesh_inst: MeshInstance3D, block_data: Dictionary, folder: String, use_mesh_uvs: bool) -> void:
	var texture_path := _saved_block_texture_asset_path(block_data, folder)
	if texture_path.is_empty():
		return
	var texture := _load_texture_from_file_path(texture_path)
	if texture == null:
		return
	var material := mesh_inst.get_active_material(0) as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	else:
		material = material.duplicate(true) as StandardMaterial3D
	material.albedo_texture = texture
	material.uv1_triplanar = not use_mesh_uvs
	if material.albedo_color.a >= 0.99:
		material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_apply_material_to_all_mesh_surfaces(mesh_inst, material)

func _apply_material_to_all_mesh_surfaces(mesh_inst: MeshInstance3D, material: Material) -> void:
	if mesh_inst == null or material == null:
		return
	var surface_count := maxi(1, mesh_inst.mesh.get_surface_count() if mesh_inst.mesh != null else 1)
	for surface_index in range(surface_count):
		mesh_inst.set_surface_override_material(surface_index, material)

func _apply_material_to_missing_mesh_surfaces(mesh_inst: MeshInstance3D, fallback_material: Material) -> void:
	if mesh_inst == null or mesh_inst.mesh == null or fallback_material == null:
		return
	var mesh_has_own_appearance := false
	for surface_index in range(mesh_inst.mesh.get_surface_count()):
		if _mesh_surface_material_has_visible_appearance(mesh_inst.get_active_material(surface_index)):
			mesh_has_own_appearance = true
			break
	for surface_index in range(mesh_inst.mesh.get_surface_count()):
		var existing := mesh_inst.get_active_material(surface_index)
		if existing == null or not mesh_has_own_appearance:
			mesh_inst.set_surface_override_material(surface_index, fallback_material)

func _mesh_surface_material_has_visible_appearance(material: Material) -> bool:
	if material == null:
		return false
	if not (material is BaseMaterial3D):
		return true
	var base := material as BaseMaterial3D
	for property_name in [
		"albedo_texture", "normal_texture", "orm_texture", "metallic_texture",
		"roughness_texture", "emission_texture"
	]:
		if base.get(property_name) is Texture2D:
			return true
	if base.vertex_color_use_as_albedo:
		return true
	var color := base.albedo_color
	return color.a < 0.985 or absf(color.r - 1.0) > 0.02 or absf(color.g - 1.0) > 0.02 or absf(color.b - 1.0) > 0.02

func _ensure_mesh_materials_double_sided(mesh_inst: MeshInstance3D) -> void:
	if mesh_inst == null or mesh_inst.mesh == null:
		return
	var surface_count := maxi(1, mesh_inst.mesh.get_surface_count())
	for surface_index in range(surface_count):
		var existing := mesh_inst.get_active_material(surface_index)
		if existing == null:
			var fallback := StandardMaterial3D.new()
			fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_inst.set_surface_override_material(surface_index, fallback)
		elif existing is BaseMaterial3D and existing.cull_mode != BaseMaterial3D.CULL_DISABLED:
			var material := (existing as BaseMaterial3D).duplicate(false) as BaseMaterial3D
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_inst.set_surface_override_material(surface_index, material)

func _saved_block_texture_asset_path(block_data: Dictionary, folder: String) -> String:
	var file_name := str(block_data.get("roblox_texture_asset_file", "")).strip_edges()
	if not file_name.is_empty():
		var resolved: String = host._resolve_existing_file_path_for_folder(file_name, folder)
		if not resolved.is_empty():
			return resolved
	var texture_id: String = host._block_texture_asset_id(block_data)
	if texture_id.is_empty():
		return ""
	for ext in ["asset.png", "asset.jpg", "asset.jpeg", "asset.webp", "exact.png", "exact.jpg", "exact.webp", "png", "jpg", "jpeg", "webp"]:
		var cache_texture := preload("res://addons/rbxl_importer_v2/studio_cache.gd").cached_asset("%s.%s" % [texture_id, ext])
		if _texture_file_has_supported_magic(cache_texture):
			return cache_texture
	return ""

func _texture_file_has_supported_magic(path: String) -> bool:
	if path.strip_edges().is_empty() or not FileAccess.file_exists(path):
		return false
	if path.begins_with("res://"):
		return load(path) is Texture2D
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var bytes := file.get_buffer(mini(file.get_length(), 16))
	file.close()
	return (
		bytes.size() >= 8 and bytes.slice(0, 8) == PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
	) or (
		bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF
	) or (
		bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP"
	)

func _load_texture_from_file_path(path: String) -> Texture2D:
	if path.begins_with("res://"):
		var resource := load(path)
		if resource is Texture2D:
			return resource as Texture2D
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.size() < 12:
		return null
	var image := Image.new()
	var err := ERR_UNAVAILABLE
	if bytes.slice(0, 8) == PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]):
		err = image.load_png_from_buffer(bytes)
	elif bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF:
		err = image.load_jpg_from_buffer(bytes)
	elif bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(bytes)
	if err == OK:
		return ImageTexture.create_from_image(image)
	return null
