extends Node3D
## Separate cheek streams, small surface beads and a bounded world droplet pool.
## Secondary visual effect only: it never changes player physics or network state.
const WATER_SHADER = preload("res://scripts/avatar/skins/rem_water.gdshader")
const MAX_POOL_SIZE := 12
const CHANNEL_RADIUS_FACTOR := 0.90

@export var enabled := true
@export_range(0.0, 1.0) var intensity := 0.55
@export_range(0.2, 5.0) var drops_per_second := 0.9
@export_range(0.1, 3.0) var flow_speed := 0.75
@export_range(0.0003, 0.01) var drop_radius := 0.002
@export_range(0.0, 1.0) var transparency := 0.68
@export_range(0.02, 1.0) var roughness := 0.08
@export_range(1, 32) var max_drops := 12
@export var gravity := 36.0
@export var lifetime := 1.1

var _attachment: BoneAttachment3D
var _channels: Array[Dictionary] = []
var _pool: MultiMeshInstance3D
var _positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _ages := PackedFloat32Array()
var _alive := PackedByteArray()
var _cursor := 0
var _motion_time := 0.0
var _world_height := 5.2
var _body: Node3D
var _rng := RandomNumberGenerator.new()
var _lod := 0
var _emitted := 0
var _chin_position := Vector3.ZERO
var _reservoir: MeshInstance3D
var _forming_drop: MeshInstance3D
var _liquid_material: StandardMaterial3D
var _reservoir_fill := 0.0
var _reservoir_ready := false
var _last_emission_origin := Vector3.ZERO
var _has_chin_anchor := false

func configure(skeleton: Skeleton3D, head_name: String, paths: Array, body: Node3D, seed_value: int = 1, chin_anchor: Variant = null) -> bool:
	if skeleton == null or skeleton.find_bone(head_name) < 0 or paths.is_empty(): return false
	_body = body
	_rng.seed = seed_value
	_attachment = BoneAttachment3D.new()
	_attachment.name = "RemFaceLiquid"
	_attachment.bone_name = head_name
	skeleton.add_child(_attachment)
	_liquid_material = _drop_material()
	for index in mini(paths.size(), 2):
		var points := PackedVector3Array()
		for value in paths[index]:
			if value is Vector3: points.append(value)
			elif value is Array and value.size() == 3: points.append(Vector3(float(value[0]), float(value[1]), float(value[2])))
		if points.size() < 3: continue
		var material := ShaderMaterial.new()
		material.shader = WATER_SHADER
		material.set_shader_parameter("channel_radius", drop_radius * CHANNEL_RADIUS_FACTOR)
		var trail := MeshInstance3D.new()
		trail.name = "TearChannel%d" % index
		trail.mesh = _tube(_smooth_path(points), drop_radius * CHANNEL_RADIUS_FACTOR)
		trail.material_override = material
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_attachment.add_child(trail)
		var bead := MeshInstance3D.new()
		bead.name = "RemCheekDrop%d" % index
		bead.mesh = _pendant_mesh()
		bead.material_override = _liquid_material
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bead.position = points[-1]
		bead.visible = false
		_attachment.add_child(bead)
		_channels.append({"points":points,"material":material,"trail":trail,"phase":float(index)*0.43,"wet":0.0,"bead":bead,"fill":0.0,"rate_weight":0.92 if index==0 else 1.08})
	if _channels.is_empty(): return false
	# An average of cheek endpoints can float inside/outside the face. Only an
	# authored surface marker may place a center drop. Older rigs keep side drops.
	_has_chin_anchor = chin_anchor is Vector3 and chin_anchor.is_finite()
	if _has_chin_anchor: _chin_position = chin_anchor
	_create_reservoir()
	_create_pool()
	return true

func _drop_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.73, 0.90, 0.98, 1.0 - transparency)
	material.roughness = roughness
	material.metallic_specular = 0.88
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _create_reservoir() -> void:
	# A small wet lens at the authored chin surface; no artificial connecting pipe.
	_reservoir = MeshInstance3D.new()
	_reservoir.name = "RemChinReservoir"
	var lens := SphereMesh.new()
	lens.radius = 1.0
	lens.height = 2.0
	lens.radial_segments = 12
	lens.rings = 6
	_reservoir.mesh = lens
	_reservoir.material_override = _liquid_material
	_reservoir.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_attachment.add_child(_reservoir)
	_reservoir.position = _chin_position
	_forming_drop = MeshInstance3D.new()
	_forming_drop.name = "RemAccumulatingChinDrop"
	_forming_drop.mesh = _pendant_mesh()
	_forming_drop.material_override = _liquid_material
	_forming_drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_attachment.add_child(_forming_drop)
	_update_reservoir(false)

func _create_pool() -> void:
	_pool = MultiMeshInstance3D.new()
	_pool.name = "RemWorldDropletPool"
	_pool.top_level = true
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.material = _liquid_material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = clampi(max_drops, 1, MAX_POOL_SIZE)
	_pool.multimesh = instances
	add_child(_pool)
	_pool.global_transform = Transform3D.IDENTITY
	_positions.resize(instances.instance_count)
	_velocities.resize(instances.instance_count)
	_ages.resize(instances.instance_count)
	_alive.resize(instances.instance_count)
	for index in instances.instance_count: _hide_drop(index)

func set_quality(level: int) -> void:
	_lod = clampi(level, 0, 3)
	# Applying a cheaper LOD immediately enforces its budget, including live drops.
	for index in range(_drop_limit(), _alive.size()):
		_alive[index] = 0
		_hide_drop(index)

func _drop_limit() -> int:
	return mini(_alive.size(), 5 if _lod >= 2 else 8 if _lod == 1 else MAX_POOL_SIZE)

func reset_effect() -> void:
	for index in _alive.size():
		_alive[index] = 0
		_ages[index] = 0.0
		_hide_drop(index)
	for channel in _channels:
		channel.wet = 0.0
		channel.fill = 0.0
		channel.bead.visible = false
	_reservoir_fill = 0.0
	_reservoir_ready = false
	_cursor = 0
	if is_instance_valid(_reservoir): _update_reservoir(false)

func advance_effect(delta: float, world_height: float, inherited_velocity: Vector3) -> void:
	if not is_instance_valid(_attachment) or not is_instance_valid(_pool): return
	delta = clampf(delta, 0.0, 0.1)
	_world_height = maxf(world_height, 0.01)
	_motion_time += delta
	var visible_effect := enabled and intensity > 0.001 and _lod < 3
	_attachment.visible = visible_effect
	_pool.visible = _lod < 3
	var liquid_clarity := lerpf(0.38, 1.0, sqrt(clampf(intensity, 0.0, 1.0)))
	var clarity := liquid_clarity if visible_effect else 0.0
	_liquid_material.albedo_color = Color(0.73, 0.90, 0.98, (1.0-transparency) * liquid_clarity)
	_liquid_material.roughness = roughness
	var channels_ready := visible_effect
	var total_rate := drops_per_second * intensity * float(_channels.size()) * (0.60 if _lod == 2 else 1.0)
	var side_rate := total_rate * (0.5 if _has_chin_anchor else 1.0) / float(_channels.size())
	for channel in _channels:
		var material: ShaderMaterial = channel.material
		var old_phase: float = channel.phase
		channel.phase = fposmod(old_phase + delta * flow_speed, 1.0)
		channel.wet = minf(float(channel.wet) + delta * flow_speed, 1.0) if visible_effect else 0.0
		material.set_shader_parameter("flow_phase", _motion_time * flow_speed + old_phase)
		material.set_shader_parameter("flow_front", float(channel.wet) * 1.04)
		material.set_shader_parameter("enabled_amount", clarity)
		material.set_shader_parameter("water_roughness", roughness)
		material.set_shader_parameter("water_color", Color(0.73, 0.90, 0.98, 1.0-transparency))
		channels_ready = channels_ready and float(channel.wet) >= 1.0
		var ready := visible_effect and float(channel.wet) >= 1.0
		channel.fill = float(channel.fill) + delta * side_rate * float(channel.rate_weight) if ready else 0.0
		if float(channel.fill) >= 1.0:
			_emit_drop(_attachment.to_global(channel.points[-1]) + Vector3.DOWN * drop_radius * _world_height * 1.85, inherited_velocity)
			channel.fill = fposmod(float(channel.fill), 1.0)
		var bead: MeshInstance3D = channel.bead
		bead.visible = ready and float(channel.fill) > 0.015
		bead.quaternion = Quaternion(Vector3.DOWN, (_attachment.global_basis.inverse() * Vector3.DOWN).normalized())
		bead.scale = Vector3.ONE * drop_radius * maxf(0.02, pow(clampf(float(channel.fill),0.0,1.0),1.0/3.0))
	_reservoir_ready = channels_ready and _has_chin_anchor
	if _reservoir_ready:
		_reservoir_fill += delta * total_rate * 0.5
		if _reservoir_fill >= 1.0:
			# Read the current animated/scaled head frame exactly once at release.
			# The emitted droplet then lives only in the identity world-space pool.
			var drop_tip := _attachment.to_global(_chin_position) + Vector3.DOWN * drop_radius * _world_height * 1.85
			_emit_drop(drop_tip, inherited_velocity)
			_reservoir_fill = fposmod(_reservoir_fill, 1.0)
	elif not visible_effect:
		_reservoir_fill = 0.0
	_update_reservoir(visible_effect)
	_advance_drops(delta)

func _update_reservoir(visible_effect: bool) -> void:
	var fill := clampf(_reservoir_fill, 0.0, 1.0)
	var growth := pow(fill, 1.0/3.0)
	_reservoir.visible = visible_effect and _reservoir_ready
	_forming_drop.visible = _reservoir.visible and fill > 0.015
	_reservoir.scale = Vector3(drop_radius * lerpf(0.65, 1.25, growth), drop_radius * 0.38, drop_radius * 0.65)
	_forming_drop.position = _chin_position
	# The anchor follows the head; the hanging liquid still points with gravity.
	var local_down := (_attachment.global_basis.inverse() * Vector3.DOWN).normalized() if _attachment.is_inside_tree() else Vector3.DOWN
	_forming_drop.quaternion = Quaternion(Vector3.DOWN, local_down)
	_forming_drop.scale = Vector3.ONE * drop_radius * maxf(0.02, growth)

func _emit_drop(origin: Vector3, inherited_velocity: Vector3) -> void:
	var limit := _drop_limit()
	if limit < 1: return
	var index := _cursor % limit
	_cursor += 1
	_alive[index] = 1
	_positions[index] = origin
	_last_emission_origin = origin
	_velocities[index] = inherited_velocity * 0.8 + Vector3(_rng.randf_range(-0.012,0.012),-0.02,_rng.randf_range(-0.012,0.012)) * _world_height
	_ages[index] = 0.0
	_emitted += 1

func _advance_drops(delta: float) -> void:
	for index in _alive.size():
		if not _alive[index]: continue
		var previous := _positions[index]
		_velocities[index] += Vector3.DOWN * gravity * (_world_height/5.2) * delta
		_positions[index] += _velocities[index] * delta
		_ages[index] += delta
		var collided := false
		if _lod < 2 and is_inside_tree() and _ages[index] > 0.04:
			var query := PhysicsRayQueryParameters3D.create(previous,_positions[index],1|4|32)
			if _body is CollisionObject3D: query.exclude = [(_body as CollisionObject3D).get_rid()]
			collided = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
		if _ages[index] >= lifetime or collided:
			_alive[index] = 0
			_hide_drop(index)
			continue
		var fade := 1.0 - smoothstep(lifetime * 0.72, lifetime, _ages[index])
		var radius := drop_radius * _world_height
		_pool.multimesh.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3(radius,radius*1.5,radius)),_positions[index]))
		_pool.multimesh.set_instance_color(index,Color(1,1,1,fade))

func _hide_drop(index: int) -> void:
	_pool.multimesh.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO))
	_pool.multimesh.set_instance_color(index,Color(1,1,1,0))

func diagnostics() -> Dictionary:
	var count := 0
	for active in _alive: count += int(active)
	return {"active":count,"capacity":_alive.size(),"emitted":_emitted,"channels":_channels.size(),"positions":_positions.duplicate(),"velocities":_velocities.duplicate(),"chin_local":_chin_position,"reservoir_fill":_reservoir_fill,"reservoir_ready":_reservoir_ready,"last_emission_origin":_last_emission_origin}

func _exit_tree() -> void:
	if is_instance_valid(_attachment) and not _attachment.is_queued_for_deletion(): _attachment.queue_free()

# Round the bends without moving the corner of the eye or chin endpoint.
# Construct once when mounting the rig, never in the frame loop.
static func _smooth_path(points: PackedVector3Array) -> PackedVector3Array:
	for iteration in 2:
		var curve := PackedVector3Array([points[0]])
		for i in range(points.size()-1):
			curve.append(points[i].lerp(points[i+1],0.25))
			curve.append(points[i].lerp(points[i+1],0.75))
		curve.append(points[-1])
		points = curve
	return points

static func _tube(points: PackedVector3Array, radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	const SIDES := 7
	for index in points.size():
		var tangent := (points[mini(index+1,points.size()-1)]-points[maxi(index-1,0)]).normalized()
		var axis := tangent.cross(Vector3.FORWARD).normalized()
		if axis.length_squared() < 0.1: axis = tangent.cross(Vector3.RIGHT).normalized()
		var other := tangent.cross(axis).normalized()
		var taper := lerpf(0.85,0.55,float(index)/float(points.size()-1))
		for side in SIDES:
			var angle := TAU * side / SIDES
			# A shallow elliptical volume reads as clear liquid resting on skin.
			# It has real thickness while its wider edges catch the light.
			var normal := (axis*cos(angle)+other*sin(angle)/0.36).normalized()
			vertices.append(points[index]+(axis*cos(angle)+other*sin(angle)*0.36)*radius*taper)
			normals.append(normal)
			uv.append(Vector2(float(side)/SIDES,float(index)/float(points.size()-1)))
			if index < points.size()-1:
				var a := index*SIDES+side
				var b := index*SIDES+(side+1)%SIDES
				indices.append_array(PackedInt32Array([a,a+SIDES,b,b,a+SIDES,b+SIDES]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func _pendant_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	# Radius/y profile, with a thin neck and a round lower lobe rather than a ball.
	var profile := [Vector2(0.16,0.0),Vector2(0.22,-0.28),Vector2(0.46,-0.80),Vector2(0.60,-1.28),Vector2(0.42,-1.70),Vector2(0.02,-1.85)]
	const SIDES := 12
	for ring in profile.size():
		var previous: Vector2 = profile[maxi(0,ring-1)]
		var following: Vector2 = profile[mini(profile.size()-1,ring+1)]
		var slope := (following-previous).normalized()
		for side in SIDES:
			var angle := TAU * side / SIDES
			var radial := Vector3(cos(angle),0.0,sin(angle))
			vertices.append(radial * profile[ring].x + Vector3.UP * profile[ring].y)
			normals.append((radial * -slope.y + Vector3.UP * slope.x).normalized())
			if ring < profile.size()-1:
				var a := ring*SIDES+side
				var b := ring*SIDES+(side+1)%SIDES
				indices.append_array(PackedInt32Array([a,b,a+SIDES,b,b+SIDES,a+SIDES]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
