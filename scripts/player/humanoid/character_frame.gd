extends RefCounted
## Pure character-frame mathematics used by explicit root-CFrame writes.
##
## A body's geometric forward is local +Z in the Godot backend. World directions
## enter this module directly; camera/input, AutoRotate, climbing policy, network
## ownership and animation do not belong here. All transforms are full affine
## frames in one common unit/coordinate system, including root_in_body.
##
## EXACT solves the entire requested root basis, allowing body stretch to change.
## EXACT_PRESERVE_STRETCH rejects that solve if the body metric/handedness changes.
## POSE_PRESERVE_STRETCH solves root origin and polar orientation exactly while
## preserving the body's right stretch, including shear. It intentionally cannot
## promise the requested root's scale/shear as well. Nothing silently normalizes
## an authored body/root frame or writes Node3D rotation/scale properties.
## LEGACY_API_POSE_PRESERVE_METRIC instead matches the existing CFrame getter's
## Gram-Schmidt orientation. It preserves the complete body metric while making
## orthonormalized(actual_root_basis) equal orthonormalized(requested_basis).
## It permits a legacy reflected CFrame and reports that handedness change;
## metric preservation is distinct from the stricter stretch/handedness policy.

const EXACT: StringName = &"exact"
const EXACT_PRESERVE_STRETCH: StringName = &"exact_preserve_stretch"
const POSE_PRESERVE_STRETCH: StringName = &"pose_preserve_stretch"
const LEGACY_API_POSE_PRESERVE_METRIC: StringName = &"legacy_api_pose_preserve_metric"

# Numerical safety tolerances, not measured movement or attachment parameters.
const AXIS_EPSILON := 1.0e-8
const HEADING_PROJECTION_EPSILON := 1.0e-6
const MATRIX_TOLERANCE := 2.0e-5
const POLAR_ITERATIONS := 64


static func frame_error(frame: Transform3D) -> String:
	if not frame.origin.is_finite():
		return "nonfinite_origin"
	return basis_error(frame.basis)


static func basis_error(value: Basis) -> String:
	if not value.x.is_finite() or not value.y.is_finite() or not value.z.is_finite():
		return "nonfinite_basis"
	var lengths := Vector3(value.x.length(), value.y.length(), value.z.length())
	if not lengths.is_finite():
		return "unrepresentable_axis_length"
	if minf(lengths.x, minf(lengths.y, lengths.z)) <= AXIS_EPSILON:
		return "degenerate_axis"
	# Normalize columns before the determinant check to avoid scale-dependent
	# singularity decisions. Do not require an orthogonal or unit-sized frame.
	var directions := Basis(value.x / lengths.x, value.y / lengths.y, value.z / lengths.z)
	if absf(directions.determinant()) <= AXIS_EPSILON:
		return "singular_basis"
	return ""


static func mirror_direction_axes(value: Vector3) -> Vector3:
	return Vector3(value.x, value.y, -value.z)


static func mirror_basis_axes(value: Basis) -> Basis:
	# M * B * M, M = diag(1, 1, -1); applying it twice is an identity.
	return Basis(
		mirror_direction_axes(value.x),
		mirror_direction_axes(value.y),
		-mirror_direction_axes(value.z)
	)


static func mirror_frame_axes(value: Transform3D) -> Transform3D:
	# Axis conversion only: callers own Workspace origin and stud-unit conversion.
	# Keep the complete affine basis here; this is not a Roblox CFrame constructor.
	return Transform3D(mirror_basis_axes(value.basis), mirror_direction_axes(value.origin))


static func root_forward_godot(root_world: Transform3D) -> Vector3:
	return root_world.basis.z.normalized() if frame_error(root_world).is_empty() else Vector3.ZERO


static func legacy_api_look_godot(root_world: Transform3D) -> Vector3:
	if not frame_error(root_world).is_empty():
		return Vector3.ZERO
	# The current Lua bridge orthonormalizes BEFORE mirroring, then CFrame's
	# LookVector is -Z. Map that API direction back into the Godot axes.
	# Under shear it can differ from normalized geometric +Z. Preserve this
	# distinction until the separate CFrame/camera API contract is reviewed.
	var api_basis := mirror_basis_axes(root_world.basis.orthonormalized())
	return mirror_direction_axes(-api_basis.z).normalized()


static func polar_factors(value: Basis) -> Dictionary:
	var invalid := basis_error(value)
	if not invalid.is_empty():
		return _failure(invalid)
	var magnitude := _basis_magnitude(value)
	var rotation := _basis_scaled(value, 1.0 / magnitude)
	var converged := false
	for _iteration in range(POLAR_ITERATIONS):
		var inverse_transpose := rotation.inverse().transposed()
		if not basis_error(inverse_transpose).is_empty():
			return _failure("unstable_polar_inverse")
		var next := _basis_average(rotation, inverse_transpose)
		if _basis_max_delta(rotation, next) <= MATRIX_TOLERANCE * 0.1:
			rotation = next
			converged = true
			break
		rotation = next
	if not converged or not bases_close(rotation.transposed() * rotation, Basis.IDENTITY):
		return _failure("polar_not_converged")
	var raw_stretch := rotation.transposed() * value
	var stretch := _basis_average(raw_stretch, raw_stretch.transposed())
	if not bases_close(rotation * stretch, value):
		return _failure("polar_reconstruction_failed")
	return {"ok": true, "rotation": rotation, "stretch": stretch}


static func solve_root_frame(body_world: Transform3D, root_in_body: Transform3D,
		requested_root_world: Transform3D, policy: StringName) -> Dictionary:
	for named: Dictionary in [
		{"name": "body", "frame": body_world},
		{"name": "root_in_body", "frame": root_in_body},
		{"name": "requested_root", "frame": requested_root_world},
	]:
		var invalid := frame_error(named.frame)
		if not invalid.is_empty():
			return _failure(str(named.name) + ":" + invalid)
	if policy not in [EXACT, EXACT_PRESERVE_STRETCH, POSE_PRESERVE_STRETCH, LEGACY_API_POSE_PRESERVE_METRIC]:
		return _failure("unknown_scale_policy")

	var solved_body: Transform3D
	if policy == EXACT or policy == EXACT_PRESERVE_STRETCH:
		solved_body = requested_root_world * root_in_body.affine_inverse()
	elif policy == LEGACY_API_POSE_PRESERVE_METRIC:
		# Gram-Schmidt is equivariant under a left orthogonal rotation. Rotate
		# the existing complete body basis rather than rebuilding its axes or
		# decomposing/reapplying scale: authored nonuniform scale/shear survives.
		var current_root_basis := body_world.basis * root_in_body.basis
		if not basis_error(current_root_basis).is_empty():
			return _failure("composed_root_invalid")
		var current_api_basis := current_root_basis.orthonormalized()
		var requested_api_basis := requested_root_world.basis.orthonormalized()
		var body_rotation := requested_api_basis * current_api_basis.transposed()
		var solved_basis := body_rotation * body_world.basis
		solved_body = Transform3D(solved_basis,
			requested_root_world.origin - solved_basis * root_in_body.origin)
	else:
		# polar(R * S * L) = R * polar(S * L) for orthogonal R. This includes
		# a rotated local root under a nonuniform/scaled/sheared body, where
		# requested_root_rotation * inverse(local_root_rotation) is insufficient.
		if _handedness(body_world.basis * root_in_body.basis) != _handedness(requested_root_world.basis):
			return _failure("requested_pose_changes_handedness")
		var body_polar := polar_factors(body_world.basis)
		var requested_polar := polar_factors(requested_root_world.basis)
		if not body_polar.ok or not requested_polar.ok:
			return _failure("invalid_pose_polar_factors")
		var stretch: Basis = body_polar.stretch
		var combined_polar := polar_factors(stretch * root_in_body.basis)
		if not combined_polar.ok:
			return _failure("invalid_combined_root_polar_factors")
		var body_rotation: Basis = requested_polar.rotation * combined_polar.rotation.transposed()
		var solved_basis := body_rotation * stretch
		solved_body = Transform3D(solved_basis,
			requested_root_world.origin - solved_basis * root_in_body.origin)

	var solved_error := frame_error(solved_body)
	if not solved_error.is_empty():
		return _failure("solved_body:" + solved_error)
	var stretch_preserved := body_stretch_preserved(body_world.basis, solved_body.basis)
	if policy == EXACT_PRESERVE_STRETCH and not stretch_preserved:
		return _failure("exact_request_changes_body_stretch")
	if policy == POSE_PRESERVE_STRETCH and not stretch_preserved:
		return _failure("pose_solver_stretch_drift")
	var metric_preserved := bases_close(body_world.basis.transposed() * body_world.basis,
		solved_body.basis.transposed() * solved_body.basis)
	if policy == LEGACY_API_POSE_PRESERVE_METRIC and not metric_preserved:
		return _failure("api_pose_solver_metric_drift")
	var actual_root := solved_body * root_in_body
	if not frame_error(actual_root).is_empty():
		return _failure("composed_root_invalid")
	if actual_root.origin.distance_to(requested_root_world.origin) > MATRIX_TOLERANCE * maxf(1.0, requested_root_world.origin.length()):
		return _failure("root_origin_solve_drift")
	if policy in [EXACT, EXACT_PRESERVE_STRETCH] and not bases_close(actual_root.basis, requested_root_world.basis):
		return _failure("exact_root_basis_solve_drift")
	if policy == POSE_PRESERVE_STRETCH:
		var actual_polar := polar_factors(actual_root.basis)
		var target_polar := polar_factors(requested_root_world.basis)
		if not actual_polar.ok or not target_polar.ok or not bases_close(actual_polar.rotation, target_polar.rotation):
			return _failure("root_pose_solve_drift")
	if policy == LEGACY_API_POSE_PRESERVE_METRIC and not bases_close(
			actual_root.basis.orthonormalized(), requested_root_world.basis.orthonormalized()):
		return _failure("root_api_pose_solve_drift")
	return {
		"ok": true, "policy": policy, "body_world": solved_body,
		"root_world": actual_root, "stretch_preserved": stretch_preserved,
		"metric_preserved": metric_preserved,
		"handedness_changed": _handedness(body_world.basis) != _handedness(solved_body.basis),
		"requested_basis_exact": bases_close(actual_root.basis, requested_root_world.basis),
	}


static func turn_body_heading(body_world: Transform3D, root_in_body: Transform3D,
		target_world: Vector3, max_angle: float) -> Dictionary:
	for frame: Transform3D in [body_world, root_in_body]:
		var invalid := frame_error(frame)
		if not invalid.is_empty():
			return _failure(invalid)
	if not target_world.is_finite() or not is_finite(max_angle) or max_angle < 0.0:
		return _failure("invalid_heading_request")
	var root_world := body_world * root_in_body
	if not frame_error(root_world).is_empty():
		return _failure("composed_root_invalid")
	var current := root_world.basis.z
	current.y = 0.0
	var target := Vector3(target_world.x, 0.0, target_world.z)
	if not is_finite(target.length()):
		return _failure("unrepresentable_heading_target")
	if current.length() <= root_world.basis.z.length() * HEADING_PROJECTION_EPSILON:
		return _unchanged_heading(body_world, root_world, "vertical_root_forward")
	if target.length_squared() <= AXIS_EPSILON * AXIS_EPSILON:
		return _unchanged_heading(body_world, root_world, "no_horizontal_target")
	current = current.normalized()
	target = target.normalized()
	var requested_angle := atan2(current.cross(target).dot(Vector3.UP), current.dot(target))
	var angle := clampf(requested_angle, -max_angle, max_angle)
	var solved_basis := Basis(Vector3.UP, angle) * body_world.basis
	# Turn about the actual root origin, not the model's possibly offset origin.
	var solved_body := Transform3D(solved_basis,
		root_world.origin - solved_basis * root_in_body.origin)
	if not frame_error(solved_body).is_empty():
		return _failure("heading_result_invalid")
	return {
		"ok": true, "outcome": "turned", "body_world": solved_body,
		"root_world": solved_body * root_in_body, "signed_angle": angle,
		"requested_angle": requested_angle, "changed": angle != 0.0,
	}


static func child_local_preserving_world(new_parent_world: Transform3D,
		preserved_child_world: Transform3D) -> Dictionary:
	# Explicit opt-in camera/pivot compensation. No node mutation or ownership
	# inference: preserve the chosen pivot OR a Scriptable Camera3D's saved frame
	# at its actual immediate parent. Assign the complete returned local frame.
	for frame: Transform3D in [new_parent_world, preserved_child_world]:
		var invalid := frame_error(frame)
		if not invalid.is_empty():
			return _failure(invalid)
	var child_local := new_parent_world.affine_inverse() * preserved_child_world
	if not frame_error(child_local).is_empty():
		return _failure("camera_compensation_invalid")
	return {"ok": true, "child_local": child_local}


static func body_stretch_preserved(before: Basis, after: Basis) -> bool:
	return (_handedness(before) == _handedness(after)
		and bases_close(before.transposed() * before, after.transposed() * after))


static func bases_close(left: Basis, right: Basis, tolerance: float = MATRIX_TOLERANCE) -> bool:
	if not left.x.is_finite() or not left.y.is_finite() or not left.z.is_finite():
		return false
	if not right.x.is_finite() or not right.y.is_finite() or not right.z.is_finite():
		return false
	return _basis_max_delta(left, right) <= tolerance * maxf(1.0, maxf(_basis_magnitude(left), _basis_magnitude(right)))


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}


static func _unchanged_heading(body: Transform3D, root_frame: Transform3D, reason: String) -> Dictionary:
	return {"ok": true, "outcome": reason, "changed": false, "body_world": body,
		"root_world": root_frame, "signed_angle": 0.0, "requested_angle": 0.0}


static func _handedness(value: Basis) -> int:
	return -1 if value.determinant() < 0.0 else 1


static func _basis_magnitude(value: Basis) -> float:
	return maxf(value.x.length(), maxf(value.y.length(), value.z.length()))


static func _basis_max_delta(left: Basis, right: Basis) -> float:
	return maxf(left.x.distance_to(right.x), maxf(left.y.distance_to(right.y), left.z.distance_to(right.z)))


static func _basis_scaled(value: Basis, scalar: float) -> Basis:
	return Basis(value.x * scalar, value.y * scalar, value.z * scalar)


static func _basis_average(left: Basis, right: Basis) -> Basis:
	return Basis((left.x + right.x) * 0.5, (left.y + right.y) * 0.5, (left.z + right.z) * 0.5)
