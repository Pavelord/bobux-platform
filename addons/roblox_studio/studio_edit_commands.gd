extends RefCounted
## One route for Edit, the keyboard and Explorer. Keep native text shortcuts
## inside CodeEdit, property fields, search and the command line.
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Properties = preload("res://addons/roblox_studio/studio_property_commands.gd")
const Selection = preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const CONTROL := {
	KEY_Z: 201, KEY_Y: 202, KEY_X: 203, KEY_C: 204, KEY_V: 205, KEY_A: 207,
	KEY_D: 208, KEY_G: 209, KEY_U: 210, KEY_R: 217, KEY_T: 218,
}
const CONTROL_SHIFT := {KEY_Z: 202, KEY_G: 210, KEY_V: 215}
const TOOLS := {KEY_2: "move", KEY_3: "scale", KEY_4: "rotate", KEY_5: "transform", KEY_6: "geometric"}
const HINTS := {
	201: "Ctrl+Z", 202: "Ctrl+Y / Ctrl+Shift+Z", 203: "Ctrl+X", 204: "Ctrl+C", 205: "Ctrl+V",
	206: "Delete", 207: "Ctrl+A", 208: "Ctrl+D", 209: "Ctrl+G", 210: "Ctrl+U / Ctrl+Shift+G",
	211: "Alt+L", 213: "Alt+A",
	105: "Alt+P", 120: "Alt+Shift+P",
	401: "F5", 402: "Shift+F5", 407: "F8",
	215: "Ctrl+Shift+V", 217: "Ctrl+R", 218: "Ctrl+T", 219: "Ctrl+Alt+G", 304: "F",
	305: "Ctrl+=", 306: "Ctrl+- / O",
}

static func _key(event: InputEventKey) -> int:
	# Keep shortcuts usable with the Russian keyboard layout.
	if event.keycode == KEY_NONE or (event.keycode > 127 and event.keycode < KEY_SPECIAL):
		return event.physical_keycode
	return event.keycode

static func explorer_shortcut(host: Node, event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo or host.explorer_tree == null:
		return false
	if host.get_viewport().gui_get_focus_owner() != host.explorer_tree or host._is_text_input_focused():
		return false
	if host._is_studio_editing_locked(false) or host.is_restoring_history:
		return false
	var key := _key(event)
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	if key == KEY_RIGHT and not ctrl and not event.shift_pressed and not event.alt_pressed:
		return _select_first_child(host)
	if key in [KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN] and not ctrl and not event.shift_pressed and not event.alt_pressed:
		return _jump_in_explorer(host, key)
	if event.alt_pressed:
		if event.shift_pressed or not (key == KEY_G or (not ctrl and key in [KEY_A, KEY_L, KEY_R, KEY_X])): return false
	elif not ((not ctrl and (key in [KEY_DELETE, KEY_F2, KEY_1] or TOOLS.has(key))) or (ctrl and key in CONTROL)):
		return false
	# SELECT_MULTI defers its selection signal. Flush a pending click before
	# dispatching, without replacing an existing batch with the cursor row.
	if host.explorer_selection_pending:
		host._apply_explorer_selection()
	var item: TreeItem = host.explorer_tree.get_selected()
	if item != null and item.get_metadata(0) is int:
		var node := instance_from_id(int(item.get_metadata(0))) as Node
		if is_instance_valid(node) and not host.editor_selection.get_nodes().has(node) and item.is_selected(0):
			host._apply_explorer_selection()
	return shortcut(host, event)

# Keep the highlighted row, editor selection and Properties in sync for jumps.
static func _jump_in_explorer(host: Node, key: int) -> bool:
	var tree: Tree = host.explorer_tree
	if not host.roblox_data_model_ready or host.roblox_explorer == null or tree.select_mode != Tree.SELECT_MULTI:
		return false
	if not host.explorer_filter_text.is_empty() or host.roblox_explorer._displaying_search_results:
		return false
	if host.syncing_explorer_selection or host.explorer_selection_pending or host.is_gizmo_dragging or host.is_box_selecting:
		return false
	var cursor := tree.get_selected()
	if cursor == null or tree.get_next_selected(null) != cursor or tree.get_next_selected(cursor) != null:
		return false
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() != 1 or not cursor.is_selectable(0) or cursor.get_metadata(0) != selected[0].get_instance_id():
		return false
	if key in [KEY_HOME, KEY_END]:
		# The root is hidden. Wrap backwards from the first displayed row to
		# reach the last, without unfolding branches or enumerating the model.
		var first := tree.get_root().get_next_visible()
		if first == null: return true
		return _apply_explorer_jump(host, tree, first.get_prev_visible(true) if key == KEY_END else first)
	# SELECT_MULTI moves the cursor ten rows without selecting them on Page.
	# Read the actual viewport edge instead; even a clipped row counts as visible.
	var down := key == KEY_PAGEDOWN
	var panel := tree.get_theme_stylebox("panel")
	var top := panel.get_margin(SIDE_TOP)
	var bottom := tree.size.y - panel.get_margin(SIDE_BOTTOM)
	for control in tree.get_children(true):
		if control is HScrollBar and control.visible: bottom = minf(bottom, control.position.y)
	if bottom <= top: return false
	var y := (bottom - 0.5) if down else (top + 0.5)
	var edge := tree.get_item_at_position(Vector2(tree.size.x * 0.5, y))
	# Keep cursor and selection together when the list ends or has empty space.
	if edge == null: return true
	return _apply_explorer_jump(host, tree, edge.get_next_visible() if down else edge.get_prev_visible())

static func _apply_explorer_jump(host: Node, tree: Tree, row: TreeItem) -> bool:
	if row == null or row == tree.get_root() or not row.is_visible_in_tree() or not row.is_selectable(0): return true
	var id: Variant = row.get_metadata(0)
	if not id is int or not is_instance_id_valid(id): return true
	var target := instance_from_id(id) as Node
	if target == null or target.is_queued_for_deletion() or not host.is_ancestor_of(target): return true
	host._set_editor_selection([target])
	if is_instance_valid(row): tree.scroll_to_item(row)
	return true

# Godot SELECT_MULTI advances only the cursor on Right in an open branch.
# Leave folding and lazy expansion to the Tree itself.
static func _select_first_child(host: Node) -> bool:
	var tree: Tree = host.explorer_tree
	if not host.roblox_data_model_ready or host.roblox_explorer == null or tree.select_mode != Tree.SELECT_MULTI:
		return false
	if not host.explorer_filter_text.is_empty() or host.roblox_explorer._displaying_search_results:
		return false
	if host.syncing_explorer_selection or host.explorer_selection_pending or host.is_gizmo_dragging or host.is_box_selecting:
		return false
	var cursor := tree.get_selected()
	if cursor == null or cursor.collapsed or not cursor.is_selected(0) or not cursor.is_selectable(0):
		return false
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() != 1 or cursor.get_metadata(0) != selected[0].get_instance_id():
		return false
	if tree.get_next_selected(null) != cursor or tree.get_next_selected(cursor) != null:
		return false
	var child := cursor.get_next_visible()
	if child == null or child.get_parent() != cursor or not child.is_visible_in_tree() or not child.is_selectable(0):
		return false
	var id: Variant = child.get_metadata(0)
	if not id is int: return false
	var target := instance_from_id(id) as Node
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not host.is_ancestor_of(target):
		return false
	if preload("res://addons/roblox_runtime/roblox_instance_tree.gd").parent(target) != selected[0]:
		return false
	# Reuse selection sync for the highlighted row, cursor and Properties.
	host._set_editor_selection([target])
	if is_instance_valid(child): tree.scroll_to_item(child)
	return true

static func shortcut(host: Node, event: InputEventKey) -> bool:
	if not event.pressed or event.echo or host._is_text_input_focused() or host._is_studio_editing_locked(false) or host.is_restoring_history:
		return false
	var key := _key(event)
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if host.is_gizmo_dragging or host.is_box_selecting:
		if key == KEY_ESCAPE or (ctrl and key == KEY_Z):
			preload("res://addons/roblox_studio/studio_viewport_drag.gd").cancel(host)
			return true
		return false
	if event.alt_pressed:
		if not ctrl and not event.shift_pressed and key == KEY_X:
			var viewport := host.get_viewport()
			var focus := viewport.gui_get_focus_owner()
			var surface: Control = host.viewport_container_node
			if not is_instance_valid(focus) or not focus.is_visible_in_tree() or (focus != host.explorer_tree and focus != surface):
				return false
			if (host._is_mobile_studio_runtime() or not is_instance_valid(host.explorer_dock_panel)
					or host.is_dragging or host.is_orbit_dragging or host.is_dragging_block
					or viewport.gui_is_dragging() or int(Input.get_mouse_button_mask()) != 0):
				return false
			host._on_studio_menu_action(501, "Window")
			# Hiding a focused Tree would otherwise leave the next Alt+X with no owner.
			if (focus == host.explorer_tree and not focus.is_visible_in_tree() and viewport.gui_get_focus_owner() == null
					and is_instance_valid(surface) and surface.is_visible_in_tree()):
				surface.grab_focus()
			return true
		if not ctrl and not event.shift_pressed and key == KEY_G:
			host._on_studio_menu_action(302, "View")
			return true
		if not ctrl and not event.shift_pressed and key in [KEY_A, KEY_L, KEY_R]:
			if key == KEY_R: return _focus_snap(host, true)
			if not host._ribbon_controller.part_key.is_empty(): host._set_shape("Select")
			flag(host, "Locked" if key == KEY_L else "Anchored")
			return true
		if ctrl and key == KEY_G and not event.shift_pressed:
			host._on_studio_menu_action(219, "Edit")
			return true
		if key != KEY_P or ctrl: return false
		host._on_studio_menu_action(120 if event.shift_pressed else 105, "File")
		return true
	# Only the focused 3D view owns these keys. Plain O is not Ctrl+O.
	if not event.shift_pressed and ((ctrl and key in [KEY_EQUAL, KEY_MINUS]) or (not ctrl and key in [KEY_O, KEY_COMMA, KEY_PERIOD])):
		var panel: SubViewportContainer = host.viewport_container_node
		if not is_instance_valid(panel) or not panel.has_focus() or not panel.is_visible_in_tree():
			return false
		if host._is_mobile_studio_runtime() or host.is_dragging or host.is_orbit_dragging:
			return false
		if key in [KEY_COMMA, KEY_PERIOD]:
			return host._navigation_controller.yaw_key(key == KEY_COMMA)
		host._on_studio_menu_action(305 if key == KEY_EQUAL else 306, "View")
		return true
	if ctrl:
		var actions := CONTROL_SHIFT if event.shift_pressed else CONTROL
		if actions.has(key):
			host._on_studio_menu_action(actions[key], "Edit")
		elif event.shift_pressed and key in [KEY_P, KEY_F, KEY_X]:
			var properties := key == KEY_P
			host._set_tool_window_visible("properties" if properties else "explorer", true)
			var field: LineEdit = host.properties_filter_edit if properties else host.explorer_search_edit
			field.grab_focus()
			field.select_all()
		elif event.shift_pressed:
			return false
		elif key == KEY_S:
			host._on_studio_menu_action(103, "File")
		elif key == KEY_I:
			host._on_studio_menu_action(508, "Window")
		elif key in [KEY_L, KEY_9]:
			if key == KEY_L and host._gizmo_geometry_controller.toggle_move_frame():
				return true
			host._focus_command_bar()
		elif key == KEY_1:
			host._set_shape("Select")
		elif TOOLS.has(key):
			host._set_transform_mode(TOOLS[key])
		else:
			return false
		return true
	if event.shift_pressed and (key == KEY_2 or event.physical_keycode == KEY_2):
		return _focus_snap(host, false)
	if not event.shift_pressed and (key == KEY_1 or TOOLS.has(key)):
		if key == KEY_1: host._set_shape("Select")
		else: host._set_transform_mode(TOOLS[key])
		return true
	match key:
		KEY_DELETE: host._on_studio_menu_action(206, "Edit")
		KEY_ESCAPE:
			if preload("res://addons/roblox_studio/studio_constraint_commands.gd").cancel_pick(host): return true
			if host.current_editor_tool in ["color", "insert", "terrain"] or not host._ribbon_controller.part_key.is_empty():
				host._set_shape("Select")
			else:
				host._clear_selection()
		KEY_F2:
			var nodes: Array = host.editor_selection.get_nodes()
			if nodes.size() != 1 or nodes[0].get_meta("is_roblox_service", false): return false
			host._rename_item_dialog(nodes[0])
		KEY_F: host._focus_camera_on_selection()
		KEY_KP_1: host._set_studio_axis_view(Vector3.FORWARD)
		KEY_KP_3: host._set_studio_axis_view(Vector3.RIGHT)
		KEY_KP_7: host._set_studio_axis_view(Vector3.DOWN)
		KEY_G: host._set_transform_mode("move")
		KEY_T: host._set_transform_mode("scale")
		KEY_R: host._set_transform_mode("rotate")
		KEY_Y: host._on_studio_menu_action(217, "Edit")
		_: return false
	return true

static func _focus_snap(host: Node, angle: bool) -> bool:
	var step: SpinBox = host.angle_snap_step_spin if angle else host.snap_step_spin
	if not is_instance_valid(step): return false
	if not step.is_visible_in_tree() and host.ribbon_tab_buttons.has("Home"):
		host.ribbon_tab_buttons["Home"].pressed.emit()
	if not step.is_visible_in_tree(): return false
	var field := step.get_line_edit()
	field.grab_focus()
	field.select_all()
	if is_instance_valid(host.studio_layout_state):
		host.studio_layout_state.chrome.ribbon.tools_scroll.call_deferred("ensure_control_visible", step)
	return true

static func handle_part_key(host: Node, event: InputEventMouseButton, point: Vector2) -> bool:
	var key: String = host._ribbon_controller.part_key
	if key.is_empty() or host.current_editor_tool != "select": return false
	if event.button_index != MOUSE_BUTTON_LEFT or event.alt_pressed or host.is_orbit_dragging or host.is_dragging:
		return false
	if not event.pressed or host._is_studio_editing_locked(false) or host.is_restoring_history: return true
	# Ray hit, NOT the promoted Model or current selection. Locked Parts are
	# deliberately still hittable, so a second click reverses the action.
	var part: Node3D = host._get_block_from_ray_result(host._get_ray_intersection(host.SELECTION_RAY_MASK, point))
	if part is MeshInstance3D and part.is_in_group("studio_parts") and host.placement_parent.is_ancestor_of(part):
		_edit_flag(host, [part], key, not bool(Properties.read(host, part, key)))
	return true

static func unlock_all(host: Node) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	var targets: Array[Node3D] = []
	for part in host._get_editor_parts():
		if part is MeshInstance3D and Selection.locked(part): targets.append(part)
	if targets.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = host.tr("No locked Parts in Workspace.")
		return
	_edit_flag(host, targets, "Locked", false)

static func parts(host: Node) -> Array[Node3D]:
	# Walk each selected branch once instead of scanning the entire Workspace
	# for each Model. Never accidentally edit every Part from a service row.
	var result: Array[Node3D] = []
	for node in TreeEdit.roots(host.editor_selection.get_nodes()):
		if node.get_meta("is_roblox_service", false): continue
		if node is Node3D and node.is_in_group("studio_parts"):
			result.append(node)
		elif node.get_meta("roblox_class", "") in ["Model", "Folder", "Tool"]:
			host._collect_editor_parts_recursive(node, result)
	return result

static func flag(host: Node, key: String, desired: Variant = null) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	# SELECT_MULTI defers its final selection until idle. A ribbon click can
	# arrive first: apply it to the clicked row, never the previous selection.
	if host.explorer_selection_pending: host._apply_explorer_selection()
	var targets := parts(host)
	if targets.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Select Parts or a Model"
		return
	if desired == null:
		# A mixed selection is normalized, not inverted Part-by-Part.
		desired = false
		for part in targets:
			if not Properties.read(host, part, key):
				desired = true
				break
	_edit_flag(host, targets, key, desired)

static func _edit_flag(host: Node, targets: Array[Node3D], key: String, desired: bool) -> void:
	if not Properties.edit(host, targets, key, desired): return
	# Imported Parts can rely on a default without having the native key.
	# Explicit Anchor/Lock must also make that value visible to runtime readers.
	for target in targets:
		if key == "Anchored" and not target.has_meta("anchored"):
			target.set_meta("anchored", desired)
		elif key == "Locked":
			target.set_meta("locked", desired)
			target.set_meta("Locked", desired)
	host._update_inspector()
	host._update_transform_gizmo()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "%s: %s (%d Part(s))" % [key, "On" if desired else "Off", targets.size()]

static func quarter_turn(host: Node, axis: Vector3) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	if host._selection_has_locked_parts():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Unlock the selection before rotating it"
		return
	var targets: Array[Node3D] = []
	for node in TreeEdit.roots(host.editor_selection.get_nodes()):
		if node is Node3D and (node.is_in_group("studio_parts") or node.get_meta("roblox_class", "") == "Model"):
			targets.append(node)
	if targets.is_empty(): return
	var pivot: Vector3 = host._get_selection_pivot()
	var rotation := Basis(axis, PI / 2.0)
	var changes: Array[Dictionary] = []
	for node in targets:
		var before := node.transform
		node.global_transform = Transform3D(rotation * node.global_basis, pivot + rotation * (node.global_position - pivot))
		host._update_block_collision(node)
		changes.append({
			"target": weakref(node), "ref": host.data_model._ensure_node_ref(node), "key": "Transform",
			"before_transform": before, "after_transform": node.transform,
		})
	host._update_inspector()
	host._update_transform_gizmo()
	host._commit_editor_history("Rotate selection 90 degrees")
	host.undo_history[-1]["property_edit"] = changes
