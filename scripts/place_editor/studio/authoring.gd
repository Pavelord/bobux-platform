extends "res://scripts/place_editor/studio/controller.gd"

const RigScale := preload("res://addons/roblox_studio/studio_rig_scale.gd")
const AccessorySelect := preload("res://addons/roblox_studio/studio_accessory_select.gd")

# The single-rig resolver deliberately returns null for a mixed selection.
# Don't fall through to scaling the first model and saving a flat block undo.
func _reject_multi_rig_resize() -> bool:
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() < 2: return false
	for node in selected:
		var cursor: Node = node
		while cursor != null and cursor != host.placement_parent:
			if RigScale.owns(cursor):
				State.RobloxCharacterFactoryClass._status(host, "Чтобы изменить размер, выберите только одного персонажа.")
				return true
			cursor = cursor.get_parent()
	return false

func _open_uniform_scale_dialog() -> void:
	if host._is_studio_editing_locked(): return
	if _reject_multi_rig_resize(): return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Размер модели целиком"
	dialog.ok_button_text = "Применить"
	var column := VBoxContainer.new()
	var label := Label.new()
	label.text = "Множитель по всем осям (2 = вдвое больше):"
	column.add_child(label)
	var factor := SpinBox.new()
	factor.min_value = 0.01
	factor.max_value = 100
	factor.step = 0.001
	factor.value = 1
	column.add_child(factor)
	dialog.add_child(column)
	dialog.confirmed.connect(func(): _scale_selection_uniformly(factor.value); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	host.add_child(dialog)
	dialog.popup_centered(Vector2i(440, 130))

func _scale_selection_uniformly(factor: float) -> void:
	if host._is_studio_editing_locked() or not is_finite(factor) or factor <= 0: return
	if _reject_multi_rig_resize(): return
	factor = clampf(factor, 0.01, 100.0)
	var character := _get_selected_character_root()
	if RigScale.owns(character):
		if RigScale.resize(host, character, RigScale.factor(host, character) * factor):
			host._on_properties_filter_changed(host.properties_filter_edit.text)
		return
	var target := _get_selected_editor_node()
	var model: Node3D = null
	var cursor := target
	while is_instance_valid(cursor) and cursor != host.placement_parent:
		if cursor is Node3D and str(cursor.get_meta("roblox_class", "")) in ["Model", "Tool"]: model = cursor
		cursor = cursor.get_parent()
	if model != null:
		model.scale *= factor
		model.set_meta("ModelScale", model.scale.x)
		var properties: Dictionary = model.get_meta("roblox_properties", {}).duplicate(true)
		properties["Scale"] = model.scale.x
		model.set_meta("roblox_properties", properties)
	else:
		if host.is_restoring_history or is_equal_approx(factor, 1.0): return
		if not _resize_free_parts(factor):
			State.RobloxCharacterFactoryClass._status(host, "Размер не изменён. Выберите только незаблокированные детали в Workspace с уникальными идентификаторами.")
		return
	host._refresh_explorer()
	host._update_transform_gizmo()
	host._commit_editor_history("Resize model ×%s" % factor)

# A flat snapshot would rebuild every unselected character on Undo. Reuse
# the gizmo's Transform history, with all targets verified before any write.
func _resize_free_parts(factor: float) -> bool:
	var blocks: Array[Node3D] = host._get_valid_selected_blocks()
	if blocks.is_empty() or blocks != host.editor_selection.get_nodes() or blocks.size() != host.selected_blocks.size(): return false
	if host.explorer_selection_pending or not is_instance_valid(host.data_model) or host.undo_history.is_empty(): return false
	var targets := {}
	for block in blocks:
		if not block is MeshInstance3D or block.mesh == null or State.StudioEdit.Selection.locked(block): return false
		if not block.is_inside_tree() or block.is_queued_for_deletion() or not host.is_ancestor_of(block): return false
		var parent := block.get_parent()
		while parent != null and parent != host.placement_parent:
			if parent.is_queued_for_deletion() or parent.get_meta("roblox_class", "") != "Folder": return false
			parent = parent.get_parent()
		if parent == null or parent.is_queued_for_deletion(): return false
		var ref := str(block.get_meta("roblox_ref", ""))
		if ref.is_empty() or ref != ref.strip_edges() or targets.has(ref): return false
		targets[ref] = block

	# Check the same logical tree as the history resolver in a single pass.
	var pending: Array[Node] = [host.data_model]
	var seen := {}
	var matched := 0
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion() or seen.has(node.get_instance_id()): continue
		seen[node.get_instance_id()] = true
		var ref := str(node.get_meta("roblox_ref", ""))
		if targets.has(ref):
			if targets[ref] != node: return false
			matched += 1
		pending.append_array(State.RobloxInstanceTree.children(node))
	if matched != blocks.size(): return false

	var pivot: Vector3 = host._get_selection_pivot()
	if not pivot.is_finite(): return false
	var changes: Array[Dictionary] = []
	for block in blocks:
		var before := block.transform
		if not block.global_transform.is_finite() or block.global_basis.determinant() == 0.0: return false
		# Map world pivot to parent space, including non-spatial Folder parents.
		var local_pivot: Vector3 = before * block.to_local(pivot)
		var after := Transform3D(before.basis.scaled_local(Vector3.ONE * factor), local_pivot + (before.origin - local_pivot) * factor)
		if not after.is_finite() or after.basis.determinant() == 0.0: return false
		if before != after:
			changes.append({"target": weakref(block), "ref": str(block.get_meta("roblox_ref")), "key": "Transform",
					"before_transform": before, "after_transform": after})
	if changes.is_empty(): return true
	if not State.StudioEdit.Properties.apply(host, changes, "after"): return false
	host._commit_editor_history("Resize model ×%s" % factor)
	host.undo_history[-1]["property_edit"] = changes
	return true

func _get_selected_editor_node() -> Node:
	var nodes: Array = host.editor_selection.get_nodes()
	return nodes[0] if not nodes.is_empty() else host.placement_parent

func _get_selected_character_root() -> Node3D:
	# Never guess the first character in the workspace: a tool invoked on an
	# unrelated object must not silently modify another rig.
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() != 1:
		return null
	var cursor: Node = selected[0]
	while cursor != null and cursor != host.placement_parent:
		if cursor is Node3D and str(cursor.get_meta("roblox_class", "")) == "Model":
			var humanoid := cursor.get_node_or_null("Humanoid")
			if (humanoid != null and str(humanoid.get_meta("roblox_class", "")) == "Humanoid") or cursor.is_in_group("studio_character_models"):
				return cursor as Node3D
		cursor = cursor.get_parent()
	return null

func _ensure_character_humanoid(character: Node3D) -> Node:
	var humanoid := character.get_node_or_null("Humanoid")
	if humanoid != null:
		return humanoid
	humanoid = Node.new()
	humanoid.name = "Humanoid"
	humanoid.set_meta("roblox_class", "Humanoid")
	humanoid.set_meta("roblox_properties", {
		"WalkSpeed": 16.0, "JumpPower": 50.0, "HipHeight": 2.0,
		"MaxHealth": 100.0, "Health": 100.0, "AutoRotate": true, "RigType": State.RobloxCharacterFactoryClass.Layout.kind(character),
	})
	character.add_child(humanoid, true)
	return humanoid

func _open_avatar_settings_dialog() -> void:
	preload("res://addons/roblox_studio/studio_avatar_settings.gd").new().open(host)

func _setup_selected_character() -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	var character := _get_selected_character_root()
	var existing := host.get_node_or_null("StudioAvatarSetup") as Window
	if character == null:
		var selected: Array = host.editor_selection.get_nodes()
		var model: Node3D = selected[0] as Node3D if selected.size() == 1 else null
		if not selected.is_empty() and (model == null or model.get_meta("roblox_class", "") != "Model"):
			State.RobloxCharacterFactoryClass._status(host, "Select one Model to inspect, a rig to adapt, or clear the selection")
			return
		if existing != null and not existing.is_queued_for_deletion():
			existing.grab_focus()
			return
		preload("res://addons/roblox_studio/studio_rig_body_check.gd").inspect(host, model)
		return
	if existing != null:
		existing.hide()
		existing.queue_free()
	if preload("res://addons/roblox_studio/studio_rig_body_check.gd").handle(host, character): return
	State.RobloxCharacterFactoryClass.adapt_selected(host)
	var humanoid := character.get_node_or_null("Humanoid")
	if humanoid == null or not character.get_meta("bobux_character_ready", false):
		return
	host._set_editor_selection([humanoid])
	host._show_properties_for_node(humanoid)

func _insert_accessory_container() -> void:
	if not AccessorySelect.available(host) or host._is_studio_editing_locked() or host.is_restoring_history: return
	var existing := host.get_node_or_null(AccessorySelect.PANEL) as AccessorySelect
	var selected_rig := _get_selected_character_root()
	if selected_rig != null and selected_rig == _get_selected_editor_node():
		if existing != null and not existing.is_queued_for_deletion(): existing.dismiss()
		State.RobloxCharacterFactoryClass.insert_accessory(host)
		return
	if existing != null:
		if not existing.is_queued_for_deletion(): existing.refresh()
		return
	AccessorySelect.new().open(host)

func _adapt_selected_character() -> void:
	State.RobloxCharacterFactoryClass.adapt_selected(host)

func _open_clip_editor() -> void:
	preload("res://addons/roblox_studio/studio_r6_clip_editor.gd").new().open(host)

func _ensure_starter_screen_gui() -> Node:
	if host.data_model == null:
		return null
	var starter_gui := host.data_model.ensure_service("StarterGui")
	for child in starter_gui.get_children():
		if str(child.get_meta("roblox_class", "")) == "ScreenGui":
			return child
	var screen_gui := State.RobloxDataModelClass.create_instance("ScreenGui", "ScreenGui")
	preload("res://addons/roblox_studio/studio_gui_design.gd").initialize(screen_gui, "ScreenGui")
	starter_gui.add_child(screen_gui, true)
	return screen_gui

func _insert_gui_instance(roblox_class: String) -> void:
	if host.data_model == null or host._is_studio_editing_locked():
		return
	var parent := _get_selected_editor_node()
	if roblox_class.begins_with("UI"):
		if not parent is Control:
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Select a GUI object in Explorer"
			return
	else:
		# Ribbon inserts in the current screen. Explorer + uses the exact row.
		while parent != null and not parent.get_meta("roblox_class", "") in ["ScreenGui", "SurfaceGui", "BillboardGui"]:
			parent = parent.get_parent()
	host._insert_roblox_instance(parent, roblox_class)

func _focus_selected_gui_properties() -> void:
	var node := _get_selected_editor_node()
	if node is Control or node is CanvasLayer:
		host._show_properties_for_node(node)
		host._set_tool_window_visible("properties", true)
	elif host.toolbar_status_label:
		host.toolbar_status_label.text = "Select a GUI instance in Explorer"

func _resolve_model_action_parent() -> Node3D:
	var selected := _get_selected_editor_node()
	if selected is Node3D:
		return selected as Node3D
	return host.placement_parent

func _insert_effect_for_selection() -> void:
	var parent := _resolve_model_action_parent()
	if parent == null:
		return
	var particles := GPUParticles3D.new()
	particles.name = "ParticleEmitter"
	particles.amount = 32
	particles.lifetime = 1.5
	particles.emitting = true
	particles.set_meta("roblox_class", "ParticleEmitter")
	var process := ParticleProcessMaterial.new()
	process.initial_velocity_min = 1.0
	process.initial_velocity_max = 3.0
	process.gravity = Vector3(0, -2.0, 0)
	particles.process_material = process
	var draw_mesh := SphereMesh.new()
	draw_mesh.radius = 0.08
	draw_mesh.height = 0.16
	particles.draw_pass_1 = draw_mesh
	parent.add_child(particles, true)
	host._refresh_explorer()
	host._commit_editor_history("Insert ParticleEmitter")

func _insert_attachment_for_selection() -> void:
	State.StudioJoint.insert_attachment(host)

func _insert_constraint_for_selection() -> void:
	State.StudioJoint.start(host)

func _weld_selected_blocks() -> void:
	State.StudioJoint.start(host, true)

func _align_selected_blocks() -> void:
	State.StudioJoint.cancel_pick(host)
	preload("res://addons/roblox_studio/studio_align_commands.gd").show_for(host)

func _toggle_selected_lock() -> void:
	State.StudioEdit.flag(host, "Locked")

func _open_plugin_manager_dialog() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Plugin Manager"
	dialog.ok_button_text = "Close"
	host.add_child(dialog)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(520, 320)
	dialog.add_child(root)
	var intro := Label.new()
	intro.text = "Installed project plugins"
	root.add_child(intro)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for folder_name in DirAccess.get_directories_at("res://addons"):
		if FileAccess.file_exists("res://addons/%s/plugin.cfg" % folder_name):
			list.add_item(str(folder_name))
	root.add_child(list)
	var open_folder := Button.new()
	open_folder.text = "Open Plugins Folder"
	open_folder.pressed.connect(_open_plugins_folder)
	root.add_child(open_folder)
	dialog.popup_centered(Vector2i(560, 390))

func _open_plugins_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path("res://addons"))

func _toggle_grid_from_ribbon() -> void:
	host.show_grid_enabled = not host.show_grid_enabled
	host._toggle_grid_visibility(host.show_grid_enabled)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Grid %s" % ("shown" if host.show_grid_enabled else "hidden")

func _toggle_colliders_from_ribbon() -> void:
	host.show_colliders_enabled = not host.show_colliders_enabled
	host._toggle_collision_preview(host.show_colliders_enabled)

func _place_shape_from_ribbon(shape_name: String) -> void:
	if host._is_studio_editing_locked():
		return
	preload("res://addons/roblox_studio/studio_part_placement.gd").create(host, shape_name, true)
	host._set_shape("Select")

func _get_editor_drop_position(distance: float = 10.0, use_viewport_center: bool = true) -> Vector3:
	# Return a surface anchor for models/tools. A previous primitive must never
	# influence the feet of a new model or the pivot of an unrelated asset.
	var geometry := preload("res://addons/roblox_studio/studio_part_geometry.gd")
	return geometry.drop_position(host, geometry.surface(host, use_viewport_center, distance))

func _get_position_snap_step() -> float:
	# The ribbon is in studs. Grid, manipulators and world rays are in Godot units.
	# Legacy drag consumers require a positive step even for free movement.
	return maxf(0.001, preload("res://addons/roblox_studio/studio_part_geometry.gd").snap_step(host))

func _open_terrain_panel_popup() -> void:
	if host.placement_parent == null or host.terrain_editor_slot == null or host._is_studio_editing_locked():
		return
	host._show_viewport_document()
	if not is_instance_valid(host.placement_parent):
		return
	if host.roblox_terrain_editor == null:
		host.roblox_terrain_editor = State.RobloxTerrainEditorClass.new()
	host.roblox_terrain_editor.open(host, host.placement_parent)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Terrain editor ready"

func _activate_terrain_brush_tool() -> void:
	if host.current_editor_tool=="color":preload("res://addons/roblox_studio/studio_color_paint.gd").reset_cursor(host)
	host.current_shape = "Select"
	host.current_editor_tool = "terrain"
	host.is_box_selecting = false
	host._clear_selection_box_visual()
	if host.is_gizmo_dragging:
		host._end_gizmo_drag()
	host._refresh_toolbar_states()
	host._update_transform_gizmo()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Terrain brush active - drag in the viewport"

func _insert_character_placeholder() -> void:
	host._add_character_to_node(host.placement_parent)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Inserted R6 character with Humanoid and Motor6D rig"

func _insert_gui_placeholder() -> void:
	# The GUI action makes an empty ScreenGui, just like Insert Object.
	if host.data_model != null and not host._is_studio_editing_locked():
		host._insert_roblox_instance(host.data_model.ensure_service("StarterGui"), "ScreenGui")

func _insert_script_from_ribbon() -> void:
	_insert_script_class_from_ribbon("Script")

func _insert_script_class_from_ribbon(script_class: String) -> void:
	if host.data_model == null or host._is_studio_editing_locked():
		return
	var has_explicit_target := (host.explorer_selected_node != null and is_instance_valid(host.explorer_selected_node)) or (host.selected_block != null and is_instance_valid(host.selected_block))
	if has_explicit_target:
		host._add_script_to_node(_get_selected_editor_node(), "", script_class)
		return
	var target: Node = null
	match script_class:
		"LocalScript":
			var starter_player := host.data_model.ensure_service("StarterPlayer")
			target = starter_player.get_node_or_null("StarterPlayerScripts")
		"ModuleScript":
			target = host.data_model.ensure_service("ReplicatedStorage")
		_:
			target = host.data_model.ensure_service("ServerScriptService")
	host._add_script_to_node(target, "", script_class)

func _open_studio_script_library() -> void:
	preload("res://addons/roblox_studio/studio_script_library.gd").open(host, host._apply_studio_ai_actions)

func _group_selected_blocks() -> void:
	State.StudioGroups.group(host)

func _ungroup_selected_models() -> void:
	State.StudioGroups.ungroup(host)

func _get_property_action_parts() -> Array[Node3D]:
	return State.StudioEdit.parts(host)

func _set_selected_locked(locked: bool) -> void:
	State.StudioEdit.flag(host, "Locked", locked)

func _set_selected_anchored(anchored: bool) -> void:
	State.StudioEdit.flag(host, "Anchored", anchored)

func _toggle_selected_can_collide() -> void:
	State.StudioEdit.flag(host, "CanCollide")

func _toggle_selected_anchor() -> void:
	State.StudioEdit.flag(host, "Anchored")
