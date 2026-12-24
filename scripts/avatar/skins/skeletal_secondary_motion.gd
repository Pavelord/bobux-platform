extends RefCounted
## Bounded visual spring bones. Godot 4 bone poses already include their rest
## transforms: offsets multiply the freshly animated local rotation only once.
## Call restore_base_pose(), advance AnimationTree, then advance_motion().
const MAX_FRAME_DELTA := 0.1
const MAX_SUBSTEP := 1.0 / 120.0
const MAX_SUBSTEPS := 12
const EPS := 0.000001

var _skeleton_ref: WeakRef
var _chains: Array[Dictionary] = []
var _states: Array[Dictionary] = []
var _colliders: Array[Dictionary] = []
var _children: Array[PackedInt32Array] = []
var _hierarchy_version := -1
var _base_rotations: Dictionary = {}
var _local_poses: Array[Transform3D] = []
var _global_poses: Array[Transform3D] = []
var _dirty := PackedByteArray()
var _applied := false
var _initialized := false
var _accumulator := 0.0
var _previous_root := Transform3D.IDENTITY
var _previous_velocity := Vector3.ZERO
var _issues: Array[String] = []
var _stats := {"resets":0,"rejected_steps":0,"contacts":0,"unresolved_contacts":0,
	"simulated_bones":0,"substeps":0,"quality":3,"last_reset":"configure"}

func _skeleton() -> Skeleton3D:
	var value: Variant = _skeleton_ref.get_ref() if _skeleton_ref != null else null
	return value as Skeleton3D if is_instance_valid(value) and value is Skeleton3D else null

func configure(skeleton: Skeleton3D, chains: Array, colliders: Array = []) -> bool:
	reset()
	_skeleton_ref = null
	_states.clear()
	_chains.clear()
	_colliders.clear()
	_children.clear()
	_issues.clear()
	_base_rotations.clear()
	if not is_instance_valid(skeleton):
		_issues.append("Skeleton3D is required")
		return false
	var used := {}
	for chain_variant in chains:
		if not (chain_variant is Dictionary):
			_issues.append("Chain must be a Dictionary")
			continue
		var config: Dictionary = chain_variant.duplicate(true)
		var names: Variant = config.get("bone_names", [])
		if not (names is Array or names is PackedStringArray) or names.is_empty():
			_issues.append("Chain bone_names must be non-empty")
			continue
		var bones: Array[int] = []
		for name in names:
			var index := skeleton.find_bone(str(name))
			if index < 0 or used.has(index):
				_issues.append("Missing or duplicate secondary bone: " + str(name))
			else:
				used[index] = true
				bones.append(index)
		var chain := {"stiffness":_number(config,"stiffness",95.0,1.0,500.0),
			"damping":_number(config,"damping",18.0,0.0,80.0),
			"max_angle":_number(config,"max_angle",0.35,0.0,1.35),
			"motion_scale":_number(config,"motion_scale",0.2,0.0,2.0),
			"quality_max":int(clampi(int(config.get("quality_max",2)),0,2)),
			"padding":_number(config,"padding",0.002,0.0,0.1),
			"gravity":_vector(config.get("gravity",Vector3.ZERO)),"index":_chains.size()}
		if not (chain.gravity is Vector3):
			_issues.append("Chain gravity must be a finite Vector3")
			chain.gravity = Vector3.ZERO
		for position in bones.size():
			var bone: int = bones[position]
			var child := bones[position+1] if position+1 < bones.size() else -1
			if child >= 0 and skeleton.get_bone_parent(child) != bone:
				_issues.append("A secondary chain must follow direct bone parents")
			var direction := Vector3.DOWN
			var length := _number(config,"tip_length",0.035,0.001,0.5)
			if child >= 0:
				var relative := skeleton.get_bone_pose_position(child)
				if relative.length() > EPS:
					direction = relative.normalized()
					length = relative.length()
			else:
				var axis: Variant = _vector(config.get("tip_axis", Vector3.DOWN))
				if axis is Vector3 and _finite_vector(axis) and axis.length() > EPS:
					direction = axis.normalized()
				else:
					_issues.append("Terminal tip_axis must be a finite nonzero Vector3")
			_states.append({"bone":bone,"axis":direction,"length":length,"chain":chain,
				"rotation":Vector3.ZERO,"velocity":Vector3.ZERO,"offset":Quaternion.IDENTITY,
				"previous_basis":Basis.IDENTITY,"has_previous":false})
		_chains.append(chain)
	for collider_variant in colliders:
		if not (collider_variant is Dictionary):
			_issues.append("Collider must be a Dictionary")
			continue
		var collider: Dictionary = collider_variant.duplicate(true)
		var bone := skeleton.find_bone(str(collider.get("bone",collider.get("bone_name",""))))
		if bone < 0:
			_issues.append("Collider bone is missing")
			continue
		var kind := str(collider.get("type","sphere")).to_lower()
		var center: Variant = _vector(collider.get("center",Vector3.ZERO))
		var start: Variant = _vector(collider.get("start",center))
		var end: Variant = _vector(collider.get("end",center))
		if kind not in ["sphere","capsule"] or not (center is Vector3 and start is Vector3 and end is Vector3) or not _finite_vector(center) or not _finite_vector(start) or not _finite_vector(end):
			_issues.append("Collider vectors/type are invalid")
			continue
		_colliders.append({"bone":bone,"type":kind,"center":center,"start":start,"end":end,
			"radius":_number(collider,"radius",0.06,0.0001,2.0)})
	if not _issues.is_empty() or _states.is_empty():
		if _states.is_empty(): _issues.append("No valid secondary bones")
		_states.clear()
		_chains.clear()
		_colliders.clear()
		return false
	_skeleton_ref = weakref(skeleton)
	_hierarchy_version = skeleton.get_version()
	for index in skeleton.get_bone_count(): _children.append(skeleton.get_bone_children(index))
	_states.sort_custom(func(a:Dictionary,b:Dictionary): return int(a.bone)<int(b.bone))
	return true

func _vector(value: Variant) -> Variant:
	if value is Vector3: return value if _finite_vector(value) else null
	if value is Array or value is PackedFloat32Array or value is PackedFloat64Array:
		if value.size() != 3: return null
		for component in value:
			if typeof(component) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(component)): return null
		return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return null

func _number(source: Dictionary, key: String, fallback: float, minimum: float, maximum: float) -> float:
	var value: Variant = source.get(key,fallback)
	if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)):
		_issues.append("Invalid finite number: "+key)
		return fallback
	return clampf(float(value),minimum,maximum)

func restore_base_pose() -> void:
	var skeleton := _skeleton()
	if skeleton != null and _applied:
		for bone in _base_rotations:
			if int(bone) < skeleton.get_bone_count(): skeleton.set_bone_pose_rotation(int(bone),_base_rotations[bone])
	_applied = false

func reset() -> void:
	restore_base_pose()
	for state in _states:
		state.rotation = Vector3.ZERO
		state.velocity = Vector3.ZERO
		state.offset = Quaternion.IDENTITY
		state.has_previous = false
	_initialized = false
	_accumulator = 0.0
	_stats.resets += 1
	_stats.last_reset = "explicit"

func _finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)

func _finite_frame(value: Transform3D) -> bool:
	return _finite_vector(value.origin) and _finite_vector(value.basis.x) and _finite_vector(value.basis.y) and _finite_vector(value.basis.z) and absf(value.basis.determinant()) > EPS

func _proper_rotation(value: Basis) -> Basis:
	var result := value.orthonormalized()
	if result.determinant() < 0.0: result.x = -result.x
	return result

func _rotation_vector(value: Quaternion) -> Vector3:
	var q := value.normalized()
	if q.w < 0.0: q = Quaternion(-q.x,-q.y,-q.z,-q.w)
	var angle := q.get_angle()
	return q.get_axis()*angle if angle > EPS else Vector3.ZERO

func _quaternion(value: Vector3) -> Quaternion:
	return Quaternion(value.normalized(),value.length()).normalized() if value.length() > EPS else Quaternion.IDENTITY

func _capture_pose(skeleton: Skeleton3D) -> void:
	_base_rotations.clear()
	_local_poses.resize(skeleton.get_bone_count())
	_global_poses.resize(skeleton.get_bone_count())
	_dirty.resize(skeleton.get_bone_count())
	_dirty.fill(0)
	for index in skeleton.get_bone_count():
		_local_poses[index] = skeleton.get_bone_pose(index)
		var parent := skeleton.get_bone_parent(index)
		_global_poses[index] = _global_poses[parent]*_local_poses[index] if parent >= 0 else _local_poses[index]
	for state in _states: _base_rotations[state.bone] = skeleton.get_bone_pose_rotation(state.bone)

func _global_pose(skeleton: Skeleton3D, bone: int) -> Transform3D:
	if _dirty[bone] != 0:
		var parent := skeleton.get_bone_parent(bone)
		_global_poses[bone] = _global_pose(skeleton,parent)*_local_poses[bone] if parent >= 0 else _local_poses[bone]
		_dirty[bone] = 0
	return _global_poses[bone]

func _mark_dirty(bone: int) -> void:
	_dirty[bone] = 1
	for child in _children[bone]: _mark_dirty(child)

func _write_offset(skeleton: Skeleton3D, state: Dictionary) -> void:
	var bone := int(state.bone)
	skeleton.set_bone_pose_rotation(bone,(_base_rotations[bone]*state.offset).normalized())
	_local_poses[bone] = skeleton.get_bone_pose(bone)
	_mark_dirty(bone)
	_applied = true

func _max_scale(basis: Basis) -> float:
	return maxf(basis.x.length(),maxf(basis.y.length(),basis.z.length()))

func _closest_on_segment(point: Vector3, start: Vector3, end: Vector3) -> Vector3:
	var segment := end-start
	var denominator := segment.length_squared()
	return start+segment*clampf((point-start).dot(segment)/denominator,0.0,1.0) if denominator > EPS else start

func _contacts(skeleton: Skeleton3D, state: Dictionary, frame: Transform3D, drive: Vector3) -> void:
	if _colliders.is_empty(): return
	var length: float = (frame.basis*(state.axis*float(state.length))).length()
	if length < EPS: return
	var pivot := frame.origin
	var rotation: Quaternion = state.offset
	var collided := false
	for iteration in 4:
		var any := false
		for collider in _colliders:
			var anchor := skeleton.global_transform*_global_pose(skeleton,int(collider.bone))
			var start: Vector3 = anchor*collider.start if collider.type=="capsule" else anchor*collider.center
			var end: Vector3 = anchor*collider.end if collider.type=="capsule" else start
			var radius: float = float(collider.radius)*_max_scale(anchor.basis)+float(state.chain.padding)*_max_scale(frame.basis)
			for fraction in [0.5,1.0]:
				var direction: Vector3 = (frame.basis*(rotation*state.axis)).normalized()
				var point := pivot+direction*length*float(fraction)
				var center := _closest_on_segment(point,start,end)
				var separation := point-center
				if separation.length() < radius-EPS:
					collided = true
					# Project on the fixed-length angular shell, not a radial point
					# later normalized back into the collider. Axial contact uses a
					# deterministic tangent when the shortest direction is undefined.
					var center_delta := center-pivot
					var center_distance := center_delta.length()
					var sample_length := length*float(fraction)
					if center_distance < EPS: continue
					var center_direction := center_delta/center_distance
					var cosine_limit := (center_distance*center_distance+sample_length*sample_length-radius*radius)/(2.0*center_distance*sample_length)
					if cosine_limit <= -1.0: continue # Anchor shell fully enclosed: report below.
					cosine_limit = clampf(cosine_limit,-1.0,1.0)
					var tangent := direction-center_direction*direction.dot(center_direction)
					if tangent.length_squared() < EPS:
						tangent = frame.basis.x.normalized()-center_direction*frame.basis.x.normalized().dot(center_direction)
					if tangent.length_squared() < EPS:
						tangent = center_direction.cross(Vector3.FORWARD)
					var projected_direction := center_direction*cosine_limit+tangent.normalized()*sqrt(maxf(0.0,1.0-cosine_limit*cosine_limit))
					var local_direction := (frame.basis.inverse()*projected_direction).normalized()
					if local_direction.length_squared() > EPS:
						var correction := Quaternion(state.axis,local_direction).normalized()
						var vector := _rotation_vector(correction).limit_length(float(state.chain.max_angle))
						rotation = _quaternion(vector)
					any = true
					collided = true
		if not any: break
	if collided:
		_stats.contacts += 1
		state.offset = rotation
		state.rotation = _rotation_vector(rotation) - drive
		state.velocity *= 0.25
		# Incompatible anchors/cones are reported instead of stretching bones.
		var unresolved := false
		for fraction in [0.5,1.0]:
			var point: Vector3 = pivot+(frame.basis*(rotation*state.axis)).normalized()*length*float(fraction)
			for collider in _colliders:
				var anchor := skeleton.global_transform*_global_pose(skeleton,int(collider.bone))
				var start: Vector3 = anchor*collider.start if collider.type=="capsule" else anchor*collider.center
				var end: Vector3 = anchor*collider.end if collider.type=="capsule" else start
				var radius: float = float(collider.radius)*_max_scale(anchor.basis)+float(state.chain.padding)*_max_scale(frame.basis)
				if point.distance_to(_closest_on_segment(point,start,end)) < radius-0.00001: unresolved = true
		if unresolved: _stats.unresolved_contacts += 1

func advance_motion(delta: float, root_world_transform: Transform3D, world_velocity: Vector3, quality: int = 0, rig_offsets: Dictionary = {}) -> void:
	var skeleton := _skeleton()
	if skeleton == null or _states.is_empty(): return
	if skeleton.get_bone_count() != _children.size() or skeleton.get_version() != _hierarchy_version:
		reset()
		_states.clear()
		_chains.clear()
		_issues.append("Bone hierarchy changed; reconfigure secondary motion")
		return
	# Defensive for callers with no AnimationTree update; normal callers restore
	# before animation so a newly animated base is never compounded with our pose.
	if _applied: restore_base_pose()
	_stats.quality = clampi(quality,0,3)
	_stats.simulated_bones = 0
	_stats.substeps = 0
	if quality >= 3:
		reset()
		_stats.last_reset = "quality_disabled"
		return
	if not is_finite(delta) or delta <= 0.0 or not _finite_frame(root_world_transform) or not _finite_vector(world_velocity) or not _finite_frame(skeleton.global_transform):
		_stats.rejected_steps += 1
		reset()
		_stats.last_reset = "invalid_input"
		return
	_capture_pose(skeleton)
	var teleport_distance := maxf(3.0,_max_scale(skeleton.global_basis)*3.0)
	if delta > MAX_FRAME_DELTA or (_initialized and root_world_transform.origin.distance_to(_previous_root.origin) > teleport_distance):
		reset()
		_stats.last_reset = "teleport_or_hitch"
	_accumulator += minf(delta,MAX_FRAME_DELTA)
	var interval := 0.0 if quality==0 else 1.0/60.0 if quality==1 else 1.0/30.0
	var simulate := _accumulator+EPS >= interval
	var elapsed := minf(_accumulator,MAX_FRAME_DELTA) if simulate else 0.0
	var acceleration := Vector3.ZERO
	if simulate and _initialized: acceleration = ((world_velocity-_previous_velocity)/maxf(elapsed,EPS)).limit_length(100.0)
	var substeps := mini(MAX_SUBSTEPS,maxi(1,int(ceil(elapsed/MAX_SUBSTEP)))) if simulate else 0
	var step := elapsed/float(substeps) if substeps > 0 else 0.0
	for state in _states:
		var config: Dictionary = state.chain
		var eligible: bool = quality <= int(config.quality_max) and not (quality==2 and int(config.index)%2==1)
		if not eligible:
			state.rotation = Vector3.ZERO
			state.velocity = Vector3.ZERO
			state.offset = Quaternion.IDENTITY
			state.has_previous = false
			continue
		var frame := skeleton.global_transform*_global_pose(skeleton,int(state.bone))
		if not _finite_frame(frame):
			_stats.rejected_steps += 1
			state.rotation = Vector3.ZERO
			state.velocity = Vector3.ZERO
			state.offset = Quaternion.IDENTITY
			state.has_previous = false
			continue
		if simulate:
			var rotation_basis := _proper_rotation(frame.basis)
			if state.has_previous:
				var world_delta := _rotation_vector(rotation_basis.get_rotation_quaternion()*_proper_rotation(state.previous_basis).get_rotation_quaternion().inverse())
				state.rotation -= rotation_basis.inverse()*world_delta*float(config.motion_scale)
			state.previous_basis = rotation_basis
			state.has_previous = true
			var local_force: Vector3 = frame.basis.inverse()*(-acceleration+config.gravity)
			var torque: Vector3 = state.axis.cross(local_force)*float(config.motion_scale)/maxf(float(state.length),0.015)
			for substep in substeps:
				var angular_acceleration: Vector3 = torque-state.rotation*float(config.stiffness)-state.velocity*float(config.damping)
				state.velocity = (state.velocity+angular_acceleration*step).limit_length(18.0)
				state.rotation = (state.rotation+state.velocity*step).limit_length(float(config.max_angle))
			# A pose target is not a spring impulse. Exclude it from stored
			# displacement even when the contact solver projects the result.
			var drive := Vector3.ZERO
			if rig_offsets.has(state.bone):
				var target: Vector3 = rig_offsets[state.bone]
				drive = _global_pose(skeleton,int(state.bone)).basis.orthonormalized().transposed() * target
			state.offset = _quaternion((state.rotation + drive).limit_length(float(config.max_angle)))
			_contacts(skeleton,state,frame,drive)
			_stats.simulated_bones += 1
		# A frequency-skipped frame still receives the last visual offset after
		# restore_base_pose/AnimationTree; it never snaps to rest every other frame.
		_write_offset(skeleton,state)
	if simulate:
		_accumulator = 0.0
		_initialized = true
		_previous_root = root_world_transform
		_previous_velocity = world_velocity
		_stats.substeps = substeps

func diagnostics() -> Dictionary:
	var result := _stats.duplicate(true)
	var maximum := 0.0
	for state in _states: maximum = maxf(maximum,state.rotation.length())
	result["configured"] = _skeleton()!=null and not _states.is_empty()
	result["bones"] = _states.size()
	result["chains"] = _chains.size()
	result["colliders"] = _colliders.size()
	result["maximum_angle"] = maximum
	result["issues"] = _issues.duplicate()
	result["accumulated_seconds"] = _accumulator
	return result

func get_diagnostics() -> Dictionary:
	return diagnostics()
