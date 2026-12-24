extends "res://scripts/place_editor/studio/controller.gd"

const Placement = preload("res://addons/roblox_studio/studio_part_placement.gd")
const PartGeometry = preload("res://addons/roblox_studio/studio_part_geometry.gd")
const StoragePreview = preload("res://addons/roblox_studio/studio_storage_preview.gd")

func _attempt_placement() -> void:
	Placement.create(host, host.current_shape, false)

func _get_shape_support_distance(shape_name: String, surface_normal: Vector3) -> float:
	return PartGeometry.support(shape_name, PartGeometry.default_basis(host, shape_name), -surface_normal.normalized())

func _attempt_deletion() -> void:
	if host._is_studio_editing_locked():
		return
	var block: Node3D = host._get_block_from_ray_result(host._get_ray_intersection(State.SELECTION_RAY_MASK))
	if block == null or State.StudioEdit.Selection.locked(block):
		return
	host._set_selection([block])
	host._delete_selected_blocks()

# ===== BLOCK PLACEMENT =====

func _place_block(pos: Vector3) -> void:
	Placement.create(host, host.current_shape, false, null, "", pos)

func _build_block_instance(shape_name: String, color: Color, material_type: String, transparency: float, can_collide: bool, block_name: String) -> MeshInstance3D:
	return _build_block_instance_internal(shape_name, color, material_type, transparency, can_collide, block_name, true)

func _build_imported_block_instance(shape_name: String, color: Color, material_type: String, transparency: float, can_collide: bool, block_name: String, share_geometry: bool = false) -> MeshInstance3D:
	return _build_block_instance_internal(shape_name, color, material_type, transparency, can_collide, block_name, false, share_geometry)

func _build_block_instance_internal(shape_name: String, color: Color, material_type: String, transparency: float, can_collide: bool, block_name: String, build_helpers: bool, share_geometry: bool = false) -> MeshInstance3D:
	if shape_name == "Water":
		material_type = "Water"
		transparency = maxf(transparency, 0.28)
	if material_type.strip_edges().to_lower() == "water":
		can_collide = false
	var mesh_inst := MeshInstance3D.new()
	var mesh_resource: Mesh
	var mat: StandardMaterial3D
	if not share_geometry:
		mesh_resource = _create_mesh_for_shape(shape_name)
		mat = _create_material(color, material_type, transparency)
		mesh_resource.surface_set_material(0, mat)
	else:
		mesh_resource = host._imported_primitive_meshes.get(shape_name)
		if mesh_resource == null:
			mesh_resource = _create_mesh_for_shape(shape_name)
			mesh_resource.surface_set_material(0, host.rbxl_material_cache.get_shared_named_material(Color.WHITE, "Plastic"))
			host._imported_primitive_meshes[shape_name] = mesh_resource
		mat = host.rbxl_material_cache.get_shared_named_material(color, material_type, transparency)
	mesh_inst.mesh = mesh_resource
	if share_geometry:
		mesh_inst.set_surface_override_material(0, mat)
	mesh_inst.scale = _get_default_block_scale(shape_name)
	State.RbxlMaterialCache.sync_texture_scale(mesh_inst, host._get_workspace_stud_scale())
	mesh_inst.add_to_group("studio_parts")
	mesh_inst.set_meta("block_name", block_name)
	mesh_inst.set_meta("roblox_class", _roblox_class_for_shape(shape_name))
	mesh_inst.set_meta("bobux_color", color)
	mesh_inst.set_meta("material_type", material_type)
	mesh_inst.set_meta("shape_type", shape_name)
	mesh_inst.set_meta("is_spawn", shape_name in ["Spawn", "SpawnLocation"])
	mesh_inst.set_meta("can_collide", can_collide)
	mesh_inst.set_meta("deals_damage", false)
	mesh_inst.set_meta("damage_amount", State.DEFAULT_BLOCK_DAMAGE)
	mesh_inst.set_meta("transparency", transparency)
	if build_helpers:
		_rebuild_block_helpers(mesh_inst)
		_configure_studio_water_volume(mesh_inst)
	return mesh_inst

func _roblox_class_for_shape(shape_name: String) -> String:
	match shape_name:
		"Wedge", "WedgePart":
			return "WedgePart"
		"CornerWedge", "CornerWedgePart":
			return "CornerWedgePart"
		"Truss", "TrussPart":
			return "TrussPart"
		"Spawn", "SpawnLocation":
			return "SpawnLocation"
		"Seat":
			return "Seat"
		"VehicleSeat":
			return "VehicleSeat"
		_:
			return "Part"

func _create_mesh_for_shape(shape_name: String) -> Mesh:
	if shape_name in ["Water", "Spawn", "SpawnLocation", "Checkpoint", "Teleport", "Seat", "VehicleSeat"]:
		shape_name = "Box"
	match shape_name:
		"Sphere":
			return SphereMesh.new()
		"Cone":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.5
			cone.height = 1.0
			cone.cap_top = true
			cone.cap_bottom = true
			return cone
		"Cylinder":
			var cylinder := CylinderMesh.new()
			# Keep the visible mesh the same normalized size as CylinderShape3D.
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 32
			cylinder.cap_top = true
			cylinder.cap_bottom = true
			return cylinder
		"Wedge", "WedgePart":
			return State.RbxlWedgeMeshBuilder.build_wedge(Vector3.ONE)
		"CornerWedge", "CornerWedgePart":
			return State.RbxlWedgeMeshBuilder.build_corner_wedge(Vector3.ONE)
		"Truss", "TrussPart":
			return State.RbxlWedgeMeshBuilder.build_truss(Vector3(2.0, 12.0, 2.0), true)
		_: # Box
			return BoxMesh.new()

func _create_collision_for_shape(shape_name: String) -> Shape3D:
	if shape_name in ["Water", "Spawn", "SpawnLocation", "Checkpoint", "Teleport", "Seat", "VehicleSeat"]:
		shape_name = "Box"
	match shape_name:
		"Sphere":
			return SphereShape3D.new()
		"Cylinder", "Cone":
			return CylinderShape3D.new()
		"Wedge", "WedgePart", "CornerWedge", "CornerWedgePart":
			var wedge_mesh := _create_mesh_for_shape(shape_name)
			return wedge_mesh.create_convex_shape(true, false) if wedge_mesh != null else BoxShape3D.new()
		"Truss", "TrussPart":
			return BoxShape3D.new()
		_:
			return BoxShape3D.new()

func _create_material(color: Color, mat_type: String, transparency: float = 0.0) -> StandardMaterial3D:
	var mat := host.rbxl_material_cache.get_named_material(color, mat_type, transparency)
	if mat != null:
		return mat
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(color.r, color.g, color.b, 1.0 - transparency)
	fallback.roughness = 0.8
	if transparency > 0.0:
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return fallback

func _get_default_block_scale(shape_name: String) -> Vector3:
	match shape_name:
		"Water":
			return Vector3(12.0, 2.0, 12.0)
		"Truss", "TrussPart":
			return Vector3(2.0, 8.0, 2.0)
		"Spawn":
			return Vector3(4.0, 0.5, 4.0)
		"Checkpoint", "Teleport":
			return Vector3(4.0, 1.0, 4.0)
		_:
			return Vector3.ONE

func _get_block_shape(block: Node3D) -> String:
	if block.get_meta("is_spawn", false):
		return "Spawn"
	return str(block.get_meta("shape_type", "Box"))

func _rebuild_block_helpers(block: MeshInstance3D, mesh_shapes: Dictionary = {}) -> void:
	if block.has_meta(State.AuthoredPartDetails.KEY):
		for helper_name in [State.COLLISION_BODY_NAME, State.SELECTION_BODY_NAME]:
			var helper := block.get_node_or_null(helper_name)
			if helper != null:
				block.remove_child(helper)
				helper.queue_free()
		State.AuthoredPartDetails.attach(block, State.SELECTION_RAY_MASK, State.COLLISION_PREVIEW_MASK, host.current_map_folder)
		StoragePreview.suspend_helpers(block)
		return
	var mesh_shape: Shape3D
	var cylinder := preload("res://addons/roblox_runtime/roblox_cylinder.gd")
	if cylinder.is_mesh(block.mesh):
		mesh_shape = cylinder.collision()
	elif bool(block.get_meta("roblox_mesh_applied", false)) and block.mesh != null:
		var mesh_id := block.mesh.get_instance_id()
		if not mesh_shapes.has(mesh_id):
			var existing: WeakRef = host._imported_mesh_collision_cache.get(mesh_id)
			mesh_shape = existing.get_ref() if existing != null else null
			if mesh_shape == null:
				mesh_shape = block.mesh.create_trimesh_shape()
				if mesh_shape != null:
					host._imported_mesh_collision_cache[mesh_id] = weakref(mesh_shape)
					block.mesh.changed.connect(func(): host._imported_mesh_collision_cache.erase(mesh_id), CONNECT_ONE_SHOT)
			mesh_shapes[mesh_id] = mesh_shape
		mesh_shape = mesh_shapes[mesh_id]
	var can_collide := bool(block.get_meta("can_collide", true))
	var combined := block.has_meta("roblox_ref") and str(block.get_meta("material_type", "")).to_lower() != "water"
	if combined:
		# Both edit-time raycasts use the same geometry. Separate bodies meant
		# two sets of nodes and physics resources for every imported Part.
		_rebuild_body_shape(block, State.COLLISION_BODY_NAME, false, mesh_shape)
		var body := block.get_node(State.COLLISION_BODY_NAME) as StaticBody3D
		body.set_meta("bobux_studio_combined_collider", true)
		body.collision_layer = State.SELECTION_RAY_MASK | (State.COLLISION_PREVIEW_MASK if can_collide else 0)
		var old_selection := block.get_node_or_null(State.SELECTION_BODY_NAME)
		if old_selection != null:
			block.remove_child(old_selection)
			old_selection.queue_free()
	else:
		_rebuild_body_shape(block, State.SELECTION_BODY_NAME, false, mesh_shape)
		_rebuild_body_shape(block, State.COLLISION_BODY_NAME, not can_collide, mesh_shape)
		var body := block.get_node(State.COLLISION_BODY_NAME) as StaticBody3D
		body.remove_meta("bobux_studio_combined_collider")
	StoragePreview.suspend_helpers(block)
	_refresh_special_block_visuals(block)

func _rebuild_body_shape(block: MeshInstance3D, body_name: String, disabled: bool, mesh_shape: Shape3D = null) -> void:
	var body := block.get_node_or_null(body_name) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = body_name
		block.add_child(body)
	body.collision_mask = 0
	body.input_ray_pickable = true
	if body_name == State.SELECTION_BODY_NAME:
		body.collision_layer = State.SELECTION_RAY_MASK
	else:
		body.collision_layer = State.COLLISION_PREVIEW_MASK

	var shape_type := _get_block_shape(block)
	var shape := mesh_shape
	var imported := block.has_meta("roblox_ref")
	if imported and body_name == State.COLLISION_BODY_NAME:
		preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").fit_imported_collider(
			body, block, host._get_workspace_stud_scale()
		)
	if shape == null and imported:
		shape = host._imported_primitive_shapes.get(shape_type)
	if shape == null:
		shape = _create_collision_for_shape(shape_type)
		_apply_collision_shape_size(shape, shape_type)
		if imported:
			host._imported_primitive_shapes[shape_type] = shape

	var collision_shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var inline := (
		body_name == State.COLLISION_BODY_NAME
		and block.has_meta(State.InlineStaticShape.STUDIO_PART_META)
		and str(block.get_meta("material_type", "")).to_lower() != "water"
	)
	if inline:
		if collision_shape != null:
			body.remove_child(collision_shape)
			collision_shape.queue_free()
		State.InlineStaticShape.install(body, shape, Transform3D.IDENTITY, disabled)
		return
	if collision_shape == null:
		# Water uses its own Area3D and the legacy editable shape helper.
		for owner in body.get_shape_owners():
			if body.shape_owner_get_owner(owner) == body:
				body.remove_shape_owner(owner)
		collision_shape = CollisionShape3D.new()
		collision_shape.name = "CollisionShape3D"
		body.add_child(collision_shape)
	collision_shape.shape = shape
	collision_shape.disabled = disabled

func _refresh_special_block_visuals(block: MeshInstance3D) -> void:
	var existing := block.get_node_or_null(State.SPECIAL_VISUALS_NAME)
	if existing:
		existing.queue_free()

	var shape_type := _get_block_shape(block)
	# Imported SpawnLocations are plain Parts with authored Decal children.
	# A second Bobux sprite both invents geometry and obscures that decal.
	if shape_type=="Spawn" and block.has_meta("roblox_ref"):
		return
	if shape_type != "Spawn" and shape_type != "Checkpoint" and shape_type != "Teleport":
		return

	var visuals := Node3D.new()
	visuals.name = State.SPECIAL_VISUALS_NAME
	block.add_child(visuals)

	match shape_type:
		"Spawn":
			visuals.add_child(_create_spawn_decal_node(block.scale))
		"Checkpoint":
			var pole := MeshInstance3D.new()
			var pole_mesh := CylinderMesh.new()
			pole_mesh.top_radius = 0.08
			pole_mesh.bottom_radius = 0.08
			pole_mesh.height = 2.2
			pole.mesh = pole_mesh
			pole.position = Vector3(0.0, (block.scale.y * 0.5) + 1.1, 0.0)
			var pole_mat := StandardMaterial3D.new()
			pole_mat.albedo_color = Color(0.96, 0.96, 0.96)
			pole.mesh.surface_set_material(0, pole_mat)
			visuals.add_child(pole)

			var flag := MeshInstance3D.new()
			var flag_mesh := BoxMesh.new()
			flag_mesh.size = Vector3(0.9, 0.45, 0.08)
			flag.mesh = flag_mesh
			flag.position = Vector3(0.45, (block.scale.y * 0.5) + 1.65, 0.0)
			var block_material := block.get_active_material(0) as StandardMaterial3D
			var flag_color := block_material.albedo_color if block_material else Color(1.0, 0.82, 0.22)
			var flag_mat := StandardMaterial3D.new()
			flag_mat.albedo_color = flag_color.lightened(0.2)
			flag_mat.emission_enabled = true
			flag_mat.emission = flag_color
			flag_mat.emission_energy_multiplier = 0.55
			flag.mesh.surface_set_material(0, flag_mat)
			visuals.add_child(flag)
		"Teleport":
			var beam := MeshInstance3D.new()
			var beam_mesh := CylinderMesh.new()
			beam_mesh.top_radius = 0.35
			beam_mesh.bottom_radius = 0.6
			beam_mesh.height = 3.2
			beam.mesh = beam_mesh
			beam.position = Vector3(0.0, (block.scale.y * 0.5) + 1.6, 0.0)
			var block_material := block.get_active_material(0) as StandardMaterial3D
			var beam_color := block_material.albedo_color if block_material else Color(0.2, 0.75, 1.0)
			var beam_mat := StandardMaterial3D.new()
			beam_mat.albedo_color = Color(beam_color.r, beam_color.g, beam_color.b, 0.35)
			beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			beam_mat.emission_enabled = true
			beam_mat.emission = beam_color
			beam_mat.emission_energy_multiplier = 1.15
			beam.mesh.surface_set_material(0, beam_mat)
			visuals.add_child(beam)

func _update_block_collision(block: Node3D, mesh_shapes: Dictionary = {}) -> void:
	if block == null or not is_instance_valid(block) or not (block is MeshInstance3D):
		return
	_rebuild_block_helpers(block as MeshInstance3D, mesh_shapes)
	State.RbxlMaterialCache.sync_texture_scale(block as MeshInstance3D, host._get_workspace_stud_scale())
	_configure_studio_water_volume(block as MeshInstance3D)

func _configure_studio_water_volume(block: MeshInstance3D) -> void:
	if block == null or not is_instance_valid(block):
		return
	var existing := block.get_node_or_null("WaterVolume")
	if existing != null:
		existing.queue_free()
	var is_water := str(block.get_meta("material_type", block.get_meta("roblox_material_name", ""))).strip_edges().to_lower() == "water"
	if not is_water:
		if block.is_in_group("roblox_water"):
			block.remove_from_group("roblox_water")
		return
	block.set_meta("material_type", "Water")
	block.set_meta("can_collide", false)
	block.add_to_group("roblox_water")
	var collision_body := block.get_node_or_null(State.COLLISION_BODY_NAME) as StaticBody3D
	var source_shape := collision_body.get_node_or_null("CollisionShape3D") as CollisionShape3D if collision_body != null else null
	if source_shape == null or source_shape.shape == null:
		var selection_body := block.get_node_or_null(State.SELECTION_BODY_NAME) as StaticBody3D
		source_shape = selection_body.get_node_or_null("CollisionShape3D") as CollisionShape3D if selection_body != null else null
	if source_shape == null or source_shape.shape == null:
		return
	if collision_body != null:
		var solid_shape := collision_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if solid_shape != null:
			solid_shape.disabled = true
	var area := Area3D.new()
	area.name = "WaterVolume"
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitoring = true
	area.monitorable = true
	area.add_to_group("roblox_water")
	area.set_meta("roblox_class", "TerrainWater")
	var area_shape := CollisionShape3D.new()
	area_shape.name = "WaterShape"
	area_shape.shape = source_shape.shape.duplicate(true)
	area_shape.position = source_shape.position
	area.add_child(area_shape)
	block.add_child(area)
	StoragePreview.suspend_helpers(block)

func _create_spawn_decal_node(block_scale: Vector3) -> Sprite3D:
	var decal := Sprite3D.new()
	decal.name = "SpawnDecal"
	decal.texture = host._load_spawn_decal_texture()
	decal.position = Vector3(0.0, (block_scale.y * 0.5) + 0.26, 0.0)
	decal.axis = Vector3.AXIS_Y
	if block_scale.x > 0.0:
		decal.scale.x = 1.0 / block_scale.x
	if block_scale.z > 0.0:
		decal.scale.z = 1.0 / block_scale.z
	decal.pixel_size = 0.0035
	return decal

func _apply_collision_shape_size(shape: Shape3D, shape_name: String) -> void:
	if shape == null:
		return
	var normalized_shape := shape_name
	if normalized_shape == "Spawn" or normalized_shape == "Checkpoint" or normalized_shape == "Teleport":
		normalized_shape = "Box"
	match normalized_shape:
		"Sphere":
			var sphere_shape := shape as SphereShape3D
			if sphere_shape:
				sphere_shape.radius = 0.5
		"Cylinder", "Cone":
			var cylinder_shape := shape as CylinderShape3D
			if cylinder_shape:
				cylinder_shape.radius = 0.5
				cylinder_shape.height = 1.0
		_:
			var box_shape := shape as BoxShape3D
			if box_shape:
				box_shape.size = Vector3.ONE
