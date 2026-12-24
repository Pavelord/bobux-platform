extends "res://scripts/place_editor/studio/controller.gd"

const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")

func _resolve_model_source_path(entry: Dictionary, source_entry: Dictionary) -> String:
	var candidates := _model_metadata_candidates(entry, source_entry)
	for candidate in candidates:
		for key in ["source_model_path", "source_asset_path", "source_path"]:
			var local_path := str((candidate as Dictionary).get(key, "")).strip_edges()
			if not local_path.is_empty() and FileAccess.file_exists(local_path):
				return local_path
	var source_url := ""
	var source_file_name := ""
	for candidate in candidates:
		var data := candidate as Dictionary
		if source_url.is_empty():
			source_url = str(data.get("source_url", data.get("source_file_url", ""))).strip_edges()
		if source_file_name.is_empty():
			source_file_name = str(data.get("source_file_name", "")).strip_edges()
	if source_url.is_empty() or CloudAPI == null or not CloudAPI.has_method("download_map_asset_file"):
		return ""
	var extension := source_file_name.get_extension().to_lower()
	if extension.is_empty():
		extension = source_url.split("?", false, 1)[0].get_extension().to_lower()
	if extension not in ["glb", "gltf", "fbx", "obj"]:
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(State.STUDIO_MODEL_CACHE_FOLDER))
	var cache_name := "%s.%s" % [source_url.md5_text(), extension]
	var cache_path := State.STUDIO_MODEL_CACHE_FOLDER.path_join(cache_name)
	if FileAccess.file_exists(cache_path):
		var cached := FileAccess.open(cache_path, FileAccess.READ)
		if cached != null and cached.get_length() > 32:
			cached.close()
			return cache_path
		if cached != null:
			cached.close()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Downloading original model geometry..."
	var download_result: Dictionary = await CloudAPI.download_map_asset_file(source_url, cache_path)
	if bool(download_result.get("ok", false)) and FileAccess.file_exists(cache_path):
		return cache_path
	push_warning("[Studio] Exact model download failed: %s" % str(download_result.get("error", "unknown error")))
	return ""

func _model_metadata_candidates(entry: Dictionary, source_entry: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var queue: Array = [entry, source_entry]
	var seen := {}
	while not queue.is_empty() and result.size() < 24:
		var value: Variant = queue.pop_front()
		var data := _toolbox_dictionary_from_jsonish_variant(value)
		if data.is_empty():
			continue
		var signature := JSON.stringify(data)
		if seen.has(signature):
			continue
		seen[signature] = true
		result.append(data)
		for key in ["metadata", "data", "model_data", "asset_data", "model", "asset", "source", "payload", "record", "row"]:
			if data.has(key):
				queue.append(data.get(key))
	return result

func _insert_exact_model_source(entry: Dictionary, source_entry: Dictionary, source_path: String) -> bool:
	var source_scene := _load_external_model_scene(source_path)
	if source_scene == null:
		return false
	var target_parent: Node = host._resolve_studio_3d_parent(host._get_selected_editor_node())
	if not (target_parent is Node3D):
		target_parent = host.placement_parent
	var wrapper := Node3D.new()
	wrapper.name = str(entry.get("name", source_path.get_file().get_basename())).strip_edges()
	if wrapper.name.is_empty():
		wrapper.name = "Model"
	wrapper.set_meta("roblox_class", "Model")
	wrapper.set_meta("block_name", wrapper.name)
	wrapper.set_meta("source_asset_path", source_path)
	(target_parent as Node3D).add_child(wrapper, true)
	wrapper.global_position = host._get_editor_drop_position(10.0)
	wrapper.add_child(source_scene, true)
	_apply_model_source_transform(source_scene, entry, source_entry)
	var mesh_nodes: Array[MeshInstance3D] = []
	host._collect_mesh_instances(source_scene, mesh_nodes)
	if mesh_nodes.is_empty():
		wrapper.queue_free()
		return false
	var model_key := str(entry.get("id", entry.get("draft_id", source_path))).md5_text()
	var selected: Array[Node3D] = []
	for index in range(mesh_nodes.size()):
		var mesh_node := mesh_nodes[index]
		if mesh_node.mesh == null:
			continue
		_configure_exact_mesh(mesh_node, model_key, index, source_path)
		selected.append(mesh_node)
	if selected.is_empty():
		wrapper.queue_free()
		return false
	host._set_selection(selected)
	host._set_editor_selection([wrapper])
	host._sync_explorer_selection()
	host._refresh_explorer()
	host._commit_editor_history("Insert exact model")
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Inserted original model geometry: %s" % wrapper.name
	return true

func _configure_exact_mesh(mesh_node: MeshInstance3D, model_key: String, index: int, source_path: String) -> void:
	mesh_node.add_to_group("studio_parts")
	mesh_node.set_meta("roblox_class", "MeshPart")
	mesh_node.set_meta("shape_type", "MeshPart")
	mesh_node.set_meta("block_name", mesh_node.name)
	mesh_node.set_meta("material_type", "Plastic")
	mesh_node.set_meta("can_collide", true)
	mesh_node.set_meta("transparency", 0.0)
	mesh_node.set_meta("source_asset_path", source_path)
	var active_material := mesh_node.get_active_material(0) as StandardMaterial3D
	if active_material != null:
		mesh_node.set_meta("bobux_color", active_material.albedo_color)
	_cache_exact_model_mesh(mesh_node, model_key, index)
	host._ensure_mesh_materials_double_sided(mesh_node)
	host._update_block_collision(mesh_node)

func _load_external_model_scene(source_path: String) -> Node3D:
	var extension := source_path.get_extension().to_lower()
	if extension in ["glb", "gltf", "fbx"] and FileAccess.file_exists(source_path):
		var document: GLTFDocument = FBXDocument.new() if source_path.get_extension().to_lower() == "fbx" else GLTFDocument.new()
		var state: GLTFState = FBXState.new() if source_path.get_extension().to_lower() == "fbx" else GLTFState.new()
		if document.append_from_file(source_path, state) == OK:
			var scene := document.generate_scene(state) as Node3D
			State.RbxlMaterialCache.enable_embedded_vertex_colors(scene)
			return scene
	if extension == "obj" and FileAccess.file_exists(source_path):
		var obj_mesh_resource := State.RuntimeObjLoaderClass.load_mesh(source_path)
		if obj_mesh_resource is Mesh:
			var obj_root := Node3D.new()
			var obj_mesh := MeshInstance3D.new()
			obj_mesh.name = source_path.get_file().get_basename()
			obj_mesh.mesh = obj_mesh_resource as Mesh
			obj_root.add_child(obj_mesh)
			return obj_root
	if source_path.begins_with("res://") or source_path.begins_with("user://"):
		var loaded := ResourceLoader.load(source_path)
		if loaded is PackedScene:
			return (loaded as PackedScene).instantiate() as Node3D
		if loaded is Mesh:
			var mesh_root := Node3D.new()
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.name = source_path.get_file().get_basename()
			mesh_instance.mesh = loaded as Mesh
			mesh_root.add_child(mesh_instance)
			return mesh_root
	return null

func _apply_model_source_transform(source_scene: Node3D, entry: Dictionary, source_entry: Dictionary) -> void:
	var transform_data: Dictionary = {}
	for candidate in _model_metadata_candidates(entry, source_entry):
		if bool((candidate as Dictionary).get("canonical_transform_baked", false)):
			return
		if (candidate as Dictionary).get("source_model_transform", {}) is Dictionary:
			transform_data = ((candidate as Dictionary).get("source_model_transform", {}) as Dictionary).duplicate(true)
			if not transform_data.is_empty():
				break
	if transform_data.is_empty():
		_normalize_external_model_scene(source_scene)
		return
	source_scene.position = host._vector3_from_variant(transform_data.get("position", Vector3.ZERO), Vector3.ZERO)
	source_scene.rotation_degrees = host._vector3_from_variant(transform_data.get("rotation_degrees", Vector3.ZERO), Vector3.ZERO)
	source_scene.scale = host._vector3_from_variant(transform_data.get("scale", Vector3.ONE), Vector3.ONE)

func _normalize_external_model_scene(source_scene: Node3D) -> void:
	var meshes: Array[MeshInstance3D] = []
	host._collect_mesh_instances(source_scene, meshes)
	if meshes.is_empty():
		return
	var bounds := AABB()
	var has_bounds := false
	for mesh_node in meshes:
		if mesh_node.mesh == null:
			continue
		var local_bounds := mesh_node.mesh.get_aabb()
		var relative := source_scene.global_transform.affine_inverse() * mesh_node.global_transform
		for corner in _aabb_corners(local_bounds):
			var point := relative * corner
			bounds = AABB(point, Vector3.ZERO) if not has_bounds else bounds.expand(point)
			has_bounds = true
	if not has_bounds:
		return
	var max_axis := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if max_axis <= 0.001:
		return
	var uniform_scale := clampf(3.2 / max_axis, 0.04, 24.0)
	var center := bounds.get_center()
	source_scene.scale = Vector3.ONE * uniform_scale
	source_scene.position = Vector3(-center.x * uniform_scale, -bounds.position.y * uniform_scale, -center.z * uniform_scale)

func _aabb_corners(bounds: AABB) -> Array[Vector3]:
	var p := bounds.position
	var e := bounds.position + bounds.size
	return [
		Vector3(p.x, p.y, p.z), Vector3(e.x, p.y, p.z),
		Vector3(p.x, e.y, p.z), Vector3(p.x, p.y, e.z),
		Vector3(e.x, e.y, p.z), Vector3(e.x, p.y, e.z),
		Vector3(p.x, e.y, e.z), Vector3(e.x, e.y, e.z),
	]

func _cache_exact_model_mesh(mesh_node: MeshInstance3D, model_key: String, index: int) -> void:
	if mesh_node == null or mesh_node.mesh == null:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(State.STUDIO_MODEL_CACHE_FOLDER))
	var mesh_copy := mesh_node.mesh.duplicate(true) as Mesh
	if mesh_copy == null:
		return
	for surface_index in range(mesh_copy.get_surface_count()):
		var material := mesh_node.get_active_material(surface_index)
		if material != null:
			var bundled := material.duplicate(true) as Material
			# Importer textures can retain external resource indices even with
			# FLAG_BUNDLE_RESOURCES. Embed their pixels in a fresh ImageTexture.
			for property in bundled.get_property_list():
				if not (int(property.usage) & PROPERTY_USAGE_STORAGE): continue
				var value: Variant = bundled.get(property.name)
				if value is Texture2D:
					var bitmap: Image = value.get_image()
					if bitmap != null and not bitmap.is_empty(): bundled.set(property.name, ImageTexture.create_from_image(bitmap))
			mesh_copy.surface_set_material(surface_index, bundled)
	mesh_node.mesh = mesh_copy
	var resource_path := State.STUDIO_MODEL_CACHE_FOLDER.path_join("%s_%03d.res" % [model_key, index])
	if ResourceSaver.save(mesh_copy, resource_path, ResourceSaver.FLAG_BUNDLE_RESOURCES) == OK:
		mesh_node.set_meta("bobux_mesh_resource_asset", resource_path)

func _toolbox_model_data_from_entry(entry: Dictionary) -> Dictionary:
	var candidates: Array = [entry]
	for key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
		if entry.has(key):
			candidates.append(entry.get(key))
	for candidate in candidates:
		var candidate_dict := _toolbox_dictionary_from_jsonish_variant(candidate)
		if candidate_dict.is_empty():
			continue
		if not _toolbox_extract_parts_from_model_data(candidate_dict).is_empty():
			return candidate_dict
		for nested_key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
			if not candidate_dict.has(nested_key):
				continue
			var nested_dict := _toolbox_dictionary_from_jsonish_variant(candidate_dict.get(nested_key))
			if not _toolbox_extract_parts_from_model_data(nested_dict).is_empty():
				return nested_dict
	return {}

func _toolbox_extract_parts_from_model_data(model_data: Dictionary) -> Array:
	for key in ["parts", "model_parts", "serialized_parts", "blocks", "objects", "nodes", "children"]:
		var candidate: Variant = model_data.get(key, [])
		if candidate is Array:
			var result: Array = []
			var candidate_array := candidate as Array
			for part_variant in candidate_array:
				if part_variant is Dictionary:
					result.append(part_variant)
				elif part_variant is String:
					var parsed_part := _toolbox_dictionary_from_jsonish_variant(part_variant)
					if not parsed_part.is_empty():
						result.append(parsed_part)
			if not result.is_empty():
				return result
	for nested_key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
		if not model_data.has(nested_key):
			continue
		var nested_dict := _toolbox_dictionary_from_jsonish_variant(model_data.get(nested_key))
		if nested_dict.is_empty():
			continue
		var nested_parts := _toolbox_extract_parts_from_model_data(nested_dict)
		if not nested_parts.is_empty():
			return nested_parts
	return []

func _toolbox_dictionary_from_jsonish_variant(value: Variant) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is String:
		var clean := (value as String).strip_edges()
		if clean.is_empty():
			return {}
		var parsed: Variant = JSON.parse_string(clean)
		if parsed is Dictionary:
			return parsed as Dictionary
	return {}

func _calculate_model_parts_pivot(parts: Array) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for part_variant in parts:
		if not (part_variant is Dictionary):
			continue
		var part := part_variant as Dictionary
		sum += host._vector3_from_variant(part.get("position", Vector3.ZERO), Vector3.ZERO)
		count += 1
	if count <= 0:
		return Vector3.ZERO
	return sum / float(count)

func _create_toolbox_model_placeholder_part(entry: Dictionary, source_entry: Dictionary) -> Dictionary:
	var display_name := str(entry.get("name", source_entry.get("name", entry.get("draft_id", "Imported Model")))).strip_edges()
	if display_name.is_empty():
		display_name = "Imported Model"
	return {
		"name": display_name,
		"kind": "ImportedPlaceholder",
		"position": [0.0, 0.0, 0.0],
		"rotation_degrees": [0.0, 0.0, 0.0],
		"scale": [3.0, 2.0, 3.0],
		"color": "ffb347",
		"anchored": true,
		"can_collide": true
	}

func _extract_toolbox_response_array(response: Dictionary) -> Array:
	var data: Variant = response.get("data", [])
	if data is Array:
		return data
	if data is Dictionary:
		for key in ["models", "items", "data"]:
			var nested: Variant = (data as Dictionary).get(key, [])
			if nested is Array:
				return nested
	return []

func _model_part_to_studio_block(model_part: Dictionary) -> Dictionary:
	var kind: String = str(model_part.get("kind", model_part.get("shape", "Block"))).strip_edges()
	var clean_kind := kind.to_lower()
	var shape: String = "Box"
	if clean_kind == "sphere" or clean_kind == "ball":
		shape = "Sphere"
	elif clean_kind == "cylinder" or clean_kind == "tube":
		shape = "Cylinder"
	elif clean_kind == "ramp" or clean_kind == "wedge" or clean_kind == "prism":
		shape = "Wedge"
	return {
		"name": str(model_part.get("name", kind)).strip_edges(),
		"shape": shape,
		"position": host._vector3_from_variant(model_part.get("position", Vector3.ZERO), Vector3.ZERO),
		"rotation_degrees": host._vector3_from_variant(model_part.get("rotation_degrees", Vector3.ZERO), Vector3.ZERO),
		"scale": host._vector3_from_variant(model_part.get("scale", Vector3.ONE), Vector3.ONE),
		"color": host._color_from_array(model_part.get("color", Color.WHITE), Color.WHITE),
		"material": "Plastic",
		"transparency": 0.0,
		"can_collide": bool(model_part.get("can_collide", true)),
		"deals_damage": false,
		"damage_amount": State.DEFAULT_BLOCK_DAMAGE,
		"is_spawn": false
	}

func _load_local_model_draft_entries(limit: int = 96) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if limit <= 0: return result
	# Match Creations' profile, links, ownership, size and recovery checks.
	# Listing a draft must not grant an insert from now-stale cached geometry.
	for item in Drafts.list_local("models", true, true):
		if not str(item.get("preview_thumbnail", "")).begins_with("data:image/png;base64,"):
			item.erase("preview_thumbnail")
		result.append(item)
		if result.size() >= limit: break
	return result

func _get_model_drafts_root_path() -> String:
	return Drafts.root("models")
