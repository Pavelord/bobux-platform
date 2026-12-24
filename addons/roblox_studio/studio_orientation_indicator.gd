extends Node2D
## Editor-only, one cue per view. A sibling of the map, never a Part child.
## The marker survives picking a Decal or SurfaceGui, not Play or removal.
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Pick := preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const FRONT := 5
const TOP := 1
const BLUE := Color("#2275E0")
const GREEN := Color("#23AA53")
const OUTLINE := Color(0.04, 0.08, 0.14, 0.68)

var _studio: Node
var _part: MeshInstance3D
var _layout_key: Array = []
var geometry := {}


static func _usable(host: Node, part: MeshInstance3D) -> bool:
	return is_instance_valid(part) and not part.is_queued_for_deletion() and part.is_visible_in_tree() \
		and part.mesh != null and part.is_in_group("studio_parts") and part.get_meta("roblox_class", "") == "Part" \
		and is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(part) \
		and Pick.target(host, part) == part


static func _selection(host: Node) -> MeshInstance3D:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
		return null
	if host.current_editor_tool != "select" or host.current_shape != "Select" or not host._ribbon_controller.part_key.is_empty():
		return null
	if host.is_dragging or host.is_orbit_dragging or host.is_gizmo_dragging or host.is_box_selecting:
		return null
	if host._is_studio_editing_locked(false) or host.is_restoring_history or host._is_mobile_studio_runtime():
		return null
	if not is_instance_valid(host.camera) or not is_instance_valid(host.viewport_container_node) or not host.viewport_container_node.is_visible_in_tree():
		return null
	var nodes: Array = host.editor_selection.get_nodes()
	if nodes.size() != 1 or not is_instance_valid(nodes[0]) or not nodes[0] is MeshInstance3D:
		return null
	var part := nodes[0] as MeshInstance3D
	return part if _usable(host, part) else null


## Call before camera capture, in the camera SubViewport coordinate system.
static func target_id(host: Node, pixel: Vector2) -> int:
	var part := _selection(host)
	if part == null:
		return 0
	var hit: Dictionary = host._get_ray_intersection(host.SELECTION_RAY_MASK, pixel)
	return part.get_instance_id() if host._get_block_from_ray_result(hit) == part else 0


func install(host: Node) -> void:
	_studio = host
	name = "StudioOrientationCue"
	z_index = -1 # Under the handles. Node2D does not consume viewport input.
	host.placement_parent.get_parent().add_child(self)
	_clear()


## Only a completed click can call this, after releasing mouse look.
func offer(expected_id: int, window_point: Vector2) -> void:
	var part := _selection(_studio)
	if part == null or part.get_instance_id() != expected_id:
		return
	var menu := PopupMenu.new()
	menu.name = "PartOrientationMenu"
	_studio._explorer_dock_controller._style_explorer_popup(menu)
	_studio.add_child(menu)
	var enable := not is_instance_valid(_part) or _part != part
	menu.add_item("Show Orientation Indicator" if enable else "Hide Orientation Indicator", 1)
	menu.id_pressed.connect(_activate.bind(expected_id, enable))
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(roundi(window_point.x), roundi(window_point.y))
	menu.popup()


func _activate(id: int, expected_id: int, enable: bool) -> void:
	var part := _selection(_studio)
	if id != 1 or part == null or part.get_instance_id() != expected_id:
		return
	if enable == (is_instance_valid(_part) and _part == part):
		return
	_clear()
	if enable:
		_part = part
		set_process(true)
		_sync()


func _clear() -> void:
	_part = null
	_layout_key.clear()
	geometry.clear()
	hide()
	set_process(false)


func _process(_delta: float) -> void:
	if not is_instance_valid(_studio) or _studio.studio_playtest_active or not is_instance_valid(_part) or not _usable(_studio, _part):
		_clear()
		return
	_sync()


func _sync() -> void:
	var camera: Camera3D = _studio.camera
	if not is_instance_valid(camera) or camera.get_viewport() != get_viewport():
		_clear()
		return
	var pose := _part.global_transform
	var bounds := _part.mesh.get_aabb()
	var key := [pose, bounds, camera.global_transform, camera.get_camera_projection(), get_viewport().get_visible_rect()]
	if key == _layout_key:
		return
	_layout_key = key
	geometry = _project(camera, pose, bounds)
	visible = not geometry.is_empty()
	queue_redraw()


static func _axis(camera: Camera3D, anchor: Vector3, direction: Vector3, step: float, unit: float) -> Vector2:
	var delta := camera.unproject_position(anchor + direction * step) - camera.unproject_position(anchor)
	# Suppress an axis pointing straight into the lens, rather than inventing a direction.
	return delta.normalized() if delta.is_finite() and delta.length() > step / unit * 0.035 else Vector2.ZERO


static func _project(camera: Camera3D, pose: Transform3D, bounds: AABB) -> Dictionary:
	# Same mirrored convention as Decal/SurfaceGui: Roblox Front (-Z) is
	# Godot local +Z, Top is +Y. Scale the face center, not the glyphs.
	var front: Vector3 = Face.NORMALS[FRONT]
	var top: Vector3 = Face.NORMALS[TOP]
	var face := pose * (bounds.get_center() + front * (absf(bounds.size.z) * 0.5))
	var depth := (camera.global_position - face).dot(camera.global_basis.z.normalized())
	if not face.is_finite() or not is_finite(depth) or depth <= camera.near or depth >= camera.far:
		return {}
	var origin := camera.unproject_position(face)
	if not origin.is_finite() or not camera.get_viewport().get_visible_rect().grow(80.0).has_point(origin):
		return {}
	var unit := camera.project_position(Vector2.ZERO, depth).distance_to(camera.project_position(Vector2(100, 0), depth)) / 100.0
	if not is_finite(unit) or unit <= 0.0:
		return {}
	var step := minf(depth * 0.1, unit * 24.0)
	var badge := origin + _axis(camera, face, (pose.basis * front).normalized(), step, unit) * 32.0
	var anchor := camera.project_position(badge, depth)
	var tip := badge + _axis(camera, anchor, (pose.basis * top).normalized(), step, unit) * 34.0
	return {"origin": origin, "badge": badge, "tip": tip}


func _draw() -> void:
	if geometry.is_empty():
		return
	var origin: Vector2 = geometry.origin
	var badge: Vector2 = geometry.badge
	var tip: Vector2 = geometry.tip
	if origin != badge:
		draw_line(origin, badge, OUTLINE, 3.5, true)
		draw_line(origin, badge, BLUE, 2.0, true)
	if tip != badge:
		var along := (tip - badge).normalized()
		var neck := tip - along * 9.0
		var side := Vector2(-along.y, along.x) * 5.0
		draw_line(badge, neck, OUTLINE, 4.0, true)
		draw_line(badge, neck, GREEN, 2.5, true)
		draw_colored_polygon(PackedVector2Array([tip, neck - side, neck + side]), GREEN)
	draw_circle(badge, 11.5, OUTLINE, true, -1.0, true)
	draw_circle(badge, 10.5, BLUE, true, -1.0, true)
	draw_string(ThemeDB.fallback_font, badge + Vector2(-10, 5), "F", HORIZONTAL_ALIGNMENT_CENTER, 20, 14, Color.WHITE)
