@tool
extends RefCounted
## Content in an imported place is *not* an instruction to open a local file.
## Separate the active view from the exact authored fields in the diagnostics.
## This is intentionally not an authoring or Save As file-picker policy.

const BUILTIN := "res://addons/rbxl_importer/builtin_assets"
const TEXTURES := ["png", "jpg", "jpeg", "webp"]
const SOUNDS := ["ogg", "mp3", "wav"]
const MAX_URI_CHARS := 2048
const LEGACY_DOMAINS := ["www.roblox.com", "roblox.com", "assetdelivery.roblox.com", "novetus.mygamesonline.org"]
const MESH_KEYS := ["meshid", "meshcontent", "textureid", "texturecontent", "bobuxmeshresource"]
const IMAGE_KEYS := ["image", "imagecontent", "hoverimage", "pressedimage", "resolvedimagepath", "file", "path", "resolved_path"]
const SURFACE_KEYS := ["colormap", "colormapcontent", "normalmap", "normalmapcontent", "metalnessmap", "metalnessmapcontent", "roughnessmap", "roughnessmapcontent"]
const TEXTURE_KEYS := ["texture", "texturecontent"]
const FIELDS := {
	"Sound": ["soundid", "audiocontent"],
	"AudioPlayer": ["asset", "assetid"],
	"Decal": TEXTURE_KEYS + SURFACE_KEYS,
	"Texture": TEXTURE_KEYS + SURFACE_KEYS,
	"SpecialMesh": MESH_KEYS, "MeshPart": MESH_KEYS, "FileMesh": MESH_KEYS,
	"BlockMesh": MESH_KEYS, "CylinderMesh": MESH_KEYS,
	"UnionOperation": MESH_KEYS, "NegateOperation": MESH_KEYS, "IntersectOperation": MESH_KEYS,
	"SurfaceAppearance": SURFACE_KEYS, "MaterialVariant": SURFACE_KEYS,
	"Sky": ["skyboxbk", "skyboxdn", "skyboxft", "skyboxlf", "skyboxrt", "skyboxup", "moontextureid", "suntextureid"],
	"Shirt": ["shirttemplate"], "Pants": ["pantstemplate"],
	"ShirtGraphic": ["graphic", "graphiccontent", "texturecontent"],
	"ImageLabel": IMAGE_KEYS, "ImageButton": IMAGE_KEYS,
	"Tool": ["textureid"], "HopperBin": ["textureid"],
	"ParticleEmitter": TEXTURE_KEYS, "Beam": TEXTURE_KEYS, "Trail": TEXTURE_KEYS,
}

static func _decimal(text: String) -> String:
	# Return the exact digit sequence. Never concatenate version/query numbers.
	if text.is_empty() or text.length() > 20 or not text.is_valid_int() or text[0] in ["+", "-"]:
		return ""
	return text

static func _legacy_route(uri: String) -> String:
	var address := uri.trim_prefix("https://").trim_prefix("http://")
	var host := address.get_slice("/", 0)
	return address.substr(host.length() + 1) if host in LEGACY_DOMAINS and address.length() > host.length() else ""

static func asset_id(source: String) -> String:
	if source.length() > MAX_URI_CHARS: return ""
	if source.begins_with("rbxassetid://"):
		return _decimal(source.trim_prefix("rbxassetid://"))
	var numeric := _decimal(source)
	if not numeric.is_empty(): return numeric
	var uri := source.to_lower()
	if uri.begins_with("rbxassetid://"):
		return _decimal(uri.trim_prefix("rbxassetid://"))
	var query := ""
	if uri.begins_with("rbxthumb://"):
		query = uri.trim_prefix("rbxthumb://")
	else:
		var route := uri.trim_prefix("/") if uri.begins_with("asset?") or uri.begins_with("asset/") or uri.begins_with("/asset") else _legacy_route(uri)
		if route.get_slice("?", 0).trim_suffix("/") not in ["asset", "v1/asset", "v2/asset"]:
			return ""
		query = route.get_slice("?", 1)
	for pair in query.split("&", false):
		if pair.begins_with("id="): return _decimal(pair.trim_prefix("id="))
	return ""

static func builtin_relative(source: String, extensions: Array) -> String:
	if source.length() > MAX_URI_CHARS: return ""
	var uri := source.to_lower()
	if not uri.begins_with("rbxasset://"):
		# Only named Roblox aliases, not an arbitrary path with the same leaf.
		var route := _legacy_route(uri)
		if route in ["textures/face.png", "images/face.png", "images/shirt.png"] and "png" in extensions:
			return route
		return ""
	var relative := source.substr("rbxasset://".length())
	if relative.get_extension().to_lower() not in extensions:
		return ""
	for segment in relative.split("/", true):
		if segment.is_empty() or segment.begins_with(".") or segment.ends_with(".") or segment != segment.strip_edges():
			return ""
		for i in segment.length():
			var c := segment.unicode_at(i)
			if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c in [32, 45, 46, 95]):
				return ""
	if relative.to_lower().begins_with("textures/"):
		relative = "textures/" + relative.substr("textures/".length())
	return relative

static func builtin_texture(source: String) -> String:
	var path := builtin_relative(source, TEXTURES)
	if path.is_empty(): return ""
	if path.to_lower() in ["textures/face.png", "images/face.png"]:
		return "res://assets/avatar/default_face.png"
	var options := [BUILTIN.path_join(path), "res://images".path_join(path.get_file())]
	if path.to_lower() == "textures/spawnlocation.png": options.append("res://images/spawn.png")
	for option: String in options:
		if FileAccess.file_exists(option) or ResourceLoader.exists(option, "Texture2D"): return option
	return ""

static func _allowed(value: Variant, kind: String, depth: int = 0) -> bool:
	if depth > 4: return false
	if value is Dictionary:
		# Different consumers support different serialized Content aliases.
		for key in ["uri", "Uri", "value", "url", "path", "asset_id", "id"]:
			if value.has(key) and not _allowed(value[key], kind, depth + 1): return false
		return true
	if value is Array:
		return value.is_empty() or _allowed(value[0], kind, depth + 1)
	if not value is String: return true
	var source: String = value.strip_edges()
	if source.is_empty() or not asset_id(source).is_empty(): return true
	if kind == "mesh": return false
	return not builtin_relative(source, SOUNDS if kind == "sound" else TEXTURES).is_empty()

static func blocked_fields(klass: String, properties: Dictionary) -> Dictionary:
	var blocked := {}
	if not FIELDS.has(klass): return blocked
	var names: Array = FIELDS[klass]
	for raw_key in properties:
		var key := str(raw_key).to_lower().trim_suffix("_xml")
		if key not in names: continue
		var kind := "texture"
		if klass in ["Sound", "AudioPlayer"]: kind = "sound"
		elif key in ["meshid", "meshcontent", "bobuxmeshresource"]: kind = "mesh"
		if key in ["resolvedimagepath", "file", "path", "resolved_path", "bobuxmeshresource"] or not _allowed(properties[raw_key], kind):
			blocked[raw_key] = properties[raw_key]
	return blocked

static func active_view(properties: Dictionary, blocked: Dictionary) -> Dictionary:
	if blocked.is_empty(): return properties
	var active := properties.duplicate(false)
	clear_fields(active, blocked)
	return active

static func clear_fields(properties: Dictionary, blocked: Dictionary) -> void:
	# Also applied to deferred previews: read_record().merge(preview, true)
	# must not inadvertently restore a blocked source when a part is edited.
	for field in blocked:
		properties[field] = ""
