extends ConfirmationDialog
## Align complete selection roots. Previews are transient meshes outside
## Workspace; moving the real nodes is a single, reversible edit on Apply.
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Selection = preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const Names = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const MODES := ["Min", "Center", "Max"]
const AXES := ["X", "Y", "Z"]

var host: Node
var roots: Array[Node] = []
var geometry: Array = []
var locked: Array[bool] = []
var alignment_mode: OptionButton
var space: OptionButton
var target: OptionButton
var active: OptionButton
var axes: Array[CheckBox] = []
var display: CheckBox
var summary: Label
var preview: Node3D
var offsets: Array[Vector3] = []
var picker: Label
var pick_ticket: Array = []
var pick_pressed := -1

static func show_for(studio: Node) -> void:
	if studio._is_studio_editing_locked() or studio.is_restoring_history or studio.has_node("StudioAlign"): return
	var selected := TreeEdit.roots(studio.editor_selection.get_nodes())
	if selected.size() < 2:
		if studio.toolbar_status_label: studio.toolbar_status_label.text = "Select at least two Parts or Models to align"
		return
	var dialog := load("res://addons/roblox_studio/studio_align_commands.gd").new() as ConfirmationDialog
	dialog.name = "StudioAlign"
	studio.add_child(dialog)
	dialog.setup(studio, selected)

func _capture_geometry() -> bool:
	geometry.clear()
	locked.clear()
	for root in roots:
		if not is_instance_valid(root) or not root is Node3D or not host.placement_parent.is_ancestor_of(root) or root.is_queued_for_deletion():
			return false
		var parts: Array[Node3D] = []
		if root.is_in_group("studio_parts"):
			parts.append(root)
		elif root.get_meta("roblox_class", "") == "Model":
			host._collect_editor_parts_recursive(root, parts)
		if parts.is_empty(): return false
		var points := PackedVector3Array()
		var is_locked := false
		for part in parts:
			if Selection.locked(part): is_locked = true
			points.append_array(PackedVector3Array(host._get_node_world_corners(part)))
		geometry.append(points)
		locked.append(is_locked)
	return true

func _choice(body: Control, heading: String, key: String, values: Array, selected: int) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = heading
	label.custom_minimum_size.x = 100
	row.add_child(label)
	var control := OptionButton.new()
	control.name = key
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.fit_to_longest_item = false
	for value in values: control.add_item(value)
	control.select(selected)
	control.item_selected.connect(func(_index: int): _refresh())
	row.add_child(control)
	body.add_child(row)
	return control

func setup(studio: Node, selected: Array[Node]) -> void:
	host = studio
	roots = selected
	if not _capture_geometry():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Align requires Parts or non-empty Models in Workspace"
		queue_free()
		return
	title = "Align"
	ok_button_text = "Align"
	dialog_hide_on_ok = false
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 308
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	alignment_mode = _choice(body, "Mode", "Mode", MODES, 1)
	space = _choice(body, "Align In", "Space", ["World", "Local"], 0)
	space.tooltip_text = "Local follows the orientation of your first selection."
	var row := HBoxContainer.new()
	var label := Label.new()
	label.custom_minimum_size.x = 100
	label.text = "Axes"
	row.add_child(label)
	for letter in AXES:
		var control := CheckBox.new()
		control.name = "Axis" + letter
		control.text = letter
		control.button_pressed = letter == "X"
		control.toggled.connect(func(_value: bool): _refresh())
		row.add_child(control)
		axes.append(control)
	body.add_child(row)
	target = _choice(body, "Align To", "Target", ["Selection Bounds", "Active Object"], 0)
	var choices: Array[String] = []
	for index in roots.size():
		choices.append("%d. %s" % [index + 1, Names.name_of(roots[index]).left(30)])
	active = _choice(body, "Active", "Active", choices, roots.size() - 1)
	if host.get_viewport().gui_embed_subwindows:
		var button := Button.new()
		button.name = "PickActive"
		button.text = "Pick"
		button.tooltip_text = "Choose a selected object in the viewport as the reference."
		button.pressed.connect(_begin_pick)
		active.get_parent().add_child(button)
		close_requested.connect(_abandon_pick)
	display = CheckBox.new()
	display.name = "Preview"
	display.text = "Preview in viewport"
	display.button_pressed = true
	display.toggled.connect(func(_value: bool): _refresh())
	body.add_child(display)
	summary = Label.new()
	summary.name = "Summary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(summary)
	# Measure wrapped text at the body's starting width before the first container layout.
	summary.size.x = body.custom_minimum_size.x
	confirmed.connect(_accept)
	canceled.connect(queue_free)
	preview = Node3D.new()
	preview.name = "StudioAlignPreview"
	host.placement_parent.get_parent().add_child(preview, true)
	_refresh()
	popup_centered()
	# Keep the middle of the scene visible while changing the preview.
	var viewport: Rect2 = host.viewport_container_node.get_global_rect()
	if viewport.size.x > size.x + 120 and viewport.size.y > size.y + 16:
		position = Vector2i(viewport.position) + Vector2i(12, 8)

func _exit_tree() -> void:
	_release_pick()
	if is_instance_valid(preview): preview.queue_free()

# One temporary surface in the document viewport. No global input callback,
# no synthetic forwarding to Select/Move, no second window or focus grab
# outside this explicit mode. The normal Align dialog remains exclusive.
func _pick_context() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(host) and get_parent() == host \
			and not host.is_queued_for_deletion() and not host._is_studio_editing_locked(false) and not host.is_restoring_history \
			and not host.is_gizmo_dragging and not host.is_box_selecting and not host.explorer_selection_pending \
			and is_instance_valid(host.viewport_container_node) and host.viewport_container_node.is_visible_in_tree() \
			and is_instance_valid(host.camera) and host.camera.get_viewport() == host._get_studio_subviewport() \
			and host.get_viewport().gui_embed_subwindows and target.selected == 1 \
			and TreeEdit.roots(host.editor_selection.get_nodes()) == roots


func _begin_pick() -> void:
	if not visible or not is_embedded() or is_instance_valid(picker) or not _pick_context(): return
	pick_ticket = host.editor_selection._nodes.duplicate(false)
	pick_pressed = -1
	preview.hide()
	hide()
	picker = Label.new()
	picker.name = "StudioAlignPick"
	picker.text = "Click a selected object to align to it. Esc or right-click to go back."
	picker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picker.add_theme_color_override("font_color", Color.WHITE)
	picker.add_theme_color_override("font_outline_color", Color.BLACK)
	picker.add_theme_constant_override("outline_size", 4)
	picker.clip_text = true
	picker.focus_mode = Control.FOCUS_ALL
	picker.mouse_filter = Control.MOUSE_FILTER_STOP
	picker.mouse_force_pass_scroll_events = false
	picker.mouse_default_cursor_shape = Control.CURSOR_CROSS
	host.viewport_container_node.add_child(picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.gui_input.connect(_pick_input)
	picker.focus_exited.connect(_lost_picker.bind(picker))
	picker.tree_exiting.connect(_lost_picker.bind(picker))
	picker.grab_focus()


func _release_pick() -> void:
	var surface := picker
	picker = null
	pick_ticket.clear()
	pick_pressed = -1
	if is_instance_valid(surface) and not surface.is_queued_for_deletion():
		surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
		surface.hide()
		surface.queue_free()


func _lost_picker(surface: Label) -> void:
	if picker == surface: _abandon_pick()


func _abandon_pick() -> void:
	if picker == null: return
	_release_pick()
	queue_free()


func _pick_index(point: Vector2) -> int:
	var panel: Control = host.viewport_container_node
	point = panel.get_global_transform_with_canvas().affine_inverse() * (picker.get_global_transform_with_canvas() * point)
	if not Rect2(Vector2.ZERO, panel.size).has_point(point): return -1
	var pixel: Vector2 = host._navigation_controller._viewport_container_to_subviewport_position(point)
	var hit: Dictionary = host._get_ray_intersection(host.SELECTION_RAY_MASK, pixel)
	var part: Node = host._get_block_from_ray_result(hit)
	if not is_instance_valid(part) or part.is_queued_for_deletion(): return -1
	for i in roots.size():
		if roots[i] == part or roots[i].is_ancestor_of(part): return i
	return -1


func _pick_input(event: InputEvent) -> void:
	if not is_instance_valid(picker): return
	var escape: bool = event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo
	if not escape and not event is InputEventMouseButton: return
	picker.accept_event()
	if not _pick_context() or picker.get_parent() != host.viewport_container_node or host.editor_selection._nodes != pick_ticket:
		_abandon_pick()
		return
	var choice := -1
	if not escape:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.ctrl_pressed or mouse.alt_pressed or mouse.shift_pressed or mouse.meta_pressed:
				pick_pressed = -1
				return
			var hit := _pick_index(mouse.position)
			if mouse.pressed:
				pick_pressed = hit
				return
			choice = pick_pressed
			pick_pressed = -1
			if choice < 0 or hit != choice: return
		elif mouse.button_index != MOUSE_BUTTON_RIGHT or mouse.pressed:
			return
	var panel := Rect2i(position, size)
	_release_pick()
	if not _capture_geometry():
		queue_free()
		return
	if choice >= 0: active.select(choice)
	preview.show()
	_refresh()
	popup(panel)
	active.grab_focus()

func _bounds(points: PackedVector3Array, inverse: Basis) -> AABB:
	var bounds := AABB(inverse * points[0], Vector3.ZERO)
	for point in points: bounds = bounds.expand(inverse * point)
	return bounds

func _box(frame: Basis, bounds: AABB, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = bounds.size.max(Vector3.ONE * 0.006)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.no_depth_test = true
	var box := MeshInstance3D.new()
	box.mesh = mesh
	box.material_override = material
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.add_child(box)
	box.global_transform = Transform3D(frame, frame * bounds.get_center())

func _refresh() -> void:
	if not is_instance_valid(preview): return
	for item in preview.get_children(): item.free()
	var use_active := target.selected == 1
	active.get_parent().visible = use_active
	offsets.clear()
	get_ok_button().disabled = true
	if not is_instance_valid(roots[0]): return
	var mask := Vector3.ZERO
	for index in axes.size():
		if axes[index].button_pressed: mask[index] = 1.0
	if mask.is_zero_approx():
		summary.text = "Select at least one axis."
		return
	var frame: Basis = roots[0].global_basis.orthonormalized() if space.selected == 1 else Basis.IDENTITY
	var bounds: Array[AABB] = []
	for points in geometry: bounds.append(_bounds(points, frame.transposed()))
	var combined := bounds[0]
	for extent in bounds: combined = combined.merge(extent)
	var reference := bounds[active.selected] if use_active else combined
	var factor := float(alignment_mode.selected) * 0.5
	var destination := reference.position + reference.size * factor
	var count := 0
	var blocked := false
	var final := combined
	for index in bounds.size():
		var extent := bounds[index]
		var offset := (destination - (extent.position + extent.size * factor)) * mask
		offsets.append(frame * offset)
		if offset.is_zero_approx():
			if display.button_pressed and use_active and index == active.selected:
				_box(frame, extent, Color(1.0, 0.54, 0.06, 0.27))
			continue
		count += 1
		blocked = blocked or locked[index]
		extent.position += offset
		final = final.merge(extent)
		if display.button_pressed and index < 100:
			_box(frame, extent, Color(0.18, 0.65, 1.0, 0.2) if not locked[index] else Color(1, 0.12, 0.07, 0.35))
	if display.button_pressed:
		for index in axes.size():
			if mask[index] == 0.0: continue
			var plane := final.grow(0.2)
			plane.position[index] = destination[index] - 0.006
			plane.size[index] = 0.012
			_box(frame, plane, Color(1.0, 0.55, 0.07, 0.22))
	if blocked: summary.text = "Unlock objects that need to move, or use a locked object as the reference."
	elif count == 0: summary.text = "Already aligned."
	else: summary.text = "%d of %d object(s) will move. Each Model stays together." % [count, roots.size()]
	get_ok_button().disabled = count == 0 or blocked
	if visible: reset_size()

func _accept() -> void:
	if not visible or is_instance_valid(picker) or is_queued_for_deletion(): return
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	if not _capture_geometry():
		queue_free()
		return
	_refresh()
	if get_ok_button().disabled: return
	var changes: Array[Dictionary] = []
	for index in roots.size():
		if offsets[index].is_zero_approx(): continue
		var node := roots[index] as Node3D
		var before := node.transform
		node.global_position += offsets[index]
		changes.append({
			"target": weakref(node), "ref": host.data_model._ensure_node_ref(node), "key": "Transform",
			"before_transform": before, "after_transform": node.transform,
		})
	if not changes.is_empty():
		host._update_transform_gizmo()
		host._update_inspector()
		host._commit_editor_history("Align " + MODES[alignment_mode.selected])
		host.undo_history[-1]["property_edit"] = changes
		if host.toolbar_status_label: host.toolbar_status_label.text = "Aligned %d object(s)" % changes.size()
	queue_free()
