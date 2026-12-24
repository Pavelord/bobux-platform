extends ShaderMaterial
## The built-in checker's fine lines need stronger minification than ordinary
## Decals. Keep the same face properties; their values are the actual uniforms.
const TEXTURE_PATH := "res://addons/rbxl_importer/builtin_assets/6372755229.asset.png"

var albedo_texture: Texture2D:
	get: return get_shader_parameter(&"albedo_texture")
	set(value): set_shader_parameter(&"albedo_texture", value)
var albedo_color: Color:
	get: return get_shader_parameter(&"albedo_color")
	set(value): set_shader_parameter(&"albedo_color", value)
var uv1_scale: Vector3:
	get: return get_shader_parameter(&"uv1_scale")
	set(value): set_shader_parameter(&"uv1_scale", value)
var uv1_offset: Vector3:
	get: return get_shader_parameter(&"uv1_offset")
	set(value): set_shader_parameter(&"uv1_offset", value)
var roughness: float:
	get: return get_shader_parameter(&"face_roughness")
	set(value): set_shader_parameter(&"face_roughness", value)

func _init() -> void:
	shader = preload("res://addons/roblox_runtime/grid_texture.gdshader")

static func matches_source(path: String, properties: Dictionary) -> bool:
	if path == TEXTURE_PATH:
		return true
	# Local map bundles rewrite the filename, preserving the original ID.
	# Do not match other built-ins, bare filenames, or arbitrary 400 px images.
	if path.is_empty() or path.begins_with("res://"):
		return false
	var authored: Variant = properties.get("BobuxAuthoredContent")
	return authored is Dictionary and str(authored.get("Texture", "")) == "rbxassetid://6372755229"
