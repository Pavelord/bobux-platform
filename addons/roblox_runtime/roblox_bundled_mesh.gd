extends RefCounted

# A canonical bundle already contains the effective authored surface materials.
# Generated Part materials must not mask them when replacing fallback geometry.
static func apply(target: MeshInstance3D, mesh: Mesh, duplicate_mesh: bool = false) -> void:
	var fallback := target.get_active_material(0) if target.mesh != null else null
	target.material_override = null
	for index in range(target.get_surface_override_material_count()):
		target.set_surface_override_material(index, null)
	target.mesh = mesh.duplicate(true) as Mesh if duplicate_mesh else mesh
	for index in range(target.mesh.get_surface_count()):
		if target.mesh.surface_get_material(index) == null and fallback != null:
			target.set_surface_override_material(index, fallback.duplicate(true))
	if target.has_meta("bobux_asset_error"):
		target.remove_meta("bobux_asset_error")

static func mark_error(target: MeshInstance3D, code: String, asset: String) -> void:
	target.set_meta("bobux_asset_error", {"code": code, "asset": asset})
	push_warning("[Bobux Asset] %s: %s (%s)" % [code, asset, target.name])
