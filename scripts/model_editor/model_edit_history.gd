extends HBoxContainer
## Per-document reversible edits, shared by the toolbar and keyboard.
## Property edits store deltas only. Structural edits retain the *actual* node
## until undone, redone or discarded by UndoRedo (never a serialized mesh box).
const LIMIT := 64
const Style = preload("res://scripts/creation_hub/workshop_sources.gd")

var _editor: Control
var _timeline := UndoRedo.new()
var _undo: Button
var _redo: Button

func setup(editor: Control) -> void:
	_editor = editor
	_timeline.max_steps = LIMIT
	_undo = Style.action(self, "UndoModelEdit", "Undo", step.bind(false))
	_redo = Style.action(self, "RedoModelEdit", "Redo", step.bind(true))
	_refresh()

func reset() -> void:
	_timeline.clear_history()
	_refresh()

func _exit_tree() -> void:
	# Detached nodes are not owned by the scene tree.
	_timeline.clear_history()

func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or not is_instance_valid(_timeline): return
	# UndoRedo derives from Object. Clearing its actions does not free it.
	# Keep it alive across _exit_tree() and possible reparenting.
	var owned := _timeline
	_timeline = null
	owned.free()

func step(forward: bool) -> void:
	if _editor._drag_transform or _editor._summary.visible or is_instance_valid(_editor._review):
		return
	if forward and not _timeline.has_redo() or not forward and not _timeline.has_undo():
		return
	var index := _timeline.get_current_action() + int(forward)
	var label := _timeline.get_action_name(index)
	var applied := _timeline.redo() if forward else _timeline.undo()
	_refresh()
	if applied:
		_editor._set_status(("Redid " if forward else "Undid ") + label + ".")

func _refresh() -> void:
	_undo.disabled = not _timeline.has_undo()
	_redo.disabled = not _timeline.has_redo()
	var i := _timeline.get_current_action()
	var back := "" if _undo.disabled else " " + _timeline.get_action_name(i)
	var next := "" if _redo.disabled else " " + _timeline.get_action_name(i + 1)
	_undo.tooltip_text = "Undo%s (Ctrl+Z)" % back
	_redo.tooltip_text = "Redo%s (Ctrl+Y / Ctrl+Shift+Z)" % next

func insert(part: Node3D, label: String) -> void:
	_timeline.create_action(label)
	_timeline.add_do_method(_attach.bind(part, _editor._parts_root.get_child_count()))
	_timeline.add_do_reference(part)
	_timeline.add_undo_method(_detach.bind(part, _editor._selected_node))
	_timeline.commit_action()
	_refresh()

func remove(part: Node3D, after: Node3D) -> void:
	_timeline.create_action("delete " + str(part.name))
	_timeline.add_do_method(_detach.bind(part, after))
	_timeline.add_undo_method(_attach.bind(part, part.get_index()))
	_timeline.add_undo_reference(part)
	_timeline.commit_action()
	_refresh()

func _attach(part: Node3D, index: int) -> void:
	_editor._parts_root.add_child(part, true)
	if part.get_index() != index:
		_editor._parts_root.move_child(part, index)
	_editor._select_node(part)

func _detach(part: Node3D, after: Node3D) -> void:
	_editor._parts_root.remove_child(part)
	_editor._select_node(after, false)

func remember(label: String, part: Node3D, field: StringName, before: Variant, after: Variant) -> void:
	if before == after:
		return
	_timeline.create_action(label)
	_timeline.add_do_method(_restore.bind(part, field, after))
	_timeline.add_undo_method(_restore.bind(part, field, before))
	# UI already applied the live change. Don't reset focus on every keystroke.
	_timeline.commit_action(false)
	_refresh()

func _restore(part: Node3D, field: StringName, value: Variant) -> void:
	match field:
		&"pose":
			set_pose(part, value)
		&"paint":
			part.set_meta("bobux_color", value[0])
			var mesh := part.get_node_or_null("Mesh") as MeshInstance3D
			if mesh != null:
				mesh.set_surface_override_material(0, value[1])
		&"anchored", &"can_collide":
			set_flag(part, field, value)
		&"name":
			part.name = value
	_editor._select_node(part, false)

static func pose(part: Node3D) -> Array:
	# Preserve the editable Euler angles and scale, not a basis decomposition
	# that can wrap angles or introduce drift in the saved-state fingerprint.
	return [part.position, part.rotation, part.scale]

static func set_pose(part: Node3D, state: Array) -> void:
	part.position = state[0]
	part.rotation = state[1]
	part.scale = state[2]

static func paint(part: Node3D) -> Array:
	var mesh := part.get_node_or_null("Mesh") as MeshInstance3D
	return [part.get_meta("bobux_color") if part.has_meta("bobux_color") else null,
			mesh.get_surface_override_material(0) if mesh != null else null]

static func set_flag(part: Node3D, field: StringName, enabled: bool) -> void:
	part.set_meta(field, enabled)
	if field == &"can_collide":
		var shape := part.get_node_or_null("Collision") as CollisionShape3D
		if shape != null:
			shape.disabled = not enabled
