extends RefCounted
## Static, already-imported MeshPart only. Never re-open source_asset_path or
## the model cache named by the selection. Keep plain surface values, not
## nodes, external resources, material scripts, metadata or skeletons.
const MAX_VERTICES := 50000
const MAX_INDICES := 150000
const UNIT_BOX := AABB(Vector3.ONE * -.5, Vector3.ONE)


static func candidate(part: MeshInstance3D, fitted_pin := "") -> bool:
	if part.top_level or not part.is_visible_in_tree() or not part.is_in_group("studio_parts") or not part.has_meta("bobux_mesh_resource_asset"): return false
	if part.get_meta("shape_type", "") != "MeshPart" or part.get_meta("roblox_proxy_geometry", false) or part.has_meta("bobux_asset_error"): return false
	if part.skin != null or part.material_overlay != null or part.transparency > 0 or part.get_meta("transparency", 0.0) != 0: return false
	var mesh := part.mesh as ArrayMesh
	if mesh == null or mesh.get_script() != null or mesh.get_surface_count() != 1 or mesh.get_blend_shape_count() != 0: return false
	if mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES or mesh.surface_get_array_len(0) > MAX_VERTICES \
			or mesh.surface_get_array_index_len(0) > MAX_INDICES: return false
	# An existing fitted Handle has exactly two additional inert leaves.
	var extra := {}
	if not fitted_pin.is_empty():
		var anchor := preload("res://addons/roblox_studio/studio_accessory_anchor.gd")
		if anchor.part_name("R15", fitted_pin).is_empty(): return false
		for label in [fitted_pin, "AccessoryWeld"]:
			var node := part.get_node_or_null(NodePath(label))
			if node == null or node.get_script() != null or node.get_child_count() > 0 \
					or node.get_meta("roblox_class", "") != ("Weld" if label == "AccessoryWeld" else "Attachment"): return false
			extra[node] = true
	if part.get_child_count() > 2 + extra.size(): return false
	for child in part.get_children():
		if extra.has(child): continue
		if not child is StaticBody3D or child.name not in [&"CollisionBody", &"SelectionBody"] \
				or child.get_script() != null or child.get_child_count() > 1: return false
		for shape in child.get_children():
			if not shape is CollisionShape3D or shape.get_script() != null or shape.get_child_count() > 0: return false
	var mat := part.get_active_material(0) as StandardMaterial3D
	return mat != null and mat.get_script() == null and mat.next_pass == null and mat.albedo_texture == null \
			and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not mat.emission_enabled \
			and not mat.normal_enabled and not mat.ao_enabled and not mat.detail_enabled \
			and mat.roughness_texture == null and mat.metallic_texture == null and mat.albedo_color.a == 1.0


static func _color(value: Color) -> bool:
	for channel in [value.r, value.g, value.b, value.a]:
		if not is_finite(channel) or channel < 0.0 or channel > 1.0: return false
	return true


static func capture(host: Node, part: MeshInstance3D, fitted_pin := "") -> Dictionary:
	var unit: float = host._get_workspace_stud_scale()
	if not is_finite(unit) or unit <= 0 or not candidate(part, fitted_pin): return {}
	var arrays := part.mesh.surface_get_arrays(0)
	if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_BONES] != null or arrays[Mesh.ARRAY_WEIGHTS] != null: return {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := vertices.size()
	if count < 3 or count > MAX_VERTICES: return {}
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.size() > MAX_INDICES or (indices.size() if not indices.is_empty() else count) % 3 != 0: return {}
	for index in indices:
		if index < 0 or index >= count: return {}
	var box := AABB(vertices[0], Vector3.ZERO)
	for p in vertices:
		if not p.is_finite() or p.length_squared() > 1.0e12: return {}
		box = box.expand(p)
	if not box.has_volume() or box.size[box.size.min_axis_index()] < .00001: return {}
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	if normals.size() not in [0, count] or uv.size() not in [0, count] or colors.size() not in [0, count]: return {}
	# Center the vertex cloud in a unit box. Shape dimensions live in the
	# Handle's scale, like Studio primitives, so Scale and Size stay editable.
	var center := box.get_center()
	for i in count:
		vertices[i] = (vertices[i] - center) / box.size
		if not normals.is_empty():
			if not normals[i].is_finite(): return {}
			normals[i] = (normals[i] * box.size).normalized()
		if not uv.is_empty() and not uv[i].is_finite(): return {}
		if not colors.is_empty() and not _color(colors[i]): return {}
	var basis := part.global_basis.scaled_local(box.size / unit)
	var span := (Transform3D(basis, Vector3.ZERO) * UNIT_BOX).size
	if not span.is_finite() or span[span.min_axis_index()] <= 0: return {}
	var shrink := minf(1.0, minf(2.88 / maxf(span.x, span.z), 1.9 / span.y))
	var pose := Transform3D(basis.scaled_local(Vector3.ONE * shrink), Vector3.UP * (span.y * .5 * shrink + .026))
	var mat := part.get_active_material(0) as StandardMaterial3D
	if not _color(mat.albedo_color) or not is_finite(mat.roughness) or not is_finite(mat.metallic): return {}
	var piece := {"shape": "MeshPart", "pose": pose, "color": mat.albedo_color, "vertices": vertices, "indices": indices,
			"normals": normals, "uv": uv, "colors": colors, "roughness": mat.roughness, "metallic": mat.metallic,
			"vertex_color": mat.vertex_color_use_as_albedo, "srgb": mat.vertex_color_is_srgb, "shading": mat.shading_mode,
			"cull": mat.cull_mode}
	return {"id": part.get_instance_id(), "workspace": host.placement_parent.get_instance_id(), "data": host.data_model.get_instance_id(),
			"mesh_id": part.mesh.get_instance_id(), "mat_id": mat.get_instance_id(), "parent": part.get_parent().get_instance_id(),
			"unit": unit, "pose": part.global_transform, "unscaled": box, "pieces": [piece], "shrink": shrink, "span": span * shrink}


static func build(piece: Dictionary) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = piece.vertices
	if not piece.indices.is_empty(): arrays[Mesh.ARRAY_INDEX] = piece.indices
	if not piece.normals.is_empty(): arrays[Mesh.ARRAY_NORMAL] = piece.normals
	if not piece.uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = piece.uv
	if not piece.colors.is_empty(): arrays[Mesh.ARRAY_COLOR] = piece.colors
	var clean := ArrayMesh.new()
	clean.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = piece.color
	mat.vertex_color_use_as_albedo = piece.vertex_color
	mat.vertex_color_is_srgb = piece.srgb
	mat.roughness = piece.roughness
	mat.metallic = piece.metallic
	mat.shading_mode = piece.shading
	mat.cull_mode = piece.cull
	clean.surface_set_material(0, mat)
	var result := MeshInstance3D.new()
	result.mesh = clean
	result.transform = piece.pose
	return result


static func bundle(host: Node, piece: Dictionary) -> Dictionary:
	# Stage a brand-new, value-only mesh using Bobux's regular model cache.
	# An unavailable destination must not leave a broken accessory in a rig.
	var root_dir := DirAccess.open("user://")
	if root_dir == null or root_dir.is_link("studio_model_cache"): return {}
	var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
	if nonce.length() != 32: return {}
	var key := "fitted_" + nonce
	var file := key + "_000.res"
	var dir := DirAccess.open("user://studio_model_cache")
	if dir != null and (dir.is_link(file) or dir.file_exists(file)): return {}
	var holder := build(piece)
	host._cache_exact_model_mesh(holder, key, 0)
	var path := str(holder.get_meta("bobux_mesh_resource_asset", ""))
	var mesh := holder.mesh
	holder.free()
	if path != "user://studio_model_cache/" + file or not FileAccess.file_exists(path) or FileAccess.get_size(path) <= 0: return {}
	return {"path": path, "mesh": mesh}


static func install(host: Node, part: MeshInstance3D, asset: Dictionary) -> void:
	part.set_surface_override_material(0, null)
	part.mesh = asset.mesh
	part.set_meta("shape_type", "MeshPart")
	part.set_meta("roblox_class", "MeshPart")
	part.set_meta("bobux_mesh_resource_asset", asset.path)
	part.set_meta("roblox_mesh_applied", true)
	host._update_block_collision(part)
