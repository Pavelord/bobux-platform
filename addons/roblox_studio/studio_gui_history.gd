extends RefCounted
## GUI commands never duplicate the 3D world or live runtime nodes.
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const Design = preload("res://addons/roblox_studio/studio_gui_design.gd")

## Append an edit that did not touch any 3D geometry. The caller must
## supply a reversible delta handled by edit_history in both directions.
static func append(host: Node, snapshot: Dictionary) -> void:
	if host.studio_playtest_active or host.is_restoring_history:
		return
	if not host.undo_history.is_empty():
		var previous: Dictionary = host.undo_history.back()
		var scene: Dictionary = previous.get("geometry", previous)
		var carried := {}
		for key in ["blocks", "block_file", "block_offsets", "property_stores", "omitted_refs"]:
			if scene.has(key):
				carried[key] = scene[key]
		snapshot.geometry = carried
	host._append_editor_history(snapshot)

static func inserted(host: Node, node: Node, label: String) -> void:
	if host.is_restoring_history or host.studio_playtest_active:
		return
	var change := {"node": TreeEdit._endpoint(host, node), "state": TreeEdit._state(host, node), "owner": Detached.acquire(node)}
	append(host, {"label": label, "creation_edit": [change]})

static func _capture(node: Node, keys: Array) -> Dictionary:
	var props: Dictionary = node.get_meta("roblox_properties", {})
	var result := {}
	for key in keys:
		if props.has(key):
			result[key] = props[key]
	var state := {"values": result}
	# A property may be implicit or represented differently by a hidden
	# DataModel control. Preserve the native value independently of the UDim2.
	if node is Control:
		if "Position" in keys: state.position = node.position
		if "Size" in keys: state.size = node.size
		if "Visible" in keys or "Enabled" in keys: state.visible = node.visible
		if "Rotation" in keys: state.rotation_degrees = node.rotation_degrees
		if "ZIndex" in keys: state.z_index = node.z_index
		if "Text" in keys and (node is Label or node is Button or node is LineEdit):
			state.text = node.get("text")
	return state

static func _write(node: Node, keys: Array, state: Dictionary) -> void:
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	for key in keys:
		if state["values"].has(key):
			props[key] = state["values"][key]
		else:
			props.erase(key)
	node.set_meta("roblox_properties", props)
	for key in state:
		if key != "values":
			node.set(key, state[key])

static func edit(host: Node, node: Node, updates: Dictionary, label: String) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion() or updates.is_empty():
		return false
	if is_instance_valid(host) and (host._is_studio_property_editing_locked() or not host.is_ancestor_of(node)):
		return false
	var keys := updates.keys()
	var before := _capture(node, keys)
	var after := {"values": updates}
	if node is Control:
		if updates.has("Position"): after.position = Design.offset(updates.Position)
		if updates.has("Size"): after.size = Design.offset(updates.Size).max(Vector2.ZERO)
		if updates.has("Visible"): after.visible = updates.Visible
		if updates.has("Enabled"): after.visible = updates.Enabled
		if updates.has("Rotation"): after.rotation_degrees = updates.Rotation
		if updates.has("ZIndex"): after.z_index = clampi(int(updates.ZIndex), -4096, 4096)
		if updates.has("Text") and before.has("text"): after.text = updates.Text
	if before == after:
		return true
	_write(node, keys, after)
	if is_instance_valid(host):
		if not host.studio_playtest_active and not host.is_restoring_history:
			var change := {"node": TreeEdit._endpoint(host, node), "keys": keys, "before": before, "after": after}
			append(host, {"label": label, "gui_edit": change})
		host._on_data_model_gui_changed()
	return true

static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	var target := TreeEdit._resolve(host, change.node)
	if not is_instance_valid(target):
		return false
	_write(target, change["keys"], change[direction])
	host._set_editor_selection([target])
	host._on_data_model_gui_changed()
	return true
