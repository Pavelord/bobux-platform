extends RefCounted
## Open JSON geometry records; instantiate only these known mesh resources.
const RobloxCylinder = preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const TYPES={
	"BoxMesh":["size","subdivide_width","subdivide_height","subdivide_depth"],
	"SphereMesh":["radius","height","radial_segments","rings","is_hemisphere"],
	"CylinderMesh":["top_radius","bottom_radius","height","radial_segments","rings","cap_top","cap_bottom"],
	"CapsuleMesh":["radius","height","radial_segments","rings"]
}
static func mesh_record(mesh: Mesh) -> Dictionary:
	if RobloxCylinder.is_mesh(mesh):
		return {"version": 1, "type": "RobloxCylinder", "properties": {}}
	if mesh==null or not TYPES.has(mesh.get_class()): return {}
	var result: Dictionary={"version":1,"type":mesh.get_class(),"properties":{}}
	for key in TYPES[mesh.get_class()]:
		var value: Variant=mesh.get(key)
		result.properties[key]=[value.x,value.y,value.z] if value is Vector3 else value
	return result
static func mesh_from_record(record: Variant) -> Mesh:
	if not record is Dictionary or record.get("version")!=1 or not record.get("properties") is Dictionary: return null
	if record.get("type") == "RobloxCylinder":
		return RobloxCylinder.shared_mesh() if record.properties.is_empty() else null
	if not TYPES.has(record.get("type", "")): return null
	var mesh: Mesh=ClassDB.instantiate(record.type)
	for key in record.properties:
		if not TYPES[record.type].has(key): return null
		var value: Variant=record.properties[key]
		var original: Variant=mesh.get(key)
		if original is Vector3:
			if not value is Array or value.size()!=3: return null
			for number in value:
				if typeof(number) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(number)): return null
			value=Vector3(value[0],value[1],value[2])
			if not value.is_finite() or value.x<=0 or value.y<=0 or value.z<=0: return null
			if value.abs().x>1e7 or value.abs().y>1e7 or value.abs().z>1e7: return null
		elif original is bool:
			if not value is bool: return null
		else:
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)): return null
			if original is int and (float(value)<0 or float(value)>512 or float(value)!=floorf(float(value))): return null
			if original is float and (float(value)<0 or float(value)>1e7): return null
			value=int(value) if original is int else float(value)
		mesh.set(key,value)
	return mesh
static func transform_record(frame: Transform3D) -> Array:
	return [frame.basis.x.x,frame.basis.x.y,frame.basis.x.z,frame.basis.y.x,frame.basis.y.y,frame.basis.y.z,frame.basis.z.x,frame.basis.z.y,frame.basis.z.z,frame.origin.x,frame.origin.y,frame.origin.z]
static func restore_primitive(node: MeshInstance3D, data: Dictionary, cache: Dictionary = {}) -> bool:
	if not data.has("bobux_primitive_mesh"):
		if preload("res://addons/roblox_runtime/bobux_r6_geometry.gd").restore_part(node, data):
			return true
		RobloxCylinder.restore_saved(node, data)
		return true
	var record: Variant = data.bobux_primitive_mesh
	if not record is Dictionary: return false
	if record.get("type") == "RobloxCylinder":
		if mesh_from_record(record) == null: return false
		RobloxCylinder.apply_mesh(node)
		return true
	var material := node.get_active_material(0) if node.mesh != null else null
	# Some mesh setters constrain other fields. Keep the saved property order
	# in the key so records that set those fields in a different order stay distinct.
	var key := "%d:%s" % [material.get_instance_id() if material != null else 0, JSON.stringify(record, "", false, true)]
	var mesh: Mesh = cache.get(key)
	if mesh == null:
		mesh = mesh_from_record(record)
		if mesh == null: return false
		mesh.surface_set_material(0, material)
		cache[key] = mesh
	node.mesh = mesh
	RobloxCylinder.restore_saved(node, data)
	return true
static func apply_world(node: Node3D, record: Variant, local: bool = false) -> bool:
	if not record is Array or record.size()!=12: return false
	for number in record:
		if typeof(number) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(number)): return false
	var basis:=Basis(Vector3(record[0],record[1],record[2]),Vector3(record[3],record[4],record[5]),Vector3(record[6],record[7],record[8]))
	if not basis.is_finite() or not is_finite(basis.determinant()) or absf(basis.determinant())<1e-20: return false
	var frame:=Transform3D(basis,Vector3(record[9],record[10],record[11]))
	if not frame.is_finite(): return false
	if local: node.transform=frame
	else: node.global_transform=frame
	return true
