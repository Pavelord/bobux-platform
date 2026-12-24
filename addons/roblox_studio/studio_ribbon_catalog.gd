extends RefCounted
## A tab stores only identifiers from this closed list. Never interpret a
## preference as a callable name, resource path or script. Stock and custom
## commands share the same controls, popup actions and live selection state.
const Split := preload("res://addons/roblox_studio/studio_ribbon_split.gd")
const TOOLS := ["Select", "Move", "Scale", "Rotate", "Transform", "Geometric", "Snap"]
const DIVIDER := "|"
const CUSTOM_LIMIT := 8
const ITEMS_LIMIT := 36
const TABS := {
	"Home": [
		["Tools", TOOLS], DIVIDER,
		["Insert", ["Part", "Terrain", "Character", "GUI", "Script", "Import"]], DIVIDER,
		["Edit", ["Material", "Color", "Group", "Lock", "Anchor"]], DIVIDER,
		["Windows", ["Explorer", "Properties", "Toolbox", "Assets"]]
	],
	"Avatar": [
		["Tools", TOOLS], DIVIDER,
		["Avatar", ["Settings", "Character", "Setup", "Accessory", "Adapt", "Clip Editor"]]
	],
	"UI": [
		["Insert", ["GUI", "Frame", "Label", "Button", "Input", "Image", "ImageButton", "ScrollingFrame", "CanvasGroup", "Viewport"]], DIVIDER,
		["Layout", ["Appearance", "List", "GridLayout", "Page", "Drag", "Corner", "Stroke", "ConstraintUI", "UIScale", "UIPadding"]]
	],
	"Script": [
		["Insert", ["ServerScript", "Local", "Module", "Templates"]], DIVIDER,
		["Navigate", ["Back", "Forward"]], ["Source", ["Format", "Find", "Go To Line"]],
		["Debug", ["Command", "Output", "Breakpoints", "Analysis"]]
	],
	"Model": [
		["Tools", TOOLS], DIVIDER, ["Resize", ["Resize"]], ["Pivot", ["Set Pivot Position", "Reset Pivot"]],
		["Insert", ["Part", "Effect", "Attachment", "Constraint", "Weld"]],
		["Edit", ["Material", "Color", "Group", "Ungroup", "Lock", "Anchor", "Collide", "Align"]]
	],
	"Plugins": [["Plugins", ["Manager", "Folder", "Audit", "Boblox"]]],
	"Misc": [
		["Bobux", ["Audio", "AI"]], ["Windows", ["Explorer", "Properties", "Toolbox", "Assets"]],
		["Viewport", ["Grid", "Colliders", "Focus"]]
	]
}
const GUI := {
	"Frame": "Frame", "Label": "TextLabel", "Button": "TextButton", "Input": "TextBox",
	"Image": "ImageLabel", "ImageButton": "ImageButton", "ScrollingFrame": "ScrollingFrame",
	"CanvasGroup": "CanvasGroup", "Viewport": "ViewportFrame", "List": "UIListLayout", "GridLayout": "UIGridLayout",
	"Page": "UIPageLayout", "Drag": "UIDragDetector", "Corner": "UICorner", "Stroke": "UIStroke",
	"ConstraintUI": "UIAspectRatioConstraint", "UIScale": "UIScale", "UIPadding": "UIPadding"
}
const TITLES := {
	"GridLayout": "Grid", "ServerScript": "Script", "ConstraintUI": "Constraint", "Audit": "Проверить карту",
	"ImageButton": "Image Button", "ScrollingFrame": "Scroll", "CanvasGroup": "Canvas Group",
	"UIScale": "UI Scale", "UIPadding": "Padding"
}
const SCRIPTS := {"ServerScript": "Script", "Local": "LocalScript", "Module": "ModuleScript"}
const HINTS := {
	"Character": "Rig Generator: preview and insert an editable character",
	"Group": "Group into a Model (Ctrl+G)", "Ungroup": "Ungroup Models (Ctrl+U)",
	"Assets": "Asset Manager  /  Browse project assets and import local files",
	"Settings": "Edit movement for the selected rig or defaults for this place",
	"Adapt": "Restore missing joints and Animator on the selected rig",
	"Clip Editor": "Animation Editor: keyframes, mirror, preview and save local clips",
	"Templates": "Browse code examples and add one to this place",
	"Constraint": "Connect two Parts with a Hinge or NoCollision constraint. Select a hinge to edit it.",
	"Weld": "Weld selected Parts to the first, or pick two Parts in the viewport.",
	"Collide": "Toggle CanCollide on selected Parts and Models",
	"Align": "Preview and align object edges or centers to the selection bounds or active object.",
	"ServerScript": "Insert a server Script under the selected object",
	"Local": "Insert a LocalScript under the selected object",
	"Module": "Insert a ModuleScript under the selected object"
}
const WIDTHS := {
	"Terrain": 48, "Character": 54, "GUI": 46, "Script": 48, "Import": 48, "Group": 44,
	"Settings": 56, "Setup": 48, "Accessory": 60, "Adapt": 48, "Clip Editor": 62,
	"Viewport": 57, "Appearance": 66, "List": 42, "GridLayout": 42, "Page": 42, "Drag": 42, "Stroke": 48, "ConstraintUI": 62,
	"Module": 58, "Templates": 64, "Back": 42, "Forward": 48, "Find": 42, "Go To Line": 58, "Command": 54,
	"Output": 48, "Breakpoints": 64, "Analysis": 52, "Resize": 52, "Set Pivot Position": 98, "Reset Pivot": 76, "Effect": 48, "Attachment": 62, "Constraint": 62,
	"Weld": 44, "Ungroup": 58, "Align": 44, "Manager": 54, "Folder": 48, "Audit": 112, "Boblox": 60,
	"Audio": 48, "AI": 42, "Grid": 42, "Colliders": 56, "Focus": 44
}


static func contents(key: String) -> Array:
	var result := []
	for section in TABS.get(key, []):
		if section is Array:
			result.append_array(section[1])
		else:
			result.append(DIVIDER)
	return result


static func available() -> Dictionary:
	var source := {}
	for tab: String in TABS:
		for id in contents(tab):
			if id != DIVIDER and not source.has(id):
				source[id] = tab
	return source


static func valid_name(key: Variant, existing: Array) -> bool:
	if not key is String or key.is_empty() or key.length() > 24 or key != key.strip_edges() or key == "+":
		return false
	for i in key.length():
		if key.unicode_at(i) < 32 or key.unicode_at(i) == 127:
			return false
	for other: String in existing:
		if other.nocasecmp_to(key) == 0:
			return false
	return true


static func valid_tabs(value: Variant, defaults: Array) -> bool:
	if not value is Dictionary or value.size() > CUSTOM_LIMIT:
		return false
	var seen := defaults.duplicate()
	var whitelist := available()
	for key in value:
		if not valid_name(key, seen) or not value[key] is Array or value[key].size() > ITEMS_LIMIT:
			return false
		seen.append(key)
		var visited := {}
		for id in value[key]:
			if not id is String: return false
			if id == DIVIDER: continue
			if not whitelist.has(id) or visited.has(id): return false
			visited[id] = true
	return true


static func build(controller: RefCounted, tab: String, custom: Array = []) -> void:
	controller._clear_ribbon_tools()
	var host: Node = controller.host
	if TABS.has(tab):
		for section in TABS[tab]:
			if not section is Array:
				host.ribbon_tools_container.add_child(controller._create_ribbon_separator())
				continue
			var group: VBoxContainer = host._create_ribbon_group(section[0])
			host.ribbon_tools_container.add_child(group)
			for id in section[1]:
				_add(controller, group, id)
		return
	var current: VBoxContainer
	for i in custom.size():
		var entry: Control
		if custom[i] == DIVIDER:
			entry = controller._create_ribbon_separator()
			host.ribbon_tools_container.add_child(entry)
			current = null
		else:
			if current == null:
				current = host._create_ribbon_group(tab)
				host.ribbon_tools_container.add_child(current)
			entry = _add(controller, current, custom[i])
		entry.set_meta(&"custom_slot", i)
	var add := Button.new()
	add.name = "AddRibbonTools"
	add.text = host.tr("+ Add tools") if custom.is_empty() else "+"
	add.tooltip_text = host.tr("Add tools")
	add.custom_minimum_size = Vector2(30, 28)
	add.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host._style_white_button(add)
	add.pressed.connect(host.studio_layout_state.chrome.toolbar_options.open_tools.bind(tab))
	host.ribbon_tools_container.add_child(add)


static func _add(controller: RefCounted, group: VBoxContainer, id: String) -> Control:
	var host: Node = controller.host
	var control: Control
	match id:
		"Select", "Move", "Scale", "Rotate", "Transform", "Geometric":
			control = controller._transform_control(id)
		"Part": control = controller._create_part_insert_control()
		"Snap": control = controller._create_snap_controls()
		"Color": control = host._create_ribbon_color_control()
		"Material": control = host._create_ribbon_material_control()
		"Lock", "Anchor": control = controller._part_flag_control(id)
		_:
			var button: Button = host._create_ribbon_button(TITLES.get(id, id), WIDTHS.get(id, 50))
			var action := _action(controller, id)
			assert(action.is_valid(), "Missing ribbon command: " + id)
			button.pressed.connect(action)
			if HINTS.has(id) or GUI.has(id):
				button.tooltip_text = host.tr(HINTS.get(id, GUI.get(id, id)))
			control = button
	control.set_meta(&"ribbon_command", id)
	if id == "Group": controller.group_button = control
	if id == "Set Pivot Position": controller.pivot_position_button = control
	if id == "Reset Pivot": controller.pivot_reset_button = control
	if not host._is_mobile_studio_runtime() and (Split.EDIT.has(id) or Split.INSERT.has(id)):
		control = Split.wrap(controller, id, control as Button)
	host._add_to_ribbon_group(group, control)
	return control


static func _action(controller: RefCounted, id: String) -> Callable:
	var host: Node = controller.host
	if GUI.has(id): return host._insert_gui_instance.bind(GUI[id])
	if SCRIPTS.has(id): return host._insert_script_class_from_ribbon.bind(SCRIPTS[id])
	match id:
		"Terrain": return host._open_terrain_panel_popup
		"Character": return controller._open_rig_generator
		"GUI": return host._insert_gui_placeholder
		"Script": return host._insert_script_from_ribbon
		"Import": return host._on_import_rbxl_pressed
		"Group": return host._on_studio_menu_action.bind(209, "Edit")
		"Explorer", "Properties", "Toolbox", "Assets": return host._toggle_tool_window.bind(id.to_lower())
		"Settings": return host._open_avatar_settings_dialog
		"Setup": return host._setup_selected_character
		"Accessory": return host._insert_accessory_container
		"Adapt": return host._adapt_selected_character
		"Clip Editor": return host._open_clip_editor
		"Appearance": return host._focus_selected_gui_properties
		"Templates": return host._open_studio_script_library
		"Back": return host._script_history_back
		"Forward": return host._script_history_forward
		"Format": return host._format_active_script
		"Find": return host._find_in_active_script
		"Go To Line": return host._go_to_line_in_active_script
		"Command": return host._focus_command_bar
		"Output": return host._open_output_panel
		"Breakpoints": return host._toggle_active_script_breakpoint
		"Analysis": return host._analyze_active_script
		"Resize": return host._open_uniform_scale_dialog
		"Set Pivot Position": return controller._open_model_pivot_position
		"Reset Pivot": return controller._reset_model_pivot
		"Effect": return host._insert_effect_for_selection
		"Attachment": return host._insert_attachment_for_selection
		"Constraint": return host._insert_constraint_for_selection
		"Weld": return host._weld_selected_blocks
		"Ungroup": return host._ungroup_selected_models
		"Collide": return host._toggle_selected_can_collide
		"Align": return host._align_selected_blocks
		"Manager": return host._open_plugin_manager_dialog
		"Folder": return host._open_plugins_folder
		"Audit": return controller._audit_studio_map
		"Boblox": return controller._open_boblox_wallet
		"Audio": return host._on_music_browse_pressed
		"AI": return host._show_studio_ai_window
		"Grid": return host._toggle_grid_from_ribbon
		"Colliders": return host._toggle_colliders_from_ribbon
		"Focus": return host._focus_camera_on_selection
	return Callable()
