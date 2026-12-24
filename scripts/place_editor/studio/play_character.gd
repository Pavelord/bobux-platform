extends "res://scripts/place_editor/studio/controller.gd"

var _play_hud: CanvasLayer

const ImportedTerrain := preload("res://addons/rbxl_importer_v2/smooth_grid_preview.gd")

func _get_workspace_stud_scale() -> float:
	if host.placement_parent != null and host.placement_parent.has_meta("roblox_stud_scale"):
		return clampf(float(host.placement_parent.get_meta("roblox_stud_scale", 1.0)), 0.25, 2.0)
	return 1.0

# Use the original editor camera, not one a startup script may have changed.
# The transient pose is used once; resets and checkpoints stay on the
# authored SpawnLocations. No temporary Part is inserted into the place.
func _test_here_origin(stud_scale: float) -> Variant:
	if host.studio_test_mode != "Test Here" or not host._studio_playtest_preparing: return null
	var snapshot: Dictionary = host.studio_playtest_editor_camera
	if not snapshot.get("transform") is Transform3D or snapshot.get("here_consumed", false): return null
	snapshot["here_consumed"] = true
	var pose: Transform3D = snapshot.transform
	if not pose.is_finite() or pose.basis.z.is_zero_approx(): return null
	var forward := -pose.basis.z.normalized()
	var space: PhysicsDirectSpaceState3D = host.placement_parent.get_world_3d().direct_space_state
	if space == null: return null
	# Do not step through walls. Trim the distance before checking clearance,
	# and fall back to the authored spawn when there is no room in front.
	var reach := 5.0 * stud_scale
	var ray := PhysicsRayQueryParameters3D.create(pose.origin, pose.origin + forward * reach, State.STUDIO_PLAYTEST_COLLISION_MASK)
	ray.hit_from_inside = true
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		reach = pose.origin.distance_to(hit.position) - 1.55 * stud_scale
	var box := BoxShape3D.new()
	box.size = Vector3(3.9, 5.4, 2.0) * stud_scale
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = State.STUDIO_PLAYTEST_COLLISION_MASK
	query.shape = box
	for attempt in 4:
		if reach < stud_scale: break
		var point := pose.origin + forward * reach
		query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 2.7 * stud_scale)
		if space.intersect_shape(query, 1).is_empty(): return point
		reach -= stud_scale
	return null

func _spawn_studio_playtest_player() -> void:
	var profile := OS.get_cmdline_user_args().has("--profile-playtest")
	var started := Time.get_ticks_usec()
	_despawn_studio_playtest_player()
	if host.placement_parent == null or State.STUDIO_PLAYTEST_PLAYER_SCENE == null:
		return
	var player_variant := State.STUDIO_PLAYTEST_PLAYER_SCENE.instantiate()
	if not (player_variant is CharacterBody3D):
		if player_variant != null:
			player_variant.queue_free()
		return
	var player := player_variant as CharacterBody3D
	player.name = "Character"
	player.set_meta("Name", "Character")
	player.set_meta("roblox_class", "Model")
	player.set_meta("bobux_runtime_generated", true)
	player.set_meta("bobux_studio_playtest", true)
	player.set_meta("bobux_world_collision_mask", State.STUDIO_PLAYTEST_COLLISION_MASK)
	player.set("is_ui_preview", false)
	var world_stud_scale := _get_workspace_stud_scale()
	if player.has_method("apply_world_stud_scale"):
		player.call("apply_world_stud_scale", world_stud_scale)
	else:
		player.scale = Vector3.ONE * world_stud_scale
	var display_name := UserSession.username.strip_edges() if UserSession != null else ""
	player.set("display_name", display_name if not display_name.is_empty() else "Player")
	_create_studio_playtest_character_api(player)
	if profile: print("[playtest-spawn] character_api elapsed_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	# On an imported terrain-only place the fallback can be far from zero.
	# Let _ready record the correct physics origin before the first tick;
	# moving afterwards can look like an unauthorized one-frame displacement.
	var surface: Variant = ImportedTerrain.spawn_surface(host.placement_parent)
	var here: Variant = _test_here_origin(world_stud_scale)
	if here is Vector3:
		player.position = host.placement_parent.to_local(here)
	elif surface is Vector3 and host._get_editor_parts().is_empty():
		player.position = host.placement_parent.to_local(surface + Vector3.UP * 0.12)
	host.placement_parent.add_child(player, true)
	if profile: print("[playtest-spawn] character_ready elapsed_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	var authored_spawn := _get_studio_playtest_spawn_global_position()
	var spawn_position: Vector3 = here if here is Vector3 else authored_spawn
	player.global_position = spawn_position
	if player.has_method("set_initial_spawn_position"):
		player.call("set_initial_spawn_position", spawn_position)
	if player.has_method("configure_spawn_points"):
		var spawn_points: Array[Vector3] = []
		for spawn_part in _get_studio_playtest_spawn_parts():
			spawn_points.append(_get_part_respawn_global_position(spawn_part))
		if spawn_points.is_empty():
			spawn_points.append(authored_spawn)
		player.call("configure_spawn_points", spawn_points, spawn_points.find(spawn_position))
	if player.has_method("apply_movement_settings"):
		player.call("apply_movement_settings", host._get_current_player_settings())
	host.studio_playtest_player = player
	if profile: print("[playtest-spawn] spawn_points elapsed_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	if host.camera != null:
		host.camera.current = false
	if LuaScriptEngine != null and LuaScriptEngine.has_method("bind_local_player_character"):
		LuaScriptEngine.bind_local_player_character(player, here is Vector3)
	_ensure_studio_inventory_controller()
	var viewport := _get_studio_subviewport()
	if viewport != null:
		var hud := preload("res://scripts/place_editor/studio/play_hud.gd").new()
		hud.name = "StudioPlayHUD"
		hud.configure(player, host.data_model, host.studio_inventory_controller)
		hud.reset_character = Callable(host, "_reset_studio_playtest_character")
		viewport.add_child(hud)
		_play_hud = hud
	if profile: print("[playtest-spawn] bind_and_inventory elapsed_ms=", (Time.get_ticks_usec() - started) / 1000.0)
	player.reset_physics_interpolation()

func _create_studio_playtest_character_api(player: CharacterBody3D) -> void:
	if player.has_method("ensure_roblox_character_contract"):
		player.call("ensure_roblox_character_contract")
		return
	var humanoid := player.get_node_or_null("Humanoid")
	if humanoid == null:
		humanoid = Node.new()
		humanoid.name = "Humanoid"
		player.add_child(humanoid)
	humanoid.set_meta("roblox_class", "Humanoid")
	humanoid.set_meta("bobux_character_body_instance_id", player.get_instance_id())
	humanoid.set_meta("Health", 100.0)
	humanoid.set_meta("MaxHealth", 100.0)
	humanoid.set_meta("WalkSpeed", player.get_humanoid_walk_speed())
	humanoid.set_meta("JumpPower", player.get_humanoid_jump_power())
	humanoid.set_meta("bobux_runtime_generated", true)
	var proxy_specs := {
		"HumanoidRootPart": Vector3(0.0, 2.3, 0.0),
		"Torso": Vector3(0.0, 3.0, 0.0),
		"Head": Vector3(0.0, 4.6, 0.0),
	}
	for proxy_name_variant in proxy_specs.keys():
		var proxy_name := str(proxy_name_variant)
		var proxy := Node3D.new()
		proxy.name = proxy_name
		proxy.position = proxy_specs[proxy_name_variant]
		proxy.set_meta("roblox_class", "Part")
		proxy.set_meta("bobux_character_part_proxy", true)
		proxy.set_meta("bobux_character_body_instance_id", player.get_instance_id())
		proxy.set_meta("bobux_runtime_generated", true)
		player.add_child(proxy)

func _despawn_studio_playtest_player() -> void:
	if is_instance_valid(_play_hud):
		_play_hud.get_parent().remove_child(_play_hud)
		_play_hud.queue_free()
	_play_hud = null
	if LuaScriptEngine != null and LuaScriptEngine.has_method("unbind_local_player_character"):
		LuaScriptEngine.unbind_local_player_character(host.studio_playtest_player)
	if host.studio_playtest_player != null and is_instance_valid(host.studio_playtest_player):
		host.studio_playtest_player.queue_free()
	host.studio_playtest_player = null
	if host.studio_inventory_controller != null and is_instance_valid(host.studio_inventory_controller):
		host.studio_inventory_controller.queue_free()
	host.studio_inventory_controller = null
	if host.camera != null and is_instance_valid(host.camera):
		host.camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _ensure_studio_inventory_controller() -> void:
	if host.studio_inventory_controller != null and is_instance_valid(host.studio_inventory_controller):
		if host.studio_inventory_controller.has_method("refresh_now"):
			host.studio_inventory_controller.call("refresh_now", true)
		return
	var viewport := _get_studio_subviewport()
	if viewport == null:
		return
	var controller_variant := State.RobloxInventoryControllerClass.new()
	if not (controller_variant is CanvasLayer):
		return
	host.studio_inventory_controller = controller_variant as CanvasLayer
	host.studio_inventory_controller.set("show_local_player_list", true)
	host.studio_inventory_controller.set("show_backpack_button", false)
	host.studio_inventory_controller.set("player_list_top_inset", 72.0)
	host.studio_inventory_controller.call("configure", LuaScriptEngine, host.placement_parent, _get_studio_playtest_player, _resolve_playtest_tool_texture)
	viewport.add_child(host.studio_inventory_controller)

func _resolve_playtest_tool_texture(reference: String) -> String:
	if preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").is_asset_reference(reference):
		var asset_id: String = host._sanitize_numeric_asset_id(reference)
		for extension in ["png", "jpg", "jpeg", "webp"]:
			for suffix in ["asset.", "thumbnail.", ""]:
				for cache_dir: String in preload("res://addons/rbxl_importer_v2/studio_cache.gd").ASSET_DIRS:
					var cached := cache_dir.path_join("%s.%s%s" % [asset_id, suffix, extension])
					if FileAccess.file_exists(cached):
						return cached
		return ""
	return host._resolve_existing_file_path_for_folder(reference, host.current_map_folder)

func _get_studio_subviewport() -> SubViewport:
	if host.viewport_container_node != null and is_instance_valid(host.viewport_container_node):
		return host.viewport_container_node.get_node_or_null("SubViewport") as SubViewport
	return host.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport

func _get_studio_playtest_player() -> CharacterBody3D:
	return host.studio_playtest_player if host.studio_playtest_player != null and is_instance_valid(host.studio_playtest_player) else null

func _get_studio_playtest_spawn_global_position() -> Vector3:
	var fallback_part: Node3D = null
	var fallback_score := -INF
	for part: Node3D in host._get_editor_parts():
		if part == null or not is_instance_valid(part):
			continue
		var is_spawn := bool(part.get_meta("is_spawn", false)) or str(part.get_meta("roblox_class", "")) == "SpawnLocation"
		if is_spawn:
			return _get_part_respawn_global_position(part)
		if not bool(part.get_meta("can_collide", true)):
			continue
		var part_scale := part.global_basis.get_scale().abs()
		var horizontal_area := part_scale.x * part_scale.z
		var flatness := maxf(part_scale.x, part_scale.z) / maxf(part_scale.y, 0.05)
		var score := horizontal_area * minf(flatness, 50.0)
		if score > fallback_score:
			fallback_score = score
			fallback_part = part
	if fallback_part != null:
		return _get_part_respawn_global_position(fallback_part)
	var surface: Variant = ImportedTerrain.spawn_surface(host.placement_parent)
	if surface is Vector3:
		return surface + Vector3.UP * 0.12
	return Vector3(0.0, 8.0, 0.0)

func _get_studio_playtest_spawn_parts() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for part: Node3D in host._get_editor_parts():
		if part != null and is_instance_valid(part) and (bool(part.get_meta("is_spawn", false)) or str(part.get_meta("roblox_class", "")) == "SpawnLocation"):
			result.append(part)
	return result

func _get_part_respawn_global_position(part: Node3D) -> Vector3:
	if part == null or not is_instance_valid(part):
		return Vector3(0.0, 8.0, 0.0)
	var corners: Array[Vector3] = host._get_node_world_corners(part)
	if corners.is_empty():
		return part.global_position + Vector3.UP * 0.6
	var min_point := corners[0]
	var max_point := corners[0]
	for corner in corners:
		min_point = min_point.min(corner)
		max_point = max_point.max(corner)
	return Vector3((min_point.x + max_point.x) * 0.5, max_point.y + 0.12, (min_point.z + max_point.z) * 0.5)

func _prepare_studio_playtest_respawn_triggers() -> void:
	_clear_studio_playtest_respawn_triggers()
	if host.placement_parent == null:
		return
	for part: Node3D in host._get_editor_parts():
		if part == null or not is_instance_valid(part):
			continue
		var shape_type := str(part.get_meta("shape_type", ""))
		var roblox_class := str(part.get_meta("roblox_class", ""))
		var is_respawn_surface := bool(part.get_meta("is_spawn", false)) or roblox_class == "SpawnLocation" or shape_type == "Checkpoint"
		if not is_respawn_surface:
			continue
		var corners: Array[Vector3] = host._get_node_world_corners(part)
		if corners.is_empty():
			continue
		var min_point := corners[0]
		var max_point := corners[0]
		for corner in corners:
			min_point = min_point.min(corner)
			max_point = max_point.max(corner)
		var area := Area3D.new()
		area.name = "RespawnTrigger_%s" % part.name
		area.collision_layer = 0
		area.collision_mask = 1 << 1
		area.monitoring = true
		area.monitorable = false
		area.set_meta("bobux_runtime_generated", true)
		host.placement_parent.add_child(area)
		area.global_position = Vector3((min_point.x + max_point.x) * 0.5, max_point.y + 1.8, (min_point.z + max_point.z) * 0.5)
		var collision := CollisionShape3D.new()
		var trigger_shape := BoxShape3D.new()
		trigger_shape.size = Vector3(maxf(max_point.x - min_point.x, 0.8), 3.6, maxf(max_point.z - min_point.z, 0.8))
		collision.shape = trigger_shape
		area.add_child(collision)
		area.body_entered.connect(_on_studio_respawn_trigger_entered.bind(_get_part_respawn_global_position(part), part.name))
		host.studio_playtest_respawn_triggers.append(area)

func _on_studio_respawn_trigger_entered(body: Node3D, respawn_target: Vector3, checkpoint_name: String) -> void:
	if not host.studio_playtest_active or body == null or body != host.studio_playtest_player:
		return
	if body.has_method("set_respawn_position"):
		body.call("set_respawn_position", respawn_target)
	if host.toolbar_status_label != null:
		host.toolbar_status_label.text = "Checkpoint active: %s" % checkpoint_name

func _clear_studio_playtest_respawn_triggers() -> void:
	for area in host.studio_playtest_respawn_triggers:
		if area != null and is_instance_valid(area):
			area.queue_free()
	host.studio_playtest_respawn_triggers.clear()
