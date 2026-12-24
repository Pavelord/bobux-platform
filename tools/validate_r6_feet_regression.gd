extends "res://tools/validate_r6_pose_surface.gd"
## Independent geometry check: actual leg triangles projected onto authored
## stepped surfaces (including a trimesh), not the controller's ground flag.
## Receiver check uses an offline peer and verifies the animation does not
## change authoritative replicated position/velocity/state.
var treads: Array[Vector3] = []

func tread(world: Node3D, center_z: float, top: float, unit: float, mesh_shape: bool) -> void:
	var support := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	if mesh_shape:
		var box := BoxMesh.new()
		box.size = Vector3(12.0, 1.0, 1.5) * unit
		collision.shape = box.create_trimesh_shape()
	else:
		var shape := BoxShape3D.new()
		shape.size = Vector3(12.0, 1.0, 1.5) * unit
		collision.shape = shape
	support.position = Vector3(0, top - 0.5, center_z) * unit
	support.add_child(collision)
	world.add_child(support)
	treads.append(Vector3((center_z - 0.75) * unit, (center_z + 0.75) * unit, top * unit))

func tread_gap(mesh: MeshInstance3D, faces: PackedVector3Array) -> float:
	var frame := mesh.global_transform
	var result := INF
	for i in range(0, faces.size(), 3):
		var a := frame * faces[i]
		var b := frame * faces[i + 1]
		var c := frame * faces[i + 2]
		var zmin := minf(a.z, minf(b.z, c.z))
		var zmax := maxf(a.z, maxf(b.z, c.z))
		for entry in treads:
			if zmax < entry.x or zmin > entry.y: continue
			for vertex in [a,b,c]:
				if vertex.z >= entry.x and vertex.z <= entry.y:
					result = minf(result, vertex.y - entry.z)
			for pair in [[a,b],[b,c],[c,a]]:
				var first: Vector3 = pair[0]
				var second: Vector3 = pair[1]
				if is_equal_approx(first.z, second.z): continue
				for boundary in [entry.x,entry.y]:
					var t := (float(boundary) - first.z) / (second.z - first.z)
					if t >= 0.0 and t <= 1.0:
						result = minf(result, lerpf(first.y,second.y,t) - entry.z)
	return result

func uneven(unit: float, height: float) -> void:
	var world := Node3D.new()
	root.add_child(world)
	treads.clear()
	for i in 32:
		var level: float = [0.0,0.12,0.33,0.06,0.28,0.18][i%6]
		tread(world, 3.0 - 1.5 * i, level, unit, i%2 == 0)
	var actor: CharacterBody3D = load(PLAYER_PATH).instantiate()
	actor.surface_step_override = func(_material: String) -> bool: return true
	actor.set_meta("bobux_studio_playtest", true)
	actor.set_meta("bobux_trace_move_direction", Vector3.ZERO)
	world.add_child(actor)
	actor.apply_world_stud_scale(unit)
	actor._apply_avatar_body_scale({"avatar_height_studs":{"min":height,"max":height}})
	actor.set_lua_position(Vector3(0,1,2) * unit)
	for i in 26: await physics_frame
	var start := actor.position.z
	actor.set_meta("bobux_trace_move_direction", Vector3.FORWARD)
	var left: PackedVector3Array = actor.left_leg_mesh.mesh.get_faces()
	var right: PackedVector3Array = actor.right_leg_mesh.mesh.get_faces()
	var min_gap := INF
	var buried := 0
	var grounded := 0
	for i in 100:
		await physics_frame
		if not actor._grounded_by_sensor or actor.animation_airborne: continue
		grounded += 1
		var depth := minf(tread_gap(actor.left_leg_mesh,left),tread_gap(actor.right_leg_mesh,right)) / unit
		min_gap = minf(depth,min_gap)
		if depth < -0.02: buried += 1
	var label := "rough unit %.2f height %.1f" % [unit,height]
	print("[feet-rough] ",label," grounded=",grounded," min_gap=",min_gap," buried=",buried," move=",(start-actor.position.z)/unit)
	check(grounded >= 95 and (start-actor.position.z)/unit > 24.0,label + " grounded motion")
	check(min_gap >= -0.02,label + " actual sole above adjacent box and triangle treads")
	world.queue_free()
	await process_frame
	await physics_frame

func remote() -> void:
	var world := Node3D.new()
	root.add_child(world)
	add_surface(world, Vector3.ZERO, 0.0, Vector3(20,1,40))
	var actor: CharacterBody3D = load(PLAYER_PATH).instantiate()
	actor.surface_step_override = func(_material: String) -> bool: return true
	actor.set_meta("bobux_studio_playtest", true)
	actor.set_meta("bobux_trace_move_direction", Vector3.ZERO)
	world.add_child(actor)
	actor.set_lua_position(Vector3(0,1,0))
	for i in 26: await physics_frame
	actor.set_physics_process(false)
	actor.remove_meta("bobux_studio_playtest")
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	actor.set_multiplayer_authority(2, false)
	actor.network_grounded = true
	actor.network_character_state = 2
	actor.network_velocity = Vector3.FORWARD * 16.0
	actor.network_position = actor.global_position
	var snapshot := [actor.network_position,actor.network_rotation,actor.network_velocity,actor.network_grounded,actor.network_character_state]
	var left := vertices(actor.left_leg_mesh)
	var right := vertices(actor.right_leg_mesh)
	var min_gap := INF
	var max_lift := 0.0
	for i in 100:
		await physics_frame
		actor._update_remote_animation_from_interpolation(1.0/60.0)
		actor._apply_animation_pose()
		if i < 20: continue
		min_gap = minf(min_gap, minf(low(actor.left_leg_mesh,left,0),low(actor.right_leg_mesh,right,0)))
		max_lift = maxf(max_lift,maxf(actor.left_leg_pivot.position.y - 2.0,actor.right_leg_pivot.position.y - 2.0))
	check(not actor._is_local_authority_safe() and actor.animation_weight > 0.95,"receiver gait active")
	check(snapshot == [actor.network_position,actor.network_rotation,actor.network_velocity,actor.network_grounded,actor.network_character_state],"receiver leaves network authority data untouched")
	check(min_gap >= -0.02,"receiver actual foot clearance")
	actor.network_grounded = false
	actor.network_character_state = 3
	await physics_frame
	actor._update_remote_animation_from_interpolation(1.0/60.0)
	actor._apply_animation_pose()
	check(absf(actor.left_leg_pivot.position.y-2.0) < 0.001 and absf(actor.right_leg_pivot.position.y-2.0) < 0.001,"receiver jumping pose not lifted")
	print("[feet-remote] min_gap=",min_gap," max_lift=",max_lift)
	world.queue_free()
	await process_frame
	root.multiplayer.multiplayer_peer = null
	await physics_frame

# Independent clipping of actual limb triangles against the finite slab.
# Shrink its faces 0.01 studs to ignore numerical surface contact.
func slab_intersection(mesh: MeshInstance3D, faces: PackedVector3Array, slab: StaticBody3D, half: Vector3, unit: float) -> float:
	var frame := slab.global_transform.affine_inverse() * mesh.global_transform
	var depth := 0.0
	var margin := 0.01 * unit
	var inside := half - Vector3.ONE * margin
	var planes := [Plane(Vector3.RIGHT,inside.x),Plane(Vector3.LEFT,inside.x),Plane(Vector3.UP,inside.y),Plane(Vector3.DOWN,inside.y),Plane(Vector3.BACK,inside.z),Plane(Vector3.FORWARD,inside.z)]
	for i in range(0,faces.size(),3):
		var polygon := PackedVector3Array([frame * faces[i],frame * faces[i+1],frame * faces[i+2]])
		for plane in planes:
			polygon = Geometry3D.clip_polygon(polygon,plane)
			if polygon.is_empty(): break
		for point in polygon:
			depth = maxf(depth,(half.z - point.z)/unit)
	return depth


func slab_case(yaw: float, approach: float, unit: float, height: float) -> void:
	var label := "slab yaw %.2f angle %.2f unit %.2f height %.1f" % [yaw,approach,unit,height]
	var world := Node3D.new()
	root.add_child(world)
	add_surface(world,Vector3.ZERO,0.0,Vector3(40,1,40)*unit)
	var obstacle := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var slab_box := BoxShape3D.new()
	slab_box.size = Vector3(16.0,0.35,6.0) * unit
	collision.shape = slab_box
	obstacle.add_child(collision)
	var basis := Basis(Vector3.UP,yaw)
	obstacle.basis = basis
	# A floating thin deck overlaps the belly, not a floor or climb target.
	# Scale its height with the real avatar for the second size.
	var waist := height / 5.0 * 2.22
	obstacle.position = basis * Vector3(0,waist,-3) * unit
	world.add_child(obstacle)
	var actor: CharacterBody3D = load(PLAYER_PATH).instantiate()
	actor.surface_step_override = func(_material: String) -> bool: return true
	actor.set_meta("bobux_studio_playtest",true)
	actor.set_meta("bobux_trace_move_direction",Vector3.ZERO)
	world.add_child(actor)
	actor.apply_world_stud_scale(unit)
	actor._apply_avatar_body_scale({"avatar_height_studs":{"min":height,"max":height}})
	var start := basis * Vector3(0,1,4.0) * unit
	actor.set_lua_position(start)
	for i in 28: await physics_frame
	actor.set_meta("bobux_trace_move_direction",basis * Vector3(sin(approach),0,-cos(approach)))
	var feet := [actor.left_leg_mesh.mesh.get_faces(),actor.right_leg_mesh.mesh.get_faces()]
	var frames := 0
	var buried := 0
	var max_depth := 0.0
	var min_root := INF
	var torso_depth := 0.0
	var torso_faces: PackedVector3Array = actor.torso_mesh.mesh.get_faces()
	for i in 74:
		await physics_frame
		if not actor._grounded_by_sensor or actor.animation_airborne: continue
		var relative := basis.transposed() * actor.global_position / unit
		min_root = minf(min_root,relative.z)
		var depth := maxf(slab_intersection(actor.left_leg_mesh,feet[0],obstacle,slab_box.size*0.5,unit),slab_intersection(actor.right_leg_mesh,feet[1],obstacle,slab_box.size*0.5,unit))
		if depth > max_depth + 0.02:
			print("[feet-slab-witness] tick=",i," root=",relative," leg_l=",actor.left_leg_pivot.rotation," leg_r=",actor.right_leg_pivot.rotation," vis_y=",actor.visuals.rotation.y," torso_axis=",actor.get_node("CollisionTorso").rotation.y," depth=",depth)
		max_depth = maxf(max_depth,depth)
		if depth > 0.02: buried += 1
		var torso := slab_intersection(actor.torso_mesh,torso_faces,obstacle,slab_box.size*0.5,unit)
		if torso > torso_depth + 0.02:
			print("[feet-slab-torso] tick=",i," root=",relative," vis_y=",actor.visuals.rotation.y," torso_axis=",actor.get_node("CollisionTorso").rotation.y," torso=",torso)
		torso_depth = maxf(torso_depth,torso)
		frames += 1
	actor.set_meta("bobux_trace_move_direction",Vector3.ZERO)
	print("[feet-slab] ",label," grounded=",frames," closest_root=",min_root," depth=",max_depth," buried=",buried," torso_depth=",torso_depth)
	check(frames >= 65 and min_root < height / 5.0 * 0.95 and min_root > 0.1,label + " approached and stopped at solid slab")
	check(max_depth <= 0.02,label + " posed limb never enters waist-height slab")
	check(torso_depth <= 0.03,label + " torso not buried")
	world.queue_free()
	await process_frame
	await physics_frame


func run() -> void:
	await uneven(1.0,5.0)
	await uneven(0.5,8.0)
	await remote()
	await slab_case(0.0,0.0,1.0,5.0)
	await slab_case(PI,0.0,1.0,5.0)
	await slab_case(0.65,0.22,0.5,8.0)
	print("[feet-regression] checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
