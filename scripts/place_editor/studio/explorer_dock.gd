extends "res://scripts/place_editor/studio/controller.gd"

const Services := preload("res://scripts/place_editor/studio/explorer_services.gd")
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Properties := preload("res://addons/roblox_studio/studio_property_commands.gd")
const ExportOBJ := preload("res://addons/roblox_studio/studio_explorer_obj.gd")
var _insert_button: Button
var _marquee: Control
var _shift_arrow := false

func _build_explorer_dock() -> PanelContainer:
	var explorer_container := PanelContainer.new()
	explorer_container.name = "ExplorerPanel"
	explorer_container.custom_minimum_size = Vector2(286, 0)
	explorer_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	explorer_container.add_theme_stylebox_override("panel", host._studio_panel_style(Color.WHITE, Color("#C9CDD2"), 1))
	var explorer_vbox := VBoxContainer.new()
	explorer_vbox.add_theme_constant_override("separation", 0)
	explorer_container.add_child(explorer_vbox)
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 23)
	header.add_theme_constant_override("separation", 4)
	explorer_vbox.add_child(header)
	var explorer_title := Label.new()
	explorer_title.text = "Explorer"
	explorer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	explorer_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	explorer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	explorer_title.add_theme_font_size_override("font_size", 12)
	explorer_title.add_theme_color_override("font_color", Color("#333333"))
	header.add_child(explorer_title)
	host._add_dock_float_button(header, "explorer")
	var close_btn: Button = host._create_studio_icon_button("Close", "Close Explorer", Vector2(26, 24))
	close_btn.pressed.connect(host._set_tool_window_visible.bind("explorer", false))
	header.add_child(close_btn)
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 2)
	explorer_vbox.add_child(search_row)
	host.explorer_search_edit = LineEdit.new()
	host.explorer_search_edit.placeholder_text = "Search (Ctrl+Shift+X)"
	host.explorer_search_edit.clear_button_enabled = true
	host.explorer_search_edit.custom_minimum_size = Vector2(0, 21)
	host.explorer_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.explorer_search_edit.add_theme_font_size_override("font_size", 11)
	host.explorer_search_edit.add_theme_color_override("font_color", Color("#333333"))
	host.explorer_search_edit.add_theme_color_override("font_placeholder_color", Color("#646973"))
	for state in ["normal", "focus"]:
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color("#F0F1F4") if state == "normal" else Color.WHITE
		pill.set_corner_radius_all(10)
		pill.set_border_width_all(1)
		pill.border_color = Color("#E5E7EB") if state == "normal" else Color("#2979DB")
		pill.content_margin_left = 9
		pill.content_margin_right = 7
		pill.content_margin_top = 2
		pill.content_margin_bottom = 2
		host.explorer_search_edit.add_theme_stylebox_override(state, pill)
	host.explorer_search_edit.text_changed.connect(host._on_explorer_search_changed)
	search_row.add_child(host.explorer_search_edit)
	var options_btn: Button = host._create_studio_icon_button("More", "Explorer options", Vector2(30, 24))
	options_btn.name = "ExplorerOptions"
	options_btn.pressed.connect(_show_explorer_options_menu.bind(options_btn))
	search_row.add_child(options_btn)
	host.explorer_tree = Tree.new()
	host.explorer_tree.name = "ExplorerTree"
	host.explorer_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.explorer_tree.allow_reselect = true
	host.explorer_tree.allow_rmb_select = true
	host.explorer_tree.select_mode = Tree.SELECT_MULTI
	host.explorer_tree.hide_folding = false
	host.explorer_tree.drop_mode_flags = Tree.DROP_MODE_ON_ITEM
	host.explorer_tree.enable_drag_unfolding = false
	host.explorer_tree.set_drag_forwarding(_explorer_get_drag_data, _explorer_can_drop_data, _explorer_drop_data)
	host.explorer_tree.add_theme_font_size_override("font_size", 12)
	host.explorer_tree.add_theme_color_override("font_color", Color("#222222"))
	host.explorer_tree.add_theme_color_override("font_selected_color", Color.WHITE)
	host.explorer_tree.add_theme_color_override("guide_color", Color("#D3D6DA"))
	host.explorer_tree.add_theme_constant_override("draw_guides", 0)
	host.explorer_tree.add_theme_constant_override("draw_relationship_lines", 0)
	host.explorer_tree.add_theme_color_override("drop_position_color", Color("#1874D1"))
	host.explorer_tree.add_theme_stylebox_override("panel", host._studio_panel_style(Color.WHITE, Color("#D7DADF"), 1))
	host.explorer_tree.add_theme_stylebox_override("selected", host._studio_panel_style(Color("#4D88F7"), Color("#4D88F7"), 0, 3))
	host.explorer_tree.add_theme_stylebox_override("selected_focus", host._studio_panel_style(Color("#4D88F7"), Color("#4D88F7"), 0, 3))
	host.explorer_tree.add_theme_stylebox_override("hovered_selected", host._studio_panel_style(Color("#4D88F7"), Color("#4D88F7"), 0, 3))
	host.explorer_tree.add_theme_stylebox_override("hovered_selected_focus", host._studio_panel_style(Color("#4D88F7"), Color("#4D88F7"), 0, 3))
	host.explorer_tree.add_theme_color_override("font_hovered_selected_color", Color.WHITE)
	host.explorer_tree.add_theme_color_override("font_hovered_color", Color("#222222"))
	host.explorer_tree.add_theme_constant_override("outline_size",0)
	host.explorer_tree.add_theme_stylebox_override("hovered", host._studio_panel_style(Color("#E9F2FF"), Color("#E9F2FF"), 0, 3))
	host.explorer_tree.add_theme_stylebox_override("hovered_dimmed", host._studio_panel_style(Color("#F3F7FC"), Color("#F3F7FC"), 0, 3))
	host.explorer_tree.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	host.explorer_tree.add_theme_stylebox_override("button_pressed", host._studio_panel_style(Color("#DCEBFA"), Color("#B8D5F0"), 1, 3))
	host.explorer_tree.add_theme_stylebox_override("button_hover", host._studio_panel_style(Color("#EDF5FD"), Color("#D1E4F5"), 1, 3))
	host.explorer_tree.add_theme_stylebox_override("button_normal", StyleBoxEmpty.new())
	# Tree depth must remain visually obvious in a narrow dock. Two pixels made
	# Workspace children look like top-level services even though the DataModel
	# hierarchy was correct.
	host.explorer_tree.add_theme_constant_override("item_margin", 14)
	host.explorer_tree.add_theme_constant_override("v_separation", 0)
	host.explorer_tree.add_theme_constant_override("icon_max_width", 20)
	host.explorer_tree.multi_selected.connect(func(_item, _column, _selected): host._on_explorer_item_selected())
	host.explorer_tree.item_collapsed.connect(func(item):
		if not host.syncing_explorer_selection and host.roblox_explorer != null:
			if _shift_arrow:
				_shift_arrow = false
				_set_tree_item_collapsed_recursive(item, item.collapsed)
				return
			host.roblox_explorer.remember_collapse(item)
			if not item.collapsed: host._sync_explorer_selection())
	host.explorer_tree.item_mouse_selected.connect(_on_explorer_item_mouse_selected)
	host.explorer_tree.empty_clicked.connect(_on_empty_space_clicked)
	host.explorer_tree.item_activated.connect(_on_explorer_item_double_clicked)
	host.explorer_tree.button_clicked.connect(_on_explorer_tree_button_clicked)
	host.explorer_tree.gui_input.connect(_on_explorer_tree_gui_input)
	host.explorer_tree.mouse_exited.connect(_on_explorer_tree_mouse_exited)
	explorer_vbox.add_child(host.explorer_tree)
	_insert_button = preload("res://scripts/place_editor/studio/explorer_insert_button.gd").new()
	_insert_button.install(host)
	_marquee = preload("res://addons/roblox_studio/studio_explorer_marquee.gd").new()
	_marquee.install(host)
	return explorer_container

func _on_empty_space_clicked(position: Vector2, button: int) -> void:
	if button != MOUSE_BUTTON_RIGHT: return
	var menu := PopupMenu.new()
	menu.name = "ExplorerBackgroundMenu"
	_style_explorer_popup(menu)
	host.add_child(menu)
	menu.popup_hide.connect(menu.queue_free)
	menu.add_item("Show Services...", 5)
	menu.add_separator()
	menu.add_item("Expand All", 1)
	menu.add_item("Collapse All", 2)
	menu.add_item("Refresh", 3)
	menu.id_pressed.connect(func(id: int):
		match id:
			5: Services.open(host)
			1, 2: _set_explorer_collapsed_recursive(id == 2)
			3: host._refresh_explorer()
	)
	menu.position = Vector2i(host.explorer_tree.global_position + position)
	menu.popup()

func _show_explorer_options_menu(source_button: Button) -> void:
	var menu := PopupMenu.new()
	_style_explorer_popup(menu)
	menu.name = "ExplorerOptionsMenu"
	menu.popup_hide.connect(menu.queue_free)
	menu.add_item("Show Services...", 5)
	menu.add_check_item("Expand hierarchy when selecting", 10)
	menu.set_item_checked(menu.get_item_index(10),host.roblox_explorer.expand_hierarchy_when_selecting)
	menu.add_check_item("Increment names for new instances", 11)
	menu.set_item_checked(menu.get_item_index(11), host.roblox_explorer.increment_names_for_new_instances)
	menu.add_separator()
	menu.add_item("Expand all", 1)
	menu.add_item("Collapse all", 2)
	menu.add_separator()
	menu.add_item("Refresh", 3)
	menu.add_item("Insert Object", 4)
	menu.id_pressed.connect(func(id: int) -> void:
		match id:
			1:
				_set_explorer_collapsed_recursive(false)
			2:
				_set_explorer_collapsed_recursive(true)
			3:
				host._refresh_explorer()
			4:
				host._open_insert_object_dialog()
			5:
				Services.open(host)
			10:
				host.roblox_explorer.expand_hierarchy_when_selecting = not host.roblox_explorer.expand_hierarchy_when_selecting
				if host.roblox_explorer.expand_hierarchy_when_selecting:
					host.roblox_explorer.request_reveal(host.editor_selection.get_nodes())
					host._sync_explorer_selection()
				if is_instance_valid(host.studio_layout_state): host.studio_layout_state.changed()
			11:
				host.roblox_explorer.increment_names_for_new_instances = not host.roblox_explorer.increment_names_for_new_instances
				if is_instance_valid(host.studio_layout_state): host.studio_layout_state.changed()
	)
	host.add_child(menu)
	var popup_position := source_button.global_position + Vector2(0, source_button.size.y)
	menu.position = Vector2i(roundi(popup_position.x), roundi(popup_position.y))
	menu.popup()

func _set_explorer_collapsed_recursive(collapsed: bool) -> void:
	if host.explorer_tree == null:
		return
	var root_item := host.explorer_tree.get_root()
	if root_item == null:
		return
	if collapsed and host.roblox_data_model_ready and host.roblox_explorer != null:
		host.roblox_explorer.forget_expanded_branches()
	_set_tree_item_collapsed_recursive(root_item, collapsed)

func _set_tree_item_collapsed_recursive(item: TreeItem, collapsed: bool) -> void:
	# Leave the hidden root expanded or Collapse All also hides the services.
	# Suppress selection synchronization during traversal; running it once per
	# folder repeatedly reopens ancestors and is quadratic on large imports.
	var was_syncing := host.syncing_explorer_selection
	host.syncing_explorer_selection = true
	var pending: Array[TreeItem] = [item]
	while not pending.is_empty():
		var current: TreeItem = pending.pop_back()
		if current == host.explorer_tree.get_root():
			current.collapsed = false
		else:
			current.collapsed = collapsed
			if host.roblox_data_model_ready and host.roblox_explorer != null:
				host.roblox_explorer.remember_collapse(current)
		for child in current.get_children():
			if child.get_metadata(0) is int or child.get_metadata(0) is String:
				pending.append(child)
	host.syncing_explorer_selection = was_syncing
	if not was_syncing: host._sync_explorer_selection()

# Use direct logical Instance edges, not the Tree's lazy placeholder rows.
# The displayed search can hide siblings; never select those off-screen.
func _hierarchy_targets(anchor: Node, children: bool, first_only := false) -> Array[Node]:
	var result: Array[Node] = []
	var explorer := host.roblox_explorer
	if not host.roblox_data_model_ready or explorer == null or not is_instance_valid(anchor) \
			or host._is_studio_editing_locked(false) or host.is_restoring_history:
		return result
	var selected := host.editor_selection.get_nodes()
	if not selected.has(anchor): return result
	var seen := {}
	for source: Node in selected:
		if not host.is_ancestor_of(source): continue
		# A selection can outlive a hidden service or a changed filter.
		if explorer._displaying_search_results:
			if explorer.find_item_for_node(host.explorer_tree, source) == null: continue
		else:
			var service: Node = source
			var owner_node := Names.parent(service)
			while owner_node != null and owner_node != host.data_model:
				service = owner_node
				owner_node = Names.parent(service)
			if owner_node == null or not explorer.shows_service(str(service.get_meta("roblox_class", service.name))): continue
		var relatives: Array = Names.children(source) if children else [Names.parent(source)]
		for target: Node in relatives:
			if target == null or target == host.data_model or target.is_queued_for_deletion() or seen.has(target): continue
			if not host.is_ancestor_of(target) or not explorer._is_visible_tree_child(target): continue
			if explorer._displaying_search_results and explorer.find_item_for_node(host.explorer_tree, target) == null: continue
			seen[target] = true
			result.append(target)
			if first_only: return result
	return result

func _add_hierarchy_menu(item: TreeItem, node: Node) -> void:
	var can_fold := item.get_first_child() != null
	var live := host.roblox_data_model_ready and host.roblox_explorer != null
	if not can_fold and not live: return
	var hierarchy := PopupMenu.new()
	hierarchy.name = "ExplorerBranch"
	_style_explorer_popup(hierarchy)
	if can_fold:
		hierarchy.add_item("Expand All", 1)
		hierarchy.add_item("Collapse All", 2)
	if live:
		if can_fold: hierarchy.add_separator()
		hierarchy.add_item("Select Children", 3)
		hierarchy.add_item("Select Parent(s)", 4)
		# Defer scanning large Workspace branches until the submenu is opened.
		hierarchy.about_to_popup.connect(func():
			for action in [3, 4]:
				var disabled := not is_instance_valid(node) or _hierarchy_targets(node, action == 3, true).is_empty()
				hierarchy.set_item_disabled(hierarchy.get_item_index(action), disabled))
	hierarchy.id_pressed.connect(func(action: int):
		if not is_instance_valid(node) or not host.is_ancestor_of(node): return
		match action:
			1, 2:
				var branch: TreeItem = host.roblox_explorer.find_item_for_node(host.explorer_tree, node)
				if is_instance_valid(branch): _set_tree_item_collapsed_recursive(branch, action == 2)
			3, 4:
				var targets := _hierarchy_targets(node, action == 3)
				if not targets.is_empty(): host._set_editor_selection(targets)
	)
	host.explorer_popup.add_child(hierarchy)
	host.explorer_popup.add_submenu_item("Hierarchy", hierarchy.name, 13)

# Explicit original-location paste is an entry point to the existing 215
# command, which already restores the world snapshot under each chosen parent.
func _add_paste_options(node: Node) -> void:
	var options := PopupMenu.new()
	options.name = "ExplorerPasteOptions"
	_style_explorer_popup(options)
	options.add_item("Paste Into At Original Location", 215)
	var available := func() -> bool:
		if not is_instance_valid(node) or not host.is_ancestor_of(node) or not host.editor_selection.get_nodes().has(node): return false
		# Never offer a world-space promise for GUI or other non-3D entries.
		for entry in host.block_clipboard:
			if not entry is Dictionary or not entry.get("source") is Node3D or not entry.get("world") is Transform3D: return false
		return preload("res://addons/roblox_studio/studio_command_state.gd").evaluate(host, 215).enabled
	options.set_item_disabled(0, not available.call())
	options.about_to_popup.connect(func(): options.set_item_disabled(0, not available.call()))
	options.id_pressed.connect(func(action: int):
		if action == 215 and available.call(): host._on_studio_menu_action(action, "Explorer"))
	host.explorer_popup.add_submenu_node_item("Paste Options", options, 14)

func _add_export_options(node: Node) -> void:
	if not ExportOBJ.accepts(host, node): return
	var menu := PopupMenu.new()
	menu.name = "ExplorerSaveExport"
	_style_explorer_popup(menu)
	menu.add_item("Export as Obj", 1)
	menu.set_item_tooltip(0, ExportOBJ.HINT)
	menu.set_item_disabled(0, not ExportOBJ.available(host, node))
	menu.about_to_popup.connect(func(): menu.set_item_disabled(0, not is_instance_valid(node) or not ExportOBJ.available(host, node)))
	menu.id_pressed.connect(func(id: int):
		if id == 1 and is_instance_valid(node): ExportOBJ.choose(host, node))
	host.explorer_popup.add_submenu_node_item("Save / Export", menu, 15)

func _show_explorer_context_menu(item: TreeItem, pos: Vector2) -> void:
	if is_instance_valid(host.explorer_popup):
		host.explorer_popup.queue_free()
	host.explorer_popup = PopupMenu.new()
	_style_explorer_popup(host.explorer_popup)
	host.add_child(host.explorer_popup)
	var metadata: Variant = item.get_metadata(0)
	var node: Node = null
	if metadata is int:
		node = instance_from_id(int(metadata))
	elif metadata is String and host.data_model != null and host.data_model.has_method("get_service"):
		var resolved: Variant = host.data_model.call("get_service", str(metadata))
		if resolved is Node:
			node = resolved as Node
	if node == null or not is_instance_valid(node):
		return
	var is_service := bool(node.get_meta("is_roblox_service", false))
	if not host.editor_selection.get_nodes().has(node):
		host._set_editor_selection([node])
	var is_script := node.is_in_group("bobux_scripts")
	host.explorer_popup.add_item("Properties", 1)
	if is_script:
		host.explorer_popup.add_item("Open Script", 2)
	host.explorer_popup.add_separator()
	host.explorer_popup.add_item("Insert Object...", 3)
	host.explorer_popup.add_item("Add Script", 4)
	_add_hierarchy_menu(item, node)
	host.explorer_popup.add_separator()
	if is_service:
		host.explorer_popup.add_item("Hide Service in Explorer", 6)
	host.explorer_popup.add_item("Show Services...", 5)
	host.explorer_popup.add_separator()
	if not is_service:
		host.explorer_popup.add_item("Cut (Ctrl+X)", 203)
		host.explorer_popup.add_item("Copy (Ctrl+C)", 204)
	host.explorer_popup.add_item("Paste Into (Ctrl+Shift+V)", 215)
	_add_paste_options(node)
	if not is_service:
		if State.StudioGroups.Frames.is_gui_selection(host):
			host.explorer_popup.add_item("Group as Frame (Ctrl+G)", 209)
		elif not State.StudioGroups.group_targets(host).is_empty():
			host.explorer_popup.add_item("Group as Model (Ctrl+G)", 209)
		if not State.StudioGroups.folder_targets(host).is_empty():
			host.explorer_popup.add_item("Group as Folder (Ctrl+Alt+G)", 219)
		if not State.StudioGroups.ungroup_targets(host).is_empty() or State.StudioGroups.Frames.ungroup_target(host) != null:
			host.explorer_popup.add_item("Ungroup (Ctrl+U)", 210)
		if not State.StudioEdit.parts(host).is_empty():
			host.explorer_popup.add_item("Focus (F)", 304)
		_add_export_options(node)
		host.explorer_popup.add_separator()
		host.explorer_popup.add_item("Rename (F2)", 10)
		host.explorer_popup.add_item("Duplicate (Ctrl+D)", 12)
		host.explorer_popup.add_item("Delete (Del)", 11)
	host._refresh_studio_menu_state(host.explorer_popup)
	if host._is_studio_editing_locked(false) or host.is_restoring_history:
		for index in range(host.explorer_popup.item_count):
			var action_id := host.explorer_popup.get_item_id(index)
			if action_id in [3, 4, 10, 11, 12]:
				host.explorer_popup.set_item_disabled(index, true)
	host.explorer_popup.id_pressed.connect(func(id: int) -> void:
		if not is_instance_valid(node) or not host.is_ancestor_of(node): return
		if id >= 200:
			host._on_studio_menu_action(id, "Explorer")
			return
		match id:
			1:
				host._show_properties_for_node(node)
			2:
				host._open_script_in_editor(node)
			3:
				host._open_insert_object_dialog(node)
			4:
				host._add_script_to_node(node)
			5:
				Services.open(host)
			6:
				if not is_service: return
				host.roblox_explorer.set_service_visible(str(node.get_meta("roblox_class", "")), false)
				Services.save(host)
			10:
				_rename_item_dialog(node)
			11:
				host._on_studio_menu_action(206, "Explorer")
			12:
				host._on_studio_menu_action(208, "Explorer")
	)
	var popup_global := host.explorer_tree.get_global_rect().position + pos
	host.explorer_popup.position = Vector2i(roundi(popup_global.x), roundi(popup_global.y))
	host.explorer_popup.popup()

func _style_explorer_popup(menu: PopupMenu) -> void:
	menu.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#FFFFFF"), Color("#C9D0D8"), 1, 4))
	menu.add_theme_stylebox_override("hover", host._studio_panel_style(Color("#EAF3FD"), Color("#EAF3FD"), 0, 2))
	menu.add_theme_stylebox_override("pressed", host._studio_panel_style(Color("#D8E9FA"), Color("#D8E9FA"), 0, 2))
	menu.add_theme_stylebox_override("focus", host._studio_panel_style(Color("#EDF5FC"), Color("#A9CDEB"), 1, 2))
	menu.add_theme_stylebox_override("separator", host._studio_panel_style(Color("#DCE1E7"), Color("#DCE1E7"), 0))
	menu.add_theme_color_override("font_color", Color("#20252B"))
	menu.add_theme_color_override("font_hover_color", Color("#145A96"))
	menu.add_theme_color_override("font_pressed_color", Color("#104D82"))
	menu.add_theme_color_override("font_disabled_color", Color("#8A929B"))
	menu.add_theme_color_override("font_separator_color", Color("#68727E"))
	menu.add_theme_color_override("icon_normal_color", Color("#4B5663"))
	menu.add_theme_color_override("icon_hover_color", Color("#145A96"))
	menu.add_theme_font_size_override("font_size", 12)
	menu.add_theme_constant_override("item_start_padding", 10)
	menu.add_theme_constant_override("item_end_padding", 10)
	menu.add_theme_constant_override("v_separation", 2)

func _on_explorer_tree_button_clicked(item: TreeItem, _column: int, button_id: int, _mouse_button_index: int) -> void:
	if button_id != 1 or _mouse_button_index != MOUSE_BUTTON_LEFT or not is_instance_valid(item) or host._is_studio_editing_locked(false):
		return
	var metadata: Variant = item.get_metadata(0)
	if not (metadata is int):
		return
	var target := instance_from_id(int(metadata))
	if target == null or not is_instance_valid(target):
		return
	var previous: Array = host.editor_selection.get_nodes()
	var anchor: Vector2 = host.explorer_tree.get_global_rect().position + _insert_button.position + _insert_button.size
	if not _insert_button.visible: anchor = host.explorer_tree.get_global_mouse_position()
	host._set_editor_selection([target])
	preload("res://scripts/place_editor/studio/studio_insert_palette.gd").open(host, target, anchor, previous)

func _on_explorer_tree_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_shift_arrow = event.pressed and event.shift_pressed
		host._explorer_tree_controller.track_shift_click(event)
	elif event is InputEventKey:
		_shift_arrow = false
	if event is InputEventMouseMotion and host.explorer_tree != null:
		_insert_button.track(host.explorer_tree.get_item_at_position(event.position))

func _on_explorer_tree_mouse_exited() -> void:
	if _insert_button.visible and _insert_button.get_rect().has_point(host.explorer_tree.get_local_mouse_position()):
		return
	_insert_button.track(null)

func _explorer_get_drag_data(at_position: Vector2) -> Variant:
	if is_instance_valid(_marquee) and _marquee.tracking(): return null
	if host._is_studio_editing_locked(false): return null
	var item := host.explorer_tree.get_item_at_position(at_position)
	if item == null or not item.get_metadata(0) is int: return null
	var node := instance_from_id(int(item.get_metadata(0)))
	if not is_instance_valid(node) or bool(node.get_meta("is_roblox_service", false)): return null
	var nodes: Array = host.editor_selection.get_nodes()
	if not nodes.has(node):
		host._set_editor_selection([node])
		nodes = [node]
	var ids: Array[int] = []
	for target in preload("res://addons/roblox_studio/studio_tree_commands.gd").roots(nodes): ids.append(target.get_instance_id())
	var preview := Label.new()
	preview.text = "  %s  " % (node.name if ids.size() == 1 else "%d Instances" % ids.size())
	host.explorer_tree.set_drag_preview(preview)
	return {"kind":"roblox_explorer_node", "node_id":node.get_instance_id(), "node_ids":ids}

func _explorer_drag_nodes(data: Dictionary) -> Array[Node]:
	var nodes: Array[Node] = []
	for id in data.get("node_ids", [data.get("node_id",-1)]):
		var node := instance_from_id(int(id))
		if not is_instance_valid(node) or not node is Node: return []
		nodes.append(node)
	return nodes

func _explorer_can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary or data.get("kind", "") != "roblox_explorer_node": return false
	var item := host.explorer_tree.get_item_at_position(at_position)
	if item == null or not item.get_metadata(0) is int: return false
	var target := instance_from_id(int(item.get_metadata(0)))
	return preload("res://addons/roblox_studio/studio_tree_commands.gd").can_reparent(host,_explorer_drag_nodes(data),target)

func _explorer_drop_data(at_position: Vector2, data: Variant) -> void:
	if not _explorer_can_drop_data(at_position,data): return
	var item := host.explorer_tree.get_item_at_position(at_position)
	var target := instance_from_id(int(item.get_metadata(0)))
	item.collapsed = false
	preload("res://addons/roblox_studio/studio_tree_commands.gd").reparent(host,_explorer_drag_nodes(data),target)

func _on_explorer_item_mouse_selected(pos: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		var item := host.explorer_tree.get_item_at_position(pos)
		if item:
			if not item.is_selected(0):
				var metadata: Variant = item.get_metadata(0)
				if metadata is int:
					var node := instance_from_id(metadata)
					if is_instance_valid(node): host._set_editor_selection([node])
			_show_explorer_context_menu(item, pos)
		else:
			if is_instance_valid(host.explorer_popup): host.explorer_popup.queue_free()
			var menu := PopupMenu.new()
			host.explorer_popup = menu
			host.add_child(menu)
			_style_explorer_popup(menu)
			menu.add_item("Show Services...", 5)
			menu.id_pressed.connect(func(_id: int): Services.open(host))
			menu.position = Vector2i(host.explorer_tree.get_global_rect().position + pos)
			menu.popup()

func _on_explorer_item_double_clicked() -> void:
	var selected := host.explorer_tree.get_selected()
	if selected == null:
		return
	var metadata = selected.get_metadata(0)
	if metadata is int:
		var node := instance_from_id(metadata)
		if node and node.is_in_group("bobux_scripts"):
			host._open_script_in_editor(node)
		elif node and not bool(node.get_meta("is_roblox_service", false)):
			_rename_item_dialog(node)

func _rename_item_dialog(node: Node) -> void:
	if not is_instance_valid(node) or not host.is_ancestor_of(node): return
	if host._is_studio_editing_locked() or host.is_restoring_history or node.get_meta("is_roblox_service", false): return
	var old := host.get_node_or_null("ExplorerRenameDialog")
	if is_instance_valid(old) and not old.is_queued_for_deletion():
		old.grab_focus()
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "ExplorerRenameDialog"
	dialog.title = "Rename"
	dialog.ok_button_text = "Rename"
	var edit := LineEdit.new()
	edit.name = "InstanceName"
	edit.text = Names.name_of(node)
	edit.max_length = maxi(256, edit.text.length())
	edit.select_all_on_focus = true
	dialog.add_child(edit)
	edit.text_changed.connect(func(value: String):
		dialog.get_ok_button().disabled = value.strip_edges().is_empty())
	var commit := func():
		if dialog.is_queued_for_deletion(): return
		var new_name := edit.text.strip_edges()
		if not new_name.is_empty() and is_instance_valid(node) and host.is_ancestor_of(node) and not host._is_studio_editing_locked(false):
			if Properties.edit(host, [node], "Name", new_name):
				host._on_properties_filter_changed(host.properties_filter_edit.text)
				host._update_selection_status()
		dialog.queue_free()
	dialog.confirmed.connect(commit)
	edit.text_submitted.connect(func(value: String):
		if not value.strip_edges().is_empty(): commit.call())
	dialog.canceled.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	host.add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(318, 100), 0.92)
	edit.grab_focus.call_deferred()

func _delete_node(node: Node) -> void:
	var nodes: Array = host.editor_selection.get_nodes()
	if not nodes.has(node): nodes = [node]
	preload("res://addons/roblox_studio/studio_tree_commands.gd").delete(host,nodes)

func _duplicate_node(node: Node) -> void:
	var nodes: Array = host.editor_selection.get_nodes()
	State.StudioClipboard.duplicate_selection(host, nodes if nodes.has(node) else [node])
