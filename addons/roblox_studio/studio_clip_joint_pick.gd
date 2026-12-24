extends RefCounted
## Pick a visible limb of the private clip preview, without modifying the
## shared preview class, live rig, materials, collision layers or Studio tool.
var editor: Window
var preview: SubViewportContainer
var _pressed := false
var _start := Vector2.ZERO
var _rotation := Vector3.ZERO
var _chosen: MeshInstance3D
var _prior: Material
var _highlight := StandardMaterial3D.new()


func setup(host: Window) -> void:
	editor = host
	preview = host.preview
	preview.tooltip_text = "Click a body part to select its joint. Drag to orbit."
	preview.gui_input.connect(_mouse)
	editor.target.item_selected.connect(_outline)
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.albedo_color = Color(0.11, 0.56, 1.0, 0.28)


func _outline(index: int) -> void:
	if is_instance_valid(_chosen): _chosen.material_overlay = _prior
	var part: String = editor.clip.joints[index][2]
	_chosen = preview._meshes.get(part)
	if is_instance_valid(_chosen):
		_prior = _chosen.material_overlay
		_chosen.material_overlay = _highlight
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _mouse(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return
	if event.pressed:
		_pressed = true
		_start = event.position
		_rotation = preview._stage.rotation
		return
	if not _pressed: return
	_pressed = false
	if _start.distance_to(event.position) > 3.0 or _rotation.distance_to(preview._stage.rotation) > 0.04: return
	var selected := joint_at(event.position)
	if selected >= 0:
		editor.target.select(selected)
		editor.target.item_selected.emit(selected)
		editor.status.text = "Selected " + editor.target.get_item_text(selected) + ". Adjust an axis to set its pose."


func joint_at(point: Vector2) -> int:
	var viewport: SubViewport = preview._screen
	var camera := viewport.get_camera_3d()
	if camera == null or not Rect2(Vector2.ZERO, preview.size).has_point(point): return -1
	var screen := point * Vector2(viewport.size) / preview.size
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var nearest := INF
	var result := -1
	for i in editor.clip.joints.size():
		var limb: MeshInstance3D = preview._meshes.get(editor.clip.joints[i][2])
		if not is_instance_valid(limb) or not limb.is_visible_in_tree() or limb.mesh == null: continue
		var transform := limb.global_transform
		if not transform.is_finite() or is_zero_approx(transform.basis.determinant()): continue
		var inverse := transform.affine_inverse()
		var local_origin := inverse * origin
		var local_direction := inverse.basis * direction
		if limb.get_aabb().intersects_ray(local_origin, local_direction) == null: continue
		# Only inspect triangles after broad-phase rejection, and only on click.
		var faces := limb.mesh.get_faces()
		for n in range(0, faces.size() - 2, 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(local_origin, local_direction, faces[n], faces[n + 1], faces[n + 2])
			if hit == null: continue
			var impact: Vector3 = hit
			var distance := direction.dot(transform * impact - origin)
			if distance >= 0.0 and distance < nearest:
				nearest = distance
				result = i
	return result
