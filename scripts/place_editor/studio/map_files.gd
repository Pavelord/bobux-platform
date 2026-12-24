extends "res://scripts/place_editor/studio/controller.gd"

func _read_json_dictionary(path: String) -> Dictionary:
	return _read_json_dictionary_worker(path)

func _read_json_dictionary_async(path: String, archive_part_properties: bool = false) -> Dictionary:
	var worker := Thread.new()
	var start_error := worker.start(_read_json_dictionary_worker.bind(path, archive_part_properties))
	if start_error != OK:
		return _read_json_dictionary_worker(path, archive_part_properties)
	while worker.is_alive():
		await host.get_tree().process_frame
	var result: Variant = worker.wait_to_finish()
	return result if result is Dictionary else {}

static func _read_json_dictionary_worker(path: String, archive_part_properties: bool = false) -> Dictionary:
	var parsed: Variant = State.MapJson.read_document(path, archive_part_properties)
	return parsed if parsed is Dictionary else {}

func _write_json_dictionary_async(path: String, data: Dictionary, measure: bool = false) -> Dictionary:
	var worker := Thread.new()
	var start_error := worker.start(_write_json_dictionary_worker.bind(path, data, measure))
	if start_error != OK:
		return _write_json_dictionary_worker(path, data, measure)
	while worker.is_alive():
		await host.get_tree().process_frame
	var result: Variant = worker.wait_to_finish()
	return result if result is Dictionary else {"ok": false, "error": "JSON writer returned no result."}

static func _write_json_dictionary_worker(path: String, data: Dictionary, measure: bool = false) -> Dictionary:
	if not measure:
		return State.MapJson.write_document(path, data)
	# Return the timing with the existing result. No shared profile or scene
	# object is touched by the worker.
	var start := Time.get_ticks_usec()
	var result := State.MapJson.write_document(path, data)
	result["worker_write_us"] = Time.get_ticks_usec() - start
	return result

func _extract_cloud_map_id(payload: Variant) -> String:
	if payload is Dictionary:
		if payload.has("id"):
			return str(payload["id"]).strip_edges()
		if payload.has("map_id"):
			return str(payload["map_id"]).strip_edges()
		if payload.has("data"):
			return _extract_cloud_map_id(payload["data"])
	if payload is Array and not payload.is_empty():
		return _extract_cloud_map_id(payload[0])
	return ""

func _extract_cloud_map_version(payload: Variant, fallback: String = "") -> String:
	if payload is Dictionary:
		if payload.has("cloud_version_id"):
			return str(payload["cloud_version_id"]).strip_edges()
		if payload.has("version_id"):
			return str(payload["version_id"]).strip_edges()
		if payload.has("updated_at"):
			return str(payload["updated_at"]).strip_edges()
		if payload.has("data"):
			return _extract_cloud_map_version(payload["data"], fallback)
	if payload is Array and not payload.is_empty():
		return _extract_cloud_map_version(payload[0], fallback)
	return fallback.strip_edges()

func _save_map(folder: String, update_session: bool = true, profile: RefCounted = null) -> bool:
	var key := ProjectSettings.globalize_path(folder).simplify_path()
	if OS.get_name() == "Windows":
		key = key.to_lower()
	if host._saving_map_folders.has(key):
		return false
	host._saving_map_folders[key] = true
	var saved := await _save_map_impl(folder, update_session, profile if not update_session else null)
	host._saving_map_folders.erase(key)
	return saved

func _save_map_impl(folder: String, update_session: bool = true, profile: RefCounted = null) -> bool:
	if folder.strip_edges().is_empty(): return false
	if host.roblox_terrain_editor != null:
		host.roblox_terrain_editor.end_stroke()
	if update_session:
		UserSession.ensure_current_storage()
	host._ensure_directory_path(folder)
	if DirAccess.open(folder) == null: return false
	if not State.PublishTarget.read_local_meta(folder).ok:
		if host.toolbar_status_label: host.toolbar_status_label.text = "Save stopped. Recover meta.json before saving."
		return false
	var mode_settings: Dictionary = host._collect_mode_settings_for_save(folder)

	var blocks_data := []
	var editor_parts: Array[Node3D] = host._get_editor_parts()
	if profile != null:
		profile.mark("map_setup_us")
		profile.begin_loop(editor_parts.size())

	for child_index in range(editor_parts.size()):
		var child := editor_parts[child_index] as Node3D
		if child == null:
			continue
		if child.is_in_group("studio_parts"):
			var world_transform := child.global_transform
			var world_scale := world_transform.basis.get_scale().abs()
			var world_rotation := world_transform.basis.orthonormalized().get_euler()
			var shape_type: String = child.get_meta("shape_type", "Box")
			var col: Color = host._get_bobux_block_color(child, Color.WHITE)
			var block_entry := {
				"name": child.get_meta("block_name", child.name),
				"px": snappedf(world_transform.origin.x, 0.01),
				"py": snappedf(world_transform.origin.y, 0.01),
				"pz": snappedf(world_transform.origin.z, 0.01),
				"rx": snappedf(rad_to_deg(world_rotation.x), 0.01),
				"ry": snappedf(rad_to_deg(world_rotation.y), 0.01),
				"rz": snappedf(rad_to_deg(world_rotation.z), 0.01),
				"sx": snappedf(world_scale.x, 0.01),
				"sy": snappedf(world_scale.y, 0.01),
				"sz": snappedf(world_scale.z, 0.01),
				"cr": snappedf(col.r, 0.01),
				"cg": snappedf(col.g, 0.01),
				"cb": snappedf(col.b, 0.01),
				"ca": snappedf(col.a, 0.01),
				# Canonical RGBA value used by Studio, cloud storage and gameplay.
				# Legacy cr/cg/cb fields stay for backwards compatibility.
				"color": [col.r, col.g, col.b, col.a],
				"shape": shape_type,
				"material": child.get_meta("material_type", "Plastic"),
				"transparency": child.get_meta("transparency", 0.0),
				"can_collide": child.get_meta("can_collide", true),
				"anchored": child.get_meta("anchored", true),
				"deals_damage": child.get_meta("deals_damage", false),
				"damage_amount": child.get_meta("damage_amount", State.DEFAULT_BLOCK_DAMAGE),
				"is_spawn": child.get_meta("is_spawn", false)
			}
			block_entry["bobux_world_transform"]=preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").transform_record(world_transform)
			if child is MeshInstance3D:
				var primitive_record:=preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").mesh_record(child.mesh)
				if not primitive_record.is_empty(): block_entry["bobux_primitive_mesh"]=primitive_record
			for meta_key in [
				"roblox_ref", "roblox_class", "roblox_material_id",
				"roblox_mesh_id", "roblox_texture_id",
				"roblox_mesh_exact_asset", "roblox_mesh_json_asset",
				"roblox_texture_asset_file",
				"roblox_proxy_geometry", "roblox_mesh_deferred", "roblox_csg_embedded_hull",
				"bobux_mesh_resource_asset", State.AuthoredPartDetails.KEY, "bobux_ai_effects",
				"bobux_ai_interaction", "bobux_physics_mode",
				"bobux_physics_mass", "bobux_physics_friction",
				"bobux_physics_bounce", "bobux_physics_gravity_scale",
				"bobux_physics_linear_damp", "bobux_physics_angular_damp"
			]:
				if child.has_meta(meta_key):
					block_entry[meta_key] = child.get_meta(meta_key)
			if child.has_meta("roblox_properties") and child.get_meta("roblox_properties") is Dictionary:
				block_entry["roblox_properties"] = (child.get_meta("roblox_properties") as Dictionary).duplicate(true)
			if child.has_meta(State.DeferredPartProperties.STORE_KEY):
				block_entry[State.DeferredPartProperties.STORE_KEY] = child.get_meta(State.DeferredPartProperties.STORE_KEY)
				block_entry[State.DeferredPartProperties.OFFSET_KEY] = child.get_meta(State.DeferredPartProperties.OFFSET_KEY)
			var instance_metadata := preload("res://addons/roblox_studio/studio_metadata_history.gd").capture(child)
			var saved_properties: Dictionary = block_entry.get("roblox_properties", {})
			saved_properties["Attributes"] = instance_metadata.attributes
			saved_properties["Tags"] = instance_metadata.tags
			block_entry["roblox_properties"] = saved_properties
			if child.has_meta("roblox_special_mesh") and child.get_meta("roblox_special_mesh") is Dictionary:
				block_entry["roblox_special_mesh"] = (child.get_meta("roblox_special_mesh") as Dictionary).duplicate(true)
			blocks_data.append(block_entry)
		if profile.should_pause(child_index, 256) if profile != null else (child_index > 0 and child_index % 256 == 0):
			await host.get_tree().process_frame
			if profile != null:
				profile.resumed()
	if profile != null:
		profile.end_loop("blocks")

	var time_val = host.time_slider.value if host.time_slider else 12.0
	var lighting: Variant = host.current_roblox_environment_settings.get("lighting")
	if lighting is Dictionary:
		time_val = preload("res://addons/roblox_studio/roblox_lighting_values.gd").clock_hours(lighting, time_val)
	if profile != null:
		await host._store_block_asset_files(blocks_data, folder, profile)
	else:
		await host._store_block_asset_files(blocks_data, folder)
	var runtime_objects: Array[Dictionary] = await host._collect_runtime_objects_for_save()
	if profile != null:
		profile.mark("runtime_collect_us")
	if not await host._store_runtime_object_asset_files(runtime_objects, folder):
		if host.toolbar_status_label: host.toolbar_status_label.text = "Save canceled: could not verify a local image on a Part."
		return false
	if profile != null:
		profile.mark("runtime_store_us")
	if host.data_model != null and host.data_model.has_method("build_manifest"):
		var authored_manifest: Variant = host.data_model.call("build_manifest", host.current_roblox_place_manifest, true)
		if authored_manifest is Dictionary:
			host.current_roblox_place_manifest = (authored_manifest as Dictionary).duplicate(false)
	host.current_roblox_place_manifest = preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").bind_runtime_assets(host.current_roblox_place_manifest, runtime_objects)
	if not host._store_manifest_asset_files(host.current_roblox_place_manifest, folder):
		if host.toolbar_status_label: host.toolbar_status_label.text = "Save canceled: could not verify a local image in the place."
		return false
	var data = {
		"time_of_day": time_val,
		"editor_camera": preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").transform_record(host.camera.global_transform),
		"player_settings": host._get_current_player_settings(),
		"mode_settings": mode_settings,
		"blocks": blocks_data,
		"runtime_objects": runtime_objects,
		"roblox_manifest": host.current_roblox_place_manifest.duplicate(false)
	}

	if profile != null:
		profile.mark("manifest_us")
	data = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").prepare_document(data)
	if profile != null:
		profile.mark("attributes_us")
	var measure := profile != null and bool(profile.recording)
	var write_result: Dictionary = await _write_json_dictionary_async(folder + "/map_data.json", data, measure)
	if measure:
		profile.mark("writer_wall_us")
		profile.metrics["worker_write_us"] = int(write_result.get("worker_write_us", 0))
		profile.metrics["bytes"] = int(write_result.get("bytes", 0))
	if not bool(write_result.get("ok", false)):
		push_error("[Studio] Could not save map_data.json: %s" % str(write_result.get("error", "unknown error")))
		return false
	print("[Studio] Saved to %s (%d blocks, %.2f MB)" % [
		folder,
		blocks_data.size(),
		float(write_result.get("bytes", 0)) / 1048576.0
	])

	if not _save_map_meta(folder, "", update_session): return false
	if profile != null:
		profile.mark("map_meta_us")

	# Take screenshot only if user hasn't set a custom icon
	if not host.custom_icon_set and DisplayServer.get_name() != "headless":
		var viewport := host.get_viewport()
		var viewport_texture := viewport.get_texture() if viewport != null else null
		var image := viewport_texture.get_image() if viewport_texture != null else null
		if image != null and not image.is_empty():
			image.save_png(folder + "/icon.png")
	return true

func _load_map_from_folder(folder: String) -> void:
	var data := await _read_json_dictionary_async(folder.path_join("map_data.json"), true)
	if data.is_empty():
		print("[Studio] Failed to parse map data.")
		return
	await _load_map_document(data, folder)

func _load_map_document(data: Dictionary, folder: String) -> void:
	var opened := Time.get_ticks_msec()
	var legacy := preload("res://maps/lost_star/place.gd")
	if legacy.supports(data):
		data = legacy.upgrade(data, folder)
		if data.is_empty():
			push_error("[Studio] Could not restore assets for the older place file.")
			return
	host._trace_playtest_load("open_json", opened)
	if data.has("initialize_studio_template"):
		var template_id:=str(data.initialize_studio_template)
		if preload("res://addons/roblox_studio/studio_place_templates.gd").load_document(template_id).is_empty():
			push_warning("Unknown native template: "+template_id)
			return
		host._clear_map_for_rbxl_import()
		host.current_map_folder=folder
		await host._create_native_place_template(template_id)
		# Opening a native template must not promote it into a saved place.
		return
	host.current_map_folder = folder
	var viewport: SubViewport = host._get_studio_subviewport()
	var previous_disable_3d := viewport.disable_3d if viewport != null else false
	if viewport != null: viewport.disable_3d = true

	for block in host._get_editor_parts():
		block.queue_free()
	_clear_authored_terrain_for_load()
	host._clear_runtime_object_nodes()
	await host.get_tree().process_frame

	if host.time_slider and data.has("time_of_day"):
		host.time_slider.value = data["time_of_day"]
	host._apply_player_settings_to_ui(data.get("player_settings", host._get_default_player_settings()))
	host.current_roblox_place_manifest = data.get("roblox_manifest", {}) if data.get("roblox_manifest", {}) is Dictionary else {}
	var saved_scale: Variant=host.current_roblox_place_manifest.get("stud_scale",1.0)
	if typeof(saved_scale) in [TYPE_FLOAT,TYPE_INT] and is_finite(float(saved_scale)) and float(saved_scale)>=.25 and float(saved_scale)<=2.0:
		host.placement_parent.set_meta("roblox_stud_scale",float(saved_scale))
		if is_instance_valid(host.data_model): host.data_model.set_meta("roblox_stud_scale",float(saved_scale))
	host._clear_roblox_gui_preview()
	host._apply_mode_settings_to_ui(data.get("mode_settings", host._get_default_mode_settings()), folder)
	# New documents start without an editor guide, just like File > New.
	# Do this only after a successful read; a rejected open keeps the old UI.
	host._toggle_grid_visibility(false)

	var blocks: Array = data.get("blocks", [])
	var loaded_meshes := {}
	var mesh_shapes := {}
	var loaded_block_count := 0
	var slice_started := Time.get_ticks_usec()
	for block_data in blocks:
		loaded_block_count += 1
		if loaded_block_count % 256 == 0 or Time.get_ticks_usec() - slice_started >= 4000:
			if host.toolbar_status_label: host.toolbar_status_label.text = "Loading parts %d/%d..." % [loaded_block_count, blocks.size()]
			await host.get_tree().process_frame
			slice_started = Time.get_ticks_usec()
		var target_parent = host.placement_parent if host.placement_parent else host
		var pos := Vector3(
			block_data.get("px", 0.0),
			block_data.get("py", 0.0),
			block_data.get("pz", 0.0)
		)
		var col: Color = host._color_from_block_data(block_data, Color.WHITE)
		var shape: String = block_data.get("shape", "Box")
		var deals_damage: bool = block_data.get("deals_damage", false)
		var damage_amount: float = float(block_data.get("damage_amount", State.DEFAULT_BLOCK_DAMAGE))
		if shape == "KillPart":
			shape = "Box"
			deals_damage = true
			damage_amount = maxf(damage_amount, 100.0)
		if block_data.get("is_spawn", false) and shape == "Box":
			shape = "Spawn"
		var mat_type: String = block_data.get("material", "Plastic")
		var transparency: float = block_data.get("transparency", 0.0)
		var can_collide: bool = block_data.get("can_collide", true)
		var block_name: String = block_data.get("name", shape + "_block")

		if shape == "Obby1" or shape == "Obby2":
			var scene_path = "res://maps/templates/" + shape.to_lower() + "/" + shape.to_lower() + ".tscn"
			if ResourceLoader.exists(scene_path):
				var scene = load(scene_path)
				var inst = scene.instantiate()
				inst.position = pos
				inst.rotation_degrees = Vector3(
					block_data.get("rx", 0.0), block_data.get("ry", 0.0), block_data.get("rz", 0.0)
				)
				var b_scale = Vector3(
					block_data.get("sx", 1.0), block_data.get("sy", 1.0), block_data.get("sz", 1.0)
				)
				inst.scale = b_scale
				inst.add_to_group("studio_parts")
				inst.set_meta("block_name", block_name)
				inst.set_meta("shape_type", shape)
				inst.set_meta("material_type", "Plastic")
				inst.set_meta("can_collide", false)
				inst.set_meta("transparency", 0.0)
				inst.set_meta("is_spawn", false)
				host._restore_saved_roblox_block_metadata(inst, block_data)
				host._update_block_collision(inst)
				target_parent.add_child(inst)
				if block_data.has("bobux_world_transform"): preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").apply_world(inst,block_data.bobux_world_transform)
			continue

		var mesh_inst: MeshInstance3D = host._build_imported_block_instance(shape, col, mat_type, transparency, can_collide, block_name)
		if block_data.has("bobux_primitive_mesh"):
			var saved_mesh:=preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").mesh_from_record(block_data.bobux_primitive_mesh)
			if saved_mesh!=null:
				saved_mesh.surface_set_material(0,mesh_inst.get_active_material(0))
				mesh_inst.mesh=saved_mesh
			else: push_warning("Invalid primitive geometry record in "+block_name)
		# Legacy sx/sy/sz are rounded to hundredths and can be zero on
		# thin imported parts. Build colliders from the canonical basis.
		var exact_import: bool = block_data.has("roblox_ref") and block_data.has("bobux_world_transform") \
			and preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").apply_world(mesh_inst, block_data.bobux_world_transform, true)
		if exact_import:
			mesh_inst.set_meta("Name", block_name)
		else:
			mesh_inst.position = pos
			mesh_inst.rotation_degrees = Vector3(
				block_data.get("rx", 0.0),
				block_data.get("ry", 0.0),
				block_data.get("rz", 0.0)
			)
			mesh_inst.scale = Vector3(
				block_data.get("sx", 1.0),
				block_data.get("sy", 1.0),
				block_data.get("sz", 1.0)
			)
		mesh_inst.set_meta("is_spawn", shape == "Spawn")
		mesh_inst.set_meta("deals_damage", deals_damage)
		mesh_inst.set_meta("damage_amount", damage_amount)
		host._restore_saved_roblox_block_metadata(mesh_inst, block_data)
		host._apply_saved_roblox_part_material(mesh_inst, block_data)
		host._apply_saved_bobux_mesh_resource(mesh_inst, block_data, folder)
		host._apply_saved_roblox_mesh_asset(mesh_inst, block_data, folder, loaded_meshes)
		mesh_inst.set_meta("bobux_color", col)
		host._update_block_collision(mesh_inst, mesh_shapes)
		target_parent.add_child(mesh_inst)
		if block_data.has("bobux_world_transform") and (not exact_import or target_parent.global_transform != Transform3D.IDENTITY):
			preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").apply_world(mesh_inst, block_data.bobux_world_transform)
		State.RbxlMaterialCache.sync_texture_scale(mesh_inst, host._get_workspace_stud_scale())
		if loaded_block_count % 4096 == 0:
			host._trace_playtest_load("open_parts_%d" % loaded_block_count, opened)

	host._trace_playtest_load("open_parts", opened)
	host._load_runtime_objects_from_map(data.get("runtime_objects", []))
	host._trace_playtest_load("open_objects", opened)
	var opening: Dictionary = host.current_roblox_place_manifest
	if await host._install_roblox_manifest_data_model_preview():
		if host.current_map_folder == folder and is_same(host.current_roblox_place_manifest, opening):
			preload("res://addons/roblox_studio/studio_attachment_properties.gd").restore_loaded_frames(host, blocks)
	host._apply_place_lighting()
	if data.has("editor_camera"):
		preload("res://addons/roblox_runtime/bobux_geometry_codec.gd").apply_world(host.camera, data.editor_camera)
		host._reset_studio_camera_interpolation()
	if is_instance_valid(viewport): viewport.disable_3d = previous_disable_3d
	host._trace_playtest_load("open_datamodel", opened)
	print("[Studio] Loaded %d blocks from %s" % [blocks.size(), folder])
	host._refresh_explorer()

func _clear_authored_terrain_for_load() -> void:
	if host.placement_parent == null:
		return
	for child in host.placement_parent.get_children():
		if str(child.get_meta("roblox_class", "")) == "Terrain" or child.is_in_group("studio_terrain"):
			child.queue_free()

func _normalize_map_name(raw_name: String) -> String:
	var clean_name := raw_name.strip_edges()
	if clean_name.is_empty():
		return "Untitled Place"
	return clean_name

func _sanitize_map_folder_name(display_name: String) -> String:
	var clean_name := _normalize_map_name(display_name)
	for illegal_char in State.ILLEGAL_MAP_NAME_CHARS:
		clean_name = clean_name.replace(illegal_char, "_")
	while clean_name.ends_with(".") or clean_name.ends_with(" "):
		clean_name = clean_name.left(-1)
	return "Untitled Place" if clean_name.is_empty() else clean_name

func _get_unique_map_folder_name(base_folder_name: String) -> String:
	var clean_folder_name := _sanitize_map_folder_name(base_folder_name)
	var maps_dir := DirAccess.open(UserSession.get_maps_root_path())
	if maps_dir == null or not (maps_dir.dir_exists(clean_folder_name) or maps_dir.file_exists(clean_folder_name) or maps_dir.is_link(clean_folder_name)):
		return clean_folder_name

	var suffix := 2
	var candidate := "%s %d" % [clean_folder_name, suffix]
	while maps_dir.dir_exists(candidate) or maps_dir.file_exists(candidate) or maps_dir.is_link(candidate):
		suffix += 1
		candidate = "%s %d" % [clean_folder_name, suffix]
	return candidate

func _load_map_meta(folder: String) -> Dictionary:
	return State.PublishTarget.read_local_meta(folder).meta

func _save_map_meta(folder: String, description: String = "", update_session: bool = true) -> bool:
	var saved := State.PublishTarget.read_local_meta(folder)
	if not saved.ok: return false
	var meta: Dictionary = saved.meta
	meta["name"] = _normalize_map_name(host.current_map_name)
	meta["draft_unsaved"] = false
	var drafts := preload("res://addons/roblox_studio/studio_animation_draft_index.gd").index(host.placement_parent)
	if drafts.is_empty():
		meta.erase("animation_drafts")
	else:
		meta["animation_drafts"] = drafts
	if not meta.has("creator") or str(meta.get("creator", "")).is_empty():
		meta["creator"] = UserSession.username if UserSession.is_logged_in else "Unknown"
	if description != "":
		meta["description"] = description
	elif not meta.has("description"):
		meta["description"] = ""

	if not State.PublishTarget.write_meta(folder, meta): return false
	if update_session:
		UserSession.unmark_deleted_game(str(meta.get("cloud_map_id", meta.get("map_id", ""))).strip_edges(), str(meta.get("name", "")).strip_edges())
	return true
