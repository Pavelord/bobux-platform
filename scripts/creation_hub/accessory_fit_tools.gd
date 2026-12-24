extends RefCounted
## Guide and transforms use the mannequin's Visuals coordinates, not the
## camera axes or a model's imported pivot. Guides are hints, not an upload rule.
const Style := preload("res://scripts/creation_hub/workshop_sources.gd")
const HISTORY := 40
const SAFE := Color("#6fe7b4")
const OUT := Color("#ff806e")
const BODY_MESH := {"Head":"head_mesh", "Torso":"torso_mesh", "Back":"torso_mesh",
	"LeftArm":"left_arm_mesh", "RightArm":"right_arm_mesh", "LeftLeg":"left_leg_mesh", "RightLeg":"right_leg_mesh"}

var workshop: Node
var rows: Array
var camera: Dictionary
var sync: Callable
var update_camera: Callable
var orbit: Node3D
var _fit: Button
var _focus: Button
var _undo: Button
var _redo: Button
var _guide: CheckButton
var _zone: MeshInstance3D
var _remembered: Dictionary
var _states: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _revision := -1
var _drag: Dictionary

func setup(owner: Node, form: Control, controls: Array, apply: Callable, camera_state: Dictionary, orbit_root: Node3D, update: Callable) -> void:
	workshop = owner
	rows = controls
	sync = apply
	camera = camera_state
	orbit = orbit_root
	update_camera = update
	var bar := HFlowContainer.new()
	bar.name = "AccessoryFitActions"
	bar.add_theme_constant_override("h_separation", 6)
	form.add_child(bar)
	_fit = Style.action(bar, "FitToSlot", "Fit to slot", fit_to_slot, true)
	_fit.tooltip_text = "Place against the selected body surface. Keep rotation; shrink only if necessary."
	_focus = Style.action(bar, "FocusAccessory", "Frame item", frame_item)
	_undo = Style.action(bar, "UndoAccessoryFit", "Undo", _travel.bind(false))
	_redo = Style.action(bar, "RedoAccessoryFit", "Redo", _travel.bind(true))
	for btn in [_fit, _focus, _undo, _redo]: btn.disabled = true
	_guide = CheckButton.new()
	_guide.name = "ShowAccessoryGuide"
	_guide.text = "Fit guide"
	_guide.tooltip_text = "Green: within the guide. Red: outside the suggested area. You can still save a local draft."
	_guide.disabled = true
	_guide.add_theme_color_override("font_color", Style.INK)
	workshop._show_bounds.get_parent().add_child(_guide)
	_guide.toggled.connect(func(_value: bool): workshop.sync_geometry())
	_zone = wire(workshop.preview.get_parent(), "AccessoryFitZone", SAFE)

static func wire(parent: Node, id: String, color: Color) -> MeshInstance3D:
	var line := MeshInstance3D.new()
	line.name = id
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.hide()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.no_depth_test = true
	line.material_override = mat
	# A sibling, never part of measured or saved geometry.
	parent.add_child(line)
	return line

static func outline(line: MeshInstance3D, box: AABB) -> void:
	if line.get_meta(&"box", AABB()) == box: return
	line.set_meta(&"box", box)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 8:
		for bit in [1,2,4]:
			if (i & bit) == 0:
				mesh.surface_add_vertex(box.get_endpoint(i))
				mesh.surface_add_vertex(box.get_endpoint(i | bit))
	mesh.surface_end()
	line.mesh = mesh

# Rotating a tessellated sphere's box would make a round hat grow at 45°.
# Project the authored ellipsoid or cylinder along each mannequin axis.
static func rounded_bounds(mesh: Mesh, t: Transform3D) -> AABB:
	var radius: float
	var half_height: float
	if mesh is SphereMesh and not mesh.is_hemisphere:
		radius = mesh.radius
		half_height = mesh.height * .5
	elif mesh is CylinderMesh and is_equal_approx(mesh.top_radius, mesh.bottom_radius):
		radius = mesh.top_radius
		half_height = mesh.height * .5
	else:
		return AABB()
	var extent := Vector3.ZERO
	for i in 3:
		var radial := Vector2(t.basis.x[i], t.basis.z[i]).length() * radius
		var vertical := absf(t.basis.y[i]) * half_height
		extent[i] = Vector2(radial, vertical).length() if mesh is SphereMesh else radial + vertical
	return AABB(t.origin - extent, extent * 2.0)

func _read(row: int) -> Vector3:
	return workshop.host._read_avatar_item_vector3_row(rows[row], Vector3.ZERO)

func _write(row: int, value: Vector3) -> void:
	for i in 3:
		(rows[row].get_node(["X", "Y", "Z"][i]) as SpinBox).value = value[i]

func _snapshot() -> Dictionary:
	return {"slot":workshop.slot.selected, "position":_read(0), "rotation":_read(1), "scale":_read(2)}

func _record() -> void:
	var pose := _snapshot()
	var revision := int(workshop.preview.get_meta(&"preview_revision", -1))
	if _revision != revision:
		_revision = revision
		_states.clear()
		_future.clear()
		_remembered = pose
		_drag.clear()
		return
	if _remembered == pose or not _drag.is_empty(): return
	_states.push_back(_remembered)
	if _states.size() > HISTORY: _states.pop_front()
	_remembered = pose
	_future.clear()

func _travel(forward: bool) -> void:
	if not workshop._ready_to_use.call() or not _drag.is_empty() or _revision != int(workshop.preview.get_meta(&"preview_revision", -1)): return
	var take := _future if forward else _states
	if take.is_empty(): return
	var put := _states if forward else _future
	put.append(_snapshot())
	_remembered = take.pop_back()
	workshop.slot.select(_remembered.slot)
	_write(0, _remembered.position)
	_write(1, _remembered.rotation)
	_write(2, _remembered.scale)
	sync.call()
	workshop.message.text = "Redid fit." if forward else "Undid fit."

func _target() -> Dictionary:
	if not is_instance_valid(workshop.player) or not is_instance_valid(workshop.slot) or workshop.slot.selected < 0: return {}
	var key: String = workshop.slot.get_item_text(workshop.slot.selected)
	if not BODY_MESH.has(key): return {}
	var part := workshop.player.get(BODY_MESH[key]) as MeshInstance3D
	if part == null or part.mesh == null: return {}
	var body: AABB = workshop.host._avatar_item_preview_mesh_aabb_in_space(workshop.preview.get_parent(), part)
	if not body.is_finite() or not body.has_volume(): return {}
	var center := body.get_center()
	var size := Vector3(3,3,3)
	var axis := 2
	var sign_value := 1.0
	# Classic head/back reference dimensions; limb slots are Bobux-specific.
	# Here the R6 front decal faces +Z. Legacy Back origins were on +Z too;
	# compensate in the stored offset instead of changing every existing item.
	match key:
		"Head":
			center.y = body.end.y
			size = Vector3(3,4,3)
			axis = 1
		"Back":
			center.z = body.position.z - .75
			size = Vector3(10,7,4.5)
			sign_value = -1.0
		"Torso":
			center.z = body.end.z
		_:
			axis = 0
			sign_value = 1.0 if key.begins_with("Left") else -1.0
			center.x += body.size.x * .5 * sign_value
			size = Vector3(3,3,3)
	var zone := AABB(center - size * .5, size)
	var plane := body.end[axis] if sign_value > 0 else body.position[axis]
	return {"zone":zone, "plane":plane, "axis":axis, "sign":sign_value, "slot":key}

func _inside(zone: AABB, box: AABB) -> bool:
	return zone.grow(.001).encloses(box)

func refresh(geometry: Dictionary) -> void:
	var target := _target() if geometry.get("ok", false) else {}
	var available: bool = not target.is_empty() and workshop.model.selected > 0
	_fit.disabled = not available
	_focus.disabled = not available
	_guide.disabled = not available
	_zone.visible = available and _guide.button_pressed and not workshop._saving
	if not available:
		_undo.disabled = true
		_redo.disabled = true
		workshop._dimensions.add_theme_color_override("font_color", Style.MUTED)
		if camera.erase("focus"): update_camera.call()
		return
	_record()
	_undo.disabled = _states.is_empty()
	_redo.disabled = _future.is_empty()
	var within := _inside(target.zone, geometry.box)
	var tint := SAFE if within else OUT
	if _zone.visible:
		(_zone.material_override as StandardMaterial3D).albedo_color = tint
		outline(_zone, target.zone)
	workshop._dimensions.text += "    ·    " + ("Inside guide" if within else "Outside guide")
	workshop._dimensions.add_theme_color_override("font_color", tint)
	# Keep the world still under the pointer; recenter only after release.
	if camera.has("focus") and _drag.is_empty():
		camera.focus = geometry.box.get_center()
		update_camera.call()

func hide_guide() -> void:
	if is_instance_valid(_zone): _zone.hide()

func fit_to_slot() -> void:
	if _fit.disabled or not workshop._ready_to_use.call(): return
	var info: Dictionary = workshop._measure()
	var target := _target()
	if not info.get("ok", false) or target.is_empty(): return
	_record()
	var axis: int = target.axis
	var normal: float = target.sign
	var zone: AABB = target.zone
	var limit := zone.size - Vector3.ONE * .12
	limit[axis] = absf((zone.end[axis] if normal > 0 else zone.position[axis]) - float(target.plane)) - .10
	var box: AABB = info.box
	var factor := 1.0
	for i in 3:
		if box.size[i] > .00001: factor = minf(factor, limit[i] / box.size[i])
	if factor < 1:
		var scale := _read(2) * factor
		for i in 3: scale[i] = maxf(.05, floorf(scale[i] * 20.0) * .05)
		_write(2, scale)
		# Measure after the real SpinBox step and min/max rules.
		info = workshop._measure()
		if not info.get("ok", false): return
		box = info.box
	var destination := zone.get_center()
	destination[axis] = float(target.plane) + normal * (box.size[axis] * .5 + .026)
	_write(0, _read(0) + destination - box.get_center())
	sync.call()
	_guide.button_pressed = true
	orbit.rotation.y = PI if target.slot == "Back" else 0.0
	frame_item()
	var result: Dictionary = workshop._measure()
	if not result.get("ok", false) or not _inside(zone, result.box):
		workshop.message.text = "Outside the guide after fitting. Adjust the rotation or scale."
		return
	var actual: AABB = result.box
	var near_edge := actual.position[axis] if normal > 0 else actual.end[axis]
	var gap: float = (near_edge - float(target.plane)) * normal
	if gap < -.001 or gap > .058:
		workshop.message.text = "Reached the offset limit. Adjust the position or scale."
	else:
		workshop.message.text = "Aligned to %s. Inspect the fit from the side." % target.slot

func frame_item() -> void:
	if _focus.disabled or not workshop._ready_to_use.call(): return
	var info: Dictionary = workshop._measure()
	if not info.get("ok",false): return
	var box: AABB = info.box
	var viewport := workshop.preview.get_viewport() as SubViewport
	var cam := viewport.get_camera_3d()
	if cam == null: return
	var aspect := float(viewport.size.x) / maxf(1, viewport.size.y)
	var angle: float = atan(tan(deg_to_rad(cam.fov) * .5) * minf(aspect, 1.0))
	camera.focus = box.get_center()
	camera.distance = clampf(.6 * box.size.length() / sin(angle), 1.2, 150.0)
	camera.axis = ""
	camera.dragging = false
	update_camera.call()

# Handle press comes from GUI, not _physics_process. An own-world SubViewport
# can have a null assigned world_3d, and a physics query here can also observe
# stale transforms or a locked space. Intersect the current four padded boxes.
func pick_handle(cam: Camera3D, position: Vector2, size: Vector2) -> String:
	if not is_instance_valid(workshop) or not workshop._ready_to_use.call() or _fit.disabled: return ""
	if not Rect2(Vector2.ZERO, size).has_point(position): return ""
	var handles := workshop.preview.get_node_or_null("AttachmentGizmos") as Node3D
	if handles == null or not handles.is_visible_in_tree(): return ""
	var viewport_size := Vector2((cam.get_viewport() as SubViewport).size)
	if viewport_size.x < 1 or viewport_size.y < 1: return ""
	var cursor := position * viewport_size / size
	var origin := cam.project_ray_origin(cursor)
	var ray := cam.project_ray_normal(cursor)
	var start := origin + ray * cam.near
	var finish := origin + ray * cam.far
	var closest := INF
	var id := ""
	for area in handles.get_children():
		if not area is Area3D or not area.visible or not area.has_meta("is_gizmo"): continue
		# Prefer the closest projected grip when two overlap (front-facing
		# depth handle over the central scale grip, or an edge-on axis).
		var center: Vector2 = cam.unproject_position(area.global_position) * size / viewport_size
		var distance := center.distance_squared_to(position)
		if distance >= closest: continue
		for child in area.get_children():
			var collider := child as CollisionShape3D
			if collider == null or collider.disabled or not collider.shape is BoxShape3D: continue
			var extent: Vector3 = collider.shape.size
			var box := AABB(-extent * .5, extent)
			var local := collider.global_transform.affine_inverse()
			if box.intersects_segment(local * start, local * finish) == null: continue
			id = str(area.name)
			closest = distance
			break
	return id

func begin_handle(id: String, cam: Camera3D, size: Vector2) -> void:
	_drag.clear()
	if not workshop._ready_to_use.call() or _fit.disabled: return
	_record()
	if id == "GizmoScale":
		_drag = {"scale":_read(2), "pixels":Vector2.ZERO}
		return
	var i := ["GizmoX","GizmoY","GizmoZ"].find(id)
	if i < 0: return
	var origin: Vector3 = workshop.preview.global_position
	var unit := Vector3.ZERO
	unit[i] = 1.0
	var axis: Vector3 = workshop.preview.get_parent().global_transform.basis * unit
	var projected := cam.unproject_position(origin + axis) - cam.unproject_position(origin)
	var viewport_size := Vector2((cam.get_viewport() as SubViewport).size)
	if viewport_size.x > 0 and viewport_size.y > 0: projected *= size / viewport_size
	# When looking directly along an axis, vertical dragging remains useful.
	if projected.length_squared() < 100.0:
		projected = Vector2(0, 68) if i == 2 else Vector2(68, 0)
	_drag = {"start":_read(0), "axis":i, "projected":projected, "pixels":Vector2.ZERO}

func move_handle(relative: Vector2) -> void:
	if _drag.is_empty() or not workshop._ready_to_use.call(): return
	# Accumulate from pointer-down; per-motion rounding used to eat slow drags.
	_drag.pixels += relative
	var delta: Vector2 = _drag.pixels
	if _drag.has("scale"):
		_write(2, _drag.scale * clampf(1.0 + (delta.x - delta.y) * .012, .01, 160.0))
	else:
		var value: Vector3 = _drag.start
		var axis: Vector2 = _drag.projected
		value[_drag.axis] += delta.dot(axis) / axis.length_squared()
		_write(0, value)

func end_handle() -> void:
	if _drag.is_empty(): return
	_drag.clear()
	if workshop._ready_to_use.call(): workshop.sync_geometry()
