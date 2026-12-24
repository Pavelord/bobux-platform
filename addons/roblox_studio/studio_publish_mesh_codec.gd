extends RefCounted
## Only the numeric input accepted by RobloxMeshJsonLoader is allowed through.
## Never deserialize a .res, a script, a packed scene, or material from disk.
const MAX_VERTICES := 50000
const MAX_INDICES := 300000
const MAX_TEXTURE_PIXELS := 4096 * 4096

static func _error(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

static func _numbers(values: Variant, expected: int) -> bool:
	if not values is Array or values.size() != expected: return false
	for value in values:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or absf(value) > 1e9:
			return false
	return true

static func normalize(source: Variant) -> Dictionary:
	if not source is Dictionary or not source.get("vertices") is Array or not source.get("indices") is Array:
		return _error("Expected a mesh document with vertex and index arrays.")
	var vertices: Array = source.vertices
	var indices: Array = source.indices
	if vertices.size() < 9 or vertices.size() % 3 or vertices.size() > MAX_VERTICES * 3 or not _numbers(vertices, vertices.size()):
		return _error("Invalid mesh vertices or more than %d vertices. Simplify the model before publishing." % MAX_VERTICES)
	var count := int(vertices.size() / 3)
	if indices.size() < 3 or indices.size() % 3 or indices.size() > MAX_INDICES or not _numbers(indices, indices.size()):
		return _error("Invalid triangle list or too many triangles. Simplify the model before publishing.")
	for index in indices:
		if index < 0 or index >= count or int(index) != index:
			return _error("Triangle index outside the mesh.")
	var clean := {"vertices": vertices, "indices": indices}
	var strides := {"normals": 3, "uvs": 2, "colors": 4}
	for field in strides:
		if not source.has(field): continue
		var values: Variant = source[field]
		if values is Array and values.is_empty(): continue
		if not _numbers(values, count * strides[field]):
			return _error("Invalid '%s' in mesh data." % field)
		if field == "colors":
			for channel in values:
				if channel < 0 or channel > 255 or int(channel) != channel:
					return _error("Invalid mesh color channel.")
		clean[field] = values
	if source.get("normalized_to_unit_bounds", false) == true:
		clean["normalized_to_unit_bounds"] = true
		for field in ["source_bounds_min", "source_bounds_max", "source_bounds_size"]:
			if not _numbers(source.get(field), 3): return _error("Incomplete source bounds.")
			clean[field] = source[field]
	return {"ok": true, "bytes": JSON.stringify(clean).to_utf8_buffer()}

static func from_active_part(part: MeshInstance3D) -> Dictionary:
	var mesh := part.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return _error("Publish a static triangle mesh with one material, or keep this model in a local draft.")
	if mesh.get_blend_shape_count() != 0 or part.skin != null:
		return _error("Animated models cannot be converted to static geometry.")
	if mesh.surface_get_array_len(0) > MAX_VERTICES or mesh.surface_get_array_index_len(0) > MAX_INDICES:
		return _error("Simplify this mesh before publishing. The per-mesh limit is %d vertices." % MAX_VERTICES)
	var arrays := mesh.surface_get_arrays(0)
	if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return _error("No 3D geometry in this model.")
	if arrays[Mesh.ARRAY_BONES] != null or arrays[Mesh.ARRAY_WEIGHTS] != null:
		return _error("Skinned models cannot be converted to static geometry.")
	var data := {"vertices": [], "normals": [], "uvs": [], "colors": [], "indices": []}
	for key in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		if arrays[key] == null: continue
		var target: Array = data.vertices if key == Mesh.ARRAY_VERTEX else data.normals
		for value: Vector3 in arrays[key]:
			target.append(value.x)
			target.append(value.y)
			target.append(value.z)
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			data.uvs.append(uv.x)
			data.uvs.append(uv.y)
	if arrays[Mesh.ARRAY_COLOR] != null:
		for color: Color in arrays[Mesh.ARRAY_COLOR]:
			data.colors.append(color.r8)
			data.colors.append(color.g8)
			data.colors.append(color.b8)
			data.colors.append(color.a8)
	if arrays[Mesh.ARRAY_INDEX] != null:
		data.indices = Array(arrays[Mesh.ARRAY_INDEX])
	else:
		data.indices = range(arrays[Mesh.ARRAY_VERTEX].size())
	var result := normalize(data)
	if not result.ok: return result
	var material := part.get_active_material(0)
	if material == null: return result
	if not material is StandardMaterial3D or material.next_pass != null:
		return _error("Use a standard material without shader passes for cloud publication.")
	var standard := material as StandardMaterial3D
	if standard.albedo_texture == null: return result
	if data.uvs.is_empty() or standard.uv1_triplanar:
		return _error("A textured model needs UV coordinates before publishing.")
	var texture := standard.albedo_texture
	if texture.get_width() * texture.get_height() > MAX_TEXTURE_PIXELS:
		return _error("Reduce the model texture resolution before publishing.")
	var image := texture.get_image()
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
		return _error("Could not read the model texture.")
	var png := image.save_png_to_buffer()
	if png.is_empty(): return _error("Could not convert the model texture to PNG.")
	result["png"] = png
	return result
