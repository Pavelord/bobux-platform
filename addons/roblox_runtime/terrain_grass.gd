@tool
extends RefCounted

## Optional editable-terrain decoration. A clump is drawn by a MultiMesh
## rooted on an existing collision triangle. No extra solids or save entries.
const ShaderSource := preload("res://addons/roblox_runtime/terrain_grass.gdshader")
const NAME := &"GrassBlades"
const REACH := 46.0
const MAX_CLUMPS := 192
const GRASS := 0
const OPT_IN := "BobuxGrassV1"
var _active := false
var _material: ShaderMaterial
var _clump: ArrayMesh


static func opted_in(props: Dictionary) -> bool:
	# Older templates carry inert Decoration=true from import. Only a
	# deliberate editor change may activate the new rendering in a place.
	return is_same(props.get(OPT_IN,false),true) and is_same(props.get("Decoration",false),true)


static func settings(props: Dictionary) -> Dictionary:
	var stretch: Variant = props.get("GrassLength",0.7)
	var length_value := 0.7
	if (stretch is int or stretch is float) and is_finite(float(stretch)):
		length_value = clampf(float(stretch),0.1,1.0)
	return {"Decoration":opted_in(props),"GrassLength":length_value}


func configure(surface: Node3D, grid: GridMap, props: Dictionary) -> void:
	var values := settings(props)
	var rebuild: bool = values.Decoration != _active
	_active = values.Decoration
	if _active:
		if _material == null:
			_material = ShaderMaterial.new()
			_material.shader = ShaderSource
			_material.set_shader_parameter("reach",REACH)
			_clump = _bunch()
		_material.set_shader_parameter("grass_length",values.GrassLength)
	if not rebuild: return
	for chunk in surface.get_children():
		var old := chunk.get_node_or_null(NodePath(NAME))
		if old != null and old.get_meta("bobux_runtime_generated",false):
			chunk.remove_child(old)
			old.queue_free()
		if not _active: continue
		for child in chunk.get_children():
			if child is StaticBody3D and child.get_meta("bobux_terrain_surface",false):
				var collider := child.get_child(0) as CollisionShape3D
				if collider != null and collider.shape is ConcavePolygonShape3D:
					add_to(chunk,collider.shape,grid)
				break


func update_tint(color: Color, source: Color) -> void:
	if not _active or _material == null: return
	var tint := Vector3(-1,-1,-1)
	if not color.is_equal_approx(source):
		tint = Vector3(color.r,color.g,color.b)
	_material.set_shader_parameter("blade_tint",tint)


func add_to(chunk: Node3D, ground: ConcavePolygonShape3D, grid: GridMap) -> void:
	if not _active or ground == null: return
	# No GPU mesh readback. One bounded batch per 8x8x8 chunk; sparse
	# negative keys and rebuilding just a neighbour keep identical plants.
	var placements := _scatter(ground.get_faces(),grid)
	if placements.is_empty(): return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = _clump
	instances.instance_count = placements.size()
	for i in placements.size():
		instances.set_instance_transform(i,placements[i])
	var patch := MultiMeshInstance3D.new()
	patch.name = NAME
	patch.set_meta("bobux_runtime_generated",true)
	patch.multimesh = instances
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visibility_range_end = REACH + grid.cell_size.x*7.0
	chunk.add_child(patch)


# Occupied cell corners start on the integer lattice. Surface Nets keeps
# their displacement strictly below 0.5 cell per component, so the original
# upper face and source material are unambiguous even on a relaxed slope.
func _scatter(faces: PackedVector3Array, grid: GridMap) -> Array[Transform3D]:
	var anchors := {}
	var width := grid.cell_size.x
	for i in range(0,faces.size(),3):
		var root := Vector3i((faces[i]/width).round())
		var second := Vector3i((faces[i+1]/width).round())
		var third := Vector3i((faces[i+2]/width).round())
		if root.y != second.y or root.y != third.y: continue
		var normal := (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).normalized()
		if normal.y < 0.66: continue
		var key := Vector2i(mini(root.x,mini(second.x,third.x)),mini(root.z,mini(second.z,third.z)))
		var top := Vector3i(key.x,root.y,key.y)
		if grid.get_cell_item(top + Vector3i.DOWN) != GRASS or grid.get_cell_item(top) >= 0:
			continue
		# Retain just the uppermost walkable grass patch per column.
		if not anchors.has(key) or anchors[key][0] < top.y:
			anchors[key] = [top.y,i]
		elif anchors[key][0] == top.y:
			anchors[key].append(i)
	var output: Array[Transform3D] = []
	var ordered := anchors.keys()
	ordered.sort()
	var rng := RandomNumberGenerator.new()
	var unit := minf(width * 0.30,0.6)
	for key: Vector2i in ordered:
		var pair: Array = anchors[key]
		rng.seed = (key.x*73856093) ^ (key.y*19349663) ^ (int(pair[0])*83492791)
		var side := rng.randi_range(0,pair.size()-2)
		for n in 3:
			var i: int = pair[1+(n+side)%(pair.size()-1)]
			var a := faces[i]
			var b := faces[i+1]
			var c := faces[i+2]
			var anchor := a.lerp(b.lerp(c,rng.randf()),sqrt(rng.randf())).lerp((a+b+c)/3.0,0.14)
			anchor.y -= unit*0.015
			var normal := (c-a).cross(b-a).normalized()
			var up := Vector3.UP.lerp(normal,0.31).normalized()
			var across := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)
			var forward := across.cross(up).normalized()
			var basis := Basis(up.cross(forward),up,forward)
			var scale_value := unit*rng.randf_range(0.76,1.18)
			output.append(Transform3D(basis.scaled(Vector3.ONE*scale_value),anchor))
			if output.size() >= MAX_CLUMPS: return output
	return output


# Five tapered blades share an indexed, curved profile. UV.y is distance
# from the stationary root, UV.x adds a small per-blade tint difference.
func _bunch() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in 5:
		var radial := Vector3.RIGHT.rotated(Vector3.UP,2.40*float(i))
		var side := radial.cross(Vector3.UP)*0.043
		var foot := Vector3.ZERO if i == 0 else radial*0.105
		var height := 1.0 - 0.059*float(i)
		var arch := radial*(0.10+0.051*float(i))
		var waist := foot + Vector3.UP * (0.51*height) + arch*0.24
		var tip := foot + Vector3.UP * height + arch
		var begin := vertices.size()
		vertices.append_array(PackedVector3Array([foot-side,foot+side,waist-side*0.68,waist+side*0.68,tip]))
		for h in [0.0,0.0,0.51,0.51,1.0]:
			normals.append((radial + Vector3.UP*0.46).normalized())
			uv.append(Vector2(float((i*3)%5)*0.25,h))
		for j in [0,1,2,2,1,3,2,3,4]:
			indices.append(begin+j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,_material)
	mesh.custom_aabb = AABB(Vector3(-0.8,-0.1,-0.8),Vector3(1.6,1.2,1.6))
	return mesh
