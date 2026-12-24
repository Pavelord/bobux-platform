extends RefCounted
## Full-resolution cube faces, without equirectangular rebaking.
const FACES={
	"front":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_ft.png"),
	"back":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_bk.png"),
	"left":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_lf.png"),
	"right":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_rt.png"),
	"up":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_up.png"),
	"down":preload("res://addons/rbxl_importer/builtin_assets/textures/sky/sky512_dn.png")
}
static var _material: ShaderMaterial
static func apply(env: Environment) -> void:
	if _material==null:
		_material=ShaderMaterial.new()
		_material.shader=preload("res://addons/roblox_runtime/roblox_default_sky.gdshader")
		for key in FACES: _material.set_shader_parameter(key,FACES[key])
	var sky:=Sky.new()
	sky.sky_material=_material
	env.sky=sky
	env.background_mode=Environment.BG_SKY
	env.background_energy_multiplier=1.0
