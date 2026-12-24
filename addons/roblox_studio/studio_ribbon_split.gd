extends RefCounted
## Compact, independent arrow targets. The main buttons still use the
## existing command paths and respect the shared selection + history.
const Commands := preload("res://addons/roblox_studio/studio_command_state.gd")
const EDIT := {
	"Group": {209: "Group as Model", 219: "Group as Folder"},
	"Lock": {}, "Anchor": {}
}
const FLAGS := {"Lock": "Locked", "Anchor": "Anchored"}
const INSERT := {
	"Script": ["Script", "LocalScript", "ModuleScript"],
	"GUI": ["ScreenGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame", "CanvasGroup", "ViewportFrame"],
	"Frame": ["Frame", "ScrollingFrame", "CanvasGroup", "ViewportFrame"],
	"Label": ["TextLabel", "ImageLabel"],
	"Button": ["TextButton", "ImageButton"],
	"List": ["UIListLayout", "UIGridLayout", "UIPageLayout"],
	"Appearance": ["UICorner", "UIStroke", "UIPadding"],
	"ConstraintUI": ["UIAspectRatioConstraint", "UIScale"]
}
const KEY_MODE := 240


static func wrap(controller: RefCounted, id: String, main: Button) -> Control:
	var host: Node = controller.host
	var cluster := HBoxContainer.new()
	cluster.add_theme_constant_override("separation", 0)
	cluster.name = id + "Cluster"
	main.set_meta(&"ribbon_split", true)
	cluster.add_child(main)
	var menu := MenuButton.new()
	menu.name = id + "Options"
	menu.set_meta(&"ribbon_arrow", true)
	menu.icon = host._get_toolbar_icon("ChevronDown", Color("#34373C"))
	menu.tooltip_text = host.tr("%s options") % main.get_meta(&"ribbon_label")
	menu.custom_minimum_size = Vector2(18, 38)
	host._style_white_button(menu)
	cluster.add_child(menu)
	var popup := menu.get_popup()
	host._style_studio_popup(popup)
	if EDIT.has(id):
		for command in EDIT[id]:
			popup.add_item(host.tr(EDIT[id][command]), command)
		if FLAGS.has(id):
			popup.min_size = Vector2i(181 if id == "Lock" else 199, 42)
			popup.add_check_item(host.tr("Click object to lock") if id == "Lock" else host.tr("Click object to anchor"), KEY_MODE)
		popup.about_to_popup.connect(_edit_state.bind(controller, id, popup))
		popup.id_pressed.connect(_edit_action.bind(controller, id))
	else:
		for i in INSERT[id].size():
			var label: String = INSERT[id][i]
			if id == "Script": label = host.tr({"LocalScript":"Local Script", "ModuleScript":"Module Script"}.get(label, label))
			popup.add_item(label, i)
		popup.id_pressed.connect(_insert.bind(host, id))
	return cluster


static func _insert(index: int, host: Node, id: String) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history or index < 0 or index >= INSERT[id].size():
		return
	if host.explorer_selection_pending: host._apply_explorer_selection()
	var kind: String = INSERT[id][index]
	if id == "Script": host._insert_script_class_from_ribbon(kind)
	elif kind == "ScreenGui": host._insert_gui_placeholder()
	else: host._insert_gui_instance(kind)


static func _edit_state(controller: RefCounted, id: String, popup: PopupMenu) -> void:
	var host: Node = controller.host
	if host.explorer_selection_pending: host._apply_explorer_selection()
	for command in EDIT[id]:
		var status := Commands.evaluate(host, command)
		var index := popup.get_item_index(command)
		if command == 209:
			popup.set_item_text(index, host.tr("Group as Frame") if Commands.Groups.Frames.is_gui_selection(host) else host.tr("Group as Model"))
		popup.set_item_disabled(index, not status.enabled)
		popup.set_item_tooltip(index, status.reason if not status.enabled else "")
	if FLAGS.has(id):
		var key := popup.get_item_index(KEY_MODE)
		popup.set_item_checked(key, controller.part_key == FLAGS[id])
		popup.set_item_disabled(key, host._is_studio_editing_locked(false) or host.is_restoring_history)


static func _edit_action(command: int, controller: RefCounted, id: String) -> void:
	var host: Node = controller.host
	if host._is_studio_editing_locked() or host.is_restoring_history: return
	if command == KEY_MODE and FLAGS.has(id):
		controller.toggle_part_key(FLAGS[id])
	elif EDIT[id].has(command):
		if not controller.part_key.is_empty(): host._set_shape("Select")
		host._on_studio_menu_action(command, "Edit")
