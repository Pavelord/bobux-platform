extends Node
## Projects a MeshPart's authored SurfaceAppearance onto its render materials.

const Textures = preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
const Clip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const MAP_KEYS := ["ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap"]

var _refresh_queued := false
var _mesh: MeshInstance3D
var _original: Array[Material] = []
var _applied: Array[Material] = []
var _global_override := false


static func configure(node: Node) -> void:
	if node.get_script() == null:
		node.set_script(load("res://addons/roblox_runtime/roblox_surface_appearance.gd"))
	if node.has_method("request_surface_appearance"): node.request_surface_appearance()


static func refresh_mesh(mesh: MeshInstance3D) -> void:
	for child in mesh.get_children():
		if child.has_method("request_surface_appearance"): child.request_surface_appearance()


func _enter_tree() -> void:
	request_surface_appearance()


func _exit_tree() -> void:
	_restore()


func request_surface_appearance() -> void:
	if _refresh_queued: return
	_refresh_queued = true
	_refresh.call_deferred()


static func as_color(value: Variant) -> Color:
	if value is Color: return value
	if value is Array and value.size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]))
	return Color.WHITE


static func map_reference(properties: Dictionary, key: String) -> String:
	var modern := Textures.uri(properties.get(key+"Content"))
	return modern if not modern.is_empty() else Textures.uri(properties.get(key))


func _refresh() -> void:
	_refresh_queued = false
	_restore()
	if not is_inside_tree(): return
	var mesh := get_parent() as MeshInstance3D
	if mesh == null or mesh.mesh == null: return
	var props: Dictionary = get_meta("roblox_properties", {})
	var maps: Array[Texture2D] = []
	var has_map := false
	for key in MAP_KEYS:
		var texture := Textures.image(Textures.image_path(map_reference(props, key)))
		maps.append(texture)
		has_map = has_map or texture != null
	var tint := as_color(props.get("Color"))
	if not has_map and tint == Color.WHITE: return
	_mesh = mesh
	_global_override = mesh.material_override != null
	var alpha_mode: Variant = Clip.enum_value("AlphaMode", props.get("AlphaMode", 0))
	var mode := 1 if alpha_mode == 1 else 0
	var count := 1 if _global_override else mesh.mesh.get_surface_count()
	for i in count:
		var base := mesh.material_override if _global_override else mesh.get_active_material(i)
		_original.append(mesh.material_override if _global_override else mesh.get_surface_override_material(i))
		var material := _derive(base, maps, tint, mode)
		_applied.append(material)
		if _global_override: mesh.material_override = material
		else: mesh.set_surface_override_material(i, material)


static func _derive(source: Material, maps: Array[Texture2D], tint: Color, mode: int) -> StandardMaterial3D:
	var material := source.duplicate(false) as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
	if maps[0] != null:
		material.albedo_texture = maps[0]
		material.albedo_color = Color(tint.r, tint.g, tint.b, material.albedo_color.a)
		material.vertex_color_use_as_albedo = false
		if mode == 1: material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif tint != Color.WHITE:
		material.albedo_color *= tint
	if maps[1] != null:
		material.normal_enabled = true
		material.normal_texture = maps[1]
	if maps[2] != null:
		material.roughness = 1.0
		material.roughness_texture = maps[2]
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if maps[3] != null:
		material.metallic = 1.0
		material.metallic_texture = maps[3]
		material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.uv1_triplanar = false
	return material


func _restore() -> void:
	if is_instance_valid(_mesh):
		if _global_override and not _applied.is_empty():
			if _mesh.material_override == _applied[0]: _mesh.material_override = _original[0]
		elif _mesh.mesh != null:
			for i in mini(_original.size(), _mesh.mesh.get_surface_count()):
				if _mesh.get_surface_override_material(i) == _applied[i]:
					_mesh.set_surface_override_material(i, _original[i])
	_mesh = null
	_original.clear()
	_applied.clear()
