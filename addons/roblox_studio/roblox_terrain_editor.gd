@tool
class_name RobloxTerrainEditor
extends RefCounted

signal terrain_context_changed
signal water_appearance_changed(keys: Array)

const TerrainSurface := preload("res://addons/roblox_runtime/terrain_surface.gd")
const Sweep := preload("res://addons/roblox_studio/terrain_swept_brush.gd")
const Relief := preload("res://addons/roblox_studio/terrain_surface_brush.gd")
const TERRAIN_CLASS_META := "roblox_class"
const ImportedSolids := preload("res://addons/rbxl_importer_v2/smooth_grid_preview.gd")
const TERRAIN_CELL_SIZE := 2.0
const TERRAIN_NODE_NAME := "Terrain"
const GRID_NODE_NAME := "EditableTerrainGrid"

const MATERIALS := preload("res://addons/roblox_runtime/terrain_materials.gd").LIST

var _studio: Node = null
var _workspace: Node3D = null
var _terrain_root: Node3D = null
var _grid: GridMap = null
var _surface: TerrainSurface
var _material_option: OptionButton = null
var _radius_spin: SpinBox = null
var _guide
var _offset := Vector3.ZERO
var _weights := {}
var _height_spin: SpinBox = null
var _width_spin: SpinBox = null
var _depth_spin: SpinBox = null
var _seed_spin: SpinBox = null
var _status_label: Label = null
var _dock: PanelContainer
var _max_height_spin: SpinBox
var _cell_size_spin: SpinBox
var _generator_material: OptionButton
var _brush_mode_option: OptionButton
var _brush_shape: OptionButton
var _paint_mode_option: OptionButton
var _replace_from: OptionButton
var _confirm_box: Control
var _confirm_text: Label
var _confirm_button: Button
var _pending_operation: String = ""
var _preset := "flat"
var _preset_buttons: Dictionary = {}
var _brush_buttons: Dictionary = {}
var _before: Dictionary = {}
# When Auto is active, only remember cells that this gesture overwrote.
# Looking through that journal keeps the source independent of stamp order
# and avoids copying the entire map just to add a few voxels.
var _auto_drawing := false
var _auto_prior := {}
var _last_effective_mode := ""
var _flatten_target: Variant = null
const NO_CELL := Vector3i(2147483647, 2147483647, 2147483647)
const DOCK = preload("res://addons/roblox_studio/terrain_editor_dock.gd")
var _region_tool
var _active_mode: String = ""
var _stroke_active: bool = false
var _stroke_changed: bool = false
var _last_stroke_cell: Vector3i = NO_CELL


func open(studio: Node, workspace: Node3D) -> void:
	_studio = studio
	_workspace = workspace
	if not _can_edit():
		return
	if not is_instance_valid(_grid) or _terrain_root.get_parent() != workspace:
		_ensure_terrain(false)
	if not is_instance_valid(_dock):
		_dock = DOCK.build(self, studio, studio.terrain_editor_slot)
		select_preset(_preset)
	_dock.show()
	_refresh_voxel_size()
	_update_status("Ready")


func close() -> void:
	deactivate()
	cancel_confirmation()
	if is_instance_valid(_dock):
		_dock.hide()


func deactivate() -> void:
	if is_instance_valid(_studio) and str(_studio.get("current_editor_tool")) == "terrain":
		_studio.call("_set_shape", "Select")
	else:
		cancel_brush()


func on_tab_changed(_index: int) -> void:
	deactivate()
	cancel_confirmation()


func select_preset(preset: String) -> void:
	_preset = preset
	for key in _preset_buttons:
		(_preset_buttons[key] as Button).set_pressed_no_signal(key == _preset)
	cancel_confirmation()


func request_generate() -> void:
	if not _can_edit():
		return
	deactivate()
	if is_instance_valid(_grid) and not _grid.get_used_cells().is_empty():
		_request_confirmation("generate", "Replace the existing editable terrain? You can undo this.", "Replace")
	else:
		_run_generation()


func request_clear() -> void:
	if not _can_edit():
		return
	deactivate()
	if is_instance_valid(_grid) and not _grid.get_used_cells().is_empty():
		_request_confirmation("clear", "Remove all editable voxel terrain? You can undo this.", "Clear")
	else:
		_update_status("Nothing to clear")


func _request_confirmation(operation: String, prompt: String, label: String) -> void:
	_pending_operation = operation
	_confirm_text.text = prompt
	_confirm_button.text = label
	_confirm_box.show()


func cancel_confirmation() -> void:
	_pending_operation = ""
	if is_instance_valid(_confirm_box):
		_confirm_box.hide()


func confirm_change() -> void:
	var operation := _pending_operation
	cancel_confirmation()
	if not _can_edit():
		return
	match operation:
		"clear": _apply_brush("clear")
		"generate": _run_generation()
		"resize": _apply_voxel_size()


func request_voxel_size() -> void:
	if not _can_edit():
		return
	deactivate()
	if is_instance_valid(_grid) and is_equal_approx(_grid.cell_size.x, _cell_size_spin.value):
		return
	if is_instance_valid(_grid) and not _grid.get_used_cells().is_empty():
		_request_confirmation("resize", "Resize the existing terrain in world space? You can undo this.", "Resize")
	else:
		_apply_voxel_size()


func _apply_voxel_size() -> void:
	if not _ensure_editable_grid():
		return
	var before := _properties()
	var size := _cell_size_spin.value
	if is_equal_approx(_grid.cell_size.x, size):
		return
	_grid.cell_size = Vector3.ONE * size
	_sync_metadata()
	_notify_changed("Resize Terrain Voxels", before)
	terrain_context_changed.emit()
	_update_status("Voxel size changed")


func _refresh_voxel_size() -> void:
	if is_instance_valid(_cell_size_spin):
		_cell_size_spin.value = _grid.cell_size.x if is_instance_valid(_grid) else TERRAIN_CELL_SIZE
	terrain_context_changed.emit()


func _run_generation() -> void:
	generate(_preset, int(_width_spin.value), int(_depth_spin.value), int(_max_height_spin.value), int(_seed_spin.value))


func _can_edit() -> bool:
	return is_instance_valid(_studio) and is_instance_valid(_workspace) and not bool(_studio.call("_is_studio_editing_locked", false)) and not bool(_studio.get("is_restoring_history"))


func _ensure_editable_grid() -> bool:
	if not _can_edit():
		return false
	if not is_instance_valid(_grid) or _terrain_root.get_parent() != _workspace:
		_ensure_terrain()
	return is_instance_valid(_grid)


func _properties() -> Dictionary:
	return _terrain_root.get_meta("roblox_properties", {}) if is_instance_valid(_terrain_root) else {}


func apply_history(properties: Dictionary) -> bool:
	if not _ensure_editable_grid():
		return false
	var cell_size := float(properties.get("CellSize", TERRAIN_CELL_SIZE))
	if not is_equal_approx(_grid.cell_size.x, cell_size):
		_grid.cell_size = Vector3.ONE * cell_size
	_terrain_root.set_meta("roblox_properties", properties)
	_restore_cells_from_metadata()
	_refresh_surface()
	_refresh_voxel_size()
	_update_status("History restored")
	return true


func restore(studio: Node, workspace: Node3D) -> Dictionary:
	_studio = studio
	_workspace = workspace
	cancel_brush()
	cancel_confirmation()
	_ensure_terrain(false)
	# Studio reopen and Main both restore the serialized Terrain properties.
	# Keep imported solids separate from Bobux's sparse editable GridMap.
	if is_instance_valid(_terrain_root):
		var props := _properties()
		if props.has("SmoothGrid") or props.has("smoothgrid"):
			ImportedSolids.build_into(_terrain_root, props, float(workspace.get_meta("roblox_stud_scale", 0.5)))
			# Editor rays and Main use layer 1. Studio Play uses an isolated
			# world mask; only enable this on the Studio branch (not Main).
			var preview := _terrain_root.get_node_or_null(ImportedSolids.PREVIEW_NAME) as StaticBody3D
			if studio != null and preview != null and preview.collision_layer == 1:
				preview.collision_layer |= studio.STUDIO_PLAYTEST_COLLISION_MASK
	_refresh_voxel_size()
	_update_status("Ready")
	return {
		"ok": _terrain_root != null and _grid != null,
		"cells": _grid.get_used_cells().size() if _grid != null else 0,
		"terrain": _terrain_root,
	}


func prepare(studio: Node, workspace: Node3D) -> void:
	_studio = studio
	_workspace = workspace
	_ensure_editable_grid()


func _ensure_terrain(create_when_missing: bool = true) -> void:
	if _workspace == null:
		return
	_terrain_root = null
	_grid = null
	for child in _workspace.get_children():
		if str(child.get_meta(TERRAIN_CLASS_META, "")) == "Terrain" and child is Node3D and not child.is_queued_for_deletion():
			_terrain_root = child as Node3D
			_grid = _terrain_root.get_node_or_null(GRID_NODE_NAME) as GridMap
			break
	if _terrain_root == null:
		if not create_when_missing:
			return
		_terrain_root = Node3D.new()
		_terrain_root.name = TERRAIN_NODE_NAME
		_terrain_root.set_meta(TERRAIN_CLASS_META, "Terrain")
		_terrain_root.set_meta("block_name", TERRAIN_NODE_NAME)
		_workspace.add_child(_terrain_root, true)
	_terrain_root.add_to_group("studio_terrain")
	if _grid == null:
		_grid = GridMap.new()
		_grid.name = GRID_NODE_NAME
		_grid.cell_size = Vector3.ONE * _terrain_cell_size_from_metadata()
		_grid.cell_center_x = true
		_grid.cell_center_y = true
		_grid.cell_center_z = true
		_grid.collision_layer = 1
		_grid.collision_mask = 1
		_grid.mesh_library = TerrainSurface.library(MATERIALS)
		_grid.set_meta("bobux_runtime_generated", true)
		_terrain_root.add_child(_grid)
	_restore_cells_from_metadata()
	_sync_metadata()


func _refresh_surface() -> void:
	var extra_layer: int = _studio.STUDIO_PLAYTEST_COLLISION_MASK if is_instance_valid(_studio) else 0
	TerrainSurface.sync(_grid, MATERIALS, extra_layer)
	_surface = _grid.get_node_or_null(TerrainSurface.ROOT) as TerrainSurface


func _set_stamp_cell(cell: Vector3i, kind: int) -> void:
	if _auto_drawing and not _auto_prior.has(cell):
		_auto_prior[cell] = _grid.get_cell_item(cell)
	_grid.set_cell_item(cell, kind)
	if is_instance_valid(_surface):
		_surface.painted(cell, kind)


func _terrain_cell_size_from_metadata() -> float:
	if _terrain_root == null:
		return TERRAIN_CELL_SIZE
	var properties := _terrain_root.get_meta("roblox_properties", {})
	if properties is Dictionary:
		return preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").cell_size_from_properties(properties)
	return TERRAIN_CELL_SIZE


func _restore_cells_from_metadata() -> int:
	if _terrain_root == null or _grid == null:
		return 0
	var properties := _terrain_root.get_meta("roblox_properties", {})
	if not (properties is Dictionary):
		return 0
	var raw_cells := (properties as Dictionary).get("Cells", [])
	if not (raw_cells is Array):
		return 0
	_grid.clear()
	var restored := 0
	for raw_cell in raw_cells:
		if not (raw_cell is Array) or (raw_cell as Array).size() < 4:
			continue
		var values := raw_cell as Array
		var material_id := clampi(int(values[3]), 0, MATERIALS.size() - 1)
		_grid.set_cell_item(Vector3i(int(values[0]), int(values[1]), int(values[2])), material_id)
		restored += 1
	return restored


func _add_label(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color("#42566B"))
	parent.add_child(label)


func _make_generator_spin(minimum: float, maximum: float, initial: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = 1
	spin.value = initial
	spin.custom_minimum_size.x = 72
	_style_field(spin)
	return spin


func generate(preset: String, width: int, depth: int, max_height: int, seed_value: int) -> int:
	if not _ensure_editable_grid():
		return 0
	var before := _properties()
	width = clampi(width, 8, 96)
	depth = clampi(depth, 8, 96)
	max_height = clampi(max_height, 1, 16)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else randi()
	var fallback_material := _generator_material.selected if _generator_material != null else 0
	var surface_material := fallback_material
	var ground_material := _material_index_by_name("Ground")
	var placed := 0
	_grid.clear()
	for x in range(width):
		for z in range(depth):
			var column_height := 1
			match preset:
				"hills":
					var wave := (sin(float(x) * 0.19) + cos(float(z) * 0.17) + sin(float(x + z) * 0.11)) * 0.5
					column_height = clampi(roundi(3.0 + wave * max_height * 0.46 + rng.randf_range(-1.0, 1.0)), 1, max_height)
				"islands":
					var dx := (float(x) - float(width - 1) * 0.5) / maxf(1.0, float(width) * 0.5)
					var dz := (float(z) - float(depth - 1) * 0.5) / maxf(1.0, float(depth) * 0.5)
					var falloff := 1.0 - Vector2(dx, dz).length()
					if falloff <= 0.0 or rng.randf() < 0.025:
						continue
					column_height = clampi(roundi(1.0 + falloff * max_height + rng.randf_range(-1.2, 1.2)), 1, max_height)
			for layer in range(column_height):
				var material_id := fallback_material
				if layer == column_height - 1:
					material_id = surface_material
				elif layer < column_height - 1 and ground_material >= 0:
					material_id = ground_material
				_grid.set_cell_item(Vector3i(x - int(width / 2), layer, z - int(depth / 2)), material_id)
				placed += 1
	_sync_metadata()
	_update_status("Generated %s terrain: %d voxels" % [preset.capitalize(), placed])
	_notify_changed("Generate %s Terrain" % preset.capitalize(), before)
	return placed


func _material_index_by_name(material_name: String) -> int:
	for index in range(MATERIALS.size()):
		if str(MATERIALS[index].name) == material_name:
			return index
	return -1


func _add_action(parent: Control, text: String, mode: String) -> void:
	var button := Button.new()
	button.text = text
	button.name = "TerrainTool_" + mode
	button.custom_minimum_size.y = 25
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	_brush_buttons[mode] = button
	_style_button(button, false)
	button.pressed.connect(_select_brush_mode.bind(mode, button))
	parent.add_child(button)


func _style_button(button: Button, accent: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#0078D4") if accent else Color("#FFFFFF")
	normal.border_color = Color("#0067B8") if accent else Color("#B9C1CA")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#1688E5") if accent else Color("#EFF6FC")
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#005A9E") if accent else Color("#DCEEFF")
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", Color.WHITE if accent else Color("#263238"))
	button.add_theme_color_override("font_hover_color", Color.WHITE if accent else Color("#005A9E"))
	button.add_theme_color_override("font_pressed_color", Color.WHITE if accent else Color("#164E78"))
	button.add_theme_stylebox_override("focus", _field_focus_style())
	button.add_theme_font_size_override("font_size", 12)


func _style_field(field: Control) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color.WHITE
	normal.border_color = Color("#C8D5E1")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Color("#77B6E6")
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color("#1686D9")
	focus.set_border_width_all(2)
	for style_name in ["normal", "pressed", "hover", "focus"]:
		var style: StyleBox = normal
		if style_name == "pressed": style = hover
		elif style_name == "hover": style = hover
		elif style_name == "focus": style = focus
		field.add_theme_stylebox_override(style_name, style)
	field.add_theme_color_override("font_color", Color("#24384D"))
	field.add_theme_color_override("font_hover_color", Color("#1E6FAF"))
	field.add_theme_color_override("font_focus_color", Color("#24384D"))
	field.add_theme_color_override("font_placeholder_color", Color("#8797A8"))
	for child in field.find_children("*", "LineEdit", true, false):
		var input := child as LineEdit
		input.add_theme_stylebox_override("normal", normal)
		input.add_theme_stylebox_override("focus", focus)
		input.add_theme_color_override("font_color", Color("#24384D"))
		input.add_theme_color_override("font_selected_color", Color.WHITE)
		input.add_theme_color_override("selection_color", Color("#4EA5E8"))


func _field_focus_style() -> StyleBoxFlat:
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.1, 0.53, 0.85, 0.08)
	focus.border_color = Color("#1686D9")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(4)
	return focus


func is_brush_active() -> bool:
	return not _active_mode.is_empty() and _active_mode != "clear"


func toggle_region_tool(panel, button: Button) -> void:
	if not _can_edit() or _region_tool == panel:
		deactivate()
		return
	_region_tool = panel
	_select_brush_mode("region", button)
	_update_status("Drag across the viewport to select a footprint")


func _select_region(world: Vector3, initial: bool, symmetric: bool, proportional: bool) -> void:
	if _region_tool.has_method("select_modified"):
		_region_tool.select_modified(world,initial,symmetric,proportional)
	else:
		# The legacy region panel supports footprints only.
		_region_tool.select_footprint(world,initial)


func begin_stroke(world_position: Vector3, invert: bool = false, smooth: bool = false) -> bool:
	if not world_position.is_finite():
		return true # consumed: do not fall through to Part placement on a sky click
	if _active_mode == "region":
		# A selection must not create Terrain or begin a history operation.
		end_stroke()
		if not _can_edit() or not is_instance_valid(_region_tool) or not _region_tool.is_visible_in_tree():
			return false
		_stroke_active = true
		_select_region(world_position, true, invert, smooth)
		return true
	if not is_brush_active() or not _ensure_editable_grid():
		return false
	end_stroke()
	_before = _properties()
	if _effective_mode(invert,smooth) == "add" and is_instance_valid(_surface):
		_surface.begin_draw_collision()
	_auto_drawing = _active_mode == "add" and is_instance_valid(_guide) and _guide.auto_material.button_pressed
	_offset = Vector3.ZERO
	_weights.clear()
	_stroke_active = true
	_stroke_changed = false
	_last_stroke_cell = NO_CELL
	_last_effective_mode = ""
	_flatten_target = null
	return continue_stroke(world_position, invert, smooth)


func continue_stroke(world_position: Vector3, invert: bool = false, smooth: bool = false) -> bool:
	if not world_position.is_finite():
		_last_stroke_cell = NO_CELL
		return true
	if _active_mode == "region":
		if not _stroke_active or not _can_edit() or not is_instance_valid(_region_tool) or not _region_tool.is_visible_in_tree():
			return false
		_select_region(world_position, false, invert, smooth)
		return true
	if not _stroke_active or not is_brush_active() or not is_instance_valid(_grid) or not _can_edit():
		return false
	var mode := _effective_mode(invert, smooth)
	var local := _grid.to_local(world_position)
	var cell := _grid.local_to_map(local)
	var next := Vector3.ZERO
	if mode == "flatten" or (is_instance_valid(_guide) and _guide.snapping.selected == 0 and mode in ["add", "subtract", "paint", "replace"]):
		next = (local - _grid.map_to_local(cell)) / _grid.cell_size
	var sweep: bool = _last_stroke_cell != NO_CELL and mode == _last_effective_mode \
			and mode in ["add","subtract","paint","replace"] and is_instance_valid(_brush_shape) \
			and _brush_shape.selected in [0,1,2] and is_instance_valid(_height_spin) and is_instance_valid(_radius_spin) and is_instance_valid(_material_option) \
			and is_instance_valid(_replace_from)
	if cell == _last_stroke_cell and mode == _last_effective_mode and (next - _offset).length_squared() < (0.00000001 if sweep else 0.0064):
		return true
	var previous := _offset
	var distance := (cell - _last_stroke_cell).abs() if _last_stroke_cell != NO_CELL else Vector3i.ZERO
	var length := maxi(distance.x, maxi(distance.y, distance.z))
	# Sample long, fast strokes along the segment instead of isolated stamps.
	# Do not bridge discontinuities across a distant sky/ground transition.
	var stride := 1.0
	if mode in ["add", "subtract", "paint", "replace"] and is_instance_valid(_radius_spin):
		stride = maxf(1.0, floorf(_radius_spin.value * 0.48))
	var steps := ceili(length / stride)
	if sweep and length <= 192:
		if Sweep.apply(self,mode,_last_stroke_cell,previous,cell,next) > 0:
			_stroke_changed = true
	elif _last_stroke_cell != NO_CELL and not sweep and steps > 0 and steps <= 192:
		var start := Vector3(_last_stroke_cell) + previous
		for step in range(1, steps + 1):
			var precise := start.lerp(Vector3(cell) + next, float(step) / float(steps))
			var nearest := Vector3i((precise + Vector3.ONE * 0.5).floor())
			_offset = precise - Vector3(nearest)
			if _apply_brush_at_cell(mode, nearest, false) > 0:
				_stroke_changed = true
	else:
		_offset = next
		if _apply_brush_at_cell(mode, cell, false) > 0:
			_stroke_changed = true
	_offset = next
	_last_stroke_cell = cell
	_last_effective_mode = mode
	return true


func _effective_mode(invert: bool, smooth: bool) -> String:
	if _active_mode in ["add", "grow"]:
		if smooth:
			return "smooth"
		var subtract := (_brush_mode_option != null and _brush_mode_option.selected == 1) != invert
		if subtract:
			return "subtract" if _active_mode == "add" else "erode"
	if _active_mode == "paint" and _paint_mode_option != null and _paint_mode_option.selected == 1:
		return "replace"
	return _active_mode


func rollback_stroke() -> void:
	if not _stroke_active or _active_mode == "region":
		return
	# No Cells metadata or undo record is published until release.
	if _stroke_changed and is_instance_valid(_grid):
		_terrain_root.set_meta("roblox_properties", _before)
		_restore_cells_from_metadata()
		_refresh_surface()
	_stroke_changed = false
	end_stroke()
	_update_status("Stroke cancelled")


func end_stroke() -> void:
	if not _stroke_active:
		return
	_stroke_active = false
	_auto_drawing = false
	_auto_prior = {}
	if _active_mode == "region" and is_instance_valid(_region_tool) and _region_tool.has_method("release_drag"):
		_region_tool.release_drag()
	_offset = Vector3.ZERO
	_weights.clear()
	_last_stroke_cell = NO_CELL
	_flatten_target = null
	if _stroke_changed and is_instance_valid(_grid):
		_sync_metadata()
		_notify_changed("Terrain %s stroke" % _active_mode.capitalize(), _before)
		_update_status("Stroke applied")
	if is_instance_valid(_surface):
		_surface.end_draw_collision()
	_stroke_changed = false
	_before = {}


func cancel_brush() -> void:
	end_stroke()
	if is_instance_valid(_guide):
		_guide.clear()
	if is_instance_valid(_region_tool):
		_region_tool.release_selector()
	_region_tool = null
	_active_mode = ""
	for button in _brush_buttons.values():
		(button as Button).set_pressed_no_signal(false)
	_update_status("Brush inactive")


func _select_brush_mode(mode: String, selected_button: Button) -> void:
	if not _can_edit():
		return
	end_stroke()
	_active_mode = mode
	for button in _brush_buttons.values():
		(button as Button).set_pressed_no_signal(button == selected_button)
	if selected_button != null and selected_button.get_parent() != null:
		for child in selected_button.get_parent().get_children():
			if child is Button and (child as Button).toggle_mode:
				(child as Button).set_pressed_no_signal(child == selected_button)
	_update_status("%s brush active - paint in the viewport" % mode.capitalize())
	if _studio != null and _studio.has_method("_activate_terrain_brush_tool"):
		_studio.call("_activate_terrain_brush_tool")
	if is_instance_valid(_guide):
		_guide.refresh_controls()


func _apply_brush(mode: String) -> void:
	if not _ensure_editable_grid():
		return
	if mode == "clear":
		if _grid.get_used_cells().is_empty():
			return
		var before := _properties()
		_grid.clear()
		_sync_metadata()
		_update_status("Terrain cleared")
		_notify_changed("Clear Terrain", before)
		return
	var center_world := Vector3.ZERO
	if _studio.has_method("_get_editor_drop_position"):
		center_world = _studio.call("_get_editor_drop_position", 12.0, true)
	var center := _grid.local_to_map(_grid.to_local(center_world))
	_apply_brush_at_cell(mode, center, true)


func _apply_brush_at_cell(mode: String, center: Vector3i, commit_history: bool) -> int:
	if not is_instance_valid(_grid):
		return 0
	var before := _properties() if commit_history else {}
	var radius := maxi(1, ceili(_radius_spin.value if _radius_spin != null else 3.0))
	var height := maxi(1, int(_height_spin.value if _height_spin != null else 2))
	var material_id := _material_option.selected if _material_option != null else 0
	if mode in ["add", "grow"] and not _auto_drawing and is_instance_valid(_guide) and _guide.auto_material.button_pressed:
		material_id = _nearby_material(center, material_id)
	var changed := 0
	match mode:
		"fill":
			changed = _fill_box(center, radius, height, material_id)
		"flatten", "grow", "erode", "smooth":
			changed = Relief.new(self).apply(mode, center, radius, height, material_id)
		_:
			changed = _volume_brush(center, radius, height, mode, material_id)
	if commit_history and changed > 0:
		_sync_metadata()
		_update_status("%s: %d cell(s) changed" % [mode.capitalize(), changed])
		_notify_changed("Terrain %s" % mode.capitalize(), before)
	return changed


func _ignore_liquid() -> bool:
	return is_instance_valid(_guide) and _guide.ignore_water.button_pressed


func _nearby_material(center: Vector3i, fallback: int) -> int:
	for delta in [Vector3i.ZERO, Vector3i.DOWN, Vector3i.UP, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.BACK, Vector3i.FORWARD]:
		var sample: Vector3i = center + delta
		var id: int = _auto_prior[sample] if _auto_drawing and _auto_prior.has(sample) else _grid.get_cell_item(sample)
		if id >= 0 and (id != TerrainSurface.Net.WATER or not _ignore_liquid()):
			return id
	return fallback


func _volume_brush(center: Vector3i, radius: int, height: int, mode: String, material_id: int) -> int:
	var changed := 0
	var shape := _brush_shape.selected if _brush_shape != null else 0
	var from_material := _replace_from.selected if _replace_from != null else 0
	var exact_radius := float(_radius_spin.value) if is_instance_valid(_radius_spin) else float(radius)
	var horizontal_limit := maxf(0.751, (exact_radius + 0.2) ** 2)
	var skip_water := _ignore_liquid()
	var bottom := -radius if shape == 0 else -floori(float(height) / 2.0)
	var top := radius + 1 if shape == 0 else bottom + height
	for x in range(-radius, radius + 1):
		for y in range(bottom, top):
			for z in range(-radius, radius + 1):
				var delta := Vector3(x, y, z) - _offset
				if shape == 1:
					if maxf(absf(delta.x), absf(delta.z)) > exact_radius:
						continue
				elif delta.x * delta.x + delta.z * delta.z + (delta.y * delta.y if shape == 0 else 0.0) > horizontal_limit:
					continue
				var cell := center + Vector3i(x, y, z)
				var old := _grid.get_cell_item(cell)
				if old == TerrainSurface.Net.WATER and skip_water:
					continue
				if mode == "subtract":
					if old >= 0:
						_set_stamp_cell(cell, -1)
						changed += 1
				elif mode in ["paint", "replace"]:
					if old >= 0 and old != material_id and (mode == "paint" or old == from_material):
						_set_stamp_cell(cell, material_id)
						changed += 1
				elif mode == "add" and old < 0:
					_set_stamp_cell(cell, _nearby_material(cell, material_id) if _auto_drawing else material_id)
					changed += 1
	return changed


func _fill_box(center: Vector3i, radius: int, height: int, material_id: int) -> int:
	var skip_water := _ignore_liquid()
	var changed := 0
	for x in range(-radius, radius + 1):
		for y in range(0, height):
			for z in range(-radius, radius + 1):
				var cell := center + Vector3i(x, y, z)
				var prior := _grid.get_cell_item(cell)
				if prior != material_id and not (skip_water and prior == TerrainSurface.Net.WATER):
					_set_stamp_cell(cell, material_id)
					changed += 1
	return changed


func _sync_metadata() -> void:
	if _terrain_root == null or _grid == null:
		return
	var cells: Array = []
	for cell in _grid.get_used_cells():
		cells.append([cell.x, cell.y, cell.z, _grid.get_cell_item(cell)])
	cells.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) < int(b[0])
		if int(a[1]) != int(b[1]):
			return int(a[1]) < int(b[1])
		return int(a[2]) < int(b[2])
	)
	# Keep unrelated properties (water color, wave settings, etc.).
	var properties := _properties().duplicate(false)
	properties["CellSize"] = _grid.cell_size.x
	properties["Cells"] = cells
	properties["MaterialNames"] = MATERIALS.map(func(item: Dictionary): return str(item.name))
	_terrain_root.set_meta("roblox_properties", properties)
	_refresh_surface()


func _notify_changed(history_label: String, before: Dictionary) -> void:
	var after := _properties()
	if not is_instance_valid(_studio) or before == after:
		return
	_studio.call("_record_terrain_history", history_label, before, after)
	_studio.call("_refresh_explorer")


func _update_status(prefix: String) -> void:
	if not is_instance_valid(_status_label):
		return
	var count := _grid.get_used_cells().size() if is_instance_valid(_grid) else 0
	_status_label.text = "%s  |  %d voxels" % [prefix, count]
