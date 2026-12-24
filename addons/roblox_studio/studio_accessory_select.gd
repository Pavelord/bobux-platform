extends PanelContainer
## Nonmodal local selection and rigid R6/R15 fitting. Browsing and preview
## never edit the scene; only explicit Apply can add a fitted copy.
const Fit := preload("res://addons/roblox_studio/studio_accessory_fit.gd")
const Preview := preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Adjust := preload("res://addons/roblox_studio/studio_accessory_adjust.gd")
const Context := preload("res://addons/roblox_studio/studio_accessory_context.gd")
const PANEL := "StudioAccessoryFitting"
const HELP := "Static local mesh, fitted rigid accessory or Bobux Model with 1–32 plain Plastic parts."
var host: Control
var part: LineEdit
var sample_in := 0.0
var document: Control
var workspace: Node3D
var form: VBoxContainer
var step: Label
var prompt: Label
var hint: Label
var next: Button
var source_id := 0
var plan := {}
var targets: Array[Dictionary] = []
var chosen := {}
var preview: Preview
var guide: MeshInstance3D
var picker: OptionButton
var adjust: Adjust
var surroundings: Context
var mounts := {}
var copies: Array[MeshInstance3D] = []
var frame: MeshInstance3D
var expression: MeshInstance3D
var submitted := false
var primitive: Button
var local_part := false
var back_view := false


static func available(studio: Control) -> bool:
	if not is_instance_valid(studio) or studio.is_queued_for_deletion() or not studio.is_inside_tree(): return false
	if studio.active_document_script_id != 0 or studio._script_focus_mode: return false
	if is_instance_valid(studio.script_editor_tabs) and studio.script_editor_tabs.is_visible_in_tree(): return false
	var view: Control = studio.viewport_container_node
	return is_instance_valid(view) and not view.is_queued_for_deletion() and view.is_visible_in_tree() \
			and studio.is_ancestor_of(view) and is_instance_valid(studio.placement_parent)


func open(studio: Control) -> void:
	if not available(studio):
		queue_free()
		return
	host = studio
	document = studio.viewport_container_node
	workspace = studio.placement_parent
	name = PANEL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	var surface: StyleBoxFlat = host._studio_panel_style(Color.WHITE, Color("#BFC3C8"), 1, 3)
	surface.set_content_margin_all(10)
	surface.shadow_color = Color(0, 0, 0, 0.12)
	surface.shadow_size = 3
	add_theme_stylebox_override("panel", surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _label(header, "Accessory Fitting Tool")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	var close: Button = host._create_studio_icon_button("Close", "Close Accessory Fitting Tool", Vector2(24, 24))
	close.name = "CloseAccessoryFitting"
	close.accessibility_name = "Close Accessory Fitting Tool"
	var focus: StyleBoxFlat = host._studio_panel_style(Color.TRANSPARENT, Color("#1964BB"), 2, 3)
	close.focus_mode = Control.FOCUS_ALL
	close.add_theme_stylebox_override("focus", focus)
	close.pressed.connect(dismiss)
	header.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.focus_mode = Control.FOCUS_NONE
	column.add_child(scroll)
	form = VBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(form)
	step = _label(form, "Select")
	step.add_theme_color_override("font_color", Color("#1964BB"))
	step.add_theme_font_size_override("font_size", 14)
	prompt = _label(form, "Select a MeshPart, Accessory or Model in Explorer.")
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	form.add_child(row)
	_label(row, "Part")
	part = LineEdit.new()
	part.name = "Part"
	part.accessibility_name = "Selected accessory source"
	part.editable = false
	part.focus_mode = Control.FOCUS_NONE
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part.custom_minimum_size.y = 26
	row.add_child(part)
	primitive = Button.new()
	primitive.name = "UseBobuxPrimitive"
	primitive.text = "Use Bobux primitive"
	primitive.tooltip_text = "Bobux only: preview a local copy. No mesh conversion or export."
	primitive.hide()
	primitive.pressed.connect(_accept_part)
	form.add_child(primitive)
	hint = _label(form, HELP)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("#565D66"))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.focus_mode = Control.FOCUS_ALL
	cancel.add_theme_stylebox_override("focus", focus)
	cancel.custom_minimum_size.y = 28
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(dismiss)
	footer.add_child(cancel)
	next = Button.new()
	next.text = "Continue"
	next.disabled = true
	next.tooltip_text = "Head, chest, neck and back for R6/R15. Waist for R15."
	next.pressed.connect(_advance)
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(next)
	# Overlay the left edge of the document without moving or persisting docks.
	host.add_child(self)
	document.visibility_changed.connect(_place)
	document.item_rect_changed.connect(_place)
	document.tree_exiting.connect(dismiss)
	host.resized.connect(_place)
	minimum_size_changed.connect(_place)
	refresh()


func _label(parent: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _source_name() -> String:
	# Use the live selection, not the last Explorer row or an owning rig.
	if host.selected_blocks.size() > 1: return ""
	var nodes: Array = host.editor_selection.get_nodes()
	if nodes.size() != 1 or not nodes[0] is Node3D: return ""
	var source: Node3D = nodes[0]
	if not host.placement_parent.is_ancestor_of(source): return ""
	if source.get_meta("roblox_class", "") not in ["Part", "MeshPart", "Model", "Accessory"]: return ""
	if host._get_selected_character_root() != null and source.get_meta("roblox_class", "") != "Accessory": return ""
	var raw: Variant = source.get_meta("Name", source.get_meta("block_name", source.name))
	if raw is String or raw is StringName:
		if not str(raw).is_empty(): return str(raw)
	return str(source.name)


func _place() -> void:
	if is_queued_for_deletion(): return
	if not available(host) or document != host.viewport_container_node or get_parent() != host:
		dismiss()
		return
	var area := document.get_global_rect().intersection(host.get_global_rect()).intersection(host.get_viewport_rect())
	var room := area.size - Vector2(12, 12)
	var minimum := get_combined_minimum_size().max(Vector2(182, 112))
	if room.x < minimum.x or room.y < minimum.y:
		dismiss()
		return
	var desired := Vector2(clampf(room.x - 92, 210, 264), 228) if plan.is_empty() else Vector2(330, 542)
	var bounds := desired.max(minimum).min(room)
	var corner := area.position + Vector2(6, 6)
	if size != bounds: size = bounds
	if global_position != corner: global_position = corner


func refresh() -> void:
	_place()
	if not is_queued_for_deletion(): _sync_name()


func _sync_name() -> void:
	sample_in = 0.12
	var current := _source_name()
	var model := host._get_selected_editor_node() as Node3D if not current.is_empty() else null
	var id := model.get_instance_id() if model != null else 0
	if not plan.is_empty():
		if id != source_id: dismiss()
		return
	var standalone: bool = model is MeshInstance3D and model.get_meta("roblox_class", "") == "Part"
	if id != source_id:
		source_id = id
		local_part = false
	var blocked := not Fit.candidate(host, model)
	var invalid: bool = standalone and (not local_part or blocked)
	primitive.visible = invalid and not blocked
	var shown := "" if invalid else current
	if part.text != shown or step.text != ("Invalid Selection" if invalid else "Select") or primitive.visible:
		part.text = shown
		step.text = "Invalid Selection" if invalid else "Select"
		prompt.text = "Select a MeshPart, Accessory or Model in Explorer."
		hint.text = HELP
		if invalid:
			prompt.text = "A plain Part is not a Roblox accessory source."
			hint.text = "Optional: fit a local Bobux copy." if not blocked else HELP
		elif standalone:
			hint.text = "Bobux primitive preview. Apply creates an editable local copy, not a MeshPart."
		elif model != null and model.get_meta("roblox_class", "") == "Accessory":
			hint.text = "Select a rigid accessory on an editable Bobux rig." if blocked else "Fit an independent copy to another character. The original stays on this rig."
		elif model != null and model.get_meta("roblox_class", "") == "MeshPart":
			hint.text = "Use an unlocked local mesh with one plain, opaque material and no skin." if blocked else "A static copy will keep the original shape and vertex colors."
	next.disabled = invalid or blocked


func _accept_part() -> void:
	if not _active() or not primitive.visible: return
	var node := host._get_selected_editor_node() as MeshInstance3D
	if node == null or node.get_instance_id() != source_id or not Fit.candidate(host, node): return
	local_part = true
	_sync_name()


func _active() -> bool:
	return not is_queued_for_deletion() and is_visible_in_tree() and available(host) and get_parent() == host \
			and document == host.viewport_container_node and workspace == host.placement_parent \
			and not host.is_restoring_history and not host._is_studio_editing_locked(false)


# Setup passes a single existing local item and a frozen target attachment.
# Starting from Select is essential: _advance on an existing plan is Apply.
func review_target(item: Node3D, goal: Dictionary) -> bool:
	if not _active() or not plan.is_empty() or submitted or next.disabled or not is_instance_valid(item) \
			or item.get_meta("roblox_class", "") != "Accessory" or item.get_instance_id() != source_id \
			or Fit.matching_rig(host, goal) == null: return false
	_advance()
	if not _active() or plan.is_empty() or not is_instance_valid(picker): return false
	for i in targets.size():
		if targets[i].id != goal.id: continue
		picker.select(i + 1)
		_picked(i + 1)
		return _active() and chosen == goal and not next.disabled
	return false


func _advance() -> void:
	if not _active() or next.disabled or submitted: return
	if not plan.is_empty():
		next.disabled = true
		submitted = true
		if not chosen.is_empty() and is_instance_valid(picker) and picker.selected > 0 and picker.selected <= targets.size() \
				and targets[picker.selected - 1].id == chosen.id and mounts.get(chosen.slot) == chosen \
				and Fit.commit(host, plan, chosen, adjust.offset(), adjust.angle(), adjust.factor()):
			dismiss()
		else:
			hint.text = "The fit changed or could not be saved. Cancel and reopen to refresh."
		return
	var current := Fit.source(host)
	if current.is_empty() or current.id != source_id \
			or (host._get_selected_editor_node().get_meta("roblox_class", "") == "Part" and not local_part):
		hint.text = HELP
		return
	targets = Fit.choices(host)
	if current.has("owner"):
		for i in range(targets.size() - 1, -1, -1):
			if targets[i].id == current.owner.id: targets.remove_at(i)
		if targets.is_empty():
			hint.text = "Add a second editable R15 or R6 character to receive this accessory."
			return
	if targets.is_empty():
		hint.text = "Add an editable R15 or R6 character with a HatAttachment first."
		return
	plan = current
	step.text = "Fit • " + part.text
	step.clip_text = true
	step.tooltip_text = "Rigid accessory fit. Apply adds an editable copy and leaves the source unchanged."
	prompt.hide()
	part.get_parent().hide()
	form.add_theme_constant_override("separation", 5)
	(form.get_parent() as ScrollContainer).horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	next.text = "Apply"
	next.disabled = true
	next.tooltip_text = "Add the fitted copy to the chosen character."
	picker = OptionButton.new()
	picker.accessibility_name = "Target R15 or R6 character"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_item("Choose character…")
	picker.set_item_disabled(0, true)
	for target in targets:
		picker.add_item(target.name)
		picker.set_item_tooltip(picker.item_count - 1, target.kind + "  /  " + target.name)
	picker.select(0)
	picker.item_selected.connect(_picked)
	form.add_child(picker)
	preview = Preview.new()
	form.add_child(preview)
	preview.build_stage()
	preview.custom_minimum_size = Vector2(146, 164)
	var camera := preview._screen.get_camera_3d()
	if camera != null:
		camera.size = 4.65
		camera.position.y = .32
	guide = _add_shape("Box", Transform3D.IDENTITY, Color("#B7C7DA"))
	guide.hide()
	for piece in plan.pieces:
		if piece.shape == "MeshPart":
			var clean := Fit.StaticMesh.build(piece)
			preview._stage.add_child(clean)
			copies.append(clean)
		else:
			copies.append(_add_shape(piece.shape, piece.pose, piece.color))
	frame = Adjust.wireframe()
	frame.hide()
	preview._stage.add_child(frame)
	surroundings = Context.new()
	form.add_child(surroundings)
	surroundings.build(self)
	adjust = Adjust.new()
	form.add_child(adjust)
	adjust.build(Fit.SLOTS)
	adjust.slot_changed.connect(_choose_mount)
	adjust.pose_changed.connect(_draw_fit)
	form.move_child(hint, -1)
	hint.text = "Pick a target to preview. Apply adds a copy, not a replacement."
	_place()


func _add_shape(shape: String, pose: Transform3D, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = host._create_mesh_for_shape(shape)
	mesh.transform = pose
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	preview._stage.add_child(mesh)
	return mesh


func _picked(index: int) -> void:
	if submitted or not _active() or not is_instance_valid(picker) or index != picker.selected: return
	next.disabled = true
	chosen = {}
	surroundings.reset_target()
	for copy in copies: copy.hide()
	guide.hide()
	frame.hide()
	mounts.clear()
	adjust.enable(mounts)
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	if index <= 0 or index > targets.size(): return
	var target := targets[index - 1]
	var rig := Fit.matching_rig(host, target)
	if rig == null or Fit.source(host) != plan:
		hint.text = "Source or rig changed. Cancel and reopen to refresh."
		return
	mounts["Hat"] = target
	for slot in ["Hair", "Face", "Neck", "Front", "Back", "WaistFront", "WaistBack"]:
		var state := Fit.target(host, rig, slot)
		if not state.is_empty(): mounts[slot] = state
	# Only render our own built-in normalized guide. Never clone a user's
	# scene or read the active account's wardrobe in the fitting tool.
	if is_instance_valid(expression): expression.free()
	if target.rounded:
		guide.mesh = Fit.Factory.Geometry.parts().Head.mesh
		if Fit.Factory.Geometry.face_texture() != null:
			expression = MeshInstance3D.new()
			expression.mesh = Fit.Factory.Geometry.face_mesh()
			var material := StandardMaterial3D.new()
			material.albedo_texture = Fit.Factory.Geometry.face_texture()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			expression.material_override = material
			guide.add_child(expression)
	else:
		guide.mesh = BoxMesh.new()
	var preferred := str(plan.get("owner", {}).get("slot", "Hat"))
	adjust.enable(mounts, preferred)
	if chosen.is_empty():
		hint.text = "%s has no %s. Choose another mount to preview." % [target.kind, Fit.SLOTS[preferred][0]]
	_place()


func _choose_mount(slot: String) -> void:
	if submitted or not _active() or not mounts.has(slot): return
	chosen = mounts[slot]
	if chosen.rounded:
		guide.mesh = Fit.Factory.Geometry.parts().Head.mesh
	elif not guide.mesh is BoxMesh:
		guide.mesh = BoxMesh.new()
	if is_instance_valid(expression): expression.visible = chosen.rounded
	# Automatically face the back of the target when testing a backpack.
	# Preserve the user's own orbit offset when returning to the front.
	if back_view != (slot in ["Back", "WaistBack"]):
		preview._stage.rotation.y += -PI if back_view else PI
		back_view = not back_view
	guide.transform = chosen.guide
	guide.show()
	var camera := preview._screen.get_camera_3d()
	if camera != null:
		var envelope: AABB = Fit.SLOTS[slot][2]
		var aspect := maxf(.5, preview.size.x / maxf(1.0, preview.size.y))
		var width := envelope.size.x
		if slot in ["WaistFront", "WaistBack"]:
			width = Vector2(width, envelope.size.z).length()
		camera.size = maxf(envelope.size.y + (1.25 if slot == "Face" else .75), (width + .55) / aspect)
		camera.position = Vector3(0, envelope.get_center().y, 11)
	_draw_fit()


func _draw_fit() -> void:
	if submitted or not _active() or chosen.is_empty(): return
	next.disabled = true
	var fit := Fit.adjusted(plan, chosen.slot, adjust.offset(), adjust.angle(), adjust.factor())
	if fit.is_empty() or fit.poses.size() != copies.size():
		hint.text = "Invalid fit. Reset to start again."
		return
	for i in copies.size():
		copies[i].transform = fit.poses[i]
		copies[i].show()
	frame.position = fit.limit.get_center()
	frame.scale = fit.limit.size
	frame.material_override.albedo_color = Color("#218053" if fit.fits else "#BD3430")
	frame.show()
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	next.disabled = not fit.fits
	if fit.fits:
		hint.text = "%s • %.0f%% of source • drag to rotate view." % [chosen.kind, plan.shrink * adjust.factor() * 100.0]
	else:
		hint.text = "Outside classic %s bounds. Move or shrink to fit." % chosen.slot
	surroundings.refresh(fit)


func _process(delta: float) -> void:
	if is_queued_for_deletion(): return
	if not _active():
		dismiss()
		return
	# StudioSelection is a weak list without a change signal. Poll only the
	# candidate identity while open; do real conversion only on demand.
	sample_in -= delta
	if sample_in <= 0.0: _sync_name()


func dismiss() -> void:
	if is_queued_for_deletion(): return
	hide()
	queue_free()
