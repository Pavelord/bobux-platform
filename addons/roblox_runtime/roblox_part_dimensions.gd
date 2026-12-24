extends RefCounted
## Shape dimensions can be baked into the Mesh or expressed by node scale.
## BasePart.Size keeps visual precision down to 0.001 studs. Roblox simulates
## dimensions smaller than 0.05 studs as 0.05, without changing visible Size.
const MIN_VISUAL_STUDS := 0.001
const MIN_PHYSICAL_STUDS := 0.05


static func imported_size(studs: Vector3, stud_scale: float) -> Vector3:
	return studs.abs().max(Vector3.ONE * MIN_VISUAL_STUDS) * stud_scale


# Static shapes are shared by all parts of one shape. Scale just this part's
# collision helper, not the shared resource, mesh, or authored properties.
static func fit_imported_collider(body: StaticBody3D, part: MeshInstance3D, stud_scale: float) -> void:
	var size := part.scale.abs()
	if part.get_meta("roblox_mesh_applied", false):
		size *= unit_size(part)
	var floor_units := MIN_PHYSICAL_STUDS * stud_scale
	if size[size.min_axis_index()] >= floor_units:
		if body.scale != Vector3.ONE:
			body.scale = Vector3.ONE
		return
	if size.is_finite() and size[size.min_axis_index()] > 0.0:
		body.scale = size.max(Vector3.ONE * floor_units) / size


static func unit_size(part: MeshInstance3D) -> Vector3:
	return part.mesh.get_aabb().size.abs() if part.mesh!=null else Vector3.ONE
static func frame(part: MeshInstance3D) -> Transform3D:
	return part.global_transform if part.is_inside_tree() else part.transform
static func read(part: MeshInstance3D, stud_scale: float) -> Vector3:
	var basis:=frame(part).basis
	if part.has_meta("bobux_size_basis") and part.get_meta("bobux_size_basis")==basis and part.get_meta("bobux_size_units",Vector3.ZERO)==unit_size(part) and part.get_meta("bobux_size_scale",0.0)==stud_scale:
		return part.get_meta("bobux_size_value")
	var world_size := unit_size(part) * basis.get_scale().abs()
	var size := world_size / stud_scale
	if minf(world_size.x, minf(world_size.y, world_size.z)) > 0.02001: return size
	var properties: Dictionary = part.get_meta("roblox_properties", {})
	var authored: Variant = properties.get("Size", properties.get("size"))
	var imported: Variant = properties.get("BobuxSize")
	if not authored is Array or authored.size() != 3 or not imported is Array or imported.size() != 3: return size
	# Old saved places may still carry the former 0.02-unit visual clamp.
	# Preserve their source dimensions in Luau for backwards compatibility.
	for axis in 3:
		var original := float(authored[axis])
		if original > 0.0 and original * stud_scale < 0.02 and is_equal_approx(float(imported[axis]), 0.02) and is_equal_approx(world_size[axis], 0.02):
			size[axis] = original
	return size
static func remember(part: MeshInstance3D, value: Vector3, stud_scale: float) -> void:
	part.set_meta("bobux_size_value",value)
	part.set_meta("bobux_size_basis",frame(part).basis)
	part.set_meta("bobux_size_units",unit_size(part))
	part.set_meta("bobux_size_scale",stud_scale)
static func write(part: MeshInstance3D, value: Vector3, stud_scale: float) -> bool:
	var units:=unit_size(part)
	if not value.is_finite() or value.x<=0 or value.y<=0 or value.z<=0 or units.x<=0 or units.y<=0 or units.z<=0: return false
	var transform_:=frame(part)
	transform_.basis=transform_.basis.orthonormalized().scaled_local(value*stud_scale/units)
	if part.is_inside_tree(): part.global_transform=transform_
	else: part.transform=transform_
	remember(part,value,stud_scale)
	return true
