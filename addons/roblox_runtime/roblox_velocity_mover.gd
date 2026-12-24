extends Node

const Physics = preload("res://addons/roblox_runtime/roblox_part_physics.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const CLASSES := ["BodyVelocity", "BodyAngularVelocity", "BodyForce", "BodyThrust"]
const CONSTANT_FORCE_CLASSES := ["BodyForce", "BodyThrust"]
const DEFAULT_TARGET := Vector3(0.0, 2.0, 0.0)
const DEFAULT_LIMIT := Vector3(4000.0, 4000.0, 4000.0)
const DEFAULT_POWER := 1250.0

var _angular := false
var _constant_force := false
var _thrust := false
var _target := Vector3.ZERO
var _limit := Vector3.ZERO
var _location := Vector3.ZERO
var _gain := 0.0
var _studio_owner: Node
var _workspace: Node

func _enter_tree() -> void:
	refresh_mover()

func _ready() -> void:
	refresh_mover()

func mover_key(property: String) -> String:
	var key := property.to_lower()
	var class_: String = get_meta("roblox_class", "")
	match key:
		"p":
			if class_ in ["BodyVelocity", "BodyAngularVelocity"]: return "P"
		"force":
			if class_ in CONSTANT_FORCE_CLASSES: return "Force"
		"location":
			if class_ == "BodyThrust": return "Location"
		"velocity", "maxforce":
			if class_ == "BodyVelocity":
				return "Velocity" if key == "velocity" else "MaxForce"
		"angularvelocity", "maxtorque":
			if class_ == "BodyAngularVelocity":
				return "AngularVelocity" if key == "angularvelocity" else "MaxTorque"
	return ""

func mover_property(key: String) -> Variant:
	var properties: Dictionary = get_meta("roblox_properties", {})
	var raw: Variant = properties.get(key, properties.get(key.to_lower()))
	if key == "P":
		return float(raw) if raw is float or raw is int else DEFAULT_POWER
	var fallback: Vector3
	match key:
		"Force": fallback = Vector3.UP
		"Location": fallback = Vector3.ZERO
		"MaxForce", "MaxTorque": fallback = DEFAULT_LIMIT
		_: fallback = DEFAULT_TARGET
	if raw is Array and raw.size() == 3:
		return Vector3(_component(raw[0]), _component(raw[1]), _component(raw[2]))
	return raw if raw is Vector3 else fallback

func write_mover_property(key: String, value: Variant) -> bool:
	var serialized: Variant = value
	if key == "P":
		if not (value is float or value is int) or not is_finite(float(value)): return false
	else:
		if not value is Vector3: return false
		var vector := value as Vector3
		if value.is_finite():
			serialized = [vector.x, vector.y, vector.z]
		elif key in ["MaxForce", "MaxTorque"] and not (is_nan(vector.x) or is_nan(vector.y) or is_nan(vector.z)):
			serialized = [_stored_component(vector.x), _stored_component(vector.y), _stored_component(vector.z)]
		else:
			return false
	var props: Dictionary = get_meta("roblox_properties", {}).duplicate()
	props[key] = serialized
	set_meta("roblox_properties", props)
	refresh_mover()
	return true

func refresh_mover() -> void:
	set_physics_process(false)
	_studio_owner = null
	_workspace = null
	if not is_inside_tree() or not get_parent() is MeshInstance3D: return
	if InstanceTree.viewport_frame_ancestor(self) != null or InstanceTree.world_model_ancestor(self) != null: return
	var workspace := get_parent()
	while workspace != null and workspace.get_meta("roblox_class", "") != "Workspace":
		workspace = workspace.get_parent()
	if workspace == null or workspace.get_meta("bobux_network_role", "") == "client": return
	_workspace = workspace
	var stud_scale := float(workspace.get_meta("roblox_stud_scale", 0.5))
	var class_: String = get_meta("roblox_class", "")
	_angular = class_ == "BodyAngularVelocity"
	_constant_force = class_ in CONSTANT_FORCE_CLASSES
	_thrust = class_ == "BodyThrust"
	var owner_candidate := workspace.get_parent()
	while owner_candidate != null:
		if owner_candidate.has_method("_start_studio_playtest"):
			_studio_owner = owner_candidate
			break
		owner_candidate = owner_candidate.get_parent()
	if _constant_force:
		var convert := Vector3(1.0, 1.0, -1.0) * stud_scale
		var force: Vector3 = mover_property("Force")
		_target = force * convert
		if _thrust:
			var location: Vector3 = mover_property("Location")
			_location = location * convert
		set_physics_process(_target.is_finite() and _target != Vector3.ZERO and _location.is_finite())
		return
	var target: Vector3 = mover_property("AngularVelocity" if _angular else "Velocity")
	var limit: Vector3 = mover_property("MaxTorque" if _angular else "MaxForce")
	var unit_scale := stud_scale * stud_scale if _angular else stud_scale
	_target = target * Vector3(-1.0, -1.0, 1.0) if _angular else target * Vector3(1.0, 1.0, -1.0) * stud_scale
	_limit = limit.max(Vector3.ZERO) * unit_scale
	_gain = maxf(float(mover_property("P")), 0.0)
	if _angular: _gain *= unit_scale
	set_physics_process(_gain > 0.0 and _limit != Vector3.ZERO and _target.is_finite())

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_workspace) or _workspace.get_meta("bobux_network_role", "") == "client":
		set_physics_process(false)
		return
	if is_instance_valid(_studio_owner) and (not _studio_owner.studio_playtest_active or _studio_owner.studio_playtest_snapshot.is_empty() or _studio_owner.studio_playtest_paused):
		return
	var part := get_parent()
	var body := Physics.body_for(part)
	if body == null:
		if bool(part.get_meta("anchored", part.get_meta("roblox_properties", {}).get("Anchored", true))): return
		body = Physics.body_for(part, true)
	if body == null or body.freeze or delta <= 0.0: return
	if _thrust:
		var pose: Transform3D = part.global_transform.orthonormalized()
		body.apply_force(pose.basis * _target, pose * _location - body.global_position)
	elif _constant_force:
		body.apply_central_force(_target)
	elif _angular:
		var inverse := body.get_inverse_inertia_tensor()
		var response := maxf(inverse.x.length() + inverse.y.length() + inverse.z.length(), 0.000001)
		var torque := (_target - body.angular_velocity) * minf(_gain, 1.0 / (response * delta))
		body.apply_torque(torque.clamp(-_limit, _limit))
	else:
		var force := (_target - body.linear_velocity) * minf(_gain, body.mass / delta)
		body.apply_central_force(force.clamp(-_limit, _limit))

static func _stored_component(value: float) -> Variant:
	if is_finite(value): return value
	return {"__roblox_non_finite_number": "+inf" if value > 0.0 else "-inf"}

static func _component(value: Variant) -> float:
	if value is float or value is int: return float(value)
	if value is Dictionary:
		match value.get("__roblox_non_finite_number", ""):
			"+inf": return INF
			"-inf": return -INF
	return 0.0
