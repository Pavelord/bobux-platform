extends RefCounted

const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Classes = preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const HEIGHT_PROPERTY := &"FallenPartsDestroyHeight"
const ENABLED_PROPERTY := &"FallHeightEnabled"
const DEFAULT_HEIGHT := -500.0

static func height(workspace: Node) -> float:
	var properties: Dictionary = workspace.get_meta("roblox_properties", {})
	var configured: Variant = workspace.get_meta(HEIGHT_PROPERTY, properties.get(HEIGHT_PROPERTY, DEFAULT_HEIGHT))
	if not (configured is int or configured is float) or not is_finite(float(configured)):
		return DEFAULT_HEIGHT
	return clampf(float(configured), -50000.0, 50000.0)

static func enabled(workspace: Node) -> bool:
	return bool(workspace.get_meta(ENABLED_PROPERTY, workspace.get_meta("roblox_properties", {}).get(ENABLED_PROPERTY, true)))

static func below(workspace: Node3D, position: Vector3, stud_scale: float) -> bool:
	return is_instance_valid(workspace) and enabled(workspace) and position.y < workspace.global_position.y + height(workspace) * stud_scale

static func remove(engine: Node, workspace: Node3D, part: MeshInstance3D) -> void:
	var ancestor := InstanceTree.parent(part)
	engine.BobuxInstance.wrap(part)._set(&"Parent", null)
	while ancestor != null and ancestor != workspace:
		var parent := InstanceTree.parent(ancestor)
		if Classes.derives_from(str(ancestor.get_meta("roblox_class", "")), "Model"):
			if _contains_part(ancestor): break
			engine.BobuxInstance.wrap(ancestor)._set(&"Parent", null)
		ancestor = parent

static func _contains_part(root: Node) -> bool:
	var pending := InstanceTree.children(root)
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		if Classes.derives_from(str(item.get_meta("roblox_class", "")), "BasePart"): return true
		pending.append_array(InstanceTree.children(item))
	return false
