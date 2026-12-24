extends RefCounted

static func mount(parent: Node3D, at: Vector3, amount: int, spread: Vector3, rising: bool) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.fixed_fps = 60
	particles.lifetime = 1.35 if rising else 13.0
	particles.preprocess = 1.15 if rising else 11.0
	particles.visibility_aabb = AABB(-spread - Vector3(6, 42, 6), spread * 2 + Vector3(12, 50, 12))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = spread
	motion.direction = Vector3.UP if rising else Vector3(0.35, -1, 0.16)
	motion.spread = 32 if rising else 16
	motion.initial_velocity_min = 0.4 if rising else 1.8
	motion.initial_velocity_max = 1.65 if rising else 3.1
	motion.gravity = Vector3(0.04, 0, 0.11)
	motion.scale_min = 0.42
	motion.scale_max = 1.35
	motion.angular_velocity_min = -80
	motion.angular_velocity_max = 80
	particles.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.27 if rising else 0.22)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.89, 0.96, 1.0, 0.82)
	material.albedo_texture = preload("res://assets/events/winterfest/snowflake.png")
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = material
	particles.draw_pass_1 = quad
	particles.position = at
	parent.add_child(particles)
	return particles
