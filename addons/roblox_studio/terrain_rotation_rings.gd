@tool
extends RefCounted
## Rotation affordances for a captured Terrain volume. The geometry is
## transient and picks only screen-space arcs, never Parts or physics.
const Gizmo := preload("res://addons/roblox_studio/terrain_volume_gizmo.gd")
const DIVISIONS := 96
const EPS := 0.0001
var nodes: Array[MeshInstance3D] = []
var _axis := -1
var _press := Vector2.ZERO
var _pivot := Vector3.ZERO
var _normal := Vector3.UP
var _previous := Vector3.ZERO
var _start := 0.0
var _delta := 0.0
var _tangent := Vector2.ZERO
var _radius_px := 1.0


func clear() -> void:
	_axis = -1
	for item in nodes:
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			item.hide()
			item.queue_free()
	nodes.clear()


static func _arc(angle: float) -> Vector3:
	return Vector3(cos(angle),sin(angle),0)


static func _hoop() -> ArrayMesh:
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	var sides := 6
	for segment in DIVISIONS:
		var radial := _arc(float(segment)*TAU/DIVISIONS)
		for j in sides:
			var phase := float(j)*TAU/sides
			points.append(radial*(1.0+0.019*cos(phase))+Vector3.BACK*(0.019*sin(phase)))
			var a := segment*sides+j
			var b := segment*sides+(j+1)%sides
			var c := ((segment+1)%DIVISIONS)*sides+j
			var d := ((segment+1)%DIVISIONS)*sides+(j+1)%sides
			indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func _create(base: MeshInstance3D) -> void:
	var hoop := _hoop()
	for i in 3:
		var ring := MeshInstance3D.new()
		ring.name = "TerrainRotate" + "XYZ"[i]
		ring.mesh = hoop
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.set_meta("bobux_editor_only",true)
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.no_depth_test = true
		ink.albedo_color = Gizmo.AXES[i]
		ink.render_priority = 4
		ring.material_override = ink
		base.add_child(ring)
		ring.top_level = true
		nodes.append(ring)


func draw(gizmo, camera: Camera3D, anchor: Node3D, location: Vector3,
		extent: Vector3, degrees: Vector3) -> void:
	if nodes.size()!=3 or not is_instance_valid(nodes[0]) or nodes[0].get_parent()!=gizmo._root:
		clear()
		_create(gizmo._root)
	var center := anchor.to_global(location)
	var pixel: float = gizmo._screen_size(camera,center)
	var radius := clampf(extent.length()*0.53,pixel*52.0,pixel*116.0)
	# An XYZ Euler edit rotates Y in the frame established by X and Z in
	# the frame established by X/Y. Match the actual numeric controls.
	var before := Vector3.ZERO
	var angles := degrees*(PI/180.0)*Vector3(-1,-1,1)
	for i in 3:
		var frame := anchor.global_basis.orthonormalized()*Basis.from_euler(before,EULER_ORDER_XYZ)
		var radial := frame[(i+1)%3]
		var axis := frame[i]
		var basis := Basis(radial,axis.cross(radial),axis)
		var ring := nodes[i]
		ring.visible = not camera.is_position_behind(center)
		ring.global_transform = Transform3D(basis.scaled(Vector3.ONE*radius),center)
		var ink := ring.material_override as StandardMaterial3D
		ink.albedo_color = Gizmo.AXES[i] if i!=_axis else Color("#ffcb45")
		before[i] = angles[i]



func _radial(camera: Camera3D, pixel: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(pixel)
	var direction := camera.project_ray_normal(pixel)
	var cosine := _normal.dot(direction)
	if absf(cosine) < 0.065: return Vector3.ZERO
	var length := _normal.dot(_pivot-origin)/cosine
	if length <= camera.near: return Vector3.ZERO
	var radius := origin+direction*length-_pivot
	return radius.normalized() if radius.length_squared()>EPS else Vector3.ZERO


func begin(camera: Camera3D, pixel: Vector2, angles: Vector3) -> bool:
	_axis = -1
	var threshold := 7.5
	var point_a := Vector2.ZERO
	var point_b := Vector2.ZERO
	for i in nodes.size():
		var ring := nodes[i]
		if not is_instance_valid(ring) or not ring.is_visible_in_tree(): continue
		var a := ring.to_global(_arc(0))
		for j in range(1,DIVISIONS+1):
			var b := ring.to_global(_arc(float(j)*TAU/DIVISIONS))
			if not camera.is_position_behind(a) and not camera.is_position_behind(b):
				var p := camera.unproject_position(a)
				var q := camera.unproject_position(b)
				var distance := Geometry2D.get_closest_point_to_segment(pixel,p,q).distance_to(pixel)
				if distance < threshold and p.distance_squared_to(q)>0.01:
					threshold = distance
					_axis = i
					point_a = p
					point_b = q
			a = b
	if _axis < 0: return false
	var chosen := nodes[_axis]
	_pivot = chosen.global_position
	_normal = chosen.global_basis.z.normalized()
	_press = pixel
	_start = angles[_axis]
	_delta = 0.0
	_previous = _radial(camera,pixel)
	_tangent = (point_b-point_a).normalized()
	_radius_px = clampf(point_a.distance_to(point_b)*float(DIVISIONS)/TAU,28.0,145.0)
	return true


func angle(camera: Camera3D, pixel: Vector2, studio) -> float:
	if _axis < 0: return 0.0
	if not _previous.is_zero_approx():
		var radial := _radial(camera,pixel)
		if not radial.is_zero_approx():
			_delta += atan2(_normal.dot(_previous.cross(radial)),_previous.dot(radial))
			_previous = radial
	else:
		# Looking edge-on: a ray-plane intersection is unstable. Keep a
		# signed tangent measured at the press, not a new direction per event.
		_delta = (pixel-_press).dot(_tangent)/_radius_px
	var amount := rad_to_deg(_delta) * (-1.0 if _axis!=2 else 1.0)
	if is_instance_valid(studio.angle_snap_enabled_check) and studio.angle_snap_enabled_check.button_pressed:
		var step := 15.0
		if is_instance_valid(studio.angle_snap_step_spin): step = maxf(0.1,studio.angle_snap_step_spin.value)
		amount = snappedf(amount,step)
	var value := _start+amount
	return wrapf(value,-180,180) if absf(value)>360.0 else value
