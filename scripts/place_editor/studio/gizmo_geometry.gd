extends "res://scripts/place_editor/studio/controller.gd"

const Overlay := preload("res://scripts/place_editor/studio/gizmo_overlay.gd")
const ModelPivot := preload("res://addons/roblox_studio/studio_model_pivot.gd")
const AXIS_COLORS := {"x": Color("#cc2c22"), "y": Color("#29933a"), "z": Color("#275db7")}

var overlay: Overlay
var _snapshot: Array = []
var _pivot: Vector3
var _extents: Vector3
var _world_move := false # Keep the existing single-selection local default.

func toggle_move_frame() -> bool:
	if host.current_editor_tool != "move" or not is_instance_valid(host.transform_gizmo_root):
		return false
	if not host.transform_gizmo_root.is_visible_in_tree() or host._get_gizmo_targets().size() != 1:
		return false
	_world_move = not _world_move
	_update_transform_gizmo()
	return true

# Display and drag must resolve the same axes. Scale stays part-local: a
# world-axis nonuniform scale on rotated geometry could otherwise shear it.
func axis_frame(targets: Array[Node3D]) -> Basis:
	if targets.size() != 1 or (host.current_editor_tool == "move" and _world_move):
		return Basis.IDENTITY
	return targets[0].global_basis.orthonormalized()

# The editor owns the local pivot only after Reset. Unlike the public
# command, this is a read path used during preview, too. _ordinary checks
# the marker, both PrimaryPart sources and finite local/world frames.
func rotation_center(targets: Array[Node3D], fallback: Vector3) -> Vector3:
	if host.current_editor_tool != "rotate" or host.current_transform_mode != "rotate" or targets.size() != 1:
		return fallback
	var model := targets[0]
	if not is_instance_valid(model) or not model.has_meta(ModelPivot.Wire.AUTHORED):
		return fallback
	if host.editor_selection.get_nodes() != [model] or not ModelPivot._ordinary(host, model):
		return fallback
	if host.is_gizmo_dragging and host.active_gizmo_mode == "rotate" and host.gizmo_drag_start_transforms.has(model.get_instance_id()):
		return host.gizmo_drag_start_pivot
	var frame: Transform3D = model.get_meta(ModelPivot.Wire.LOCAL)
	return (model.global_transform * frame).origin

func _create_transform_gizmo() -> void:
	host.transform_gizmo_root = Node3D.new()
	host.transform_gizmo_root.name = "TransformGizmoRoot"
	host.placement_parent.get_parent().add_child(host.transform_gizmo_root)
	for mode in ["move", "scale", "rotate"]:
		for axis in AXIS_COLORS:
			host.transform_gizmo_root.add_child(_create_gizmo_handle(mode, axis, AXIS_COLORS[axis]))
			if mode != "rotate":
				host.transform_gizmo_root.add_child(_create_gizmo_handle(mode, axis, AXIS_COLORS[axis], -1))
	var center := _create_gizmo_handle("move", "view", Color.WHITE)
	center.name = "move_view_center"
	host.transform_gizmo_root.add_child(center)
	# Draw in the camera's own SubViewport, not the editor window. No opaque
	# meshes, physics colliders, or oversized invisible shafts in the scene.
	overlay = Overlay.new()
	overlay.name = "ProjectedHandles"
	host.transform_gizmo_root.add_child(overlay)
	_hide_gizmo()

func _create_gizmo_handle(mode: String, axis: String, color: Color, direction_sign: int = 1) -> Node3D:
	var handle := Node3D.new()
	handle.name = "%s_%s_%s" % [mode, axis, "pos" if direction_sign >= 0 else "neg"]
	handle.set_meta("gizmo_mode", mode)
	handle.set_meta("gizmo_axis", axis)
	handle.set_meta("gizmo_sign", direction_sign)
	handle.set_meta("gizmo_color", color)
	return handle

func _hide_gizmo() -> void:
	host.transform_gizmo_root.visible = false
	overlay.visible = false

func pick(point: Vector2) -> Dictionary:
	if not is_instance_valid(overlay) or not overlay.visible or not host.transform_gizmo_root.visible:
		return {}
	var handle := overlay.hit_test(point)
	return {"collider": handle} if handle else {}

func _update_transform_gizmo() -> void:
	if not is_instance_valid(host.transform_gizmo_root) or not is_instance_valid(overlay):
		return
	if (host.studio_playtest_active or host.current_shape != "Select"
			or host.current_editor_tool in ["select", "terrain", "color"] or not host.camera):
		_hide_gizmo()
		return
	var targets: Array[Node3D] = host._get_gizmo_targets()
	# An Attachment is a point, not the bounding box of its holder.
	var point: bool = targets.size() == 1 and targets[0].get_meta("roblox_class", "") == "Attachment"
	var blocks := targets if host.current_editor_tool == "scale" or point else preload("res://addons/roblox_studio/studio_storage_preview.gd").world_geometry(host)
	if blocks.is_empty() or targets.is_empty():
		_hide_gizmo()
		return
	var basis := axis_frame(targets)
	if not _update_bounds(blocks, basis):
		_hide_gizmo()
		return
	var camera: Camera3D = host.camera
	var pivot := rotation_center(targets, _pivot)
	var depth := (camera.global_position - pivot).dot(camera.global_basis.z.normalized())
	var size := camera.get_viewport().get_visible_rect().size
	if depth <= camera.near or size.x < 2 or size.y < 2:
		_hide_gizmo()
		return
	var mode: String = host.current_transform_mode
	if mode == "geometric":
		mode = "move"
	var unit := camera.project_position(Vector2.ZERO, depth).distance_to(camera.project_position(Vector2(100, 0), depth)) / 100.0
	if not is_finite(unit) or unit <= 0.0:
		_hide_gizmo()
		return
	var radius := minf(94.0, minf(size.x, size.y) * 0.23)
	# Do not project the near arc through the lens on tiny viewports.
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		radius = minf(radius, depth * 0.70 / unit)
	host.transform_gizmo_root.global_transform = Transform3D(basis.scaled(Vector3.ONE * unit * radius), pivot)
	host.transform_gizmo_root.visible = true
	overlay.visible = true
	var local_move := host.current_editor_tool == "move" and targets.size() == 1 and not _world_move
	overlay.update_layout(host, camera, mode, pivot, basis, _extents, radius, unit, local_move)

func _update_bounds(blocks: Array[Node3D], basis: Basis) -> bool:
	# Selection, rotation, mesh edits and undo all invalidate this cache,
	# but orbiting the camera does not. No per-frame corner arrays.
	var snapshot := [basis]
	for block in blocks:
		if State.StudioEdit.Selection.locked(block) and not preload("res://addons/roblox_studio/studio_scale_grip.gd").permits_locked_selection(host, block):
			return false
		snapshot.append(block.global_transform)
		snapshot.append(block.mesh.get_aabb() if block is MeshInstance3D and block.mesh else AABB())
	if _snapshot == snapshot:
		return true
	_snapshot = snapshot
	var inverse := Transform3D(basis.transposed(), Vector3.ZERO)
	var world := AABB()
	var oriented := AABB()
	for i in range(1, snapshot.size(), 2):
		var pose: Transform3D = snapshot[i]
		var mesh: AABB = snapshot[i + 1]
		var aabb := pose * mesh
		var local_box := (inverse * pose) * mesh
		world = aabb if i == 1 else world.merge(aabb)
		oriented = local_box if i == 1 else oriented.merge(local_box)
	_pivot = world.get_center()
	var origin := inverse * _pivot
	_extents = (oriented.end - origin).abs().max((oriented.position - origin).abs())
	return true
