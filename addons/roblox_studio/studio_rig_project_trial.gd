extends VBoxContainer
## Check Body > Accessories: a disposable preview of one rigid item from
## another local rig. No catalog, asset IDs, instance duplication or saves.
const Fitting := preload("res://addons/roblox_studio/studio_accessory_select.gd")
const Fit := preload("res://addons/roblox_studio/studio_accessory_fit.gd")
const Life := preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd")
const MAX_ROWS := 96
const MAX_NODES := 2048
var dialog: AcceptDialog
var picker := OptionButton.new()
var add := Button.new()
var clear := Button.new()
var review := Button.new()
var displayed := {}
var info := Label.new()
var entries: Array[Dictionary] = []
var samples: Array[MeshInstance3D] = []
var loaded := false


func build(window: AcceptDialog) -> void:
	dialog = window
	name = "ProjectAccessoryTrial"
	var title := Label.new()
	title.text = "From project   /   Preview only"
	add_child(title)
	picker.name = "TrialSource"
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size.y = 28
	picker.add_item("Choose a fitted accessory…")
	picker.disabled = true
	picker.item_selected.connect(_selected)
	add_child(picker)
	var row := HBoxContainer.new()
	add_child(row)
	for action in [add, clear]:
		action.disabled = true
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action)
	add.text = "Try on"
	add.name = "TrialAdd"
	add.pressed.connect(_show_trial)
	clear.text = "Clear trial"
	clear.name = "TrialClear"
	clear.pressed.connect(_discard)
	review.name = "OpenTrialFit"
	review.text = "Fit This Item…"
	review.tooltip_text = "Close Setup and review a copy in the Accessory Fitting Tool. Only Apply changes the model."
	review.disabled = true
	review.pressed.connect(_review)
	add_child(review)
	info.name = "TrialStatus"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(275, 75)
	info.size = info.custom_minimum_size
	add_child(info)
	visibility_changed.connect(_load_entries)
	_load_entries()


func _ready_for_preview() -> bool:
	if not is_visible_in_tree() or not is_instance_valid(dialog) or dialog.is_queued_for_deletion(): return false
	if not is_instance_valid(dialog.host) or not is_instance_valid(dialog.model): return false
	var host: Node = dialog.host
	var model: Node3D = dialog.model
	return is_instance_valid(model) and model.is_inside_tree() and Fit._ready_for_edit(host) \
			and not host.studio_playtest_active and host.active_document_script_id == 0 and not host._script_focus_mode \
			and host.editor_selection.get_nodes() == [model.get_node_or_null("Humanoid")]


func _load_entries() -> void:
	if loaded or not _ready_for_preview(): return
	loaded = true
	var host: Node = dialog.host
	var inspected := 0
	var targets := {}
	# Store only bounded identities and mount snapshots. Heavy geometry is
	# checked and copied on Try on, never for every row when the tab opens.
	for rig in host.get_tree().get_nodes_in_group("studio_character_models"):
		if entries.size() >= MAX_ROWS or inspected >= MAX_NODES: break
		if not rig is Node3D or rig == dialog.model or rig.get_parent() != host.placement_parent: continue
		var carriers := {}
		for i in mini(rig.get_child_count(), MAX_NODES - inspected):
			inspected += 1
			var item := rig.get_child(i) as Node3D
			if item == null or item.get_meta("roblox_class", "") != "Accessory" or not Fit.candidate(host, item): continue
			var slot := Fit.Refit.slot(item, Fit.SLOTS, Fit.MAX_PARTS)
			if slot.is_empty(): continue
			if not targets.has(slot): targets[slot] = Fit.target(host, dialog.model, slot)
			if not carriers.has(slot): carriers[slot] = Fit.target(host, rig, slot)
			if targets[slot].is_empty() or carriers[slot].is_empty(): continue
			entries.append({"carrier": carriers[slot], "target":targets[slot], "id":item.get_instance_id(),
					"pose":item.global_transform, "label":item.name})
			picker.add_item("%s   /   %s · %s" % [slot, str(rig.name).left(28), str(item.name).left(32)])
			if entries.size() == MAX_ROWS: break
	picker.disabled = entries.is_empty()
	_selected(0)


func _selected(index: int) -> void:
	add.disabled = index < 1 or index > entries.size() or index != picker.selected
	review.disabled = add.disabled or displayed.is_empty() or entries[index - 1].id != displayed.id
	if entries.is_empty():
		info.text = "To test another item, fit a compatible accessory to a second rig in this place."
	else:
		info.text = "Try one item at a time. Untick Mounted items to see the trial alone."


func _discard() -> void:
	for part in samples:
		if not is_instance_valid(part): continue
		Life.detach_render_instance(part)
		part.free()
	samples.clear()
	displayed = {}
	clear.disabled = true
	dialog.preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	_selected(picker.selected)


func _read(row: Dictionary) -> Dictionary:
	var host: Node = dialog.host
	var model: Node3D = dialog.model
	if Fit.matching_rig(host, row.target) != model: return {}
	var source_rig := Fit.matching_rig(host, row.carrier)
	if not is_instance_valid(source_rig) or source_rig == model or not is_instance_id_valid(row.id): return {}
	var item := instance_from_id(row.id) as Node3D
	var slot: String = row.target.slot
	if item == null or item.get_parent() != source_rig or item.global_transform != row.pose or item.name != row.label \
			or not Fit.candidate(host, item) or Fit.Refit.slot(item, Fit.SLOTS, Fit.MAX_PARTS) != slot: return {}
	var copied := Fit.Refit.capture(host, item, row.carrier, Fit.SLOTS[slot][0])
	if copied.is_empty(): return {}
	var fit := Fit.adjusted(copied, slot, Vector3.ZERO, Vector3.ZERO, 1.0)
	if not fit.get("fits", false): return {}
	# Strip the target part's authored dimensions; preview.show_pose reapplies
	# them each frame. The source rig scale was removed once in Refit.capture.
	var frame: Transform3D = row.target.carrier_pose.affine_inverse() * row.target.frame
	for piece: Dictionary in copied.pieces:
		piece.pose = frame * piece.pose.scaled(Vector3.ONE * row.target.factor)
		if not piece.pose.is_finite(): return {}
	return copied


func _sample(piece: Dictionary) -> MeshInstance3D:
	if piece.shape == "MeshPart": return Fit.StaticMesh.build(piece)
	var part := MeshInstance3D.new()
	part.mesh = dialog.host._create_mesh_for_shape(piece.shape)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = piece.color
	part.material_override = mat
	part.transform = piece.pose
	return part


func _show_trial() -> void:
	if not _ready_for_preview() or add.disabled or picker.selected <= 0 or picker.selected > entries.size(): return
	var row := entries[picker.selected - 1]
	var source := _read(row)
	var parent := dialog.preview._meshes.get(row.target.limb) as MeshInstance3D
	if source.is_empty() or not is_instance_valid(parent):
		info.text = "That item changed or is unsupported. Check its fit and reopen Setup."
		return
	_discard()
	for piece: Dictionary in source.pieces:
		var copy := _sample(piece)
		parent.add_child(copy)
		samples.append(copy)
	displayed = source
	review.disabled = false
	clear.disabled = false
	dialog.preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	info.text = "%s trial on %s. Fit opens a separate editor. Only Apply adds a copy." % [row.target.slot, row.target.limb]


func _review() -> void:
	if not _ready_for_preview() or review.disabled or samples.is_empty() or displayed.is_empty() \
			or picker.selected <= 0 or picker.selected > entries.size(): return
	if dialog.closet.selected_trial() != null or not dialog.base_colors.is_empty():
		info.text = "Finish or restore the trial clothing and reset the preview tone before leaving Setup."
		return
	var host: Control = dialog.host
	if not Fitting.available(host) or host.get_node_or_null(Fitting.PANEL) != null:
		info.text = "Close the other fitting tool and reopen Setup."
		return
	# Compare the complete geometry, materials, welds and pin, not just
	# the picker row. A renamed or replaced item cannot inherit this trial.
	var row := entries[picker.selected - 1]
	if row.id != displayed.id or _read(row) != displayed:
		review.disabled = true
		info.text = "That trial changed. Try the item again or reopen Setup."
		return
	var item := instance_from_id(row.id) as Node3D
	var previous: Node = dialog.model.get_node("Humanoid")
	host._set_editor_selection([item])
	var fitting := Fitting.new()
	fitting.open(host)
	if not fitting.review_target(item, row.target) or _read(row) != displayed:
		fitting.dismiss()
		if is_instance_valid(previous) and host.editor_selection.get_nodes() == [item]:
			host._set_editor_selection([previous])
		info.text = "Could not open this fit. Check the source, attachment and available space."
		return
	dialog.hide()
	dialog.queue_free()