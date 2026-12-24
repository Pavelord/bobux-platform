extends "res://scripts/place_editor/studio/controller.gd"

const HoverOutline := preload("res://addons/roblox_studio/studio_hover_outline.gd")
var _hover: HoverOutline

func _is_text_input_focused() -> bool:
	if is_instance_valid(host.studio_layout_state) and host.studio_layout_state.docks.has_text_focus(): return true
	var focused: Node = host.get_viewport().gui_get_focus_owner()
	if host.studio_playtest_active:
		var game_viewport: SubViewport = host._get_studio_subviewport()
		if is_instance_valid(game_viewport):
			var game_focus := game_viewport.gui_get_focus_owner()
			if game_focus is LineEdit or game_focus is TextEdit or game_focus is SpinBox: return true
	while focused:
		if focused is LineEdit or focused is TextEdit or focused is SpinBox:
			return true
		focused = focused.get_parent()
	return false

func _get_editor_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	var parent: Node = host.placement_parent if host.placement_parent else host
	# Imported places also contain thousands of script/template/service nodes.
	# Walking that entire hierarchy used to block the first Play frame merely to
	# find the comparatively small set of editable geometry. Group lookup keeps
	# this operation proportional to actual Studio parts.
	if host.is_inside_tree():
		for candidate in host.get_tree().get_nodes_in_group("studio_parts"):
			if is_instance_valid(candidate) and candidate is Node3D \
			and not candidate.is_queued_for_deletion() \
			and (candidate == parent or parent.is_ancestor_of(candidate)):
				parts.append(candidate as Node3D)
		return parts
	_collect_editor_parts_recursive(parent, parts)
	return parts

func _collect_editor_parts_recursive(root: Node, out_parts: Array[Node3D]) -> void:
	for child in root.get_children():
		if child is Node3D and child.is_in_group("studio_parts") and not child.is_queued_for_deletion():
			out_parts.append(child as Node3D)
		_collect_editor_parts_recursive(child, out_parts)

func _set_selection(blocks: Array) -> void:
	_set_editor_selection(blocks)

func _set_editor_selection(nodes: Array) -> void:
	if is_instance_valid(_hover):
		_hover.clear_preview()
	var before := host.editor_selection.get_nodes()
	host.editor_selection.replace(nodes)
	if host.roblox_explorer != null and before != host.editor_selection.get_nodes():
		host.roblox_explorer.request_reveal(host.editor_selection.get_nodes())
	host.selected_blocks.clear()
	host.explorer_selected_node = null
	for node in host.editor_selection.get_nodes():
		if node is Node3D and node.is_in_group("studio_parts"):
			host.selected_blocks.append(node)
		elif host.explorer_selected_node == null:
			host.explorer_selected_node = node
	host.selected_block = host.selected_blocks[0] if not host.selected_blocks.is_empty() else null
	var all_nodes: Array = host.editor_selection.get_nodes()
	host._show_properties_for_node(all_nodes[0] if not all_nodes.is_empty() else null)
	host._sync_explorer_selection()
	_sync_selection_highlight_instances()
	host._update_transform_gizmo()
	_update_selection_status()
	State.StudioJoint.picked(host)

func _clear_selection() -> void:
	_set_editor_selection([])

func _select_all_blocks() -> void:
	var all_parts := _get_editor_parts()
	if all_parts.is_empty():
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "No blocks to select"
		return
	_set_selection(all_parts)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Selected all %d block(s)" % all_parts.size()

func _delete_selected_blocks() -> void:
	preload("res://addons/roblox_studio/studio_tree_commands.gd").delete(host,host.editor_selection.get_nodes())

func _copy_selected_blocks() -> void:
	State.StudioClipboard.copy(host)

func _duplicate_selected_blocks() -> void:
	State.StudioClipboard.duplicate_selection(host, host.editor_selection.get_nodes())

func _paste_clipboard_blocks() -> void:
	State.StudioClipboard.paste(host, host.block_clipboard)

func _update_selection_status() -> void:
	host._refresh_part_flags()
	var logical_selection:Array=host.editor_selection.get_nodes()
	var selected_count := logical_selection.size()
	if host.toolbar_status_label:
		if selected_count <= 0:
			host.toolbar_status_label.text = "No selection | %s" % host.current_transform_mode.capitalize()
		elif selected_count == 1:
			var node:Node=logical_selection[0]
			var block_name: String = str(node.get_meta("Name",node.get_meta("block_name",node.name)))
			host.toolbar_status_label.text = "%s | %s" % [block_name, host.current_transform_mode.capitalize()]
		else:
			host.toolbar_status_label.text = "%d selected | %s" % [selected_count, host.current_transform_mode.capitalize()]
	if host.inspector_summary_label:
		if selected_count <= 0:
			host.inspector_summary_label.text = "Select a block to edit its properties."
		elif selected_count == 1 and host.selected_block:
			var shape_type: String = host.selected_block.get_meta("shape_type", "Box")
			host.inspector_summary_label.text = "Editing %s (%s)" % [host.selected_block.get_meta("block_name", host.selected_block.name), shape_type]
		else:
			host.inspector_summary_label.text = "%d blocks selected. Inspector edits the primary block." % selected_count

func _begin_box_selection(start_pos: Vector2, pending_block: Node3D = null, additive: bool = false) -> void:
	host.is_box_selecting = true
	host.box_select_start = start_pos
	host.box_select_current = start_pos
	host.box_select_pending_block = pending_block
	host.box_select_additive = additive
	_update_selection_box_visual()

func _complete_box_selection() -> void:
	if not host.is_box_selecting:
		return
	var rect := Rect2(host.box_select_start, host.box_select_current - host.box_select_start).abs()
	host.is_box_selecting = false
	_clear_selection_box_visual()
	if rect.size.length() < State.BOX_SELECT_MIN_DRAG:
		if host.box_select_pending_block and is_instance_valid(host.box_select_pending_block):
			_apply_click_selection(host.box_select_pending_block, host.box_select_additive)
		else:
			if not host.box_select_additive:
				_clear_selection()
		host.box_select_pending_block = null
		host.box_select_additive = false
		return

	var found: Array[Node3D] = []
	for block in _get_editor_parts():
		var screen_rect = _get_block_screen_rect(block)
		if screen_rect != null and rect.intersects(screen_rect as Rect2, true):
			var target:=preload("res://addons/roblox_studio/studio_viewport_selection.gd").target(host,block)
			if target!=null and not found.has(target):found.append(target)
	host.box_select_pending_block = null
	if host.box_select_additive:
		var merged: Array = host.editor_selection.get_nodes()
		for block in found:
			if not merged.has(block):
				merged.append(block)
		_set_selection(merged)
	else:
		_set_selection(found)
	host.box_select_additive = false

func _apply_click_selection(block: Node3D, additive: bool) -> void:
	block=preload("res://addons/roblox_studio/studio_viewport_selection.gd").target(host,block)
	if block == null or not is_instance_valid(block):
		if not additive:
			_clear_selection()
		return
	if not additive:
		_set_selection([block])
		return
	var merged: Array = host.editor_selection.get_nodes()
	if merged.has(block):
		merged.erase(block)
	else:
		merged.append(block)
	_set_selection(merged)

func _update_selection_box_visual() -> void:
	if host.selection_box_rect == null:
		return
	var rect := Rect2(host.box_select_start, host.box_select_current - host.box_select_start).abs()
	host.selection_box_rect.visible = host.is_box_selecting
	var visual_start := _subviewport_to_root_canvas_position(rect.position)
	var visual_end := _subviewport_to_root_canvas_position(rect.end)
	var visual_rect := Rect2(visual_start, visual_end - visual_start).abs()
	host.selection_box_rect.position = visual_rect.position
	host.selection_box_rect.size = visual_rect.size

func _subviewport_to_root_canvas_position(point: Vector2) -> Vector2:
	if host.viewport_container_node == null or not is_instance_valid(host.viewport_container_node):
		return point
	var viewport_size := Vector2(host.viewport_container_node.size)
	if host.camera != null and host.camera.get_viewport() != null:
		viewport_size = Vector2(host.camera.get_viewport().size)
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return point
	var local_point := Vector2(
		point.x / viewport_size.x * host.viewport_container_node.size.x,
		point.y / viewport_size.y * host.viewport_container_node.size.y
	)
	return host.viewport_container_node.get_global_transform_with_canvas() * local_point

func _clear_selection_box_visual() -> void:
	if host.selection_box_rect:
		host.selection_box_rect.visible = false

func _get_block_screen_rect(block: Node3D) -> Variant:
	if host.camera == null:
		return null

	var points: Array[Vector3] = _get_node_world_corners(block)
	if points.is_empty():
		return null

	var visible_points: Array[Vector2] = []
	for point in points:
		if host.camera.is_position_behind(point):
			continue
		visible_points.append(host.camera.unproject_position(point))

	if visible_points.is_empty():
		return null

	var min_point := visible_points[0]
	var max_point := visible_points[0]
	for i in range(1, visible_points.size()):
		min_point = min_point.min(visible_points[i])
		max_point = max_point.max(visible_points[i])
	return Rect2(min_point, max_point - min_point)

func _get_node_world_center(node: Node3D) -> Vector3:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh:
			var local_center := mesh_node.mesh.get_aabb().get_center()
			return mesh_node.to_global(local_center)
	return node.global_position

func _get_node_world_corners(node: Node3D) -> Array[Vector3]:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh:
			return _get_aabb_world_corners(mesh_node, mesh_node.mesh.get_aabb())
	return [node.global_position]

func _get_aabb_world_corners(node: Node3D, aabb: AABB) -> Array[Vector3]:
	var min_point := aabb.position
	var max_point := aabb.position + aabb.size
	var local_points: Array[Vector3] = [
		Vector3(min_point.x, min_point.y, min_point.z),
		Vector3(max_point.x, min_point.y, min_point.z),
		Vector3(min_point.x, max_point.y, min_point.z),
		Vector3(max_point.x, max_point.y, min_point.z),
		Vector3(min_point.x, min_point.y, max_point.z),
		Vector3(max_point.x, min_point.y, max_point.z),
		Vector3(min_point.x, max_point.y, max_point.z),
		Vector3(max_point.x, max_point.y, max_point.z),
	]
	var world_points: Array[Vector3] = []
	for local_point in local_points:
		world_points.append(node.to_global(local_point))
	return world_points

# ===== RAY CASTING =====

func _get_ray_intersection(collision_mask: int = State.SELECTION_RAY_MASK, at_position:Variant=null, exclude: Array[RID] = []) -> Dictionary:
	if not host.camera:
		return {}
	var world := host.camera.get_world_3d()
	if world == null:
		return {}
	var space_state := world.direct_space_state
	if space_state == null:
		return {}
	var mouse_pos:Vector2=at_position if at_position is Vector2 else host._get_studio_mouse_position()
	if collision_mask == State.GIZMO_RAY_MASK:
		return host._gizmo_geometry_controller.pick(mouse_pos)
	var origin: Vector3 = host.camera.project_ray_origin(mouse_pos)
	var direction: Vector3 = host.camera.project_ray_normal(mouse_pos)
	var reach := float(host.ray_length)
	if collision_mask == State.SELECTION_RAY_MASK and not host.studio_playtest_active:
		# F can place a visible selection farther than the old fixed reach.
		# Stop at the actual far plane, including off-axis and orthogonal rays.
		var forward: Vector3 = -host.camera.global_basis.z.normalized()
		var camera_position: Vector3 = host.camera.global_position
		var offset := (origin - camera_position).dot(forward)
		reach = maxf(0.0, (float(host.camera.far) - offset) / maxf(0.0001, direction.dot(forward)))
	var end := origin + direction * reach
	var query = PhysicsRayQueryParameters3D.create(origin, end, collision_mask, exclude)
	if collision_mask == State.SELECTION_RAY_MASK and host.studio_playtest_active and host.studio_test_mode == "Run":
		# Run disables editor pick shapes. Query only the live world layers,
		# including query-only parts and bodies in named collision groups.
		var groups := preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
		query.collision_mask = groups.WORLD_BODY_LAYERS | groups.GROUP_LAYERS | 16
	return space_state.intersect_ray(query)

func _get_block_from_ray_result(result: Dictionary) -> Node3D:
	if result.is_empty() or not (result.collider is Node):
		return null
	var node: Node = result.collider.get_parent()
	if host.studio_playtest_active and host.studio_test_mode == "Run":
		# A dynamic part's RigidBody may be its sibling, not its child.
		var visual_id := int(result.collider.get_meta("bobux_visual_instance_id", 0))
		var visual := instance_from_id(visual_id) as Node3D if visual_id > 0 else null
		if is_instance_valid(visual) and visual.is_in_group("studio_parts") and host.placement_parent.is_ancestor_of(visual):
			return visual
	while node and node != host:
		if node is Node3D and node.is_in_group("studio_parts"):
			return node
		node = node.get_parent()
	return null

func _get_gizmo_handle_from_ray_result(result: Dictionary) -> Node3D:
	if result.is_empty() or not (result.collider is Node):
		return null
	var node: Node = result.collider
	while node and node != host:
		if node is Node3D and node.has_meta("gizmo_mode") and node.has_meta("gizmo_axis"):
			return node
		node = node.get_parent()
	return null

func _try_select_block() -> bool:
	var block := _get_block_from_ray_result(_get_ray_intersection(State.SELECTION_RAY_MASK))
	if block and not State.StudioEdit.Selection.locked(block):
		_select_block(block)
		return true
	return false

func _select_block(block: Node3D) -> void:
	if block == null or State.StudioEdit.Selection.locked(block):
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Part is locked. Select it in Explorer to unlock it."
		return
	_set_selection([block])

func _build_selection_overlay() -> void:
	host.selection_overlay_layer = CanvasLayer.new()
	host.selection_overlay_layer.name = "SelectionOverlay"
	host.selection_overlay_layer.layer = 8
	host.add_child(host.selection_overlay_layer)

	host.selection_box_rect = Panel.new()
	host.selection_box_rect.visible = false
	host.selection_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rect_style := StyleBoxFlat.new()
	rect_style.bg_color = Color(0.18, 0.52, 0.95, 0.14)
	rect_style.border_color = Color(0.22, 0.62, 1.0, 0.9)
	rect_style.border_width_bottom = 2
	rect_style.border_width_left = 2
	rect_style.border_width_right = 2
	rect_style.border_width_top = 2
	host.selection_box_rect.add_theme_stylebox_override("panel", rect_style)
	host.selection_overlay_layer.add_child(host.selection_box_rect)

func _create_selection_highlight() -> void:
	host.selection_highlight_root = Node3D.new()
	host.selection_highlight_root.name = "SelectionHighlightRoot"
	host.placement_parent.get_parent().add_child(host.selection_highlight_root)

	# An unlit line box stays readable in dark places without tinting or
	# replacing the selected material. One normalized mesh serves all objects.
	host.selection_highlight_material = StandardMaterial3D.new()
	host.selection_highlight_material.albedo_color = Color("#00A2FF")
	host.selection_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	host.selection_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	host.selection_highlight_material.no_depth_test = true
	host.selection_highlight_material.render_priority = 1
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var cube := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	for index in 8:
		for bit in [1, 2, 4]:
			if index & bit:
				continue
			lines.surface_add_vertex(cube.get_endpoint(index))
			lines.surface_add_vertex(cube.get_endpoint(index | bit))
	lines.surface_end()
	host.selection_highlight_root.set_meta("outline_mesh", lines)
	if is_instance_valid(host.viewport_container_node) and not host._is_mobile_studio_runtime():
		_hover = HoverOutline.new()
		_hover.configure(host, lines)

func _sync_selection_highlight_instances() -> void:
	if host.selection_highlight_root == null:
		return
	var holder: Node3D = host.selection_highlight_root
	var count := preload("res://addons/roblox_studio/studio_storage_preview.gd").world_geometry(host).size()
	while holder.get_child_count() > count:
		var old := holder.get_child(-1)
		holder.remove_child(old)
		old.queue_free()
	while holder.get_child_count() < count:
		var highlight := MeshInstance3D.new()
		highlight.mesh = holder.get_meta("outline_mesh")
		highlight.material_override = host.selection_highlight_material
		highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(highlight)

func _update_selection_highlight() -> void:
	if is_instance_valid(_hover) and _hover.visible:
		_hover.validate_context()
	var valid_blocks: Array[Node3D] = host._get_valid_selected_blocks()
	if valid_blocks.size() != host.selected_blocks.size():
		host.selected_blocks = valid_blocks
		host.selected_block = host.selected_blocks[0] if not host.selected_blocks.is_empty() else null
		if host.selected_block == null:
			host._clear_inspector()
		host._sync_explorer_selection()
		_update_selection_status()

	if host.selection_highlight_root == null:
		return
	valid_blocks = preload("res://addons/roblox_studio/studio_storage_preview.gd").world_geometry(host)

	if valid_blocks.size() != host.selection_highlight_root.get_child_count():
		_sync_selection_highlight_instances()

	host.selection_highlight_root.visible = not valid_blocks.is_empty()
	for i in range(valid_blocks.size()):
		var highlight: MeshInstance3D = host.selection_highlight_root.get_child(i) as MeshInstance3D
		var block: Node3D = valid_blocks[i]
		var bounds:AABB=block.mesh.get_aabb() if block is MeshInstance3D and block.mesh!=null else AABB(Vector3(-.5,-.5,-.5),Vector3.ONE)
		var size := bounds.size.max(Vector3.ONE * 0.0001)
		highlight.global_transform = Transform3D(block.global_basis.scaled_local(size), block.to_global(bounds.get_center()))
