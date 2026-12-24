extends "res://scripts/place_editor/studio/controller.gd"
const SurfacePreview := preload("res://addons/roblox_studio/studio_surface_preview.gd")
var _surface_preview: Node3D


func _collect_roblox_environment_settings() -> Dictionary:
	var env := preload("res://addons/roblox_studio/roblox_lighting_preview.gd").environment(host)
	var settings: Dictionary = {}
	if host.has_meta("roblox_lighting_properties"):
		settings["lighting"] = (host.get_meta("roblox_lighting_properties") as Dictionary).duplicate(true) if host.get_meta("roblox_lighting_properties") is Dictionary else {}
	if host.has_meta("roblox_sky_properties"):
		settings["sky"] = (host.get_meta("roblox_sky_properties") as Dictionary).duplicate(true) if host.get_meta("roblox_sky_properties") is Dictionary else {}
	if host.has_meta("roblox_atmosphere_properties"):
		settings["atmosphere"] = (host.get_meta("roblox_atmosphere_properties") as Dictionary).duplicate(true) if host.get_meta("roblox_atmosphere_properties") is Dictionary else {}
	if env != null:
		settings["background_color"] = host._color_to_array(env.background_color)
		settings["ambient_color"] = host._color_to_array(env.ambient_light_color)
		settings["ambient_energy"] = env.ambient_light_energy
		settings["glow_enabled"] = env.glow_enabled
		settings["glow_intensity"] = env.glow_intensity
		settings["glow_bloom"] = env.glow_bloom
		settings["fog_enabled"] = bool(env.get("fog_enabled"))
		settings["fog_color"] = host._color_to_array(env.get("fog_light_color") as Color if env.get("fog_light_color") is Color else Color(0.78, 0.78, 0.78))
		settings["fog_density"] = float(env.get("fog_density")) if env.get("fog_density") != null else 0.0
	settings["render_snapshot"] = preload("res://addons/roblox_runtime/roblox_environment_snapshot.gd").capture(env, host.sun_light)
	return settings

func _collect_roblox_place_manifest_from_import() -> Dictionary:
	if host.has_meta("roblox_place_manifest") and host.get_meta("roblox_place_manifest") is Dictionary:
		return (host.get_meta("roblox_place_manifest") as Dictionary).duplicate(false)
	return {}

func _discard_surface_preview() -> void:
	if not is_instance_valid(_surface_preview): return
	var old := _surface_preview
	_surface_preview = null
	old.set_process(false)
	if old.get_parent() != null:
		old.get_parent().remove_child(old)
	old.queue_free()

func _refresh_roblox_gui_preview() -> void:
	_discard_surface_preview()
	host.roblox_gui_preview_generation += 1
	var generation := host.roblox_gui_preview_generation
	if host.viewport_container_node == null or not is_instance_valid(host.viewport_container_node):
		return
	var play_interactive := host.studio_playtest_active
	var gui: Variant = host.current_roblox_place_manifest.get("gui", [])
	if not play_interactive and (not host.studio_gui_preview_enabled or not gui is Array or gui.is_empty()):
		_clear_roblox_gui_preview()
		return
	var player_gui: Node
	var imported_gui := str(host.current_roblox_place_manifest.get("format", "")) in ["binary", "xml"]
	if play_interactive and LuaScriptEngine != null:
		player_gui = LuaScriptEngine.local_player_gui(host.placement_parent)
	var options := {
		"root_name": "RobloxStudioGuiPreview",
		"replace": true,
		"ignore_mouse": not play_interactive,
		"editor_preview": not play_interactive,
		"fit_to_viewport": play_interactive and not imported_gui,
		"design_size": [1366.0, 768.0],
		"editor_preview_max_alpha": 1.0,
		"suppress_fullscreen_blockers": imported_gui or play_interactive,
		"suppress_neutral_fullscreen_frames": imported_gui or play_interactive,
		"draw_gui": not is_instance_valid(player_gui),
		"draw_tools": false,
		"z_index": 500
	}
	# Edit offsets are viewport pixels. Game playback keeps its fit-to-device policy.
	var display_manifest: Dictionary = host.current_roblox_place_manifest
	if not play_interactive:
		options.gui_offset_scale = 1.0
		var surfaces := SurfacePreview.new()
		display_manifest = surfaces.split_hud(host, display_manifest)
		if surfaces.is_inside_tree():
			_surface_preview = surfaces
		else:
			surfaces.free()
	var gui_root := await State.RobloxGuiRuntime.apply_manifest_async(host.viewport_container_node, display_manifest, options, 96)
	if generation != host.roblox_gui_preview_generation:
		if gui_root != null and is_instance_valid(gui_root):
			gui_root.queue_free()
		return
	if play_interactive and gui_root != null:
		# The full-rect wrapper must not own hover in blank viewport space.
		# Authored child controls retain their own hit filters.
		gui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if play_interactive and gui_root != null and LuaScriptEngine != null:
		if is_instance_valid(player_gui):
			LuaScriptEngine.attach_live_player_gui(gui_root, player_gui)
		else:
			await LuaScriptEngine.bind_gui_controls_async(gui_root, host.placement_parent, 96)
	elif gui_root != null:
		var authored_gui := host.data_model.get_service("StarterGui") if host.data_model != null else null
		if authored_gui != null:
			var authored := {}
			LuaScriptEngine._index_nodes_by_roblox_ref(authored_gui, authored)
			var views := {}
			for view in gui_root.find_children("*", "Control", true, false):
				var ref := str(view.get_meta("roblox_ref", ""))
				if not ref.is_empty():
					views[ref] = view
				if view.get_meta("roblox_class", "") == "ViewportFrame":
					var source: Variant = authored.get(ref)
					if source is Control:
						preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").attach(view, source, LuaScriptEngine)
			for layout in authored.values():
				if layout.get_meta("roblox_class", "") == "UIPageLayout" and layout.has_method("attach"):
					var parent := layout.get_parent() as Control
					var container: Variant = views.get(str(parent.get_meta("roblox_ref", ""))) if parent != null else null
					if container is Control:
						layout.attach(container, views, false)
			preload("res://addons/roblox_studio/studio_gui_editor.gd").attach(host, gui_root, authored, views)
			if is_instance_valid(host.explorer_selected_node) and host.explorer_selected_node is Control:
				host._refresh_part_flags()

func _on_data_model_gui_changed() -> void:
	if host.data_model == null or not host.data_model.has_method("build_manifest"):
		return
	var live_manifest: Variant = host.data_model.call("build_manifest", host.current_roblox_place_manifest, true)
	if live_manifest is Dictionary:
		host.current_roblox_place_manifest = (live_manifest as Dictionary).duplicate(false)
	_refresh_roblox_gui_preview()

func _clear_roblox_gui_preview() -> void:
	_discard_surface_preview()
	host.roblox_gui_preview_generation += 1
	if host.viewport_container_node == null or not is_instance_valid(host.viewport_container_node):
		return
	State.RobloxGuiRuntime.clear_from(host.viewport_container_node, "RobloxStudioGuiPreview")
	if not host.studio_playtest_active and is_instance_valid(host.explorer_selected_node) and host.explorer_selected_node is Control:
		host._refresh_part_flags()

func _install_roblox_manifest_data_model_preview() -> bool:
	if host.current_roblox_place_manifest.is_empty():
		preload("res://addons/roblox_studio/roblox_lighting_effects.gd").watch(host)
		return true
	if LuaScriptEngine == null or not LuaScriptEngine.has_method("install_roblox_manifest"):
		return false
	var context_node: Node = host.placement_parent if host.placement_parent != null else host
	if int(host.current_roblox_place_manifest.get("total_instances", 0)) >= State.LARGE_IMPORTED_PLACE_SIZE:
		context_node.set_meta(LuaScriptEngine.DEFER_LOCAL_PLAYER_META, true)
	elif context_node.has_meta(LuaScriptEngine.DEFER_LOCAL_PLAYER_META):
		context_node.remove_meta(LuaScriptEngine.DEFER_LOCAL_PLAYER_META)
	if host.data_model != null and host.data_model.has_method("clear_services"):
		host.data_model.clear_services(true)
	var media_folder := "" if host.has_meta(&"_rbxl_staging_document") else host.current_map_folder
	var preview_manifest := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").resolve(host.current_roblox_place_manifest, media_folder)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Building Roblox DataModel..."
	var result: Dictionary = {}
	if LuaScriptEngine.has_method("install_roblox_manifest_async"):
		result = await LuaScriptEngine.install_roblox_manifest_async(preview_manifest, context_node, 384)
	else:
		result = LuaScriptEngine.install_roblox_manifest(preview_manifest, context_node)
	if not bool(result.get("ok", false)):
		push_warning("[Studio] Roblox manifest DataModel preview failed: %s" % str(result.get("error", "unknown error")))
	elif host.toolbar_status_label:
		host.toolbar_status_label.text = "DataModel ready: %d object(s), %d relationship(s)" % [
			int(result.get("created", 0)), int(result.get("reparented", 0))
		]
	if bool(result.get("ok", false)):
		preload("res://addons/roblox_studio/studio_storage_preview.gd").restore(host)
	_restore_authored_terrain()
	preload("res://addons/roblox_studio/studio_gui_design.gd").bind_starter(host)
	preload("res://addons/roblox_studio/roblox_lighting_effects.gd").watch(host)
	host._refresh_explorer()
	if host.studio_gui_preview_enabled:
		await _refresh_roblox_gui_preview()
	else:
		_clear_roblox_gui_preview()
	return bool(result.get("ok", false))

func _restore_authored_terrain() -> void:
	if host.placement_parent == null:
		return
	if host.roblox_terrain_editor == null:
		host.roblox_terrain_editor = State.RobloxTerrainEditorClass.new()
	var restore_result: Dictionary = host.roblox_terrain_editor.restore(host, host.placement_parent)
	if bool(restore_result.get("ok", false)) and host.toolbar_status_label != null:
		host.toolbar_status_label.text = "Terrain restored: %d voxel cell(s)" % int(restore_result.get("cells", 0))

func _install_imported_roblox_scripts_as_nodes() -> void:
	if host.current_roblox_place_manifest.is_empty() or host.data_model == null:
		return
	_clear_imported_roblox_script_nodes()
	var scripts: Array = host.current_roblox_place_manifest.get("scripts", []) if host.current_roblox_place_manifest.get("scripts", []) is Array else []
	for script_variant in scripts:
		if not (script_variant is Dictionary):
			continue
		var script_data: Dictionary = script_variant
		var script_class := str(script_data.get("class", "Script")).strip_edges()
		if not script_class in ["Script", "LocalScript", "ModuleScript"]:
			continue
		var script_name := str(script_data.get("name", script_class)).strip_edges()
		if script_name.is_empty():
			script_name = script_class
		var service_name := _roblox_script_service_for_manifest_entry(script_data)
		var script_parent: Node = _roblox_service_node_for_imported_script(service_name)
		if script_parent == null:
			continue
		var script_node := State.RobloxDataModelClass.create_instance(script_class, script_name)
		script_node.add_to_group("bobux_scripts")
		script_node.add_to_group("imported_roblox_scripts")
		script_node.set_meta("script_type", script_class)
		script_node.set_meta("code", str(script_data.get("source", "")))
		script_node.set_meta("disabled", bool(script_data.get("disabled", false)))
		script_node.set_meta("roblox_ref", str(script_data.get("ref", "")))
		script_node.set_meta("roblox_parent_ref", str(script_data.get("parent_ref", "")))
		script_node.set_meta("roblox_root_name", str(script_data.get("root_name", "")))
		script_parent.add_child(script_node, true)
	var seen_refs: Dictionary = {}
	_dedupe_imported_roblox_script_nodes(host.data_model, seen_refs)

func _clear_imported_roblox_script_nodes() -> void:
	if host.data_model == null:
		return
	_clear_imported_roblox_script_nodes_recursive(host.data_model)

func _clear_imported_roblox_script_nodes_recursive(root: Node) -> void:
	for child in root.get_children():
		if child.is_in_group("imported_roblox_scripts"):
			root.remove_child(child)
			child.free()
		else:
			_clear_imported_roblox_script_nodes_recursive(child)

func _dedupe_imported_roblox_script_nodes(root: Node, seen_refs: Dictionary) -> void:
	for child in root.get_children():
		if child.is_in_group("imported_roblox_scripts"):
			var ref := str(child.get_meta("roblox_ref", "")).strip_edges()
			if not ref.is_empty() and seen_refs.has(ref):
				root.remove_child(child)
				child.free()
				continue
			if not ref.is_empty():
				seen_refs[ref] = true
		_dedupe_imported_roblox_script_nodes(child, seen_refs)

func _roblox_script_service_for_manifest_entry(entry: Dictionary) -> String:
	for key in ["root_name", "root_class", "parent_class"]:
		var value := str(entry.get(key, "")).strip_edges()
		if not value.is_empty() and host.data_model != null and host.data_model.has_method("has_service") and host.data_model.has_service(value):
			return value
	var script_class := str(entry.get("class", "Script"))
	if script_class == "LocalScript":
		var parent_class := str(entry.get("parent_class", ""))
		if parent_class == "StarterPlayerScripts":
			return "StarterPlayer"
		if parent_class == "StarterPack":
			return "StarterPack"
		return "StarterGui"
	if script_class == "ModuleScript":
		return "ReplicatedStorage"
	return "ServerScriptService"

func _roblox_service_node_for_imported_script(service_name: String) -> Node:
	if host.data_model == null:
		return null
	var service: Node = host.data_model.ensure_service(service_name)
	if service_name == "StarterPlayer":
		var scripts := service.get_node_or_null("StarterPlayerScripts")
		if scripts != null:
			return scripts
	return service

func _apply_imported_roblox_environment_preview() -> void:
	var env_node := host.get_node_or_null("SubViewportContainer/SubViewport/World3D/WorldEnvironment") as WorldEnvironment
	if env_node == null:
		env_node = host.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null:
		# The dock layout reparents the viewport. Restore scalar values to the
		# live WorldEnvironment without rereading arbitrary sky texture paths
		# or replacing an importer's already configured sky a second time.
		var live := preload("res://addons/roblox_studio/roblox_lighting_preview.gd").environment(host)
		if live != null and not host.current_roblox_environment_settings.is_empty():
			_apply_roblox_render_values(live, host.current_roblox_environment_settings)
		return
	if env_node.environment == null:
		env_node.environment = Environment.new()
	_apply_roblox_environment_settings_to_environment(env_node.environment, host.current_roblox_environment_settings)

func _apply_roblox_environment_settings_to_environment(env: Environment, settings: Dictionary) -> void:
	var sky_color: Color = host._color_from_array(settings.get("background_color", [0.52, 0.76, 0.96]), Color(0.52, 0.76, 0.96))
	if settings.has("lighting") and settings["lighting"] is Dictionary and not bool(settings.get("custom_sky_color", false)):
		var lighting: Dictionary = settings["lighting"]
		sky_color = _roblox_sky_color_for_hour(_hour_from_lighting_props(lighting))
	if settings.has("atmosphere") and settings["atmosphere"] is Dictionary:
		var atmosphere: Dictionary = settings["atmosphere"]
		var density := clampf(float(atmosphere.get("Density", 0.0)), 0.0, 1.0)
		sky_color = sky_color.lerp(host._color_from_array(atmosphere.get("Color", [0.78, 0.78, 0.78]), Color(0.78, 0.78, 0.78)), density * 0.25)
	if not (settings.has("sky") and settings["sky"] is Dictionary and State.RobloxSkyMaterial.apply_skybox_from_properties(env, settings["sky"], sky_color)):
		if not bool(settings.get("custom_sky_color",false)) and (not settings.has("sky") or (settings["sky"] is Dictionary and settings["sky"].is_empty())):
			State.RobloxSkyMaterial.apply_implicit_default(env,_hour_from_lighting_props(settings.get("lighting",{"ClockTime":14.0})),sky_color)
		else: _apply_roblox_procedural_sky_to_environment(env, sky_color)
	_apply_roblox_render_values(env, settings)

func _apply_roblox_render_values(env: Environment, settings: Dictionary) -> void:
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = host._color_from_array(settings.get("ambient_color", [1.0, 1.0, 1.0]), Color.WHITE)
	env.ambient_light_energy = clampf(float(settings.get("ambient_energy", 0.3)), 0.0, 2.0)
	env.glow_enabled = bool(settings.get("glow_enabled", env.glow_enabled))
	env.glow_intensity = clampf(float(settings.get("glow_intensity", env.glow_intensity)), 0.0, 2.0)
	env.glow_bloom = clampf(float(settings.get("glow_bloom", env.glow_bloom)), 0.0, 1.0)
	env.set("fog_enabled", bool(settings.get("fog_enabled", false)))
	env.set("fog_light_color", host._color_from_array(settings.get("fog_color", [0.78, 0.78, 0.78]), Color(0.78, 0.78, 0.78)))
	preload("res://addons/roblox_runtime/roblox_environment_snapshot.gd").apply(env, host.sun_light, settings)
	# Restore the mode before its density. The depth snapshot owns full
	# opacity; the flattened 0..0.05 scalar belongs to exponential fog.
	if env.fog_mode == Environment.FOG_MODE_EXPONENTIAL:
		env.fog_density = clampf(float(settings.get("fog_density", 0.0)), 0.0, 0.05)

func _apply_roblox_procedural_sky_to_environment(env: Environment, sky_color: Color) -> void:
	State.RobloxSkyMaterial.apply_to_environment(env, sky_color)

func _hour_from_time_of_day(value: String) -> float:
	return preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").hour_from_time_of_day(value)

func _hour_from_lighting_props(props: Dictionary) -> float:
	if props.has("ClockTime"):
		return clampf(float(props.get("ClockTime", 14.0)), 0.0, 24.0)
	return _hour_from_time_of_day(str(props.get("TimeOfDay", "14:00:00")))

func _roblox_sky_color_for_hour(hour: float) -> Color:
	var t := clampf(absf(hour - 12.0) / 12.0, 0.0, 1.0)
	return Color(0.52, 0.76, 0.96).lerp(Color(0.38, 0.50, 0.74), t * 0.55)
