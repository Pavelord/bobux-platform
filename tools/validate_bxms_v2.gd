extends SceneTree
## Optional private candidate directory via -- <dir> [v1 canonical asset].
## Does not open legacy resources or launch a map/network/audio.
const V2 := preload("res://addons/rbxl_importer/roblox_bxms_v2_loader.gd")
const Loader := preload("res://addons/rbxl_importer/roblox_bxms_loader.gd")
const Catalog := preload("res://addons/rbxl_importer/bxms_material_catalog.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures.append(name)
		push_error("BXMS_V2_TEST: " + name)

func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK: return ""
	return hash.finish().hex_encode()

func resolve_fixture(id: String) -> Material:
	if id == "22".repeat(32):
		var mat := StandardMaterial3D.new()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		return mat
	return null

func verify_surface(mesh: ArrayMesh, surface: int, expected: Dictionary, label: String) -> void:
	var raw: Array = mesh.get("_surfaces")
	var actual: Dictionary = raw[surface]
	for key in ["primitive", "format", "vertex_count", "aabb"]:
		check(actual.get(key) == expected[key], label + " raw " + key)
	check(actual.get("uv_scale", Vector4.ZERO) == expected["uv_scale"], label + " exact uv_scale")
	check(int(actual.get("index_count",0)) == expected["index_count"], label + " exact index_count")
	for key in ["vertex_data","attribute_data","index_data","skin_data"]:
		check(actual.get(key,PackedByteArray()) == expected[key], label + " exact " + key)
	var arrays := mesh.surface_get_arrays(surface)
	var fmt: int = expected["format"]
	var n: int = expected["vertex_count"]
	var ni: int = expected["index_count"]
	var vs: PackedByteArray = expected["vertex_data"]
	var ats: PackedByteArray = expected["attribute_data"]
	var ix: PackedByteArray = expected["index_data"]
	var box: AABB = expected["aabb"]
	var uvscale: Vector4 = expected["uv_scale"]
	check(arrays.size()>=Mesh.ARRAY_MAX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array, label + " decoded positions type")
	if arrays.size()<Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	check(positions.size() == n, label + " decoded positions count")
	var colors: Variant = arrays[Mesh.ARRAY_COLOR]
	var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: Variant = arrays[Mesh.ARRAY_TEX_UV2]
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var correct := true
	var astride := (4 if fmt & 8 else 0) + (4 if fmt & 16 else 0) + (4 if fmt & 32 else 0)
	for i in n:
		var at := i * 8
		var p := box.position + box.size * Vector3(vs.decode_u16(at),vs.decode_u16(at+2),vs.decode_u16(at+4))/65535.0
		if not positions[i].is_equal_approx(p): correct = false
		var attr := astride*i
		if fmt & 8:
			var color := Color(ats[attr]/255.0,ats[attr+1]/255.0,ats[attr+2]/255.0,ats[attr+3]/255.0)
			if not colors[i].is_equal_approx(color): correct = false
			attr += 4
		if fmt & 16:
			var tex := Vector2(ats.decode_u16(attr),ats.decode_u16(attr+2))/65535.0
			if not uvscale.is_zero_approx(): tex = (tex - Vector2(0.5,0.5))*Vector2(uvscale.x,uvscale.y)
			if not uv[i].is_equal_approx(tex): correct = false
			attr += 4
		if fmt & 32:
			var tex := Vector2(ats.decode_u16(attr),ats.decode_u16(attr+2))/65535.0
			if not uvscale.is_zero_approx(): tex = (tex - Vector2(0.5,0.5))*Vector2(uvscale.z,uvscale.w)
			if not uv2[i].is_equal_approx(tex): correct = false
		if fmt & 2:
			var q := float(vs.decode_u16(at+6))/65535.0
			var oct_at := n*8+i*4
			var axis := Vector3.octahedron_decode(Vector2(vs.decode_u16(oct_at),vs.decode_u16(oct_at+2))/65535.0)
			var tbn := Basis(axis,absf(q*2.0-1.0)*PI)
			var tangent := Vector3(tbn.x.x,tbn.y.x,tbn.z.x)
			var expected_normal := Vector3(tbn.x.z,tbn.y.z,tbn.z.z)
			var actual_tangent := Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
			if not normals[i].is_equal_approx(expected_normal) or not actual_tangent.is_equal_approx(tangent) or tangents[4*i+3] != (1.0 if q > 0.5 else -1.0):
				correct = false
	check(correct,label + " independent position/color/UV/TBN decode")
	if ni > 0:
		var valid_indices: bool = indices.size() == ni
		var stride := 2 if n <= 65536 else 4
		for i in ni:
			if indices[i] != (ix.decode_u16(i*stride) if stride == 2 else ix.decode_u32(i*stride)):
				valid_indices = false
		check(valid_indices,label + " exact decoded triangle indices")

func patch_u32(source: PackedByteArray, offset: int, value: int) -> PackedByteArray:
	var copy := source.duplicate()
	copy.encode_u32(offset,value)
	return copy
func patch_u64(source: PackedByteArray, offset: int, value: int) -> PackedByteArray:
	var copy := source.duplicate()
	copy.encode_u64(offset,value)
	return copy
func patch_u16(source: PackedByteArray, offset: int, value: int) -> PackedByteArray:
	var copy := source.duplicate()
	copy.encode_u16(offset,value)
	return copy
func patch_float(source: PackedByteArray, offset: int, value: float) -> PackedByteArray:
	var copy := source.duplicate()
	copy.encode_float(offset,value)
	return copy

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Supply private fixture candidate directory")
		quit(2)
		return
	var folder: String = args[0]
	var fixture_path: String = args[2] if args.size()>2 else folder.path_join("benign-v2-fixture.bxms")
	var bytes := FileAccess.get_file_as_bytes(fixture_path)
	var record := V2.parse_bytes(bytes)
	check(record.get("ok",false),"version2 fixture parse")
	if not record.get("ok",false):
		print(record)
		quit(1)
		return
	check(Loader.parse_bytes(bytes).get("ok",false),"ordinary loader v2 dispatch")
	var mesh_result := Loader.build_mesh(record,resolve_fixture)
	check(mesh_result.get("ok",false),"fixture actual ArrayMesh")
	if mesh_result.get("ok",false):
		var mesh: ArrayMesh = mesh_result["mesh"]
		check(mesh.get_surface_count()==2,"two surfaces")
		for i in mesh.get_surface_count(): verify_surface(mesh,i,record["surfaces"][i],"fixture s"+str(i))
		check(mesh.surface_get_material(0) is StandardMaterial3D and mesh.surface_get_material(0).cull_mode == BaseMaterial3D.CULL_DISABLED,"typed material")
		check(mesh.surface_get_material(1)==null,"zero identity no material")
		var shape := mesh.create_trimesh_shape()
		check(shape!=null and shape.get_faces().size()==6,"collision both triangles")
	check(not Loader.build_mesh(V2.parse_bytes(bytes),func(_id): return null).get("ok",false),"unknown material rejected")
	var malformed := [
		bytes.slice(0,bytes.size()-1), bytes+PackedByteArray([0]), patch_u32(bytes,0,0),
		patch_u32(bytes,4,1), patch_u32(bytes,4,3), patch_u32(bytes,8,65),
		patch_u64(bytes,12,V2.BASE|0x40000000|1),patch_u64(bytes,12,V2.BASE|3),
		patch_u64(bytes,12,V2.BASE|0xc01),patch_u32(bytes,20,250001),
		patch_u32(bytes,24,4),patch_float(bytes,28,NAN),patch_float(bytes,28,10000000.0),
		patch_float(bytes,40,-1.0),patch_float(bytes,52,INF),patch_float(bytes,56,-1.0),
		patch_u32(bytes,68,0x80000000),patch_u32(bytes,72,0),patch_u32(bytes,76,8),
		patch_u16(bytes,188,3),patch_u64(bytes,190,V2.BASE|1)
	]
	for i in malformed.size():
		check(not V2.parse_bytes(malformed[i]).get("ok",false),"malformed "+str(i))
	check(not Loader.parse_bytes(patch_u32(bytes,4,3)).get("ok",false),"unsupported dispatcher version")
	check(not Loader.read_file(folder.path_join("benign-v2-fixture.bxms")).get("ok",false),"noncanonical filename refused")
	if args.size() > 1:
		check(Loader.read_file(args[1]).get("ok",false),"existing V1 canonical asset still parses")
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("manifest-private.json")))
	check(manifest is Dictionary,"verified candidate manifest readable")
	if not manifest is Dictionary:
		quit(1)
		return
	var registry := Catalog.new()
	var seen: Dictionary = {}
	var total_refs := 0
	var total_surfaces := 0
	var total_vertices := 0
	var total_indices := 0
	var verified_profiles := 0
	var pixel_readbacks := 0
	for map_row in manifest["converted_maps"]:
		for asset in map_row["assets"]:
			total_refs += 1
			var name: String = asset["candidate_filename"]
			if seen.has(name): continue
			seen[name] = true
			var file := folder.path_join("assets").path_join(name)
			var parsed := Loader.read_file(file)
			check(parsed.get("ok",false),name.substr(5,8)+" exact digest and bounds")
			if not parsed.get("ok",false): continue
			var result := Loader.build_mesh(parsed,registry.resolve)
			check(result.get("ok",false),name.substr(5,8)+" actual material and mesh build")
			if not result.get("ok",false):
				print("material error: ",registry.error)
				continue
			var mesh: ArrayMesh = result["mesh"]
			for i in mesh.get_surface_count():
				var label := name.substr(5,8)+" surface"+str(i)
				verify_surface(mesh,i,parsed["surfaces"][i],label)
				var info: Dictionary = asset["surfaces"][i]
				var expected: Dictionary = parsed["surfaces"][i]
				check(digest(expected["vertex_data"]+expected["attribute_data"]+expected["index_data"])==info["geometry_sha256"],label+" independently matched source geometry hash")
				var id: String = parsed["material_ids"][i]
				check(id==info["material_id"],label+" material identity")
				var params: Dictionary = manifest["materials"][id]["parameters"]
				var mat := mesh.surface_get_material(i) as StandardMaterial3D
				check(mat != null and mat.cull_mode==int(params["cull_mode"]) and is_equal_approx(mat.roughness,float(params["roughness"])),label+" exact standard material flags")
				if mat != null:
					var tex := mat.albedo_texture
					var descriptor: Dictionary = params["albedo_texture"]
					check(tex != null and tex.get_width()==int(descriptor["width"]) and tex.get_height()==int(descriptor["height"]),label+" exact texture dimensions")
					if tex != null:
						var im := tex.get_image()
						# Headless renderer may have no readback; GPU fixture
						# proves original pixel hash separately, never fake it.
						if im != null and not im.is_empty():
							check(digest(im.get_data())==descriptor["pixel_sha256"],label+" exact texture pixels")
							pixel_readbacks += 1
					verified_profiles += 1
				total_vertices += expected["vertex_count"]
				total_indices += expected["index_count"]
				total_surfaces += 1
			check(mesh.create_trimesh_shape()!=null,name.substr(5,8)+" collision from actual mesh")
	check(seen.size()==int(manifest["summary"]["distinct_payloads"]),"all distinct candidate assets")
	check(total_refs==int(manifest["summary"]["asset_references"]),"all exact asset references")
	print("[BXMS_V2] ",JSON.stringify({"checks":checks,"failures":failures,"assets":seen.size(),"refs":total_refs,"surfaces":total_surfaces,"vertices":total_vertices,"indices":total_indices,"materials":verified_profiles,"pixel_readbacks":pixel_readbacks,"ok":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
