extends Node

const Physics = preload("res://addons/roblox_runtime/roblox_part_physics.gd")
const Defaults := {
	"Enabled": true, "ActuatorType": 0, "LimitsEnabled": false,
	"LowerAngle": -45.0, "UpperAngle": 45.0, "Restitution": 0.0,
	"AngularVelocity": 0.0, "MotorMaxAcceleration": 500000.0, "MotorMaxTorque": 0.0,
	"TargetAngle": 0.0, "AngularSpeed": 0.0, "AngularResponsiveness": 45.0,
	"ServoMaxTorque": 0.0, "Radius": 0.15,
}

var _joint := RID()
var _workspace: Node
var _studio: Node
var _attachments := [null, null]
var _bodies := [null, null]
var _local_frames := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _authored_frames := [null, null]
var _resolve_pending := true
var _last_motor_request := INF
var _applied_limits := Vector3.INF
var _applied_motor_enabled := false
var _applied_impulse := -1.0

func _enter_tree() -> void:
	refresh_hinge()

func _ready() -> void:
	refresh_hinge()

func _exit_tree() -> void:
	_release_joint()
	_bodies = [null, null]

func hinge_property(property: String) -> Variant:
	match property:
		"Active": return _joint.is_valid()
		"CurrentAngle":
			return _angle_degrees() if _joint.is_valid() else 0.0
	return get_meta("roblox_properties", {}).get(property, Defaults.get(property))

func refresh_hinge() -> void:
	_resolve_pending = true
	_workspace = get_parent()
	_studio = null
	while _workspace != null and _workspace.get_meta("roblox_class", "") != "Workspace":
		_workspace = _workspace.get_parent()
	if _workspace != null:
		var cursor := _workspace.get_parent()
		while cursor != null:
			if cursor.has_method("_start_studio_playtest"):
				_studio = cursor
				break
			cursor = cursor.get_parent()
	var props: Dictionary = get_meta("roblox_properties", {})
	var simulate: bool = is_inside_tree() and _workspace != null and _workspace.get_meta("bobux_network_role", "") != "client" \
		and bool(props.get("Enabled", true)) and props.get("Attachment0") != null and props.get("Attachment1") != null
	set_physics_process(simulate)
	if not simulate: _release_joint()

func _physics_process(delta: float) -> void:
	if is_instance_valid(_studio) and (not _studio.studio_playtest_active or _studio.studio_playtest_snapshot.is_empty() or _studio.studio_playtest_paused):
		return
	if not is_instance_valid(_workspace) or _workspace.get_meta("bobux_network_role", "") == "client":
		refresh_hinge()
		return
	if _resolve_pending or not is_instance_valid(_attachments[0]) or not is_instance_valid(_attachments[1]):
		var env := get_tree().root.get_node_or_null("LuaScriptEngine")
		var wrapper: Variant = env.BobuxInstance.wrap(self)
		for i in 2:
			var attachment: Variant = wrapper._get(&"Attachment0" if i == 0 else &"Attachment1")
			_attachments[i] = attachment.node if attachment != null else null
		_resolve_pending = false
	var bodies_changed := false
	for i in 2:
		var attachment: Node = _attachments[i]
		var part: Node = attachment.get_parent() if is_instance_valid(attachment) else null
		if not (part is MeshInstance3D and part.is_inside_tree() and _workspace.is_ancestor_of(part)):
			_release_joint()
			return
		var body := Physics.body_for(part, true)
		if body == null:
			_release_joint()
			return
		var frame: Variant = attachment.get_meta("roblox_properties", {}).get("CFrame")
		if _bodies[i] != body or _authored_frames[i] != frame or not _joint.is_valid():
			_bodies[i] = body
			_authored_frames[i] = frame
			bodies_changed = true
			var env := get_tree().root.get_node("LuaScriptEngine")
			var world: Transform3D = env.BobuxInstance.wrap(attachment)._attachment_world_pose()
			# Jolt hinges rotate about Z. Roblox attachments use X, and the
			# reflected coordinate system reverses its positive rotation axis.
			var z := -world.basis.x
			var x := world.basis.y
			var pivot := Transform3D(Basis(x, z.cross(x), z), world.origin)
			_local_frames[i] = body.global_transform.orthonormalized().affine_inverse() * pivot
	if _bodies[0] == _bodies[1]:
		_release_joint()
		return
	if bodies_changed:
		_release_joint()
		_joint = PhysicsServer3D.joint_create()
		PhysicsServer3D.joint_make_hinge(_joint, _bodies[0].get_rid(), _local_frames[0], _bodies[1].get_rid(), _local_frames[1])
		PhysicsServer3D.joint_disable_collisions_between_bodies(_joint, false)
		if not _joint.is_valid(): return
	_update_drive(delta)

func _angle_degrees() -> float:
	if not is_instance_valid(_bodies[0]) or not is_instance_valid(_bodies[1]): return 0.0
	var a: Transform3D = _bodies[0].global_transform * _local_frames[0]
	var b: Transform3D = _bodies[1].global_transform * _local_frames[1]
	return rad_to_deg(a.basis.x.signed_angle_to(b.basis.x, a.basis.z))

func _update_drive(delta: float) -> void:
	var limits := bool(hinge_property("LimitsEnabled"))
	var lower := float(hinge_property("LowerAngle"))
	var upper := maxf(float(hinge_property("UpperAngle")), lower)
	var limit_settings := Vector3(lower, upper, 1.0 if limits else 0.0)
	if limit_settings != _applied_limits:
		# Jolt rebuilds the constraint when any limit is written.
		var lower_limit := deg_to_rad(lower)
		var upper_limit := deg_to_rad(upper)
		if str(ProjectSettings.get_setting("physics/3d/physics_engine")) in ["DEFAULT", "GodotPhysics3D"]:
			lower_limit = _godot_physics_limit(-upper)
			upper_limit = _godot_physics_limit(-lower)
		PhysicsServer3D.hinge_joint_set_param(_joint, PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, lower_limit)
		PhysicsServer3D.hinge_joint_set_param(_joint, PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, upper_limit)
		PhysicsServer3D.hinge_joint_set_flag(_joint, PhysicsServer3D.HINGE_JOINT_FLAG_USE_LIMIT, limits)
		_applied_limits = limit_settings
	var mode := int(hinge_property("ActuatorType"))
	var desired := 0.0
	var torque := 0.0
	if mode == 1:
		torque = _positive_number(hinge_property("MotorMaxTorque"))
		var axis: Vector3 = _bodies[0].global_basis * _local_frames[0].basis.z
		var relative: Vector3 = _bodies[1].angular_velocity - _bodies[0].angular_velocity
		var acceleration := _positive_number(hinge_property("MotorMaxAcceleration"))
		desired = move_toward(relative.dot(axis), float(hinge_property("AngularVelocity")), acceleration * delta)
	elif mode == 2:
		var goal := float(hinge_property("TargetAngle"))
		if limits: goal = clampf(goal, lower, upper)
		var error := wrapf(deg_to_rad(goal - _angle_degrees()), -PI, PI)
		var speed := _positive_number(hinge_property("AngularSpeed"))
		torque = _positive_number(hinge_property("ServoMaxTorque"))
		desired = clampf(error * _positive_number(hinge_property("AngularResponsiveness")), -speed, speed)
	var scale := float(_workspace.get_meta("roblox_stud_scale", 0.5))
	var motor_enabled := mode != 0 and torque > 0.0
	if motor_enabled != _applied_motor_enabled:
		PhysicsServer3D.hinge_joint_set_flag(_joint, PhysicsServer3D.HINGE_JOINT_FLAG_ENABLE_MOTOR, motor_enabled)
		_applied_motor_enabled = motor_enabled
	if not motor_enabled: return
	var impulse := torque * scale * scale * delta
	if not is_equal_approx(_applied_impulse, impulse):
		PhysicsServer3D.hinge_joint_set_param(_joint, PhysicsServer3D.HINGE_JOINT_MOTOR_MAX_IMPULSE, impulse)
		_applied_impulse = impulse
	if not is_equal_approx(_last_motor_request, desired):
		_last_motor_request = desired
		# The solver's target is body A relative to body B. The authored
		# rotation and the attachment angle are body B relative to body A.
		PhysicsServer3D.hinge_joint_set_param(_joint, PhysicsServer3D.HINGE_JOINT_MOTOR_TARGET_VELOCITY, -desired)
		for body in _bodies: body.sleeping = false

func _release_joint() -> void:
	if _joint.is_valid():
		PhysicsServer3D.free_rid(_joint)
		_joint = RID()
	_last_motor_request = INF
	_applied_limits = Vector3.INF
	_applied_motor_enabled = false
	_applied_impulse = -1.0

static func _positive_number(value: Variant) -> float:
	if value is Dictionary and value.get("__roblox_non_finite_number", "") == "+inf": return 1.0e12
	return clampf(float(value), 0.0, 1.0e12) if value is float or value is int else 0.0

static func _godot_physics_limit(degrees: float) -> float:
	# GodotPhysics compares an approximation of atan2 and measures the angle
	# in the opposite direction. Give it the same value it will measure at
	# the authored stop so intermediate limits do not block several degrees early.
	var angle := deg_to_rad(clampf(absf(degrees), 0.0, 180.0))
	var sine := sin(angle)
	var cosine := cos(angle)
	var divisor := absf(cosine) + sine
	var fraction := sine / divisor if cosine >= 0.0 else 1.0 - cosine / divisor
	return signf(degrees) * fraction * PI * 0.5
