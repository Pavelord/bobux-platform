extends Button
## A/B appearance only. The baseline contains geometry, original materials
## and local attachment offsets from the isolated viewport. It never stores a
## bind pose: each body segment follows the exact current timeline frame.
var panel: AcceptDialog
var view: SubViewportContainer
var baseline := {}
var holding := false
var pending := false
var original: Node3D
var doubles := {}


func capture(window: AcceptDialog) -> void:
	panel = window
	view = panel.preview
	name = "HoldOriginal"
	text = "Hold Original"
	tooltip_text = "Hold to compare the original look at the same pose. Release to return to your trial."
	custom_minimum_size = Vector2(136, 26)
	focus_mode = Control.FOCUS_ALL
	disabled = true
	for key in view._meshes:
		var source: MeshInstance3D = view._meshes[key]
		var layers := []
		for piece in source.get_children():
			if not piece is MeshInstance3D or not piece.visible or piece.mesh == null: continue
			layers.append({"node": piece, "mesh": piece.mesh, "material": piece.get_active_material(0), "offset": piece.transform})
			piece.visibility_changed.connect(_invalidate)
		baseline[key] = {"node": source, "mesh": source.mesh, "material": source.get_active_material(0), "layers": layers}
		source.child_entered_tree.connect(_invalidate.unbind(1))
		source.child_exiting_tree.connect(_invalidate.unbind(1))
	button_down.connect(_begin)
	button_up.connect(_restore)
	focus_exited.connect(_restore)
	mouse_exited.connect(_restore)
	visibility_changed.connect(_restore)
	panel.focus_exited.connect(_restore)
	panel.tabs.tab_changed.connect(_restore.unbind(1))


func _invalidate() -> void:
	if pending or holding or not is_inside_tree() or is_queued_for_deletion(): return
	pending = true
	refresh.call_deferred()


func _changed() -> bool:
	for row in baseline.values():
		var source: MeshInstance3D = row.node
		if not is_instance_valid(source): continue
		if source.get_active_material(0) != row.material or source.get_child_count() != row.layers.size(): return true
		for child in row.layers:
			if not is_instance_valid(child.node) or not child.node.visible: return true
	return false


func refresh() -> void:
	pending = false
	if not holding and is_inside_tree() and is_instance_valid(panel) and not panel.is_queued_for_deletion():
		disabled = not _changed()


func _create() -> void:
	# Reuse immutable local resources. No duplicate scene, no source scripts,
	# no owner, no physics, no profile reads and no extra render viewport.
	original = Node3D.new()
	original.name = "OriginalAppearance"
	original.hide()
	view._stage.add_child(original)
	for key in baseline:
		var row: Dictionary = baseline[key]
		var body := MeshInstance3D.new()
		body.mesh = row.mesh
		body.material_override = row.material
		original.add_child(body)
		doubles[key] = body
		for layer in row.layers:
			var copy := MeshInstance3D.new()
			copy.mesh = layer.mesh
			copy.material_override = layer.material
			copy.transform = layer.offset
			body.add_child(copy)


func _begin() -> void:
	if disabled or holding or not is_visible_in_tree() or panel.is_queued_for_deletion() \
			or not is_instance_valid(panel.model) or not panel.model.is_inside_tree() or panel.model.is_queued_for_deletion() \
			or not is_instance_valid(panel.host) or panel.host.editor_selection.get_nodes() != [panel.model.get_node_or_null("Humanoid")] \
			or not _changed(): return
	for row in baseline.values():
		if not is_instance_valid(row.node) or not row.node.visible: return
	if not is_instance_valid(original): _create()
	holding = true
	follow_pose()
	for row in baseline.values(): row.node.hide()
	original.show()
	text = "Original"
	view._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func follow_pose() -> void:
	if not holding: return
	for key in doubles: doubles[key].transform = baseline[key].node.transform


func _restore() -> void:
	if not holding: return
	if is_instance_valid(original): original.hide()
	for row in baseline.values():
		if is_instance_valid(row.node): row.node.show()
	holding = false
	text = "Hold Original"
	if is_instance_valid(view) and is_instance_valid(view._screen):
		view._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	_invalidate()