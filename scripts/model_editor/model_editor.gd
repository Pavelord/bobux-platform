extends Control

const RuntimeObjLoaderClass = preload("res://addons/roblox_studio/runtime_obj_loader.gd")

signal use_saved_model(id: String, fit: bool)
signal back_requested
signal save_requested(model_data: Dictionary)
signal publish_requested(model_data: Dictionary)

const RbxlMaterialCache = preload("res://addons/rbxl_importer/material_cache.gd")
const CanonicalModel = preload("res://scripts/creation_hub/canonical_model.gd")
const CANONICAL_MODEL_EXPORT_DIR := "user://studio_drafts/model_sources"
const MODEL_IMPORT_STAGING_DIR := "user://studio_drafts/model_imports"
const MAX_MODEL_IMPORT_BYTES: int = 256 * 1024 * 1024
const MODEL_FILE_FILTER := "*.glb,*.gltf,*.fbx,*.obj;3D model files;model/gltf-binary,model/gltf+json,text/plain"

const AxisTools = preload("res://scripts/model_editor/model_axis_tools.gd")
const ToolMode = AxisTools.ToolMode

const PAGE_MIN_SIZE := Vector2(1120, 740)
const WorkshopStyle = preload("res://scripts/creation_hub/workshop_sources.gd")
const DOCK_BG := Color("#18191f")
const DOCK_HEADER := Color("#242935")
const DOCK_BODY := Color("#1c2028")
const VIEWPORT_FRAME := Color("#111216")
const BORDER := Color("#353941")
const TEXT := Color(0.88, 0.88, 0.88)
const MUTED_TEXT := Color(0.62, 0.62, 0.62)
const ACCENT := Color(0.05, 0.52, 0.86)
const GREEN := Color(0.12, 0.62, 0.28)

var _tool_mode: int = ToolMode.SELECT
var _axes := AxisTools.new()
var _snap_enabled: bool = true
var _snap_step: float = 1.0
var _selected_node: Node3D = null
var _part_counter: int = 0
var _camera_distance: float = 30.0
var _camera_yaw: float = -0.55
var _camera_pitch: float = -0.48
var _camera_target: Vector3 = Vector3.ZERO
var _dragging_camera: bool = false
var _refreshing_explorer: bool = false
var _property_fields: Dictionary = {}
var _model_clipboard: Node3D
const EditHistory = preload("res://scripts/model_editor/model_edit_history.gd")
var _history := EditHistory.new()
var _drag_before: Array = []

var _subviewport: SubViewport = null
var _viewport_container: SubViewportContainer = null
var _world_root: Node3D = null
var _parts_root: Node3D = null
var _camera: Camera3D = null
var _explorer_tree: Tree = null
var _properties_box: VBoxContainer = null
var _status_label: Label = null
var _part_count_label: Label = null
var _color_button: ColorPickerButton = null
var _source_model_path: String = ""
var _source_model_loaded: bool = false
var _canonical_source_model_path: String = ""

var start_from_draft := false
var draft_error := ""
var _draft_id := ""
var _from_selection := false
const Wire := preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const DRAFT_PIVOT := "bobux_draft_model_pivot_v1"
var _source_format := ""
var _draft_pivot: Variant = null

var _summary := preload("res://scripts/model_editor/model_review.gd").new()
var _summary_button: Button
var _edit_bar: ScrollContainer
var _saved_state := ""
var _review: ConfirmationDialog
var _draft_name := LineEdit.new()
var _draft_cloud_id := ""
var _inspector_button: Button
var _center: VBoxContainer
var _inspector: VBoxContainer
var _show_inspector := false
var _explorer_filter := ""
var _outline: MeshInstance3D
var _mode_buttons := {}
var _drag_transform := false
var _drag_start := Vector2.ZERO
var _drag_origin := Transform3D.IDENTITY

func _ready() -> void:
	var parent := get_parent_control()
	if parent != null: parent.resized.connect(_fit_workspace)
	else: get_viewport().size_changed.connect(_fit_workspace)
	_fit_workspace()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_build_world()
	if start_from_draft: return # The host calls open_draft before showing this editor.
	if _source_model_path.strip_edges().is_empty():
		_insert_part("Block", false)
		_saved_state = _edit_fingerprint()
		_frame_model.call_deferred()
	else:
		call_deferred("_load_source_model", _source_model_path)

func open_source_model(source_path: String) -> void:
	if _parts_root != null:
		call_deferred("_load_source_model", source_path.strip_edges())
	else:
		_source_model_path = source_path.strip_edges()

func _process(_delta: float) -> void:
	_update_camera_transform()
	_axes.project()

func _exit_tree() -> void:
	_clear_clipboard()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _is_text_input_focused() or is_instance_valid(_review):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if _summary.visible and key_event.keycode not in [KEY_S, KEY_F]:
			if key_event.keycode == KEY_ESCAPE: _toggle_summary()
			return
		if _drag_transform:
			if key_event.keycode == KEY_ESCAPE:
				_end_drag(true)
				get_viewport().set_input_as_handled()
			return
		if key_event.is_command_or_control_pressed() and not key_event.alt_pressed:
			var key := key_event.keycode
			if key not in [KEY_Z, KEY_Y]:
				key = key_event.physical_keycode
			if key in [KEY_Z, KEY_Y]:
				_history.step(key == KEY_Y or key_event.shift_pressed)
				get_viewport().set_input_as_handled()
				return
		if _axes.shortcut(key_event):
			get_viewport().set_input_as_handled()
			return
		if _axes.axis != AxisTools.FREE and key_event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]:
			get_viewport().set_input_as_handled()
		match key_event.keycode:
			KEY_F:
				_frame_model()
			KEY_S:
				if key_event.ctrl_pressed: _emit_save_draft()
			KEY_Q:
				_set_tool_mode(ToolMode.SELECT)
			KEY_W, KEY_2:
				_set_tool_mode(ToolMode.MOVE)
			KEY_E, KEY_4:
				_set_tool_mode(ToolMode.ROTATE)
			KEY_R, KEY_3:
				_set_tool_mode(ToolMode.SCALE)
			KEY_DELETE:
				_delete_selected()
			KEY_C:
				if key_event.ctrl_pressed:
					_copy_selected()
			KEY_V:
				if key_event.ctrl_pressed:
					_paste_selected()
			KEY_D:
				if key_event.ctrl_pressed:
					_duplicate_selected()
			KEY_UP:
				_nudge_selected(Vector3(0, 0, -_snap_step))
			KEY_DOWN:
				_nudge_selected(Vector3(0, 0, _snap_step))
			KEY_LEFT:
				_nudge_selected(Vector3(-_snap_step, 0, 0))
			KEY_RIGHT:
				_nudge_selected(Vector3(_snap_step, 0, 0))
			KEY_PAGEUP:
				_nudge_selected(Vector3(0, _snap_step, 0))
			KEY_PAGEDOWN:
				_nudge_selected(Vector3(0, -_snap_step, 0))

func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(PRESET_FULL_RECT)
	backdrop.color = Color("#111216")
	add_child(backdrop)
	move_child(backdrop, 0)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", WorkshopStyle.panel(WorkshopStyle.BASE, WorkshopStyle.EDGE, 0, 9))
	root.add_child(header)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 7)
	header.add_child(bar)
	var back := _ribbon_action("‹  Models", _request_back)
	back.name = "BackToModels"
	bar.add_child(back)
	_draft_name.name = "ModelDraftName"
	_draft_name.text = "Untitled Model"
	_draft_name.placeholder_text = "Model name"
	_draft_name.custom_minimum_size = Vector2(192, 36)
	_draft_name.max_length = 80
	bar.add_child(_draft_name)
	_summary_button = WorkshopStyle.action(bar, "ReviewModel", "Review model", _toggle_summary, true)
	_draft_name.text_changed.connect(func(_value: String): _summary.refresh_status(self))
	var save := _ribbon_action("Save draft", _emit_save_draft)
	save.name = "SaveModelDraft"
	WorkshopStyle.style_button(save)
	bar.add_child(save)
	var copy := _ribbon_action("Save a copy", _save_copy)
	copy.name = "SaveModelCopy"
	bar.add_child(copy)
	var publish := _ribbon_action("Publish…", _emit_publish_model)
	publish.tooltip_text = "Review cloud settings before publishing. Save draft keeps this model on this device."
	bar.add_child(publish)
	_inspector_button = _ribbon_action("Inspector", func():
		_show_inspector = not _show_inspector
		_fit_workspace())
	_inspector_button.name = "ToggleInspector"
	bar.add_child(_inspector_button)
	root.add_child(HSeparator.new())
	var tools_scroll := ScrollContainer.new()
	_edit_bar = tools_scroll
	tools_scroll.custom_minimum_size.y = 54
	tools_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tools_scroll.follow_focus = true
	root.add_child(tools_scroll)
	var tools := HBoxContainer.new()
	tools_scroll.add_child(tools)
	_history.setup(self)
	tools.add_child(_history)
	tools.add_child(VSeparator.new())
	var import_button := _ribbon_action("Import…", _review_changes.bind(_open_model_import_dialog))
	import_button.name = "ImportModel"
	import_button.tooltip_text = "Replace the model with GLB, glTF, OBJ or FBX geometry"
	tools.add_child(import_button)
	for kind in ["Block", "Sphere", "Cylinder"]:
		var insert := _ribbon_insert("+ " + kind, kind)
		insert.name = "Insert" + kind
		tools.add_child(insert)
	tools.add_child(VSeparator.new())
	for mode in [ToolMode.SELECT, ToolMode.MOVE, ToolMode.ROTATE, ToolMode.SCALE]:
		var tool := _ribbon_tool(["Select", "Move", "Scale", "Rotate"][mode], mode)
		_mode_buttons[mode] = tool
		tools.add_child(tool)
	tools.add_child(VSeparator.new())
	tools.add_child(_ribbon_action("Frame all", _frame_model))
	var duplicate_button := _ribbon_action("Duplicate", _duplicate_selected)
	duplicate_button.name = "DuplicateModelPart"
	tools.add_child(duplicate_button)
	var delete_button := _ribbon_action("Delete", _delete_selected)
	delete_button.name = "DeleteModelPart"
	tools.add_child(delete_button)
	var snap := CheckButton.new()
	snap.text = "Snap"
	snap.button_pressed = _snap_enabled
	snap.toggled.connect(func(enabled: bool): _snap_enabled = enabled)
	tools.add_child(snap)
	var work := HBoxContainer.new()
	work.size_flags_vertical = SIZE_EXPAND_FILL
	work.add_theme_constant_override("separation", 0)
	root.add_child(work)
	_center = _create_center_view()
	_center.name = "ModelCanvas"
	work.add_child(_center)
	_inspector = _create_right_dock()
	_inspector.name = "ModelInspector"
	work.add_child(_inspector)
	_summary.setup(self)
	work.add_child(_summary)
	root.add_child(_create_command_bar())
	_fit_workspace()
	_set_tool_mode(ToolMode.SELECT)

func _toggle_summary() -> void:
	_end_drag()
	_dragging_camera = false
	_summary.visible = not _summary.visible
	_axes.refresh()
	_summary_button.text = "‹  Edit model" if _summary.visible else "Review model"
	if _summary.visible:
		_summary.inspect_document(self)
		_frame_model.call_deferred()
	_fit_workspace()

func _fit_workspace() -> void:
	var host := get_parent_control()
	var available := host.size if host != null else get_viewport_rect().size
	custom_minimum_size = PAGE_MIN_SIZE.min(available)
	if _center == null or _inspector == null: return
	var compact := available.x < 740.0 or available.y < 480.0
	_center.visible = not compact or not (_show_inspector or _summary.visible)
	_inspector.visible = not _summary.visible and (not compact or _show_inspector)
	_inspector_button.visible = compact and not _summary.visible
	_edit_bar.visible = not _summary.visible
	_summary.custom_minimum_size.x = 0 if compact else 348
	_summary.size_flags_horizontal = SIZE_EXPAND_FILL if compact else SIZE_FILL
	_inspector_button.text = "3D view" if _show_inspector else "Inspector"
	_inspector.custom_minimum_size.x = 0 if compact else 348
	_inspector.size_flags_horizontal = SIZE_EXPAND_FILL if compact else SIZE_FILL
	var explorer := _inspector.get_child(0) as Control
	explorer.custom_minimum_size.y = clampf(available.y * 0.30, 154, 244)

func _create_center_view() -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)

	var document_tab := PanelContainer.new()
	document_tab.add_theme_stylebox_override("panel", WorkshopStyle.panel(DOCK_BG, BORDER, 0, 4))
	document_tab.add_child(_axes)
	stack.add_child(document_tab)

	var viewport_panel := Panel.new()
	viewport_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_panel.add_theme_stylebox_override("panel", _flat_style(VIEWPORT_FRAME, VIEWPORT_FRAME))
	stack.add_child(viewport_panel)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 3)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_right", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	viewport_panel.add_child(margin)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.focus_mode = Control.FOCUS_CLICK
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	margin.add_child(_viewport_container)

	_subviewport = SubViewport.new()
	_subviewport.size = Vector2i(960, 560)
	_subviewport.world_3d = World3D.new()
	_subviewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_subviewport.msaa_3d = Viewport.MSAA_2X
	_viewport_container.add_child(_subviewport)
	_axes.setup(self, margin)

	return stack

func _create_right_dock() -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.custom_minimum_size = Vector2(330, 0)
	stack.add_theme_constant_override("separation", 0)
	stack.add_child(_create_explorer_panel())
	stack.add_child(_create_properties_panel())
	return stack

func _create_explorer_panel() -> Panel:
	var panel := _dock_panel("Explorer", 315)
	var box := _dock_body(panel)
	var filter := LineEdit.new()
	filter.placeholder_text = "Filter workspace"
	filter.name = "ModelExplorerFilter"
	filter.clear_button_enabled = true
	filter.text_changed.connect(func(value: String):
		_explorer_filter = value.strip_edges().to_lower()
		_refresh_explorer())
	filter.custom_minimum_size = Vector2(0, 26)
	box.add_child(filter)
	_explorer_tree = Tree.new()
	_explorer_tree.hide_root = false
	_explorer_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_explorer_tree.add_theme_color_override("font_color", TEXT)
	_explorer_tree.item_selected.connect(_on_explorer_item_selected)
	box.add_child(_explorer_tree)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	box.add_child(actions)
	actions.add_child(_small_dock_button("Duplicate", Callable(self, "_duplicate_selected")))
	actions.add_child(_small_dock_button("Delete", Callable(self, "_delete_selected")))
	return panel

func _create_properties_panel() -> Panel:
	var panel := _dock_panel("Properties", 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := _dock_body(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(scroll)
	_properties_box = VBoxContainer.new()
	_properties_box.add_theme_constant_override("separation", 7)
	_properties_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_properties_box.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_properties_box)
	_rebuild_properties_panel()
	return panel

func _create_command_bar() -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(0, 28)
	panel.add_theme_stylebox_override("panel", _flat_style(Color(0.09, 0.09, 0.09), BORDER))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	_status_label = Label.new()
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.text = "Ready. RMB drag: orbit camera. Mouse wheel: zoom."
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", TEXT)
	row.add_child(_status_label)
	_part_count_label = Label.new()
	_part_count_label.text = "0 parts"
	_part_count_label.custom_minimum_size = Vector2(80, 28)
	_part_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_part_count_label.add_theme_font_size_override("font_size", 12)
	_part_count_label.add_theme_color_override("font_color", MUTED_TEXT)
	row.add_child(_part_count_label)
	return panel

func _build_world() -> void:
	_world_root = Node3D.new()
	_world_root.name = "ModelEditorWorld"
	_subviewport.add_child(_world_root)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.68, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.86, 0.86)
	env.ambient_light_energy = 0.62
	world_env.environment = env
	_world_root.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation_degrees = Vector3(-48, -38, 0)
	light.light_energy = 1.65
	light.shadow_enabled = true
	_world_root.add_child(light)

	_camera = Camera3D.new()
	_camera.name = "StudioCamera"
	_camera.current = true
	_camera.near = 0.08
	_camera.far = 600.0
	_world_root.add_child(_camera)

	_parts_root = Node3D.new()
	_parts_root.name = "Workspace"
	_world_root.add_child(_parts_root)
	_world_root.add_child(_create_grid_floor())
	_refresh_explorer()

func _create_grid_floor() -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "GridFloor"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(120, 120)
	mesh.subdivide_width = 60
	mesh.subdivide_depth = 60
	mesh_instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.44, 0.50, 0.56)
	mat.roughness = 0.96
	mesh_instance.set_surface_override_material(0, mat)
	return mesh_instance

func _ribbon_action(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(56, 36)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_stylebox_override("normal", _dark_button_style())
	button.add_theme_stylebox_override("hover", _button_style(Color(0.22, 0.22, 0.22), ACCENT))
	WorkshopStyle.style_button(button)
	if callback.is_valid():
		button.pressed.connect(callback)
	return button

func _ribbon_tool(text: String, mode: int) -> Button:
	var button := _ribbon_action(text, Callable())
	button.pressed.connect(func(): _set_tool_mode(mode))
	return button

func _ribbon_insert(text: String, kind: String) -> Button:
	var button := _ribbon_action(text, Callable())
	button.pressed.connect(func(): _insert_part(kind))
	return button

func _dock_panel(title: String, height: float) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(0, height)
	panel.add_theme_stylebox_override("panel", _flat_style(DOCK_BG, BORDER))
	var root := VBoxContainer.new()
	root.name = "DockRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	panel.add_child(root)
	var header := Panel.new()
	header.custom_minimum_size = Vector2(0, 25)
	header.add_theme_stylebox_override("panel", _flat_style(DOCK_HEADER, BORDER))
	root.add_child(header)
	var label := Label.new()
	label.text = "  " + title
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", TEXT)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	header.add_child(label)
	var body := VBoxContainer.new()
	body.name = "DockBody"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)
	return panel

func _dock_body(panel: Panel) -> VBoxContainer:
	var root := panel.get_node("DockRoot") as VBoxContainer
	var body := root.get_node("DockBody") as VBoxContainer
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	return box

func _open_model_import_dialog() -> void:
	if _show_system_model_import_dialog():
		return
	var dialog := FileDialog.new()
	dialog.use_native_dialog = true
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray([MODEL_FILE_FILTER])
	if OS.has_feature("android"):
		if OS.has_method("request_permissions"):
			OS.request_permissions()
		if DirAccess.dir_exists_absolute("/storage/emulated/0/Download"):
			dialog.current_dir = "/storage/emulated/0/Download"
		elif DirAccess.dir_exists_absolute("/storage/emulated/0"):
			dialog.current_dir = "/storage/emulated/0"
	add_child(dialog)
	dialog.file_selected.connect(func(path: String) -> void:
		_load_source_model(path)
		dialog.queue_free()
	)
	dialog.canceled.connect(func() -> void:
		dialog.queue_free()
	)
	dialog.popup_centered(Vector2i(760, 520))

func _show_system_model_import_dialog() -> bool:
	if OS.has_feature("android") and OS.has_method("request_permissions"):
		OS.request_permissions()
	if not DisplayServer.has_method("file_dialog_show"):
		return false
	var start_dir := ""
	if OS.has_feature("android"):
		if DirAccess.dir_exists_absolute("/storage/emulated/0/Download"):
			start_dir = "/storage/emulated/0/Download"
		elif DirAccess.dir_exists_absolute("/storage/emulated/0"):
			start_dir = "/storage/emulated/0"
	var callback := func(status: bool, selected_paths: PackedStringArray, _selected_filter_index: int) -> void:
		if not status or selected_paths.is_empty():
			return
		_load_source_model(str(selected_paths[0]))
	var error: Error = DisplayServer.file_dialog_show(
		"Import Model",
		start_dir,
		"",
		false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray([MODEL_FILE_FILTER]),
		callback
	)
	return error == OK

func _small_dock_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(88, 28)
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_stylebox_override("normal", _dark_button_style())
	button.add_theme_color_override("font_color", TEXT)
	button.pressed.connect(callback)
	return button

func _set_tool_mode(mode: int) -> void:
	_tool_mode = mode
	var label := str(["Select", "Move", "Scale", "Rotate"][mode])
	for key in _mode_buttons:
		_mode_buttons[key].add_theme_stylebox_override("normal", _button_style(Color("#315ce7"), ACCENT) if key == mode else _dark_button_style())
	_axes.set_tool(mode)
	if _axes.axis == AxisTools.FREE:
		_set_status("Drag to %s. Shift: alternate axis. Arrows: nudge." % label.to_lower())
	else:
		_set_status("Drag the selected axis or type a value. Shift: toggle snap.")

func _insert_part(kind: String, record := true) -> void:
	if _parts_root == null:
		return
	_part_counter += 1
	var part := StaticBody3D.new()
	part.name = "%s%d" % [kind, _part_counter]
	part.set_meta("kind", kind)
	part.set_meta("anchored", true)
	part.set_meta("can_collide", true)
	var initial_color := _color_for_kind(kind)
	part.set_meta("bobux_color", initial_color)
	part.position = _snap_vector(Vector3((_part_counter % 4) * 3.5 - 5.0, 1.0, floorf(float(_part_counter) / 4.0) * 3.5))

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = _create_mesh_for_kind(kind)
	mesh_instance.set_surface_override_material(0, _create_part_material(initial_color))
	part.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = _create_shape_for_kind(kind)
	part.add_child(collision)

	if record:
		_history.insert(part, "insert " + kind)
	else:
		_parts_root.add_child(part)
		_select_node(part)
	_set_status("Inserted %s." % part.name)

func _create_mesh_for_kind(kind: String) -> Mesh:
	match kind:
		"Sphere":
			var sphere := SphereMesh.new()
			sphere.radius = 1.2
			sphere.height = 2.4
			return sphere
		"Cylinder":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 1.15
			cylinder.bottom_radius = 1.15
			cylinder.height = 2.4
			return cylinder
		"Ramp":
			var ramp := BoxMesh.new()
			ramp.size = Vector3(4, 1.2, 4)
			return ramp
		_:
			var box := BoxMesh.new()
			box.size = Vector3(4, 2, 4)
			return box

func _create_shape_for_kind(kind: String) -> Shape3D:
	match kind:
		"Sphere":
			var sphere := SphereShape3D.new()
			sphere.radius = 1.2
			return sphere
		"Cylinder":
			var cylinder := CylinderShape3D.new()
			cylinder.radius = 1.15
			cylinder.height = 2.4
			return cylinder
		_:
			var box := BoxShape3D.new()
			box.size = Vector3(4, 2, 4)
			return box

func _create_part_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72
	return mat

func _clear_parts() -> void:
	if _parts_root == null:
		return
	_drag_transform = false
	_drag_before.clear()
	_history.reset()
	_axes.reset()
	_clear_clipboard()
	for child in _parts_root.get_children():
		_parts_root.remove_child(child)
		child.queue_free()
	_selected_node = null
	_refresh_explorer()

func _load_source_model(source_path: String) -> void:
	var clean_path: String = source_path.strip_edges()
	if clean_path.is_empty() or _parts_root == null:
		return
	if clean_path.begins_with("content://"):
		clean_path = _stage_android_model_uri(clean_path)
		if clean_path.is_empty():
			_set_status("Could not read the selected model from Android storage.")
			return
	if not FileAccess.file_exists(clean_path) or FileAccess.get_size(clean_path) > MAX_MODEL_IMPORT_BYTES:
		_set_status("Select a readable model up to 256 MiB.")
		return
	var extension := clean_path.get_extension().to_lower()
	if extension in ["glb", "gltf", "fbx"]:
		var scene_from_gltf := _load_gltf_scene(clean_path)
		if scene_from_gltf != null:
			var found: Array[MeshInstance3D] = []
			_collect_mesh_instances(scene_from_gltf, found)
			if found.is_empty():
				scene_from_gltf.free()
				_set_status("The selected file contains no meshes.")
				return
			_begin_import(clean_path)
			var wrapper := Node3D.new()
			wrapper.name = "Imported_%s" % clean_path.get_file().get_basename()
			wrapper.set_meta("kind", "ImportedScene")
			wrapper.set_meta("source_path", clean_path)
			wrapper.add_child(scene_from_gltf)
			_parts_root.add_child(wrapper)
			_normalize_imported_model_root(wrapper)
			_select_node(wrapper)
			_source_model_loaded = true
			_set_status("Loaded glTF source model: %s" % clean_path.get_file())
			return
	if extension == "obj":
		var obj_mesh := _load_obj_mesh(clean_path)
		if obj_mesh != null:
			_begin_import(clean_path)
			_add_imported_mesh_part(clean_path, obj_mesh)
			_source_model_loaded = true
			_set_status("Loaded OBJ source model: %s" % clean_path.get_file())
			return
	_set_status("Could not import GLB, glTF, OBJ or FBX. Your previous model was kept.")

func _begin_import(path: String) -> void:
	_clear_parts()
	_draft_id = ""
	_from_selection = false
	_source_format = ""
	_draft_pivot = null
	_draft_cloud_id = ""
	_source_model_path = path
	_frame_model.call_deferred()
	_canonical_source_model_path = ""
	_source_model_loaded = false
	_draft_name.text = path.get_file().get_basename().left(80)

func _stage_android_model_uri(source_uri: String) -> String:
	if source_uri.strip_edges().is_empty():
		return ""
	if Engine.has_singleton("AndroidRuntime"):
		var android_runtime := Engine.get_singleton("AndroidRuntime")
		if android_runtime != null and android_runtime.has_method("updatePersistableUriPermission"):
			android_runtime.call("updatePersistableUriPermission", source_uri, true)
	var source_file := FileAccess.open(source_uri, FileAccess.READ)
	if source_file == null:
		return ""
	var source_length := source_file.get_length()
	if source_length <= 0 or source_length > MAX_MODEL_IMPORT_BYTES:
		source_file.close()
		return ""
	var source_bytes := source_file.get_buffer(source_length)
	source_file.close()
	var extension := _detect_selected_model_extension(source_uri, source_bytes)
	if extension.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MODEL_IMPORT_STAGING_DIR))
	var staged_path := MODEL_IMPORT_STAGING_DIR.path_join(
		"android_model_%d.%s" % [Time.get_ticks_msec(), extension]
	)
	var staged_file := FileAccess.open(staged_path, FileAccess.WRITE)
	if staged_file == null:
		return ""
	staged_file.store_buffer(source_bytes)
	staged_file.close()
	if not FileAccess.file_exists(staged_path):
		return ""
	return staged_path

func _detect_selected_model_extension(source_path: String, source_bytes: PackedByteArray) -> String:
	var clean_path := source_path.split("?", false)[0]
	var extension := clean_path.get_extension().to_lower()
	if extension in ["glb", "gltf", "fbx", "obj"]:
		return extension
	if source_bytes.size() >= 4 \
		and source_bytes[0] == 0x67 \
		and source_bytes[1] == 0x6c \
		and source_bytes[2] == 0x54 \
		and source_bytes[3] == 0x46:
		return "glb"
	var sample_size := mini(source_bytes.size(), 8192)
	var text_sample := source_bytes.slice(0, sample_size).get_string_from_utf8().strip_edges()
	if text_sample.begins_with("Kaydara FBX Binary") or text_sample.contains("FBXHeaderExtension:"):
		return "fbx"
	if text_sample.begins_with("{") and text_sample.contains("\"asset\"") and text_sample.contains("\"version\""):
		return "gltf"
	if text_sample.begins_with("#") \
		or text_sample.begins_with("v ") \
		or text_sample.contains("\nv ") \
		or text_sample.contains("\nf "):
		return "obj"
	return ""

func _load_obj_mesh(source_path: String) -> Mesh:
	return RuntimeObjLoaderClass.load_mesh(source_path)

func _add_imported_mesh_part(source_path: String, mesh: Mesh) -> void:
	if mesh == null or _parts_root == null:
		return
	var part := StaticBody3D.new()
	part.name = source_path.get_file().get_basename()
	part.set_meta("kind", "ImportedMesh")
	part.set_meta("source_path", source_path)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	part.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var shape: Shape3D = mesh.create_trimesh_shape()
	if shape == null:
		shape = BoxShape3D.new()
	collision.shape = shape
	part.add_child(collision)
	_parts_root.add_child(part)
	_normalize_imported_model_root(part)
	_select_node(part)

func _load_gltf_scene(source_path: String) -> Node3D:
	if not FileAccess.file_exists(source_path):
		return null
	var gltf_document: GLTFDocument = FBXDocument.new() if source_path.get_extension().to_lower() == "fbx" else GLTFDocument.new()
	var gltf_state: GLTFState = FBXState.new() if source_path.get_extension().to_lower() == "fbx" else GLTFState.new()
	var error := gltf_document.append_from_file(source_path, gltf_state)
	if error != OK:
		_set_status("Could not preview glTF file (%s): error %s" % [source_path.get_file(), str(error)])
		return null
	var scene_node: Node = gltf_document.generate_scene(gltf_state)
	if scene_node is Node3D:
		RbxlMaterialCache.enable_embedded_vertex_colors(scene_node)
		return scene_node as Node3D
	return null

# Flat floors, trays and supporting plates are authored geometry too.
# Never infer a disposable helper mesh from its aspect ratio.
func _normalize_imported_model_root(root: Node3D) -> void:
	if root == null:
		return
	root.position = Vector3.ZERO
	root.rotation_degrees = Vector3.ZERO
	root.scale = Vector3.ONE
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root, meshes)
	if meshes.is_empty():
		return
	var bounds := _combined_mesh_bounds(root, meshes)
	if bounds.size == Vector3.ZERO:
		return
	var max_axis := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if max_axis <= 0.001:
		return
	var target_size := 3.2
	var uniform_scale := clampf(target_size / max_axis, 0.04, 24.0)
	var center := bounds.get_center()
	root.scale = Vector3.ONE * uniform_scale
	root.position = Vector3(-center.x * uniform_scale, -bounds.position.y * uniform_scale, -center.z * uniform_scale)

func _combined_mesh_bounds(root: Node3D, meshes: Array[MeshInstance3D]) -> AABB:
	var has_bounds := false
	var combined := AABB()
	for mesh_instance in meshes:
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var mesh_bounds := _mesh_bounds_in_root(root, mesh_instance)
		if mesh_bounds.size == Vector3.ZERO:
			continue
		combined = mesh_bounds if not has_bounds else combined.merge(mesh_bounds)
		has_bounds = true
	return combined if has_bounds else AABB()

func _mesh_bounds_in_root(root: Node3D, mesh_instance: MeshInstance3D) -> AABB:
	if root == null or mesh_instance == null or mesh_instance.mesh == null:
		return AABB()
	var aabb := mesh_instance.mesh.get_aabb()
	var root_to_mesh := root.global_transform.affine_inverse() * mesh_instance.global_transform
	var corners := [
		Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.position.x + aabb.size.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.position.y + aabb.size.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.position.y, aabb.position.z + aabb.size.z),
		Vector3(aabb.position.x + aabb.size.x, aabb.position.y + aabb.size.y, aabb.position.z),
		Vector3(aabb.position.x + aabb.size.x, aabb.position.y, aabb.position.z + aabb.size.z),
		Vector3(aabb.position.x, aabb.position.y + aabb.size.y, aabb.position.z + aabb.size.z),
		Vector3(aabb.position.x + aabb.size.x, aabb.position.y + aabb.size.y, aabb.position.z + aabb.size.z)
	]
	var first: Vector3 = root_to_mesh * corners[0]
	var bounds := AABB(first, Vector3.ZERO)
	for index in range(1, corners.size()):
		bounds = bounds.expand(root_to_mesh * corners[index])
	return bounds

func _color_for_kind(kind: String) -> Color:
	match kind:
		"Sphere":
			return Color(0.95, 0.82, 0.18)
		"Cylinder":
			return Color(0.18, 0.48, 0.92)
		"Ramp":
			return Color(0.92, 0.38, 0.16)
		_:
			return Color(0.32, 0.62, 0.30)

func _refresh_explorer() -> void:
	if _explorer_tree == null or _parts_root == null:
		return
	_refreshing_explorer = true
	_explorer_tree.clear()
	var root_item := _explorer_tree.create_item()
	root_item.set_text(0, "Workspace")
	root_item.set_metadata(0, _parts_root)
	for child in _parts_root.get_children():
		if child is Node3D and (_explorer_filter.is_empty() or _explorer_filter in str(child.name).to_lower()):
			var item := _explorer_tree.create_item(root_item)
			item.set_text(0, child.name)
			item.set_metadata(0, child)
			if child == _selected_node:
				item.select(0)
	root_item.set_collapsed(false)
	if _part_count_label:
		_part_count_label.text = "%d parts" % _parts_root.get_child_count()
	_refreshing_explorer = false

func _on_explorer_item_selected() -> void:
	if _refreshing_explorer or _explorer_tree == null:
		return
	var item := _explorer_tree.get_selected()
	if item == null:
		return
	var node := item.get_metadata(0) as Node3D
	if node != null and node != _parts_root and node != _selected_node:
		# This TreeItem is still inside select(). Clearing the tree in this
		# signal invalidates the active item and crashes Godot 4.7.
		_select_node(node, true, false)

func _select_node(node: Node3D, focus_camera := true, sync_explorer := true) -> void:
	_selected_node = node
	if focus_camera:
		_focus_camera_on(node)
	_refresh_selection_visuals()
	_rebuild_properties_panel()
	_axes.refresh()
	if sync_explorer:
		_refresh_explorer()
	if node != null:
		_set_status("Selected %s." % node.name)

func _refresh_selection_visuals() -> void:
	if _world_root == null: return
	if _outline == null:
		_outline = MeshInstance3D.new()
		_outline.name = "SelectionOutline"
		_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world_root.add_child(_outline)
	_outline.visible = _selected_node != null
	if _selected_node == null: return
	# Keep selection out of the model subtree so exporting or saving a
	# selected object never changes its geometry or relative scale.
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(_selected_node, meshes)
	if meshes.is_empty():
		_outline.hide()
		return
	var bounds := _combined_mesh_bounds_in_node_space(_selected_node, meshes).grow(0.035)
	var lines := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#20d5ff")
	material.no_depth_test = true
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in 8:
		for bit in [1, 2, 4]:
			if i & bit: continue
			lines.surface_add_vertex(bounds.get_endpoint(i))
			lines.surface_add_vertex(bounds.get_endpoint(i | bit))
	lines.surface_end()
	_outline.mesh = lines
	_outline.global_transform = _selected_node.global_transform

func _rebuild_properties_panel() -> void:
	if _properties_box == null:
		return
	for child in _properties_box.get_children():
		child.queue_free()
		_properties_box.remove_child(child)
	_property_fields.clear()
	_color_button = null

	if _selected_node == null:
		var empty := _property_label("Select a part in Explorer.")
		_properties_box.add_child(empty)
		return

	var class_label := _property_label(_selected_node.name + "  (" + str(_selected_node.get_meta("kind", "Part")) + ")")
	class_label.add_theme_color_override("font_color", TEXT)
	_properties_box.add_child(class_label)

	var part := _selected_node
	_add_line_edit_property("Name", part.name, _rename_selected.bind(part))
	_properties_box.add_child(_section_label("Transform"))
	_add_vector3_property("Position", "position", _selected_node.position, -512.0, 512.0, 0.25)
	_add_vector3_property("Rotation", "rotation_degrees", _selected_node.rotation_degrees, -360.0, 360.0, 1.0)
	_add_vector3_property("Scale", "scale", _selected_node.scale, 0.001, 20.0, 0.1)
	_properties_box.add_child(_section_label("Appearance"))

	_color_button = ColorPickerButton.new()
	_color_button.custom_minimum_size = Vector2(0, 30)
	_color_button.color = _get_part_color(_selected_node)
	var picker := _color_button
	picker.picker_created.connect(func(): picker.get_picker().deferred_mode = true)
	picker.color_changed.connect(func(color: Color):
		if part == _selected_node and picker == _color_button:
			_apply_part_color(part, color))
	_properties_box.add_child(_color_button)

	_properties_box.add_child(_section_label("Physics"))
	_add_check_property("Anchored", bool(part.get_meta("anchored", true)), _edit_flag.bind(part, &"anchored"))
	_add_check_property("CanCollide", bool(part.get_meta("can_collide", true)), _edit_flag.bind(part, &"can_collide"))

func _edit_flag(enabled: bool, part: Node3D, field: StringName) -> void:
	if not is_instance_valid(part) or part != _selected_node: return
	var old := bool(part.get_meta(field, true))
	EditHistory.set_flag(part, field, enabled)
	_history.remember("change " + str(field), part, field, old, enabled)

func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	return label

func _property_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", MUTED_TEXT)
	return label

func _add_line_edit_property(label_text: String, value: String, callback: Callable) -> void:
	_properties_box.add_child(_property_label(label_text))
	var edit := LineEdit.new()
	edit.name = "ModelPartName"
	edit.text = value
	edit.custom_minimum_size = Vector2(0, 28)
	edit.text_submitted.connect(callback)
	edit.focus_exited.connect(func():
		if not edit.is_queued_for_deletion():
			callback.call(edit.text))
	_properties_box.add_child(edit)

func _add_vector3_property(label_text: String, property_name: String, value: Vector3, min_value: float, max_value: float, step: float) -> void:
	_properties_box.add_child(_property_label(label_text))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_properties_box.add_child(row)
	for axis_index in range(3):
		var spin := SpinBox.new()
		spin.prefix = AxisTools.NAMES[axis_index]
		spin.get_line_edit().add_theme_color_override("font_color", AxisTools.COLORS[axis_index])
		spin.min_value = min_value
		spin.max_value = max_value
		spin.step = minf(step, 0.001)
		spin.allow_greater = true
		spin.allow_lesser = property_name != "scale"
		spin.custom_minimum_size = Vector2(82, 28)
		spin.value = value[axis_index]
		_property_fields["%s_%d" % [property_name, axis_index]] = spin
		spin.value_changed.connect(_edit_component.bind(_selected_node, property_name, axis_index))
		row.add_child(spin)

func _add_check_property(text: String, enabled: bool, callback: Callable) -> void:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = enabled
	check.add_theme_color_override("font_color", TEXT)
	check.toggled.connect(callback)
	_properties_box.add_child(check)

func _edit_component(value: float, node: Node3D, property: String, axis: int) -> void:
	# A typed coordinate is exact. Do not quantize the other eight fields
	# (or apply pointer snap) when a single value is changed.
	if not is_instance_valid(node) or node != _selected_node or not is_finite(value): return
	var before := EditHistory.pose(node)
	var vector: Vector3 = node.get(property)
	vector[axis] = value
	node.set(property, vector)
	_history.remember("edit " + property, node, &"pose", before, EditHistory.pose(node))
	if _outline != null: _outline.global_transform = node.global_transform

func _apply_part_color(node: Node3D, color: Color) -> void:
	if not is_instance_valid(node) or _get_part_color(node) == color:
		return
	var before := EditHistory.paint(node)
	node.set_meta("bobux_color", Color(color.r, color.g, color.b, color.a))
	var mesh := node.get_node_or_null("Mesh") as MeshInstance3D
	if mesh:
		mesh.set_surface_override_material(0, _create_part_material(color))
	_history.remember("change color", node, &"paint", before, EditHistory.paint(node))

func _get_part_color(node: Node3D) -> Color:
	if node != null and node.has_meta("bobux_color"):
		var meta_color: Variant = node.get_meta("bobux_color")
		return _model_part_color_from_variant(meta_color, Color.WHITE)
	var mesh := node.get_node_or_null("Mesh") as MeshInstance3D
	if mesh == null:
		return Color.WHITE
	var mat := mesh.get_surface_override_material(0) as StandardMaterial3D
	return mat.albedo_color if mat else Color.WHITE

func _model_part_color_from_data(data: Dictionary, fallback: Color = Color.WHITE) -> Color:
	for key in ["color", "Color", "Color3", "Color3uint8", "colour", "albedo", "albedo_color", "modulate"]:
		if data.has(key):
			return _model_part_color_from_variant(data.get(key), fallback)
	for key in ["BrickColor", "BrickColorId", "brick_color"]:
		if data.has(key):
			return RbxlMaterialCache.roblox_brick_color_to_color(data.get(key))
	return fallback

func _model_part_color_from_variant(value: Variant, fallback: Color = Color.WHITE) -> Color:
	if value is Color:
		return value as Color
	if value is String:
		var clean: String = (value as String).strip_edges()
		if clean.begins_with("#"):
			clean = clean.substr(1)
		if clean.length() == 6 or clean.length() == 8:
			return Color.html(clean)
	if value is Array:
		var arr := value as Array
		var r := float(arr[0]) if arr.size() > 0 else fallback.r
		var g := float(arr[1]) if arr.size() > 1 else fallback.g
		var b := float(arr[2]) if arr.size() > 2 else fallback.b
		var a := float(arr[3]) if arr.size() > 3 else fallback.a
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		return Color(r, g, b, a)
	if value is Dictionary:
		var dict := value as Dictionary
		var r := float(dict.get("r", dict.get("R", dict.get("x", dict.get("X", fallback.r)))))
		var g := float(dict.get("g", dict.get("G", dict.get("y", dict.get("Y", fallback.g)))))
		var b := float(dict.get("b", dict.get("B", dict.get("z", dict.get("Z", fallback.b)))))
		var a := float(dict.get("a", dict.get("A", fallback.a)))
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		return Color(r, g, b, a)
	return fallback

func _rename_selected(new_name: String, part: Node3D) -> void:
	# A deferred focus_exited may still belong to the previous selection.
	if not is_instance_valid(part) or part != _selected_node:
		return
	var clean := new_name.strip_edges().validate_node_name()
	var old := part.name
	if clean.is_empty() or clean == str(old):
		var current := _properties_box.get_node_or_null("ModelPartName") as LineEdit
		if current != null: current.text = str(old)
		return
	if _parts_root.has_node(NodePath(clean)):
		_set_status("This name is already in use.")
		_rebuild_properties_panel()
		return
	part.name = clean
	_history.remember("rename part", part, &"name", old, part.name)
	_refresh_explorer()
	_rebuild_properties_panel()

func _duplicate_selected() -> void:
	if _selected_node != null:
		_add_copy(_selected_node, "duplicate")

func _add_copy(source: Node3D, verb: String) -> void:
	var clone := source.duplicate() as Node3D
	if clone == null: return
	clone.name = str(source.name) + "_Copy"
	clone.position += Vector3(_snap_step, 0.0, _snap_step)
	_history.insert(clone, verb + " " + str(source.name))

func _clear_clipboard() -> void:
	if is_instance_valid(_model_clipboard):
		_model_clipboard.free()
	_model_clipboard = null

func _copy_selected() -> void:
	if _selected_node == null:
		return
	_clear_clipboard()
	# Keep the hierarchy (including imported meshes) rather than reconstructing
	# a box from its serialized bounds. Resources are shared, not re-exported.
	_model_clipboard = _selected_node.duplicate() as Node3D
	_set_status("Copied %s." % _selected_node.name)

func _paste_selected() -> void:
	if not is_instance_valid(_model_clipboard) or _parts_root == null:
		_set_status("Clipboard is empty.")
		return
	_add_copy(_model_clipboard, "paste")

func _delete_selected() -> void:
	if _selected_node == null or _selected_node == _parts_root:
		return
	var next_selection: Node3D = null
	for child in _parts_root.get_children():
		if child != _selected_node and child is Node3D:
			next_selection = child
			break
	_history.remove(_selected_node, next_selection)

func _randomize_selected_color() -> void:
	if _selected_node == null:
		return
	_apply_part_color(_selected_node, Color.from_hsv(randf(), 0.62, 0.9))
	_rebuild_properties_panel()

func _toggle_selected_anchored() -> void:
	if _selected_node == null:
		return
	_edit_flag(not bool(_selected_node.get_meta("anchored", true)), _selected_node, &"anchored")
	_rebuild_properties_panel()

func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_camera = mouse_button.pressed
		elif mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if _summary.visible: return
			if mouse_button.pressed:
				_axes.project()
				var handle := _axes.guide.handle_at(mouse_button.position)
				var found := handle != 0 or _pick_part_at_viewport_position(mouse_button.position)
				_drag_transform = _tool_mode != ToolMode.SELECT and _selected_node != null and (found or _source_model_loaded)
				if _drag_transform:
					_drag_start = mouse_button.position
					_drag_origin = _selected_node.transform
					_drag_before = EditHistory.pose(_selected_node)
					_axes.begin_drag(_drag_start, handle)
			else:
				_end_drag()
		elif mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_button.pressed:
			_camera_distance = maxf(6.0, _camera_distance - 1.25)
		elif mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_button.pressed:
			_camera_distance = minf(110.0, _camera_distance + 1.25)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging_camera and motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_camera_yaw -= motion.relative.x * 0.008
			_camera_pitch = clampf(_camera_pitch - motion.relative.y * 0.006, -1.25, -0.08)
		elif _drag_transform and _selected_node != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag_selected(motion.position, motion.shift_pressed)

func _end_drag(cancel := false) -> void:
	if not _drag_transform: return
	_drag_transform = false
	if _selected_node != null and not _drag_before.is_empty():
		if cancel:
			EditHistory.set_pose(_selected_node, _drag_before)
			_refresh_selection_visuals()
		else:
			_history.remember("drag part", _selected_node, &"pose", _drag_before, EditHistory.pose(_selected_node))
		_rebuild_properties_panel()
		_axes.project()
	_drag_before = []

func _drag_selected(point: Vector2, vertical: bool) -> void:
	var delta := point - _drag_start
	if _axes.axis != AxisTools.FREE:
		_axes.drag(_selected_node, _drag_before, point, delta, vertical)
		if _outline != null: _outline.global_transform = _selected_node.global_transform
		_axes.project()
		for key in ["position", "rotation_degrees", "scale"]:
			var v: Vector3 = _selected_node.get(key)
			for i in 3:
				_property_fields["%s_%d" % [key, i]].set_value_no_signal(v[i])
		return
	var basis := _camera.global_basis
	var units := 2.0 * _camera_distance * tan(deg_to_rad(_camera.fov) * 0.5) / maxf(1, _viewport_container.size.y)
	var result := _drag_origin
	match _tool_mode:
		ToolMode.MOVE:
			var move := Vector3.UP * -delta.y if vertical else basis.x * delta.x - basis.y * delta.y
			result.origin = _drag_origin.origin + _snap_vector(move * units)
		ToolMode.ROTATE:
			var angle := snappedf(delta.x * 0.6, 15.0) if _snap_enabled else delta.x * 0.6
			result.basis = _drag_origin.basis.rotated(Vector3.RIGHT if vertical else Vector3.UP, deg_to_rad(angle))
		ToolMode.SCALE:
			var factor := clampf(1.0 + (delta.x - delta.y) / 160.0, 0.1, 10.0)
			result.basis = _drag_origin.basis.scaled(Vector3.ONE * (snappedf(factor, 0.1) if _snap_enabled else factor))
	if result == _drag_origin and not _drag_before.is_empty():
		EditHistory.set_pose(_selected_node, _drag_before)
	else:
		_selected_node.transform = result
	if _outline != null: _outline.global_transform = _selected_node.global_transform

func _focus_camera_on(node: Node3D) -> void:
	if node:
		_camera_target = node.global_position

func _pick_part_at_viewport_position(screen_position: Vector2) -> bool:
	if _camera == null or _subviewport == null:
		return false
	var world := _subviewport.world_3d
	if world == null:
		_set_status("Viewport physics world is still preparing.")
		return false
	var space_state := world.direct_space_state
	if space_state == null:
		_set_status("Viewport physics world is still preparing.")
		return false
	var viewport_size := Vector2(_subviewport.size)
	var container_size := _viewport_container.size if _viewport_container != null else viewport_size
	var pick_position := screen_position
	if container_size.x > 0.0 and container_size.y > 0.0 and viewport_size.x > 0.0 and viewport_size.y > 0.0:
		pick_position = Vector2(screen_position.x * viewport_size.x / container_size.x, screen_position.y * viewport_size.y / container_size.y)
	var origin := _camera.project_ray_origin(pick_position)
	var direction := _camera.project_ray_normal(pick_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 1000.0)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result := space_state.intersect_ray(query)
	if result.is_empty():
		return false
	var collider := result.get("collider") as Node
	while collider != null and collider.get_parent() != _parts_root:
		collider = collider.get_parent()
	if collider is Node3D:
		if collider != _selected_node:
			_select_node(collider as Node3D)
		return true
	return false

func _nudge_selected(offset: Vector3) -> void:
	if _selected_node == null:
		return
	if _axes.axis != AxisTools.FREE:
		_axes.nudge(offset)
		return
	var before := EditHistory.pose(_selected_node)
	match _tool_mode:
		ToolMode.MOVE, ToolMode.SELECT:
			_selected_node.position += _snap_vector(offset)
		ToolMode.ROTATE:
			_selected_node.rotation_degrees += Vector3(offset.z * 15.0, offset.x * 15.0, 0.0)
		ToolMode.SCALE:
			var scale_delta := Vector3(absf(offset.x) + absf(offset.z), absf(offset.y), absf(offset.x) + absf(offset.z))
			if offset.x < 0.0 or offset.z < 0.0 or offset.y < 0.0:
				scale_delta = -scale_delta
			_selected_node.scale = Vector3(
				maxf(0.1, _selected_node.scale.x + scale_delta.x),
				maxf(0.1, _selected_node.scale.y + scale_delta.y),
				maxf(0.1, _selected_node.scale.z + scale_delta.z)
			)
	_history.remember("adjust part", _selected_node, &"pose", before, EditHistory.pose(_selected_node))
	_rebuild_properties_panel()
	_refresh_selection_visuals()
	_set_status("Adjusted %s." % _selected_node.name)

func _is_text_input_focused() -> bool:
	var focus_owner := get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit or focus_owner is SpinBox

func _update_camera_transform() -> void:
	if _camera == null:
		return
	var dir := Vector3(
		sin(_camera_yaw) * cos(_camera_pitch),
		sin(_camera_pitch),
		cos(_camera_yaw) * cos(_camera_pitch)
	)
	_camera.global_position = _camera_target - (dir.normalized() * _camera_distance)
	_camera.look_at(_camera_target, Vector3.UP)

func _snap_vector(value: Vector3) -> Vector3:
	if not _snap_enabled or _snap_step <= 0.0:
		return value
	return Vector3(snappedf(value.x, _snap_step), snappedf(value.y, _snap_step), snappedf(value.z, _snap_step))

func _edit_fingerprint() -> String:
	# Lightweight document state, with no GLB export or path reads.
	var state := [_draft_name.text.strip_edges(), _source_model_path]
	for child in _parts_root.get_children():
		if child is Node3D: state.append(_serialize_part(child))
	return JSON.stringify(state, "", true, true).sha256_text()

func _review_changes(next: Callable) -> void:
	if _saved_state == _edit_fingerprint():
		next.call()
		return
	if is_instance_valid(_review): return
	_review = ConfirmationDialog.new()
	_review.name = "ReviewModelChanges"
	_review.title = "Unsaved model"
	_review.dialog_text = "Save your edits before leaving this model?"
	_review.ok_button_text = "Save draft"
	_review.cancel_button_text = "Cancel"
	_review.add_button("Discard", true, "discard")
	var close := func():
		_review.hide()
		_review.queue_free()
		_review = null
	_review.canceled.connect(close)
	_review.confirmed.connect(func():
		close.call()
		_save_local(false)
		if _saved_state == _edit_fingerprint(): next.call())
	_review.custom_action.connect(func(action: StringName):
		if action == &"discard":
			close.call()
			next.call())
	add_child(_review)
	_review.popup_centered(Vector2i(mini(412, int(size.x) - 24), 168))

func _request_back() -> void:
	_review_changes(func(): back_requested.emit())

func _frame_model() -> void:
	# Review can immediately hand off to Studio, before this deferred call.
	if not is_inside_tree() or not is_instance_valid(_parts_root) or not _parts_root.is_inside_tree(): return
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(_parts_root, meshes)
	if meshes.is_empty() or _camera == null: return
	var bounds := _combined_mesh_bounds_in_node_space(_parts_root, meshes)
	var aspect := _viewport_container.size.x / maxf(1.0, _viewport_container.size.y)
	var angle := atan(tan(deg_to_rad(_camera.fov) * 0.5) * clampf(aspect, 0.2, 1.0))
	_camera_target = _parts_root.to_global(bounds.get_center())
	_camera_distance = clampf(bounds.size.length() * 0.6 / sin(angle), 4.0, 360.0)
	_update_camera_transform()

func mark_draft_saved(result: Dictionary) -> void:
	if not result.get("ok", false):
		_set_status(str(result.get("error", "Draft not saved.")))
		return
	_draft_id = str(result.draft_id)
	_draft_name.text = str(result.name)
	_saved_state = _edit_fingerprint()
	_summary.refresh_status(self)
	_set_status("Saved on this device: " + _draft_name.text)

func _save_copy() -> void:
	_save_local(true)

func _emit_save_draft() -> void:
	_save_local(false)

func _save_local(copy: bool) -> void:
	if _draft_name.text.strip_edges().is_empty():
		_set_status("Enter a name before saving.")
		_draft_name.grab_focus()
		return
	if _parts_root.get_child_count() == 0:
		_set_status("Add at least one part.")
		return
	var model_data := _collect_model_data()
	if not _source_model_loaded and _draft_pivot != null:
		model_data[DRAFT_PIVOT] = _draft_pivot.duplicate(true)
	if _source_model_loaded and str(model_data.canonical_source_model_path).is_empty():
		_set_status("Could not save the mesh. Your earlier draft was not replaced.")
		return
	_intern_saved_mesh(model_data)
	if copy:
		model_data["draft_id"] = ""
		model_data.erase("cloud_model_id")
	elif not _draft_cloud_id.is_empty(): model_data["cloud_model_id"] = _draft_cloud_id
	# Local thumbnails use the existing render texture. No additional game
	# window, cloud requests or scripts are needed to save a model.
	if DisplayServer.get_name() != "headless" and _center.visible:
		var frame := _subviewport.get_texture().get_image()
		if frame != null and not frame.is_empty():
			frame.resize(256, clampi(roundi(256.0 * frame.get_height() / frame.get_width()), 96, 512), Image.INTERPOLATE_BILINEAR)
			model_data["preview_thumbnail"] = "data:image/png;base64," + Marshalls.raw_to_base64(frame.save_png_to_buffer())
	var previous := _draft_id
	save_requested.emit(model_data)
	if copy and previous != _draft_id: _draft_cloud_id = ""

func _intern_saved_mesh(payload: Dictionary) -> void:
	# Only the disposable GLB just exported by this editor may be moved.
	# Two independent draft IDs can safely share an immutable geometry file.
	var dir := DirAccess.open(CANONICAL_MODEL_EXPORT_DIR)
	var staged := str(payload.get("canonical_source_model_path", ""))
	if dir == null or staged.is_empty() or staged != _canonical_source_model_path: return
	if staged != CANONICAL_MODEL_EXPORT_DIR.path_join(staged.get_file()) or dir.is_link(staged.get_file()): return
	var hash := FileAccess.get_sha256(staged)
	if hash.length() != 64: return
	var filename := hash + ".glb"
	var saved := CANONICAL_MODEL_EXPORT_DIR.path_join(filename)
	if saved == staged or dir.is_link(filename): return
	if dir.file_exists(filename):
		if FileAccess.get_sha256(saved) != hash: return
		dir.remove(staged.get_file())
	elif dir.rename(staged.get_file(), filename) != OK:
		return
	_canonical_source_model_path = saved
	payload.canonical_source_model_path = saved
	payload.source_model_path = saved

# The candidate has no World3D yet. Accumulate local transforms rather than
# reading global_transform or accepting the editor's placeholder bounds.
func _has_saved_surface(node: Node, space := Transform3D.IDENTITY) -> bool:
	if node is Node3D:
		if not node.visible: return false
		space = space * node.transform
	if node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() > 0:
		var bounds: AABB = space * node.mesh.get_aabb()
		if bounds.position.is_finite() and bounds.size.is_finite() and bounds.size.length_squared() > 0.0:
			return true
	for child in node.get_children():
		if _has_saved_surface(child, space): return true
	return false

func _reject_draft(problem: String) -> bool:
	draft_error = problem
	_set_status(problem)
	return false

func open_draft(data: Dictionary) -> bool:
	draft_error = ""
	var parts: Array = data.get("parts", []) if data.get("parts") is Array else []
	if parts.is_empty():
		return _reject_draft("This draft has no editable parts.")
	var imported := false
	for part in parts:
		if not part is Dictionary:
			return _reject_draft("Incomplete draft. The original was not changed.")
		if str(part.get("kind", "")).begins_with("Imported"): imported = true
	var source := str(data.get("canonical_source_model_path", ""))
	var baked: Node3D
	var legacy_mesh := false
	if imported:
		# Never re-read a path after checking its digest. Decode the exact
		# captured GLB off-tree and leave unsaved edits alone until it is usable.
		var verified := CanonicalModel.read(source)
		var scene := CanonicalModel.load_mesh(verified)
		if not scene is Node3D or not _has_saved_surface(scene):
			if scene != null: scene.free()
			return _reject_draft(CanonicalModel.DAMAGED)
		legacy_mesh = source.get_file().get_basename().to_lower() != verified.digest
		baked = scene as Node3D
		RbxlMaterialCache.enable_embedded_vertex_colors(baked)
	_clear_parts()
	_part_counter = 0
	_source_model_loaded = imported
	_source_model_path = source if imported else ""
	_canonical_source_model_path = source
	_draft_id = str(data.get("draft_id", ""))
	_source_format = str(data.get("source_format", ""))
	_draft_pivot = null
	var saved_pivot: Variant = data.get(DRAFT_PIVOT)
	if not imported and data.get("source_format") == WorkshopStyle.CAPTURE and saved_pivot is Dictionary and Codec.valid_record(saved_pivot) and Wire.valid(Codec.decode(saved_pivot)):
		_draft_pivot = saved_pivot.duplicate(true)
	_from_selection = _source_format == WorkshopStyle.CAPTURE or bool(data.get("derived_from_selection", false))
	_draft_name.text = str(data.get("name", "Untitled Model"))
	_draft_cloud_id = str(data.get("cloud_model_id", ""))
	if baked != null:
		var wrapper := Node3D.new()
		wrapper.name = "ImportedGroup"
		wrapper.set_meta("kind", "ImportedScene")
		wrapper.set_meta("source_path", source)
		wrapper.add_child(baked)
		_parts_root.add_child(wrapper)
	else:
		for part in parts:
			var node := _create_part_from_data(part)
			node.name = str(part.get("name", "Part")).validate_node_name()
			_parts_root.add_child(node, true)
	_select_node(_parts_root.get_child(0) as Node3D)
	_saved_state = _edit_fingerprint()
	_frame_model.call_deferred()
	if _from_selection and _draft_id.is_empty():
		_saved_state = ""
		_set_status("Editing an independent Studio selection. Save a draft to keep it.")
	elif legacy_mesh:
		_set_status("Opened an older saved mesh as a group. No original checksum is available.")
	else:
		_set_status("Opened saved mesh as a group." if imported else "Opened local draft.")
	return true

func _emit_publish_model() -> void:
	var model_data := _collect_model_data()
	var parts: Array = model_data.get("parts", []) if model_data.get("parts", []) is Array else []
	if parts.is_empty():
		_set_status("Nothing to publish: import a supported model or add parts first.")
		return
	var thumbnail := await _capture_model_preview_data_uri(model_data)
	if not thumbnail.is_empty():
		model_data["preview_thumbnail"] = thumbnail
	publish_requested.emit(model_data)
	_set_status("Preparing model publish...")

func _collect_model_data() -> Dictionary:
	var canonical_source_path := _export_canonical_model_source()
	var effective_source_path := canonical_source_path
	if effective_source_path.is_empty():
		effective_source_path = _source_model_path
	var model_data := {
		"schema": "bobux_model_asset_v2",
		"draft_id": _draft_id,
		"name": _draft_name.text.strip_edges(),
		"created_at": Time.get_datetime_string_from_system(true),
		"source_model_path": effective_source_path,
		"canonical_source_model_path": canonical_source_path,
		"canonical_transform_baked": not canonical_source_path.is_empty(),
		"original_source_model_path": _source_model_path,
		"source_model_loaded": _source_model_loaded,
		"source_model_transform": _collect_source_model_transform(),
		"parts": _serialize_parts()
	}
	if not _source_format.is_empty(): model_data["source_format"] = _source_format
	if _from_selection and _source_format.is_empty(): model_data["derived_from_selection"] = true
	return model_data

func _export_canonical_model_source() -> String:
	if _parts_root == null or not is_instance_valid(_parts_root):
		return ""
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(_parts_root, meshes)
	if meshes.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CANONICAL_MODEL_EXPORT_DIR))
	var source_key := _source_model_path
	if source_key.is_empty():
		source_key = "created_model"
	var export_name := "%s_%s.glb" % [source_key.md5_text(), Crypto.new().generate_random_bytes(12).hex_encode()]
	var export_path := CANONICAL_MODEL_EXPORT_DIR.path_join(export_name)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var append_error := document.append_from_scene(_parts_root, state)
	if append_error != OK:
		push_warning("[ModelEditor] Could not prepare canonical GLB: %s" % error_string(append_error))
		return ""
	var write_error := document.write_to_filesystem(state, export_path)
	if write_error != OK or not FileAccess.file_exists(export_path):
		push_warning("[ModelEditor] Could not write canonical GLB: %s" % error_string(write_error))
		return ""
	_canonical_source_model_path = export_path
	return export_path

func _collect_source_model_transform() -> Dictionary:
	if _parts_root == null:
		return {}
	for child in _parts_root.get_children():
		if child is Node3D and str(child.get_meta("kind", "")) in ["ImportedScene", "ImportedMesh"]:
			var source_root := child as Node3D
			return {
				"position": [source_root.position.x, source_root.position.y, source_root.position.z],
				"rotation_degrees": [source_root.rotation_degrees.x, source_root.rotation_degrees.y, source_root.rotation_degrees.z],
				"scale": [source_root.scale.x, source_root.scale.y, source_root.scale.z],
			}
	return {}

func _serialize_parts() -> Array:
	var parts: Array = []
	if _parts_root == null:
		return parts
	for child in _parts_root.get_children():
		if not (child is Node3D):
			continue
		var node := child as Node3D
		var imported_parts := _serialize_imported_scene_parts(node)
		if not imported_parts.is_empty():
			parts.append_array(imported_parts)
			continue
		parts.append(_serialize_part(node))
	return parts

func _serialize_imported_scene_parts(root: Node3D) -> Array:
	var kind := str(root.get_meta("kind", ""))
	if kind != "ImportedScene" and kind != "ImportedMesh":
		return []
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(root, meshes)
	if meshes.is_empty():
		return []
	var space_root: Node3D = _parts_root if _parts_root != null else root
	var combined_bounds := _combined_mesh_bounds_in_node_space(space_root, meshes)
	var center := combined_bounds.get_center()
	var result: Array = []
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var mesh_bounds := _mesh_bounds_in_node_space(space_root, mesh_instance)
		if mesh_bounds.size.length_squared() <= 0.0001:
			continue
		var mesh_center := mesh_bounds.get_center()
		var part_size := Vector3(
			maxf(mesh_bounds.size.x, 0.12),
			maxf(mesh_bounds.size.y, 0.12),
			maxf(mesh_bounds.size.z, 0.12)
		)
		result.append({
			"name": mesh_instance.name,
			"kind": "ImportedMeshPart",
			"source_kind": kind,
			"position": [mesh_center.x - center.x, mesh_center.y - center.y, mesh_center.z - center.z],
			"rotation_degrees": [0.0, 0.0, 0.0],
			"scale": [part_size.x, part_size.y, part_size.z],
			"color": _get_mesh_instance_color(mesh_instance).to_html(false),
			"surface_materials": _serialize_mesh_surface_materials(mesh_instance),
			"anchored": true,
			"can_collide": true
		})
	return result

func _serialize_mesh_surface_materials(mesh_instance: MeshInstance3D) -> Array:
	var result: Array = []
	if mesh_instance == null or mesh_instance.mesh == null:
		return result
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var material := mesh_instance.get_active_material(surface_index)
		if not (material is BaseMaterial3D):
			continue
		var base := material as BaseMaterial3D
		var entry := {
			"surface": surface_index,
			"color": base.albedo_color.to_html(false),
			"metallic": base.metallic,
			"roughness": base.roughness,
			"vertex_color_use_as_albedo": base.vertex_color_use_as_albedo,
			"emission_enabled": base.emission_enabled,
			"emission": base.emission.to_html(false)
		}
		result.append(entry)
	return result

func _collect_mesh_instances(node: Node, meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child, meshes)

func _combined_mesh_center(root: Node3D, meshes: Array[MeshInstance3D]) -> Vector3:
	return _combined_mesh_bounds_in_node_space(root, meshes).get_center()

func _combined_mesh_bounds_in_node_space(space_root: Node3D, meshes: Array[MeshInstance3D]) -> AABB:
	var has_bounds := false
	var combined := AABB()
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var mesh_bounds := _mesh_bounds_in_node_space(space_root, mesh_instance)
		if mesh_bounds.size.length_squared() <= 0.0001:
			continue
		combined = mesh_bounds if not has_bounds else combined.merge(mesh_bounds)
		has_bounds = true
	return combined if has_bounds else AABB(Vector3.ZERO, Vector3.ONE)

func _mesh_bounds_in_node_space(space_root: Node3D, mesh_instance: MeshInstance3D) -> AABB:
	if space_root == null or mesh_instance == null or mesh_instance.mesh == null:
		return AABB()
	var local_aabb := mesh_instance.mesh.get_aabb()
	var min_corner := local_aabb.position
	var max_corner := local_aabb.position + local_aabb.size
	var to_space := space_root.global_transform.affine_inverse() * mesh_instance.global_transform
	var points := [
		Vector3(min_corner.x, min_corner.y, min_corner.z),
		Vector3(max_corner.x, min_corner.y, min_corner.z),
		Vector3(min_corner.x, max_corner.y, min_corner.z),
		Vector3(max_corner.x, max_corner.y, min_corner.z),
		Vector3(min_corner.x, min_corner.y, max_corner.z),
		Vector3(max_corner.x, min_corner.y, max_corner.z),
		Vector3(min_corner.x, max_corner.y, max_corner.z),
		Vector3(max_corner.x, max_corner.y, max_corner.z)
	]
	var bounds := AABB()
	var has_point := false
	for local_point in points:
		var space_point: Vector3 = to_space * local_point
		bounds = AABB(space_point, Vector3.ZERO) if not has_point else bounds.expand(space_point)
		has_point = true
	return bounds if has_point else AABB()

func _get_mesh_instance_color(mesh_instance: MeshInstance3D) -> Color:
	var mesh_material := mesh_instance.get_active_material(0)
	if mesh_material is BaseMaterial3D:
		return (mesh_material as BaseMaterial3D).albedo_color
	return Color(0.82, 0.82, 0.82, 1.0)

func _capture_model_preview_data_uri(model_data: Dictionary = {}) -> String:
	if model_data.is_empty(): model_data = _collect_model_data()
	var renderer := load("res://scripts/lobby/catalog_thumbnail_renderer.gd").new() as Node
	add_child(renderer)
	var texture: Texture2D = await renderer.render_item({"category": "model", "data": model_data}, true)
	renderer.queue_free()
	if texture == null: return ""
	var bytes := texture.get_image().save_png_to_buffer()
	return "data:image/png;base64,%s" % Marshalls.raw_to_base64(bytes) if not bytes.is_empty() else ""

func _serialize_part(node: Node3D) -> Dictionary:
	var precise := _get_part_color(node)
	return {
		"name": node.name,
		"kind": str(node.get_meta("kind", "Block")),
		"position": [node.position.x, node.position.y, node.position.z],
		"rotation_degrees": [node.rotation_degrees.x, node.rotation_degrees.y, node.rotation_degrees.z],
		"scale": [node.scale.x, node.scale.y, node.scale.z],
		"color": precise.to_html(false),
		"editor_color": [precise.r, precise.g, precise.b, precise.a],
		"anchored": bool(node.get_meta("anchored", true)),
		"can_collide": bool(node.get_meta("can_collide", true))
	}

func _create_part_from_data(data: Dictionary, offset: Vector3 = Vector3.ZERO) -> Node3D:
	var kind := str(data.get("kind", "Block"))
	_part_counter += 1
	var part := StaticBody3D.new()
	part.name = "%s_Copy%d" % [str(data.get("name", kind)).strip_edges(), _part_counter]
	part.set_meta("kind", kind)
	part.set_meta("anchored", bool(data.get("anchored", true)))
	part.set_meta("can_collide", bool(data.get("can_collide", true)))
	var color := _model_part_color_from_data(data, Color.WHITE)
	if data.has("editor_color"):
		color = preload("res://scripts/creation_hub/creator_drafts.gd").primitive_color(data)
	part.set_meta("bobux_color", color)
	part.position = _array_to_vector3(data.get("position", []), Vector3.ZERO) + offset
	part.rotation_degrees = _array_to_vector3(data.get("rotation_degrees", []), Vector3.ZERO)
	part.scale = _array_to_vector3(data.get("scale", []), Vector3.ONE)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = _create_mesh_for_kind(kind)
	mesh_instance.set_surface_override_material(0, _create_part_material(color))
	part.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = _create_shape_for_kind(kind)
	collision.disabled = not bool(data.get("can_collide", true))
	part.add_child(collision)
	return part

func _array_to_vector3(value: Variant, fallback: Vector3) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float((value as Array)[0]), float((value as Array)[1]), float((value as Array)[2]))
	return fallback

func _set_status(text: String) -> void:
	if _status_label:
		_status_label.text = text
		_status_label.tooltip_text = text

func _flat_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	return style

func _dark_button_style() -> StyleBoxFlat:
	return _button_style(Color(0.18, 0.18, 0.18), Color(0.26, 0.26, 0.26))

func _button_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style
