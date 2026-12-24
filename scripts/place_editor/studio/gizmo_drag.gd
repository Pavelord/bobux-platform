extends "res://scripts/place_editor/studio/controller.gd"

const PartGeometry := preload("res://addons/roblox_studio/studio_part_geometry.gd")
const ScaleGrip := preload("res://addons/roblox_studio/studio_scale_grip.gd")
const StoragePreview := preload("res://addons/roblox_studio/studio_storage_preview.gd")
var _scale_grip: ScaleGrip
var _group_scale: GroupScale
const RigScale := preload("res://addons/roblox_studio/studio_rig_scale.gd")
var _rig_scale: RigScale
const SelectGrip := preload("res://addons/roblox_studio/studio_select_grip.gd")
var _select_grip: SelectGrip
const AttachmentMove := preload("res://addons/roblox_studio/studio_attachment_move.gd")
var _attachment_move: AttachmentMove

var drag_label := ""
var drag_pointer := Vector2.ZERO
var _edge_rotation := Vector2.ZERO
var _edge_radius := 1.0

func _begin_gizmo_drag(gizmo_handle: Node3D, start_position:Variant=null) -> void:
	_begin_transform_drag(str(gizmo_handle.get_meta("gizmo_mode", host.current_transform_mode)),
		str(gizmo_handle.get_meta("gizmo_axis", "x")), int(gizmo_handle.get_meta("gizmo_sign", 1)), start_position)
	if host.is_gizmo_dragging and host.active_gizmo_mode == "scale" and host.camera and gizmo_handle.has_meta("scale_face_world"):
		_scale_grip = ScaleGrip.new()
		_scale_grip.capture(host.camera, gizmo_handle.get_meta("scale_face_world"), host.gizmo_drag_axis_world)
		var rig := RigScale.new()
		if rig.capture(host, gizmo_handle.get_meta("scale_face_world")):
			_rig_scale = rig

func _begin_transform_drag(mode: String, axis: String, axis_sign: int, start_position: Variant = null, grab_point: Variant = null) -> void:
	if host._is_studio_editing_locked() or _attachment_move != null:
		return
	_scale_grip = null
	_group_scale = null
	_rig_scale = null
	_select_grip = null
	var drag_blocks := _get_gizmo_targets()
	if drag_blocks.is_empty():
		return
	if _selection_has_locked_parts(true) and not (mode == "scale" and ScaleGrip.permits_locked_selection(host, host.selected_block)):
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Unlock the selection before transforming it"
		return
	if drag_blocks.size() == 1 and drag_blocks[0].get_meta("roblox_class", "") == "Attachment":
		var grip := AttachmentMove.new()
		if mode != "move" or not grip.capture(host, drag_blocks[0]): return
		_attachment_move = grip
	drag_label = ""
	_edge_rotation = Vector2.ZERO
	host.active_gizmo_mode = mode
	host.active_gizmo_axis = axis
	host.active_gizmo_sign = -1 if axis_sign < 0 else 1
	host.gizmo_drag_axis_world = _get_axis_vector(host.active_gizmo_axis)
	if host.active_gizmo_axis == "view":
		host.gizmo_drag_axis_world = Vector3.ZERO
	elif host.active_gizmo_mode == "scale":
		host.gizmo_drag_axis_world *= float(host.active_gizmo_sign)
	host.gizmo_drag_start_pivot = drag_blocks[0].global_position if _attachment_move != null else _get_selection_pivot(true)
	if mode == "rotate":
		host.gizmo_drag_start_pivot = host._gizmo_geometry_controller.rotation_center(drag_blocks, host.gizmo_drag_start_pivot)
	if host.active_gizmo_axis == "view":
		var camera_forward := (-host.camera.global_basis.z).normalized() if host.camera else Vector3.FORWARD
		if grab_point is Vector3 and host.camera:
			host.gizmo_drag_plane = State.ViewportDrag.grab_plane(host.camera, start_position, grab_point)
			if mode == "move" and host.current_editor_tool == "select" and host.gizmo_drag_plane.normal == Vector3.UP:
				_select_grip = SelectGrip.new(StoragePreview.world_geometry(host), State.SELECTION_RAY_MASK)
		else:
			host.gizmo_drag_plane = Plane(camera_forward, host.gizmo_drag_start_pivot)
	else:
		host.gizmo_drag_plane = _make_rotation_drag_plane(host.gizmo_drag_axis_world, host.gizmo_drag_start_pivot) if host.active_gizmo_mode == "rotate" else _make_axis_drag_plane(host.gizmo_drag_axis_world, host.gizmo_drag_start_pivot)
	host.gizmo_drag_start_mouse = start_position if start_position is Vector2 else host._get_studio_mouse_position()

	if host.camera:
		var pivot_screen: Vector2 = host.camera.unproject_position(host.gizmo_drag_start_pivot)
		var axis_screen: Vector2 = host.camera.unproject_position(host.gizmo_drag_start_pivot + (host.gizmo_drag_axis_world * 2.0)) - pivot_screen
		if axis_screen.length_squared() > 0.0001:
			host.gizmo_drag_screen_axis = axis_screen.normalized()
		else:
			host.gizmo_drag_screen_axis = Vector2.RIGHT
		host.gizmo_drag_units_per_pixel = maxf(0.01, host.camera.global_position.distance_to(host.gizmo_drag_start_pivot) * 0.0025)
	else:
		host.gizmo_drag_screen_axis = Vector2.RIGHT
		host.gizmo_drag_units_per_pixel = 0.02

	var mouse_hit = _get_mouse_plane_intersection(host.gizmo_drag_start_mouse, host.gizmo_drag_plane)
	host.gizmo_drag_start_hit = mouse_hit if mouse_hit != null else host.gizmo_drag_start_pivot
	host.gizmo_drag_start_vector = host.gizmo_drag_start_hit - host.gizmo_drag_start_pivot
	# With the camera in the ring plane the mouse ray never cuts it at
	# a unique point. Drag along the projected tangent of the front arc.
	if mode == "rotate" and host.camera:
		var eye := host.camera.global_basis.z.normalized()
		if host.camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			eye = (host.camera.global_position - host.gizmo_drag_start_pivot).normalized()
		if absf(eye.dot(host.gizmo_drag_axis_world)) < 0.045:
			var radius := host.transform_gizmo_root.global_basis.x.length()
			var tangent := host.gizmo_drag_axis_world.cross(eye).normalized()
			var center := host.camera.unproject_position(host.gizmo_drag_start_pivot)
			var direction := host.camera.unproject_position(host.gizmo_drag_start_pivot + tangent * radius) - center
			_edge_radius = maxf(direction.length(), 1.0)
			_edge_rotation = direction.normalized()
	host.gizmo_drag_start_positions.clear()
	host.gizmo_drag_start_scales.clear()
	host.gizmo_drag_start_bases.clear()
	host.gizmo_drag_start_offsets.clear()
	host.gizmo_drag_start_transforms.clear()

	host.gizmo_drag_start_scale = drag_blocks[0].scale
	for block in drag_blocks:
		var block_id: int = block.get_instance_id()
		host.gizmo_drag_start_transforms[block_id]=block.transform
		host.gizmo_drag_start_positions[block_id] = block.global_position
		host.gizmo_drag_start_scales[block_id] = block.scale
		host.gizmo_drag_start_bases[block_id] = block.global_basis
		host.gizmo_drag_start_offsets[block_id] = block.global_position - host.gizmo_drag_start_pivot

	if mode == "scale" and drag_blocks.size() > 1:
		var selected: Array = host.editor_selection.get_nodes()
		if not (selected.size() == 1 and RigScale.owns(selected[0])):
			var group := GroupScale.new()
			if not group.capture(host, drag_blocks): return
			_group_scale = group
	host.is_gizmo_dragging = true

func _update_gizmo_drag(mouse_position: Vector2) -> void:
	if not host.is_gizmo_dragging:
		return

	drag_pointer = mouse_position
	var mouse_hit = _get_mouse_plane_intersection(mouse_position, host.gizmo_drag_plane)
	var axis_delta: float = (mouse_position - host.gizmo_drag_start_mouse).dot(host.gizmo_drag_screen_axis) * host.gizmo_drag_units_per_pixel
	if mouse_hit != null and host.active_gizmo_axis!="view":
		axis_delta = (mouse_hit - host.gizmo_drag_start_hit).dot(host.gizmo_drag_axis_world)
	match host.active_gizmo_mode:
		"move":
			if host.active_gizmo_axis == "view":
				if mouse_hit == null:
					return
				var free_delta: Vector3 = _snap_vector_delta(mouse_hit - host.gizmo_drag_start_hit)
				if _select_grip != null:
					free_delta = _select_grip.displacement(host, mouse_position, free_delta)
				drag_label = _distance_label(free_delta.length())
				if _attachment_move != null:
					if not _attachment_move.preview(host, free_delta): _cancel_gizmo_drag()
					return
				for block in _get_gizmo_targets():
					var start_pos: Vector3 = host.gizmo_drag_start_positions.get(block.get_instance_id(), block.global_position)
					block.global_position = start_pos + free_delta
			else:
				var snapped_delta: float = _snap_distance_delta(axis_delta)
				drag_label = _distance_label(snapped_delta * host.active_gizmo_sign)
				if _attachment_move != null:
					if not _attachment_move.preview(host, host.gizmo_drag_axis_world * snapped_delta): _cancel_gizmo_drag()
					return
				for block in _get_gizmo_targets():
					var start_pos: Vector3 = host.gizmo_drag_start_positions.get(block.get_instance_id(), block.global_position)
					block.global_position = start_pos + (host.gizmo_drag_axis_world * snapped_delta)
		"scale":
			if _scale_grip != null:
				axis_delta = _scale_grip.delta(mouse_position - host.gizmo_drag_start_mouse, axis_delta)
			var scale_delta: float = _snap_scale_delta(axis_delta)
			if _rig_scale != null:
				drag_label = "%.3fx" % _rig_scale.preview(scale_delta)
				return
			var targets := _get_gizmo_targets()
			if _group_scale != null:
				if _group_scale.targets != targets or not is_finite(scale_delta):
					_cancel_gizmo_drag()
					return
				var ratio := _group_scale.preview(host, scale_delta, Input.is_key_pressed(KEY_CTRL))
				drag_label = "%.3fx" % ratio
				host._update_inspector()
				return
			var stud_scale := float(host._get_workspace_stud_scale())
			if Input.is_physical_key_pressed(KEY_SHIFT):
				var reference_size := maxf(host.gizmo_drag_start_scale.length(), 1.0)
				var factor := ScaleGrip.clamp_uniform(targets, host.gizmo_drag_start_bases, 1.0 + scale_delta / reference_size, stud_scale)
				drag_label = "%.2fx" % factor
				for block in targets:
					var block_id := block.get_instance_id()
					var start_pos: Vector3 = host.gizmo_drag_start_positions.get(block_id, block.global_position)
					block.scale = host.gizmo_drag_start_scales.get(block_id, block.scale) * factor
					block.global_position = host.gizmo_drag_start_pivot + (start_pos - host.gizmo_drag_start_pivot) * factor
					host._update_block_collision(block)
				host._update_inspector()
				return
			for block in targets:
				var block_id: int = block.get_instance_id()
				var initial: Transform3D = Transform3D(host.gizmo_drag_start_bases.get(block_id, block.global_basis),
						host.gizmo_drag_start_positions.get(block_id, block.global_position))
				var applied := ScaleGrip.apply(block, initial, host.gizmo_drag_axis_world, scale_delta, stud_scale)
				drag_label = _distance_label(applied)
				host._update_block_collision(block)
		"rotate":
			var angle: float
			if _edge_rotation != Vector2.ZERO:
				angle = (mouse_position - host.gizmo_drag_start_mouse).dot(_edge_rotation) / _edge_radius
			else:
				if mouse_hit == null:
					return
				var current_vector: Vector3 = mouse_hit - host.gizmo_drag_start_pivot
				if host.gizmo_drag_start_vector.length_squared() < 0.0001 or current_vector.length_squared() < 0.0001:
					return
				angle = _signed_angle_around_axis(host.gizmo_drag_start_vector.normalized(),
					current_vector.normalized(), host.gizmo_drag_axis_world)
			var snapped_angle := _snap_rotation_delta(angle)
			drag_label = "%.1f" % rad_to_deg(snapped_angle) + String.chr(176)
			var rotation_basis: Basis = Basis(host.gizmo_drag_axis_world, snapped_angle)
			for block in _get_gizmo_targets():
				var block_id: int = block.get_instance_id()
				var start_offset: Vector3 = host.gizmo_drag_start_offsets.get(block_id, block.global_position - host.gizmo_drag_start_pivot)
				var start_basis: Basis = host.gizmo_drag_start_bases.get(block_id, block.global_basis)
				block.global_position = host.gizmo_drag_start_pivot + (rotation_basis * start_offset)
				block.global_basis = rotation_basis * start_basis

	host._update_inspector()

func _snap_distance_delta(delta: float) -> float:
	var step := PartGeometry.snap_step(host)
	if step <= 0.0: return delta
	return snappedf(delta, step)

func _snap_vector_delta(delta: Vector3) -> Vector3:
	var step := PartGeometry.snap_step(host)
	if step <= 0.0: return delta
	return Vector3(snappedf(delta.x, step), snappedf(delta.y, step), snappedf(delta.z, step))

func _distance_label(value: float) -> String:
	return "%.2f studs" % (value / maxf(0.000001, float(host._get_workspace_stud_scale())))

func _snap_scale_delta(delta: float) -> float:
	# Same user-selected stud increments as Move, not a hardcoded world step.
	return _snap_distance_delta(delta)

func _snap_rotation_delta(delta: float) -> float:
	# Like Move, sample Shift during the gesture; never toggle the saved control.
	var enabled: bool = not is_instance_valid(host.angle_snap_enabled_check) or host.angle_snap_enabled_check.button_pressed
	if enabled == Input.is_key_pressed(KEY_SHIFT):
		return delta
	var degrees_step := State.ROTATION_SNAP_DEGREES
	if host.angle_snap_step_spin != null and is_instance_valid(host.angle_snap_step_spin):
		degrees_step = maxf(0.1, float(host.angle_snap_step_spin.value))
	return snappedf(delta, deg_to_rad(degrees_step))

func _finish_attachment(commit: bool) -> void:
	var grip := _attachment_move
	_attachment_move = null
	host.is_gizmo_dragging = false
	grip.finish(host, commit)
	host._update_transform_gizmo()

func _end_gizmo_drag() -> void:
	if not host.is_gizmo_dragging:
		return
	if _attachment_move != null:
		_finish_attachment(true)
		return
	if _group_scale != null:
		if _group_scale.targets != _get_gizmo_targets():
			_cancel_gizmo_drag()
			return
		_group_scale = null
	host.is_gizmo_dragging = false
	if _rig_scale != null:
		var rig := _rig_scale
		_rig_scale = null
		rig.finish(host, true)
		return
	var changes:Array[Dictionary]=[]
	for block in _get_gizmo_targets(false):
		host._update_block_collision(block)
		var before:Transform3D=host.gizmo_drag_start_transforms.get(block.get_instance_id(),block.transform)
		if not before.is_equal_approx(block.transform):
			changes.append({"target":weakref(block),"ref":host.data_model._ensure_node_ref(block),"key":"Transform","before_transform":before,"after_transform":block.transform})
	host._update_inspector()
	if not changes.is_empty():
		host._commit_editor_history("Transform")
		host.undo_history[-1]["property_edit"]=changes
		preload("res://addons/roblox_studio/studio_move_distance.gd").present(host, changes, drag_pointer)

func _cancel_gizmo_drag() -> void:
	if not host.is_gizmo_dragging:return
	if _attachment_move != null:
		_finish_attachment(false)
		return
	if _rig_scale != null:
		var rig := _rig_scale
		_rig_scale = null
		host.is_gizmo_dragging = false
		rig.finish(host, false)
		return
	var targets := _group_scale.targets if _group_scale != null else _get_gizmo_targets()
	_group_scale = null
	for block in targets:
		if not is_instance_valid(block) or block.is_queued_for_deletion(): continue
		if host.gizmo_drag_start_transforms.has(block.get_instance_id()):block.transform=host.gizmo_drag_start_transforms[block.get_instance_id()]
		host._update_block_collision(block)
	host.is_gizmo_dragging=false
	host._update_transform_gizmo()
	host._update_inspector()

func _get_gizmo_targets(allow_attachment := true) -> Array[Node3D]:
	var result:Array[Node3D]=[]
	if host.current_editor_tool == "scale": return StoragePreview.world_geometry(host)
	var selected: Array = host.editor_selection.get_nodes()
	if allow_attachment and (not host.is_gizmo_dragging or _attachment_move != null) and selected.size() == 1 and AttachmentMove.eligible(host, selected[0]):
		result.append(selected[0])
		return result
	for node in preload("res://addons/roblox_studio/studio_tree_commands.gd").roots(selected):
		if node is Node3D and not StoragePreview.in_storage(node) and (node.is_in_group("studio_parts") or node.get_meta("roblox_class","")=="Model"):
			result.append(node)
	return result

func _get_valid_selected_blocks() -> Array[Node3D]:
	var valid: Array[Node3D] = []
	for block in host.selected_blocks:
		if is_instance_valid(block) and block is Node3D and block.is_in_group("studio_parts"):
			valid.append(block)
	return valid

func _selection_has_locked_parts(viewport_only := false) -> bool:
	var blocks := StoragePreview.world_geometry(host) if viewport_only else State.StudioEdit.Selection.geometry(host)
	for block in blocks:
		if preload("res://addons/roblox_studio/studio_viewport_selection.gd").locked(block):
			return true
	return false

func _get_selection_pivot(viewport_only := false) -> Vector3:
	var valid_blocks := StoragePreview.world_geometry(host) if viewport_only else State.StudioEdit.Selection.geometry(host)
	if valid_blocks.is_empty():
		return Vector3.ZERO
	var min_point:=Vector3(INF,INF,INF)
	var max_point:=Vector3(-INF,-INF,-INF)
	for block in valid_blocks:
		for point in host._get_node_world_corners(block):
			min_point=min_point.min(point)
			max_point=max_point.max(point)
	return (min_point+max_point)*.5

func _get_axis_vector(axis: String) -> Vector3:
	var orientation := _get_selection_gizmo_basis()
	match axis:
		"x":
			return (orientation * Vector3.RIGHT).normalized()
		"y":
			return (orientation * Vector3.UP).normalized()
		_:
			return (orientation * Vector3.BACK).normalized()

func _get_selection_gizmo_basis() -> Basis:
	return host._gizmo_geometry_controller.axis_frame(_get_gizmo_targets())

func _get_axis_rotation_degrees(axis: String) -> Vector3:
	match axis:
		"x":
			return Vector3(0.0, 0.0, -90.0)
		"z":
			return Vector3(90.0, 0.0, 0.0)
		_:
			return Vector3.ZERO

func _get_ring_rotation_degrees(axis: String) -> Vector3:
	match axis:
		"x":
			return Vector3(0.0, 0.0, 90.0)
		"z":
			return Vector3(90.0, 0.0, 0.0)
		_:
			return Vector3.ZERO

func _get_ring_pick_point(axis: String, angle: float) -> Vector3:
	var radius := 1.0
	match axis:
		"x":
			return Vector3(0.0, cos(angle) * radius, sin(angle) * radius)
		"z":
			return Vector3(cos(angle) * radius, sin(angle) * radius, 0.0)
		_:
			return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)

func _get_axis_component(value: Vector3, axis: String) -> float:
	match axis:
		"x":
			return value.x
		"y":
			return value.y
		_:
			return value.z

func _with_axis_component(value: Vector3, axis: String, axis_value: float) -> Vector3:
	match axis:
		"x":
			value.x = axis_value
		"y":
			value.y = axis_value
		_:
			value.z = axis_value
	return value

func _get_mouse_plane_intersection(mouse_position: Vector2, plane: Plane):
	if host.camera == null:
		return null
	var ray_origin := host.camera.project_ray_origin(mouse_position)
	var ray_direction := host.camera.project_ray_normal(mouse_position)
	return plane.intersects_ray(ray_origin, ray_direction)

func _make_axis_drag_plane(axis_world: Vector3, pivot: Vector3) -> Plane:
	var camera_forward := (-host.camera.global_basis.z).normalized() if host.camera else Vector3.FORWARD
	var plane_normal := axis_world.cross(camera_forward).cross(axis_world)
	if plane_normal.length_squared() < 0.0001:
		plane_normal = axis_world.cross(Vector3.UP)
	if plane_normal.length_squared() < 0.0001:
		plane_normal = axis_world.cross(Vector3.RIGHT)
	return Plane(plane_normal.normalized(), pivot)

func _make_rotation_drag_plane(axis_world: Vector3, pivot: Vector3) -> Plane:
	return Plane(axis_world.normalized(), pivot)

func _signed_angle_around_axis(from_vector: Vector3, to_vector: Vector3, axis: Vector3) -> float:
	var cross_vector := from_vector.cross(to_vector)
	return atan2(axis.dot(cross_vector), from_vector.dot(to_vector))

# An ordinary multi-selection has one physical handle, not one face per
# Part. Capture at pointer-down: its bounds, limits and anchors must never
# be recomputed from a previous preview or depend on selection order.
class GroupScale:
	var targets: Array[Node3D]
	var geometry: Array[Node3D]
	var pins := {}
	var span: float
	var lower: float
	var upper: float

	func capture(host: Node, blocks: Array[Node3D]) -> bool:
		targets = blocks
		geometry = blocks if host.current_editor_tool == "scale" else StoragePreview.world_geometry(host)
		var center: Vector3 = host.gizmo_drag_start_pivot
		var axis: Vector3 = host.gizmo_drag_axis_world
		var unit := float(host._get_workspace_stud_scale())
		if not center.is_finite() or not axis.is_normalized() or not is_finite(unit) or unit <= 0.0:
			return false
		# Project the actual mesh boxes on the displayed axis. Baked sizes,
		# off-centre meshes, spacing, rotation and transformed parents count.
		var reach := 0.0
		for part in geometry:
			if not part is MeshInstance3D or not part.mesh: return false
			var pose := part.global_transform
			var box: AABB = part.mesh.get_aabb()
			if not pose.is_finite() or pose.basis.determinant() == 0.0 or not box.is_finite(): return false
			var radius := (pose.basis.transposed() * axis).abs().dot(box.size) * 0.5
			reach = maxf(reach, absf((pose * box.get_center() - center).dot(axis)) + radius)
		span = reach * 2.0
		if not is_finite(span) or span <= 0.000001: return false
		lower = ScaleGrip.clamp_uniform(geometry, host.gizmo_drag_start_bases, 0.0, unit)
		upper = ScaleGrip.clamp_uniform(geometry, host.gizmo_drag_start_bases, 1.0e12, unit)
		# Scale only the highest selected ancestor. A selected descendant
		# inherits exactly one transform even if it was selected first.
		var opposite := center - axis * reach
		for block in preload("res://addons/roblox_studio/studio_tree_commands.gd").roots(blocks):
			var node := block as Node3D
			var rest := node.transform
			if not rest.is_finite() or rest.basis.determinant() == 0.0: return false
			var pin := rest * node.to_local(opposite)
			var middle := rest * node.to_local(center)
			if not pin.is_finite() or not middle.is_finite(): return false
			pins[node] = [pin, middle]
		return not pins.is_empty()

	func preview(host: Node, delta: float, centered: bool) -> float:
		var distance := span * 0.5 if centered else span
		var factor := clampf(1.0 + delta / distance, lower, upper)
		for node: Node3D in pins:
			var start: Transform3D = host.gizmo_drag_start_transforms[node.get_instance_id()]
			var pin: Vector3 = pins[node][1 if centered else 0]
			node.transform = Transform3D(start.basis.scaled_local(Vector3.ONE * factor),
					start.origin + (start.origin - pin) * (factor - 1.0))
		for part in geometry:
			host._update_block_collision(part)
		return factor
