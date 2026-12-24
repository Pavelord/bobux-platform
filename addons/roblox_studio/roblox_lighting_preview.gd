@tool
extends RefCounted

## Adapter for the live Bobux Studio Lighting service. Only an explicit edit
## mutates this map's render settings. In particular inspecting an older place
## never reconstructs its sky, clears unknown effects, or changes the sun.
const Values := preload("res://addons/roblox_studio/roblox_lighting_values.gd")
const Snapshot := preload("res://addons/roblox_runtime/roblox_environment_snapshot.gd")
const DAYLIGHT_LATITUDE := 41.733
const Profile := preload("res://addons/roblox_runtime/roblox_lighting_profile.gd")


static func environment(host: Node) -> Environment:
	var world: WorldEnvironment
	if is_instance_valid(host.sun_light) and host.sun_light.get_parent() != null:
		world = host.sun_light.get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world == null:
		world = host.get_node_or_null("SubViewportContainer/SubViewport/World3D/WorldEnvironment") as WorldEnvironment
	if world == null:
		world = host.get_node_or_null("WorldEnvironment") as WorldEnvironment
	return world.environment if world != null else null


static func properties(service: Node, settings: Dictionary) -> Dictionary:
	var rendered: Variant = settings.get("lighting")
	var authored: Variant = service.get_meta("roblox_properties", {}) if is_instance_valid(service) else {}
	var result: Dictionary = rendered.duplicate(true) if rendered is Dictionary else {}
	if authored is Dictionary:
		result.merge(authored, true)
	return result


static func current_value(props: Dictionary, key: String, env: Environment, sun: DirectionalLight3D) -> Variant:
	var existing: Variant = props.get(key)
	match key:
		"ClockTime":
			return Values.clock_hours(props)
		"TimeOfDay":
			return Values.clock_text(Values.clock_hours(props))
		"Ambient":
			return Values.color(existing, env.ambient_light_color if env != null else Color.BLACK)
		"OutdoorAmbient":
			return Values.color(existing, env.ambient_light_color if env != null else Color(0.5, 0.5, 0.5))
		"ColorShift_Top":
			return Values.color(existing, Color.BLACK)
		"GlobalShadows":
			return existing if existing is bool else (sun.shadow_enabled if sun != null else true)
		"Brightness":
			return Values.number(existing, sun.light_energy / Profile.sun_energy(1.0) if sun != null else 2.0)
		"ExposureCompensation":
			var exposure := maxf(env.tonemap_exposure, 0.03125) if env != null else 1.0
			return Values.number(existing, log(exposure) / log(2.0))
		"GeographicLatitude":
			return Values.number(existing, DAYLIGHT_LATITUDE)
		"FogColor":
			return Values.color(existing, env.fog_light_color if env != null else Color(0.75, 0.75, 0.75))
		"FogStart":
			return Values.number(existing, 0.0)
		"FogEnd":
			return Values.number(existing, 100000.0)
	return null


## Reuse the measured Roblox reference mapping used by imports. Below the
## horizon, suppress upward direct illumination; retain authored brightness.
static func _apply_sun(props: Dictionary, settings: Dictionary, env: Environment, sun: DirectionalLight3D) -> void:
	var hour := Values.clock_hours(props)
	var latitude := clampf(Values.number(props.get("GeographicLatitude"), DAYLIGHT_LATITUDE), -90.0, 90.0)
	Profile.apply_sun_direction(sun, hour, latitude)
	var daylight := smoothstep(-0.02, 0.12, sun.basis.z.y)
	sun.light_energy = Profile.sun_energy(Values.number(props.get("Brightness"), 2.0)) * daylight
	# Don't rebuild texture cubes for each keypress, or multiply an already
	# darkened sky repeatedly. The original energy belongs to this map alone.
	var base := Values.number(settings.get("bobux_day_sky_energy"), env.background_energy_multiplier)
	settings["bobux_day_sky_energy"] = base
	env.background_energy_multiplier = base * lerpf(0.055, 1.0, daylight)


static func _apply_ambient(props: Dictionary, env: Environment, shadows: bool) -> void:
	var ambient := Values.color(props.get("Ambient"), env.ambient_light_color)
	var exterior := Values.color(props.get("OutdoorAmbient"), ambient)
	var outside := Color(maxf(ambient.r, exterior.r), maxf(ambient.g, exterior.g), maxf(ambient.b, exterior.b))
	# A single global ambient light cannot distinguish ceilings from outdoors.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Profile.ambient_color(ambient, outside) if shadows else ambient


static func _apply_fog(props: Dictionary, env: Environment, unit_scale: float) -> void:
	var start := clampf(Values.number(props.get("FogStart"), 0.0), 0.0, 1000000.0)
	var end := clampf(Values.number(props.get("FogEnd"), 100000.0), 0.0, 1000000.0)
	env.fog_light_color = Values.color(props.get("FogColor"), env.fog_light_color)
	env.fog_enabled = end > start and end < 100000.0
	if not env.fog_enabled:
		return
	var unit := unit_scale if is_finite(unit_scale) and unit_scale > 0 else 1.0
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = start * unit
	env.fog_depth_end = end * unit
	env.fog_density = 1.0


## A rejected write leaves the live service, settings and Environment untouched.
## Keep manifest metadata and mode_settings in sync for both styles of loader.
static func edit(service: Node, settings: Dictionary, env: Environment, sun: DirectionalLight3D,
		key: String, value: Variant, unit_scale: float = 1.0) -> bool:
	if not is_instance_valid(service) or service.get_meta("roblox_class", "") != "Lighting":
		return false
	if env == null or not is_instance_valid(sun):
		return false
	var props := properties(service, settings)
	var updated := Values.edit(props, key, value)
	if updated == props:
		return false
	match key:
		"ClockTime", "TimeOfDay", "GeographicLatitude", "Brightness":
			if not updated.has("Brightness"):
				updated["Brightness"] = current_value(props, "Brightness", env, sun)
			_apply_sun(updated, settings, env, sun)
		"GlobalShadows", "Ambient", "OutdoorAmbient":
			if not updated.has("Ambient"):
				updated["Ambient"] = Values.rgb(current_value(props, "Ambient", env, sun))
			if not updated.has("OutdoorAmbient"):
				updated["OutdoorAmbient"] = Values.rgb(current_value(props, "OutdoorAmbient", env, sun))
			sun.shadow_enabled = current_value(updated, "GlobalShadows", env, sun)
			_apply_ambient(updated, env, sun.shadow_enabled)
		"ColorShift_Top":
			var tint := Values.color(updated[key], Color.BLACK)
			sun.light_color = Color.WHITE.lerp(tint, maxf(maxf(tint.r, tint.g), tint.b))
		"ExposureCompensation":
			env.tonemap_exposure = pow(2.0, updated[key])
		"FogColor", "FogStart", "FogEnd":
			if has_atmosphere(service, settings):
				return false
			_apply_fog(updated, env, unit_scale)
		_:
			return false
	service.set_meta("roblox_properties", updated.duplicate(true))
	settings["lighting"] = updated
	_capture_render(settings, env, sun)
	return true


static func has_atmosphere(service: Node, settings: Dictionary) -> bool:
	if settings.get("atmosphere") is Dictionary and not settings["atmosphere"].is_empty():
		return true
	for child in service.get_children():
		if not child.is_queued_for_deletion() and child.get_meta("roblox_class", "") == "Atmosphere":
			return true
	return false



static func _capture_render(settings: Dictionary, env: Environment, sun: DirectionalLight3D) -> void:
	settings["ambient_color"] = Values.rgb(env.ambient_light_color)
	settings["ambient_energy"] = env.ambient_light_energy
	settings["glow_enabled"] = env.glow_enabled
	settings["glow_intensity"] = env.glow_intensity
	settings["glow_bloom"] = env.glow_bloom
	settings["fog_enabled"] = env.fog_enabled
	settings["fog_color"] = Values.rgb(env.fog_light_color)
	settings["fog_density"] = env.fog_density
	var fresh := Snapshot.capture(env, sun)
	var saved: Dictionary = settings["render_snapshot"].duplicate(true) if settings.get("render_snapshot") is Dictionary else {}
	for section in ["sun", "environment"]:
		var target: Dictionary = saved[section] if saved.get(section) is Dictionary else {}
		target.merge(fresh[section], true)
		saved[section] = target
	settings["render_snapshot"] = saved
	# Depth fog uses 1.0 as its full opacity, unlike the old exponential
	# density clamped by map loaders. Mark only authored depth-fog values.
	if env.fog_mode == Environment.FOG_MODE_DEPTH:
		saved.environment["fog_density"] = env.fog_density
	else:
		saved.environment.erase("fog_density")


## Save a pristine map exactly as it was: edits must not turn a map with no
## authored environment into a saved custom environment when they are undone.
static func capture_state(service: Node, settings: Dictionary, env: Environment, sun: DirectionalLight3D) -> Dictionary:
	var live := {}
	_capture_render(live, env, sun)
	return {
		"present": service.has_meta("roblox_properties"),
		"service": service.get_meta("roblox_properties", {}).duplicate(true),
		"ambient_source": env.ambient_light_source,
		"settings": settings.duplicate(true),
		"live": live,
	}


static func restore_state(state: Dictionary, service: Node, settings: Dictionary, env: Environment, sun: DirectionalLight3D) -> void:
	if not state.get("live") is Dictionary or not state.get("settings") is Dictionary:
		return
	if state.get("present", false):
		service.set_meta("roblox_properties", state["service"].duplicate(true))
	elif service.has_meta("roblox_properties"):
		service.remove_meta("roblox_properties")
	settings.clear()
	settings.merge(state["settings"].duplicate(true))
	Snapshot.apply(env, sun, state["live"])
	env.ambient_light_source = state.ambient_source
	env.ambient_light_color = Values.color(state.live.ambient_color, env.ambient_light_color)
	env.ambient_light_energy = state.live.ambient_energy
	env.glow_enabled = state.live.glow_enabled
	env.glow_intensity = state.live.glow_intensity
	env.glow_bloom = state.live.glow_bloom
	env.fog_enabled = state.live.fog_enabled
	env.fog_light_color = Values.color(state.live.fog_color, env.fog_light_color)
	env.fog_density = state.live.fog_density
