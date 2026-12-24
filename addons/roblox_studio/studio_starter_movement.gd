@tool
extends RefCounted
## A second editor for the place-wide walk speed, not a second source of
## truth. Keep Avatar > Settings > Movement, the player and map files in sync.
const WALK := ["Walk speed", "move_speed", 1.0, 200.0, 16.0]
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const NAME := "CharacterWalkSpeed"
const FIELD := "StarterCharacterWalkSpeed"


static func build(panel: RefCounted, parent: VBoxContainer, service: Node) -> void:
	var host: Node = panel._studio
	var settings: Dictionary = host._get_current_player_settings()
	var field := SpinBox.new()
	field.name = FIELD
	field.tooltip_text = "Walking speed for players spawning in this place, in studs per second. Does not resize or edit a placed rig."
	field.min_value = WALK[2]
	field.max_value = WALK[3]
	field.step = 0.01
	field.set_value_no_signal(float(settings.move_speed))
	field.value_changed.connect(_edit.bind(host, service, field))
	panel._row(panel._add_section(parent, "Character"), NAME, field)


static func _mirror(service: Node, edit: Dictionary, key: String, value: float) -> void:
	# Only an explicit place speed edit updates the service mirror. A map
	# imported from another version can omit this property, or disagree
	# with Bobux player_settings; Undo must restore that original exactly.
	var raw: Variant = service.get_meta("roblox_properties", {})
	if not raw is Dictionary or raw.is_typed(): return
	var props: Dictionary = raw.duplicate(false)
	if not edit.has("starter_speed_source"):
		var source := {}
		if props.has(NAME): source["property"] = props[NAME]
		if service.has_meta(NAME): source["metadata"] = service.get_meta(NAME)
		edit.starter_speed_source = source
	var original: Dictionary = edit.starter_speed_source
	if key == "before":
		if original.has("property"): props[NAME] = original.property
		else: props.erase(NAME)
		if original.has("metadata"): service.set_meta(NAME, original.metadata)
		elif service.has_meta(NAME): service.remove_meta(NAME)
	else:
		props[NAME] = value
		if original.has("metadata"): service.set_meta(NAME, value)
	# An empty dictionary intentionally masks stale prior manifest values
	# when undoing a previously saved edit on a service with no properties.
	service.set_meta("roblox_properties", props)


static func apply_place(host: Node, edit: Dictionary, key: String) -> void:
	host._apply_player_settings_to_ui(edit[key].duplicate(true))
	if edit.before.get("move_speed") != edit.after.get("move_speed"):
		var value := float(edit[key].move_speed)
		if is_instance_valid(host.data_model):
			var service: Node = host.data_model.get_service("StarterPlayer")
			if is_instance_valid(service): _mirror(service, edit, key, value)
		# Avatar edits and Undo/Redo do not rebuild a still-open inspector.
		if is_instance_valid(host.inspector_panel):
			var field := host.inspector_panel.find_child(FIELD, true, false) as SpinBox
			if is_instance_valid(field): field.set_value_no_signal(value)
	host._on_player_settings_changed(0.0)


static func _edit(value: float, host: Node, service: Node, field: SpinBox) -> void:
	if not is_instance_valid(host) or not is_instance_valid(field) or not field.is_inside_tree(): return
	var before: Dictionary = host._get_current_player_settings().duplicate(true)
	if not is_instance_valid(service) or not service.is_inside_tree() or service.is_queued_for_deletion() \
			or not is_instance_valid(host.data_model) or service != host.data_model.get_service("StarterPlayer") \
			or not host.inspector_panel.is_ancestor_of(field) or host.editor_selection.get_nodes() != [service] \
			or host.is_restoring_history or host._is_studio_editing_locked(false) \
			or not is_finite(value) or value < WALK[2] or value > WALK[3]:
		field.set_value_no_signal(float(before.move_speed))
		return
	if is_equal_approx(value, float(before.move_speed)): return
	var after := before.duplicate(true)
	after.move_speed = value
	var edit := {"before": before, "after": after}
	apply_place(host, edit, "after")
	History.append(host, {"label": "Edit " + NAME, "avatar_edit": edit})