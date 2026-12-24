@tool
class_name RobloxCsgPhysicsLoader
extends RefCounted

## Rebuilds a collision hull embedded in PhysicalConfigData.
## Roblox stores this data inside the place, so it remains available when the
## visual CSG asset is private and Asset Delivery cannot return it.

const CSG_MAGIC := "CSGPHS"
const MESH_HEADER_SIZE := 40
const MAX_VERTICES := 250000
const MAX_INDICES := 1500000
const BOUNDARY_PLANE_EPSILON := 0.00005
const MAX_COLLISION_VARIANTS := 1024
static var _collision_variants: Dictionary = {}


static func saved_visual(part: MeshInstance3D, record: Dictionary, cache: Dictionary) -> ArrayMesh:
	if not bool(record.get("roblox_csg_embedded_hull", false)) or bool(part.get_meta("roblox_mesh_applied", false)):
		return null
	var deferred := preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
	var props := deferred.read_on_node(part)
	if not cache.has("embedded_hulls"): cache["embedded_hulls"] = {}
	var mesh := load_from_property(props.get("PhysicalConfigData"), cache.embedded_hulls)
	if mesh != null:
		part.set_meta("roblox_csg_embedded_hull", true)
		part.set_meta("roblox_missing_exact_mesh", true)
	return mesh


static func load_from_property(value: Variant, cache: Dictionary = {}) -> ArrayMesh:
	var bytes := _property_bytes(value)
	if not _valid_header(bytes): return null
	var digest := _digest(bytes)
	var previous: WeakRef = cache.get(digest)
	var shared: ArrayMesh = previous.get_ref() if previous != null else null
	if shared != null:
		return shared
	var surfaces := _read_pieces(bytes)
	if surfaces.is_empty(): return null
	var mesh := _build_mesh(surfaces)
	if mesh != null:
		if cache.size() >= 4096:
			cache.clear()
		cache[digest] = weakref(mesh)
	return mesh


static func load_collision_shapes(value: Variant, dimensions: Vector3, single_hull := false) -> Array[Shape3D]:
	var shapes: Array[Shape3D] = []
	var bytes := _property_bytes(value)
	if not _valid_header(bytes): return shapes
	var key := [_digest(bytes), dimensions, single_hull]
	if _collision_variants.has(key): return _collision_variants[key]
	var pieces := _read_pieces(bytes)
	if pieces.is_empty(): return shapes
	var points: PackedVector3Array = pieces[0].vertices
	var bounds := AABB(points[0], Vector3.ZERO)
	for piece in pieces:
		for vertex: Vector3 in piece.vertices:
			bounds = bounds.expand(vertex)
	var center := bounds.get_center()
	var scale_ := dimensions / bounds.size.max(Vector3.ONE * 0.000001)
	var hull := PackedVector3Array()
	for piece in pieces:
		points = PackedVector3Array(piece.vertices)
		for index in points.size():
			points[index] = (points[index] - center) * scale_
		if single_hull:
			hull.append_array(points)
		else:
			_add_convex_shape(shapes, points)
	if single_hull: _add_convex_shape(shapes, hull)
	if _collision_variants.size() >= MAX_COLLISION_VARIANTS: _collision_variants.clear()
	_collision_variants[key] = shapes
	return shapes


static func _add_convex_shape(shapes: Array[Shape3D], points: PackedVector3Array) -> void:
	# Some archives include planar faces alongside solid hulls. Godot's convex
	# colliders need volume. Keep surfaces in the visual fallback only.
	if points.size() < 4: return
	var origin := points[0]
	var axis := Vector3.ZERO
	var normal := Vector3.ZERO
	for point in points:
		var displacement := point - origin
		if displacement.length_squared() < 0.0000000001: continue
		if axis.is_zero_approx(): axis = displacement.normalized()
		elif normal.is_zero_approx():
			var cross := axis.cross(displacement)
			if cross.length_squared() > 0.0000000001: normal = cross.normalized()
		elif absf(normal.dot(displacement)) > 0.00001:
			var shape := ConvexPolygonShape3D.new()
			shape.points = points
			shapes.append(shape)
			return


static func _valid_header(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 54 and bytes.slice(0, 6).get_string_from_ascii() == CSG_MAGIC


static func _digest(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


static func _read_pieces(bytes: PackedByteArray) -> Array[Dictionary]:
	var surfaces: Array[Dictionary] = []
	var version := int(bytes.decode_u32(6))
	var offset := 10
	match version:
		3, 5:
			pass
		6:
			offset += 40
		7:
			offset += 41
		_:
			return surfaces
	while offset < bytes.size():
		var parsed := _read_mesh(bytes, offset)
		if parsed.is_empty():
			break
		surfaces.append(parsed)
		offset = int(parsed.get("next_offset", bytes.size()))
		if version == 6:
			break
	return surfaces


static func _property_bytes(value: Variant) -> PackedByteArray:
	if value is PackedByteArray:
		return value
	if value is Dictionary:
		var encoded := str((value as Dictionary).get("__bobux_binary_base64", "")).strip_edges()
		return Marshalls.base64_to_raw(encoded) if not encoded.is_empty() else PackedByteArray()
	var text := str(value).strip_edges()
	if text.is_empty() or text.begins_with("__bobux_blob__"):
		return PackedByteArray()
	return Marshalls.base64_to_raw(text)


static func _read_mesh(bytes: PackedByteArray, offset: int) -> Dictionary:
	if offset < 0 or offset + MESH_HEADER_SIZE + 12 > bytes.size():
		return {}
	if not _has_mesh_header(bytes, offset):
		return {}
	offset += MESH_HEADER_SIZE
	var component_count := int(bytes.decode_u32(offset))
	offset += 4
	var vertex_width := int(bytes.decode_u32(offset))
	offset += 4
	if vertex_width != 4 or component_count < 9 or component_count % 3 != 0:
		return {}
	var vertex_count := component_count / 3
	if vertex_count > MAX_VERTICES or offset + component_count * 4 + 4 > bytes.size():
		return {}
	var vertices := PackedVector3Array()
	vertices.resize(vertex_count)
	for index in range(vertex_count):
		var x := bytes.decode_float(offset)
		var y := bytes.decode_float(offset + 4)
		var z := bytes.decode_float(offset + 8)
		offset += 12
		if not is_finite(x) or not is_finite(y) or not is_finite(z):
			return {}
		vertices[index] = Vector3(x, y, -z)
	var index_count := int(bytes.decode_u32(offset))
	offset += 4
	if index_count < 3 or index_count % 3 != 0 or index_count > MAX_INDICES or offset + index_count * 4 > bytes.size():
		return {}
	var indices := PackedInt32Array()
	indices.resize(index_count)
	for triangle_offset in range(0, index_count, 3):
		var a := int(bytes.decode_u32(offset))
		var b := int(bytes.decode_u32(offset + 4))
		var c := int(bytes.decode_u32(offset + 8))
		offset += 12
		if a < 0 or b < 0 or c < 0 or a >= vertex_count or b >= vertex_count or c >= vertex_count:
			return {}
		# Mirroring Roblox Z also turns counterclockwise Roblox triangles
		# into clockwise Godot front faces.
		indices[triangle_offset] = a
		indices[triangle_offset + 1] = b
		indices[triangle_offset + 2] = c
	return {"vertices": vertices, "indices": indices, "next_offset": offset}


static func _has_mesh_header(bytes: PackedByteArray, offset: int) -> bool:
	if bytes.decode_u32(offset) != 16 or bytes.decode_u32(offset + 20) != 16:
		return false
	for byte_offset in range(offset + 4, offset + 20):
		if bytes[byte_offset] != 0:
			return false
	for byte_offset in range(offset + 24, offset + 36):
		if bytes[byte_offset] != 0:
			return false
	return is_equal_approx(bytes.decode_float(offset + 36), 1.0)


static func _build_mesh(surfaces: Array[Dictionary]) -> ArrayMesh:
	# A collision hull contains hard edges and can have overlapping coplanar
	# triangles. Use each face's actual normal so projection and lighting
	# agree along seams, including across separate convex pieces.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var first_vertices: PackedVector3Array = surfaces[0].vertices
	var bounds := AABB(first_vertices[0], Vector3.ZERO)
	for surface in surfaces:
		for point in surface.vertices:
			bounds = bounds.expand(point)
	var center := bounds.get_center()
	var maximum := bounds.end
	for surface in surfaces:
		var piece_vertices: PackedVector3Array = surface.vertices
		var piece_indices: PackedInt32Array = surface.indices
		for offset in range(0, piece_indices.size(), 3):
			var a := piece_vertices[piece_indices[offset]]
			var b := piece_vertices[piece_indices[offset + 1]]
			var c := piece_vertices[piece_indices[offset + 2]]
			var boundary_normal := Vector3.ZERO
			for axis in 3:
				if bounds.size[axis] <= BOUNDARY_PLANE_EPSILON * 2.0:
					continue
				var plane := bounds.position[axis] if a[axis] < center[axis] else maximum[axis]
				if absf(a[axis] - plane) <= BOUNDARY_PLANE_EPSILON and absf(b[axis] - plane) <= BOUNDARY_PLANE_EPSILON and absf(c[axis] - plane) <= BOUNDARY_PLANE_EPSILON:
					# Convex decomposition can emit both sides of the same
					# outer plane. Orient and snap them consistently.
					boundary_normal[axis] = -1.0 if plane == bounds.position[axis] else 1.0
					a[axis] = plane
					b[axis] = plane
					c[axis] = plane
					break
			var normal := (c - a).cross(b - a)
			if normal.length_squared() <= 0.000000000001:
				continue
			if boundary_normal != Vector3.ZERO:
				if normal.dot(boundary_normal) < 0.0:
					var swap := b
					b = c
					c = swap
				normal = boundary_normal
			else:
				normal = normal.normalized()
			var start := vertices.size()
			vertices.append(a)
			vertices.append(b)
			vertices.append(c)
			normals.append(normal)
			normals.append(normal)
			normals.append(normal)
			indices.append(start)
			indices.append(start + 1)
			indices.append(start + 2)
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.resource_name = "Embedded Roblox CSG hull"
	return mesh
