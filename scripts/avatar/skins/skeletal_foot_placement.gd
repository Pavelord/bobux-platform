extends RefCounted
## Visual two-bone stance correction, never a replacement for the body's motor.
var _skeleton: Skeleton3D
var _body: Node3D
var _legs: Array[Dictionary] = []
var _last_root := Vector3.ZERO

func configure(skeleton: Skeleton3D, body: Node3D) -> void:
	_skeleton = skeleton
	_body = body
	_last_root = body.global_position
	for side in ["L","R"]:
		var upper := skeleton.find_bone("UpperLeg_"+side)
		var lower := skeleton.find_bone("LowerLeg_"+side)
		var foot := skeleton.find_bone("Foot_"+side)
		if mini(upper,mini(lower,foot)) < 0: continue
		var hip_position := skeleton.get_bone_global_rest(upper).origin
		var knee_position := skeleton.get_bone_global_rest(lower).origin
		var ankle_position := skeleton.get_bone_global_rest(foot).origin
		_legs.append({"upper":upper,"lower":lower,"foot":foot,"a":hip_position.distance_to(knee_position),"b":knee_position.distance_to(ankle_position),"offset":maxf(ankle_position.y,0.0),"up":skeleton.get_bone_global_rest(foot).basis.inverse()*Vector3.UP,"planted":false,"phase":0.0 if side=="L" else 0.5,"target":Vector3.ZERO,"normal":Vector3.UP,"platform":null,"platform_point":Vector3.ZERO})

func reset() -> void:
	for leg in _legs: leg.planted = false

func advance_placement(gait_phase: float, grounded: bool, moving: bool, quality: int) -> void:
	if _skeleton == null or not is_instance_valid(_body): return
	var height := 5.2012*float(_body.world_stud_scale)
	if _body.global_position.distance_to(_last_root) > height*1.3: reset()
	_last_root = _body.global_position
	if not grounded or quality >= 2:
		reset()
		return
	for leg in _legs:
		var phase := fposmod(gait_phase+float(leg.phase),1.0)
		var stance := not moving or phase < 0.51
		if not stance:
			leg.planted = false
			continue
		var animated_foot := _skeleton.get_bone_global_pose(int(leg.foot))
		var animated_world := _skeleton.to_global(animated_foot.origin)
		if not leg.planted:
			var query := PhysicsRayQueryParameters3D.create(animated_world+Vector3.UP*height*0.10,animated_world-Vector3.UP*height*0.20,1|4|32)
			if _body is CollisionObject3D: query.exclude = [(_body as CollisionObject3D).get_rid()]
			var hit := _body.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty(): continue
			var scale_y := _skeleton.global_basis.y.length()
			leg.target = hit.position+hit.normal*float(leg.offset)*scale_y
			leg.normal = hit.normal
			leg.platform = weakref(hit.collider) if hit.collider is Node3D else null
			if leg.platform != null: leg.platform_point = hit.collider.to_local(leg.target)
			leg.planted = true
		if leg.platform is WeakRef:
			var platform: Variant = leg.platform.get_ref()
			if not is_instance_valid(platform):
				leg.planted = false
				continue
			leg.target = platform.to_global(leg.platform_point)
		var hip := _skeleton.get_bone_global_pose(int(leg.upper)).origin
		var target := _skeleton.to_local(leg.target)
		var max_reach: float = float(leg.a)+float(leg.b)
		var distance := hip.distance_to(target)
		# Release gracefully before the leg would stretch or hyperextend.
		var reach_weight := clampf((max_reach*1.08-distance)/(max_reach*0.08),0.0,1.0)
		if reach_weight <= 0.001:
			leg.planted = false
			continue
		target = animated_foot.origin.lerp(target,reach_weight)
		_solve_leg(leg,target)
		var normal := (_skeleton.global_basis.transposed()*Vector3(leg.normal)).normalized()
		var up := (animated_foot.basis*Vector3(leg.up)).normalized()
		var foot_basis := Basis(Quaternion(up,normal))*animated_foot.basis
		_set_basis(int(leg.foot),foot_basis)

func _solve_leg(leg: Dictionary, target: Vector3) -> void:
	var upper: int = leg.upper
	var lower: int = leg.lower
	var foot: int = leg.foot
	var hip := _skeleton.get_bone_global_pose(upper).origin
	var a: float = leg.a
	var b: float = leg.b
	var offset := target-hip
	var distance := clampf(offset.length(),absf(a-b)+0.0001,(a+b)*0.995)
	if offset.length_squared() < 0.000001: return
	var direction := offset.normalized()
	var pole := Vector3.BACK-direction*Vector3.BACK.dot(direction)
	if pole.length_squared() < 0.001: pole = Vector3.UP-direction*Vector3.UP.dot(direction)
	pole = pole.normalized()
	var cosine := clampf((a*a+distance*distance-b*b)/(2.0*a*distance),-1.0,1.0)
	var knee := hip+direction*(a*cosine)+pole*(a*sqrt(maxf(0.0,1.0-cosine*cosine)))
	_rotate_segment(upper,lower,knee-hip)
	var current_knee := _skeleton.get_bone_global_pose(lower).origin
	_rotate_segment(lower,foot,target-current_knee)

func _rotate_segment(bone: int, child: int, target_direction: Vector3) -> void:
	var pose := _skeleton.get_bone_global_pose(bone)
	var direction := _skeleton.get_bone_global_pose(child).origin-pose.origin
	if direction.length_squared() < 0.000001 or target_direction.length_squared() < 0.000001: return
	_set_basis(bone,Basis(Quaternion(direction.normalized(),target_direction.normalized()))*pose.basis)

func _set_basis(index: int, desired: Basis) -> void:
	var parent := _skeleton.get_bone_parent(index)
	var parent_basis := _skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	# Godot 4 poses already contain the rest transform (unlike Godot 3).
	_skeleton.set_bone_pose_rotation(index,(parent_basis.inverse()*desired).orthonormalized().get_rotation_quaternion())

func diagnostics() -> Dictionary:
	var planted := 0
	for leg in _legs:
		if leg.planted: planted += 1
	return {"legs":_legs.size(),"planted":planted,"visual_only":true}
