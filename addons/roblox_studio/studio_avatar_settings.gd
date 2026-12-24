extends ConfirmationDialog
## Body and Movement always target players in this place. A single selected
## rig adds its own Humanoid controls. Opening is read-only.
const BodyPanel = preload("res://addons/roblox_studio/studio_avatar_body.gd")
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const StarterMovement := preload("res://addons/roblox_studio/studio_starter_movement.gd")
const PLACE := [
	StarterMovement.WALK,
	["Jump power", "jump_velocity", 1.0, 200.0, 53.15],
]
const RIG := [
	["Walk speed", "WalkSpeed", 0.0, 100.0, 16.0],
	["Jump power", "JumpPower", 0.0, 200.0, 50.0],
	["Hip height", "HipHeight", 0.0, 20.0, 0.0],
	["Max health", "MaxHealth", 1.0, 10000.0, 100.0],
]
var host: Node
var humanoid: Node
var editing_rig := false
var body: BodyPanel
var fields: Dictionary = {}
var initial: Dictionary = {}


static func _explicit_humanoid(studio: Node) -> Node:
	var selected: Array = studio.editor_selection.get_nodes()
	if selected.size() != 1:
		return null
	var cursor: Node = selected[0]
	while cursor != null and cursor != studio.placement_parent:
		if cursor.get_meta("roblox_class", "") == "Humanoid":
			return cursor
		if cursor.get_meta("roblox_class", "") == "Model":
			for child in cursor.get_children():
				if child.get_meta("roblox_class", "") == "Humanoid":
					return child
		cursor = cursor.get_parent()
	return null


func open(studio: Node) -> void:
	host = studio
	if host._is_studio_editing_locked() or host.is_restoring_history:
		queue_free()
		return
	var current := host.get_node_or_null("StudioAvatarSettings") as Window
	if current != null and not current.is_queued_for_deletion():
		current.grab_focus()
		queue_free()
		return
	humanoid = _explicit_humanoid(host)
	editing_rig = is_instance_valid(humanoid)
	name = "StudioAvatarSettings"
	title = "Avatar Settings"
	theme = studio.theme
	exclusive = true
	ok_button_text = "Save Changes"
	host.add_child(self, true)
	var tabs := TabContainer.new()
	tabs.name = "AvatarTabs"
	add_child(tabs)
	body = BodyPanel.new()
	body.name = "Body"
	tabs.add_child(body)
	body.build(host._get_current_player_settings())
	if editing_rig:
		_add_motion_tab(tabs, true)
	_add_motion_tab(tabs, false)
	tabs.current_tab = 1 if editing_rig else 0
	confirmed.connect(_apply)
	canceled.connect(queue_free)
	popup_centered_clamped(Vector2i(584, 384), 0.96)


func _add_motion_tab(tabs: TabContainer, for_rig: bool) -> void:
	var panel := VBoxContainer.new()
	panel.name = "Humanoid" if for_rig else "Movement"
	panel.add_theme_constant_override("separation", 10)
	tabs.add_child(panel)
	var scope := Label.new()
	scope.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scope.text = "All players in this place. Placed rigs are unchanged."
	if for_rig:
		scope.text = "Only the Humanoid in %s. Use Movement for all players." % humanoid.get_parent().name
	panel.add_child(scope)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 25)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	var source: Dictionary = humanoid.get_meta("roblox_properties", {}) if for_rig else host._get_current_player_settings()
	for spec in (RIG if for_rig else PLACE):
		var label := Label.new()
		label.text = spec[0]
		grid.add_child(label)
		var spin := SpinBox.new()
		spin.name = spec[1]
		spin.min_value = spec[2]
		spin.max_value = spec[3]
		spin.step = 0.01
		var value: Variant = source.get(spec[1], spec[4])
		if for_rig:
			value = humanoid.get_meta(spec[1], value)
		spin.value = float(value)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(spin)
		fields[spec[1]] = spin
		initial[spec[1]] = spin.value


func _changes(specs: Array) -> Dictionary:
	var changes := {}
	for spec in specs:
		var key: String = spec[1]
		if not is_equal_approx(fields[key].value, initial[key]):
			changes[key] = fields[key].value
	return changes


func _apply() -> void:
	queue_free()
	if not is_instance_valid(host) or host._is_studio_editing_locked() or host.is_restoring_history:
		return
	if editing_rig and (not is_instance_valid(humanoid) or not host.is_ancestor_of(humanoid) or humanoid.is_queued_for_deletion()):
		return
	var changed: Dictionary = _changes(RIG) if editing_rig else {}
	var movement := _changes(PLACE)
	var before: Dictionary = host._get_current_player_settings().duplicate(true)
	var after := before.duplicate(true)
	after.merge(movement, true)
	var place_changed := body.write_if_changed(after) or not movement.is_empty()
	if changed.is_empty() and not place_changed:
		return
	var edit := {}
	if not changed.is_empty():
		var props: Dictionary = humanoid.get_meta("roblox_properties", {})
		if changed.has("MaxHealth"):
			var health := float(humanoid.get_meta("Health", props.get("Health", 100.0)))
			if health > changed.MaxHealth:
				changed.Health = changed.MaxHealth
		edit["target"] = TreeEdit._endpoint(host, humanoid)
		edit["before"] = _snapshot(humanoid, changed)
		edit["after"] = {"properties": changed, "metadata": changed, "keys": changed.keys()}
		if place_changed:
			edit["place"] = {"before": before, "after": after}
	else:
		edit = {"before": before, "after": after}
	if not apply_edit(host, edit, "after"):
		return
	host._commit_editor_history("Avatar Settings")
	host.undo_history[-1]["avatar_edit"] = edit


static func _snapshot(node: Node, changed: Dictionary) -> Dictionary:
	var source: Dictionary = node.get_meta("roblox_properties", {})
	var properties := {}
	var metadata := {}
	for key in changed:
		if source.has(key):
			properties[key] = source[key]
		if node.has_meta(key):
			metadata[key] = node.get_meta(key)
	return {"properties": properties, "metadata": metadata, "keys": changed.keys()}


static func apply_edit(studio: Node, edit: Dictionary, key: String) -> bool:
	var state: Dictionary = edit[key]
	if not edit.has("target"):
		StarterMovement.apply_place(studio, edit, key)
		return true
	var node := TreeEdit._resolve(studio, edit.target)
	if node == null or node.get_meta("roblox_class", "") != "Humanoid":
		return false
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	for field in state["keys"]:
		if state.properties.has(field):
			props[field] = state.properties[field]
		else:
			props.erase(field)
		if state.metadata.has(field):
			node.set_meta(field, state.metadata[field])
		elif node.has_meta(field):
			node.remove_meta(field)
	node.set_meta("roblox_properties", props)
	if edit.has("place"):
		StarterMovement.apply_place(studio, edit.place, key)
	studio._show_properties_for_node(node)
	return true
