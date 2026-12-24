extends Node3D
## One logical Roblox Decal/Texture; its mesh is a private renderer child.
## Shared by import, Studio, Luau-created Instances and gameplay manifests.
const R6Geometry = preload("res://addons/roblox_runtime/bobux_r6_geometry.gd")
const GridMaterial = preload("res://addons/roblox_runtime/grid_texture_material.gd")
const FACE_NAMES := ["Right", "Top", "Back", "Left", "Bottom", "Front"]
const RESAMPLE_MODES := ["Default", "Pixelated"]
const KEYS=["Texture","ResampleMode","Color3","Transparency","LocalTransparencyModifier","Face","ZIndex","StudsPerTileU","StudsPerTileV","OffsetStudsU","OffsetStudsV"]
const COMMON={"Texture":"","ResampleMode":0,"Color3":Color.WHITE,"Transparency":0.0,"LocalTransparencyModifier":0.0,"Face":5,"ZIndex":1}
const TILING={"StudsPerTileU":2.0,"StudsPerTileV":2.0,"OffsetStudsU":0.0,"OffsetStudsV":0.0}
const NORMALS=[Vector3.RIGHT,Vector3.UP,Vector3.FORWARD,Vector3.LEFT,Vector3.DOWN,Vector3.BACK]
const ROTATIONS=[Vector3(0,PI*.5,0),Vector3(-PI*.5,0,0),Vector3(0,PI,0),Vector3(0,-PI*.5,0),Vector3(PI*.5,0,0),Vector3.ZERO]
var _queued:=false
var _size_signature:Array=[]
var _last_content:=""
var _resolved_content:=""
var _texture:Texture2D
var _observed_mesh:Mesh

func _ready() -> void:
	set_notify_transform(true)
	refresh_face()
func _notification(what:int) -> void:
	if what in [NOTIFICATION_PARENTED,NOTIFICATION_UNPARENTED]:
		if what==NOTIFICATION_UNPARENTED and face_renderer()!=null: face_renderer().visible=false
		_size_signature=[]
		_request_refresh()
	elif what==NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree():
		var part:=get_parent() as MeshInstance3D
		if part!=null and _signature(part)!=_size_signature: _request_refresh()
func _request_refresh() -> void:
	if _queued: return
	_queued=true
	call_deferred("_refresh_deferred")
func _refresh_deferred() -> void:
	_queued=false
	if not is_queued_for_deletion(): refresh_face()
func has_face_property(key:String) -> bool:
	if key == "ResampleMode":
		# The procedural grid and curved avatar preview are not ordinary image quads.
		var preview := face_renderer()
		if preview != null and (preview.material_override is GridMaterial or not preview.mesh is QuadMesh): return false
	return COMMON.has(key) or (get_meta("roblox_class","")=="Texture" and TILING.has(key))
func face_property(key:String) -> Variant:
	var fallback:Variant=COMMON.get(key,TILING.get(key))
	var props:Dictionary=get_meta("roblox_properties",{})
	var value:Variant=get_meta(key,props.get(key,fallback))
	if key=="Color3":
		if value is Color: return value
		if value is Array and value.size()>=3: return Color(float(value[0]),float(value[1]),float(value[2]))
		return Color.WHITE
	if key=="Face":
		var normalized:Variant=normalize_face_property(key,value)
		return normalized if normalized!=null else 5
	if key == "ResampleMode":
		var mode: Variant = normalize_face_property(key, value)
		return mode if mode != null else 0
	if key=="ZIndex": return int(value)
	if key in ["StudsPerTileU","StudsPerTileV"]:
		return float(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)>0 else 2.0
	return value
func normalize_face_property(key:String,value:Variant) -> Variant:
	if not has_face_property(key): return null
	if key=="Color3":
		if not value is Color: return null
	elif key=="Texture":
		if typeof(value) in [TYPE_INT,TYPE_FLOAT]: value=str(value)
		if not value is String: return null
	elif key=="Face":
		if value is Object and value.has_method("value"):
			if value.has_method("enum_type") and (value.enum_type()==null or value.enum_type().name()!="NormalId"): return null
			value=value.value()
		if value is String:
			value=int(value) if value.is_valid_int() else FACE_NAMES.find(value)
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or int(value)<0 or int(value)>5: return null
		value=int(value)
	elif key == "ResampleMode":
		if value is String:
			value = int(value) if value.is_valid_int() else RESAMPLE_MODES.find(value)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or (value != 0 and value != 1): return null
		value = int(value)
	else:
		if value is bool: value=0.0
		elif value is String: value=value.to_float() if value.is_valid_float() else 0.0
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT]: value=0.0
		if key=="ZIndex": value=int(value) if is_finite(float(value)) else 0
		else:
			value=PackedFloat32Array([float(value)])[0]
			if key in ["StudsPerTileU","StudsPerTileV"] and (not is_finite(value) or value<=0): value=face_property(key)
	return value
func write_face_property(key:String,value:Variant) -> bool:
	value=normalize_face_property(key,value)
	if value==null: return false
	var props:Dictionary=get_meta("roblox_properties",{}).duplicate(false)
	props[key]=[value.r,value.g,value.b] if value is Color else value
	set_meta("roblox_properties",props)
	set_meta(key,value)
	refresh_face()
	return true
func _stud_scale() -> float:
	var cursor:Node=self
	while cursor!=null:
		if cursor.has_meta("roblox_stud_scale"): return maxf(float(cursor.get_meta("roblox_stud_scale")),.0001)
		cursor=cursor.get_parent()
	return .5
func _signature(part:MeshInstance3D) -> Array:
	return [part.mesh,part.mesh.get_aabb() if part.mesh else AABB(),part.global_basis.get_scale().abs() if part.is_inside_tree() else part.basis.get_scale().abs(),_stud_scale()]
func face_renderer() -> MeshInstance3D:
	return get_node_or_null("RobloxFaceRenderer") as MeshInstance3D
func refresh_face() -> void:
	var part:=get_parent() as MeshInstance3D
	var renderer:=face_renderer()
	if part==null or part.mesh==null:
		if renderer!=null: renderer.visible=false
		return
	# Decals have no CFrame of their own. Generic Node3D serializer values
	# from old saves must not displace them from their owning Part.
	transform=Transform3D.IDENTITY
	_size_signature=_signature(part)
	if _observed_mesh!=part.mesh:
		if _observed_mesh!=null and _observed_mesh.changed.is_connected(_request_refresh): _observed_mesh.changed.disconnect(_request_refresh)
		_observed_mesh=part.mesh
		if not _observed_mesh.changed.is_connected(_request_refresh): _observed_mesh.changed.connect(_request_refresh)
	if renderer==null:
		renderer=MeshInstance3D.new()
		renderer.name="RobloxFaceRenderer"
		renderer.set_meta("bobux_runtime_generated",true)
		renderer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		renderer.mesh=QuadMesh.new()
		add_child(renderer)
	var face:=clampi(int(face_property("Face")),0,5)
	var curved: bool = face == 5 and get_meta("roblox_class", "") == "Decal" and part.get_meta("roblox_properties", {}).get(R6Geometry.KEY, "") == "Head"
	if curved and R6Geometry.face_mesh() != null:
		renderer.mesh = R6Geometry.face_mesh()
		renderer.transform = Transform3D.IDENTITY
	else:
		if not renderer.mesh is QuadMesh or renderer.mesh.get_meta("bobux_face_owner", 0) != get_instance_id():
			renderer.mesh = QuadMesh.new()
			renderer.mesh.set_meta("bobux_face_owner", get_instance_id())
		var bounds := part.mesh.get_aabb()
		var dimensions := bounds.size.abs()
		var axis := 0 if face in [0, 3] else 1 if face in [1, 4] else 2
		(renderer.mesh as QuadMesh).size = face_dimensions(face, dimensions)
		var world_scale: Vector3 = _size_signature[2]
		var offset := 0.002 * _stud_scale() / maxf(world_scale[axis], 0.000001)
		renderer.position = bounds.get_center() + NORMALS[face] * (dimensions[axis] * 0.5 + offset)
		renderer.rotation = ROTATIONS[face]
	var content:=str(face_property("Texture"))
	if content!=_last_content or _texture==null:
		_last_content=content
		_resolved_content=_resolve_content(content)
		_texture=_load_texture(_resolved_content)
	# Only the native checkered Texture is a fine tiling grid. Decals, avatar
	# faces, and ordinary authored textures keep their original filtering.
	var checker: bool = get_meta("roblox_class", "") == "Texture" and GridMaterial.matches_source(_resolved_content, get_meta("roblox_properties", {}))
	var material = renderer.material_override
	if material == null or material.get_meta("bobux_face_owner", 0) != get_instance_id() or checker != (material is GridMaterial):
		if checker:
			material = GridMaterial.new()
		else:
			material = StandardMaterial3D.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.set_meta("bobux_face_owner", get_instance_id())
		renderer.material_override = material
	material.albedo_texture = R6Geometry.face_texture() if curved and content == R6Geometry.FACE else _texture
	if material is StandardMaterial3D:
		var pixelated: bool = face_property("ResampleMode") == 1
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS if pixelated else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if curved else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	renderer.visible = material.albedo_texture != null
	set_meta("bobux_face_texture_status","ready" if _texture!=null else "missing_texture")
	var tint:Color=face_property("Color3")
	var transparency:=float(face_property("Transparency"))
	var local_transparency:=float(face_property("LocalTransparencyModifier"))
	tint.a=clampf((1.0-transparency)*(1.0-local_transparency),0,1) if is_finite(transparency) and is_finite(local_transparency) else 0.0
	material.albedo_color=tint
	var parent_material:=part.get_active_material(0) as StandardMaterial3D
	if parent_material!=null: material.roughness=parent_material.roughness
	material.uv1_scale=Vector3.ONE
	material.uv1_offset=Vector3.ZERO
	if get_meta("roblox_class","")=="Texture":
		var studs:=preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").read(part,_stud_scale())
		var face_studs:=face_dimensions(face,studs)
		var tile:=Vector2(float(face_property("StudsPerTileU")),float(face_property("StudsPerTileV")))
		if tile.x<=0 or not is_finite(tile.x): tile.x=2
		if tile.y<=0 or not is_finite(tile.y): tile.y=2
		material.uv1_scale=Vector3(face_studs.x/tile.x,face_studs.y/tile.y,1)
		material.uv1_offset=Vector3(float(face_property("OffsetStudsU"))/tile.x,float(face_property("OffsetStudsV"))/tile.y,0)
	_refresh_priorities(part)
static func face_dimensions(face:int,dimensions:Vector3) -> Vector2:
	if face in [0,3]: return Vector2(dimensions.z,dimensions.y)
	if face in [1,4]: return Vector2(dimensions.x,dimensions.z)
	return Vector2(dimensions.x,dimensions.y)
func _refresh_priorities(part:Node) -> void:
	var faces:Array=[]
	for child in part.get_children():
		if child.has_method("face_renderer") and child.face_renderer()!=null: faces.append(child)
	faces.sort_custom(func(a,b):return int(a.face_property("ZIndex"))<int(b.face_property("ZIndex")))
	for index in faces.size(): faces[index].face_renderer().material_override.render_priority=mini(index+1,127)
func _resolve_content(content:String) -> String:
	if content.is_empty(): return ""
	var record:Dictionary=get_meta("runtime_object_data",{})
	if _path_exists(content): return content
	var builtin:="res://addons/rbxl_importer/builtin_assets"
	if content.begins_with("rbxasset://"):
		var builtin_path:=content.trim_prefix("rbxasset://")
		if builtin_path.to_lower().begins_with("textures/"):
			builtin_path="textures/"+builtin_path.substr("textures/".length())
		var candidate:=builtin.path_join(builtin_path)
		if _path_exists(candidate): return candidate
	var id:=""
	if content.begins_with("rbxassetid://"): id=content.trim_prefix("rbxassetid://")
	elif content.is_valid_int(): id=content
	elif "id=" in content: id=content.get_slice("id=",1).get_slice("&",0)
	if id.is_valid_int():
		for extension in ["asset.png","asset.jpg","asset.jpeg","asset.webp","png","jpg","jpeg","webp"]:
			for folder in [builtin] + preload("res://addons/rbxl_importer_v2/studio_cache.gd").ASSET_DIRS:
				var candidate:String=folder.path_join(id+"."+extension)
				if _path_exists(candidate): return candidate
	if content==str(record.get("texture","")):
		var cached:=str(record.get("resolved_path",record.get("file","")))
		if _path_exists(cached): return cached
	return ""
func _path_exists(path:String) -> bool:
	if path.is_empty(): return false
	if path.begins_with("res://") and ResourceLoader.exists(path): return true
	if FileAccess.file_exists(path): return true
	var tree:=Engine.get_main_loop() as SceneTree
	var media:=tree.root.get_node_or_null("MapMediaStream") if tree!=null else null
	return media!=null and media.can_stream(path)
func _load_texture(path:String) -> Texture2D:
	if path.is_empty(): return null
	if path.begins_with("res://") and ResourceLoader.exists(path): return load(path) as Texture2D
	var media:Node=(Engine.get_main_loop() as SceneTree).root.get_node_or_null("MapMediaStream")
	return media.request_texture(path,Color.TRANSPARENT) if media!=null else null
func runtime_record() -> Dictionary:
	var data:Dictionary=get_meta("runtime_object_data",{}).duplicate(true)
	data.merge({"class":get_meta("roblox_class","Decal"),"name":get_meta("Name",name),"roblox_ref":get_meta("roblox_ref",""),"parent_ref":get_parent().get_meta("roblox_ref","") if get_parent()!=null else "","texture":face_property("Texture"),"resolved_path":_resolved_content,"face":face_property("Face"),"transparency":face_property("Transparency"),"local_transparency_modifier":face_property("LocalTransparencyModifier"),"z_index":face_property("ZIndex"),"properties":serializable_properties()},true)
	var tint:Color=face_property("Color3")
	data["color"]=[tint.r,tint.g,tint.b]
	for pair in [["StudsPerTileU","studs_per_tile_u"],["StudsPerTileV","studs_per_tile_v"],["OffsetStudsU","offset_studs_u"],["OffsetStudsV","offset_studs_v"]]:
		if has_face_property(pair[0]): data[pair[1]]=face_property(pair[0])
	data.erase("local_transparency_modifier")
	data.erase("file")
	data.erase("path")
	return data
func serializable_properties() -> Dictionary:
	var props:Dictionary=get_meta("roblox_properties",{}).duplicate(true)
	for key in KEYS:
		if not has_face_property(key) or key=="LocalTransparencyModifier": continue
		# Do not add a default field to old maps or overwrite a future saved mode.
		if key == "ResampleMode" and not has_meta(key): continue
		var value:Variant=face_property(key)
		props[key]=[value.r,value.g,value.b] if value is Color else value
	props.erase("LocalTransparencyModifier")
	props["Name"]=str(get_meta("Name",name))
	return props
func load_runtime_record(data:Dictionary) -> void:
	set_meta("roblox_class",str(data.get("class","Decal")))
	set_meta("roblox_ref",str(data.get("roblox_ref","")))
	set_meta("Name",str(data.get("name",get_meta("roblox_class"))))
	name=str(get_meta("Name"))
	set_meta("runtime_object_data",data.duplicate(true))
	var props:Dictionary=data.get("properties",{}).duplicate(true)
	if not props.has("Texture") and not data.has("texture"):
		props["Texture"]=str(data.get("resolved_path",data.get("file","")))
	for pair in [["Texture","texture"],["Color3","color"],["Transparency","transparency"],["Face","face"],["ZIndex","z_index"],["LocalTransparencyModifier","local_transparency_modifier"],["StudsPerTileU","studs_per_tile_u"],["StudsPerTileV","studs_per_tile_v"],["OffsetStudsU","offset_studs_u"],["OffsetStudsV","offset_studs_v"]]:
		if not props.has(pair[0]) and data.has(pair[1]): props[pair[0]]=data[pair[1]]
	set_meta("roblox_properties",props)
	add_to_group("studio_runtime_objects")
