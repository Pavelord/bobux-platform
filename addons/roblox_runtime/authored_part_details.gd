extends RefCounted

const KEY := "bobux_part_details"
const BRANCH := "AuthoredDetails"
const Geometry := preload("res://addons/roblox_runtime/bobux_geometry_codec.gd")
const Audio := preload("res://addons/roblox_runtime/audio_file_loader.gd")

static func attach(part: MeshInstance3D, selection_layer := 0, collision_layer := 1, asset_folder := "") -> void:
	var details: Variant = part.get_meta(KEY, {})
	if not details is Dictionary or details.is_empty():
		return
	var old := part.get_node_or_null(BRANCH)
	if old != null:
		part.remove_child(old)
		old.queue_free()
	var root := Node3D.new()
	root.name = BRANCH
	root.set_meta("bobux_runtime_generated", true)
	part.add_child(root)
	part.set_meta("bobux_map_role", str(details.get("role", "")))
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if details.get("shadows", true) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visible = bool(details.get("visible", true))
	var can_collide := bool(part.get_meta("can_collide", true))
	for record: Variant in details.get("colliders", []):
		if not record is Dictionary:
			continue
		var shape := _shape(record)
		if shape == null:
			continue
		var shot_target := int(record.get("target", 0))
		if not can_collide and selection_layer == 0 and shot_target == 0:
			continue
		var body: StaticBody3D
		if selection_layer == 0 and (bool(details.get("animated", false)) or shot_target > 0):
			var moving := AnimatableBody3D.new()
			moving.sync_to_physics = false
			body = moving
		else:
			body = StaticBody3D.new()
		body.collision_layer = selection_layer
		body.collision_mask = 0
		if can_collide and int(record.get("layer", 1)) == 1:
			body.collision_layer |= collision_layer
			body.collision_mask = 1
		if shot_target > 0:
			body.set_meta("winterfest_target", shot_target)
			body.collision_layer |= 1 << 24
		body.set_meta("surface_type", str(record.get("surface", "")))
		root.add_child(body)
		Geometry.apply_world(body, record.get("pose", []), true)
		var helper := CollisionShape3D.new()
		helper.shape = shape
		body.add_child(helper)
	if selection_layer != 0 and root.get_child_count() == 0 and part.mesh != null:
		var bounds := part.mesh.get_aabb()
		if bounds.size.length_squared() > 0.001:
			var selection := StaticBody3D.new()
			selection.collision_layer = selection_layer
			selection.collision_mask = 0
			root.add_child(selection)
			var helper := CollisionShape3D.new()
			helper.shape = BoxShape3D.new()
			helper.shape.size = bounds.size.abs().max(Vector3.ONE * 0.08)
			helper.position = bounds.get_center()
			selection.add_child(helper)
	if DisplayServer.get_name() == "headless":
		return
	for record: Variant in details.get("decoration", []):
		if not record is Dictionary:
			continue
		var node := _decoration(record, asset_folder, selection_layer != 0)
		if node != null:
			root.add_child(node)
			Geometry.apply_world(node, record.get("pose", []), true)
			if node is AudioStreamPlayer3D and node.autoplay and node.stream == null:
				_play_cached_ambient_sound(node.get_instance_id(), asset_folder.path_join(str(record.file)))

static func _shape(record: Dictionary) -> Shape3D:
	match str(record.get("shape", "")):
		"box":
			var size := _vector(record.get("size"), Vector3.ZERO)
			if size.x <= 0 or size.y <= 0 or size.z <= 0:
				return null
			var box := BoxShape3D.new()
			box.size = size
			return box
		"cylinder":
			var cylinder := CylinderShape3D.new()
			cylinder.radius = clampf(float(record.get("radius", 0.5)), 0.01, 2048)
			cylinder.height = clampf(float(record.get("height", 1.0)), 0.01, 4096)
			return cylinder
		"hull", "triangles":
			var points := PackedVector3Array()
			for point: Variant in record.get("points", []):
				var value := _vector(point, Vector3.INF)
				if not value.is_finite():
					return null
				points.append(value)
			if record.shape == "hull" and points.size() >= 4:
				var hull := ConvexPolygonShape3D.new()
				hull.points = points
				return hull
			if record.shape == "triangles" and points.size() >= 3 and points.size() % 3 == 0:
				var surface := ConcavePolygonShape3D.new()
				surface.set_faces(points)
				surface.backface_collision = true
				return surface
	return null

static func _decoration(record: Dictionary, folder: String, editing: bool) -> Node3D:
	match str(record.get("class", "")):
		"ParticleEmitter":
			var particles := GPUParticles3D.new()
			particles.amount = clampi(int(record.get("count", 12)), 1, 64)
			particles.lifetime = clampf(float(record.get("life", 1)), 0.1, 8)
			particles.preprocess = minf(2, particles.lifetime)
			particles.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 22, 12))
			particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var motion := ParticleProcessMaterial.new()
			var extents := _vector(record.get("extents"), Vector3.ZERO)
			if extents.length_squared() > 0:
				motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
				motion.emission_box_extents = extents.abs().min(Vector3.ONE * 4)
			motion.direction = _vector(record.get("direction"), Vector3.UP)
			motion.gravity = _vector(record.get("gravity"), Vector3.ZERO)
			motion.spread = clampf(float(record.get("spread", 12)), 0, 180)
			motion.initial_velocity_min = clampf(float(record.get("velocity_min", 0.5)), 0, 8)
			motion.initial_velocity_max = clampf(float(record.get("velocity_max", 1.3)), motion.initial_velocity_min, 8)
			motion.scale_min = clampf(float(record.get("scale_min", 0.4)), 0.01, 4)
			motion.scale_max = clampf(float(record.get("scale_max", 1.1)), motion.scale_min, 4)
			var sphere := SphereMesh.new()
			sphere.radial_segments = 8
			sphere.rings = 4
			sphere.radius = clampf(float(record.get("radius", 0.1)), 0.01, 2)
			sphere.height = clampf(float(record.get("height", 0.2)), 0.02, 4)
			var paint := StandardMaterial3D.new()
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			paint.albedo_color = Color.from_string(str(record.get("color", "")), Color.WHITE)
			if paint.albedo_color.a < 1.0:
				paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			paint.emission_enabled = bool(record.get("glow", false))
			paint.emission = Color.from_string(str(record.get("emission", "")), Color.BLACK)
			sphere.material = paint
			particles.process_material = motion
			particles.draw_pass_1 = sphere
			return particles
		"Light":
			var light := OmniLight3D.new()
			light.light_color = Color.from_string(str(record.get("color", "")), Color.WHITE)
			light.light_energy = clampf(float(record.get("energy", 1.0)), 0, 12)
			light.omni_range = clampf(float(record.get("range", 8.0)), 0.1, 96)
			light.omni_attenuation = float(record.get("attenuation", 1.23))
			light.shadow_enabled = bool(record.get("shadow", false))
			light.distance_fade_enabled = true
			light.distance_fade_begin = 56
			light.distance_fade_length = 24
			return light
		"WorldText":
			var label := Label3D.new()
			label.text = str(record.get("text", ""))
			label.modulate = Color.from_string(str(record.get("color", "")), Color.WHITE)
			label.outline_modulate = Color.from_string(str(record.get("outline_color", "")), Color.BLACK)
			label.font_size = clampi(int(record.get("font", 40)), 6, 128)
			label.outline_size = clampi(int(record.get("outline", 0)), 0, 36)
			label.pixel_size = clampf(float(record.get("pixel_size", 0.01)), 0.0001, 1.0)
			label.billboard = clampi(int(record.get("billboard", 0)), 0, 2)
			label.no_depth_test = bool(record.get("no_depth_test", false))
			label.double_sided = bool(record.get("double_sided", false))
			label.shaded = bool(record.get("shaded", false))
			return label
		"AmbientSound":
			var file := str(record.get("file", ""))
			if file != file.get_file() or folder.is_empty():
				return null
			var player := AudioStreamPlayer3D.new()
			player.name = "AmbientSound"
			player.stream = Audio.load_stream(folder.path_join(file))
			if player.stream is AudioStreamOggVorbis:
				player.stream.loop = true
			player.volume_db = clampf(float(record.get("volume_db", -12)), -75, 3)
			player.unit_size = clampf(float(record.get("unit_size", 6)), 0.1, 96)
			player.max_distance = clampf(float(record.get("max_distance", 28)), 0.1, 120)
			player.autoplay = not editing
			return player
	return null

static func _play_cached_ambient_sound(id: int, path: String) -> void:
	while not FileAccess.file_exists(path):
		var player := instance_from_id(id) as AudioStreamPlayer3D
		if not is_instance_valid(player) or not player.is_inside_tree():
			return
		var media := player.get_tree().root.get_node_or_null("MapMediaStream")
		if media == null or not media.can_stream(path):
			return
		await player.get_tree().create_timer(0.18).timeout
	var player := instance_from_id(id) as AudioStreamPlayer3D
	if not is_instance_valid(player) or not player.is_inside_tree(): return
	player.stream = Audio.load_stream(path)
	if player.stream is AudioStreamOggVorbis: player.stream.loop = true
	if player.stream != null: player.play()

static func _vector(raw: Variant, default: Vector3) -> Vector3:
	if not raw is Array or raw.size() != 3:
		return default
	for value: Variant in raw:
		if not (value is int or value is float) or not is_finite(float(value)):
			return default
	return Vector3(raw[0], raw[1], raw[2])
