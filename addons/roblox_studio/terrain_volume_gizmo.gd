@tool
extends RefCounted

## Terrain-only projection and drag math. All points are in local Godot units,
## not Roblox studs, and no helper is inside the saved Workspace or ray masks.
const AxisArrows := preload("res://addons/roblox_studio/terrain_axis_arrows.gd")
const Box := preload("res://addons/roblox_studio/terrain_region.gd")
const AXES := [Color("#fd6464"),Color("#76c451"),Color("#4092ed")]
const EPS := 0.00001
var _root: MeshInstance3D
var _dots: Array[MeshInstance3D] = []
var _down := Vector2.ZERO
var _low := Vector3.ZERO
var _high := Vector3.ZERO
var _first := Vector3.ZERO
var _drag := -1
var _offset := 0.0
var _per_pixel := 1.0
var _pose := Basis.IDENTITY
var _axes: AxisArrows
var _axis_origin := Vector2.ZERO
const MOVE_OFFSET := 7


func remove() -> void:
	if is_instance_valid(_axes):
		_axes.hide()
	_axes = null
	if is_instance_valid(_root):
		_root.hide()
		_root.queue_free()
	_root = null
	_dots.clear()
	_drag = -1


func _create(parent: Node) -> void:
	_root = Box.make_outline(parent)
	var volume := MeshInstance3D.new()
	volume.name = "Ghost"
	var fill := BoxMesh.new()
	fill.size = Vector3.ONE
	volume.mesh = fill
	volume.position = Vector3.ONE * 0.5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.albedo_color = Color(0.17,0.62,1.0,0.085)
	volume.material_override = material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(volume)
	var shape := SphereMesh.new()
	shape.radial_segments = 12
	shape.rings = 6
	for i in 7:
		var dot := MeshInstance3D.new()
		dot.name = "Face" + str(i) if i < 6 else "Center"
		dot.mesh = shape
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.set_meta("bobux_editor_only", true)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = AXES[i >> 1] if i < 6 else Color.WHITE
		mat.no_depth_test = true
		mat.render_priority = 5
		dot.material_override = mat
		_root.add_child(dot)
		dot.top_level = true
		_dots.append(dot)


func _screen_size(camera: Camera3D, world: Vector3) -> float:
	var pixel := camera.unproject_position(world)
	var depth := maxf(camera.near, (world - camera.global_position).dot(-camera.global_basis.z))
	return maxf(EPS, camera.project_position(pixel + Vector2.RIGHT, depth).distance_to(camera.project_position(pixel, depth)))


func draw(camera: Camera3D, parent: Node, anchor: Node3D, center: Vector3, size: Vector3,
		pose: Basis = Basis.IDENTITY) -> void:
	if is_instance_valid(_root) and _root.get_parent() != parent:
		remove()
	if not is_instance_valid(_root):
		_create(parent)
	_root.global_transform = anchor.global_transform * Transform3D(pose * Basis.from_scale(size), center - pose * (size * 0.5))
	for i in _dots.size():
		var pos := center
		if i < 6:
			pos += pose[i >> 1] * size[i >> 1] * (-0.5 if i % 2 == 0 else 0.5)
		var world := anchor.to_global(pos)
		var dot := _dots[i]
		dot.visible = not camera.is_position_behind(world)
		if dot.visible:
			var scale := _screen_size(camera, world) * (10.0 if i == 6 else 14.0)
			dot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * scale), world)


func draw_arrows(camera: Camera3D, anchor: Node3D, center: Vector3, pose: Basis, rings: Array) -> void:
	if not is_instance_valid(_axes) or _axes.get_parent()!=_root:
		_axes = AxisArrows.new()
		_axes.name = "TerrainAxisArrows"
		_root.add_child(_axes)
	var world := anchor.to_global(center)
	_axes.project(camera, world, anchor.global_basis.orthonormalized()*pose,
			_screen_size(camera,world), _dots, rings, _drag-MOVE_OFFSET)


func begin_axis(camera: Camera3D, anchor: Node3D, pixel: Vector2) -> bool:
	if _drag >= 0 or not is_instance_valid(_axes): return false
	var face := _axes.hit(pixel)
	if face<0: return false
	_drag = MOVE_OFFSET+face
	_first = (_low+_high)*0.5
	var pivot := anchor.to_global(_first)
	_axis_origin = camera.unproject_position(pivot)
	_per_pixel = _screen_size(camera,pivot)
	_offset = _distance(camera,anchor,_axis_origin,face>>1)
	return true


func _distance(camera: Camera3D, anchor: Node3D, pixel: Vector2, axis: int) -> float:
	# Closest point between a camera ray and the axis through a face.
	var basis := anchor.global_basis * _pose[axis]
	var dir := camera.project_ray_normal(pixel)
	var delta := camera.project_ray_origin(pixel) - anchor.to_global(_first)
	var cosine := basis.normalized().dot(dir)
	var denom := 1.0 - cosine * cosine
	if denom < 0.002:
		return (_down.y - pixel.y) * _per_pixel
	return (basis.normalized().dot(delta) - cosine * delta.dot(dir)) / (denom * basis.length())


func begin(camera: Camera3D, anchor: Node3D, pixel: Vector2, point: Vector3, center: Vector3, size: Vector3,
		pose: Basis = Basis.IDENTITY) -> void:
	_pose = pose
	_low = center - size * 0.5
	_high = center + size * 0.5
	_first = point
	_down = pixel
	_drag = -1
	var distance := 14.0
	for i in _dots.size():
		var dot := _dots[i]
		if not dot.visible:
			continue
		var d := camera.unproject_position(dot.global_position).distance_to(pixel)
		if d <= distance:
			distance = d
			_drag = i
	if _drag in [0, 1, 2, 3, 4, 5]:
		_first = anchor.to_local(_dots[_drag].global_position)
		_per_pixel = _screen_size(camera, _dots[_drag].global_position)
		_offset = _distance(camera, anchor, pixel, _drag >> 1)
	if _drag == 6:
		_first = center


func bounds(camera: Camera3D, anchor: Node3D, pixel: Vector2, point: Vector3, step: float, snap: bool,
		symmetric: bool = false, proportional: bool = false) -> AABB:
	var size := _high - _low
	var center := (_high + _low) * 0.5
	if _drag >= MOVE_OFFSET:
		# The screen handle is intentionally away from the pivot. Translate
		# the ray through the pivot to avoid perspective amplification.
		var axis := (_drag-MOVE_OFFSET)>>1
		var offset := _distance(camera,anchor,_axis_origin+(pixel-_down),axis) - _offset
		center += _pose[axis] * (snappedf(offset,step) if snap else offset)
	elif _drag == 6:
		# Move on a fixed horizontal plane even when crossing a raised bank.
		var n := anchor.global_basis.y.normalized()
		var plane := Plane(n, n.dot(anchor.to_global(_first)))
		var hit: Variant = plane.intersects_ray(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel))
		if hit is Vector3:
			center = anchor.to_local(hit)
	elif _drag >= 0:
		var axis := _drag >> 1
		var motion := _distance(camera, anchor, pixel, axis) - _offset
		var sign_axis := 1.0 if _drag % 2 == 1 else -1.0
		var old := size[axis]
		if symmetric or proportional:
			size = _scaled(size,axis,motion * sign_axis,step,snap,symmetric,proportional)
		else:
			# Keep ordinary single-face drags verbatim.
			var width := clampf(old + motion * sign_axis, step, step * Box.LIMIT[axis])
			if snap:
				width = snappedf(width, step)
			size[axis] = width
		if not symmetric:
			center += _pose[axis] * (size[axis] - old) * sign_axis * 0.5
	else:
		var first := (_first / step).floor()
		var current := (point / step).floor()
		center.y = first.y * step + size.y * 0.5
		if pixel.distance_to(_down) < 3.0:
			center.x = first.x * step
			center.z = first.z * step
		else:
			for i in [0,2]:
				var span := clampf(current[i] - first[i], 1 - Box.LIMIT[i], Box.LIMIT[i] - 1)
				size[i] = (absf(span) + 1.0) * step
				center[i] = (first[i] + minf(0,span)) * step + size[i] * 0.5
	return AABB(center - size * 0.5, size)


# Ctrl mirrors each movement about the original pivot. Shift multiplies
# original dimensions, so switching chords mid-gesture never accumulates
# rounding or drift. Clamp against *all* changing axes before snapping.
static func _scaled(size: Vector3, axis: int, delta: float, step: float, snap: bool,
		symmetric: bool, proportional: bool) -> Vector3:
	var start := size[axis]
	var target := start + delta * (2.0 if symmetric else 1.0)
	var minimum := step
	var maximum := step * Box.LIMIT[axis]
	if proportional:
		for i in 3:
			minimum = maxf(minimum,start * step / size[i])
			maximum = minf(maximum,start * step * Box.LIMIT[i] / size[i])
	target = clampf(target,minimum,maximum)
	if snap:
		target = _fit_grid(start,target,minimum,maximum,step,symmetric)
	if proportional:
		var ratio := target/start
		for i in 3:
			if i == axis: continue
			var value := ratio * size[i]
			size[i] = _fit_grid(size[i],value,step,step*Box.LIMIT[i],step,symmetric) if snap else value
	size[axis] = target
	return size


static func _fit_grid(start: float, wanted: float, minimum: float, maximum: float, step: float, centered: bool) -> float:
	# Symmetric face movements change size in *pairs* of cells. Preserve
	# odd widths and half-cell centers, even at either hard size limit.
	var quantum := step * (2.0 if centered else 1.0)
	var lo := ceilf((minimum-start)/quantum-EPS)
	var hi := floorf((maximum-start)/quantum+EPS)
	return start + quantum * clampf(roundf((wanted-start)/quantum),lo,hi)
