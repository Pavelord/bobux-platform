extends RefCounted
## Private build-time registry. Never loads a registry, shader or texture path
## from a network map. All wire BXMS material IDs resolve to this audited
## bundled registry or fail explicitly. No legacy .res ResourceLoader path.
const ROOT := "res://assets/recovery/bxms_profiles/"
const MAX_REGISTRY_BYTES := 8 * 1024 * 1024
const MAX_MATERIALS := 16384
const MAX_PROFILES := 256
# Source provenance remains exact and unmodified. Godot 4.7 treats a
# shader writing POSITION as manually projected; this reviewed water
# source only defined the orthographic branch. Supply the normal
# perspective transform, without touching any authored waves, depth,
# materials, texture/color channels or orthographic suppression.
const WATER_ORIGINAL := "385d4c038e6be7b37427583183895ef95e94c6ebb39483c579d62d31bdcc32bf"
const WATER_GODOT47 := "be7af1bf2f82dfab8ccfdfdf5e329910642b97b772ce2785987bb465e64684e1"
const WATER_BRANCH := "if (PROJECTION_MATRIX[3][3] > 0.5) { POSITION = vec4(4.0, 4.0, 4.0, 1.0); }"
const WATER_PERSPECTIVE := " else { POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0); }"
var _materials: Dictionary = {}
var _profiles: Dictionary = {}
var _cached: Dictionary = {}
var _shared: Dictionary = {}
var _shaders: Dictionary = {}
var _textures: Dictionary = {}
var _loaded := false
var error := ""

func _fail(reason: String) -> Variant:
	error = reason
	return null

static func _valid_digest(value: Variant) -> bool:
	if not value is String or value.length() != 64: return false
	for c in value:
		if not "0123456789abcdef".contains(c): return false
	return true

static func _sha(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK or ctx.update(bytes) != OK: return ""
	return ctx.finish().hex_encode()

func load_registry() -> bool:
	if _loaded: return true
	var path := ROOT + "materials.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("BXMS_TRUSTED_REGISTRY_MISSING")
		return false
	var n := file.get_length()
	if n < 1 or n > MAX_REGISTRY_BYTES:
		_fail("BXMS_REGISTRY_SIZE")
		return false
	var decoded: Variant = JSON.parse_string(file.get_as_text())
	if not decoded is Dictionary or decoded.get("version") != 1 or not decoded.get("materials") is Dictionary or not decoded.get("approved_shaders") is Dictionary:
		_fail("BXMS_REGISTRY_SCHEMA")
		return false
	_materials = decoded["materials"]
	_profiles = decoded["approved_shaders"]
	if _materials.size() > MAX_MATERIALS or _profiles.size() > MAX_PROFILES:
		_fail("BXMS_REGISTRY_COUNT")
		return false
	_loaded = true
	return true

func resolve(id: String) -> Material:
	error = ""
	if not _valid_digest(id) or not load_registry(): return null
	if _cached.has(id): return _cached[id]
	var descriptor: Variant = _materials.get(id)
	if not descriptor is Dictionary or not descriptor.get("parameters") is Dictionary:
		return _fail("BXMS_MATERIAL_NOT_APPROVED")
	# Geometry material identities stay distinct in the bundle; duplicate
	# immutable appearance descriptors may share the same Material instance.
	var key := JSON.stringify(descriptor, "", true, true)
	if _shared.has(key):
		_cached[id] = _shared[key]
		return _cached[id]
	var material := _construct(descriptor)
	if material != null:
		_cached[id] = material
		_shared[key] = material
	return material

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= 10000000.0

func _read_verified(path: String, expected_hash: String, limit: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return PackedByteArray()
	var size := f.get_length()
	if size < 1 or size > limit: return PackedByteArray()
	var b := f.get_buffer(size)
	f.close()
	if b.size() != size or _sha(b) != expected_hash: return PackedByteArray()
	return b

func _shader(hash: String) -> Shader:
	if _shaders.has(hash): return _shaders[hash]
	if not _valid_digest(hash) or not _profiles.has(hash): return _fail("BXMS_SHADER_NOT_APPROVED")
	var b := _read_verified(ROOT + "shaders/" + hash + ".gdshader.txt", hash, 128 * 1024)
	if b.is_empty() or b.has(0): return _fail("BXMS_SHADER_HASH")
	var source := b.get_string_from_utf8()
	if hash == WATER_ORIGINAL:
		if source.count(WATER_BRANCH) != 1: return _fail("BXMS_WATER_ADAPTER_SOURCE")
		source = source.replace(WATER_BRANCH, WATER_BRANCH + WATER_PERSPECTIVE)
		if _sha(source.to_utf8_buffer()) != WATER_GODOT47: return _fail("BXMS_WATER_ADAPTER_HASH")
	var shader := Shader.new()
	shader.code = source
	_shaders[hash] = shader
	return shader

func _texture(raw: Variant) -> Texture2D:
	if not raw is Dictionary or raw.get("type") != "texture" or raw.get("mipmaps", true) != false:
		return _fail("BXMS_TEXTURE_SCHEMA")
	var digest: Variant = raw.get("pixel_sha256")
	if not _valid_digest(digest): return _fail("BXMS_TEXTURE_HASH")
	var w: Variant = raw.get("width")
	var h: Variant = raw.get("height")
	if not _number(w) or not _number(h) or float(w) != floorf(float(w)) or float(h) != floorf(float(h)) or int(w) < 1 or int(w) > 2048 or int(h) < 1 or int(h) > 2048:
		return _fail("BXMS_TEXTURE_BOUNDS")
	var fmt: String = str(raw.get("format", ""))
	var channels := 3 if fmt == "RGB8" else (4 if fmt == "RGBA8" else 0)
	if channels == 0: return _fail("BXMS_TEXTURE_FORMAT")
	var key := "%s:%s:%d:%d" % [digest, fmt, int(w), int(h)]
	if _textures.has(key): return _textures[key]
	var required := int(w) * int(h) * channels
	var b := _read_verified(ROOT + "images/" + str(digest) + "." + fmt.to_lower() + ".raw", str(digest), required)
	if b.size() != required: return _fail("BXMS_TEXTURE_HASH_OR_SIZE")
	var image := Image.create_from_data(int(w), int(h), false, Image.FORMAT_RGB8 if channels == 3 else Image.FORMAT_RGBA8, b)
	if image == null or image.is_empty(): return _fail("BXMS_TEXTURE_CREATE")
	var texture := ImageTexture.create_from_image(image)
	if texture == null: return _fail("BXMS_TEXTURE_CREATE")
	_textures[key] = texture
	return texture

func _typed(kind: String, value: Variant) -> Variant:
	if kind == "bool": return value if value is bool else _fail("BXMS_PARAM_BOOL")
	if kind == "int":
		if _number(value) and float(value) == floorf(float(value)): return int(value)
		return _fail("BXMS_PARAM_INT")
	if kind == "float": return float(value) if _number(value) else _fail("BXMS_PARAM_FLOAT")
	if kind == "texture": return _texture(value)
	var n := 2 if kind == "vec2" else (3 if kind == "vec3" else (4 if kind in ["vec4","color"] else 0))
	if n == 0 or not value is Dictionary or value.get("type") != ("vec" + str(n)):
		return _fail("BXMS_PARAM_TYPE")
	var v: Variant = value.get("value")
	if not v is Array or v.size() != n: return _fail("BXMS_PARAM_VECTOR")
	for x in v:
		if not _number(x): return _fail("BXMS_PARAM_VECTOR")
	if n == 2: return Vector2(v[0],v[1])
	if n == 3: return Vector3(v[0],v[1],v[2])
	return Color(v[0],v[1],v[2],v[3]) if kind == "color" else Vector4(v[0],v[1],v[2],v[3])

func _construct(descriptor: Dictionary) -> Material:
	var params: Dictionary = descriptor["parameters"]
	if params.size() > 128: return _fail("BXMS_PARAM_COUNT")
	var priority: Variant = params.get("render_priority", 0)
	if not _number(priority) or float(priority) != floorf(float(priority)) or int(priority) < -128 or int(priority) > 127:
		return _fail("BXMS_RENDER_PRIORITY")
	match descriptor.get("class"):
		"StandardMaterial3D":
			# Typed, reviewed static material fields; all omitted fields preserve
			# Godot defaults. Never use dynamic Object.set from a descriptor.
			for key in params:
				if key not in ["render_priority", "cull_mode", "roughness", "albedo_texture", "albedo_color", "emission_enabled", "texture_filter", "transparency"]:
					return _fail("BXMS_STANDARD_PROPERTY_NOT_APPROVED")
			var m := StandardMaterial3D.new()
			m.render_priority = int(priority)
			if params.has("cull_mode"):
				var c: Variant = params["cull_mode"]
				if not _number(c) or float(c) != floorf(float(c)) or int(c) < 0 or int(c) > 2:
					return _fail("BXMS_STANDARD_CULL")
				m.cull_mode = int(c)
			if params.has("roughness"):
				var r: Variant = params["roughness"]
				if not _number(r) or float(r) < 0.0 or float(r) > 1.0:
					return _fail("BXMS_STANDARD_ROUGHNESS")
				m.roughness = float(r)
			if params.has("albedo_color"):
				var encoded_color: Variant = params["albedo_color"]
				if not encoded_color is Dictionary or encoded_color.size() != 2:
					return _fail("BXMS_STANDARD_COLOR_SCHEMA")
				var rgba: Variant = _typed("color", encoded_color)
				if not rgba is Color: return null
				for component in encoded_color["value"]:
					if float(component) < 0.0 or float(component) > 1.0:
						return _fail("BXMS_STANDARD_COLOR_RANGE")
				m.albedo_color = rgba
			if params.has("emission_enabled"):
				if not params["emission_enabled"] is bool:
					return _fail("BXMS_STANDARD_EMISSION_BOOL")
				m.emission_enabled = params["emission_enabled"]
			if params.has("transparency"):
				var transparency_value: Variant = params["transparency"]
				if not _number(transparency_value) or float(transparency_value) != 4.0:
					return _fail("BXMS_STANDARD_TRANSPARENCY")
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			if params.has("texture_filter"):
				var filter_value: Variant = params["texture_filter"]
				if not _number(filter_value) or float(filter_value) != 2.0:
					return _fail("BXMS_STANDARD_TEXTURE_FILTER")
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			if params.has("albedo_texture"):
				var t := _texture(params["albedo_texture"])
				if t == null: return null
				m.albedo_texture = t
			return m
		"ShaderMaterial":
			var hash: Variant = descriptor.get("shader_sha256")
			if not _valid_digest(hash): return _fail("BXMS_SHADER_ID")
			var profile: Variant = _profiles.get(hash)
			if not profile is Dictionary or not profile.get("uniforms") is Dictionary:
				return _fail("BXMS_SHADER_NOT_APPROVED")
			var uniforms: Dictionary = profile["uniforms"]
			var typed_values := {}
			for key in params:
				if key == "render_priority": continue
				if not key is String or not key.begins_with("shader_parameter/"):
					return _fail("BXMS_SHADER_PROPERTY")
				var name: String = key.trim_prefix("shader_parameter/")
				if not uniforms.has(name): return _fail("BXMS_UNIFORM_NOT_APPROVED")
				if params[key] == null: continue
				var converted: Variant = _typed(str(uniforms[name]), params[key])
				if converted == null: return null
				typed_values[name] = converted
			var program := _shader(str(hash))
			if program == null: return null
			var m := ShaderMaterial.new()
			m.shader = program
			m.render_priority = int(priority)
			for name in typed_values: m.set_shader_parameter(name, typed_values[name])
			return m
	return _fail("BXMS_MATERIAL_CLASS_NOT_APPROVED")

