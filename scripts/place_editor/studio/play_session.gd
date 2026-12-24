extends "res://scripts/place_editor/studio/controller.gd"

const ClockValues := preload("res://addons/roblox_studio/roblox_lighting_values.gd")
const ClockProfile := preload("res://addons/roblox_runtime/roblox_lighting_profile.gd")

# Non-owning Node identities. Only the bindings, not the VM or authored map,
# belong to this controller. The viewport Sun is shared by Run and Edit.
var _clock_world: Node3D
var _clock_model: RobloxDataModel
var _clock_service: Node
var _clock_sun: DirectionalLight3D
var _clock_basis: Basis
var _clock_generation := -1
var _clock_hour := 0.0
var _clock_moved := false
var _clock_links: Array = []
var _clock_latitude := 0.0
var _latitude_link: Variant

func _start_studio_playtest() -> void:
	State.ViewportDrag.cancel(host)
	if host.studio_operation_busy:
		host._is_studio_editing_locked(true)
		return
	if host.studio_playtest_active or host._studio_playtest_stopping:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Play test already running"
		return
	if host.roblox_terrain_editor != null:
		host.roblox_terrain_editor.close()
	# Latch the session before yielding. Shift+F5 or closing the window in
	# this first frame must cancel the capture, never start Play afterwards.
	host._clear_roblox_gui_preview()
	var playtest_started := Time.get_ticks_msec()
	host.studio_playtest_generation += 1
	var playtest_generation := host.studio_playtest_generation
	if host.current_editor_tool=="color":host._set_shape("Select")
	host.studio_playtest_editor_camera={"transform":host.camera.global_transform,"fov":host.camera.fov,"projection":host.camera.projection,"size":host.camera.size,"near":host.camera.near,"far":host.camera.far,"keep_aspect":host.camera.keep_aspect,"h_offset":host.camera.h_offset,"v_offset":host.camera.v_offset}
	host.studio_playtest_active = true
	host.studio_playtest_paused = false
	_set_studio_playtest_preparing(true)
	host._open_operation_progress(host.tr("Starting Play test"), "", _stop_studio_playtest)
	host._show_operation_stage(host.tr("Saving the editable scene"))
	# Generated and edited scripts open their own document. Play must bring the
	# game viewport back before locking editor controls and routing input.
	host._show_viewport_document()
	host._set_studio_playtest_ui_locked(true)
	if not host.current_music_source_paths.is_empty(): host._play_studio_music(0)
	if host.studio_music_toggle_enabled and is_instance_valid(host.studio_music_player):
		host.studio_music_toggle_gui = preload("res://scripts/ui/mode_music_toggle.gd").attach(host, host.studio_music_player)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Preparing Play test scene..."
	var snapshot: Dictionary = await host._capture_playtest_scene_snapshot_async("PlayTestSnapshot", playtest_generation)
	if not _session_current(playtest_generation):
		return
	if snapshot.is_empty():
		await _stop_studio_playtest()
		if not is_instance_valid(host): return
		host._open_operation_progress(host.tr("Starting Play test"))
		host._operation_progress.call("show_failure", host.tr("Play test could not start"), host.tr("Could not save a Play checkpoint. The editable place was kept."))
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Couldn't create a Play test checkpoint. The current place was kept."
		return
	host.studio_playtest_snapshot = snapshot
	_trace_playtest_load("snapshot", playtest_started)
	# Drain the editor preview's queued UI deletions before starting physics
	# and scripts. The detached checkpoint is now owned by the active session.
	await host.get_tree().process_frame
	if not _session_current(playtest_generation):
		return
	# DataModel edits update current_roblox_place_manifest at their mutation
	# boundary. Re-serializing thousands of imported instances here made Play
	# spend minutes rebuilding an unchanged map before the first frame.
	# The interactive PlayerGui is rebuilt after the playtest character and its
	# live player containers exist. Building the same multi-thousand-control GUI
	# here as well doubled Play startup time on imported places.
	host._clear_roblox_gui_preview()
	host._set_shape("Select")
	host._clear_selection()
	host._show_operation_stage(host.tr("Preparing physics"))
	await _activate_studio_playtest_dynamic_parts(playtest_generation)
	if not _session_current(playtest_generation):
		return
	_trace_playtest_load("physics", playtest_started)
	if DisplayServer.get_name() != "headless" and host._get_editor_parts().size() >= 4096:
		var batches := State.PlaytestRenderBatches.build(host.placement_parent, true)
		if OS.get_cmdline_user_args().has("--profile-playtest"):
			print("[playtest-render] ", batches)
		_trace_playtest_load("render_batches", playtest_started)
	if LuaScriptEngine != null and LuaScriptEngine.has_method("reset_runtime_diagnostics"):
		LuaScriptEngine.reset_runtime_diagnostics()
	host.placement_parent.set_meta("_bobux_place_started_usec", Time.get_ticks_usec())
	host.placement_parent.remove_meta(LuaScriptEngine.SERVER_CLOSING_META)
	host.placement_parent.set_meta("_bobux_studio_playtest_simulating", true)
	_bind_play_clock(playtest_generation)
	State.RobloxNoCollision.refresh_world(host.placement_parent)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Preparing Play test scripts..."
	host._show_operation_stage(host.tr("Starting server scripts"))
	await host.get_tree().process_frame
	if not _session_current(playtest_generation):
		return
	var server_report: Dictionary = await host._run_studio_playtest_server_scripts(playtest_generation)
	_trace_playtest_load("server_queued", playtest_started)
	if not _session_current(playtest_generation):
		return
	await _await_playtest_script_startup(playtest_generation, "server", server_report.get("startup_ids", {}))
	_trace_playtest_load("server_ready", playtest_started)
	if not _session_current(playtest_generation):
		return
	if host.studio_test_mode=="Run":
		_set_studio_playtest_preparing(false)
		host.camera.make_current()
		if host.toolbar_status_label: host.toolbar_status_label.text="Run: server simulation without a player"
		host._refresh_studio_test_control_states()
		return
	# Roblox starts server scripts before the first character joins. Client
	# scripts run only after StarterGui/StarterPack/StarterPlayer templates have
	# been cloned into their live player containers.
	await host.get_tree().process_frame
	if not _session_current(playtest_generation):
		return
	host._prepare_studio_playtest_respawn_triggers()
	host._show_operation_stage(host.tr("Spawning the character"))
	host._spawn_studio_playtest_player()
	_trace_playtest_load("spawn", playtest_started)
	var hunt: Variant = host._authored_mode.get(State.WinterHuntRuntime.KEY)
	if State.WinterHuntRuntime.supports(hunt):
		_mount_hunt(hunt)
	await host.get_tree().process_frame
	if not _session_current(playtest_generation):
		return
	# PlayerGui is created while the local player is bound. Rebuild the visual
	# HUD now so its buttons target those live clones instead of StarterGui.
	host._show_operation_stage(host.tr("Building PlayerGui"))
	await host._refresh_roblox_gui_preview()
	if not _session_current(playtest_generation):
		return
	_trace_playtest_load("gui", playtest_started)
	await host.get_tree().process_frame
	if not _session_current(playtest_generation):
		return
	LuaScriptEngine.begin_initial_client_load(host.placement_parent)
	var client_report: Dictionary = await host._run_studio_playtest_local_scripts(playtest_generation)
	if not _session_current(playtest_generation):
		return
	_trace_playtest_load("client_queued", playtest_started)
	await _await_playtest_script_startup(playtest_generation, "client", client_report.get("startup_ids", {}))
	_trace_playtest_load("client_ready", playtest_started)
	if not _session_current(playtest_generation):
		return
	_set_studio_playtest_preparing(false)
	var started_total := int(server_report.get("started", 0)) + int(client_report.get("started", 0))
	var failed_total := int(server_report.get("failed", 0)) + int(client_report.get("failed", 0))
	var inactive_total := (
		int(server_report.get("skipped_context", 0)) + int(server_report.get("skipped_disabled", 0))
		+ int(client_report.get("skipped_context", 0)) + int(client_report.get("skipped_disabled", 0))
	)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Play test: %d running, %d rejected, %d inactive" % [
			started_total,
			failed_total,
			inactive_total,
		]

func _session_current(generation: int) -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() \
		and host.studio_playtest_active and generation == host.studio_playtest_generation

func _clock_scope_valid() -> bool:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion(): return false
	if host.studio_playtest_generation != _clock_generation or host.studio_test_mode not in ["Run", "Test", "Test Here"]: return false
	var peer: MultiplayerPeer = host.multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer: return false
	for item in [_clock_world, _clock_model, _clock_service, _clock_sun]:
		if not is_instance_valid(item) or not item.is_inside_tree() or item.is_queued_for_deletion(): return false
		if item.has_meta("room_id") or item.has_meta("bobux_network_role") or item.has_meta("_bobux_replica_workspace_id"): return false
	return host.placement_parent == _clock_world and host.data_model == _clock_model and host.sun_light == _clock_sun \
		and host.is_ancestor_of(_clock_world) and _clock_world.get_parent() == _clock_sun.get_parent() \
		and _clock_model.get_parent() == _clock_world.get_parent() and _clock_model.get_workspace() == _clock_world \
		and _clock_model.lighting == _clock_service and _clock_service.get_parent() == _clock_model \
		and _clock_service.get_meta("roblox_class", "") == "Lighting" and is_same(_clock_service.get_meta("is_roblox_service", false), true) \
		and is_same(_clock_world.get_meta("_bobux_studio_workspace", false), true) \
		and is_same(_clock_world.get_meta("_bobux_studio_playtest_simulating", false), true)


func _bind_play_clock(generation: int) -> void:
	if not _session_current(generation) or host._studio_playtest_stopping or not is_instance_valid(host.data_model): return
	_unbind_play_clock()
	if not is_instance_valid(host.placement_parent) or not is_instance_valid(host.data_model.lighting) or not is_instance_valid(host.sun_light): return
	_clock_generation = generation
	_clock_world = host.placement_parent
	_clock_model = host.data_model
	_clock_service = _clock_model.lighting
	_clock_sun = host.sun_light
	if not _clock_scope_valid():
		_unbind_play_clock()
		return
	var initial: Variant = _clock_service.get_meta("roblox_properties", {})
	var record: Dictionary = initial if initial is Dictionary else {}
	_clock_hour = ClockValues.clock_hours(record)
	_clock_latitude = _effective_latitude(record)
	_clock_basis = _clock_sun.basis
	# Install before any test scripts. Both primary names can notify first.
	var source: Variant = LuaScriptEngine.BobuxInstance.wrap(_clock_service)
	var update := _play_clock_changed.bind(generation)
	for key in ["ClockTime", "TimeOfDay"]:
		_clock_links.append(source.GetPropertyChangedSignal(key).Connect(update))
	_latitude_link = source.GetPropertyChangedSignal("GeographicLatitude").Connect(_play_clock_changed.bind(generation, true))
	host.tree_exiting.connect(_unbind_play_clock, CONNECT_ONE_SHOT)


func _effective_latitude(props: Dictionary) -> float:
	return clampf(ClockValues.number(props.get("GeographicLatitude"), 41.733), -90.0, 90.0)


func _play_clock_changed(generation: int, from_latitude: bool = false) -> void:
	if generation != _clock_generation or not _session_current(generation) or host._studio_playtest_stopping: return
	if not _clock_scope_valid(): return
	var props: Variant = _clock_service.get_meta("roblox_properties", {})
	if not props is Dictionary: return
	var hour: float
	if from_latitude:
		var raw: Variant = props.get("GeographicLatitude")
		if typeof(raw) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw)): return
		# A latitude-only edit need not have populated both clock aliases.
		hour = ClockValues.clock_hours(props)
	else:
		if typeof(props.get("ClockTime")) not in [TYPE_INT, TYPE_FLOAT]: return
		hour = float(props["ClockTime"])
		if not is_finite(hour) or hour < 0.0 or hour >= 24.0: return
		if props.get("TimeOfDay") != ClockValues.clock_text(hour): return
	# Re-read the committed pair so a time alias following a nested latitude
	# write cannot apply stale values or rotate the light twice.
	var latitude := _effective_latitude(props)
	if absf(hour - _clock_hour) < 1e-12 and absf(latitude - _clock_latitude) < 1e-12: return
	_clock_hour = hour
	_clock_latitude = latitude
	_clock_moved = true
	ClockProfile.apply_sun_direction(_clock_sun, hour, latitude)


func _unbind_play_clock() -> void:
	for link in _clock_links: link.Disconnect()
	_clock_links.clear()
	if _latitude_link != null:
		_latitude_link.Disconnect()
		_latitude_link = null
	if is_instance_valid(host) and host.tree_exiting.is_connected(_unbind_play_clock):
		host.tree_exiting.disconnect(_unbind_play_clock)
	if _clock_moved and _clock_scope_valid(): _clock_sun.basis = _clock_basis
	_clock_generation = -1
	_clock_moved = false
	_clock_world = null
	_clock_model = null
	_clock_service = null
	_clock_sun = null


func _trace_playtest_load(stage: String, started: int) -> void:
	if OS.get_cmdline_user_args().has("--profile-playtest"):
		var free_bytes := int(OS.get_memory_info().get("free", -1))
		print("[playtest-load] %s elapsed_ms=%d host_free_mib=%d" % [stage, Time.get_ticks_msec() - started, free_bytes >> 20])

func _set_studio_playtest_preparing(preparing: bool) -> void:
	if host._studio_playtest_preparing == preparing:
		return
	host._studio_playtest_preparing = preparing
	if not preparing:
		host._close_operation_progress()
	var viewport: SubViewport = host._get_studio_subviewport()
	if viewport != null:
		if preparing:
			host._studio_playtest_previous_disable_3d = viewport.disable_3d
			viewport.disable_3d = true
		else:
			viewport.disable_3d = host._studio_playtest_previous_disable_3d
	if not preparing and host.studio_playtest_active:
		preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").start_authored_in(host.placement_parent)
	host._refresh_studio_test_control_states()

func _on_script_default_loading_removed(workspace: Node) -> void:
	if workspace == host.placement_parent and host.studio_playtest_active and host._studio_playtest_preparing:
		host._close_operation_progress()

func _activate_studio_playtest_dynamic_parts(playtest_generation: int) -> void:
	if host.placement_parent == null:
		return
	var imported := not host.current_roblox_place_manifest.is_empty()
	var part_physics = preload("res://addons/roblox_runtime/roblox_part_physics.gd")
	var collision_groups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
	if imported:
		preload("res://addons/roblox_runtime/roblox_surface_joints.gd").make_joints(host.placement_parent, true)
	var slice_started := Time.get_ticks_usec()
	for part_node in host._get_editor_parts():
		if not is_instance_valid(part_node) or not part_node is MeshInstance3D:
			continue
		var part := part_node as MeshInstance3D
		# Editor picking stays in the saved snapshot. During Play it otherwise
		# leaves a second collision shape in the broad phase for every part.
		var selection := part.get_node_or_null(State.SELECTION_BODY_NAME + "/CollisionShape3D") as CollisionShape3D
		if selection != null:
			selection.disabled = true
		var preview_body := part.get_node_or_null(State.COLLISION_BODY_NAME) as StaticBody3D
		var collides := bool(part.get_meta("can_collide", true))
		if preview_body != null and (preview_body.has_meta("bobux_studio_combined_collider") or not collides):
			var can_query := bool(part.get_meta("CanQuery", part.get_meta("roblox_properties", {}).get("CanQuery", true)))
			collision_groups.configure_body(preview_body, part, State.STUDIO_PLAYTEST_COLLISION_MASK if collides else (16 if can_query else 0), 0)
			preview_body.input_ray_pickable = false
			var collision := preview_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if collision != null and not part.has_node("WaterVolume"):
				collision.disabled = not (collides or can_query)
		var physics_mode := str(part.get_meta("bobux_physics_mode", "Static")).strip_edges().to_lower()
		if physics_mode == "dynamic" or not bool(part.get_meta("anchored", true)):
			if imported and part.has_meta("roblox_ref"):
				part_physics.body_for(part, true)
			else:
				_create_studio_playtest_rigid_body(part)
		if Time.get_ticks_usec() - slice_started >= 4000:
			await host.get_tree().process_frame
			if not _session_current(playtest_generation):
				return
			slice_started = Time.get_ticks_usec()

func _create_studio_playtest_rigid_body(part: MeshInstance3D) -> RigidBody3D:
	if part == null or not is_instance_valid(part) or part.get_parent() == null:
		return null
	var static_body := part.get_node_or_null(State.COLLISION_BODY_NAME) as StaticBody3D
	if static_body != null:
		var static_shape := static_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if static_shape != null:
			static_shape.disabled = true
	var rigid_body := RigidBody3D.new()
	rigid_body.name = "%s_PhysicsBody" % part.name
	rigid_body.set_meta("bobux_runtime_generated", true)
	rigid_body.set_meta("bobux_visual_instance_id", part.get_instance_id())
	rigid_body.collision_layer = State.STUDIO_PLAYTEST_COLLISION_MASK
	rigid_body.collision_mask = State.STUDIO_PLAYTEST_COLLISION_MASK | 2
	rigid_body.mass = maxf(0.05, float(part.get_meta("bobux_physics_mass", 1.0)))
	rigid_body.gravity_scale = maxf(0.0, float(part.get_meta("bobux_physics_gravity_scale", 1.0)))
	rigid_body.linear_damp = maxf(0.0, float(part.get_meta("bobux_physics_linear_damp", 0.1)))
	rigid_body.angular_damp = maxf(0.0, float(part.get_meta("bobux_physics_angular_damp", 0.1)))
	rigid_body.continuous_cd = true
	rigid_body.contact_monitor = true
	rigid_body.max_contacts_reported = 8
	var physical_material := PhysicsMaterial.new()
	physical_material.friction = clampf(float(part.get_meta("bobux_physics_friction", 0.5)), 0.0, 1.0)
	physical_material.bounce = clampf(float(part.get_meta("bobux_physics_bounce", 0.0)), 0.0, 1.0)
	rigid_body.physics_material_override = physical_material
	part.get_parent().add_child(rigid_body, true)
	var visual_scale := part.global_basis.get_scale().abs()
	rigid_body.global_transform = Transform3D(part.global_basis.orthonormalized(), part.global_position)
	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "CollisionShape3D"
	if preload("res://addons/roblox_runtime/roblox_cylinder.gd").is_mesh(part.mesh):
		collision_shape.shape = preload("res://addons/roblox_runtime/roblox_cylinder.gd").collision()
	elif bool(part.get_meta("roblox_mesh_applied", false)) and part.mesh != null:
		collision_shape.shape = part.mesh.create_convex_shape(true, false)
	else:
		collision_shape.shape = host._create_collision_for_shape(host._get_block_shape(part))
		host._apply_collision_shape_size(collision_shape.shape, host._get_block_shape(part))
	collision_shape.scale = visual_scale
	collision_shape.disabled = not bool(part.get_meta("can_collide", true))
	rigid_body.add_child(collision_shape)
	var remote := RemoteTransform3D.new()
	remote.name = "VisualFollower"
	remote.update_position = true
	remote.update_rotation = true
	remote.update_scale = false
	rigid_body.add_child(remote)
	remote.remote_path = remote.get_path_to(part)
	part.set_meta("_bobux_physics_body_instance_id", rigid_body.get_instance_id())
	return rigid_body

func _await_playtest_script_startup(playtest_generation: int, realm_label: String, startup_ids: Dictionary) -> void:
	if LuaScriptEngine == null:
		return
	LuaScriptEngine.prioritize_pending_script_starts(startup_ids)
	var frames_waited := 0
	while _session_current(playtest_generation):
		# Scripts spawned by the place join the running scheduler. They do
		# not extend the set of entry scripts that gates player startup.
		var pending := LuaScriptEngine.count_pending_script_startup(startup_ids, realm_label != "client")
		if pending <= 0:
			break
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Starting %s scripts (%d pending)..." % [realm_label, pending]
		host._show_operation_stage(host.tr("Starting %s scripts (%d pending)") % [realm_label, pending])
		frames_waited += 1
		# A malformed place may contain thousands of generated script copies. Keep
		# Stop responsive and avoid waiting forever if the extension stalls.
		if frames_waited >= 2400:
			push_warning("[Studio] Timed out waiting for %s script startup (%d pending)." % [realm_label, pending])
			break
		await host.get_tree().process_frame
	# Client scripts can keep loading after the editor's progress panel closes.
	if realm_label == "client" and _session_current(playtest_generation):
		await host.get_tree().process_frame

func _toggle_studio_playtest_pause() -> void:
	if host._studio_playtest_preparing:
		return
	if not host.studio_playtest_active:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Start Play before Pause"
		return
	host.studio_playtest_paused = not host.studio_playtest_paused
	host._refresh_studio_test_control_states()
	if LuaScriptEngine != null and LuaScriptEngine.has_method("set_scripts_paused"):
		LuaScriptEngine.set_scripts_paused(host.studio_playtest_paused)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Play test %s" % ("paused" if host.studio_playtest_paused else "resumed")

func _stop_studio_playtest() -> void:
	if host._studio_playtest_stopping: return
	if is_instance_valid(host.studio_music_player): host.studio_music_player.stop()
	if not host.studio_playtest_active:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Play test is not running"
		return
	if host.current_editor_tool=="color":host._set_shape("Select")
	host._studio_playtest_stopping = true
	if is_instance_valid(_hunt_channel):
		_hunt_channel.free()
		_hunt_channel = null
	host.studio_playtest_active = false
	_unbind_play_clock()
	if is_instance_valid(host.placement_parent): LuaScriptEngine.clear_initial_client_load(host.placement_parent)
	if is_instance_valid(host.studio_music_toggle_gui): host.studio_music_toggle_gui.queue_free()
	host.studio_playtest_paused = false
	host.studio_playtest_generation += 1
	if host._studio_playtest_preparing:
		host._show_operation_stage(host.tr("Restoring the editable scene"))
	host._release_detached_playtest_roots(host._studio_playtest_pending_roots)
	if LuaScriptEngine != null:
		if LuaScriptEngine.has_method("set_scripts_paused"):
			LuaScriptEngine.set_scripts_paused(false)
		await LuaScriptEngine.close_server_workspaces([host.placement_parent], LuaScriptEngine.CLOSE_REASON_DEVELOPER_SHUTDOWN)
		if not is_instance_valid(host): return
		if LuaScriptEngine.has_method("stop_all_scripts"):
			# Script callbacks can be connected to viewport GUI, RunService and
			# detached InsertService models as well as DataModel/Workspace nodes.
			# Clear the complete runtime graph before releasing Lua states.
			LuaScriptEngine.stop_all_scripts()
	if is_instance_valid(host.placement_parent): host.placement_parent.remove_meta("_bobux_studio_playtest_simulating")
	host._clear_studio_playtest_respawn_triggers()
	host._despawn_studio_playtest_player()
	State.PlaytestRenderBatches.detach_tree(host.placement_parent)
	var batches := host.placement_parent.get_node_or_null("RobloxRenderBatches")
	if batches != null and bool(batches.get_meta("bobux_runtime_generated", false)):
		batches.free()
	if not host.studio_playtest_snapshot.is_empty():
		await host._restore_playtest_scene_snapshot(host.studio_playtest_snapshot)
		if not is_instance_valid(host): return
	host.studio_playtest_snapshot.clear()
	# Restoring queues the playtest nodes for deferred deletion. Keep Lua states
	# alive through one additional frame so callbacks owned by those nodes are
	# destroyed before the extension closes their lua_State.
	await host.get_tree().process_frame
	if LuaScriptEngine != null and LuaScriptEngine.has_method("release_stopped_script_states"):
		LuaScriptEngine.release_stopped_script_states()
	if not is_instance_valid(host): return
	# Preserve the complete edit view, including reflected source camera
	# bases. look_at() retains signed scale and could invert the stopped view.
	if not host.studio_playtest_editor_camera.is_empty() and is_instance_valid(host.camera):
		host.camera.global_transform=host.studio_playtest_editor_camera.transform
		for key in ["fov","projection","size","near","far","keep_aspect","h_offset","v_offset"]:
			host.camera.set(key,host.studio_playtest_editor_camera[key])
		host.camera.make_current()
		host.velocity=Vector3.ZERO
		host._reset_studio_camera_interpolation()
	host.studio_playtest_editor_camera.clear()
	_set_studio_playtest_preparing(false)
	host._refresh_roblox_gui_preview()
	host._set_studio_playtest_ui_locked(false)
	host._studio_playtest_stopping = false
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Play test stopped and scene restored"

func _reset_studio_playtest_character() -> void:
	if host._studio_playtest_preparing:
		return
	if not host.studio_playtest_active:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Start Play before Reset Character"
		return
	if is_instance_valid(_hunt_channel):
		_hunt_channel.reset_rider(1)
	if host.studio_playtest_player == null or not is_instance_valid(host.studio_playtest_player):
		host._spawn_studio_playtest_player()
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Play test character recreated"
		return
	if host.studio_playtest_player.has_method("force_respawn"):
		host.studio_playtest_player.call("force_respawn")
	else:
		var spawn_position: Vector3 = host._get_studio_playtest_spawn_global_position()
		host.studio_playtest_player.global_position = spawn_position
		host.studio_playtest_player.velocity = Vector3.ZERO
		if host.studio_playtest_player.has_method("set_initial_spawn_position"):
			host.studio_playtest_player.call("set_initial_spawn_position", spawn_position)
		host.studio_playtest_player.reset_physics_interpolation()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Character reset"

var _hunt_channel: Node

func _mount_hunt(spec: Dictionary) -> void:
	var channel := preload("res://maps/winterfest/channel.gd").new()
	_hunt_channel = channel
	channel.studio = true
	channel.name = "WinterfestChannel"
	channel.main = host
	host.placement_parent.add_child(channel)
	var rule := State.WinterHuntRuntime.new()
	rule.name = "WinterHunt"
	rule.map_root = host.placement_parent
	rule.configure(spec)
	rule.studio_playtest = true
	rule.preview = true
	channel.add_child(rule)
	channel.mount(rule, "studio", true)
