extends TextureRect

const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Gui = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")

var source: Control
var engine: Node
var _viewport: SubViewport
var _camera: Camera3D
var _light: DirectionalLight3D
var _environment: Environment
var _meshes := {}

static func property_value(props: Dictionary, key: String) -> Variant:
	match key:
		"Ambient": return Gui._color_from_variant(props.get(key), Color8(200, 200, 200))
		"LightColor": return Gui._color_from_variant(props.get(key), Color8(140, 140, 140))
		"LightDirection":
			var direction: Variant = props.get(key)
			if direction is Vector3:
				return direction
			if direction is Array and direction.size() == 3:
				return Vector3(float(direction[0]), float(direction[1]), float(direction[2]))
			return -Vector3.ONE
		"ImageColor3": return Gui._color_from_variant(props.get(key), Color.WHITE)
		"ImageTransparency": return clampf(float(props.get(key, 0.0)), 0.0, 1.0)
	return null

static func attach(view: Control, logical_source: Control, lua_engine: Node) -> void:
	var renderer: TextureRect = view.get_node_or_null("ViewportImage")
	if renderer == null:
		renderer = load("res://addons/roblox_runtime/roblox_viewport_frame.gd").new()
		renderer.name = "ViewportImage"
		view.add_child(renderer)
	renderer.source = logical_source
	renderer.engine = lua_engine

static func camera_pose(camera: Camera3D) -> Dictionary:
	var frame := camera.global_transform if camera.is_inside_tree() else camera.transform
	# Saved viewport poses use the Godot coordinate system like other manifest transforms.
	var orientation := frame.basis.orthonormalized().get_euler()
	return {
		"position": [frame.origin.x, frame.origin.y, frame.origin.z],
		"rotation": [orientation.x, orientation.y, orientation.z],
		"fov": camera.fov,
	}

static func camera_vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func hide_logical_geometry(node: Node) -> void:
	if node is MeshInstance3D and InstanceTree.viewport_frame_ancestor(node) != null:
		node.hide()
		for child in node.get_children():
			if child is CollisionObject3D:
				if not child.has_meta("_bobux_viewport_original_layer"):
					child.set_meta("_bobux_viewport_original_layer", child.collision_layer)
				child.collision_layer = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.name = "PreviewWorld"
	_viewport.world_3d = World3D.new()
	_viewport.transparent_bg = true
	_viewport.handle_input_locally = false
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.current = true
	_viewport.add_child(_camera)
	_light = DirectionalLight3D.new()
	_viewport.add_child(_light)
	var environment := WorldEnvironment.new()
	_environment = Environment.new()
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment = _environment
	_viewport.add_child(environment)

func _process(_delta: float) -> void:
	sync_now()

func sync_now() -> void:
	if not is_instance_valid(source) or source.is_queued_for_deletion():
		texture = null
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var props: Dictionary = source.get_meta("roblox_properties", {})
	var assigned: Variant = engine.BobuxInstance.wrap(source)._get(&"CurrentCamera")
	var pose: Dictionary = props.get("BobuxViewportPose", {})
	var camera: Camera3D = assigned.node if assigned != null and is_instance_valid(assigned.node) else null
	var has_pose: bool = pose.get("position", []) is Array and pose.get("position", []).size() == 3 and pose.get("rotation", []) is Array and pose.get("rotation", []).size() == 3
	var active := is_visible_in_tree() and size.x > 0 and size.y > 0 and (camera != null or has_pose)
	if not active:
		texture = null
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var camera_transform: Transform3D
	if camera != null:
		camera_transform = camera.global_transform if camera.is_inside_tree() else camera.transform
		_camera.fov = camera.fov
	else:
		camera_transform = Transform3D(Basis.from_euler(camera_vector(pose.rotation)), camera_vector(pose.position))
		_camera.fov = clampf(float(pose.get("fov", 70.0)), 1.0, 120.0)
	# The Luau coordinate bridge reflects Z. Undo the camera's resulting
	# horizontal reflection at display time while leaving the scene in that space.
	camera_transform.basis = camera_transform.basis.orthonormalized() * Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1))
	_camera.transform = camera_transform
	if DisplayServer.get_name() == "headless":
		return
	flip_h = true
	var dimensions := Vector2i((size * get_global_transform().get_scale().abs()).ceil()).clamp(Vector2i(2, 2), Vector2i(2048, 2048))
	if _viewport.size != dimensions:
		_viewport.size = dimensions
	_environment.ambient_light_color = property_value(props, "Ambient")
	_light.light_color = property_value(props, "LightColor")
	var direction: Vector3 = property_value(props, "LightDirection")
	direction.z = -direction.z
	_light.visible = not direction.is_zero_approx()
	if _light.visible:
		var up := Vector3.BACK if absf(direction.normalized().dot(Vector3.UP)) > 0.999 else Vector3.UP
		_light.basis = Basis.looking_at(direction, up)
	var tint: Color = property_value(props, "ImageColor3")
	tint.a = 1.0 - property_value(props, "ImageTransparency")
	self_modulate = tint
	_sync_meshes()
	if texture == null:
		texture = _viewport.get_texture()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE

func _sync_meshes() -> void:
	var seen := {}
	var pending := InstanceTree.children(source)
	while not pending.is_empty():
		var child: Node = pending.pop_back()
		if child is Control:
			continue
		pending.append_array(InstanceTree.children(child))
		if not child is MeshInstance3D or child.mesh == null:
			continue
		var id := child.get_instance_id()
		seen[id] = true
		var mesh: MeshInstance3D = _meshes.get(id)
		if mesh == null:
			mesh = MeshInstance3D.new()
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_viewport.add_child(mesh)
			_meshes[id] = mesh
		if mesh.mesh != child.mesh:
			mesh.mesh = child.mesh
		mesh.transform = child.global_transform if child.is_inside_tree() else child.transform
		if mesh.material_override != child.material_override:
			mesh.material_override = child.material_override
		if mesh.material_overlay != child.material_overlay:
			mesh.material_overlay = child.material_overlay
		for index in child.mesh.get_surface_count():
			var material: Material = child.get_surface_override_material(index)
			if mesh.get_surface_override_material(index) != material:
				mesh.set_surface_override_material(index, material)
	for id in _meshes.keys():
		if not seen.has(id):
			var stale: MeshInstance3D = _meshes[id]
			stale.hide()
			stale.queue_free()
			_meshes.erase(id)
