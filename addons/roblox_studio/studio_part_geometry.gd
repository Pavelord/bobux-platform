extends RefCounted
## Editor-only geometry. All rays/transforms here use Godot world units, not studs.
## Runtime Instance.new, imported meshes, and saved prefab geometry keep their own defaults.

const Cylinder = preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const MIRROR_Z := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
const SHAPES := {"Sphere": 0, "Box": 1, "Cylinder": 2, "Wedge": 3, "CornerWedge": 4}
# Home > Part, measured in an empty Studio place. Instance.new("Part") differs.
const TOOLBAR_SIZE := {
	"Box": Vector3(4, 1, 2), "Sphere": Vector3(4, 4, 4), "Wedge": Vector3(1, 2, 2),
	"CornerWedge": Vector3(2, 2, 2), "Cylinder": Vector3(2, 2, 2),
}


static func rotation(degrees: Vector3) -> Basis:
	return MIRROR_Z * Basis.from_euler(degrees * (PI / 180.0), EULER_ORDER_YXZ) * MIRROR_Z


static func orientation(part: Node3D) -> Vector3:
	var basis := part.global_basis if part.is_inside_tree() else part.basis
	return (MIRROR_Z * basis.orthonormalized() * MIRROR_Z).get_euler(EULER_ORDER_YXZ) * (180.0 / PI)


static func default_basis(host: Node, shape: String) -> Basis:
	var axes := Basis.IDENTITY
	if shape == "Cylinder":
		# The Roblox cylinder's length is local X; Home inserts it standing up.
		axes = rotation(Vector3(0, 90, 90))
	if TOOLBAR_SIZE.has(shape):
		var studs: Vector3 = TOOLBAR_SIZE[shape]
		return axes.scaled_local(studs * float(host._get_workspace_stud_scale()))
	return axes.scaled_local(host._get_default_block_scale(shape))


static func set_shape(part: MeshInstance3D, shape: String) -> void:
	var props: Dictionary = part.get_meta("roblox_properties", {}).duplicate(false)
	if SHAPES.has(shape) and part.get_meta("roblox_class", "Part") == "Part":
		props["Shape"] = SHAPES[shape]
		part.set_meta("Shape", SHAPES[shape])
		if shape == "Cylinder":
			Cylinder.apply_mesh(part)
		elif shape == "Sphere" and part.mesh is SphereMesh:
			# Default even ring count omits the equator. Its AABB is then
			# 3.99547 rather than 4 studs, unlike its exact physics sphere.
			(part.mesh as SphereMesh).rings = 31
	else:
		props.erase("Shape")
		part.remove_meta("Shape")
	props.erase("shape")
	part.set_meta("roblox_properties", props)


# Maximum dot product in a direction, relative to the shape's center. Accepts
# unnormalized directions so a scaled/rotated transform can be applied exactly.
static func support(shape: String, basis: Basis, direction: Vector3) -> float:
	var d := basis.transposed() * direction
	var half := d.abs() * 0.5
	match shape:
		"Sphere":
			return half.length()
		"Cylinder":
			return half.x + Vector2(half.y, half.z).length()
		"Cone":
			return maxf(d.y * 0.5, Vector2(half.x, half.z).length() - d.y * 0.5)
		"Wedge", "WedgePart":
			# Mirrored mesh: bottom rectangle and a top edge at local -Z.
			return half.x + maxf(half.z - d.y * 0.5, (d.y - d.z) * 0.5)
		"CornerWedge", "CornerWedgePart":
			return maxf(half.x + half.z - d.y * 0.5, (-d.x + d.y + d.z) * 0.5)
	return half.x + half.y + half.z


static func focus_distance(camera: Camera3D, bounds_size: Vector3) -> float:
	var distance := clampf(bounds_size.length() * 1.35, 8.0, 160.0)
	# The old 160-unit cap could leave the camera inside a large selection,
	# hiding the opposite grips. Fit its sphere to the tighter view angle,
	# without changing framing for existing small-model workflows.
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		var viewport_size := camera.get_viewport().get_visible_rect().size
		if viewport_size.x > 0.0 and viewport_size.y > 0.0:
			var aspect := viewport_size.x / viewport_size.y
			var narrow := minf(1.0, aspect if camera.keep_aspect == Camera3D.KEEP_HEIGHT else 1.0 / aspect)
			var half_angle := atan(tan(deg_to_rad(camera.fov) * 0.5) * narrow)
			var radius := bounds_size.length() * 0.5
			var fit := radius / maxf(sin(half_angle), 0.0001)
			if fit > 160.0:
				distance = maxf(distance, minf(fit, camera.far - radius - camera.near))
	return distance


static func snap_step(host: Node) -> float:
	var enabled: bool = not is_instance_valid(host.snap_enabled_check) or host.snap_enabled_check.button_pressed
	# Hold Shift to invert the displayed snap setting without changing it.
	if enabled == Input.is_key_pressed(KEY_SHIFT):
		return 0.0
	var studs := float(host.snap_step_spin.value) if is_instance_valid(host.snap_step_spin) else 1.0
	return maxf(0.001, studs * float(host._get_workspace_stud_scale()))


# Snap only the two tangential coordinates. Solve the remaining coordinate
# against the actual face plane, including slopes and fractional pad heights.
static func on_face(point: Vector3, normal: Vector3, offset: float, step: float) -> Vector3:
	if normal.is_zero_approx():
		normal = Vector3.UP
	var n := normal.normalized()
	var center := point + n * offset
	if step <= 0.0:
		return center
	var axis := n.abs().max_axis_index()
	var snapped := center.snapped(Vector3.ONE * step)
	snapped[axis] += (offset - (snapped - point).dot(n)) / n[axis]
	return snapped


static func surface(host: Node, centered: bool, distance: float = 10.0, event_pixel: Variant = null) -> Dictionary:
	var camera := host.camera as Camera3D
	if camera == null or camera.get_viewport() == null:
		return {"position": Vector3.ZERO, "normal": Vector3.UP}
	# Input handlers have already mapped the click/touch into the SubViewport.
	# Re-reading the OS cursor here can override it with a different position.
	var pixel := Vector2(camera.get_viewport().size) * 0.5
	if not centered:
		pixel = event_pixel if event_pixel is Vector2 else host._get_studio_mouse_position()
	var hit: Dictionary = host._get_ray_intersection(host.SELECTION_RAY_MASK, pixel)
	if hit.has("position"):
		return hit
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel).normalized()
	# Without a physical floor, use the construction plane if it is in range.
	if direction.y < -0.00001 and origin.y >= 0.0:
		var depth := -origin.y / direction.y
		if depth <= host.ray_length:
			return {"position": origin + direction * depth, "normal": Vector3.UP}
	return {"position": origin + direction * distance, "normal": Vector3.ZERO}


static func drop_position(host: Node, hit: Dictionary, shape: String = "") -> Vector3:
	var normal: Vector3 = hit.normal
	var step := snap_step(host)
	if normal.is_zero_approx():
		var free_center: Vector3 = hit.position
		return free_center.snapped(Vector3.ONE * step) if step > 0 else free_center
	var offset := 0.0
	if not shape.is_empty():
		offset = support(shape, default_basis(host, shape), -normal.normalized())
	return on_face(hit.position, normal, offset, step)


# A second Home insert with a stationary camera stays in the same column;
# repeatedly intersecting the front of the last part would walk toward the eye.
# Only reuse an unchanged, still-selected part from this exact viewport.
static func remember_column(host: Node, part: MeshInstance3D) -> void:
	var camera := host.camera as Camera3D
	if camera == null or camera.get_viewport() == null:
		return
	host.set_meta("studio_insert_column", {
		"part": weakref(part), "transform": part.global_transform, "mesh": part.mesh.get_instance_id(),
		"camera": camera.global_transform, "projection": camera.projection, "fov": camera.fov,
		"offset": Vector2(camera.h_offset, camera.v_offset), "step": snap_step(host),
	})


static func column_position(host: Node, shape: String) -> Variant:
	var camera := host.camera as Camera3D
	var last: Dictionary = host.get_meta("studio_insert_column", {})
	if last.is_empty() or camera == null or camera.get_viewport() == null:
		return null
	var part := last.part.get_ref() as MeshInstance3D
	if not is_instance_valid(part) or not part.is_inside_tree() or part.mesh == null:
		return null
	if host.editor_selection.get_nodes() != [part] or not part.global_transform.is_equal_approx(last.transform) or part.mesh.get_instance_id() != last.mesh:
		return null
	# Opening the Properties dock can change the aspect ratio without moving
	# the camera or its center ray; do not throw away the column in that case.
	if not camera.global_transform.is_equal_approx(last.camera) or camera.projection != last.projection or camera.fov != last.fov:
		return null
	if Vector2(camera.h_offset, camera.v_offset) != last.offset or snap_step(host) != last.step:
		return null
	var previous := str(part.get_meta("shape_type", "Box"))
	var next_basis := default_basis(host, shape)
	var rise := support(previous, part.global_basis, Vector3.UP) + support(shape, next_basis, Vector3.DOWN)
	if previous in ["CornerWedge", "Wedge"] or shape in ["Sphere", "Cylinder"]:
		# A curved base may clear the high corner. Find the smallest vertical
		# separation over upward separating planes (y = 1 fixes the scale).
		var plane := Vector3.UP
		var stride := 1.0
		for _pass in 11:
			var start := plane
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					var normal := start + Vector3(dx, 0, dz) * stride
					var separation := support(previous, part.global_basis, normal) + support(shape, next_basis, -normal)
					if separation < rise:
						rise = separation
						plane = normal
			stride *= 0.5
	return part.global_position + Vector3.UP * rise
