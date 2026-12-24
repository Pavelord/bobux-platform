extends RefCounted
## Evaluate the same logical selection as the actual command, not just meshes.
const Clipboard = preload("res://addons/roblox_studio/studio_clipboard_commands.gd")
const Groups = preload("res://addons/roblox_studio/studio_group_commands.gd")
const Edit = preload("res://addons/roblox_studio/studio_edit_commands.gd")
const LightDefaults := preload("res://addons/roblox_studio/studio_light_defaults.gd")

# Ordinary clipboard commands also accept GUI and other non-spatial roots.
# Offer an explicit pose guarantee only for complete detached 3D snapshots.
static func _can_paste_original(studio: Node, into: bool) -> bool:
	if studio.block_clipboard.is_empty() or not is_instance_valid(studio.data_model): return false
	var world := studio.placement_parent as Node3D
	if not is_instance_valid(world) or studio.data_model.get_workspace() != world or not studio.is_ancestor_of(world): return false
	for entry in studio.block_clipboard:
		if not entry is Dictionary or not entry.get("paths") is Dictionary or not entry.get("owner") is Clipboard.Detached: return false
		var source: Variant = entry.get("source")
		if typeof(source) != TYPE_OBJECT or not is_instance_valid(source) or not source is Node3D: return false
		if source.is_inside_tree() or source.is_queued_for_deletion() or source.get_parent() != null: return false
		if entry.owner.node != source or not source.get_meta("roblox_properties", {}) is Dictionary: return false
		if source.get_meta("roblox_class", "") != "Model" and not source.is_in_group("studio_parts"): return false
		var pose: Variant = entry.get("world")
		if not pose is Transform3D or not pose.is_finite() or pose.basis.determinant() == 0.0: return false

	# Only active Workspace destinations. Inspect ancestor paths, never
	# enumerate or materialize the contents of the selected branches.
	if into and studio.explorer_selection_pending: return false
	var parents: Array = studio.editor_selection.get_nodes() if into else [world]
	if parents.is_empty(): return false
	for parent in parents:
		if not is_instance_valid(parent) or not parent is Node3D or not parent.is_inside_tree(): return false
		if parent != world and not world.is_ancestor_of(parent): return false
		var frame: Transform3D = parent.global_transform
		if not frame.is_finite() or frame.basis.determinant() == 0.0: return false
		var cursor: Node = parent
		while cursor != world:
			if not cursor is Node3D or cursor.is_queued_for_deletion(): return false
			if cursor.get_meta("roblox_class", "") not in ["Model", "Folder"] and not cursor.is_in_group("studio_parts"): return false
			if not cursor.get_meta("roblox_properties", {}) is Dictionary or Edit.Selection.locked(cursor): return false
			cursor = cursor.get_parent()
	return true

static func evaluate(studio: Node, id: int) -> Dictionary:
	if id in [LightDefaults.SAVE, LightDefaults.RESET]:
		return LightDefaults.describe(studio, id)
	var editing: bool = not studio.studio_playtest_active and not studio.studio_operation_busy and not studio.is_restoring_history
	var enabled := true
	var reason := ""
	if not editing and (id in [101,102,103,104,105,107,110,111,118,119,120,121,122,508,514,515] or (id >= 201 and id <= 222) or id in [225, 226]):
		enabled = false
		reason = "Stop Play and wait for the current editor operation to finish."
	elif id == 121:
		const ImageDialog := preload("res://addons/roblox_studio/studio_image_dialog.gd")
		enabled = ImageDialog.target(studio) != null
		reason = ImageDialog.SELECT_HINT
	elif id == 201:
		enabled = studio.undo_history.size() > 1
		reason = "Nothing to undo."
	elif id == 202:
		enabled = not studio.redo_history.is_empty()
		reason = "Nothing to redo."
	elif id in [203,204,206,208]:
		enabled = not Clipboard.valid_roots(studio, studio.editor_selection.get_nodes()).is_empty()
		reason = "Select editable objects, not a service."
	elif id == 205:
		enabled = not studio.block_clipboard.is_empty()
		reason = "Clipboard is empty."
	elif id in [225, 226]:
		enabled = _can_paste_original(studio, id == 226)
		reason = "Copy Parts or Models and select an unlocked Workspace destination." if id == 226 else "Copy Parts or Models first."
	elif id == 215:
		enabled = Clipboard.can_paste_into(studio, studio.editor_selection.get_nodes())
		reason = "Copy objects and select one or more compatible destinations."
	elif id == 209:
		if Groups.Frames.is_gui_selection(studio):
			enabled = not Groups.Frames.plan(studio).is_empty()
			reason = "Select visible GUI siblings with a manual layout and the GUI overlay enabled."
		else:
			enabled = not Groups.group_targets(studio).is_empty()
			reason = "Select Parts or Models in Workspace, or GUI objects with the same parent."
	elif id == 219:
		enabled = not Groups.folder_targets(studio).is_empty()
		reason = "Select objects in the same service."
	elif id == 210:
		if Groups.Frames.is_gui_selection(studio):
			enabled = Groups.Frames.ungroup_target(studio) != null
			reason = "Select a transparent, unrotated Frame containing only GUI objects."
		else:
			enabled = not Groups.ungroup_targets(studio).is_empty()
			reason = "Select a Model or Folder to ungroup."
	elif id in [211,212,213,214,216]:
		enabled = not Edit.parts(studio).is_empty()
		reason = "Select Parts or a Model."
	elif id in [217,218]:
		enabled = not Groups.group_targets(studio).is_empty() and not studio._selection_has_locked_parts()
		reason = "Select unlocked Parts or Models."
	elif id in [401,407,408]:
		enabled = editing and not studio._studio_playtest_stopping
		reason = "A test or editor operation is already running."
	elif id in [402,403,405]:
		enabled = studio.studio_playtest_active
		reason = "Start a test first."
		if enabled and id != 402 and studio._studio_playtest_preparing:
			enabled = false
			reason = "Wait for the test to finish starting."
		if enabled and id == 405 and studio.studio_test_mode == "Run":
			enabled = false
			reason = "Run does not create a player."
	return {"enabled": enabled, "reason": "" if enabled else reason}
