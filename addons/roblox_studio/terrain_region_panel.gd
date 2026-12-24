@tool
extends VBoxContainer

const BOX = preload("res://addons/roblox_studio/terrain_region.gd")
const MAP = preload("res://addons/roblox_studio/terrain_heightmap.gd")

var _editor
var _import_mode: bool
var _extent_fields: Array[SpinBox] = []
var _center_fields: Array[SpinBox] = []
var _preview: MeshInstance3D
var _select: Button
var _drag_start := Vector3i.ZERO
var _target: OptionButton
var _source: OptionButton
var _plan: Dictionary = {}
var _review: Control
var _summary: Label
var _cancel: Button
var _picker: FileDialog
var _picking: int
var _images: Array[Image] = [null, null]
var _errors: Array[String] = ["", ""]
var _thumbs: Array[TextureRect] = []
var _captions: Array[Label] = []
var _import: Button
var _clipboard := PackedInt32Array()
var _clip_size := Vector3i.ZERO
var _clip_caption: Label
var _rotate: Button
var _paste: Button
var _merge_empty: CheckBox


func configure(editor, ui, is_import: bool) -> void:
	_editor = editor
	_import_mode = is_import
	name = "HeightmapPanel" if _import_mode else "RegionPanel"
	add_theme_constant_override("separation", 6)
	if _import_mode:
		_file_row(ui, 0, "Heightmap")
		_file_row(ui, 1, "Colormap")
		ui._note(self, "PNG/JPEG · Black is empty, white is full. A colormap overrides the default material.")
	_select = ui._choice(editor, self, "Select in Viewport", "SelectTerrainRegion", _toggle_selector, true)
	_select.tooltip_text = "Click to place the box or drag to select X/Z. Y size stays fixed."
	_editor._add_label(self, "Size  ·  X  /  Y  /  Z")
	_axes(ui, _extent_fields, "Size", Vector3i.ONE, BOX.LIMIT, Vector3i(16, 8, 16))
	_editor._add_label(self, "Center  ·  X  /  Y  /  Z")
	_axes(ui, _center_fields, "Center", -Vector3i.ONE * BOX.CENTER_LIMIT, Vector3i.ONE * BOX.CENTER_LIMIT, Vector3i(0, 4, 0))
	ui._note(self, "Values in voxels. The blue outline marks the affected region.")
	var fields: GridContainer = ui._grid(self, 2)
	if not _import_mode:
		_editor._add_label(fields, "Replace from")
		_source = ui._material(editor, fields)
		_source.name = "RegionSource"
		_source.item_selected.connect(_discard)
	_editor._add_label(fields, "Default" if _import_mode else "Material")
	_target = ui._material(editor, fields)
	_target.name = "ImportMaterial" if _import_mode else "RegionMaterial"
	_target.item_selected.connect(_discard)
	if _import_mode:
		_import = ui._choice(editor, self, "Import", "ImportTerrain", _stage.bind("Import"), false, true)
		_import.disabled = true
	else:
		var tools: GridContainer = ui._grid(self, 2)
		for action in ["Fill", "Replace", "Add Water", "Remove Water", "Delete"]:
			ui._choice(editor, tools, action, "Region" + action.replace(" ", ""), _stage.bind(action))
		ui._choice(editor, tools, "Copy", "RegionCopy", _copy)
		_clip_caption = ui._note(self, "Sea Level: add water only in empty cells or remove water only.")
		var clip: GridContainer = ui._grid(self, 2)
		_rotate = ui._choice(editor, clip, "Turn 90°", "RegionRotate", _turn)
		_paste = ui._choice(editor, clip, "Paste", "RegionPaste", _stage.bind("Paste"))
		_rotate.disabled = true
		_paste.disabled = true
		_merge_empty = CheckBox.new()
		_merge_empty.name = "MergeEmpty"
		_merge_empty.text = "Paste empty cells"
		_merge_empty.add_theme_font_size_override("font_size", 12)
		_merge_empty.add_theme_color_override("font_color", Color("#324C62"))
		_merge_empty.toggled.connect(_discard)
		add_child(_merge_empty)
	_review = VBoxContainer.new()
	_review.name = "RegionConfirmation"
	_review.hide()
	add_child(_review)
	_summary = ui._note(_review, "")
	var choices: GridContainer = ui._grid(_review, 2)
	_cancel = ui._choice(editor, choices, "Cancel", "CancelRegion", _discard)
	ui._choice(editor, choices, "Apply", "ApplyRegion", _confirm, false, true)
	visibility_changed.connect(_refresh_visible)
	_editor.terrain_context_changed.connect(_refresh_visible)
	tree_exiting.connect(_remove_preview)


func _axes(ui, fields: Array[SpinBox], tag: String, low: Vector3i, high: Vector3i, initial: Vector3i) -> void:
	var row: GridContainer = ui._grid(self, 3)
	for i in range(3):
		var spin: SpinBox = _editor._make_generator_spin(low[i], high[i], initial[i])
		spin.name = tag + "XYZ"[i]
		spin.tooltip_text = tag + " " + "XYZ"[i] + " (voxels)"
		spin.custom_minimum_size.x = 58
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.get_line_edit().add_theme_font_size_override("font_size", 12)
		spin.value_changed.connect(_region_changed)
		row.add_child(spin)
		fields.append(spin)


func _file_row(ui, index: int, role: String) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(32, 32)
	row.add_child(thumb)
	_thumbs.append(thumb)
	ui._choice(_editor, row, role + "…", "Choose" + role, _choose.bind(index))
	ui._choice(_editor, row, "×", "Clear" + role, _clear_image.bind(index)).size_flags_horizontal = Control.SIZE_SHRINK_END
	var caption: Label = ui._note(self, "Required" if index == 0 else "Optional")
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.clip_text = true
	_captions.append(caption)


func _choose(index: int) -> void:
	if not _can_act():
		return
	_discard()
	_picking = index
	if not is_instance_valid(_picker):
		_picker = FileDialog.new()
		_picker.name = "TerrainMapChooser"
		_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_picker.access = FileDialog.ACCESS_FILESYSTEM
		_picker.filters = PackedStringArray(["*.png,*.jpg,*.jpeg ; PNG or JPEG"])
		_picker.file_selected.connect(_select_image)
		add_child(_picker)
	_picker.title = "Select Heightmap" if index == 0 else "Select Colormap"
	_picker.popup_centered_clamped(Vector2i(700, 470), 0.9)


func _clear_image(index: int) -> void:
	_discard()
	_images[index] = null
	_errors[index] = ""
	_thumbs[index].texture = null
	_captions[index].text = "Required" if index == 0 else "Optional"
	_captions[index].tooltip_text = ""
	_update_import()


func _select_image(path: String) -> void:
	if not _can_act():
		return
	_clear_image(_picking)
	var result := MAP.read_file(path)
	if result.has("error"):
		_errors[_picking] = result.error
		_captions[_picking].text = result.error
		_editor._update_status(result.error)
	else:
		var img: Image = result.image
		_images[_picking] = img
		var text := "%d × %d  ·  %s" % [img.get_width(), img.get_height(), path.get_file()]
		_captions[_picking].text = text
		_captions[_picking].tooltip_text = text
		var thumb := img.duplicate() as Image
		var scale_factor := 64.0 / maxi(img.get_width(), img.get_height())
		thumb.resize(maxi(1, roundi(img.get_width() * scale_factor)), maxi(1, roundi(img.get_height() * scale_factor)), Image.INTERPOLATE_NEAREST)
		_thumbs[_picking].texture = ImageTexture.create_from_image(thumb)
		_editor._update_status("Image ready")
	_update_import()


func _update_import() -> void:
	_import.disabled = _images[0] == null or not _errors[1].is_empty()


func _read_axes(fields: Array[SpinBox]) -> Vector3i:
	return Vector3i(int(fields[0].value), int(fields[1].value), int(fields[2].value))


func _start(extent: Vector3i) -> Vector3i:
	return _read_axes(_center_fields) - Vector3i((Vector3(extent) * 0.5).floor())


func _can_act() -> bool:
	return is_visible_in_tree() and _editor._can_edit()


func _toggle_selector() -> void:
	_editor.toggle_region_tool(self, _select)


func release_selector() -> void:
	_select.set_pressed_no_signal(false)


func select_footprint(world: Vector3, initial: bool) -> void:
	var cell: Vector3i
	if is_instance_valid(_editor._grid):
		var grid: GridMap = _editor._grid
		cell = grid.local_to_map(grid.to_local(world))
	else:
		var workspace: Node3D = _editor._workspace
		cell = Vector3i((workspace.to_local(world) / _editor.TERRAIN_CELL_SIZE).floor())
	if initial:
		_drag_start = cell
	var dims := _read_axes(_extent_fields)
	var center := _drag_start
	center.y += floori(dims.y * 0.5)
	if not initial:
		for i in [0, 2]:
			var span := clampi(cell[i] - _drag_start[i], 1 - BOX.LIMIT[i], BOX.LIMIT[i] - 1)
			dims[i] = absi(span) + 1
			center[i] += mini(span, 0) + floori(dims[i] * 0.5)
	for i in range(3):
		_extent_fields[i].set_value_no_signal(dims[i])
		_center_fields[i].set_value_no_signal(center[i])
	_region_changed()


func _remove_preview() -> void:
	if is_instance_valid(_preview):
		_preview.hide()
		_preview.queue_free()
	_preview = null


func _refresh_visible() -> void:
	_discard()
	if not is_visible_in_tree():
		_remove_preview()
		if is_instance_valid(_picker):
			_picker.hide()
		return
	_region_changed()


func _region_changed(_value: float = 0.0) -> void:
	_discard()
	if not is_visible_in_tree() or not is_instance_valid(_editor._workspace):
		return
	var anchor: Node3D = _editor._workspace
	var step: float = _editor.TERRAIN_CELL_SIZE
	var parent := anchor.get_parent()
	if not is_instance_valid(parent):
		return
	if is_instance_valid(_editor._grid):
		anchor = _editor._grid
		step = _editor._grid.cell_size.x
	if is_instance_valid(_preview) and _preview.get_parent() != parent:
		_remove_preview()
	if not is_instance_valid(_preview):
		_preview = BOX.make_outline(parent)
	var extent := _read_axes(_extent_fields)
	var offset := Transform3D(Basis.from_scale(Vector3(extent) * step), Vector3(_start(extent)) * step)
	_preview.global_transform = anchor.global_transform * offset


func _copy() -> void:
	if not _can_act():
		return
	_discard()
	_clip_size = _read_axes(_extent_fields)
	_clipboard = BOX.snapshot(_editor._grid, _start(_clip_size), _clip_size)
	_rotate.disabled = false
	_paste.disabled = false
	_show_clip_size()


func _turn() -> void:
	if not _can_act() or _clipboard.is_empty():
		return
	_discard()
	_clipboard = BOX.rotate_right(_clipboard, _clip_size)
	_clip_size = Vector3i(_clip_size.z, _clip_size.y, _clip_size.x)
	_show_clip_size()


func _show_clip_size() -> void:
	_clip_caption.text = "Copied %d × %d × %d. Set the center, then paste." % [_clip_size.x, _clip_size.y, _clip_size.z]


func _discard(_value: Variant = null) -> void:
	_plan = {}
	if is_instance_valid(_review):
		_review.hide()


func _stage(action: String) -> void:
	_discard()
	if not _can_act():
		return
	if action == "Paste":
		if _clipboard.is_empty():
			return
		for i in range(3):
			_extent_fields[i].value = _clip_size[i]
	var extent := _read_axes(_extent_fields)
	var start := _start(extent)
	var before := BOX.snapshot(_editor._grid, start, extent)
	var after := PackedInt32Array()
	match action:
		"Import":
			if _import.disabled:
				return
			after = MAP.rasterize(_images[0], _images[1], extent, _editor.MATERIALS, _target.selected)
		"Paste":
			after = _clipboard.duplicate()
			if not _merge_empty.button_pressed:
				for i in range(after.size()):
					if after[i] == -1:
						after[i] = before[i]
		_:
			after = BOX.transform(before, action, _source.selected, _target.selected, _editor._material_index_by_name("Water"))
	var delta := BOX.differences(before, after)
	if delta == Vector3i.ZERO:
		_editor._update_status("No changes in this region")
		return
	_plan = {
		"start": start, "extent": extent, "before": before, "after": after, "action": action,
		"grid_id": _editor._grid.get_instance_id() if is_instance_valid(_editor._grid) else 0,
	}
	_summary.text = "%s: add %d, change %d, erase %d voxels?" % [action, delta.x, delta.y, delta.z]
	if action == "Import" and (extent.x > _images[0].get_width() * 2 or extent.z > _images[0].get_height() * 2):
		_summary.text += " Image stretched over 2×."
	_review.show()
	_cancel.grab_focus()


func _confirm() -> void:
	if not _can_act() or _plan.is_empty():
		_discard()
		return
	var plan := _plan
	_discard()
	if BOX.commit(_editor, plan):
		_editor._update_status(str(plan.action) + " applied")
		_region_changed()
	else:
		_editor._update_status("Region changed. Preview again.")
