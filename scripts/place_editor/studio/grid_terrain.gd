extends "res://scripts/place_editor/studio/controller.gd"

const GridGuide := preload("res://addons/roblox_studio/studio_grid_guide.gd")
const STEP_CHOICES := [2, 4, 16, 0]
const STEP_BASE := 3100
var _display_studs := 4

func install_grid_menu(parent: PopupMenu) -> void:
	var menu := PopupMenu.new()
	menu.name = "GridOptions"
	host._style_studio_popup(menu)
	menu.hide_on_checkable_item_selection = false
	menu.add_check_item(host.tr("Show Grid") + "    Alt+G", 302)
	menu.add_separator()
	for value in STEP_CHOICES:
		var caption: String = host.tr("%d Studs") % value if value != 0 else host.tr("Match Move snap")
		menu.add_radio_check_item(caption, STEP_BASE + value)
	menu.about_to_popup.connect(_sync_grid_menu.bind(menu))
	menu.id_pressed.connect(_choose_grid_option.bind(menu))
	parent.add_submenu_node_item(host.tr("Show Grid"), menu, 302)
	parent.set_item_as_checkable(parent.get_item_index(302), true)
	parent.set_item_checked(parent.get_item_index(302), host.show_grid_enabled)
	_sync_grid_menu(menu)

func _sync_grid_menu(menu: PopupMenu) -> void:
	menu.set_item_checked(menu.get_item_index(302), host.show_grid_enabled)
	for value in STEP_CHOICES:
		var index := menu.get_item_index(STEP_BASE + value)
		menu.set_item_disabled(index, not host.show_grid_enabled)
		menu.set_item_checked(index, host.show_grid_enabled and _display_studs == value)

func _choose_grid_option(id: int, menu: PopupMenu) -> void:
	if host._is_studio_editing_locked(false) or host.is_restoring_history: return
	if id == 302:
		host._on_studio_menu_action(302, "View")
	elif host.show_grid_enabled and (id - STEP_BASE) in STEP_CHOICES:
		_display_studs = id - STEP_BASE
		_ensure_studio_grid()
	_sync_grid_menu(menu)

func _toggle_grid_visibility(visible: bool) -> void:
	host.show_grid_enabled = visible
	if visible:
		_ensure_studio_grid()
	elif is_instance_valid(host.studio_grid_root):
		host.studio_grid_root.visible = false

func _rebuild_studio_grid() -> void:
	# The configured grid remains visible while Shift temporarily bypasses
	# movement snapping. Rebuild only when the size or place scale changes.
	_ensure_studio_grid()

func _toggle_collision_preview(enabled: bool) -> void:
	for part: Node3D in host._get_editor_parts():
		var collision_body := part.get_node_or_null(State.COLLISION_BODY_NAME)
		if collision_body is Node3D:
			(collision_body as Node3D).visible = enabled
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Collider preview %s" % ("enabled" if enabled else "disabled")

func _ensure_studio_grid() -> void:
	if host.placement_parent == null or host.placement_parent.get_parent() == null:
		return
	var studs: float = host.snap_step_spin.value if is_instance_valid(host.snap_step_spin) else State.MOVE_GRID_SNAP
	if _display_studs > 0: studs = float(_display_studs)
	var step: float = maxf(0.001, studs * float(host._get_workspace_stud_scale()))
	if not is_instance_valid(host.studio_grid_root):
		host.studio_grid_root = GridGuide.create(step)
		host.placement_parent.get_parent().add_child(host.studio_grid_root)
	elif not is_equal_approx(float(host.studio_grid_root.get_meta("step", 0.0)), step):
		GridGuide.set_step(host.studio_grid_root as MeshInstance3D, step)
	host.studio_grid_root.visible = host.show_grid_enabled

func _build_terrain_tab() -> void:
	var terrain := VBoxContainer.new()
	terrain.name = "Terrain"
	terrain.add_theme_constant_override("separation", 8)
	host.left_panel.add_child(terrain)
	var heading := Label.new()
	heading.text = "Terrain"
	heading.add_theme_font_size_override("font_size", 18)
	terrain.add_child(heading)
	var description := Label.new()
	description.text = "Build voxel ground, paint materials, and sculpt hills in the viewport."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", Color("#697586"))
	terrain.add_child(description)
	var open_editor := Button.new()
	open_editor.text = "Open Terrain Editor"
	open_editor.pressed.connect(host._open_terrain_panel_popup)
	terrain.add_child(open_editor)
	var dimensions := GridContainer.new()
	dimensions.columns = 2
	dimensions.add_theme_constant_override("h_separation", 8)
	dimensions.add_theme_constant_override("v_separation", 4)
	terrain.add_child(dimensions)
	var width_spin := SpinBox.new()
	var depth_spin := SpinBox.new()
	var height_spin := SpinBox.new()
	for spec in [["Width", width_spin, 8, 64, 32], ["Depth", depth_spin, 8, 64, 32], ["Max height", height_spin, 1, 16, 10]]:
		var caption := Label.new()
		caption.text = str(spec[0])
		dimensions.add_child(caption)
		var spin: SpinBox = spec[1]
		spin.min_value = float(spec[2])
		spin.max_value = float(spec[3])
		spin.step = 1
		spin.value = float(spec[4])
		dimensions.add_child(spin)
	var presets := GridContainer.new()
	presets.columns = 2
	presets.add_theme_constant_override("h_separation", 6)
	presets.add_theme_constant_override("v_separation", 6)
	terrain.add_child(presets)
	for preset in [["Flat", "flat"], ["Hills", "hills"], ["Islands", "islands"]]:
		var button := Button.new()
		button.text = str(preset[0])
		button.pressed.connect(func() -> void:
			if host.roblox_terrain_editor == null:
				host.roblox_terrain_editor = State.RobloxTerrainEditorClass.new()
			host.roblox_terrain_editor.prepare(host, host.placement_parent)
			var seed := randi_range(1, 999999)
			host.roblox_terrain_editor.generate(str(preset[1]), int(width_spin.value), int(depth_spin.value), int(height_spin.value), seed)
		)
		presets.add_child(button)
	var hint := Label.new()
	hint.text = "Use the editor to choose Grass, Ground, Rock, Sand, Snow, Water, Mud, or Concrete and paint directly on the map."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#697586"))
	terrain.add_child(hint)
