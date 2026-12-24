extends "res://scripts/place_editor/studio/controller.gd"

## Refresh the Properties panel for an arbitrary node (Part, Script, Model,
## service, …). Routes through the RobloxProperties helper when the live
## DataModel is active; otherwise no-ops so the legacy Block tab stays intact.
func _show_properties_for_node(node: Node) -> void:
	if not host.roblox_data_model_ready or host.roblox_properties == null:
		return
	if host.inspector_panel == null:
		return
	if host.properties_title_label != null:
		var roblox_class := str(node.get_meta("roblox_class", "Instance")) if node != null else ""
		var display_name := str(node.get_meta("block_name", node.name)) if node != null else ""
		host.properties_title_label.text = "Properties - %s \"%s\"" % [roblox_class, display_name] if node != null else "Properties"
	var nodes: Array = host.editor_selection.get_nodes()
	if nodes.size()>1 and nodes.has(node):
		if host.properties_title_label != null: host.properties_title_label.text = "Properties - %d Instances" % nodes.size()
		for selected_node in nodes:
			if is_instance_valid(selected_node):
				State.DeferredPartProperties.load_on_node(selected_node)
		host.roblox_properties.build_selection_into(host.inspector_panel,nodes,host)
	else:
		if is_instance_valid(node):
			State.DeferredPartProperties.load_on_node(node)
		host.roblox_properties.build_into(host.inspector_panel, node, host)

func _on_properties_filter_changed(value: String) -> void:
	if host.roblox_properties == null:
		return
	host.roblox_properties.set_filter_text(value)
	var target: Node = host._get_selected_editor_node()
	if target == host.placement_parent and host.selected_block == null and host.explorer_selected_node == null:
		target = null
	_show_properties_for_node(target)

# ===== UI: INSPECTOR (Right Panel) =====

func _build_inspector_panel() -> void:
	# inspector_panel is already created in _build_main_white_layout
	if host.inspector_panel == null:
		return

	# === Roblox Studio Properties panel ===
	# Single clean container: content is rebuilt per-selection by
	# RobloxProperties (Data / Transform / Behavior / Appearance sections).
	# The legacy Block/Player/Atmosphere tabs were removed — Roblox Studio's
	# Properties panel does not have them. Player & atmosphere settings are
	# still applied to the map via _get_default_player_settings() etc., they
	# just live in the Ribbon / publish dialog instead.
	# `_build_properties_dock` already created the ScrollContainer and returned
	# its inner PropertiesContent VBox. Do not wrap it a second time: nested
	# expanding scroll views collapse the inner content to zero height.
	_clear_inspector()
	_apply_player_settings_to_ui(_get_default_player_settings())
	host._apply_mode_settings_to_ui(host._get_default_mode_settings())

	# FileDialogs for music/sky (kept here for the publish flow / atmospheric
	# settings callbacks — they are NOT part of the Properties panel itself).
	host.music_file_dialog = FileDialog.new()
	host.music_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	host.music_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	host.music_file_dialog.filters = PackedStringArray(["*.mp3, *.ogg, *.wav ; Audio Files"])
	host.music_file_dialog.use_native_dialog = true
	host.music_file_dialog.title = "Add Music Tracks"
	host.music_file_dialog.file_selected.connect(host._on_music_file_selected)
	host.music_file_dialog.files_selected.connect(host._on_music_files_selected)
	host.add_child(host.music_file_dialog)

	host.sky_file_dialog = FileDialog.new()
	host.sky_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	host.sky_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	host.sky_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
	host.sky_file_dialog.use_native_dialog = true
	host.sky_file_dialog.title = "Select Sky Image"
	host.sky_file_dialog.file_selected.connect(host._on_sky_file_selected)
	host.add_child(host.sky_file_dialog)

func _clear_inspector() -> void:
	# When the live Roblox DataModel is active, the Properties panel is rebuilt
	# per-selection by RobloxProperties, so "clear" means rendering the empty
	# placeholder rather than touching the legacy widget handles.
	if host.roblox_data_model_ready and host.roblox_properties != null and host.inspector_panel != null:
		if host.properties_title_label != null:
			host.properties_title_label.text = "Properties"
		host.roblox_properties.build_into(host.inspector_panel, null, host)
		return
	if host.name_edit: host.name_edit.text = ""
	if host.transparency_slider: host.transparency_slider.value = 0.0
	if host.can_collide_check: host.can_collide_check.button_pressed = true
	if host.damage_enabled_check: host.damage_enabled_check.button_pressed = false
	if host.damage_amount_spin:
		host.damage_amount_spin.set_value_no_signal(State.DEFAULT_BLOCK_DAMAGE)
		host.damage_amount_spin.editable = false
	if host.material_option: host.material_option.selected = 0
	_set_spinbox_values("PositionHBox", Vector3.ZERO)
	_set_spinbox_values("ScaleHBox", Vector3.ONE)

func _set_spinbox_values(hbox_name: String, vec: Vector3) -> void:
	var hbox = host.inspector_panel.get_node_or_null(hbox_name)
	if hbox:
		for child in hbox.get_children():
			if child is SpinBox:
				match child.name:
					"X": child.set_value_no_signal(vec.x)
					"Y": child.set_value_no_signal(vec.y)
					"Z": child.set_value_no_signal(vec.z)

func _update_inspector() -> void:
	if host.selected_block == null or not is_instance_valid(host.selected_block):
		return
	# Live DataModel path: delegate to the categorized Roblox Properties panel
	# (Data / Transform / Behavior / Appearance) so Parts show the same fields
	# as Roblox Studio, including Rotation and Anchored which the legacy panel
	# never exposed.
	if host.roblox_data_model_ready and host.roblox_properties != null and host.inspector_panel != null:
		_show_properties_for_node(host.selected_block)
		return
	var block_name: String = host.selected_block.get_meta("block_name", host.selected_block.name)
	host.name_edit.text = block_name
	host.transparency_slider.value = host.selected_block.get_meta("transparency", 0.0)
	host.can_collide_check.button_pressed = host.selected_block.get_meta("can_collide", true)
	if host.damage_enabled_check:
		host.damage_enabled_check.button_pressed = host.selected_block.get_meta("deals_damage", false)
	if host.damage_amount_spin:
		host.damage_amount_spin.set_value_no_signal(float(host.selected_block.get_meta("damage_amount", State.DEFAULT_BLOCK_DAMAGE)))
		host.damage_amount_spin.editable = host.damage_enabled_check.button_pressed if host.damage_enabled_check else false

	var mat_type: String = host.selected_block.get_meta("material_type", "Plastic")
	var mat_idx := 0
	match mat_type:
		"Neon": mat_idx = 1
		"Glass": mat_idx = 2
		"Metal": mat_idx = 3
	host.material_option.selected = mat_idx

	# Get block color
	var block_color_picker = host.inspector_panel.get_node_or_null("BlockColorPicker")
	if block_color_picker and host.selected_block is MeshInstance3D:
		var mesh_block := host.selected_block as MeshInstance3D
		var mat = mesh_block.get_active_material(0) as StandardMaterial3D
		if mat:
			block_color_picker.color = Color(mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b, 1.0)

	# Position
	_set_spinbox_values("PositionHBox", host.selected_block.position)
	# Scale
	_set_spinbox_values("ScaleHBox", host.selected_block.scale)

# ===== INSPECTOR CALLBACKS =====

func _on_transform_entered(value: float) -> void:
	if not host.selected_block or not is_instance_valid(host.selected_block): return
	var pos_hbox = host.inspector_panel.get_node_or_null("PositionHBox")
	if pos_hbox:
		var n_pos = Vector3.ZERO
		for c in pos_hbox.get_children():
			if c is SpinBox:
				if c.name == "X": n_pos.x = c.value
				if c.name == "Y": n_pos.y = c.value
				if c.name == "Z": n_pos.z = c.value
		host.selected_block.position = n_pos

	var scale_hbox = host.inspector_panel.get_node_or_null("ScaleHBox")
	if scale_hbox:
		var n_scale = Vector3.ONE
		for c in scale_hbox.get_children():
			if c is SpinBox:
				if c.name == "X": n_scale.x = c.value
				if c.name == "Y": n_scale.y = c.value
				if c.name == "Z": n_scale.z = c.value
		host.selected_block.scale = n_scale
		host._update_block_collision(host.selected_block)
		host._update_selection_highlight()

func _on_name_changed(new_name: String) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		host.selected_block.set_meta("block_name", new_name)
		host._refresh_explorer()

func _on_transparency_changed(value: float) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		host.selected_block.set_meta("transparency", value)
		if host.selected_block is MeshInstance3D:
			_rebuild_block_material(host.selected_block as MeshInstance3D)

func _on_can_collide_toggled(toggled: bool) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		host.selected_block.set_meta("can_collide", toggled)
		host._update_block_collision(host.selected_block)

func _on_damage_enabled_toggled(toggled: bool) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		host.selected_block.set_meta("deals_damage", toggled)
	if host.damage_amount_spin:
		host.damage_amount_spin.editable = toggled

func _on_damage_amount_changed(value: float) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		host.selected_block.set_meta("damage_amount", value)

func _on_material_changed(index: int) -> void:
	if host.selected_block and is_instance_valid(host.selected_block):
		var mat_types := State.RbxlMaterialCache.NAMED_MATERIAL_ENUMS.keys()
		var mat_type: String = mat_types[index] if index < mat_types.size() else "Plastic"
		host.selected_block.set_meta("material_type", mat_type)
		if host.selected_block is MeshInstance3D:
			_rebuild_block_material(host.selected_block as MeshInstance3D)

func _on_block_color_changed(color: Color) -> void:
	if host.selected_block and is_instance_valid(host.selected_block) and host.selected_block is MeshInstance3D:
		var mesh_block := host.selected_block as MeshInstance3D
		var mat_type: String = host.selected_block.get_meta("material_type", "Plastic")
		var transparency: float = host.selected_block.get_meta("transparency", 0.0)
		host.selected_block.set_meta("bobux_color", Color(color.r, color.g, color.b, 1.0))
		var new_mat: StandardMaterial3D = host._create_material(color, mat_type, transparency)
		mesh_block.set_surface_override_material(0, new_mat)
		host._refresh_special_block_visuals(mesh_block)

func _rebuild_block_material(block: MeshInstance3D) -> void:
	var color: Color = host._get_bobux_block_color(block, Color.WHITE)
	var mat_type: String = block.get_meta("material_type", "Plastic")
	var transparency: float = block.get_meta("transparency", 0.0)
	var reflectance := clampf(float(block.get_meta("Reflectance", 0.0)), 0.0, 1.0)
	var props: Dictionary = block.get_meta("roblox_properties", {}).duplicate(false)
	props["Material"] = State.RbxlMaterialCache.NAMED_MATERIAL_ENUMS.get(mat_type, 256)
	props["Color"] = [color.r, color.g, color.b]
	props["Transparency"] = transparency
	props["Reflectance"] = reflectance
	props["BobuxStudScale"] = host._get_workspace_stud_scale()
	var new_mat := host.rbxl_material_cache.get_part_material_with_color(props, color, str(block.get_meta("roblox_class", "Part")))
	# A rig limb shares geometry with the player and already owns a local
	# surface override. A second, whole-instance override kept the stale
	# material bound during deletion and triggered renderer errors in 4.7.
	if block.get_meta("character_part", false) and block.mesh != null and block.mesh.get_surface_count() == 1:
		block.material_override = null
		block.set_surface_override_material(0, new_mat)
	else:
		block.material_override = new_mat
	State.RbxlMaterialCache.sync_texture_scale(block, host._get_workspace_stud_scale())
	block.set_meta("roblox_properties", props)
	host._refresh_special_block_visuals(block)
	if props.has("MaterialVariant") or block.has_meta("MaterialVariant"):
		preload("res://addons/roblox_studio/studio_material_variants.gd").track(host, block)

func _on_color_changed(color: Color) -> void:
	host.current_color = color

func _on_time_changed(value: float) -> void:
	if not host.sun_light: return
	var time_ratio = value / 24.0
	var angle = (time_ratio * 360.0) - 90.0
	host.sun_light.rotation_degrees.x = -angle

func _on_player_settings_changed(_value: float) -> void:
	var settings := _get_current_player_settings()
	if host.studio_playtest_player != null and is_instance_valid(host.studio_playtest_player) \
	and host.studio_playtest_player.has_method("apply_movement_settings"):
		host.studio_playtest_player.call("apply_movement_settings", settings)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Player: %.1f speed, x%.2f sprint, %.1f jump" % [
			float(settings.get("move_speed", State.DEFAULT_PLAYER_MOVE_SPEED)),
			float(settings.get("sprint_multiplier", State.DEFAULT_PLAYER_SPRINT_MULTIPLIER)),
			float(settings.get("jump_velocity", State.DEFAULT_PLAYER_JUMP_VELOCITY)),
		]

func _get_default_player_settings() -> Dictionary:
	return {
		"movement_version": 2,
		"move_speed": State.DEFAULT_PLAYER_MOVE_SPEED,
		"sprint_multiplier": State.DEFAULT_PLAYER_SPRINT_MULTIPLIER,
		"jump_velocity": State.DEFAULT_PLAYER_JUMP_VELOCITY
	}

func _get_current_player_settings() -> Dictionary:
	var settings := _get_default_player_settings()
	settings.merge(host.authored_player_settings, true)
	if host.player_move_speed_spin:
		settings["move_speed"] = host.player_move_speed_spin.value
	if host.player_sprint_multiplier_spin:
		settings["sprint_multiplier"] = host.player_sprint_multiplier_spin.value
	if host.player_jump_velocity_spin:
		settings["jump_velocity"] = host.player_jump_velocity_spin.value
	return settings

func _apply_player_settings_to_ui(settings: Dictionary) -> void:
	settings = preload("res://scripts/player/movement_settings.gd").normalize(settings)
	var merged_settings := _get_default_player_settings()
	for key in settings.keys():
		merged_settings[key] = settings[key]
	host.authored_player_settings = merged_settings.duplicate(true)
	if host.player_move_speed_spin:
		host.player_move_speed_spin.set_value_no_signal(float(merged_settings.get("move_speed", State.DEFAULT_PLAYER_MOVE_SPEED)))
	if host.player_sprint_multiplier_spin:
		host.player_sprint_multiplier_spin.set_value_no_signal(float(merged_settings.get("sprint_multiplier", State.DEFAULT_PLAYER_SPRINT_MULTIPLIER)))
	if host.player_jump_velocity_spin:
		host.player_jump_velocity_spin.set_value_no_signal(float(merged_settings.get("jump_velocity", State.DEFAULT_PLAYER_JUMP_VELOCITY)))
