extends Area3D

const SENSOR_NAME := &"RobloxCharacterTouchSensor"
const PLAYER_LAYER := 2
const Queries = preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const TouchContacts = preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")
var _geometry_key: Array = []


static func refresh(part_id: int) -> void:
	var part := instance_from_id(part_id) as MeshInstance3D
	if not is_instance_valid(part) or not part.is_inside_tree() or part.is_queued_for_deletion(): return
	var engine := part.get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var sensor := part.get_node_or_null(NodePath(SENSOR_NAME)) as Area3D
	var props: Dictionary = part.get_meta("roblox_properties", {})
	var active: bool = bool(part.get_meta("anchored", props.get("Anchored", true))) \
		and not bool(part.get_meta("can_collide", props.get("CanCollide", true))) \
		and bool(part.get_meta("CanTouch", props.get("CanTouch", true))) \
		and part.mesh != null and InstanceTree.world_model_ancestor(part) == null \
		and InstanceTree.viewport_frame_ancestor(part) == null \
		and engine.BobuxInstance.wrap(part)._is_node_under_workspace(part) \
		and (engine.has_roblox_instance_event_listeners(part, "Touched") or engine.has_roblox_instance_event_listeners(part, "TouchEnded"))
	if not active:
		if sensor != null:
			part.remove_child(sensor)
			sensor.queue_free()
		return
	if sensor == null:
		sensor = load("res://addons/roblox_runtime/roblox_character_touch_sensor.gd").new()
		sensor.name = SENSOR_NAME
		sensor.set_meta("bobux_runtime_generated", true)
		sensor.set_meta("bobux_character_touch_sensor", true)
		sensor.set_meta("bobux_visual_instance_id", part_id)
		sensor.collision_layer = 0
		# Touch volumes need characters and moving assemblies. Avoid broad
		# phase notifications for the thousands of anchored map decorations.
		sensor.collision_mask = PLAYER_LAYER | TouchContacts.DYNAMIC_PART_LAYER
		sensor.monitorable = false
		part.add_child(sensor)
	sensor._sync_geometry(part)


func _ready() -> void:
	TouchContacts.monitor_shapes(self)


func _sync_geometry(part: MeshInstance3D) -> void:
	var bounds := Queries.bounds(part)
	var key := [part.mesh.get_instance_id(), bounds, part.get_meta("shape_type", "")]
	if key == _geometry_key: return
	_geometry_key = key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var dimensions := bounds.size.max(Vector3.ONE * 0.001)
	var resources := Queries.authored_collision_shapes(part, dimensions)
	if resources.is_empty(): resources = [Queries.collision_shape(part, dimensions)]
	for resource in resources:
		var shape := CollisionShape3D.new()
		shape.shape = resource
		shape.position = bounds.get_center()
		add_child(shape)


