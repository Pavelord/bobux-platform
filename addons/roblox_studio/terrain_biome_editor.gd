@tool
extends "res://addons/roblox_studio/terrain_volume.gd"
## Create / Generate. Reuse Edit's selection math and seven drag handles.
## Only the explicitly selected volume is replaced, and only after a preview
## of the actual diff. No cells or history entries are created by previews.
const Raster := preload("res://addons/roblox_studio/terrain_biomes.gd")
const Surface := preload("res://addons/roblox_runtime/terrain_surface.gd")
var _adjust: Button
var _biomes := {}
var _blend: SpinBox
var _caves: CheckBox
var _scale: SpinBox
var _seed: SpinBox
var _submit: Button
var _review: VBoxContainer
var _picture: TextureRect
var _summary: Label
var _accept: Button
var _pending := {}


func build(editor, ui) -> void:
	_editor = editor
	_mode = "biomes"
	name = "TerrainBiomes"
	add_theme_constant_override("separation", 6)
	_fields(ui, _extent, "Size", Vector3(128,64,128))
	_fields(ui, _position, "Position", Vector3(0,8,0))
	for field in _extent + _position:
		field.name = str(field.name).replace("Volume","Biome")
	_snap = _option(self, "Snap to Voxels", "BiomeSnap", true)
	_snap.toggled.connect(_refresh)
	_details = ui._note(self,"")
	var selection: GridContainer = ui._grid(self,2)
	_adjust = ui._choice(editor,selection,"Edit Selection","BiomeHandles",_toggle_handles,true)
	ui._choice(editor,selection,"Reset","BiomeReset",_reset_selection)
	_editor._add_label(self, "Biomes")
	var flags: GridContainer = ui._grid(self,2)
	for key in Raster.BIOMES:
		var check := _option(flags,key,"Biome"+key,Raster.DEFAULT.has(key))
		check.toggled.connect(_invalidate)
		_biomes[key] = check
	_caves = _option(self,"Caves","BiomeCaves",false)
	_caves.toggled.connect(_invalidate)
	var settings: GridContainer = ui._grid(self,2)
	_blend = _number(settings,"Blending","BiomeBlend",0.0,1.0,0.01,0.25)
	_blend.tooltip_text = "Blend adjoining land heights, from hard borders to gradual transitions."
	_scale = _number(settings,"Biome Size","BiomeScale",8,2048,1,100)
	_scale.tooltip_text = "Typical climate width in studs. Larger values make broader biomes."
	_seed = _number(settings,"Seed","BiomeSeed",0,2147483647,1,1)
	_seed.tooltip_text = "Repeat this exact Bobux terrain by using the same seed and region."
	var actions: GridContainer = ui._grid(self,2)
	ui._choice(editor,actions,"New Seed","BiomeNewSeed",_roll_seed)
	_submit = ui._choice(editor,actions,"Generate","PreviewBiomes",_propose,false,true)
	_submit.tooltip_text = "Preview the volume before applying. Existing Parts are never removed."
	_review = VBoxContainer.new()
	_review.name = "BiomeReview"
	_review.hide()
	add_child(_review)
	_summary = ui._note(_review,"")
	var buttons: GridContainer = ui._grid(_review,2)
	ui._choice(editor,buttons,"Cancel","CancelBiomes",_invalidate)
	_accept = ui._choice(editor,buttons,"Apply","ApplyBiomes",_commit_plan,false,true)
	_picture = TextureRect.new()
	_picture.name = "BiomeTopView"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.custom_minimum_size = Vector2(0,128)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_review.add_child(_picture)
	ui._note(self, "Preview first. Apply replaces only editable terrain inside the selection. Parts stay unchanged.")
	editor.terrain_context_changed.connect(_context)
	visibility_changed.connect(_visibility)
	tree_exiting.connect(_cleanup)
	set_process(false)


func _number(parent: Control, caption: String, key: String, lo: float, hi: float, inc: float, initial: float) -> SpinBox:
	_editor._add_label(parent, caption)
	var field: SpinBox = _editor._make_generator_spin(lo,hi,initial)
	field.name = key
	field.step = inc
	field.value = initial
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.get_line_edit().add_theme_font_size_override("font_size",12)
	field.value_changed.connect(_invalidate)
	parent.add_child(field)
	return field


func _roll_seed() -> void:
	# Keep procedural tools independent of the game's global RNG.
	var generator := RandomNumberGenerator.new()
	generator.randomize()
	var candidate := int(generator.randi() & 0x7fffffff)
	if candidate == int(_seed.value): candidate = (candidate+1) & 0x7fffffff
	_seed.value = candidate


func _reset_selection() -> void:
	_snap.set_pressed_no_signal(true)
	_set_bounds(Vector3(0,8,0),Vector3(128,64,128))


func _visibility() -> void:
	if not is_visible_in_tree():
		_invalidate()
		release_selector()
	else:
		_refresh()


func _toggle_handles() -> void:
	_editor.toggle_region_tool(self,_adjust)
	var picking: bool = _editor._region_tool == self
	set_process(picking)
	_adjust.set_pressed_no_signal(picking)
	_adjust.text = "Finish Selection" if picking else "Edit Selection"
	if picking: _refresh()


func _redraw(state: Dictionary) -> void:
	if _editor._region_tool == self and is_visible_in_tree():
		super._redraw(state)


func release_selector() -> void:
	set_process(false)
	_cleanup()
	if is_instance_valid(_adjust):
		_adjust.text = "Edit Selection"
		_adjust.set_pressed_no_signal(false)


func _refresh(change: Variant = null) -> void:
	if not _updating: _invalidate()
	super._refresh(change)


func _selected() -> Array:
	var chosen := []
	for label in _biomes:
		if _biomes[label].button_pressed: chosen.append(label)
	return chosen


func _options() -> Dictionary:
	return {"biomes":_selected(),"seed":int(_seed.value),"biome_size":_scale.value,
		"blending":_blend.value,"cell_studs":_width()/_unit(),"caves":_caves.button_pressed}


func _invalidate(_value: Variant = null) -> void:
	_pending = {}
	if is_instance_valid(_review):
		_review.hide()
		_picture.texture = null
		_submit.disabled = _selected().is_empty()
		_submit.tooltip_text = "Choose at least one biome." if _submit.disabled else "Preview changes in this volume."


func _fits(grid: GridMap, data: PackedInt32Array, origin: Vector3i, size: Vector3i) -> bool:
	# Avoid dropping an otherwise smooth map into the emergency box
	# renderer by exceeding its total or sparse-chunk budget.
	var chunks := {}
	var count := 0
	if is_instance_valid(grid):
		for cell in grid.get_used_cells():
			var p := cell - origin
			if p.x >= 0 and p.x < size.x and p.y >= 0 and p.y < size.y and p.z >= 0 and p.z < size.z:
				continue
			chunks[Surface._key(cell)] = true
			count += 1
			if count > Surface.MAX_CELLS or chunks.size() > Surface.MAX_CHUNKS: return false
	var i := 0
	for x in size.x:
		for z in size.z:
			for y in size.y:
				if data[i] >= 0:
					count += 1
					chunks[Surface._key(origin+Vector3i(x,y,z))] = true
				i += 1
	return count <= Surface.MAX_CELLS and chunks.size() <= Surface.MAX_CHUNKS


func _propose() -> void:
	if not is_visible_in_tree() or not _editor._can_edit() or _selected().is_empty(): return
	_editor.deactivate()
	_editor.cancel_confirmation()
	_invalidate()
	var grid: GridMap = _editor._grid
	var state := _bounds()
	var opts := _options()
	var after := Raster.generate(state.start,state.extent,opts)
	if after.is_empty() or not _fits(grid,after,state.start,state.extent):
		_editor._update_status("Selection exceeds terrain budget. Use a smaller area.")
		return
	var before := Box.snapshot(grid,state.start,state.extent)
	var counts := Box.differences(before,after)
	if counts == Vector3i.ZERO:
		_editor._update_status("This region already matches the seed.")
		return
	_pending = {"start":state.start,"extent":state.extent,"before":before,"after":after,
		"action":"Generate Biomes","grid_id":grid.get_instance_id() if is_instance_valid(grid) else 0,
		"workspace":_editor._workspace.get_instance_id(),"options":opts}
	_picture.texture = ImageTexture.create_from_image(Raster.thumbnail(after,state.extent))
	_summary.text = "Preview: %d new, %d changed, %d removed." % [counts.x,counts.y,counts.z]
	_review.show()
	_editor._update_status("Preview only. Apply to change the map.")
	_reveal_review.call_deferred()


func _reveal_review() -> void:
	if not is_inside_tree() or _pending.is_empty(): return
	await get_tree().process_frame
	if not is_inside_tree() or not _review.is_visible_in_tree(): return
	var owner_node := get_parent()
	while owner_node and not owner_node is ScrollContainer:
		owner_node = owner_node.get_parent()
	if owner_node is ScrollContainer: owner_node.ensure_control_visible(_review)


func _commit_plan() -> void:
	if not is_visible_in_tree() or _pending.is_empty() or not _editor._can_edit(): return
	var state := _bounds()
	var plan := _pending
	_invalidate()
	var valid: bool = plan.start == state.start and plan.extent == state.extent and plan.options == _options() \
		and plan.workspace == _editor._workspace.get_instance_id()
	if not valid or not _fits(_editor._grid,plan.after,state.start,state.extent) or not Box.commit(_editor,plan):
		_editor._update_status("Terrain changed. Generate a new preview.")
		return
	_editor._update_status("Biomes generated. Undo restores this region.")
