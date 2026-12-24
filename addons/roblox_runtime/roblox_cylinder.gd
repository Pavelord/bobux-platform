extends RefCounted
## Geometry for Enum.PartType.Cylinder, whose length follows the local X axis.

const AXIS := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
const SEGMENTS := 32
const MAX_CACHED_SHAPES := 512
static var _mesh: ArrayMesh
static var _shapes: Dictionary[Vector3, ConvexPolygonShape3D] = {}


static func is_shape(value: Variant) -> bool:
	return str(value) in ["Cylinder", "2", "2.0", "Enum.PartType.Cylinder"]


static func is_mesh(mesh: Mesh) -> bool:
	return mesh != null and bool(mesh.get_meta("bobux_roblox_cylinder", false))


static func shared_mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = create_mesh()
	return _mesh


static func create_mesh() -> ArrayMesh:
	var source := CylinderMesh.new()
	source.top_radius = 0.5
	source.bottom_radius = 0.5
	source.height = 1.0
	source.radial_segments = SEGMENTS
	source.rings = 0
	var surface := SurfaceTool.new()
	surface.append_from(source, 0, Transform3D(AXIS, Vector3.ZERO))
	var mesh := surface.commit()
	mesh.set_meta("bobux_roblox_cylinder", true)
	return mesh


static func apply_mesh(part: MeshInstance3D) -> void:
	if is_mesh(part.mesh):
		return
	var material := part.get_active_material(0) if part.mesh != null else null
	part.mesh = shared_mesh()
	if material != null:
		part.set_surface_override_material(0, material)


static func restore_saved(part: MeshInstance3D, block: Dictionary) -> void:
	if not part.mesh is CylinderMesh or block.get("roblox_class", "") != "Part":
		return
	var special: Variant = block.get("roblox_special_mesh")
	if (special is Dictionary and not special.is_empty()) or not str(block.get("bobux_mesh_resource_asset", "")).is_empty():
		return
	var properties: Dictionary = block.get("roblox_properties", {})
	if is_shape(properties.get("Shape", properties.get("shape"))):
		apply_mesh(part)


static func collision(size: Vector3 = Vector3.ONE) -> ConvexPolygonShape3D:
	var cached: ConvexPolygonShape3D = _shapes.get(size)
	if cached != null:
		return cached
	var points := PackedVector3Array()
	points.resize(SEGMENTS * 2)
	for index in SEGMENTS:
		var angle := TAU * index / SEGMENTS
		var y := cos(angle) * size.y * 0.5
		var z := sin(angle) * size.z * 0.5
		points[2 * index] = Vector3(size.x * 0.5, y, z)
		points[2 * index + 1] = Vector3(-size.x * 0.5, y, z)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	if _shapes.size() < MAX_CACHED_SHAPES:
		_shapes[size] = shape
	return shape
