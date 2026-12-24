extends SubViewportContainer
## In-editor posing must not change authored parts, disturb Play checkpoints or
## dirty a saved map while the user is scrubbing. Render only isolated geometry.
const Rig = preload("res://addons/roblox_studio/roblox_character_factory.gd")
const MIRROR := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
var _stage: Node3D
var _screen: SubViewport
var _meshes: Dictionary = {}
var _links: Array[Dictionary] = []


func build_stage() -> void:
	stretch = true
	custom_minimum_size = Vector2(260, 268)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	tooltip_text = "Drag to rotate the preview"
	_screen = SubViewport.new()
	_screen.own_world_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_screen)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7.25
	camera.position = Vector3(0, -0.15, 11)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#DDE6F0")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.63
	camera.environment = environment
	_screen.add_child(camera)
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -30, 0)
	light.light_energy = 0.85
	_screen.add_child(light)
	_stage = Node3D.new()
	# This viewport renders on-demand. Physics interpolation would freeze a
	# fraction of the previous pose when scrubbing a single frame.
	_stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_screen.add_child(_stage)
	_stage.rotation_degrees = Vector3(4, -14, 0)


func show_profile(parts: Dictionary) -> void:
	if _stage == null:
		build_stage()
	if not _meshes.is_empty():
		preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd").detach_render_tree(_stage)
		for child in _stage.get_children():
			child.free()
		_meshes.clear()
	for label in parts:
		var spec: Dictionary = parts[label]
		var mesh := MeshInstance3D.new()
		mesh.mesh = spec.mesh
		mesh.position = spec.position - Rig.Geometry.parts().Torso.position
		mesh.scale = spec.size
		var material := StandardMaterial3D.new()
		material.albedo_color = spec.color
		mesh.material_override = material
		_stage.add_child(mesh)
		_meshes[label] = mesh
		if label == "Head" and Rig.Geometry.face_texture() != null:
			var face := MeshInstance3D.new()
			face.mesh = Rig.Geometry.face_mesh()
			var ink := StandardMaterial3D.new()
			ink.albedo_texture = Rig.Geometry.face_texture()
			ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			face.material_override = ink
			mesh.add_child(face)
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE


## Avatar Settings uses a fixed frame so the height change is visible. The
## rig picker and clip editor retain their original per-instance framing.
func show_body_scale(factor: float) -> void:
	if not is_instance_valid(_stage):
		return
	var camera := _screen.get_camera_3d()
	if camera != null:
		camera.size = 10.4
	_stage.scale = Vector3.ONE * factor
	_stage.position.y = -4.1 + Rig.Geometry.parts().Torso.position.y * factor
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func build(model: Node3D) -> void:
	build_stage()
	var engine := model.get_node("/root/LuaScriptEngine")
	for spec in Rig.Layout.joints(model):
		var part := model.get_node(spec[2]) as MeshInstance3D
		var copy := _mesh_copy(part, _stage)
		copy.transform = part.transform
		_meshes[spec[2]] = copy
		var joint := model.get_node(Rig.Layout.motor_path(spec))
		var wrapper: Variant = engine.BobuxInstance.wrap(joint)
		_links.append({
			"from": spec[1], "to": spec[2], "size": part.scale,
			"c0": wrapper._get(&"C0").transform, "c1": wrapper._get(&"C1").transform.affine_inverse(),
		})
		for child in part.get_children():
			if child.has_method("face_renderer") and child.face_renderer() is MeshInstance3D:
				var decal := child.face_renderer() as MeshInstance3D
				if decal.visible and decal.mesh != null:
					_mesh_copy(decal, copy).transform = child.transform * decal.transform
	var anchors := preload("res://addons/roblox_studio/studio_accessory_anchor.gd")
	for child in model.get_children():
		if child.get_meta("roblox_class", "") != "Accessory":
			continue
		var carrier := anchors.display_part(model, child, true)
		if carrier == null or not _meshes.has(str(carrier.name)): continue
		var anchor := carrier.global_transform.affine_inverse()
		for piece in child.get_children():
			if piece is MeshInstance3D and piece.visible and piece.mesh != null:
				_mesh_copy(piece, _meshes[str(carrier.name)]).transform = anchor * piece.global_transform


func _mesh_copy(source: MeshInstance3D, parent: Node3D) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = source.mesh
	result.material_override = source.get_active_material(0)
	parent.add_child(result)
	return result


func show_pose(pose: Dictionary) -> void:
	var world := {"HumanoidRootPart": Transform3D.IDENTITY}
	for link in _links:
		# Same Motor6D relation as the gameplay Animator; only the last step
		# changes coordinate system, since stored CFrames are in Luau studs.
		var frame: Transform3D = world[link.from] * link.c0 * pose.get(link.to, Transform3D.IDENTITY) * link.c1
		world[link.to] = frame
		_meshes[link.to].transform = Transform3D((MIRROR * frame.basis * MIRROR).scaled_local(link.size), MIRROR * frame.origin)
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_stage.rotation.y += event.relative.x * 0.012
		_stage.rotation.x = clampf(_stage.rotation.x + event.relative.y * 0.01, -0.8, 0.8)
		_screen.render_target_update_mode = SubViewport.UPDATE_ONCE
		accept_event()


func _exit_tree() -> void:
	if is_instance_valid(_stage):
		preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd").detach_render_tree(_stage)
