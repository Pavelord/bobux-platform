extends RefCounted
## Editor-only construction guide. The plane and material survive snap edits.
const EXTENT := 256.0
const HEIGHT := 0.02

static func create(step: float) -> MeshInstance3D:
	var guide := MeshInstance3D.new()
	guide.name = "StudioGrid"
	guide.set_meta("bobux_editor_only", true)
	guide.add_to_group("bobux_editor_only")
	guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (EXTENT * 2.0)
	plane.center_offset = Vector3.UP * HEIGHT
	guide.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = preload("res://addons/roblox_studio/studio_grid_guide.gdshader")
	material.render_priority = 2 # after the native checker face, still depth-tested
	guide.material_override = material
	set_step(guide, step)
	return guide

static func set_step(guide: MeshInstance3D, step: float) -> void:
	var spacing := maxf(step, 0.001)
	guide.set_meta("step", spacing)
	(guide.material_override as ShaderMaterial).set_shader_parameter(&"spacing", spacing)
