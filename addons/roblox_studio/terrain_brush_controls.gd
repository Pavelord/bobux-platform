@tool
extends VBoxContainer

## Editor-only placement guide. Never parent the grid or cursor under authored
## Workspace, and never use a generated display mesh as a brush collider.
const GridGuide := preload("res://addons/roblox_studio/studio_grid_guide.gd")
const Surface := preload("res://addons/roblox_runtime/terrain_surface.gd")
const CAMERA_FAR_LIMIT := 16000.0
const Adjustment := preload("res://addons/roblox_studio/terrain_brush_adjustment.gd")
var adjustment := Adjustment.new()
var diameter: SpinBox
var _link: CheckBox
var _proportion := 1.0
var _sizing := false

var pivot: OptionButton
var snapping: OptionButton
var lock: OptionButton
var strength: SpinBox
var ignore_parts: CheckBox
var ignore_water: CheckBox
var auto_material: CheckBox
var flatten_mode: OptionButton
var flatten_plane: OptionButton
var flatten_height: SpinBox
var _plane_info: Label
var _tiles: Control
var _hint: Label
var _editor
var _manual: Control
var _auto: Variant
var _location: Array[SpinBox] = []
var _angles: Array[SpinBox] = []
var _guide: MeshInstance3D
var _cursor: MeshInstance3D
var _last_shape := -1


func configure(editor, ui) -> void:
	_editor = editor
	name = "TerrainBrushControls"
	add_theme_constant_override("separation", 4)
	var fields: GridContainer = ui._grid(self, 2)
	editor._add_label(fields, "Flatten Mode")
	flatten_mode = ui._option(editor, fields, ["Erode to Flat", "Grow to Flat", "Flatten All"], "FlattenMode")
	flatten_mode.select(2)
	editor._add_label(fields, "Brush Size")
	diameter = _spin(fields, "BrushSize", 1, 64, 3, 1)
	diameter.tooltip_text = "Diameter in voxels. Hold B and scroll or drag in the viewport."
	editor._add_label(fields, "Height")
	editor._height_spin = _spin(fields, "height_spin", 1, 64, 2, 1)
	editor._height_spin.tooltip_text = "Box or cylinder height in voxels. Use Ctrl+B and scroll or drag."
	editor._add_label(fields, "")
	_link = CheckBox.new()
	_link.name = "BrushLinkHeight"
	_link.text = "Lock proportions"
	_link.tooltip_text = "Keep the current height / size ratio, rounded to whole voxels."
	_link.add_theme_font_size_override("font_size", 11)
	_link.add_theme_color_override("font_color", Color("#324C62"))
	_link.toggled.connect(_lock_ratio)
	fields.add_child(_link)
	editor._add_label(fields, "Strength")
	strength = _spin(fields, "BrushStrength", 0.1, 1.0, 1.0, 0.1)
	strength.tooltip_text = "Lower values soften the edit. Hold Shift+B and scroll or drag."
	editor._add_label(fields, "Pivot Position")
	pivot = ui._option(editor, fields, ["Center", "Bottom", "Top"], "BrushPivot")
	editor._add_label(fields, "Snapping")
	snapping = ui._option(editor, fields, ["Off", "Voxel"], "BrushSnapping")
	editor._add_label(fields, "Plane Lock")
	lock = ui._option(editor, fields, ["Off", "Auto", "Manual"], "BrushPlaneLock")
	editor._add_label(fields, "Flatten Plane")
	flatten_plane = ui._option(editor, fields, ["Auto", "Fixed"], "FlattenPlane")
	editor._add_label(fields, "Fixed Y Plane")
	flatten_height = _spin(fields, "FlattenHeight", -16000, 16000, 0, 0.25)
	flatten_height.tooltip_text = "World Y in studs. With snapping Off the guide moves freely; edits still use whole voxel layers."
	_plane_info = ui._note(self, "")
	_plane_info.name = "FlattenReadout"
	flatten_height.value_changed.connect(_refresh_plane)
	_manual = VBoxContainer.new()
	_manual.name = "EditPlane"
	_manual.hide()
	add_child(_manual)
	for slot in ["Position", "Rotation"]:
		editor._add_label(_manual, slot + (" (studs)" if slot == "Position" else " (deg)") + "    X / Y / Z")
		var row: GridContainer = ui._grid(_manual, 3)
		for axis in ["X", "Y", "Z"]:
			var limit := 16000 if slot == "Position" else 360
			var field := _spin(row, "Plane" + slot + axis, -limit, limit, 0, 0.5)
			field.tooltip_text = "Plane " + slot + " " + axis
			field.value_changed.connect(_refresh_plane)
			if slot == "Position":
				_location.append(field)
			else:
				_angles.append(field)
	ui._choice(editor, _manual, "Reset Plane", "ResetTerrainPlane", _reset)
	lock.item_selected.connect(_mode_changed)
	ignore_water = _flag("Ignore Water", "IgnoreWater", false)
	ignore_parts = _flag("Ignore Parts", "IgnoreParts", true)
	auto_material = _flag("Auto Material", "AutoMaterial", false)
	# Brush Size covers every valid half-voxel radius. Keep the legacy
	# binding for saved/editor macros, not as a duplicate visible field.
	var fine: GridContainer = ui._grid(self, 2)
	fine.hide()
	var radius := _spin(fine, "radius_spin", 0.5, 32, 1.5, 0.5)
	editor._radius_spin = radius
	radius.value_changed.connect(func(r: float): diameter.value = r * 2.0)
	diameter.value_changed.connect(func(d: float): radius.set_value_no_signal(d * 0.5))
	diameter.value_changed.connect(_resize_linked.bind(false))
	editor._height_spin.value_changed.connect(_resize_linked.bind(true))
	editor._studio.viewport_container_node.mouse_exited.connect(_hide_cursor)
	visibility_changed.connect(_visibility)
	tree_exiting.connect(clear)


func attach(tiles: Control, hint: Label) -> void:
	_tiles = tiles
	_hint = hint
	for option in [_editor._brush_shape, _editor._brush_mode_option, _editor._paint_mode_option, flatten_plane, flatten_mode, snapping]:
		option.item_selected.connect(refresh_controls)
	refresh_controls()


func _lock_ratio(enabled: bool) -> void:
	if enabled:
		_proportion = _editor._height_spin.value / diameter.value


func _resize_linked(value: float, from_height: bool) -> void:
	if _sizing or not _link.button_pressed or not _link.is_visible_in_tree(): return
	_sizing = true
	# Always use the ratio from the moment the lock was set. Deriving it
	# again after rounding each slider tick would make the brush drift.
	var tall: SpinBox = _editor._height_spin
	if from_height:
		tall.value = minf(value, roundf(diameter.max_value * _proportion))
		diameter.value = roundf(tall.value / _proportion)
	else:
		diameter.value = minf(value, roundf(tall.max_value / _proportion))
		tall.value = roundf(diameter.value * _proportion)
	_sizing = false


func _row(field: Control, shown: bool) -> void:
	# Dock fields are pairs in a two-column GridContainer.
	if field.get_parent() is HBoxContainer and field is SpinBox:
		field = field.get_parent() as Control
	field.visible = shown
	var title := field.get_parent().get_child(field.get_index() - 1) as Label
	if title != null:
		title.visible = shown


func refresh_controls(_index: int = 0) -> void:
	var mode: String = _editor._active_mode
	if mode.is_empty(): mode = "add"
	if mode == "region": return
	var draw := mode in ["add", "grow"]
	var paint := mode == "paint"
	var stamp := mode == "fill"
	var flat := mode == "flatten"
	var sources: bool = paint or stamp or (draw and _editor._brush_mode_option.selected == 0)
	var replace: bool = paint and _editor._paint_mode_option.selected == 1
	_row(_editor._brush_mode_option, draw)
	_row(_editor._brush_shape, not stamp)
	_row(_editor._material_option, sources)
	_row(_editor._paint_mode_option, paint)
	_row(_editor._replace_from, replace)
	_editor._replace_from.disabled = not replace
	_editor._material_option.get_parent().visible = sources
	_tiles.visible = sources
	_row(_editor._height_spin, stamp or _editor._brush_shape.selected != 0)
	var show_link: bool = not stamp and _editor._brush_shape.selected != 0
	if not show_link: _link.button_pressed = false
	_row(_link, show_link)
	_row(strength, mode in ["flatten", "grow", "smooth"])
	_row(pivot, not stamp)
	_row(snapping, not stamp)
	_row(lock, not flat)
	_manual.visible = not flat and lock.selected == 2
	_row(flatten_mode, flat)
	_row(flatten_plane, flat)
	_row(flatten_height, flat and flatten_plane.selected == 1)
	_plane_info.visible = flat
	auto_material.visible = draw and sources
	if flat:
		_hint.text = [
			"Lower land above the plane. Lower surfaces stay unchanged.",
			"Raise land below the plane, using each column's own material.",
			"Level the land on both sides of the plane. Empty space stays empty."
		][flatten_mode.selected]
	elif draw:
		_hint.text = "Drag to shape terrain. Hold Ctrl to reverse the mode, or Shift to smooth."
	elif paint:
		_hint.text = "Only the source material is changed." if replace else "Drag across existing terrain to change its material."
	elif stamp:
		_hint.text = "Stamp a grid-aligned box above the target voxel."
	else:
		_hint.text = "Drag across sharp ridges or hollows to soften them."
	_auto = null
	_hide_cursor()
	_refresh_plane()


func _spin(parent: Control, n: String, lo: float, hi: float, v: float, inc: float) -> SpinBox:
	var s: SpinBox = _editor._make_generator_spin(lo, hi, v)
	s.name = n
	s.step = inc
	s.value = v
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 54
	s.get_line_edit().add_theme_font_size_override("font_size", 12)
	if n in ["BrushSize", "height_spin", "BrushStrength"]:
		var line := HBoxContainer.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(line)
		var slider := HSlider.new()
		slider.name = n + "Slider"
		slider.custom_minimum_size = Vector2(60, 22)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.scrollable = false
		line.add_child(slider)
		s.size_flags_horizontal = Control.SIZE_SHRINK_END
		line.add_child(s)
		s.share(slider)
	else:
		parent.add_child(s)
	return s


func _flag(title: String, n: String, initial: bool) -> CheckBox:
	var c := CheckBox.new()
	c.name = n
	c.text = title
	c.button_pressed = initial
	c.add_theme_font_size_override("font_size", 12)
	c.add_theme_color_override("font_color", Color("#324C62"))
	add_child(c)
	return c


func _reset() -> void:
	for f in _location + _angles:
		f.set_value_no_signal(0.0)
	_refresh_plane()


func _mode_changed(index: int) -> void:
	_manual.visible = index == 2 and _editor._active_mode != "flatten"
	_auto = null
	_hide_cursor()
	_refresh_plane()


func _visibility() -> void:
	if not is_visible_in_tree():
		clear()


func _hide_cursor() -> void:
	if is_instance_valid(_cursor):
		_cursor.hide()


func clear() -> void:
	adjustment.clear()
	_auto = null
	for obj in [_cursor, _guide]:
		if is_instance_valid(obj):
			obj.hide()
			obj.queue_free()
	_cursor = null
	_guide = null
	_last_shape = -1


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _editor.is_brush_active() or _editor._active_mode == "region":
		return
	if adjustment.observe(self,event):
		get_viewport().set_input_as_handled()
		return
	if not _editor._stroke_active:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_editor.rollback_stroke()
		_hide_cursor()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var frame: Control = _editor._studio.viewport_container_node
		if not frame.get_global_rect().has_point(event.position):
			_editor.end_stroke()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_inside_tree() and is_visible_in_tree() and _editor != null:
		adjustment.clear()
		if _editor._stroke_active and _editor._active_mode != "region":
			_editor.rollback_stroke()
		_hide_cursor()


func _width() -> float:
	return _editor._grid.cell_size.x if is_instance_valid(_editor._grid) else _editor.TERRAIN_CELL_SIZE


func _manual_frame() -> Transform3D:
	var radians := Vector3(_angles[0].value, _angles[1].value, _angles[2].value) * (PI / 180.0)
	var point := Vector3(_location[0].value, _location[1].value, -_location[2].value)
	var unit: float = _editor._studio._get_workspace_stud_scale()
	var frame := Transform3D(Basis.from_euler(radians * Vector3(-1,-1,1)), point * unit)
	return _editor._workspace.global_transform * frame


func _refresh_plane(_value: float = 0.0) -> void:
	if is_instance_valid(_guide):
		_guide.hide()
	if not is_visible_in_tree() or not _editor.is_brush_active() or not is_instance_valid(_editor._workspace):
		return
	if _editor._active_mode == "flatten":
		if flatten_plane.selected == 1:
			_flat_grid(_fixed_level())
		else:
			_plane_info.text = "Auto: click a surface to set the level for one drag."
	elif lock.selected == 2:
		_place_grid(_manual_frame())


func _anchor() -> Node3D:
	return _editor._grid if is_instance_valid(_editor._grid) else _editor._workspace


func _fixed_level() -> int:
	var unit: float = _editor._studio._get_workspace_stud_scale()
	var world: Vector3 = _editor._workspace.to_global(Vector3.UP * (flatten_height.value * unit))
	return roundi(_anchor().to_local(world).y / _width()) - 1


func _flat_grid(level: int) -> Plane:
	var anchor := _anchor()
	var frame := anchor.global_transform.translated_local(Vector3.UP * ((level + 1) * _width()))
	var unit: float = _editor._studio._get_workspace_stud_scale()
	var studs: float = _editor._workspace.to_local(frame.origin).y / maxf(0.001, unit)
	var label_text := "Voxel plane: Y = %.2f studs" % studs
	# Do not invent fractional occupancy for existing integer maps. A
	# free guide can move to a fractional Y; the same quantized layer used
	# by the edit operation is always shown alongside that visual guide.
	if flatten_plane.selected == 1 and snapping.selected == 0:
		var requested := flatten_height.value
		frame.origin = _editor._workspace.to_global(Vector3.UP * (requested * unit))
		if not is_equal_approx(requested, studs):
			label_text = "Guide Y: %.2f  |  Voxel Y: %.2f studs" % [requested,studs]
	var normal := frame.basis.y.normalized()
	_place_grid(frame)
	if _plane_info.text != label_text:
		_plane_info.text = label_text
	return Plane(normal, normal.dot(frame.origin))


func _flat_aim(origin: Vector3, direction: Vector3, reach: float) -> Variant:
	var layer: int
	if _editor._stroke_active and _editor._flatten_target != null:
		layer = int(_editor._flatten_target)
	elif flatten_plane.selected == 1:
		layer = _fixed_level()
	else:
		var start: Variant = _surface(origin, direction, reach)
		if not start is Vector3:
			if is_instance_valid(_guide): _guide.hide()
			return null
		layer = roundi(_anchor().to_local(start).y / _width()) - 1
	return _flat_grid(layer).intersects_ray(origin, direction)


func _place_grid(frame: Transform3D) -> void:
	var parent: Node = _editor._workspace.get_parent()
	if not is_instance_valid(_guide):
		_guide = GridGuide.create(_width())
		_guide.name = "TerrainBrushPlane"
		var shader := _guide.material_override as ShaderMaterial
		shader.set_shader_parameter("minor_color", Color("#CCDDF5"))
		shader.set_shader_parameter("major_color", Color.WHITE)
		parent.add_child(_guide)
	_guide.global_transform = frame
	_guide.show()


func _surface(origin: Vector3, direction: Vector3, reach: float) -> Variant:
	var world: World3D = _editor._studio.camera.get_world_3d()
	var excluded: Array[RID] = []
	var water := not ignore_water.button_pressed
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * reach, 1 | (Surface.WATER_LAYER if water else 0))
	query.collide_with_areas = water
	for i in 24:
		query.exclude = excluded
		var hit := world.direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		var item := hit.get("collider") as Node
		if item != null and (item is GridMap or item.has_meta("bobux_terrain_surface")
				or item.is_in_group("bobux_imported_solid_terrain") or (water and item.is_in_group("roblox_water"))):
			return (hit.position as Vector3) - (hit.normal as Vector3) * 0.001
		if not ignore_parts.button_pressed and not item is Area3D:
			return hit.position
		excluded.append(hit.rid)
	# Drawing works on a clean world, even when ignoring a thick baseplate.
	return Plane(Vector3.UP, _editor._workspace.global_position.y).intersects_ray(origin, direction)


func aim(invert: bool = false, smooth: bool = false) -> Vector3:
	var host: Node = _editor._studio
	var camera: Camera3D = host.camera
	var mouse: Vector2 = host.studio_viewport_mouse_position
	var origin := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	var reach := minf(CAMERA_FAR_LIMIT, camera.far / maxf(0.001, direction.dot(-camera.global_basis.z.normalized())))
	var target: Variant
	var flat: bool = _editor._active_mode == "flatten"
	if flat:
		target = _flat_aim(origin, direction, reach)
	elif lock.selected == 2:
		var frame := _manual_frame()
		var n := frame.basis.y.normalized()
		target = Plane(n, n.dot(frame.origin)).intersects_ray(origin, direction)
		_place_grid(frame)
	elif lock.selected == 1:
		if not _editor._stroke_active or _auto == null:
			var start: Variant = _surface(origin, direction, reach)
			if start is Vector3:
				# Lock this stroke to a plane facing the camera at press time.
				var facing := camera.global_basis.z.normalized()
				_auto = Plane(facing, facing.dot(start))
				_place_grid(Transform3D(Basis(camera.global_basis.x.normalized(), facing, -camera.global_basis.y.normalized()), start))
			else:
				_auto = null
		if _auto != null:
			target = (_auto as Plane).intersects_ray(origin, direction)
	else:
		target = _surface(origin, direction, reach)
	if not target is Vector3 or not target.is_finite() or origin.distance_to(target) > reach:
		_hide_cursor()
		return Vector3.INF
	var anchor := _anchor()
	var width := _width()
	var center := anchor.to_local(target)
	var radius: float = _editor._radius_spin.value
	var shape: int = _editor._brush_shape.selected
	var height: float = radius * 2.0 if shape == 0 else _editor._height_spin.value
	if _editor._active_mode == "fill":
		height = _editor._height_spin.value
		var span := ceilf(radius) * 2.0 + 1.0
		var aligned := ((center / width).floor() + Vector3(0.5, height * 0.5, 0.5)) * width
		_draw_cursor(anchor.to_global(aligned), Vector3(span, height, span) * width, 1)
		return target
	var offset := 0.0 if pivot.selected == 0 else height * width * (0.5 if pivot.selected == 1 else -0.5)
	if not flat:
		center.y += offset
	if snapping.selected == 1:
		var keep_y := center.y
		center = ((center / width).floor() + Vector3.ONE * 0.5) * width
		if flat: center.y = keep_y
	var cursor := anchor.to_global(center + (Vector3.UP * offset if flat else Vector3.ZERO))
	var dimensions := Vector3(radius * 2.0, height, radius * 2.0) * width
	# Reject Add near the lens rather than stamping terrain through the camera.
	# Include half a voxel for snapping/mesh extent and the actual near plane.
	var clearance := dimensions * 0.5 + Vector3.ONE * (width * 0.5 + camera.near)
	var eye := (origin - cursor).abs()
	if _editor._effective_mode(invert, smooth) == "add" and eye.x <= clearance.x and eye.y <= clearance.y and eye.z <= clearance.z:
		_hide_cursor()
		return Vector3.INF
	_draw_cursor(cursor, dimensions, shape)
	return anchor.to_global(center)


func _draw_cursor(point: Vector3, dimensions: Vector3, kind: int) -> void:
	if not is_instance_valid(_cursor):
		_cursor = MeshInstance3D.new()
		_cursor.name = "TerrainBrushCursor"
		_cursor.set_meta("bobux_editor_only", true)
		_cursor.add_to_group("bobux_editor_only")
		_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_cursor.material_override = mat
		_editor._workspace.get_parent().add_child(_cursor)
	if _last_shape != kind:
		_last_shape = kind
		if kind == 0:
			_cursor.mesh = SphereMesh.new()
		elif kind == 1:
			_cursor.mesh = BoxMesh.new()
		else:
			var cylinder := CylinderMesh.new()
			cylinder.height = 1.0
			_cursor.mesh = cylinder
	var mode: String = _editor._effective_mode(Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META), Input.is_key_pressed(KEY_SHIFT))
	var tint := Color("#FF765F") if mode in ["subtract", "erode"] else Color("#5CC3FF")
	if mode == "flatten" and flatten_mode.selected == 0:
		tint = Color("#FF765F")
	if mode == "paint" or mode == "replace":
		tint = _editor.MATERIALS[_editor._material_option.selected].color
	tint.a = 0.35
	(_cursor.material_override as StandardMaterial3D).albedo_color = tint
	var size := _cursor.mesh.get_aabb().size
	_cursor.global_transform = Transform3D(Basis.from_scale(dimensions / size), point)
	_cursor.show()
