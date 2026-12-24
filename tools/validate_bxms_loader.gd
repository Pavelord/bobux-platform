extends SceneTree

const Loader = preload("res://addons/rbxl_importer/roblox_bxms_loader.gd")
var failures: Array[String] = []
var passed := 0
const MID := "1111111111111111111111111111111111111111111111111111111111111111"

func check(test: bool, label: String):
	if test:
		passed += 1
	else:
		failures.append(label)

func resolver(id: String) -> Material:
	if id != MID: return null
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.RED
	return material

func encode(source: Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(12)
	bytes[0] = 66
	bytes[1] = 88
	bytes[2] = 77
	bytes[3] = 83
	bytes.encode_u32(4, 1)
	bytes.encode_u32(8, source.size())
	for i in source.size():
		var s: Dictionary = source[i]
		var head := PackedByteArray()
		head.resize(84)
		head.encode_u64(0, s.format)
		head.encode_u32(8, s.vertex_count)
		head.encode_u32(12, maxi(0, s.get("index_count", 0)))
		var box: AABB = s.aabb
		var f := [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
		for j in 6: head.encode_float(16+j*4, f[j])
		head.encode_u32(40, s.vertex_data.size())
		head.encode_u32(44, s.get("attribute_data", PackedByteArray()).size())
		head.encode_u32(48, s.get("index_data", PackedByteArray()).size())
		if i == 0:
			for j in range(52, 84): head[j] = 17
		bytes.append_array(head)
		bytes.append_array(s.vertex_data)
		bytes.append_array(s.get("attribute_data", PackedByteArray()))
		bytes.append_array(s.get("index_data", PackedByteArray()))
	return bytes

func _initialize():
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1,0,0,-1,1,0,0,1,1,0,0,-1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.UP])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(0.1,0.2),Vector2(0.3,0.4),Vector2(0.5,0.6)])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.RED, Color.GREEN, Color.BLUE])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var unindexed := []
	unindexed.resize(Mesh.ARRAY_MAX)
	unindexed[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.BACK,Vector3(1,0,1),Vector3(0,1,1)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, unindexed)
	var raw: Array = mesh.get("_surfaces")
	print("fixture format ",raw[0].format," ",raw[1].format," keys ",raw[0].keys())
	var bytes := encode(raw)
	check(bytes.size() >= 132, "payload")
	var record := Loader.parse_bytes(bytes)
	print("parsed ",record.get("error","OK"))
	check(record.get("ok", false), "parse canonical native fixture")
	if record.get("ok", false):
		var r := Loader.build_mesh(record,resolver)
		print("built ",r.get("error","OK"))
		check(r.get("ok",false), "build multisurface")
		if r.get("ok",false):
			var roundtrip: ArrayMesh = r.mesh
			var out: Array = roundtrip.get("_surfaces")
			check(out.size()==2,"two surfaces")
			for i in 2:
				for key in ["format","vertex_count","vertex_data","attribute_data","index_data","aabb"]:
					check(raw[i].get(key)==out[i].get(key),"raw exact %d:%s" % [i,key])
				check(mesh.surface_get_arrays(i)==roundtrip.surface_get_arrays(i),"decoded exact %d"%i)
			check(roundtrip.surface_get_material(0)!=null and roundtrip.surface_get_material(1)==null,"material ownership")
			check(roundtrip.create_trimesh_shape()!=null,"collision")
	check(not Loader.build_mesh(Loader.parse_bytes(bytes),Callable()).get("ok",false),"unknown material fails")
	var broken := bytes.duplicate()
	broken.encode_u32(4,2)
	check(not Loader.parse_bytes(broken).get("ok",false),"version")
	broken=bytes.duplicate()
	broken.encode_u32(8,65)
	check(not Loader.parse_bytes(broken).get("ok",false),"surface limit")
	broken=bytes.duplicate()
	broken.encode_u32(52,2147483647)
	check(not Loader.parse_bytes(broken).get("ok",false),"length")
	broken=bytes.duplicate()
	broken.encode_u32(96,0x7fc00000)
	check(not Loader.parse_bytes(broken).get("ok",false),"nan vertex")
	broken=bytes.duplicate()
	broken.encode_u16(96+raw[0].vertex_data.size()+raw[0].attribute_data.size(),3)
	check(not Loader.parse_bytes(broken).get("ok",false),"index range")
	check(not Loader.parse_bytes(bytes.slice(0,bytes.size()-1)).get("ok",false),"truncated")
	broken=bytes.duplicate()
	broken.append(1)
	check(not Loader.parse_bytes(broken).get("ok",false),"trailing")
	check(not Loader.valid_name("../abc.mesh.bxms"),"path")
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	var digest := ctx.finish().hex_encode()
	var folder := "user://bxms-fixture-"+str(Time.get_ticks_usec())
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"fixture directory")
	var path := folder.path_join("bxms_"+digest+".mesh.bxms")
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	check(Loader.read_file(path).get("ok",false),"file integrity")
	file=FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(broken)
	file.close()
	check(not Loader.read_file(path).get("ok",false),"bad hash")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	print("BXMS_RUNTIME checks=",passed," failed=",failures)
	quit(0 if failures.is_empty() else 1)

