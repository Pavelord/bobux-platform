extends "res://tools/validate_bxms_v2.gd"
## Mixed static v3, private candidate and independent material fixture.
## It never opens legacy .res, executes map scripts, plays audio or accesses network.

func member_at(bytes: PackedByteArray, i: int) -> PackedByteArray:
	var offset := 12
	for _n in i:
		offset += 4 + bytes.decode_u32(offset)
	return bytes.slice(offset+4, offset+4+bytes.decode_u32(offset))

func compose_mixed(members: Array[PackedByteArray]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(12)
	out.encode_u32(0,0x534d5842)
	out.encode_u32(4,3)
	out.encode_u32(8,members.size())
	for member in members:
		var offset := out.size()
		out.resize(offset+4)
		out.encode_u32(offset,member.size())
		out.append_array(member)
	return out

func v1_triangle() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(132)
	out.encode_u32(0,0x534d5842)
	out.encode_u32(4,1)
	out.encode_u32(8,1)
	out.encode_u64(12,Loader.BASE|1)
	out.encode_u32(20,3)
	out.encode_float(40,1.0)
	out.encode_float(44,1.0)
	out.encode_u32(52,36)
	out.encode_float(108,1.0)
	out.encode_float(124,1.0)
	return out

func verify_v1(mesh: ArrayMesh, surface: int, expected: Dictionary, label: String) -> void:
	var raw: Array = mesh.get("_surfaces")
	var actual: Dictionary = raw[surface]
	for key in ["primitive","format","vertex_count","aabb"]:
		check(actual[key]==expected[key],label+" raw "+key)
	for key in ["vertex_data","attribute_data","index_data","skin_data"]:
		check(actual.get(key,PackedByteArray())==expected[key],label+" exact "+key)
	check(actual.get("uv_scale",Vector4.ZERO)==Vector4.ZERO,label+" implicit zero UV scale")
	check(int(actual.get("index_count",0))==expected["index_count"],label+" exact index count")
	var arrays := mesh.surface_get_arrays(surface)
	var fmt: int = expected["format"]
	var n: int = expected["vertex_count"]
	var ni: int = expected["index_count"]
	var data: PackedByteArray = expected["vertex_data"]
	var attrs: PackedByteArray = expected["attribute_data"]
	var idata: PackedByteArray = expected["index_data"]
	check(arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array,label+" vertex array")
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	check(points.size()==n,label+" decoded vertex count")
	var correct := true
	var stride := (4 if fmt&8 else 0)+(8 if fmt&16 else 0)+(8 if fmt&32 else 0)
	for i in n:
		var p := Vector3(data.decode_float(12*i),data.decode_float(12*i+4),data.decode_float(12*i+8))
		if not points[i].is_equal_approx(p): correct=false
		var off := stride*i
		if fmt&8:
			var col := Color(attrs[off]/255.0,attrs[off+1]/255.0,attrs[off+2]/255.0,attrs[off+3]/255.0)
			if not arrays[Mesh.ARRAY_COLOR][i].is_equal_approx(col): correct=false
			off+=4
		if fmt&16:
			var uv := Vector2(attrs.decode_float(off),attrs.decode_float(off+4))
			if not arrays[Mesh.ARRAY_TEX_UV][i].is_equal_approx(uv): correct=false
			off+=8
		if fmt&32:
			var uv := Vector2(attrs.decode_float(off),attrs.decode_float(off+4))
			if not arrays[Mesh.ARRAY_TEX_UV2][i].is_equal_approx(uv): correct=false
		if fmt&2:
			var oct_start := n*12 + i*(4+(4 if fmt&4 else 0))
			var normal := Vector3.octahedron_decode(Vector2(data.decode_u16(oct_start),data.decode_u16(oct_start+2))/65535.0)
			if not arrays[Mesh.ARRAY_NORMAL][i].is_equal_approx(normal): correct=false
	check(correct,label+" independently decoded positions/UV/color/normals")
	if ni>0:
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var indices_ok := ix.size()==ni
		for i in ni:
			if ix[i]!=(idata.decode_u16(i*2) if n<=65536 else idata.decode_u32(i*4)):
				indices_ok=false
		check(indices_ok,label+" independent exact triangle indices")

func verify_any_surface(mesh: ArrayMesh, surface: int, expected: Dictionary, label: String) -> void:
	if int(expected["format"]) & 0x20000000:
		verify_surface(mesh,surface,expected,label)
	else:
		verify_v1(mesh,surface,expected,label)

func render_visible(mesh: ArrayMesh) -> int:
	var viewport := SubViewport.new()
	viewport.size=Vector2i(384,384)
	viewport.transparent_bg=true
	viewport.world_3d=World3D.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color.BLACK
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=0.8
	viewport.add_child(env)
	var instance := MeshInstance3D.new()
	instance.mesh=mesh
	viewport.add_child(instance)
	var box := mesh.get_aabb()
	var center := box.get_center()
	var span := maxf(0.1,box.size.length())
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=span*1.25
	camera.near=0.01
	camera.far=span*5.0+10.0
	viewport.add_child(camera)
	camera.position=center+Vector3(1.5,1.2,2.2).normalized()*span*2.0
	camera.look_at(center)
	camera.make_current()
	var light := DirectionalLight3D.new()
	viewport.add_child(light)
	light.rotation_degrees=Vector3(-35,-25,0)
	light.light_energy=1.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var count := 0
	if image!=null and not image.is_empty():
		for y in range(0,image.get_height(),2):
			for x in range(0,image.get_width(),2):
				if image.get_pixel(x,y).a>0.02: count+=1
	viewport.queue_free()
	return count

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<2:
		push_error("Usage: -- <v2 fixture> <canonical v3 mesh asset> [private manifest]")
		quit(2)
		return
	var v2_full := FileAccess.get_file_as_bytes(args[0])
	check(V2.parse_bytes(v2_full).get("ok",false),"v2 original compatible")
	if v2_full.size()<112:
		quit(1)
		return
	var first_end := 112+v2_full.decode_u32(68)+v2_full.decode_u32(72)+v2_full.decode_u32(76)
	var member2 := patch_u32(v2_full.slice(0,first_end),8,1)
	var member1 := v1_triangle()
	check(Loader.parse_bytes(member1).get("ok",false),"v1 original compatible")
	check(Loader.parse_bytes(member2).get("ok",false),"v2 one surface compatible")
	var good := compose_mixed([member2,member1])
	var parsed := Loader.parse_bytes(good)
	check(parsed.get("ok",false),"mixed benign parses")
	if parsed.get("ok",false):
		var result := Loader.build_mesh(parsed,resolve_fixture)
		check(result.get("ok",false),"mixed benign actual ArrayMesh")
		if result.get("ok",false):
			var mesh: ArrayMesh=result["mesh"]
			check(mesh.get_surface_count()==2,"benign count and order")
			for i in mesh.get_surface_count(): verify_any_surface(mesh,i,parsed["surfaces"][i],"benign"+str(i))
			var shape := mesh.create_trimesh_shape()
			check(shape!=null and shape.get_faces().size()==6,"benign collision two triangles")
		check(not Loader.build_mesh(Loader.parse_bytes(good),func(_id):return null).get("ok",false),"unresolved material rejected")
	var malformed: Array[PackedByteArray] = [
		good.slice(0,good.size()-1), good+PackedByteArray([0]),patch_u32(good,0,0),
		patch_u32(good,4,4),patch_u32(good,8,0),patch_u32(good,8,1),patch_u32(good,8,65),
		patch_u32(good,8,3),patch_u32(good,12,0),patch_u32(good,12,131),
		patch_u32(good,12,0xffffffff),patch_u32(good,16,0),
		patch_u32(good,20,3),patch_u32(good,20,4),patch_u32(good,24,2),
		patch_u64(good,28,V2.BASE|0x40000000|7),
		compose_mixed([member1,member1]),compose_mixed([member2,member2]),
		compose_mixed([member1,v2_full]),compose_mixed([member1,good]),
		compose_mixed([member2,patch_u32(member1,20,250000)]),
		compose_mixed([member2,patch_u32(member1,24,1500000)]),
		compose_mixed([member2,patch_float(member1,96,NAN)]),
		compose_mixed([member1,patch_u64(member2,12,V2.BASE|1)]),
	]
	for i in malformed.size():
		check(not Loader.parse_bytes(malformed[i]).get("ok",false),"malformed "+str(i))
	var record := Loader.read_file(args[1])
	check(record.get("ok",false),"actual exact filename SHA+mixed parse")
	if not record.get("ok",false):
		print(record)
		quit(1)
		return
	if args.size()>2:
		var manifest: Variant=JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		check(manifest is Dictionary,"private exact-source manifest")
		if manifest is Dictionary:
			var infos: Array=manifest["asset"]["surfaces"]
			var actual_bytes:=FileAccess.get_file_as_bytes(args[1])
			check(digest(actual_bytes)==manifest["asset"]["candidate_sha256"],"exact typed payload SHA")
			check(infos.size()==record["surfaces"].size(),"source surface count")
			for i in infos.size():
				var expected: Dictionary=record["surfaces"][i]
				var info: Dictionary=infos[i]
				var nested:=member_at(actual_bytes,i)
				check(digest(nested)==info["nested_sha256"],"exact nested SHA "+str(i))
				check(digest(expected["vertex_data"]+expected["attribute_data"]+expected["index_data"])==info["geometry_sha256"],"exact original geometry SHA "+str(i))
				check(nested.decode_u32(4)==int(info["version"]),"exact representation order "+str(i))
				check(record["material_ids"][i]==info["material_id"],"exact source material "+str(i))
	var registry := Catalog.new()
	var result := Loader.build_mesh(record,registry.resolve)
	check(result.get("ok",false),"exact actual material resolution and native mesh")
	if not result.get("ok",false):
		print(result," registry: ",registry.error)
		quit(1)
		return
	var mesh: ArrayMesh=result["mesh"]
	check(mesh.get_surface_count()==3,"actual three surfaces retained")
	var n := 0
	var ni := 0
	for i in mesh.get_surface_count():
		var expected: Dictionary=record["surfaces"][i]
		verify_any_surface(mesh,i,expected,"actual "+str(i))
		n+=int(expected["vertex_count"])
		ni+=int(expected["index_count"])
	check(n==192 and ni==384,"actual 192 vertices/384 indices")
	var collision := mesh.create_trimesh_shape()
	check(collision!=null and collision.get_faces().size()==384,"actual full collision triangle count")
	var ids: PackedStringArray=record["material_ids"]
	check(ids==PackedStringArray(["4325cd49b3018eb42c1b9112af552a53ffc5317a20a5af059aaaf2a194de94be","bc216f896133042378c6942ff9109b30c3c656b1cf9cdf27d778e69fd5c844fb","8eed51901def5dac6eeae67dc643fff2ecde8de476678d7f654d64d02ae8e442"]),"all independently verified material identities")
	var colors := [Color(0.8759254813194275,0.9176869988441467,0.9258912205696106,1),Color(0.5890212059020996,0.656282365322113,0.656282365322113,1),Color(0.8532437086105347,0.9199411869049072,0.8904402256011963,0.5)]
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		check(mat!=null,"material standard "+str(i))
		if mat != null:
			check(mat.albedo_color.is_equal_approx(colors[i]),"exact albedo "+str(i))
			check(mat.emission_enabled and mat.emission==Color.BLACK,"exact emission enabled/default black "+str(i))
			check(mat.transparency==(BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS if i==2 else BaseMaterial3D.TRANSPARENCY_DISABLED),"exact alpha depth mode "+str(i))
	var pixels := await render_visible(mesh)
	check(pixels>100,"actual renderer visible pixels")
	print("[BXMS_V3] ",JSON.stringify({"checks":checks,"failures":failures,"surfaces":mesh.get_surface_count(),"vertices":n,"indices":ni,"visible_sample_pixels":pixels,"ok":failures.is_empty()}))
	quit(0 if failures.is_empty() else 1)
