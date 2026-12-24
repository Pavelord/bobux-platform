extends RefCounted
## Scale is measured from the projected part face, NOT the padded handle.
## The two points can be hundreds of studs apart near a vanishing point.
const Dims := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const MAX_STUDS := 2048.0
const CUBE := AABB(Vector3(-.5,-.5,-.5), Vector3.ONE)

static func permits_locked_selection(host: Node, part: Node) -> bool:
	# Locked suppresses viewport picking and free dragging. A direct, single
	# entry selected via Explorer can still expose its explicit Scale grips.
	if not is_instance_valid(part) or host.current_editor_tool != "scale" or not part is MeshInstance3D or not part.is_in_group("studio_parts"):
		return false
	return host.editor_selection.get_nodes() == [part] and host.selected_block == part

var screen_dir := Vector2.ZERO
var pixels_per_unit := 0.0
var perspective := 0.0

func capture(camera: Camera3D, face: Vector3, outward: Vector3) -> void:
	screen_dir = Vector2.ZERO
	pixels_per_unit = 0.0
	perspective = 0.0
	var depth := (face - camera.global_position).dot(-camera.global_basis.z.normalized())
	if not is_finite(depth) or depth <= camera.near: return
	var ortho := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	perspective = 0.0 if ortho else outward.dot(-camera.global_basis.z.normalized()) / depth
	# Measure the one-dimensional projection in the actual SubViewport. A
	# depth-relative sample avoids subtracting two almost identical pixels.
	var probe := (camera.size if ortho else depth) * 0.125
	var direction := camera.unproject_position(face + outward * probe) - camera.unproject_position(face)
	if not direction.is_finite() or direction.length_squared() < 1e-8: return
	screen_dir = direction.normalized()
	pixels_per_unit = direction.length() * (1.0 / probe + perspective)

func delta(pointer_offset: Vector2, fallback: float) -> float:
	if pixels_per_unit <= 0.0: return fallback
	if not pointer_offset.is_finite(): return 0.0
	var px := pointer_offset.dot(screen_dir)
	if is_zero_approx(px): return 0.0
	# px = movement * pixels_per_unit / (1 + movement * perspective).
	# When the pointer crosses the projected horizon, stay on the original
	# side and saturate at the supported size instead of reversing direction.
	var divisor := pixels_per_unit - px * perspective
	if divisor <= 0.0: return signf(px) * 1.0e12
	return px / divisor

static func clamp_uniform(blocks: Array[Node3D], start_bases: Dictionary, desired: float, stud_scale: float) -> float:
	# A common factor, derived from the original poses, preserves the relative
	# positions of a Shift selection. Stop the entire group at the first limit.
	if not is_finite(desired) or not is_finite(stud_scale) or stud_scale <= 0.0: return 1.0
	var low := 0.01 # Existing Shift gesture floor, not the single-axis floor.
	var high := INF
	for block in blocks:
		var basis: Basis = start_bases.get(block.get_instance_id(), block.global_basis)
		var units := Dims.unit_size(block) if block is MeshInstance3D else Vector3.ONE
		var size := units * basis.get_scale().abs() / stud_scale
		for i in 3:
			if not is_finite(size[i]): return 1.0
			if size[i] <= 0.0: continue
			low = maxf(low, minf(1.0, Dims.MIN_VISUAL_STUDS / size[i]))
			high = minf(high, maxf(1.0, MAX_STUDS / size[i]))
	return 1.0 if high == INF else clampf(desired, low, high)

static func apply(block: Node3D, start: Transform3D, outward: Vector3, amount: float, stud_scale: float) -> float:
	var box: AABB = (block as MeshInstance3D).mesh.get_aabb() if block is MeshInstance3D and block.mesh != null else CUBE
	var local_axis := start.basis.orthonormalized().transposed() * outward
	var axis := local_axis.abs().max_axis_index()
	var vector := start.basis[axis]
	var extent := box.size[axis] * vector.length()
	if not is_finite(extent) or extent <= 0.0 or not is_finite(amount) or not is_finite(stud_scale) or stud_scale <= 0.0: return 0.0
	# Preserve oversize legacy meshes at rest. New growth respects BasePart
	# limits in studs, not raw Godot scale or untransformed mesh coordinates.
	var low := minf(extent, Dims.MIN_VISUAL_STUDS * stud_scale)
	var high := maxf(extent, MAX_STUDS * stud_scale)
	var next := clampf(extent + amount, low, high)
	var pose := start
	if next != extent:
		pose.basis[axis] = vector * (next / extent)
		var pin := box.position[axis] if vector.dot(outward) >= 0.0 else box.end[axis]
		pose.origin = start.origin + (vector - pose.basis[axis]) * pin
	# Recompute from the original pose, including when dragging back to zero.
	block.global_transform = pose
	return next - extent
