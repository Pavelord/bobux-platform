@tool
extends RefCounted
## Authoring for the Workspace alias. The runtime reads the same service
## properties via the fall boundary, humanoid motor and Part physics adapter.
## Local Studio Baseplate reference: Behavior / -500 / true / 196.2.
## https://create.roblox.com/docs/reference/engine/classes/Workspace
const Boundary := preload("res://addons/roblox_runtime/roblox_workspace_fall_boundary.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const HEIGHT := "FallenPartsDestroyHeight"
const ENABLED := "FallHeightEnabled"
const GRAVITY := "Gravity"
const DEFAULT_GRAVITY := 196.2


static func build(panel: RefCounted, parent: VBoxContainer, world: Node3D) -> void:
	var section: VBoxContainer = panel._add_section(parent, "Behavior")
	for key: String in [HEIGHT, ENABLED, GRAVITY]:
		var control: Control
		if key == ENABLED:
			var toggle := CheckBox.new()
			toggle.set_pressed_no_signal(Boundary.enabled(world))
			toggle.toggled.connect(_edit.bind(panel._studio, world, key, toggle))
			control = toggle
		else:
			var field := SpinBox.new()
			field.step = .01
			field.min_value = -50000.0 if key == HEIGHT else 0.0
			field.max_value = 50000.0 if key == HEIGHT else 1000000.0
			field.set_value_no_signal(float(_effective(world, key)))
			field.value_changed.connect(_edit.bind(panel._studio, world, key, field))
			control = field
		control.name = "World" + key
		match key:
			HEIGHT: control.tooltip_text = "Remove falling parts below this Y position, in studs."
			ENABLED: control.tooltip_text = "Turn off to keep parts below FallenPartsDestroyHeight."
			GRAVITY: control.tooltip_text = "Downward acceleration in studs per second squared."
		panel._row(section, key, control)


static func _effective(world: Node3D, key: String) -> Variant:
	if key == ENABLED: return Boundary.enabled(world)
	if key == HEIGHT: return Boundary.height(world)
	var properties: Dictionary = world.get_meta("roblox_properties", {})
	var gravity: Variant = world.get_meta(GRAVITY, properties.get(GRAVITY, DEFAULT_GRAVITY))
	return float(gravity) if _legal(GRAVITY, gravity) else DEFAULT_GRAVITY


static func _legal(key: String, value: Variant) -> bool:
	if key == ENABLED: return value is bool
	if not (value is int or value is float) or not is_finite(float(value)): return false
	if key == HEIGHT: return value >= -50000.0 and value <= 50000.0
	return key == GRAVITY and value >= 0.0 and value <= 1000000.0


static func _owns(host: Node, world: Node3D) -> bool:
	return is_instance_valid(host) and is_instance_valid(world) and world.is_inside_tree() \
		and not world.is_queued_for_deletion() and host.placement_parent == world and host.is_ancestor_of(world) \
		and is_instance_valid(host.data_model) and host.data_model.get_workspace() == world \
		and world.get_meta("roblox_class", "") == "Workspace" and not host.is_restoring_history \
		and not host._is_studio_editing_locked(false)


static func _capture(world: Node3D, key: String) -> Dictionary:
	var props: Variant = world.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_typed(): return {}
	var state := {"had": world.has_meta("roblox_properties")}
	if props.has(key): state["prop"] = props[key]
	if world.has_meta(key): state["meta"] = world.get_meta(key)
	return state if _valid(key, state) else {}


static func _valid(key: String, state: Dictionary) -> bool:
	if not state.get("had") is bool or (not state.had and state.has("prop")): return false
	if state.size() != 1 + int(state.has("prop")) + int(state.has("meta")): return false
	for layer in ["prop", "meta"]:
		if state.has(layer) and not _legal(key, state[layer]): return false
	return true


static func _write(world: Node3D, key: String, state: Dictionary) -> void:
	# Never leave an editor-created metadata override shadowing the next map.
	var props: Dictionary = world.get_meta("roblox_properties", {}).duplicate(false)
	if state.has("prop"): props[key] = state.prop
	else: props.erase(key)
	if state.has("meta"): world.set_meta(key, state.meta)
	elif world.has_meta(key): world.remove_meta(key)
	if state.had or not props.is_empty(): world.set_meta("roblox_properties", props)
	elif world.has_meta("roblox_properties"): world.remove_meta("roblox_properties")


static func _edit(value: Variant, host: Node, world: Node3D, key: String, control: Control) -> void:
	if not _owns(host, world) or not host.inspector_panel.is_ancestor_of(control) or host.editor_selection.get_nodes() != [world]: return
	var before := _capture(world, key)
	if before.is_empty() or not _legal(key, value):
		if control is CheckBox: control.set_pressed_no_signal(Boundary.enabled(world))
		elif control is SpinBox: control.set_value_no_signal(float(_effective(world, key)))
		return
	if _effective(world, key) == value: return
	var after := {"had": true, "prop": value}
	var change := {"target": weakref(world), "ref": host.data_model._ensure_node_ref(world), "key": key,
		"world_before": before, "after": after}
	_write(world, key, after)
	History.append(host, {"label": "Edit " + key, "property_edit": [change]})


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or change.size() != 5 or change.get("key") not in [ENABLED, HEIGHT, GRAVITY]: return false
	if not change.get("target") is WeakRef or not change.get("ref") is String or change.ref.is_empty(): return false
	var target := change.target.get_ref() as Node3D
	if not _owns(host, target) or target.get_meta("roblox_ref", "") != change.ref: return false
	if not change.get("world_before") is Dictionary or not change.get("after") is Dictionary: return false
	var key: String = change.key
	if not _valid(key, change.world_before) or not _valid(key, change.after): return false
	if change.after.has("meta") or not change.after.has("prop"): return false
	if _capture(target, key) != (change.after if direction == "before" else change.world_before): return false
	_write(target, key, change.world_before if direction == "before" else change.after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
