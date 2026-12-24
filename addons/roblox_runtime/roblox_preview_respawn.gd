extends RefCounted
## Local Studio playtest timing only. A place without an explicit override
## keeps Bobux's existing delay. Never redirect authoritative online spawns.
## https://create.roblox.com/docs/reference/engine/classes/Players#RespawnTime
const TreeNames := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const KEY := "RespawnTime"
const DEFAULT := 2.35
const MAX_SECONDS := 3600.0


static func valid(raw: Variant) -> bool:
	return (raw is int or raw is float) and is_finite(float(raw)) and raw >= 0.0 and raw <= MAX_SECONDS


static func authored(service: Node) -> float:
	var props: Variant = service.get_meta("roblox_properties", {})
	if not props is Dictionary: return DEFAULT
	var seconds: Variant = service.get_meta(KEY, props.get(KEY, DEFAULT))
	return float(seconds) if valid(seconds) else DEFAULT


static func local_delay(body: CharacterBody3D) -> float:
	var world := body.get_parent()
	if not is_instance_valid(world) or not is_same(world.get_meta("_bobux_studio_workspace", false), true) \
			or not is_same(world.get_meta("_bobux_studio_playtest_simulating", false), true):
		return DEFAULT
	var model := TreeNames.workspace_root(world)
	if model == null: return DEFAULT
	var service: Node = model.get_service("Players")
	if not is_instance_valid(service) or service.get_parent() != model \
			or service.get_meta("roblox_class", "") != "Players" or not is_same(service.get_meta("is_roblox_service", false), true):
		return DEFAULT
	for node in [body, world, model, service]:
		if node.is_queued_for_deletion() or node.has_meta("room_id") or node.has_meta("bobux_network_role") or node.has_meta("_bobux_replica_workspace_id"):
			return DEFAULT
	var props: Variant = service.get_meta("roblox_properties", {})
	if not props is Dictionary or not is_same(service.get_meta("CharacterAutoLoads", props.get("CharacterAutoLoads", true)), true):
		return DEFAULT
	return authored(service)
