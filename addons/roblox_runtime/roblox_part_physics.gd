extends Node

const QUERIES = preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const Dimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const RobloxCylinder = preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const InlineStaticShape = preload("res://addons/roblox_runtime/roblox_inline_static_shape.gd")
const FallBoundary = preload("res://addons/roblox_runtime/roblox_workspace_fall_boundary.gd")
const CharacterTouchSensor = preload("res://addons/roblox_runtime/roblox_character_touch_sensor.gd")
const TouchContacts = preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")
const CollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const NoCollision = preload("res://addons/roblox_runtime/roblox_no_collision_constraint.gd")
const TEMPLATE_BOX_META := &"bobux_static_template_box"
static var _template_shapes: Dictionary[String, Shape3D] = {}

const PUBLISHED_STATIC_META := &"bobux_published_static_collision"
const SUSPENDED_META := &"_bobux_collision_suspended"

# Keeps Roblox Instance identity on the authored mesh while Godot owns the body.
var part: MeshInstance3D
var body: RigidBody3D
var _shapes: Array[CollisionShape3D] = []
var last_position := Vector3.ZERO
var _workspace: Node3D
var _stud_scale := 1.0
var _fall_pending := false

static func body_for(node: Node, create: bool = false) -> RigidBody3D:
	if not is_instance_valid(node):
		return null
	# Bobux Place parts with authored shapes already own their compound
	# colliders. Generating a mesh hull here fills the gaps between buildings.
	if node.has_meta("bobux_part_details"):
		return null
	if node is RigidBody3D:
		return node
	var id := int(node.get_meta("_bobux_physics_body_instance_id", 0))
	var candidate: Variant = instance_from_id(id) if id > 0 else null
	if is_instance_valid(candidate) and candidate is RigidBody3D:
		return candidate
	if not create or not node is MeshInstance3D or not node.is_inside_tree() or _has_separate_world(node):
		return null
	var adapter: Node = load("res://addons/roblox_runtime/roblox_part_physics.gd").new()
	adapter.name = "RobloxPartPhysics"
	adapter.part = node
	adapter.set_meta("bobux_runtime_generated", true)
	node.add_child(adapter)
	return adapter.body


static func prepare_loaded_part(part: MeshInstance3D) -> bool:
	return update_template_collision(part, true)

static func workspace_for_part(part: Node) -> Node3D:
	var cursor := part
	while cursor != null:
		if cursor is Node3D and cursor.get_meta("roblox_class", "") == "Workspace":
			return cursor as Node3D
		cursor = cursor.get_parent()
	return null

static func gravity_scale_for(workspace: Node, stud_scale: float) -> float:
	var gravity := 196.2
	if is_instance_valid(workspace):
		var properties: Dictionary = workspace.get_meta("roblox_properties", {})
		gravity = float(workspace.get_meta("Gravity", properties.get("Gravity", gravity)))
	return gravity * stud_scale / maxf(float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)), 0.01)


static func refresh_touch_listeners(part_id: int) -> void:
	var part := instance_from_id(part_id) as MeshInstance3D
	if not is_instance_valid(part) or not part.is_inside_tree(): return
	var properties: Dictionary = part.get_meta("roblox_properties", {})
	if part.has_meta(PUBLISHED_STATIC_META) and not part.has_meta(SUSPENDED_META) and bool(part.get_meta("can_collide", properties.get("CanCollide", true))):
		var engine := part.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null and (engine.has_roblox_instance_event_listeners(part, "Touched") or engine.has_roblox_instance_event_listeners(part, "TouchEnded")):
			body_for(part, true)
	CharacterTouchSensor.refresh(part_id)
	NoCollision.refresh_part(part)


static func update_template_collision(part: MeshInstance3D, visible_in_world: bool) -> bool:
	if part.has_meta("bobux_part_details"):
		return false
	var collider := part.get_node_or_null("CollisionBody") as StaticBody3D
	if not visible_in_world:
		if collider != null and collider.has_meta(TEMPLATE_BOX_META):
			collider.collision_layer = 0
		return false
	if body_for(part) != null or not part.is_inside_tree() or _has_separate_world(part):
		return false
	var properties: Dictionary = part.get_meta("roblox_properties", {})
	var anchored := bool(part.get_meta("anchored", properties.get("Anchored", true)))
	var collide := bool(part.get_meta("can_collide", properties.get("CanCollide", true)))
	var shape_key := _static_shape_key(part)
	var event_registry: Dictionary = part.get_meta("_bobux_event_registry", {})
	var connected_touch := false
	for name_ in ["Touched", "TouchEnded"]:
		var event: Variant = event_registry.get(name_)
		if event != null and not event.connections.is_empty():
			connected_touch = true
			break
	if (
		not anchored or shape_key.is_empty()
		or (collide and connected_touch) or part.get_meta("velocity", Vector3.ZERO) != Vector3.ZERO
		or part.get_meta("RotVelocity", Vector3.ZERO) != Vector3.ZERO
	):
		body_for(part, true)
		return false
	var can_query := bool(part.get_meta("CanQuery", properties.get("CanQuery", true)))
	part.set_meta(PUBLISHED_STATIC_META, true)
	if collider == null:
		if not (collide or can_query):
			return true
		collider = StaticBody3D.new()
		collider.name = "CollisionBody"
		_add_template_shape(collider, part, shape_key)
		part.add_child(collider)
	elif collider.has_meta(TEMPLATE_BOX_META) and collider.get_shape_owners().is_empty():
		# Native Node.duplicate copies the body, while its inline shape owner
		# is runtime state. Reattach the shared shape when the clone enters Workspace.
		_add_template_shape(collider, part, shape_key)
	collider.set_meta(TEMPLATE_BOX_META, true)
	if part.has_meta("roblox_ref"):
		var workspace := workspace_for_part(part)
		if workspace != null:
			Dimensions.fit_imported_collider(collider, part, float(workspace.get_meta("roblox_stud_scale", 1.0)))
	CollisionGroups.configure_body(collider, part, 1 if collide else (16 if can_query else 0), 0)
	return true


static func _add_template_shape(collider: StaticBody3D, part: MeshInstance3D, shape_key: String) -> void:
	if not _template_shapes.has(shape_key):
		_template_shapes[shape_key] = QUERIES.collision_shape(part, Vector3.ONE)
	InlineStaticShape.install(collider, _template_shapes[shape_key])


static func _static_shape_key(part: MeshInstance3D) -> String:
	var kind := str(part.get_meta("roblox_class", ""))
	var shape_name := str(part.get_meta("shape_type", ""))
	if kind == "Part":
		if shape_name == "Box" and part.mesh is BoxMesh and (part.mesh as BoxMesh).size.is_equal_approx(Vector3.ONE):
			return "Box"
		if RobloxCylinder.is_mesh(part.mesh):
			return "CylinderX"
		if shape_name == "Sphere" and part.mesh is SphereMesh:
			var scale := part.global_basis.get_scale().abs()
			if is_equal_approx(scale.x, scale.y) and is_equal_approx(scale.x, scale.z) and QUERIES.bounds(part).size.is_equal_approx(Vector3.ONE):
				return "Sphere"
	elif kind in ["WedgePart", "CornerWedgePart"] and part.mesh != null:
		var bounds := QUERIES.bounds(part)
		if bounds.size.is_equal_approx(Vector3.ONE) and bounds.get_center().is_zero_approx():
			return kind
	return ""


func _ready() -> void:
	body = RigidBody3D.new()
	body.name = "RobloxAssembly"
	body.set_as_top_level(true)
	body.set_meta("bobux_visual_instance_id", part.get_instance_id())
	body.set_meta("bobux_runtime_generated", true)
	body.continuous_cd = true
	body.contact_monitor = true
	body.max_contacts_reported = 8
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	part.add_child(body)
	part.set_meta("_bobux_physics_body_instance_id", body.get_instance_id())
	# Existing selection/static helpers must not remain a second solid body.
	for child in part.get_children():
		if child != body and child is CollisionObject3D and not child.has_meta("bobux_character_touch_sensor"):
			child.collision_layer = 0
			child.collision_mask = 0
			if part.has_meta(PUBLISHED_STATIC_META) and child.has_meta(TEMPLATE_BOX_META):
				child.queue_free()
	sync_from_part()
	body.linear_velocity = part.get_meta("velocity", Vector3.ZERO)
	var rotation_velocity: Vector3 = part.get_meta("RotVelocity", Vector3.ZERO)
	body.angular_velocity = Vector3(-rotation_velocity.x, -rotation_velocity.y, rotation_velocity.z)
	last_position = body.global_position
	TouchContacts.monitor_shapes(body)
	NoCollision.refresh_part(part)

func sync_from_part() -> void:
	if not is_instance_valid(body):
		return
	var pose := part.global_transform
	if not pose.is_finite() or absf(pose.basis.determinant()) < 0.000000000001:
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0
		return
	var part_scale := pose.basis.get_scale()
	var bounds := QUERIES.bounds(part)
	var minimum := 0.01
	if part.has_meta("roblox_ref"):
		# sync_from_part runs before refresh_properties on first activation.
		var workspace := workspace_for_part(part)
		if workspace != null:
			minimum = Dimensions.MIN_PHYSICAL_STUDS * float(workspace.get_meta("roblox_stud_scale", 1.0))
	var dimensions := (bounds.size * part_scale.abs()).max(Vector3.ONE * minimum)
	body.global_transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
	var resources := QUERIES.authored_collision_shapes(part, dimensions)
	if resources.is_empty(): resources = [QUERIES.collision_shape(part, dimensions)]
	while _shapes.size() > resources.size():
		var removed: CollisionShape3D = _shapes.pop_back()
		body.remove_child(removed)
		removed.queue_free()
	while _shapes.size() < resources.size():
		var added := CollisionShape3D.new()
		body.add_child(added)
		_shapes.append(added)
	for index in resources.size():
		_shapes[index].shape = resources[index]
		_shapes[index].position = bounds.get_center() * part_scale
	refresh_properties()

static func _has_separate_world(node: Node) -> bool:
	return InstanceTree.viewport_frame_ancestor(node) != null or InstanceTree.world_model_ancestor(node) != null

func refresh_properties() -> void:
	if part.has_meta(SUSPENDED_META) or _has_separate_world(part):
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0
		set_physics_process(false)
		return
	body.freeze = bool(part.get_meta("anchored", part.get_meta("roblox_properties", {}).get("Anchored", true)))
	set_physics_process(not body.freeze)
	var cursor_role: Node = part
	while cursor_role != null:
		if str(cursor_role.get_meta("bobux_network_role", "")) == "client":
			set_physics_process(false)
			body.freeze = true
			body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			body.set_meta("bobux_replicated_physics", true)
			body.contact_monitor = false
			break
		cursor_role = cursor_role.get_parent()
	var props: Dictionary = part.get_meta("roblox_properties", {})
	var collide := bool(part.get_meta("can_collide", props.get("CanCollide", true)))
	var can_query := bool(part.get_meta("CanQuery", props.get("CanQuery", true)))
	var layer := 1 if collide else (16 if can_query else 0)
	if layer != 0 and not body.freeze: layer |= TouchContacts.DYNAMIC_PART_LAYER
	CollisionGroups.configure_body(body, part, layer, (1 | 2 | 4 | 64) if collide else 0)
	for shape in _shapes: shape.disabled = not (collide or can_query)
	body.sleeping = false
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine != null:
		_stud_scale = engine.BobuxInstance.stud_scale_for(part)
		_workspace = workspace_for_part(part)
		body.gravity_scale = gravity_scale_for(_workspace, _stud_scale)

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(part) or not is_instance_valid(body):
		return
	if not body.freeze and not body.sleeping:
		if FallBoundary.below(_workspace, body.global_position, _stud_scale):
			if not _fall_pending:
				_fall_pending = true
				_remove_fallen_part.call_deferred()
			return
		var old_scale := part.global_basis.get_scale()
		part.global_transform = Transform3D(body.global_basis.scaled_local(old_scale), body.global_position)
		QUERIES.invalidate(part)
		if part.has_meta("_bobux_replica_workspace_id"):
			var replica := get_tree().root.get_node_or_null("ImportedPlaceNetwork")
			if replica != null:
				replica.mark_changed(part, "CFrame")
		# CanCollide=false does not disable Roblox Touched. Sweep the travelled
		# segment so fast projectiles cannot tunnel through the island.
		if not bool(part.get_meta("can_collide", true)) and bool(part.get_meta("CanTouch", true)) and last_position.distance_squared_to(body.global_position) > 0.00001:
			var query := PhysicsRayQueryParameters3D.create(last_position, body.global_position, 1 | 2 | 4 | 16 | 64 | CollisionGroups.GROUP_LAYERS, [body.get_rid()])
			query.hit_from_inside = true
			var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty(): _deliver_touch.call_deferred(hit.collider.get_instance_id(), int(hit.get("shape", -1)))
	last_position = body.global_position

func _remove_fallen_part() -> void:
	_fall_pending = false
	if not is_inside_tree() or not is_instance_valid(part) or part.is_queued_for_deletion() or not is_instance_valid(body) or body.freeze:
		return
	if FallBoundary.below(_workspace, body.global_position, _stud_scale) and _workspace.is_ancestor_of(part):
		var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null: FallBoundary.remove(engine, _workspace, part)

func _deliver_touch(id: int, shape_index: int = -1) -> void:
	if not is_inside_tree(): return
	var hit: Variant = instance_from_id(id)
	if not is_instance_valid(hit): return
	if is_instance_valid(part) and bool(part.get_meta("CanTouch", true)):
		var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null:
			var target := TouchContacts.part_for_collider(hit, shape_index)
			if target != null:
				engine.notify_part_touched(part,target)
