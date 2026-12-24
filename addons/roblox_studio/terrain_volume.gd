@tool
extends VBoxContainer
## The Edit grid dispatches brushes, legacy region tools, and one shared
## selection. Every volume action reads the same local voxel grid as Draw.
const Tiles := preload("res://addons/roblox_studio/terrain_material_tiles.gd")
const Water := preload("res://addons/roblox_studio/terrain_water_controls.gd")
const Box := preload("res://addons/roblox_studio/terrain_region.gd")
const Edit := preload("res://addons/roblox_studio/terrain_volume_edits.gd")
const RotationRings := preload("res://addons/roblox_studio/terrain_rotation_rings.gd")
const Colors := preload("res://addons/roblox_runtime/terrain_material_colors.gd")
const Gizmo := preload("res://addons/roblox_studio/terrain_volume_gizmo.gd")
const TOOLS := [
	["Select", "select"], ["Transform", "transform"], ["Fill", "volume_fill"],
	["Sea Level", "sea_level"], ["Draw", "add"], ["Sculpt", "grow"],
	["Smooth", "smooth"], ["Paint", "paint"], ["Flatten", "flatten"],
]
const Z_FLIP := Vector3(1,1,-1)
var _editor
var _pages: Array
var _tabs: Array
var _buttons := {}
var _mode := ""
var _gizmo := Gizmo.new()
var _rings := RotationRings.new()
var _source_basis := Basis.IDENTITY
var _camera_state := []
var _title: Label
var _extent: Array[SpinBox] = []
var _position: Array[SpinBox] = []
var _snap: CheckBox
var _details: Label
var _groups := {}
var _target: OptionButton
var _source: OptionButton
var _operation: OptionButton
var _angles: Array[SpinBox] = []
var _rotation := Basis.IDENTITY
var _live: CheckBox
var _ghost: MeshInstance3D
var _delay: Timer
var _copy: CheckBox
var _paste_air: CheckBox
var _original := {}
var _origin_caption: Label
var _selection := {}
var _sea := {}
var _updating := false


func configure(editor, ui, tools: GridContainer, pages: Array, tabs: Array) -> void:
	_editor = editor
	_pages = pages
	_tabs = tabs
	name = "TerrainVolume"
	hide()
	for item in TOOLS:
		var key: String = item[1]
		var btn: Button = ui._choice(editor, tools, item[0], "TerrainTool_" + key, _activate.bind(key), true)
		_buttons[key] = btn
		if key in ["add","grow","smooth","paint","flatten"]:
			editor._brush_buttons[key] = btn
	for tab in _tabs:
		tab.pressed.connect(hide)
	_title = ui._note(self, "")
	_title.add_theme_font_size_override("font_size", 13)
	_fields(ui, _extent, "Size", Vector3(64,32,64))
	_fields(ui, _position, "Position", Vector3.ZERO)
	_snap = _option(self, "Snap to Voxels", "SnapToVoxels", true)
	_snap.toggled.connect(_refresh)
	_details = ui._note(self, "")
	for key in ["select", "transform", "volume_fill", "sea_level"]:
		var group := VBoxContainer.new()
		group.name = key.capitalize().replace(" ", "") + "Actions"
		add_child(group)
		_groups[key] = group
	var sea: GridContainer = ui._grid(_groups.sea_level, 2)
	var dry: Button = ui._choice(editor, sea, "Evaporate", "SeaEvaporate", _apply.bind("Remove Water"))
	dry.tooltip_text = "Remove water inside the selected region. Dry land stays unchanged."
	var wet: Button = ui._choice(editor, sea, "Create", "SeaCreate", _apply.bind("Add Water"), false, true)
	wet.tooltip_text = "Only fill empty cells. Existing terrain and Parts stay in place."
	var water := Water.new()
	_groups.sea_level.add_child(water)
	water.configure(editor,ui)
	var fill: GridContainer = ui._grid(_groups.volume_fill, 2)
	editor._add_label(fill, "Mode")
	_operation = ui._option(editor, fill, ["Fill", "Replace"], "FillMode")
	editor._add_label(fill, "Source")
	_source = ui._material(editor, fill)
	_source.name = "FillSource"
	_source.disabled = true
	_operation.item_selected.connect(func(index: int): _source.disabled = index == 0)
	editor._add_label(fill, "Material")
	_target = ui._material(editor, fill)
	_target.name = "FillTarget"
	var tiles := Tiles.new()
	_groups.volume_fill.add_child(tiles)
	tiles.configure(editor,"Swatch",_target)
	ui._choice(editor, _groups.volume_fill, "Apply", "ApplyFill", _apply.bind("Mode"), false, true)
	var select: GridContainer = ui._grid(_groups.select, 2)
	ui._choice(editor, select, "Move / Scale", "MoveSelection", _activate.bind("transform"))
	ui._choice(editor, select, "Duplicate", "CopySelection", _duplicate_region)
	ui._choice(editor, select, "Fill", "FillSelection", _activate.bind("volume_fill"))
	ui._choice(editor, select, "Delete", "DeleteSelection", _apply.bind("Delete"))
	_origin_caption = ui._note(_groups.transform, "")
	ui._choice(editor, _groups.transform, "Use bounds as source", "ResetSource", _capture)
	var group: Control = _groups.transform
	editor._add_label(group, "Rotation (deg)  X  /  Y  /  Z")
	var axes: GridContainer = ui._grid(group, 3)
	for i in 3:
		var angle: SpinBox = editor._make_generator_spin(-360,360,0)
		angle.step = 0.1
		angle.name = "VolumeRotation" + "XYZ"[i]
		angle.tooltip_text = "Rotation " + "XYZ"[i] + " around selection center"
		angle.custom_minimum_size.x = 57
		angle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		angle.get_line_edit().add_theme_font_size_override("font_size",12)
		angle.value_changed.connect(_rotate)
		axes.add_child(angle)
		_angles.append(angle)
	_live = _option(group, "Live preview", "LiveEdit", true)
	_live.tooltip_text = "Preview changes as you edit. Apply commits one Undo step."
	_live.toggled.connect(_refresh)
	_delay = Timer.new()
	_delay.one_shot = true
	_delay.wait_time = 0.12
	_delay.timeout.connect(_preview)
	add_child(_delay)
	_copy = _option(_groups.transform, "Keep original", "CopyInsteadOfMove", false)
	_paste_air = _option(_groups.transform, "Merge Empty", "ReplaceWithAir", false)
	_paste_air.tooltip_text = "Allow empty voxels from the selection to erase the destination."
	ui._choice(editor, _groups.transform, "Apply", "ApplyTransform", _transform, false, true)
	ui._note(self, "Drag a colored handle to resize. Drag the white center to move, or draw a new footprint on the map.")
	var actions: GridContainer = ui._grid(self, 2)
	ui._choice(editor, actions, "Reset", "ResetBounds", _reset)
	ui._choice(editor, actions, "Done", "FinishVolume", _done)
	visibility_changed.connect(_watch)
	tree_exiting.connect(_cleanup)
	editor.terrain_context_changed.connect(_context)
	set_process(false)


func _fields(ui, list: Array[SpinBox], title: String, initial: Vector3) -> void:
	_editor._add_label(self, title + " (studs)     X   /   Y   /   Z")
	var axes: GridContainer = ui._grid(self,3)
	for i in 3:
		var field: SpinBox = _editor._make_generator_spin(-100000,100000,initial[i])
		field.step = 0.01
		field.name = "Volume" + title + "XYZ"[i]
		field.tooltip_text = title + " " + "XYZ"[i] + " in studs"
		field.custom_minimum_size.x = 57
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.get_line_edit().add_theme_font_size_override("font_size",12)
		field.value_changed.connect(_refresh)
		axes.add_child(field)
		list.append(field)


func _option(parent: Control, label: String, key: String, initial: bool) -> CheckBox:
	var box := CheckBox.new()
	box.name = key
	box.text = label
	box.button_pressed = initial
	box.add_theme_font_size_override("font_size", 12)
	box.add_theme_color_override("font_color", Color("#324C62"))
	parent.add_child(box)
	return box


func _activate(key: String) -> void:
	if not _editor._can_edit():
		return
	_editor.deactivate()
	_editor.cancel_confirmation()
	if _editor._brush_buttons.has(key):
		_tabs[0].pressed.emit()
		_editor._select_brush_mode(key, _buttons[key])
		return
	for page in _pages:
		page.hide()
	for tab in _tabs:
		tab.set_pressed_no_signal(false)
	_mode = key
	_cleanup()
	for k in _groups:
		_groups[k].visible = _mode == k
	show()
	set_process(true)
	var state := _sea if _mode == "sea_level" else _selection
	if state.is_empty():
		_reset()
	else:
		_snap.set_pressed_no_signal(state.snap)
		_set_bounds(state.center, state["size"])
	_title.text = _buttons[key].text
	_editor.toggle_region_tool(self, _buttons[key])
	if key == "transform":
		_copy.set_pressed_no_signal(false)
		_paste_air.set_pressed_no_signal(false)
		_capture()
	_refresh()


func _duplicate_region() -> void:
	_activate("transform")
	_copy.set_pressed_no_signal(true)


func _unit() -> float:
	return maxf(0.001, _editor._studio._get_workspace_stud_scale())


func _width() -> float:
	return _editor._grid.cell_size.x if is_instance_valid(_editor._grid) else _editor.TERRAIN_CELL_SIZE


func _anchor() -> Node3D:
	return _editor._grid if is_instance_valid(_editor._grid) else _editor._workspace


func _get_values(fields: Array[SpinBox]) -> Vector3:
	return Vector3(fields[0].value, fields[1].value, fields[2].value)


func _set_bounds(center: Vector3, size: Vector3) -> void:
	_updating = true
	for i in 3:
		_extent[i].step = 0.01
		_position[i].step = 0.01
		_extent[i].set_value_no_signal(size[i])
		_position[i].set_value_no_signal(center[i])
	_updating = false
	_refresh()


func _reset() -> void:
	_snap.set_pressed_no_signal(true)
	_set_bounds(Vector3.ZERO, Vector3(64,32,64))


func _oriented() -> bool:
	return _mode == "transform" and not _rotation.is_equal_approx(Basis.IDENTITY)


func _bounds(local_frame: bool = false) -> Dictionary:
	# Select cells by their centers even when free-sized bounds are not
	# aligned to the voxel lattice. Snap both box faces, not its midpoint.
	var step := _width() / _unit()
	var size := _get_values(_extent).clamp(Vector3.ONE * step, Vector3(Box.LIMIT) * step)
	var center := (_get_values(_position) * Z_FLIP).clampf(-Box.CENTER_LIMIT * step, Box.CENTER_LIMIT * step)
	# Keep the entered dimensions local. Only the shared integer selection
	# and voxel operations use a rounded, world-aligned enclosing box.
	if _oriented() and not local_frame:
		var span := _rotation.x.abs()*size.x + _rotation.y.abs()*size.y + _rotation.z.abs()*size.z
		size = span.clamp(Vector3.ONE * step, Vector3(Box.LIMIT) * step)
	if _snap.button_pressed:
		size = (size / step).round() * step
		if local_frame and _oriented():
			# An odd enclosing width must not shift the displayed rotation pivot.
			center = (center * (2.0 / step)).round() * (step * 0.5)
		else:
			center = ((center - size * 0.5) / step).round() * step + size * 0.5
	var origin := Vector3i(((center - size * 0.5) / step - Vector3.ONE * 0.50001).ceil())
	var end := Vector3i(((center + size * 0.5) / step - Vector3.ONE * 0.50001).ceil())
	var dims := (end - origin).clamp(Vector3i.ONE,Box.LIMIT)
	return {"center":center * Z_FLIP, "size":size, "start":origin, "extent":dims, "snap":_snap.button_pressed}


func _refresh(_change: Variant = null) -> void:
	if _updating or not is_visible_in_tree() or not is_instance_valid(_editor._workspace):
		return
	var step := (_width() / _unit()) if _snap.button_pressed else 0.01
	var state := _bounds()
	var shown := _bounds(true) if _oriented() else state
	if _mode == "sea_level": _sea = state
	else: _selection = state
	_updating = true
	for i in 3:
		var half_step := _snap.button_pressed and roundi(shown.center[i] * 2.0 / step) % 2 != 0
		var limit := (Box.CENTER_LIMIT - (0.5 if half_step else 0.0)) * _width() / _unit()
		_extent[i].min_value = _width() / _unit()
		_extent[i].max_value = Box.LIMIT[i] * _width() / _unit()
		_position[i].min_value = -limit
		_position[i].max_value = limit
		_extent[i].step = step
		_position[i].step = step
		_extent[i].set_value_no_signal(shown["size"][i])
		_position[i].set_value_no_signal(shown.center[i])
	_updating = false
	_details.text = "%d x %d x %d voxels  |  %.2f studs / voxel" % [
		state.extent.x, state.extent.y, state.extent.z, _width() / _unit()]
	if _oriented():
		_details.text = "Local size · voxel envelope\n" + _details.text
	if _mode in ["select","transform"]:
		_details.text += "\nResize: Ctrl both sides · Shift proportional"
	if not _snap.button_pressed:
		_details.text += "\nFree bounds; edits affect voxel centers inside the box."
	_redraw(state)
	_clear_preview()
	if _mode == "transform" and _live.button_pressed and not _original.is_empty():
		_delay.start()


func _redraw(state: Dictionary) -> void:
	if state.is_empty() or not is_instance_valid(_editor._workspace) or not is_instance_valid(_editor._studio.camera):
		return
	if _oriented(): state = _bounds(true)
	_gizmo.draw(_editor._studio.camera, _editor._workspace.get_parent(), _anchor(),
			state.center * Z_FLIP * _unit(), state["size"] * _unit(), _rotation)
	if _mode=="transform":
		_rings.draw(_gizmo,_editor._studio.camera,_anchor(),state.center*Z_FLIP*_unit(),state["size"]*_unit(),_get_values(_angles))
		_gizmo.draw_arrows(_editor._studio.camera,_anchor(),state.center*Z_FLIP*_unit(),_rotation,_rings.nodes)
	elif not _rings.nodes.is_empty():
		_rings.clear()


func _process(_delta: float) -> void:
	if not is_instance_valid(_editor._studio) or not is_instance_valid(_editor._studio.camera):
		return
	var camera: Camera3D = _editor._studio.camera
	var now := [camera.global_transform, camera.fov, camera.size, camera.projection, camera.get_viewport().size]
	if now != _camera_state:
		_camera_state = now
		_redraw(_sea if _mode == "sea_level" else _selection)


func _watch() -> void:
	if not is_visible_in_tree():
		_cleanup()
		set_process(false)
	else:
		set_process(true)


func _context() -> void:
	_refresh()
	if is_visible_in_tree() and _mode == "transform" and not Edit.current(_editor._grid, _original):
		_original = {}
		_clear_preview()
		_origin_caption.text = "Select a non-empty source again."


func select_footprint(world: Vector3, initial: bool) -> void:
	select_modified(world, initial, false, false)


func select_modified(world: Vector3, initial: bool, symmetric: bool, proportional: bool) -> void:
	var camera: Camera3D = _editor._studio.camera
	var anchor := _anchor()
	var pixel: Vector2 = _editor._studio.studio_viewport_mouse_position
	var point := anchor.to_local(world)
	if initial:
		var state := _bounds(true)
		_gizmo.begin(camera, anchor, pixel, point, state.center * Z_FLIP * _unit(), state["size"] * _unit(), _rotation)
		# The existing centre/resize handles always win over an arc.
		_rings._axis = -1
		if _mode=="transform" and _gizmo._drag<0:
			if _rings.begin(camera,pixel,_get_values(_angles)) or _gizmo.begin_axis(camera,anchor,pixel):
				_redraw(state)
				return
	elif _mode=="transform" and _rings._axis>=0:
		_angles[_rings._axis].value = _rings.angle(camera,pixel,_editor._studio)
		return
	var scale_handles := _mode in ["select","transform"]
	var region := _gizmo.bounds(camera, anchor, pixel, point, _width(), _snap.button_pressed,
			scale_handles and symmetric, scale_handles and proportional)
	_set_bounds(region.get_center() * Z_FLIP / _unit(), region.size / _unit())


func release_drag() -> void:
	if _rings._axis < 0 and _gizmo._drag < Gizmo.MOVE_OFFSET: return
	_rings._axis = -1
	_gizmo._drag = -1
	if is_visible_in_tree() and _mode=="transform": _redraw(_bounds())


func release_selector() -> void:
	if _buttons.has(_mode):
		_buttons[_mode].set_pressed_no_signal(false)
	if is_visible_in_tree():
		hide()


func _apply(action: String) -> void:
	if not is_visible_in_tree() or not _editor._can_edit():
		return
	var state := _bounds()
	if action == "Mode":
		action = "Replace" if _operation.selected == 1 else "Fill"
	var delta := Edit.region(_editor, state.start, state.extent, action, _source.selected, _target.selected)
	_editor._update_status("%s: %d voxels changed" % [action, delta] if delta >= 0 else "Box out of range; resize and retry")
	_refresh()


func _done() -> void:
	_tabs[0].pressed.emit()


func _cleanup() -> void:
	_rings.clear()
	_rotation = Basis.IDENTITY
	_source_basis = Basis.IDENTITY
	for angle in _angles: angle.set_value_no_signal(0.0)
	_gizmo.remove()
	_clear_preview()
	_original = {}
	_camera_state = []


func _clear_preview() -> void:
	if is_instance_valid(_delay):
		_delay.stop()
	if is_instance_valid(_ghost):
		_ghost.hide()
		_ghost.queue_free()
	_ghost = null


func _preview() -> void:
	if not is_visible_in_tree() or _mode != "transform" or not _live.button_pressed or _original.is_empty():
		return
	var state := _bounds()
	var size: Vector3i = state.extent
	if not Edit.current(_editor._grid, _original):
		return
	var cells := Edit.raster(_original, size, _delta_rotation())
	if cells.is_empty():
		return
	# A batched preview is disposable, never a second physical GridMap.
	# A stride bounds the sample cost for very dense selections.
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var palette := Colors.resolve(_editor._properties())
	var water := Colors.Palette.water_values(_editor._properties())
	var stride := maxi(1, ceili(cells.size() / 12000.0))
	var i := 0
	for p: Vector3i in cells:
		i += 1
		if i % stride != 0:
			continue
		points.append((Vector3(p + state.start) + Vector3.ONE * 0.5) * _width())
		var color: Color = water.WaterColor if cells[p]==Colors.Net.WATER else palette[cells[p]].color
		colors.append(color.lerp(Color(0.34,0.84,1.0), 0.25))
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0,1.0,1.0,0.75)
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.point_size = 7.0
	mat.use_point_size = true
	mat.no_depth_test = true
	_ghost = MeshInstance3D.new()
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.name = "TerrainTransformPreview"
	_ghost.set_meta("bobux_editor_only", true)
	_ghost.add_to_group("bobux_editor_only")
	_ghost.mesh = mesh
	_ghost.material_override = mat
	_editor._workspace.get_parent().add_child(_ghost)
	_ghost.global_transform = _anchor().global_transform


func _rotate(_angle: float) -> void:
	var angles := _get_values(_angles) * (PI / 180.0) * Vector3(-1,-1,1)
	_rotation = Basis.from_euler(angles, EULER_ORDER_XYZ)
	_refresh()


func _delta_rotation() -> Basis:
	# A committed raster is already in the displayed frame. Reapplying
	# without changes must not rotate it twice or accumulate drift.
	if _rotation.is_equal_approx(_source_basis):
		return Basis.IDENTITY
	return _rotation * _source_basis.transposed()


func _capture(after_apply: bool = false) -> void:
	var state := _bounds()
	_original = Edit.capture(_editor._grid, state.start, state.extent)
	if after_apply:
		_source_basis = _rotation
		_refresh()
	else:
		_source_basis = Basis.IDENTITY
		_rotation = Basis.IDENTITY
		for angle in _angles: angle.set_value_no_signal(0.0)
		_set_bounds(state.center, state["size"])
	if _original.is_empty():
		_origin_caption.text = "Empty selection. Place bounds over land or water, then set a source."
	else:
		_origin_caption.text = "Drag arrows to move, spheres to resize or rings to rotate. Apply commits one edit."


func _transform() -> void:
	if not is_visible_in_tree() or not _editor._can_edit():
		return
	var state := _bounds()
	var changed := Edit.transform(_editor, _original, state.start, state.extent, _delta_rotation(), _copy.button_pressed, _paste_air.button_pressed)
	if changed == -2:
		_editor._update_status("No solid samples fit. Choose a larger size.")
	elif changed < 0:
		_editor._update_status("Source empty or changed. Set the source again.")
	else:
		_editor._update_status("Transform: %d voxels changed" % changed)
		_capture(true)
