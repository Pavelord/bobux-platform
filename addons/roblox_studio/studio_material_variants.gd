@tool
extends RefCounted
## Studio only. Local procedural patterns are a separate authoring layer;
## foreign texture URLs never enter this renderer or the file picker.
## https://create.roblox.com/docs/reference/engine/classes/MaterialVariant
## https://create.roblox.com/docs/reference/engine/classes/BasePart#MaterialVariant
const Materials := preload("res://addons/rbxl_importer/material_cache.gd")
const Names := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const PART_KEY := "MaterialVariant"
const PATTERN := "BobuxPattern"
const BASE := "BaseMaterial"
const TILE := "StudsPerTile"
const PATTERNS := {"":"None", "brick":"Brick", "wood":"Wood grain", "wood_planks":"Planks", "fabric":"Fabric", "slate":"Slate", "stone":"Stone", "sand":"Sand", "metal":"Brushed metal", "foliage":"Foliage"}
const DEFAULTS := {"BaseMaterial":256, "StudsPerTile":10.0, "BobuxPattern":""}
const SOURCE := &"_bobux_variant_original"
const OVERRIDE := &"_bobux_variant_was_override"
const MARK := &"bobux_variant_pattern"
const QUEUED := &"_bobux_variant_dirty"
const GROUP := &"_bobux_studio_variant_parts"


static func get_value(node: Node, key: String) -> Variant:
	var props: Variant = node.get_meta("roblox_properties", {})
	var fallback: Variant = DEFAULTS.get(key, "")
	if not props is Dictionary: return fallback
	return node.get_meta(key, props.get(key, fallback))


static func base_name(value: Variant) -> String:
	if value is String or value is StringName:
		var label := str(value).trim_prefix("Enum.Material.")
		return label if Materials.NAMED_MATERIAL_ENUMS.has(label) else ""
	if (value is float or value is int) and is_finite(float(value)) and value == floorf(float(value)):
		var key: Variant = Materials.NAMED_MATERIAL_ENUMS.find_key(int(value))
		if key is String: return key
	return ""


static func can_target(host: Node, part: Node) -> bool:
	return is_instance_valid(part) and part is MeshInstance3D and not part.is_queued_for_deletion() \
		and part.is_in_group("studio_parts") and part.get_meta("roblox_class", "") == "Part" \
		and not part.get_meta("character_part", false) and not part.has_meta("bobux_part_details") \
		and not part.get_meta("is_spawn", false) and part.mesh != null and part.mesh.get_surface_count() == 1 \
		and is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(part)


static func _live(host: Node) -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() \
		and is_instance_valid(host.data_model) and host.is_ancestor_of(host.data_model) \
		and host.data_model.get_workspace() == host.placement_parent and is_instance_valid(host.placement_parent)


# Index only this document's service. Name is not enough: variants of two
# different base materials may legitimately share a label. An ambiguous
# duplicate of the same pair must never arbitrarily win by child order.
static func catalog(host: Node) -> Dictionary:
	var index := {}
	if not _live(host): return index
	var service: Node = host.data_model.get_service("MaterialService")
	if not is_instance_valid(service) or service.get_parent() != host.data_model: return index
	var stack: Array[Node] = [service]
	var dirty := _schedule.bind(host.get_instance_id())
	while not stack.is_empty():
		var entry: Node = stack.pop_back()
		if entry.is_queued_for_deletion(): continue
		if not entry.child_order_changed.is_connected(dirty): entry.child_order_changed.connect(dirty)
		stack.append_array(entry.get_children())
		if entry.get_meta("roblox_class", "") != PART_KEY: continue
		if not entry.renamed.is_connected(dirty): entry.renamed.connect(dirty)
		var base := base_name(get_value(entry, BASE))
		var label := Names.name_of(entry)
		if base.is_empty() or label.is_empty(): continue
		if not index.has(base): index[base] = {}
		var names: Dictionary = index[base]
		names[label] = null if names.has(label) else entry
	return index


static func _schedule(host_id: int) -> void:
	if not is_instance_id_valid(host_id): return
	var host := instance_from_id(host_id) as Node
	if not _live(host) or host.has_meta(QUEUED): return
	host.set_meta(QUEUED, true)
	_settle.call_deferred(host_id)


static func _settle(host_id: int) -> void:
	if not is_instance_id_valid(host_id): return
	var host := instance_from_id(host_id) as Node
	host.remove_meta(QUEUED)
	if not _live(host) or host.studio_playtest_active: return
	refresh(host)


static func refresh(host: Node) -> void:
	if not _live(host): return
	var index := catalog(host)
	for part in host.get_tree().get_nodes_in_group(GROUP):
		if can_target(host, part): _apply(host, part, index)


# Saved blocks may get all metadata before entering the workspace. Register
# only consumers with an explicit variant. Undo/reparent can detach them and
# reattach later; the shared update is coalesced once for a batch of parts.
static func track(host: Node, part: MeshInstance3D) -> void:
	if not is_instance_valid(host) or part == null: return
	var entered := _schedule.bind(host.get_instance_id())
	if str(get_value(part, PART_KEY)).is_empty():
		if part.tree_entered.is_connected(entered): part.tree_entered.disconnect(entered)
		if part.is_in_group(GROUP): part.remove_from_group(GROUP)
		_restore(part)
		return
	if not part.tree_entered.is_connected(entered): part.tree_entered.connect(entered)
	if not part.is_in_group(GROUP): part.add_to_group(GROUP)
	if part.is_inside_tree() and can_target(host, part): _apply(host, part, catalog(host))


static func _restore(part: MeshInstance3D) -> void:
	var current := part.material_override as StandardMaterial3D
	if current == null or not current.has_meta(SOURCE): return
	var previous := current.get_meta(SOURCE) as StandardMaterial3D
	part.material_override = previous if current.get_meta(OVERRIDE, false) else null


static func valid_tile(tile: Variant) -> bool:
	return (tile is float or tile is int) and is_finite(float(tile)) and tile >= 0.1 and tile <= 1024.0


static func _apply(host: Node, part: MeshInstance3D, index: Dictionary) -> void:
	var label: Variant = get_value(part, PART_KEY)
	var base := str(part.get_meta("material_type", "Plastic"))
	var variant: Node = index.get(base, {}).get(label) if label is String else null
	var pattern: Variant = get_value(variant, PATTERN) if is_instance_valid(variant) else ""
	var tile: Variant = get_value(variant, TILE) if is_instance_valid(variant) else null
	if not pattern is String or pattern.is_empty() or not PATTERNS.has(pattern) or not valid_tile(tile):
		_restore(part)
		return
	var current := part.get_active_material(0) as StandardMaterial3D
	if current == null: return
	if current.has_meta(SOURCE) and current.get_meta(MARK, "") == pattern and current.get_meta("bobux_texture_tile_studs", 0.0) == tile:
		Materials.sync_texture_scale(part, host._get_workspace_stud_scale())
		return
	_restore(part)
	var original := part.get_active_material(0) as StandardMaterial3D
	if original == null: return
	var material := original.duplicate(false) as StandardMaterial3D
	# Explicit, allowlisted procedural generator only; this never calls the
	# importer's asset lookup, remote endpoints, or any user-supplied path.
	material.albedo_texture = host.rbxl_material_cache._get_surface_pattern_texture(pattern)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = false
	material.set_meta(MARK, pattern)
	material.set_meta(SOURCE, original)
	material.set_meta(OVERRIDE, part.material_override != null)
	material.set_meta("bobux_texture_tile_studs", float(tile))
	part.material_override = material
	Materials.sync_texture_scale(part, host._get_workspace_stud_scale())
