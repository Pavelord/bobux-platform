extends RefCounted

const KEY := "bobux_lighting"
const WinterSky := preload("res://addons/roblox_runtime/winter_sky.gdshader")

static func supports(value: Variant) -> bool:
	return value is Dictionary and value.get("sky") == "winter_evening"

static func apply(value: Variant, world: WorldEnvironment, sun: DirectionalLight3D, viewport: Viewport) -> void:
	if not supports(value) or world == null or sun == null:
		return
	var atmosphere := Environment.new()
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = WinterSky
	sky.sky_material = sky_material
	atmosphere.background_mode = Environment.BG_SKY
	atmosphere.sky = sky
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color.from_string(str(value.get("ambient", "")), Color("bdcdef"))
	atmosphere.ambient_light_energy = clampf(float(value.get("ambient_energy", 0.63)), 0, 2)
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color.from_string(str(value.get("mist", "")), Color("74849f"))
	atmosphere.fog_density = clampf(float(value.get("fog_density", 0.0017)), 0, 0.03)
	atmosphere.fog_sky_affect = 0.14
	atmosphere.glow_enabled = not OS.has_feature("mobile")
	atmosphere.glow_intensity = 0.51
	atmosphere.glow_hdr_threshold = 0.94
	world.environment = atmosphere
	sun.light_color = Color.from_string(str(value.get("sun", "")), Color("d5dcff"))
	sun.light_energy = clampf(float(value.get("sun_energy", 0.44)), 0, 3)
	sun.rotation_degrees = Vector3(clampf(float(value.get("sun_elevation", -36)), -87, -3), float(value.get("sun_heading", -25)), 0)
	sun.shadow_enabled = not OS.has_feature("mobile")
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 136
	sun.shadow_opacity = 0.71
	sun.shadow_bias = 0.028
	sun.shadow_normal_bias = 0.68
	sun.shadow_blur = 2.25
	if viewport != null:
		viewport.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("mobile") else Viewport.MSAA_4X
