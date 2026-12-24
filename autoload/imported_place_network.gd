extends Node
## A room owns one imported DataModel. Clients receive its live instances, not
## another invocation of the place's server scripts. Native avatars keep their
## existing movement channel; authored teleports/forces originate here.

signal replica_ready(workspace: Node)

const DataModel = preload("res://addons/roblox_studio/roblox_data_model.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Physics = preload("res://addons/roblox_runtime/roblox_part_physics.gd")
const CollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const SoundRuntime = preload("res://addons/roblox_runtime/roblox_sound_runtime.gd")
const SeatAuthority = preload("res://addons/roblox_runtime/roblox_seat_authority.gd")
const RenderResourceLifecycle = preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd")
const StreamingIndex = preload("res://addons/roblox_runtime/roblox_streaming_index.gd")
const CharacterFrame = preload("res://scripts/player/humanoid/character_frame.gd")
const HumanoidStates = preload("res://scripts/player/humanoid/state_machine.gd")
const HumanoidConfigData = preload("res://scripts/player/humanoid/humanoid_config.tres")
const HUMANOID_COMMANDS := ["move_to", "move_to_part", "set_humanoid_move", "request_humanoid_state", "set_humanoid_property", "set_humanoid_state_enabled", "set_lua_root_cframe", "set_lua_body_position"]
const ROOT_FRAME_CAPABILITY := "root_frame_v1"
const ROOT_FRAME_ACK := "__bobux_root_frame_ack_v1"
const ACTOR_FRAME_MESSAGE := "__bobux_character_actor_v1"
const MOVE_FINISHED_MESSAGE := "__bobux_move_finished_v1"
const TELEPORT_COMMANDS := ["set_lua_root_cframe", "set_lua_body_position"]
const MOVEMENT_COMMANDS := ["move_to", "move_to_part", "set_humanoid_move"]
const SERVICES = ["Workspace", "Players", "Lighting", "ReplicatedStorage", "ReplicatedFirst", "StarterPack", "StarterPlayer", "StarterGui", "Teams"]
const CHUNK_BYTES = 12000
const MAX_TRANSFER_BYTES = 32 * 1024 * 1024
const BACKGROUND_DECODE_BYTES := 1024 * 1024
const MAX_BACKGROUND_DECODE_RAW := 64 * 1024 * 1024
const MAX_BACKGROUND_DECODE_JOBS := 32
const SNAPSHOT_REQUEST := "__bobux_snapshot_pages_v1"
const WINDOW_SNAPSHOT_REQUEST := "__bobux_snapshot_window_v2"
const SPATIAL_SNAPSHOT_REQUEST := "__bobux_spatial_snapshot_v1"
const SNAPSHOT_PAGE_ACK := "__bobux_snapshot_page_ack_v1"
const SNAPSHOT_RECORDS_PER_PAGE := 384
const SNAPSHOT_PAGE_BYTES := 512 * 1024
const SNAPSHOT_WINDOW_PAGES := 2
const SNAPSHOT_WINDOW_BYTES := 1024 * 1024
const SNAPSHOT_FRAME_BUDGET_US := 3000
# During the covered initial world load there is no interactive 3D frame.
# Use the same bounded extra CPU slice as the map builder. Live updates
# and ordinary server serialization retain their existing 3ms budget.
const INITIAL_SNAPSHOT_APPLY_BUDGET_US := 10000
const LARGE_REPLICA_INSTANCES := 8192
const ROOM_CAPTURE_BUDGET_US := 3500
const WORKSPACE_STAMP := &"_bobux_replica_workspace_id"
const WEBSOCKET_CONTROL_RESERVE_BYTES = 8192
const STREAM_INTEREST_INTERVAL_USEC := 250000
var _rooms: Dictionary = {}
var _subscriptions: Dictionary = {}
var _client: Dictionary = {}
var _incoming: Dictionary = {}
var _decode_queue: Array = []
var _decode_queued_raw := 0
var _decode_worker: Thread
var _decode_active: Dictionary = {}
var _pending: Array = []
var _outgoing: Array = []
var _elapsed := 0.0
var _generation := 0
var _next_transfer_id := 0
var _next_snapshot_peer := 0
var _next_capture_room := 0
var _applying := false
var _serializer := DataModel.new()
var _request_id := 0
var _remote_requests := {}
var _remote_rate := {}
var _retired: Array[Node] = []
var _replica_asset_downloads: Dictionary = {}
var _seat_drivers: Dictionary = {}
var _humanoid_command_sequence := 0
var _humanoid_moves: Dictionary = {}
var _pending_humanoid_commands: Dictionary = {}
var _humanoid_actor_sequence := 0
var _tool_input_origin:Dictionary={}
var _applying_tool_state:Dictionary={}

func _humanoid_actor_token(character: Node) -> int:
	var token := int(character.get_meta("_bobux_humanoid_actor_token", 0))
	if token <= 0:
		_humanoid_actor_sequence += 1
		token = _humanoid_actor_sequence
		character.set_meta("_bobux_humanoid_actor_token", token)
	return token

func retire_tree(branch: Node) -> void:
	# Call after stopping this branch's scripts. Free leaves in small batches;
	# destroying thousands of render/physics resources in one frame stalls Leave.
	if not is_instance_valid(branch): return
	branch.process_mode = Node.PROCESS_MODE_DISABLED
	if branch.get_parent() != null: branch.get_parent().remove_child(branch)
	var queue: Array[Node] = [branch]
	var index := 0
	while index < queue.size():
		queue.append_array(queue[index].get_children())
		index += 1
	_retired.append_array(queue)

func _free_retired_node(node: Node) -> void:
	# Godot frees MeshInstance surface overrides before its rendering instance.
	# With several overrides the remaining renderer entries can then query a
	# material RID already freed by an earlier slot (godotengine/godot#85817).
	# Detach this instance while holding its resources, then destroy the node.
	# Never clear a shared Mesh's embedded materials or mutate Material resources.
	var held: Array[Resource] = RenderResourceLifecycle.detach_render_instance(node)
	node.free()
	# `held` is released after the rendering instance no longer exists.

func networked() -> bool:
	if not multiplayer.has_multiplayer_peer(): return false
	var transport := multiplayer.multiplayer_peer
	return is_instance_valid(transport) and not transport is OfflineMultiplayerPeer and transport.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func workspace_for(context: Node) -> Node:
	return get_node("/root/LuaScriptEngine")._resolve_workspace_node(get_tree().root, context)

func role(context: Node) -> String:
	if not is_instance_valid(context): return ""
	var workspace := workspace_for(context)
	return str(workspace.get_meta("bobux_network_role", "")) if is_instance_valid(workspace) else ""

func script_allowed(context: Node, realm: String) -> bool:
	var mode := role(context)
	if mode.is_empty(): return true # Studio/offline Play still runs both realms.
	if mode == "server": return realm != "client"
	var workspace := workspace_for(context)
	if realm != "client" or not workspace.get_meta("bobux_replica_ready", false):
		return false
	if _client.get("pending_page_scripts", {}).has(str(context.get_meta("roblox_ref", ""))):
		return false
	if workspace.get_meta(LuaScriptEngine.CLIENT_LOAD_META, "") == "loading":
		var model := InstanceTree.workspace_root(workspace)
		return model != null and InstanceTree.is_ancestor(model.get_service("ReplicatedFirst"), context)
	return true

func prepare(workspace: Node, room: String) -> void:
	if not networked() or room.is_empty(): return
	workspace.set_meta("bobux_network_role", "server" if multiplayer.is_server() else "client")
	workspace.set_meta("bobux_replica_ready", false)
	if not multiplayer.is_server(): LuaScriptEngine.begin_initial_client_load(workspace)
	if workspace.has_meta("bobux_replica_error"):
		workspace.remove_meta("bobux_replica_error")
	workspace.set_meta("room_id", room)
	# Physics/GUI setup in older builders could create an offline LocalPlayer
	# before the network role was known. It is not a real room participant.
	var services: Dictionary = get_node("/root/LuaScriptEngine")._ensure_roblox_service_nodes(get_tree().root, workspace)
	var offline: Node = services.Players.get_node_or_null("LocalPlayer")
	if offline != null and int(offline.get_meta("bobux_peer_id", 0)) == 0 and bool(offline.get_meta("bobux_runtime_generated", false)):
		services.Players.remove_child(offline)
		offline.queue_free()

func register_workspace(workspace: Node, room: String) -> void:
	if role(workspace).is_empty(): return
	var engine := get_node("/root/LuaScriptEngine")
	var services: Dictionary = engine._ensure_roblox_service_nodes(get_tree().root, workspace)
	var roots := {}
	for service in SERVICES:
		# An optional service can be absent in Edit. The room still needs a
		# stable root for teams created by scripts after clients join.
		var service_node: Node = services.get(service)
		if service == "Teams":
			service_node = services.Players.get_parent().ensure_service("Teams")
		if is_instance_valid(service_node): roots["$" + service] = service_node
	if multiplayer.is_server():
		var root_ids := {}
		for key in roots:
			root_ids[roots[key].get_instance_id()] = key
		var stream_settings := StreamingIndex.settings(workspace.get_meta("roblox_properties", {}), float(workspace.get_meta("roblox_stud_scale", 1.0)))
		_rooms[room] = {
			"workspace": workspace, "roots": roots, "root_ids": root_ids, "records": {}, "nodes": {},
			"priority": {}, "large": int(workspace.get_meta("roblox_manifest", {}).get("total_instances", 0)) >= LARGE_REPLICA_INSTANCES,
			"stream_settings": stream_settings,
		}
	else:
		_generation += 1
		_client = {"room": room, "workspace": workspace, "roots": roots, "nodes": roots.duplicate(), "token": _generation, "seen": {}, "ready": false, "streamed_out": {}}
		_incoming.clear()
		_clear_decode_queue()
		_pending.clear()
		_index_existing(_client, roots)
		var existing_actor: Variant = _client.nodes.get("character:%d" % multiplayer.get_unique_id())
		if is_instance_valid(existing_actor): _client["command_actor_id"] = existing_actor.get_instance_id()
		_request_initial_snapshot(false)

func unregister_workspace(workspace: Node) -> void:
	for peer in _pending_humanoid_commands.keys():
		_pending_humanoid_commands[peer] = (_pending_humanoid_commands[peer] as Array).filter(func(command): return command.workspace != workspace)
		if _pending_humanoid_commands[peer].is_empty(): _pending_humanoid_commands.erase(peer)
	for peer in _humanoid_moves.keys():
		if _humanoid_moves[peer].get("workspace") == workspace:
			_humanoid_moves.erase(peer)
	for room in _rooms.keys():
		if _rooms[room].workspace != workspace: continue
		_rooms.erase(room)
		for peer in _subscriptions.keys():
			if _subscriptions[peer].room == room:
				_subscriptions.erase(peer)
				_remote_rate.erase(peer)
		_outgoing = _outgoing.filter(func(packet): return _subscriptions.has(int(packet[0])))
	if _client.get("workspace") == workspace:
		_client = {}
		_generation += 1
		_pending.clear()
		_incoming.clear()
		_clear_decode_queue()

func mark_changed(node: Node, property_name: String = "") -> void:
	if _applying or not is_instance_valid(node): return
	if node.has_method("face_property") and property_name=="LocalTransparencyModifier": return
	# Poses are sampled separately. Rebuilding a part, its mesh children and
	# collision shapes for every CFrame assignment made moving disasters stall.
	if not (node is Node3D and property_name in ["CFrame", "Position", "Rotation", "Orientation"]):
		node.set_meta("_bobux_replication_revision", int(node.get_meta("_bobux_replication_revision", 0)) + 1)
	if node.has_meta(WORKSPACE_STAMP):
		var workspace: Variant = instance_from_id(int(node.get_meta(WORKSPACE_STAMP)))
		if is_instance_valid(workspace):
			var state: Dictionary = _rooms.get(str(workspace.get_meta("room_id", "")), {})
			var ref := str(node.get_meta("roblox_ref", ""))
			if state.get("workspace") == workspace and state.nodes.get(ref) == node:
				state.priority[ref] = node

func _room_for_peer(peer: int) -> String:
	return str(get_node("/root/NetworkManager").get_peer_room_id(peer))

func _id(node: Node, roots: Dictionary) -> String:
	for key in roots:
		if roots[key] == node: return key
	var ref := str(node.get_meta("roblox_ref", ""))
	if ref.is_empty():
		ref = "net:%d" % node.get_instance_id()
		node.set_meta("roblox_ref", ref)
	return ref

func _walk(state: Dictionary) -> Array:
	var result: Array = []
	for key in state.roots:
		var root: Node = state.roots[key]
		var queue: Array = [root]
		var index := 0
		while index < queue.size():
			var node: Node = queue[index]
			index += 1
			if node.is_queued_for_deletion(): continue
			result.append(node)
			# Legacy places use Lighting as a server-side model library. Clients
			# already have its authored templates; only live Workspace clones and
			# Lighting's own properties belong in the room stream.
			if key == "$Lighting": continue
			_append_replica_children(node, queue)
	var actor_branches: Array = []
	for character in _room_characters(state):
		for child in character.get_children():
			if _replicated_character_child(child): actor_branches.append(child)
	var index := 0
	while index < actor_branches.size():
		var node: Node = actor_branches[index]
		index += 1
		if node.is_queued_for_deletion(): continue
		result.append(node)
		_append_replica_children(node, actor_branches)
	return result

func _append_replica_children(node: Node, queue: Array) -> void:
	for child in node.get_children():
		# The native body uses its own channel. Authored Tools under it still
		# belong to the replicated Instance tree.
		if child is CharacterBody3D:
			if child.is_in_group("roblox_live_characters"): continue
			for authored in child.get_children():
				if _replicated_character_child(authored): queue.append(authored)
		elif _replica_child_visible(child):
			queue.append(child)

func _replica_child_visible(node: Node) -> bool:
	if bool(node.get_meta("roblox_face_decal", false)):
		return false
	# Authored Bobux Place parts already exist on every peer through the
	# agreed map revision. An Instance snapshot lacks their mesh, compound
	# physics and local decoration state, so keep their native baseline.
	if node.has_meta("bobux_part_details"):
		return false
	var kind := str(node.get_meta("roblox_class", ""))
	if node is Camera3D and kind == "Camera" and preload("res://addons/roblox_runtime/roblox_instance_tree.gd").viewport_frame_ancestor(node) != null:
		return false
	return not kind.is_empty()

func _replicated_character_child(node: Node) -> bool:
	return not node.has_meta("bobux_character_part_proxy") and node.get_meta("roblox_class", "") != "Humanoid" and _replica_child_visible(node)

func _room_characters(state: Dictionary) -> Array[Node]:
	var result: Array[Node] = []
	for character in get_tree().get_nodes_in_group("roblox_live_characters"):
		if character is CharacterBody3D and not character.is_queued_for_deletion() and workspace_for(character) == state.workspace:
			result.append(character)
	return result

func _belongs_to_replica(node: Node, state: Dictionary) -> bool:
	if not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	var cursor := node
	var child: Node
	while cursor != null:
		var root_name: String = state.root_ids.get(cursor.get_instance_id(), "")
		if not root_name.is_empty():
			return root_name != "$Lighting" or cursor == node
		if cursor is CharacterBody3D:
			if child == null or not _replicated_character_child(child): return false
			if cursor.is_in_group("roblox_live_characters") and workspace_for(cursor) == state.workspace: return true
		elif not _replica_child_visible(cursor):
			return false
		child = cursor
		cursor = cursor.get_parent()
	return false

func _index_existing(state: Dictionary, roots: Dictionary) -> void:
	for node in _walk(state): state.nodes[_id(node, roots)] = node
	_index_characters(state)

func track_character(character: Node, workspace: Node) -> void:
	if not is_instance_valid(character) or not is_instance_valid(workspace): return
	character.set_meta("bobux_workspace_instance_id", workspace.get_instance_id())
	character.set_meta("roblox_class", "Model")
	if not character.has_meta("Name"): character.set_meta("Name", "Character")
	character.add_to_group("roblox_live_characters")
	InstanceTree.bind_character(character, workspace)
	if not _client.is_empty() and _client.workspace == workspace:
		_index_characters(_client)
		if character.is_multiplayer_authority():
			var previous_id := int(_client.get("command_actor_id", 0))
			if previous_id > 0 and previous_id != character.get_instance_id():
				if bool(_client.get("awaiting_local_actor", false)) and int(_client.get("actor_previous_body_id", 0)) == previous_id:
					_client["actor_waiting"] = false
					_client.erase("awaiting_local_actor")
					_client.erase("actor_previous_body_id")
				else:
					_client["actor_waiting"] = true
					_client["awaiting_remote_actor"] = true
					_client.erase("humanoid_command_queue")
			_client["command_actor_id"] = character.get_instance_id()
			_flush_character_commands()
		_refresh_seat_views()
		_apply_waiting_seat_command()

func _index_characters(state: Dictionary) -> void:
	for character in get_tree().get_nodes_in_group("roblox_live_characters"):
		if workspace_for(character) != state.workspace: continue
		var peer := character.get_multiplayer_authority()
		var ref := "character:%d" % peer
		character.set_meta("roblox_ref", ref)
		state.nodes[ref] = character
		for child in character.get_children():
			if child.has_meta("bobux_character_part_proxy") or str(child.get_meta("roblox_class", "")) == "Humanoid":
				var child_ref := ref + ":" + str(child.name)
				child.set_meta("roblox_ref", child_ref)
				state.nodes[child_ref] = child
		var player: Variant = state.nodes.get("player:%d" % peer)
		if not is_instance_valid(player): continue
		var previous := int(player.get_meta("bobux_character_instance_id", 0))
		player.set_meta("bobux_character_instance_id", character.get_instance_id())
		character.set_meta("bobux_player_instance_id", player.get_instance_id())
		if previous != character.get_instance_id():
			character.set_meta("Name", InstanceTree.name_of(player))
		if previous != character.get_instance_id() and not multiplayer.is_server():
			var instance = LuaScriptEngine.BobuxInstance.wrap(player)
			instance._shared_event("CharacterAdded").Fire(LuaScriptEngine.BobuxInstance.wrap(character))
			instance.Changed.Fire("Character")

func _private_owner(node: Node) -> int:
	var cursor := node
	var private_branch := false
	while cursor != null:
		var cls := str(cursor.get_meta("roblox_class", ""))
		if cls in ["PlayerGui", "PlayerScripts", "Backpack", "StarterGear"]: private_branch = true
		if cls == "Player": return int(cursor.get_meta("bobux_peer_id", 0)) if private_branch else 0
		cursor = cursor.get_parent()
	return 0

func _remote_instance_node(value:Variant)->Node:
	return value if value is Node else (value.node if value is LuaScriptEngine.BobuxInstance and is_instance_valid(value.node) else null)

func _remote_instance_value(ref:String,state:Dictionary,sender:int)->Variant:
	var node:Variant=state.nodes.get(ref,state.roots.get(ref))
	if not is_instance_valid(node) or node.is_queued_for_deletion():return null
	if multiplayer.is_server() and sender>1:
		if not state.get("records",{}).has(ref) and not state.roots.has(ref):return null
		var owner:=_private_owner(node)
		if owner!=0 and owner!=sender:return null
	return LuaScriptEngine.BobuxInstance.wrap(node)

func _remote_attribute_value(value:Dictionary)->Variant:
	var decoded:Variant=preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(value)
	return LuaScriptEngine.BobuxCFrame.new(decoded) if decoded is Transform3D else decoded

func _pack_remote_handle(handle:RefCounted,state:Dictionary)->Dictionary:
	var target:Node=handle.target_node()
	var ref:String=_id(target,state.roots) if target!=null else handle._lookup_ref
	var token:String=handle._wire_token
	var identity:String=handle._wire_identity if not handle._wire_identity.is_empty() else handle._ref
	var private:=false
	var cursor:=target
	while cursor!=null:
		if str(cursor.get_meta("roblox_class","")) in ["ServerStorage","ServerScriptService"]:private=true
		cursor=cursor.get_parent()
	var owner:int=_private_owner(target) if target!=null else 0
	if multiplayer.is_server() and not identity.is_empty():
		if not state.has("handle_caps"):state.handle_caps={};state.handle_tokens={}
		token=str(state.handle_tokens.get(identity,""))
		if token.is_empty():
			if state.handle_caps.size()>=4096:return {}
			token=Crypto.new().generate_random_bytes(24).hex_encode()
			state.handle_tokens[identity]=token
			state.handle_caps[token]={"ref":ref,"identity":identity,"target":weakref(target) if target!=null else null}
	return {"identity":identity,"ref":ref,"token":token,"private":private,"owner":owner}

func _handle_in_replication_tree(target:Node,state:Dictionary)->bool:
	var cursor:=target
	while is_instance_valid(cursor):
		if cursor in state.roots.values():return true
		cursor=cursor.get_parent()
	return false

func _unpack_remote_handle(data:Variant,state:Dictionary,sender:int)->Dictionary:
	if not data is Dictionary or data.size()!=5:return {"ok":false}
	for key in ["identity","ref","token"]:
		if not data.get(key) is String or data[key].length()>512:return {"ok":false}
	if not data.get("private") is bool or not data.get("owner") is int:return {"ok":false}
	var identity:String=data.identity
	var wire_identity:String=identity
	var ref:String=data.ref
	var target:Node=null
	if identity.is_empty():
		if not ref.is_empty() or not data.token.is_empty():return {"ok":false}
	elif multiplayer.is_server():
		if not data.token.is_empty():
			var cap:Dictionary=state.get("handle_caps",{}).get(data.token,{})
			if cap.is_empty() or cap.ref!=ref or cap.identity!=identity:return {"ok":false}
			target=cap.target.get_ref() if cap.target is WeakRef else null
			# Native returned private handle keeps identity but has no local target.
			if target!=null and not _handle_in_replication_tree(target,state):target=null
		else:
			var instance:Variant=_remote_instance_value(ref,state,sender)
			if instance!=null:
				target=instance.node
				identity=preload("res://addons/roblox_runtime/roblox_instance_handle.gd").from_node(target)._ref
			else:
				# Unknown client-local identity never searches hidden server trees.
				identity="client:%d:%s"%[sender,identity]
				ref=""
		wire_identity=identity
	else:
		target=state.nodes.get(ref,state.roots.get(ref))
		var prefix:String="client:%d:"%multiplayer.get_unique_id()
		if identity.begins_with(prefix):identity=identity.trim_prefix(prefix)
	var handle:=preload("res://addons/roblox_runtime/roblox_instance_handle.gd").new(identity,target)
	handle._lookup_ref=ref
	handle._wire_token=data.token
	handle._wire_identity=wire_identity
	handle._network_scope=weakref(state.workspace)
	handle._network_denied=not multiplayer.is_server() and (data.private or (data.owner!=0 and data.owner!=multiplayer.get_unique_id()))
	return {"ok":true,"value":handle}

func resolve_remote_handle(workspace:Node,ref:String)->Node:
	if ref.is_empty():return null
	var state:Dictionary=_client if not multiplayer.is_server() else _rooms.get(str(workspace.get_meta("room_id","")),{})
	if state.is_empty() or state.workspace!=workspace:return null
	var target:Variant=state.nodes.get(ref,state.roots.get(ref))
	return target if is_instance_valid(target) and not target.is_queued_for_deletion() else null

func _pack_value(value: Variant, state: Dictionary, depth: int = 0) -> Variant:
	if depth > 20: return null
	if preload("res://addons/roblox_runtime/roblox_lua_string.gd").is_value(value):return preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value)
	if value is Object and is_instance_valid(value) and value.has_method("_bobux_attribute_payload"):
		return value._bobux_attribute_payload()
	if value is Object:
		var target: Node = value if value is Node else (value.node if value is LuaScriptEngine.BobuxInstance else null)
		return {"$instance": _id(target, state.roots)} if is_instance_valid(target) else null
	if value is Callable or value is Signal or value is RID: return null
	if value is Dictionary:
		var out := {}
		for key in value:
			if key is String or key is StringName or key is int or key is float: out[str(key) if key is StringName else key] = _pack_value(value[key], state, depth + 1)
		return out
	if value is Array:
		var out := []
		for item in value: out.append(_pack_value(item, state, depth + 1))
		return out
	if value is String:
		var folder := str(state.workspace.get_meta("bobux_map_asset_folder", ""))
		if not folder.is_empty() and value.begins_with(folder + "/"): return "$asset:" + value.substr(folder.length() + 1)
	return value

func _unpack_value(value: Variant, state: Dictionary) -> Variant:
	if value is Dictionary:
		if value.has("__bobux_attribute_type"):
			# Incoming client tables cannot mint references into server-only trees.
			# Bidirectional handle capabilities need a separate validated wire type.
			if value.get("__bobux_attribute_type")=="InstanceHandle" and multiplayer.is_server(): return value.duplicate(true)
			var decoded: Variant = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(value)
			return LuaScriptEngine.BobuxCFrame.new(decoded) if decoded is Transform3D else decoded
		if value.has("$instance"):
			var ref := str(value["$instance"])
			var target: Variant = state.nodes.get(ref)
			# A transaction can install the referencing instance before its target.
			# Keep the referent so Instance properties can resolve it after hydration.
			return LuaScriptEngine.BobuxInstance.wrap(target) if is_instance_valid(target) else ref
		var out := {}
		for key in value: out[key] = _unpack_value(value[key], state)
		return out
	if value is Array:
		var out := []
		for item in value: out.append(_unpack_value(item, state))
		return out
	if value is String and value.begins_with("$asset:"):
		var relative_path := _safe_replica_asset_path(value.trim_prefix("$asset:"))
		var folder := str(state.workspace.get_meta("bobux_map_asset_folder", "")).strip_edges()
		if relative_path.is_empty(): return value
		if folder.is_empty(): return value
		var local_path := folder.path_join(relative_path)
		_ensure_replica_asset_download(state.workspace, relative_path, local_path)
		return local_path
	return value

func _safe_replica_asset_path(value: String) -> String:
	var clean := value.strip_edges().replace("\\", "/")
	if clean.is_empty() or clean.begins_with("/") or clean.contains(":"):
		return ""
	for segment in clean.split("/"):
		if segment.is_empty() or segment == "." or segment == "..":
			return ""
	return clean

func _ensure_replica_asset_download(workspace: Node, relative_path: String, local_path: String) -> void:
	if FileAccess.file_exists(local_path) or _replica_asset_downloads.has(local_path):
		return
	var urls: Dictionary = workspace.get_meta("bobux_map_asset_urls", {})
	var asset_url := str(urls.get(relative_path, urls.get(relative_path.get_file(), ""))).strip_edges()
	if asset_url.is_empty():
		return
	var cloud := get_node_or_null("/root/CloudAPI")
	if cloud == null or not cloud.has_method("download_map_asset_file"):
		return
	_replica_asset_downloads[local_path] = true
	if relative_path.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp", "tga", "wav", "ogg", "mp3", "oga"]:
		var media := get_node_or_null("/root/MapMediaStream")
		if media != null:
			media.expect_file(local_path)
	_download_replica_asset(local_path, asset_url)

func _download_replica_asset(local_path: String, asset_url: String) -> void:
	var cloud := get_node_or_null("/root/CloudAPI")
	var result: Dictionary = {}
	for attempt in range(3):
		if cloud == null or not is_instance_valid(cloud):
			break
		result = await cloud.download_map_asset_file(asset_url, local_path)
		if bool(result.get("ok", false)):
			break
		if attempt < 2:
			await get_tree().create_timer(0.5 * float(attempt + 1)).timeout
	_replica_asset_downloads.erase(local_path)
	if bool(result.get("ok", false)):
		var media := get_node_or_null("/root/MapMediaStream")
		if media != null:
			media.file_available(local_path)
	else:
		var media := get_node_or_null("/root/MapMediaStream")
		if media != null:
			media.file_failed(local_path)
		push_warning("[ImportedPlaceNetwork] Could not fetch replica map asset '%s': %s" % [local_path.get_file(), str(result.get("error", "download failed"))])

func _record(node: Node, state: Dictionary) -> Dictionary:
	var cls := str(node.get_meta("roblox_class", "Instance"))
	# Packing below copies the nested values and converts object references.
	var props: Dictionary = _serializer._serialize_node_properties(node, cls, true, false)
	# Luau scalar properties and instance references may be newer than the
	# original import manifest. Never serialize callbacks or native object IDs.
	for key in node.get_meta_list():
		var label := str(key)
		if not label.is_empty() and label.left(1) == label.left(1).to_upper() and label.left(1) != "_" and label not in ["OnServerInvoke", "OnClientInvoke", "OnInvoke"]:
			props[label] = node.get_meta(key)
	# Authored properties may still contain Source from the converter, and the
	# metadata loop above can reintroduce it even when entry.source is omitted.
	# Replicate script identity/state, never server source through properties.
	# Client-executing Script/LocalScript and ModuleScript use the source field.
	if cls in ["Script", "LocalScript", "ModuleScript"]:
		for key in ["Source", "source", "code", "lua_source", "original_source"]:
			props.erase(key)
	if cls in ["Decal","Texture"]: props.erase("LocalTransparencyModifier")
	if cls == "ViewportFrame":
		# The client receives the render pose while CurrentCamera is a local
		# reference. A ViewportCamera child can still replicate in its own right.
		var camera: Variant = LuaScriptEngine.BobuxInstance.wrap(node)._get(&"CurrentCamera")
		if camera != null and is_instance_valid(camera.node) and camera.node is Camera3D:
			props["BobuxViewportPose"] = preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").camera_pose(camera.node)
		props.erase("CurrentCamera")
	if node is Node3D:
		props["BobuxTemplateOnly"] = not node.visible
		if node is MeshInstance3D and node.mesh != null: props["BobuxDeferredGeometry"] = false
	var entry := {"ref": _id(node, state.roots), "class": cls, "name": str(node.get_meta("Name", node.get_meta("block_name", node.name))), "parent_ref": _id(node.get_parent(), state.roots) if node.get_parent() != null else "", "properties": _pack_value(props, state), "owner": _private_owner(node), "revision": int(node.get_meta("_bobux_replication_revision", 0))}
	if cls == "Player":
		entry["peer"] = int(node.get_meta("bobux_peer_id", 0))
		var groups: Dictionary = node.get_meta("_bobux_room_groups", {})
		if not groups.is_empty(): entry["groups"] = groups
	if cls in ["LocalScript", "ModuleScript"] or (cls=="Script" and preload("res://addons/roblox_runtime/roblox_script_execution.gd").run_context(props)==2):
		entry["source"] = str(node.get_meta("code", node.get_meta("lua_source", "")))
		entry["disabled"] = not preload("res://addons/roblox_runtime/roblox_script_execution.gd").enabled(node)
	if node is Node3D: entry["pose"] = node.transform
	return entry

func _capture(state: Dictionary, report_changes: bool = true) -> Array:
	var scan := {"records": {}, "nodes": {}, "changes": {}}
	if not state.stream_settings.is_empty(): scan["stream_index"] = StreamingIndex.new()
	for node in _walk(state):
		_capture_node(node, state, scan, report_changes)
	if report_changes:
		for ref in state.records:
			if not scan.records.has(ref):
				scan.changes[ref] = ["remove", ref, int(state.records[ref].get("owner", 0))]
	return _commit_capture(state, scan)

func _capture_node(node: Node, state: Dictionary, scan: Dictionary, report_changes: bool = true) -> void:
	var ref := _id(node, state.roots)
	scan.nodes[ref] = node
	var old: Dictionary = state.records.get(ref, {})
	var parent := node.get_parent()
	var parent_ref := _id(parent, state.roots) if parent != null else ""
	if scan.has("stream_index"): scan.stream_index.record(ref, parent_ref, node)
	var revision := int(node.get_meta("_bobux_replication_revision", 0))
	if state.get("large", false) and int(node.get_meta(WORKSPACE_STAMP, 0)) != state.workspace.get_instance_id():
		node.set_meta(WORKSPACE_STAMP, state.workspace.get_instance_id())
	if old.is_empty() or int(old.get("revision", -1)) != revision or old.get("parent_ref") != parent_ref:
		var owner := _private_owner(node)
		# Only retain the comparison stamp. The tree owns the properties.
		var stamp := {"parent_ref": parent_ref, "revision": revision, "owner": owner}
		if node is Node3D:
			stamp["pose"] = node.transform
		scan.records[ref] = stamp
		if report_changes:
			scan.changes[ref] = ["put", ref, owner]
	else:
		scan.records[ref] = old
		if node is Node3D and not node.transform.is_equal_approx(old.get("pose", Transform3D.IDENTITY)):
			var updated := old.duplicate(false)
			updated.pose = node.transform
			scan.records[ref] = updated
			if report_changes:
				scan.changes[ref] = ["pose", ref, node.transform, int(old.get("owner", 0))]

func _commit_capture(state: Dictionary, scan: Dictionary) -> Array:
	state.records = scan.records
	state.nodes = scan.nodes
	if scan.has("stream_index"): state["stream_index"] = scan.stream_index
	_index_characters(state)
	return scan.changes.values()

func _start_sliced_capture(state: Dictionary) -> void:
	if state.has("capture"):
		return
	var stack: Array = []
	for character in _room_characters(state):
		stack.append([character, 0])
	var root_nodes: Array = state.roots.values()
	root_nodes.reverse()
	for node in root_nodes:
		stack.append([node, -1])
	state["capture"] = {
		"stack": stack, "records": {}, "nodes": {}, "changes": {}, "discard_cursor": 0,
		"report_changes": not state.records.is_empty(),
		"started_usec": Time.get_ticks_usec(), "max_slice_usec": 0,
	}
	if not state.stream_settings.is_empty(): state.capture["stream_index"] = StreamingIndex.new()

func _service_room_captures() -> void:
	var rooms := _rooms.keys()
	if rooms.is_empty():
		return
	var deadline := Time.get_ticks_usec() + ROOM_CAPTURE_BUDGET_US
	var serviced := 0
	while serviced < rooms.size() and Time.get_ticks_usec() < deadline:
		var room: String = rooms[_next_capture_room % rooms.size()]
		_next_capture_room = (_next_capture_room + 1) % rooms.size()
		serviced += 1
		var state: Dictionary = _rooms[room]
		if not (state.get("large", false) or state.has("capture")) or not is_instance_valid(state.workspace):
			continue
		_capture_priority_updates(room, state, mini(deadline, Time.get_ticks_usec() + 1000))
		if state.has("capture"):
			_continue_sliced_capture(room, state, deadline)

func _capture_priority_updates(room: String, state: Dictionary, deadline: int) -> void:
	var priority: Dictionary = state.priority
	if priority.is_empty():
		return
	var scan: Dictionary = state.get("capture", {})
	var changes := {}
	var current := {"records": state.records, "nodes": state.nodes, "changes": changes}
	while not priority.is_empty() and Time.get_ticks_usec() < deadline:
		# Limit the number of dirty nodes examined per call. Preserve the rest
		# for the next server frame without scanning the surrounding map.
		var ref := ""
		for key in priority:
			ref = key
			break
		var node: Variant = priority[ref]
		priority.erase(ref)
		if is_instance_valid(node) and _belongs_to_replica(node, state):
			_capture_node(node, state, current)
			if scan.get("nodes", {}).has(ref):
				scan.records[ref] = state.records[ref]
				scan.changes.erase(ref)
		elif state.records.has(ref):
			changes[ref] = ["remove", ref, int(state.records[ref].get("owner", 0))]
			state.records.erase(ref)
			state.nodes.erase(ref)
			if not scan.is_empty():
				scan.records.erase(ref)
				scan.nodes.erase(ref)
				scan.changes.erase(ref)
	_dispatch_room_changes(room, state, changes.values())

func _continue_sliced_capture(room: String, state: Dictionary, deadline: int) -> void:
	var scan: Dictionary = state.capture
	var slice_started := Time.get_ticks_usec()
	var stack: Array = scan.stack
	while not stack.is_empty() and Time.get_ticks_usec() < deadline:
		var frame: Array = stack.back()
		var node: Variant = frame[0]
		if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
			stack.pop_back()
			continue
		var index: int = frame[1]
		if index == -1:
			frame[1] = 0
			if _belongs_to_replica(node, state):
				_capture_node(node, state, scan, scan.report_changes)
			if node == state.roots.get("$Lighting"):
				stack.pop_back()
			continue
		if index >= node.get_child_count():
			stack.pop_back()
			continue
		frame[1] += 1
		var child: Node = node.get_child(index)
		if node is CharacterBody3D:
			if _replicated_character_child(child): stack.append([child, -1])
		elif child is CharacterBody3D:
			if not child.is_in_group("roblox_live_characters"): stack.append([child, 0])
		elif _replica_child_visible(child):
			stack.append([child, -1])
	if not stack.is_empty() or Time.get_ticks_usec() >= deadline:
		scan.max_slice_usec = maxi(scan.max_slice_usec, Time.get_ticks_usec() - slice_started)
		return
	if not scan.has("old_refs"):
		scan["old_refs"] = state.records.keys()
	var old_refs: Array = scan.old_refs
	while scan.discard_cursor < old_refs.size() and Time.get_ticks_usec() < deadline:
		var ref: String = old_refs[scan.discard_cursor]
		scan.discard_cursor += 1
		if scan.records.has(ref) or not state.records.has(ref):
			continue
		var previous: Variant = state.nodes.get(ref)
		if is_instance_valid(previous) and _belongs_to_replica(previous, state):
			# A reparent across the scan frontier can leave a live node out of
			# this pass. Reconcile it using its current ancestry.
			_capture_node(previous, state, scan, scan.report_changes)
		elif scan.report_changes:
			scan.changes[ref] = ["remove", ref, int(state.records[ref].get("owner", 0))]
	scan.max_slice_usec = maxi(scan.max_slice_usec, Time.get_ticks_usec() - slice_started)
	if scan.discard_cursor == old_refs.size():
		state.erase("capture")
		_dispatch_room_changes(room, state, _commit_capture(state, scan))
		if OS.get_cmdline_user_args().has("--profile-replica") and not bool(scan.report_changes):
			print("[replica-capture] room=", room, " instances=", state.records.size(),
				" elapsed_ms=", (Time.get_ticks_usec() - int(scan.started_usec)) / 1000.0,
				" max_slice_ms=", int(scan.max_slice_usec) / 1000.0)

func _for_peer(operations: Array, peer: int) -> Array:
	var result := []
	for op in operations:
		var owner := int(op[1].get("owner", 0)) if op[0] == "put" else int(op[-1])
		if owner == 0 or owner == peer: result.append(op)
	return result

func _request_initial_snapshot(include_legacy: bool) -> void:
	var token := int(_client.token)
	if OS.get_cmdline_user_args().has("--profile-replica"):
		print("[replica-request] token=", token, " time_ms=", Time.get_ticks_msec(), " legacy=", include_legacy)
	_client["snapshot_requested_msec"] = Time.get_ticks_msec()
	var streaming := bool(_client.workspace.get_meta("bobux_spatial_replica", false))
	var windowed := not streaming and bool(_client.workspace.get_meta("bobux_snapshot_window", false))
	var method := SPATIAL_SNAPSHOT_REQUEST if streaming else (WINDOW_SNAPSHOT_REQUEST if windowed else SNAPSHOT_REQUEST)
	_remote_call.rpc_id(1, str(_client.room), "", method, [token], 0)
	if _client.has("snapshot_page"):
		_remote_call.rpc_id(1, str(_client.room), "", SNAPSHOT_PAGE_ACK, [token, int(_client.snapshot_page) - 1], 0)
	# The first control message is ignored by clients and hosts from before
	# paging. Keep the existing one-argument request as the retry.
	if include_legacy and not streaming and not windowed and not _client.has("snapshot_page"):
		_request_snapshot.rpc_id(1, token)

@rpc("any_peer", "call_remote", "reliable")
func _request_snapshot(token: int) -> void:
	_request_snapshot_with_capabilities(token,{})

func _request_snapshot_with_capabilities(token: int, capabilities: Dictionary) -> void:
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	var room := _room_for_peer(peer)
	if not _rooms.has(room): return
	# Capability acknowledgement is deliberately the same existing RPC name.
	# Its initial call remains one-argument, so an old server never sees an
	# unexpected argument. Acknowledgements cannot create/change a subscription.
	if not capabilities.is_empty():
		if not _subscriptions.has(peer): return
		var active: Dictionary = _subscriptions[peer]
		if str(active.room) != room or int(active.token) != token or not bool(active.get("root_frame_advertised", false)): return
		if capabilities.get(ROOT_FRAME_CAPABILITY) == true and not bool(active.get(ROOT_FRAME_CAPABILITY, false)):
			active[ROOT_FRAME_CAPABILITY] = true
			_flush_server_humanoid_commands(peer, room)
		return
	_begin_peer_snapshot(peer, room, token, false)

func _begin_peer_snapshot(peer: int, room: String, token: int, paged: bool, spatial: bool = false, windowed: bool = false) -> void:
	var existing: Dictionary = _subscriptions.get(peer, {})
	if existing.get("token") == token and existing.get("room") == room:
		return
	var state: Dictionary = _rooms[room]
	var use_spatial: bool = spatial and not state.stream_settings.is_empty()
	if use_spatial:
		state.large = true # The interest index and its authority scan share a frame budget.
	var use_sliced := paged and bool(state.large)
	if use_sliced:
		_start_sliced_capture(state)
	else:
		state.erase("capture")
		var observed := _subscriptions.values().any(func(other: Dictionary): return other.room == room)
		var changes := _capture(state, observed)
		_dispatch_room_changes(room, state, changes, peer)
	var subscription := {"room": room, "token": token, "root_frame_advertised": true}
	_subscriptions[peer] = subscription
	if use_spatial:
		subscription["sent_refs"] = {}
		subscription["snapshot_job"] = _new_snapshot_job([], subscription.sent_refs, 0)
		subscription.snapshot_job["waiting_interest"] = true
		return
	if not use_sliced:
		var ops: Array = []
		var raw_size := 0
		for ref in state.records:
			var node: Variant = state.nodes.get(ref)
			if is_instance_valid(node) and _record_visible_to_peer(node, peer):
				var op := ["put", _record(node, state)]
				if paged:
					raw_size += var_to_bytes(op).size()
					# Allow one small transaction and reserve room for the
					# player, capability and transaction envelope fields.
					if raw_size > MAX_TRANSFER_BYTES - 4096:
						break
				ops.append(op)
		if not paged or raw_size <= MAX_TRANSFER_BYTES - 4096:
			_send_transaction(peer, token, _snapshot_completion(peer, room, state, ops))
			_flush_server_humanoid_commands(peer, room)
			return
	subscription["snapshot_job"] = _new_snapshot_job(state.records.keys(), {}, 0)
	subscription.snapshot_job["waiting_capture"] = use_sliced and state.records.is_empty()
	subscription.snapshot_job["windowed"] = windowed

func _new_snapshot_job(refs: Array, sent: Dictionary, first_page: int) -> Dictionary:
	return {
		"refs": refs, "cursor": 0, "page": first_page, "last_ack": first_page - 1,
		"sent": sent, "dirty": {}, "replay": {}, "buffered": [],
		"reconciling": false, "final_sent": false,
		"started_usec": Time.get_ticks_usec(), "raw_bytes": 0, "wire_bytes": 0,
	}

func _stream_focus(peer: int, state: Dictionary) -> Variant:
	var actor: Variant = state.nodes.get("character:%d" % peer)
	if not is_instance_valid(actor) or not _current_server_character(actor, peer, str(state.workspace.get_meta("room_id", ""))):
		return null
	var respawn: Dictionary = _subscriptions.get(peer, {}).get("streamed_respawn", {})
	if respawn.get("actor_id", 0) == actor.get_instance_id(): return respawn.position
	var position: Vector3 = actor.global_position
	return position if position.is_finite() else null

func prepare_streamed_respawn(character: Node, peer: int, backpack_ref: String, position: Vector3) -> bool:
	var subscription: Dictionary = _subscriptions.get(peer, {})
	if not subscription.has("sent_refs") or backpack_ref.is_empty() or not position.is_finite(): return false
	if not _current_server_character(character, peer, str(subscription.room)): return false
	subscription["streamed_respawn"] = {"actor_id": character.get_instance_id(), "backpack": backpack_ref, "position": position}
	subscription["next_stream_interest_usec"] = 0
	return true

func streamed_respawn_ready(character: Node, backpack_ref: String) -> bool:
	return _client.get("streamed_respawn_ready", "") == backpack_ref and workspace_for(character) == _client.get("workspace")

func _stream_interest(state: Dictionary, peer: int, focus: Vector3, radius: float) -> Dictionary:
	var desired: Dictionary = state.stream_index.select(focus, radius)
	for ref in desired.keys():
		var entry: Dictionary = state.records.get(ref, {})
		var owner := int(entry.get("owner", 0))
		if entry.is_empty() or (owner != 0 and owner != peer): desired.erase(ref)
	return desired

func _refresh_stream_interest(peer: int, sub: Dictionary, state: Dictionary) -> void:
	var now := Time.get_ticks_usec()
	if now < int(sub.get("next_stream_interest_usec", 0)) or not state.has("stream_index"):
		return
	sub["next_stream_interest_usec"] = now + STREAM_INTEREST_INTERVAL_USEC
	var focus: Variant = _stream_focus(peer, state)
	if not focus is Vector3: return
	var desired := _stream_interest(state, peer, focus, state.stream_settings.target)
	var sent: Dictionary = sub.sent_refs
	var refs: Array = []
	for ref in desired:
		if not sent.has(ref): refs.append(ref)
	for ref in sent:
		if desired.has(ref): continue
		var entry: Dictionary = state.records.get(ref, {})
		var owner := int(entry.get("owner", 0))
		if entry.is_empty() or (owner != 0 and owner != peer) or bool(state.stream_settings.opportunistic):
			refs.append(ref)
		else:
			desired[ref] = true
	var respawn: Dictionary = sub.get("streamed_respawn", {})
	var backpack_ref := str(respawn.get("backpack", ""))
	var deliver_respawn := not backpack_ref.is_empty() and desired.has(backpack_ref)
	if refs.is_empty() and not deliver_respawn: return
	var job := _new_snapshot_job(refs, sent, int(sub.get("next_snapshot_page", 0)))
	job["interest"] = desired
	job["final_sent"] = true # Region pages use the original readiness handshake.
	job["loading_region"] = true
	if deliver_respawn: job["respawn_backpack"] = backpack_ref
	sub["snapshot_job"] = job

func _snapshot_completion(peer: int, room: String, state: Dictionary, ops: Array) -> Dictionary:
	var initial_character := {}
	for character in get_tree().get_nodes_in_group("roblox_live_characters"):
		if character.get_multiplayer_authority() == peer and workspace_for(character) == state.workspace and _current_server_character(character, peer, room):
			initial_character = {"position": _snapshot_body_position(character, peer), "health": character.get("current_health"), "actor_token": _humanoid_actor_token(character)}
			var root_pose: Variant = _snapshot_root_frame(character, peer)
			if root_pose is Transform3D:
				root_pose.origin -= (state.workspace as Node3D).global_position
				initial_character["root_frame"] = root_pose
			var seat := SeatAuthority.assigned_seat(character)
			initial_character["seat"] = _id(seat, state.roots) if seat != null else ""
	return {"snapshot": true, "ops": ops, "character": initial_character, "capabilities": {ROOT_FRAME_CAPABILITY: true},
		"server_time": preload("res://addons/roblox_runtime/roblox_server_clock.gd").authoritative()}

func _record_visible_to_peer(node: Node, peer: int) -> bool:
	var owner := _private_owner(node)
	return owner == 0 or owner == peer

func _dispatch_room_changes(room: String, state: Dictionary, changes: Array, except_peer: int = 0) -> void:
	if changes.is_empty():
		return
	var full_observer := false
	var stream_views: Array[Dictionary] = []
	for peer in _subscriptions:
		var sub: Dictionary = _subscriptions[peer]
		if sub.room != room or peer == except_peer:
			continue
		if not sub.has("snapshot_job"):
			if sub.has("sent_refs"):
				stream_views.append(sub.sent_refs)
			else:
				full_observer = true
			continue
		var job: Dictionary = sub.snapshot_job
		var dirty: Dictionary = job.dirty
		for op in changes:
			var ref: String = op[1]
			var owner := int(op[-1])
			if sub.has("sent_refs") and not job.sent.has(ref) and not job.get("interest", {}).has(ref):
				continue
			if owner != 0 and owner != peer and not job.sent.has(ref):
				continue
			if op[0] == "pose" and (dirty.has(ref) or not job.sent.has(ref)):
				continue
			# Store only the latest intent. Generate the payload from live
			# authority when its page has room, including newer property values.
			dirty[ref] = op[0]
	if not full_observer and stream_views.is_empty():
		return
	var ops: Array = []
	for op in changes:
		var ref: String = op[1]
		if not full_observer and not stream_views.any(func(view: Dictionary) -> bool: return view.has(ref)):
			continue
		if op[0] == "put":
			var node: Variant = state.nodes.get(ref)
			if is_instance_valid(node) and _belongs_to_replica(node, state):
				ops.append(["put", _record(node, state)])
		else:
			ops.append(op)
	_broadcast_room_changes(room, ops, except_peer)

func _service_paged_snapshots() -> void:
	if _subscriptions.is_empty():
		return
	var deadline := Time.get_ticks_usec() + SNAPSHOT_FRAME_BUDGET_US
	var peers := _subscriptions.keys()
	var connected := multiplayer.get_peers()
	var serviced := 0
	while serviced < peers.size() and Time.get_ticks_usec() < deadline:
		var peer: int = peers[_next_snapshot_peer % peers.size()]
		_next_snapshot_peer = (_next_snapshot_peer + 1) % peers.size()
		serviced += 1
		var subscription: Dictionary = _subscriptions[peer]
		var room: String = subscription.room
		if not connected.has(peer) or _room_for_peer(peer) != room or not _rooms.has(room):
			_subscriptions.erase(peer)
			continue
		var state: Dictionary = _rooms[room]
		if subscription.has("sent_refs") and not subscription.has("snapshot_job"):
			_refresh_stream_interest(peer, subscription, state)
		var job: Dictionary = subscription.get("snapshot_job", {})
		if job.is_empty() or not _snapshot_window_open(job):
			continue
		if job.get("waiting_interest", false):
			var focus: Variant = _stream_focus(peer, state)
			if not focus is Vector3 or not state.has("stream_index"): continue
			job["interest"] = _stream_interest(state, peer, focus, state.stream_settings.minimum)
			job.refs = job.interest.keys()
			job.erase("waiting_interest")
		if job.get("waiting_capture", false):
			if state.has("capture") and state.records.is_empty():
				continue
			job.refs = state.records.keys()
			job.waiting_capture = false
		if job.has("held_encoded"):
			var held: Dictionary = job.held_encoded
			job.erase("held_encoded")
			_queue_snapshot_encoded(peer, subscription, job, held)
		else:
			_send_next_snapshot_page(peer, subscription, state, job, deadline)

func _send_next_snapshot_page(peer: int, subscription: Dictionary, state: Dictionary, job: Dictionary, deadline: int) -> void:
	var ops: Array = job.get("page_ops", [])
	if job.cursor >= job.refs.size() and job.buffered.is_empty() and ops.is_empty():
		# Never send reconciliation or completion before all initial pages apply.
		if int(job.last_ack) != int(job.page) - 1: return
		if job.get("loading_region", false):
			_send_region_page(peer, subscription, job, [], true)
			return
		if not job.reconciling or job.final_sent:
			job.reconciling = true
			job.replay = job.dirty
			job.dirty = {}
			# Reparent surviving children before deleting their old parents.
			var removals: Array = []
			job.refs = []
			for ref in job.replay:
				var destination: Array = job.refs if state.records.has(ref) else removals
				destination.append(ref)
			job.refs.append_array(removals)
			job.cursor = 0
			if job.final_sent and job.refs.is_empty():
				subscription["next_snapshot_page"] = job.page
				if job.has("interest") and OS.get_cmdline_user_args().has("--profile-replica"):
					print("[replica-interest] peer=", peer, " visible=", job.sent.size(), " room_records=", state.records.size(),
						" pages=", job.page, " bytes=", job.wire_bytes)
				subscription.erase("snapshot_job")
			return
		job.final_sent = true
		var completed := _snapshot_completion(peer, subscription.room, state, [])
		completed["snapshot_page"] = job.page
		_schedule_snapshot_page(peer, subscription, job, completed)
		_flush_server_humanoid_commands(peer, subscription.room)
		if OS.get_cmdline_user_args().has("--profile-replica"):
			print("[replica-pages] peer=", peer, " pages=", job.page, " instances=", job.sent.size(),
				" raw_bytes=", job.raw_bytes, " wire_bytes=", job.wire_bytes, " windowed=", job.get("windowed", false), " max_inflight=", job.get("max_inflight", 0),
				" elapsed_ms=", (Time.get_ticks_usec() - int(job.started_usec)) / 1000.0)
		return

	var page_bytes := int(job.get("page_bytes", 0))
	var full := false
	while ops.size() < SNAPSHOT_RECORDS_PER_PAGE and Time.get_ticks_usec() < deadline:
		if job.buffered.is_empty():
			if job.cursor >= job.refs.size():
				break
			var ref: String = job.refs[job.cursor]
			job.cursor += 1
			job.buffered = _snapshot_record_operations(ref, peer, state, job)
			if job.buffered.is_empty():
				continue
		var op: Array = job.buffered.front()
		var size := var_to_bytes(op).size()
		if not ops.is_empty() and page_bytes + size > SNAPSHOT_PAGE_BYTES:
			full = true
			break
		job.buffered.pop_front()
		ops.append(op)
		page_bytes += size
	if ops.is_empty():
		return
	# Accumulate across time slices. One page per slice inflated the number
	# of round trips on dense maps even though most pages were mostly empty.
	var end_of_pass: bool = job.cursor >= job.refs.size() and job.buffered.is_empty()
	if full or end_of_pass or page_bytes >= SNAPSHOT_PAGE_BYTES or ops.size() >= SNAPSHOT_RECORDS_PER_PAGE:
		job.erase("page_ops")
		job.erase("page_bytes")
		_send_region_page(peer, subscription, job, ops, end_of_pass)
	else:
		job["page_ops"] = ops
		job["page_bytes"] = page_bytes

func _send_region_page(peer: int, subscription: Dictionary, job: Dictionary, ops: Array, end_of_pass: bool) -> void:
	var data := {"snapshot_page": job.page, "ops": ops}
	if job.get("loading_region", false):
		# A cloned GUI subtree can span several packets. LocalScripts should
		# see its authored siblings when they start, even after join readiness.
		data["defer_scripts"] = true
		data["scripts_ready"] = end_of_pass
		if end_of_pass:
			job.erase("loading_region")
			var backpack_ref := str(job.get("respawn_backpack", ""))
			if not backpack_ref.is_empty() and subscription.get("streamed_respawn", {}).get("backpack") == backpack_ref:
				data["streamed_respawn_ready"] = backpack_ref
				job["respawn_page"] = job.page
	_schedule_snapshot_page(peer, subscription, job, data)

func _snapshot_record_operations(ref: String, peer: int, state: Dictionary, job: Dictionary) -> Array:
	var node: Variant = state.nodes.get(ref)
	var sent: Dictionary = job.sent
	var intent := str(job.replay.get(ref, ""))
	if not is_instance_valid(node) or not _belongs_to_replica(node, state) or not _record_visible_to_peer(node, peer):
		return [["remove", ref, peer]] if sent.erase(ref) else []
	if job.has("interest") and not job.interest.has(ref):
		return [["stream_out", ref, peer]] if sent.erase(ref) else []
	if sent.has(ref):
		if intent.is_empty():
			return []
		if intent == "pose" and node is Node3D:
			return [["pose", ref, node.transform, _private_owner(node)]]
	var ancestry: Array[Node] = [node]
	var cursor := node as Node
	# A script can move a Part after the capture. Include its current parent
	# first, even when that parent was originally later in the snapshot.
	while not state.roots.has(_id(cursor, state.roots)):
		var parent := cursor.get_parent()
		if not is_instance_valid(parent) or parent.is_queued_for_deletion() or not _record_visible_to_peer(parent, peer):
			return []
		var parent_ref := _id(parent, state.roots)
		if sent.has(parent_ref) or state.roots.has(parent_ref) or parent_ref.begins_with("character:"):
			break
		if state.nodes.get(parent_ref) != parent:
			# Parent is outside this replica or entered after the last capture.
			# The next authority scan will supply any newly visible branch.
			return []
		ancestry.append(parent)
		cursor = parent
	var ops: Array = []
	while not ancestry.is_empty():
		var target: Node = ancestry.pop_back()
		var entry := _record(target, state)
		sent[entry.ref] = true
		ops.append(["put", entry])
	return ops

func _snapshot_window_open(job: Dictionary) -> bool:
	var outstanding := int(job.page) - int(job.last_ack) - 1
	if outstanding <= 0: return true
	if not bool(job.get("windowed", false)) or bool(job.reconciling) or bool(job.final_sent): return false
	if job.has("held_encoded"): return false
	return outstanding < SNAPSHOT_WINDOW_PAGES and int(job.get("outstanding_raw", 0)) < SNAPSHOT_WINDOW_BYTES

func _accept_snapshot_ack(job: Dictionary, page: int) -> bool:
	if page < 0 or page != int(job.last_ack) + 1 or page >= int(job.page): return false
	job.last_ack = page
	var charges: Dictionary = job.get("page_charges", {})
	job["outstanding_raw"] = maxi(0, int(job.get("outstanding_raw", 0)) - int(charges.get(page, 0)))
	charges.erase(page)
	return true
func _schedule_snapshot_page(peer: int, subscription: Dictionary, job: Dictionary, data: Dictionary) -> void:
	var encoded := _encode_transaction(data)
	if encoded.is_empty():
		subscription.erase("snapshot_job")
		_send_transaction(peer, int(subscription.token), {"snapshot_error": "An instance exceeds the supported transfer size."})
		return
	# A very large single record retains its previous transfer limit, but is
	# transmitted only when no other page remains unacknowledged.
	var outstanding := int(job.page) - int(job.last_ack) - 1
	if outstanding > 0 and int(job.get("outstanding_raw", 0)) + int(encoded.raw_size) > SNAPSHOT_WINDOW_BYTES:
		job["held_encoded"] = encoded
		return
	_queue_snapshot_encoded(peer, subscription, job, encoded)

func _queue_snapshot_encoded(peer: int, subscription: Dictionary, job: Dictionary, encoded: Dictionary) -> void:
	var charges: Dictionary = job.get_or_add("page_charges", {})
	charges[int(job.page)] = int(encoded.raw_size)
	job["outstanding_raw"] = int(job.get("outstanding_raw", 0)) + int(encoded.raw_size)
	job.page += 1
	job["max_inflight"] = maxi(int(job.get("max_inflight", 0)), int(job.page) - int(job.last_ack) - 1)
	job.raw_bytes += int(encoded.raw_size)
	job.wire_bytes += (encoded.compressed as PackedByteArray).size()
	_queue_encoded_transaction(peer, int(subscription.token), encoded)

func _send_transaction(peer: int, token: int, data: Dictionary) -> void:
	_queue_encoded_transaction(peer, token, _encode_transaction(data))

func _encode_transaction(data: Dictionary) -> Dictionary:
	var raw := var_to_bytes(data)
	if raw.size() > MAX_TRANSFER_BYTES:
		push_error("Imported place snapshot exceeds the supported transfer size")
		return {}
	var compressed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	return {"raw_size": raw.size(), "compressed": compressed}

func _queue_encoded_transaction(peer: int, token: int, encoded: Dictionary) -> void:
	if encoded.is_empty(): return
	var compressed: PackedByteArray = encoded.compressed
	_next_transfer_id += 1
	var transfer := _next_transfer_id
	var total := ceili(float(compressed.size()) / CHUNK_BYTES)
	for index in total:
		_outgoing.append([peer, token, _next_transfer_id, index, total, encoded.raw_size, compressed.slice(index * CHUNK_BYTES, (index + 1) * CHUNK_BYTES)])

func _broadcast_room_changes(room: String, changes: Array, except_peer: int = 0) -> void:
	if changes.is_empty(): return
	var public_ops: Array = []
	var private_owners := {}
	for op in changes:
		var owner := int(op[1].get("owner", 0)) if op[0] == "put" else int(op[-1])
		if owner == 0: public_ops.append(op)
		else: private_owners[owner] = true
	# Every observer without a private update receives exactly the same bytes.
	# Serialize/compress that view once, including moving disaster geometry.
	var encoded_views := {}
	var connected := multiplayer.get_peers()
	for peer in _subscriptions.keys():
		var sub: Dictionary = _subscriptions[peer]
		if not connected.has(peer) or _room_for_peer(peer) != sub.room:
			_subscriptions.erase(peer)
			continue
		if sub.room != room or peer == except_peer or sub.has("snapshot_job"): continue
		if sub.has("sent_refs"):
			var visible: Array = []
			for op in _for_peer(changes, peer):
				var ref: String = op[1].ref if op[0] == "put" else op[1]
				if not sub.sent_refs.has(ref): continue
				visible.append(op)
				if op[0] == "remove": sub.sent_refs.erase(ref)
			if not visible.is_empty(): _send_transaction(peer, int(sub.token), {"ops": visible})
			continue
		var view := int(peer) if private_owners.has(peer) else 0
		if not encoded_views.has(view):
			var visible: Array = _for_peer(changes, peer) if view != 0 else public_ops
			encoded_views[view] = _encode_transaction({"ops": visible}) if not visible.is_empty() else {}
		_queue_encoded_transaction(peer, int(sub.token), encoded_views[view])

@rpc("authority", "call_remote", "reliable")
func _receive_chunk(token: int, transfer: int, index: int, total: int, raw_size: int, bytes: PackedByteArray) -> void:
	if _client.is_empty() or token != _client.token or multiplayer.is_server(): return
	if raw_size <= 0 or raw_size > MAX_TRANSFER_BYTES or total < 1 or total > 3000 or bytes.size() > CHUNK_BYTES: return
	if index == 0: _incoming[transfer] = {"next": 0, "bytes": PackedByteArray()}
	if not _incoming.has(transfer) or _incoming[transfer].next != index:
		return
	var job: Dictionary = _incoming[transfer]
	job.bytes.append_array(bytes)
	job.next += 1
	if job.bytes.size() > MAX_TRANSFER_BYTES:
		_incoming.erase(transfer)
		return
	if index + 1 != total: return
	var compressed: PackedByteArray = job.bytes
	_incoming.erase(transfer)
	_enqueue_completed_transfer(token, compressed, raw_size, Time.get_ticks_usec())

# Large replica decompression and Variant decoding are pure-data work. Keep
# one ordered worker, never touching nodes/resources there. Small updates stay
# inline only if no earlier large transfer is waiting, preserving reliable FIFO.
static func _decode_wire_payload(compressed: PackedByteArray, raw_size: int) -> Variant:
	if raw_size <= 0 or raw_size > MAX_TRANSFER_BYTES: return null
	var raw := compressed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size: return null
	return bytes_to_var(raw)

func _enqueue_completed_transfer(token: int, compressed: PackedByteArray, raw_size: int, received_usec: int) -> void:
	var job := {"token":token,"bytes":compressed,"size":raw_size,"received_usec":received_usec}
	var profile_inline := OS.has_feature("editor") and OS.get_cmdline_user_args().has("--profile-inline-replica-decode")
	if (raw_size < BACKGROUND_DECODE_BYTES or profile_inline) and _decode_worker == null and _decode_queue.is_empty():
		_accept_decoded_transfer(job,_decode_wire_payload(compressed,raw_size))
		return
	# Reliable RPC delivery cannot be paused or dropped here. On overload,
	# drain in order using the original inline behavior rather than keeping
	# an unbounded compressed/raw backlog or losing world state.
	if _decode_would_overflow(raw_size):
		_drain_decode_inline()
		_accept_decoded_transfer(job,_decode_wire_payload(compressed,raw_size))
		return
	_decode_queue.append(job)
	_decode_queued_raw += raw_size
	_service_decode_queue()

func _decode_would_overflow(raw_size: int) -> bool:
	return _decode_queue.size() + (1 if _decode_worker != null else 0) >= MAX_BACKGROUND_DECODE_JOBS or _decode_queued_raw + int(_decode_active.get("size",0)) + raw_size > MAX_BACKGROUND_DECODE_RAW

func _clear_decode_queue() -> void:
	_decode_queue.clear()
	_decode_queued_raw = 0

func _drain_decode_inline() -> void:
	if _decode_worker != null:
		var decoded: Variant = _decode_worker.wait_to_finish()
		_decode_worker = null
		_accept_decoded_transfer(_decode_active,decoded)
		_decode_active = {}
	while not _decode_queue.is_empty():
		var job: Dictionary = _decode_queue.pop_front()
		if not _client.is_empty() and int(job.token)==int(_client.token):
			_accept_decoded_transfer(job,_decode_wire_payload(job.bytes,int(job["size"])))
	_decode_queued_raw = 0

func _accept_decoded_transfer(job: Dictionary, decoded: Variant) -> void:
	if _client.is_empty() or int(job.token) != int(_client.token) or not decoded is Dictionary: return
	if decoded.has("server_time"): decoded["_clock_received_usec"] = int(job.received_usec)
	_pending.append(decoded)

func _service_decode_queue() -> void:
	if _decode_worker != null:
		if _decode_worker.is_alive(): return
		var decoded: Variant = _decode_worker.wait_to_finish()
		_decode_worker = null
		if OS.get_cmdline_user_args().has("--profile-replica"):
			print("[replica-decode] bytes=",_decode_active["size"]," worker_elapsed_ms=",(Time.get_ticks_usec()-int(_decode_active.started_usec))/1000.0)
		_accept_decoded_transfer(_decode_active,decoded)
		_decode_active = {}
	if _decode_queue.is_empty(): return
	var job: Dictionary = _decode_queue.pop_front()
	_decode_queued_raw = maxi(0,_decode_queued_raw-int(job["size"]))
	if _client.is_empty() or int(job.token) != int(_client.token): return
	_decode_active = job
	_decode_active["started_usec"] = Time.get_ticks_usec()
	_decode_worker = Thread.new()
	var error := _decode_worker.start(_decode_wire_payload.bind(job.bytes,int(job["size"])))
	if error != OK:
		_decode_worker = null
		_decode_active = {}
		_accept_decoded_transfer(job,_decode_wire_payload(job.bytes,int(job["size"])))

func _decode_busy() -> bool:
	return not _decode_queue.is_empty() or (_decode_worker != null and not _client.is_empty() and int(_decode_active.get("token",-1)) == int(_client.token))

func _transport_accepts_chunk(peer: int, payload_size: int) -> bool:
	var transport := multiplayer.multiplayer_peer
	if not is_instance_valid(transport): return false
	if transport is ENetMultiplayerPeer:
		# A disconnect can reset the underlying ENet channels before the next
		# high-level peer-disconnected callback removes its queued chunks.
		var packet_peer:ENetPacketPeer=transport.get_peer(peer)
		return packet_peer!=null and packet_peer.get_state()==ENetPacketPeer.STATE_CONNECTED and packet_peer.get_channels()>0
	if not transport is WebSocketMultiplayerPeer: return true
	var socket: WebSocketPeer = transport.get_peer(peer)
	if socket == null or socket.get_ready_state() != WebSocketPeer.STATE_OPEN: return false
	var capacity := socket.outbound_buffer_size
	if capacity <= 0: return true
	# RPC/WebSocket headers and avatar/heartbeat traffic share this buffer.
	var reserve := mini(WEBSOCKET_CONTROL_RESERVE_BYTES, capacity / 4)
	return socket.get_current_outbound_buffered_amount() + payload_size + 1024 <= capacity - reserve

func _flush_outgoing() -> void:
	if _outgoing.is_empty() or not networked(): return
	var connected := multiplayer.get_peers()
	var blocked := {}
	var index := 0
	var sent := 0
	var started := Time.get_ticks_usec()
	while index < _outgoing.size() and sent < 8 and Time.get_ticks_usec() - started < 1500:
		var packet: Array = _outgoing[index]
		var peer := int(packet[0])
		if (
			not connected.has(peer) or not _subscriptions.has(peer)
			or _room_for_peer(peer) != _subscriptions[peer].room or packet[1] != _subscriptions[peer].token
		):
			_outgoing.remove_at(index)
			continue
		if blocked.has(peer) or not _transport_accepts_chunk(peer, (packet[6] as PackedByteArray).size()):
			blocked[peer] = true
			index += 1
			continue
		var send_error: Error = rpc_id(peer, "_receive_chunk", packet[1], packet[2], packet[3], packet[4], packet[5], packet[6])
		if send_error != OK:
			# Retain reliable data for a later poll; never discard a chunk on a
			# full transport buffer or rotate later chunks ahead of this one.
			blocked[peer] = true
			index += 1
			continue
		_outgoing.remove_at(index)
		sent += 1

func _process(delta: float) -> void:
	_service_decode_queue()
	var cleanup_start := Time.get_ticks_usec()
	while not _retired.is_empty() and Time.get_ticks_usec() - cleanup_start < 2000:
		var retired: Variant = _retired.pop_back()
		if is_instance_valid(retired): _free_retired_node(retired)
	# A cold room may still be building when the client finishes its local
	# geometry. Retry that initial request, without restarting the connection.
	if not _client.is_empty() and not bool(_client.ready) and not _applying and _incoming.is_empty() and _pending.is_empty() and not _decode_busy() and networked():
		if Time.get_ticks_msec() - int(_client.get("snapshot_requested_msec", 0)) >= 2000:
			_request_initial_snapshot(true)
	_flush_outgoing()
	if networked() and multiplayer.is_server():
		_service_paged_snapshots()
		_service_room_captures()
	if not _applying and not _pending.is_empty() and not _client.is_empty():
		_apply_transaction(_pending.pop_front())
	_elapsed += delta
	if _elapsed < 0.1: return
	_elapsed = 0.0
	if not networked() or not multiplayer.is_server(): return
	_maintain_seat_drivers()
	_expire_humanoid_moves()
	for room in _rooms.keys():
		var state: Dictionary = _rooms[room]
		if not is_instance_valid(state.workspace):
			_rooms.erase(room)
			continue
		# A cold room has no observers until its first snapshot request. Capturing
		# and serializing every new clone then wastes time needed by its scripts.
		var observed := false
		for sub in _subscriptions.values():
			if sub.room == room: observed = true; break
		var changes: Array = []
		if observed:
			if state.large:
				_start_sliced_capture(state)
			else:
				changes = _capture(state)
		for character in get_tree().get_nodes_in_group("roblox_live_characters"):
			if workspace_for(character) != state.workspace: continue
			observe_server_character_health(character)
		_dispatch_room_changes(room, state, changes)

func observe_server_character_health(character: Node) -> void:
	var health := float(character.get("current_health"))
	var previous := float(character.get_meta("_bobux_replication_health", 100.0))
	character.set_meta("_bobux_replication_health", health)
	if health <= 0.0 and previous > 0.0:
		get_node("/root/LuaScriptEngine").fire_roblox_instance_event(character.get_node_or_null("Humanoid"), "Died", [])

func _client_snapshot_apply_budget(state: Dictionary, initial: bool) -> int:
	var workspace: Variant = state.get("workspace")
	if initial and GameState.network_gameplay_frozen and is_instance_valid(workspace) and workspace.is_inside_tree():
		var viewport: Viewport = workspace.get_viewport()
		if viewport != null and viewport.disable_3d:
			return INITIAL_SNAPSHOT_APPLY_BUDGET_US
	return SNAPSHOT_FRAME_BUDGET_US

func _apply_transaction(data: Dictionary) -> void:
	var state := _client
	if data.has("snapshot_error"):
		if is_instance_valid(state.get("workspace")):
			state.workspace.set_meta("bobux_replica_error", str(data.snapshot_error))
		return
	var page := int(data.get("snapshot_page", -1))
	if page >= 0 and page != int(state.get("snapshot_page", 0)):
		return
	_applying = true
	var snapshot := bool(data.get("snapshot", false))
	if snapshot and data.has("server_time") and is_instance_valid(state.get("workspace")):
		preload("res://addons/roblox_runtime/roblox_server_clock.gd").update(state.workspace, data.server_time, int(data.get("_clock_received_usec", Time.get_ticks_usec())))
	var receiving_snapshot := snapshot or (page >= 0 and not bool(state.ready))
	var slice_budget := _client_snapshot_apply_budget(state, receiving_snapshot)
	if receiving_snapshot and OS.get_cmdline_user_args().has("--profile-loading"):
		if not state.has("profile_initial_started_usec"):
			state["profile_initial_started_usec"] = Time.get_ticks_usec()
		state["profile_initial_ops"] = int(state.get("profile_initial_ops", 0)) + data.get("ops", []).size()
	var seen: Dictionary = state.seen if page >= 0 and receiving_snapshot else {}
	var pending_scripts: Dictionary = state.get_or_add("pending_page_scripts", {})
	var changed_parts := {}
	var started := Time.get_ticks_usec()
	for op in data.get("ops", []):
		if not is_same(state, _client) or not is_instance_valid(state.workspace): break
		match str(op[0]):
			"put":
				var entry: Dictionary = op[1]
				if receiving_snapshot: seen[str(entry.ref)] = true
				elif str(entry.get("class", "")) in ["Script", "LocalScript"]:
					pending_scripts[str(entry.ref)] = true
				_apply_entry(entry, state, changed_parts)
			"pose": _apply_pose(state.nodes.get(str(op[1])), op[2])
			"remove":
				if receiving_snapshot: seen.erase(str(op[1]))
				pending_scripts.erase(str(op[1]))
				_remove_instance(state, str(op[1]), true)
			"stream_out": _stream_out_instance(state, str(op[1]))
		if Time.get_ticks_usec() - started > slice_budget:
			await get_tree().process_frame
			started = Time.get_ticks_usec()
	if is_instance_valid(state.get("workspace")) and is_same(state, _client):
		if snapshot:
			for ref in state.nodes.keys():
				if not seen.has(ref) and not state.roots.has(ref) and not str(ref).begins_with("character:"): _remove_instance(state, ref)
				if Time.get_ticks_usec() - started > slice_budget:
					await get_tree().process_frame
					if not is_same(state, _client) or not is_instance_valid(state.workspace):
						_applying = false
						return
					started = Time.get_ticks_usec()
			state.seen = {}
		_index_characters(state)
		_refresh_seat_views()
		var engine := get_node("/root/LuaScriptEngine")
		var importer: RefCounted = engine.template_importer_for(state.workspace)
		var local_appearance: Variant = state.workspace.get_meta("bobux_spatial_appearance", false)
		for value in changed_parts.values():
			if not is_same(state, _client) or not is_instance_valid(state.get("workspace")): break
			if not is_instance_valid(value) or value.is_queued_for_deletion(): continue
			var part := value as MeshInstance3D
			if part.mesh == null:
				var pose := part.transform
				importer.materialize_template_part(part)
				if local_appearance is Callable:
					part.transform = pose
					local_appearance.call(part)
			else:
				importer.restore_part_children(part)
			var part_properties: Dictionary = part.get_meta("roblox_properties", {})
			var part_can_collide := bool(part.get_meta("can_collide", part_properties.get("CanCollide", true)))
			var part_can_query := bool(part.get_meta("CanQuery", part_properties.get("CanQuery", true)))
			var authored_static := part.has_meta(Physics.PUBLISHED_STATIC_META)
			if part.mesh != null and not bool(part.get_meta("bobux_character_part_proxy", false)):
				if authored_static and Physics.body_for(part) == null:
					Physics.prepare_loaded_part(part)
				elif authored_static or part_can_collide or part_can_query:
					Physics.body_for(part, true)
					var adapter := part.get_node_or_null("RobloxPartPhysics")
					if adapter != null: adapter.sync_from_part()
			if Time.get_ticks_usec() - started > slice_budget:
				await get_tree().process_frame
				started = Time.get_ticks_usec()
		if not is_same(state, _client) or not is_instance_valid(state.get("workspace")):
			_applying = false
			return
		if snapshot:
			state.ready = true
			state.workspace.set_meta("bobux_replica_ready", true)
			var initial: Dictionary = data.get("character", {})
			if initial.has("actor_token"):
				_character_actor(str(state.room), int(state.token), int(initial.actor_token))
			var capabilities: Variant = data.get("capabilities", {})
			if capabilities is Dictionary and capabilities.get(ROOT_FRAME_CAPABILITY) == true:
				state[ROOT_FRAME_CAPABILITY] = true
				var legacy: Dictionary = state.get("character_commands", {})
				legacy.erase("set_lua_position")
				var initial_method := "set_lua_root_cframe" if initial.has("root_frame") else "set_lua_body_position"
				var initial_value: Variant = initial.get("root_frame", initial.get("position"))
				if initial_value != null and initial.has("actor_token"):
					_character_command(state.room, initial_method, {"value": initial_value, "replica_token": int(state.token), "actor_token": int(initial.actor_token)})
				if not bool(state.get("root_frame_ack_sent", false)):
					state["root_frame_ack_sent"] = true
					_remote_call.rpc_id(1,str(state.room),"",ROOT_FRAME_ACK,[int(state.token)],0)
			elif initial.has("position"):
				_character_command(state.room, "set_lua_position", initial.position)
			if initial.has("health"): _character_command(state.room, "set_health", initial.health)
			if initial.has("seat"): _seat_command(state.room, str(initial.seat))
			var first: Variant = state.roots.get("$ReplicatedFirst")
			if is_instance_valid(first):
				var starts := {}
				engine._refresh_authored_scripts_by_id(first.get_instance_id(), starts)
				engine.prioritize_pending_script_starts(starts)
				var deadline := Time.get_ticks_msec() + 3000
				while engine.count_pending_script_startup(starts) > 0 and Time.get_ticks_msec() < deadline:
					await get_tree().process_frame
					if not is_same(state, _client) or not is_instance_valid(state.get("workspace")):
						_applying = false
						return
			engine.finish_initial_client_load(state.workspace)
			if OS.get_cmdline_user_args().has("--profile-loading") and state.has("profile_initial_started_usec"):
				print("[replica-profile] initial_ms=", (Time.get_ticks_usec()-int(state.profile_initial_started_usec))/1000.0,
					" ops=", state.get("profile_initial_ops", 0), " pages=", page+1, " budget_usec=", slice_budget)
			replica_ready.emit(state.workspace)
			# Initial authority snapshots contain client RunContext Scripts as well
			# as live player LocalScripts. They could not run before replica_ready.
			for service in state.roots.values():
				if is_instance_valid(service):engine._refresh_authored_scripts_by_id(service.get_instance_id())
		elif not receiving_snapshot and (not bool(data.get("defer_scripts", false)) or bool(data.get("scripts_ready", false))):
			var refs := pending_scripts.keys()
			pending_scripts.clear()
			for ref in refs:
				var script_node: Variant = state.nodes.get(ref)
				if is_instance_valid(script_node): engine._refresh_authored_scripts_by_id(script_node.get_instance_id())
			if data.has("streamed_respawn_ready"):
				state["streamed_respawn_ready"] = str(data.streamed_respawn_ready)
		if page >= 0 and is_same(state, _client):
			state["snapshot_page"] = page + 1
			_remote_call.rpc_id(1, str(state.room), "", SNAPSHOT_PAGE_ACK, [int(state.token), page], 0)
	_applying = false
	_apply_waiting_seat_command()
	_flush_character_commands()
	preload("res://addons/roblox_runtime/roblox_tool_network.gd").flush_pending(self)

func _apply_entry(entry: Dictionary, state: Dictionary, changed_parts: Dictionary) -> void:
	var ref := str(entry.ref)
	var node: Node = state.nodes.get(ref) if is_instance_valid(state.nodes.get(ref)) else null
	var engine := get_node("/root/LuaScriptEngine")
	var created := node == null
	if not state.roots.has(ref):
		var parent: Node = state.nodes.get(str(entry.parent_ref)) if is_instance_valid(state.nodes.get(str(entry.parent_ref))) else null
		if parent == null: return
		if node == null and state.streamed_out.has(ref):
			var prior: Variant = state.streamed_out[ref].get_ref()
			state.streamed_out.erase(ref)
			if prior != null and is_instance_valid(prior.node) and not prior.node.is_queued_for_deletion():
				node = prior.node
				if node.get_parent() != parent:
					prior._set(&"Parent", engine.BobuxInstance.wrap(parent))
				state.nodes[ref] = node
		if node == null and str(entry.class) == "Weld" and str(entry.name) == "SeatWeld":
			var predicted := parent.get_node_or_null("SeatWeld")
			if predicted != null and bool(predicted.get_meta("bobux_seat_weld", false)):
				node = predicted
				state.nodes[ref] = node
		if node == null:
			if str(entry.class) == "Backpack" and parent.get_meta("roblox_class", "") == "Player":
				var previous_backpack := parent.get_node_or_null("Backpack")
				if previous_backpack != null:
					_remove_instance(state, str(previous_backpack.get_meta("roblox_ref", "")))
			node = DataModel.create_instance(str(entry.class), str(entry.name))
			parent.add_child(node)
			state.nodes[ref] = node
		elif node.get_parent() != parent:
			node.reparent(parent, false)
	var props: Dictionary = _unpack_value(entry.properties, state)
	if node.has_meta("_bobux_render_batch") or bool(node.get_meta("_bobux_contains_render_batches", false)):
		preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)
	var previous: Dictionary = node.get_meta("roblox_properties", {})
	var geometry_changed := created
	for key in ["BobuxSize", "Size", "size", "shape", "Shape", "BobuxMeshResource", "BobuxMeshBxmsAsset", "BobuxDeferredGeometry", "BobuxTemplateOnly"]:
		if props.get(key) != previous.get(key): geometry_changed = true
	var primitive_shape_changed: bool = props.get("Shape", props.get("shape")) != previous.get("Shape", previous.get("shape"))
	var adapted := entry.duplicate(false)
	adapted.properties = props
	# Manifest metadata also contains native BobuxPosition/Rotation/Size. A
	# Workspace entry can arrive through that path before _apply_pose, so the
	# pose guard alone does not protect the client's local room origin.
	var preserve_workspace_pose: bool = node == state.workspace and node is Node3D
	var workspace_pose: Transform3D = (node as Node3D).transform if preserve_workspace_pose else Transform3D.IDENTITY
	engine._apply_manifest_entry_metadata(node, adapted, "", state.workspace)
	if preserve_workspace_pose:
		(node as Node3D).transform = workspace_pose
		var before: Variant = previous.get(CollisionGroups.DATA)
		var after: Variant = props.get(CollisionGroups.DATA)
		if not is_same(before, after) and (not before is Dictionary or not after is Dictionary or before != after):
			CollisionGroups.refresh_world.call_deferred(node.get_instance_id())
	if entry.get("class") == "Player":
		node.set_meta("bobux_peer_id", int(entry.get("peer", 0)))
		node.set_meta("bobux_player_joined", true)
		node.set_meta("_bobux_room_groups", entry.get("groups", {}))
		node.name = "LocalPlayer" if int(entry.get("peer", 0)) == multiplayer.get_unique_id() else "Peer_%d" % int(entry.get("peer", 0))
	if node is Node3D:
		node.visible = not bool(props.get("BobuxTemplateOnly", false))
		if entry.has("pose"): _apply_pose(node, entry.pose)
	if node is MeshInstance3D:
		preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").hide_logical_geometry(node)
	if node is MeshInstance3D and (created or (str(entry.class) == "Part" and primitive_shape_changed)):
		var bundled := str(props.get("BobuxMeshResource", ""))
		var typed := str(props.get("BobuxMeshBxmsAsset", ""))
		var has_verified_typed := not typed.is_empty() and str(node.get_meta("bobux_mesh_bxms_asset", "")) == typed and not bool(node.get_meta("bobux_bxms_rejected", false))
		if not has_verified_typed and (bundled.is_empty() or str(node.get_meta("bobux_mesh_resource_asset", "")) != bundled):
			node.mesh = null
	if node is MeshInstance3D and bool(node.get_meta("bobux_bxms_rejected", false)):
		# Invalid replica geometry cannot masquerade as a restored primitive.
		node.visible = false
	if node is MeshInstance3D:
		if bool(node.get_meta("bobux_bxms_rejected", false)):
			changed_parts.erase(node.get_instance_id())
		elif geometry_changed or node.mesh == null:
			changed_parts[node.get_instance_id()] = node
		else:
			# A burning part changes colour/anchoring repeatedly. Its decals,
			# mesh and collider dimensions are unchanged and need no reconstruction.
			var adapter := node.get_node_or_null("RobloxPartPhysics")
			if adapter != null:
				adapter.refresh_properties()
			elif node.has_meta(Physics.PUBLISHED_STATIC_META):
				Physics.prepare_loaded_part(node)
	elif str(entry.class) in ["Decal", "Texture", "SpecialMesh", "BlockMesh", "CylinderMesh"] and node.get_parent() is MeshInstance3D:
		changed_parts[node.get_parent().get_instance_id()] = node.get_parent()
	var changed_properties: Array[String] = []
	for key in props:
		if key in ["Value", "Team", "TeamColor", "Neutral", "UserId", "CollisionGroup"]:
			node.set_meta(key, props[key])
			if created or not is_same(previous.get(key), props[key]):
				changed_properties.append(key)
	for key in changed_properties:
		engine.fire_roblox_instance_event(node, "PropertyChanged_" + key)
	engine.fire_roblox_instance_event(node, "Changed", [props.get("Value") if str(entry.class).ends_with("Value") else ""])
	if str(entry.class) == "Sound":
		# Changing volume/position must not restart a playing track at zero.
		# A repeated explicit Play has its own generation and does restart.
		var playback_changed: bool = created or props.get("Playing", false) != previous.get("Playing", false) or props.get("BobuxSoundPlayGeneration", 0) != previous.get("BobuxSoundPlayGeneration", 0) or props.get("SoundId", "") != previous.get("SoundId", "")
		if playback_changed:
			if bool(props.get("Playing", false)): preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").play(node)
			else: preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").stop(node)
	if SeatAuthority.is_seat(node):
		var seats: Dictionary = state.get("seats", {})
		seats[ref] = node
		state["seats"] = seats
		for key in ["ThrottleFloat", "SteerFloat", "Throttle", "Steer"]:
			node.set_meta(key, props.get(key, 0))

func _apply_pose(value: Variant, pose: Transform3D) -> void:
	if not is_instance_valid(value) or not value is Node3D: return
	if not pose.origin.is_finite() or not pose.basis.is_finite(): return
	var node := value as Node3D
	# Server rooms are spaced far apart for physics isolation. Workspace has
	# no authored Roblox transform: that server offset is not a client pose.
	# Keep the client's origin and apply all descendant poses relative to it.
	if not _client.is_empty() and node == _client.get("workspace"):
		return
	if not node.transform.is_equal_approx(pose): preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)
	node.transform = pose
	var body := Physics.body_for(node)
	# Zero-sized hidden mesh templates do not have a usable rotation basis.
	if body != null and absf(node.global_basis.determinant()) > 0.000000000001:
		body.global_transform = Transform3D(node.global_basis.orthonormalized(), node.global_position)

func _remove_instance(state: Dictionary, ref: String, play_remove_audio: bool = false) -> void:
	var node: Variant = state.nodes.get(ref)
	state.nodes.erase(ref)
	if is_instance_valid(node) and not state.roots.has(ref):
		if play_remove_audio: SoundRuntime.play_on_remove(node)
		if OS.get_cmdline_user_args().has("--trace-imported-network") and str(node.get_meta("roblox_class", "")) == "Tool":
			print("[place-net] replica removed tool ", node.name, " ref=", ref)
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()

func _stream_out_instance(state: Dictionary, ref: String) -> void:
	var branch: Variant = state.nodes.get(ref)
	if not is_instance_valid(branch) or state.roots.has(ref): return
	var proxy = LuaScriptEngine.BobuxInstance.wrap(branch)
	var pending: Array[Node] = [branch]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		var node_ref := str(node.get_meta("roblox_ref", ""))
		if state.nodes.get(node_ref) == node:
			state.nodes.erase(node_ref)
			var wrapped: Variant = node.get_meta("_bobux_instance_wrapper", false)
			if wrapped is RefCounted:
				state.streamed_out[node_ref] = weakref(wrapped)
			if state.has("seats"): state.seats.erase(node_ref)
		pending.append_array(node.get_children())
	# The Instance proxy retains the detached hierarchy only when Luau still
	# owns a reference. Leftover native nodes are freed by the proxy's lifetime.
	preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(branch)
	proxy._detach_parent(false)

func _current_server_character(character: Node, peer: int, room: String) -> bool:
	if not is_instance_valid(character) or character.is_queued_for_deletion() or not _rooms.has(room): return false
	var state: Dictionary = _rooms[room]
	if workspace_for(character) != state.workspace: return false
	# Player's current Character binding is stronger than a stale capture index.
	var player: Variant = state.nodes.get("player:%d" % peer)
	if is_instance_valid(player):
		var bound := int(player.get_meta("bobux_character_instance_id", 0))
		if bound > 0: return bound == character.get_instance_id()
	var indexed: Variant = state.nodes.get("character:%d" % peer)
	return not is_instance_valid(indexed) or indexed == character

func _snapshot_body_position(character: Node, peer: int) -> Vector3:
	# Old clients consume the same Position field. Preserve pending authored
	# translation there too, instead of overwriting their fallback queue with
	# a racing pre-teleport movement sample from the owner.
	var wanted: Vector3 = character.global_position - (workspace_for(character) as Node3D).global_position
	for command in _pending_humanoid_commands.get(peer, []):
		if command.character != character: continue
		if command.method == "set_lua_root_cframe": wanted = command.get("fallback_position", wanted)
		elif command.method == "set_lua_body_position": wanted = command.value
	return wanted

func _snapshot_root_frame(character: Node, peer: int) -> Variant:
	# Keep the authored pose while negotiation is in flight; owner movement
	# samples may still describe the old pose until the teleport arrives.
	var workspace_origin := (workspace_for(character) as Node3D).global_position
	var wanted: Variant = character.call("get_lua_root_cframe") if character.has_method("get_lua_root_cframe") else null
	if wanted is Transform3D: wanted.origin -= workspace_origin
	var body_origin: Vector3 = character.global_position - workspace_origin
	for command in _pending_humanoid_commands.get(peer, []):
		if command.character != character: continue
		if command.method == "set_lua_root_cframe":
			wanted = command.value
			body_origin = command.get("fallback_position", body_origin)
		elif command.method == "set_lua_body_position" and wanted is Transform3D and body_origin is Vector3:
			wanted.origin += command.value - body_origin
			body_origin = command.value
	if wanted is Transform3D:
		wanted.origin += workspace_origin
		# A missing/malformed root deliberately yields an invalid getter sentinel.
		# Omit it so the snapshot can still deliver its valid body Position.
		if CharacterFrame.frame_error(wanted).is_empty(): return wanted
	return null

func send_character_command(character: Node, method: String, value: Variant) -> bool:
	if not is_instance_valid(character) or not character.is_inside_tree(): return false
	if role(character) != "server" or not networked() or not multiplayer.is_server(): return false
	var peer := character.get_multiplayer_authority()
	if peer == multiplayer.get_unique_id() or not multiplayer.get_peers().has(peer): return false
	var workspace := workspace_for(character) as Node3D
	var room := str(workspace.get_meta("room_id", ""))
	if _room_for_peer(peer) != room or not _current_server_character(character, peer, room): return false
	# The public Position adapter retains its body-origin contract. Only its
	# negotiated wire alias gains actor/replica guards.
	if method == "set_lua_position": method = "set_lua_body_position"
	var fallback_position: Vector3 = character.global_position - workspace.global_position
	if method in ["move_to", "move_to_part"]:
		var point: Variant = value if method == "move_to" else value.get("point") if value is Dictionary else null
		if not point is Vector3 or not point.is_finite(): return false
		_humanoid_command_sequence += 1
		var token := _humanoid_command_sequence
		var packet := {"point": point - workspace.global_position, "token": token}
		if method == "move_to_part":
			packet["part_ref"] = value.get("part_ref", "")
			packet["part_local_point"] = value.get("part_local_point")
		value = packet
		if not _valid_character_command(method, value): return false
		_humanoid_moves[peer] = {"token": token, "room": room, "workspace": workspace, "character": character, "deadline": Time.get_ticks_msec() + roundi((HumanoidConfigData.float_value("MoveTo.TimeoutSeconds") + HumanoidConfigData.float_value("Network.MoveToAckGraceSeconds")) * 1000.0)}
	else:
		if not _valid_character_command(method, value): return false
		if method == "set_humanoid_move" or method in TELEPORT_COMMANDS: _cancel_humanoid_move(peer, true)
		if method == "set_lua_body_position": value -= workspace.global_position
		elif method == "set_lua_root_cframe": value.origin -= workspace.global_position
	if method in HUMANOID_COMMANDS:
		_dispatch_humanoid_command(character, peer, room, method, value, fallback_position)
	else:
		_character_command.rpc_id(peer, room, method, value)
	return true

func _coalesce_character_intents(pending: Array, method: String, character: Node = null) -> Array:
	var superseded: Array = []
	if method == "set_lua_root_cframe": superseded = TELEPORT_COMMANDS + MOVEMENT_COMMANDS
	elif method == "set_lua_body_position": superseded = ["set_lua_body_position"] + MOVEMENT_COMMANDS
	elif method in MOVEMENT_COMMANDS: superseded = MOVEMENT_COMMANDS
	return pending.filter(func(command): return (character != null and command.get("character") != character) or command.method not in superseded)

func _queue_server_character_intent(character: Node, peer: int, room: String, method: String, value: Variant, fallback_position: Vector3) -> void:
	var pending: Array = _pending_humanoid_commands.get(peer, [])
	# A peer owns one current character/room. Old peers never acknowledge the
	# new capability, so discard retired intents instead of retaining respawns.
	pending = pending.filter(func(command): return is_instance_valid(command.character) and command.character == character and str(command.room) == room and command.workspace == workspace_for(character))
	pending = _coalesce_character_intents(pending, method, character)
	pending.append({"character": character, "workspace": workspace_for(character), "room": room, "method": method, "value": value, "fallback_position": fallback_position})
	_pending_humanoid_commands[peer] = pending

func _dispatch_humanoid_command(character: Node, peer: int, room: String, method: String, value: Variant, fallback_position := Vector3.ZERO) -> void:
	if not _subscriptions.has(peer) or str(_subscriptions[peer].room) != room:
		_queue_server_character_intent(character, peer, room, method, value, fallback_position)
		return
	var subscribed: Dictionary = _subscriptions[peer]
	var negotiated := bool(subscribed.get(ROOT_FRAME_CAPABILITY, false))
	if not negotiated:
		# Old clients keep their historical translation transport. Retain the
		# ordered authored intent until a new client acknowledges capability.
		if method in TELEPORT_COMMANDS or (method in MOVEMENT_COMMANDS and not _pending_humanoid_commands.get(peer, []).is_empty()):
			_queue_server_character_intent(character, peer, room, method, value, fallback_position)
		if method in TELEPORT_COMMANDS:
			_character_command.rpc_id(peer, room, "set_lua_position", fallback_position if method == "set_lua_root_cframe" else value)
			return
	var replica_token := int(subscribed.token)
	var actor_token := _humanoid_actor_token(character)
	if int(subscribed.get("actor_token", 0)) != actor_token:
		subscribed["actor_token"] = actor_token
		_character_actor.rpc_id(peer, room, replica_token, actor_token)
	if method in ["move_to", "move_to_part"] and _humanoid_moves.has(peer): _humanoid_moves[peer]["replica_token"] = replica_token
	_character_command.rpc_id(peer, room, method, {"value": value, "replica_token": replica_token, "actor_token": actor_token})

@rpc("authority", "call_remote", "reliable")
func _character_actor(room: String, replica_token: int, actor_token: int) -> void:
	if _client.is_empty() or room != str(_client.room) or replica_token != int(_client.token) or actor_token <= 0: return
	if multiplayer.get_remote_sender_id() not in [0, 1]: return
	var previous := int(_client.get("actor_token", 0))
	if actor_token < previous or (bool(_client.get("awaiting_remote_actor", false)) and actor_token == previous): return
	if previous != actor_token:
		var pending: Array = _client.get("humanoid_command_queue", [])
		_client["humanoid_command_queue"] = pending.filter(func(command): return int(command.value.get("actor_token", -1)) == actor_token)
		if previous > 0 and not bool(_client.get("awaiting_remote_actor", false)) and int(_client.get("command_actor_id", 0)) > 0:
			_client["awaiting_local_actor"] = true
			_client["actor_previous_body_id"] = int(_client.command_actor_id)
			_client["actor_waiting"] = true
		else:
			_client["actor_waiting"] = false
			_client.erase("awaiting_remote_actor")
	_client["actor_token"] = actor_token
	_flush_character_commands()

func _flush_server_humanoid_commands(peer: int, room: String) -> void:
	var pending: Array = _pending_humanoid_commands.get(peer, [])
	_pending_humanoid_commands.erase(peer)
	if not _rooms.has(room): return
	var state: Dictionary = _rooms[room]
	for command in pending:
		var character: Variant = command.character
		if not is_instance_valid(character) or command.workspace != state.workspace or str(command.room) != room or not _current_server_character(character, peer, room): continue
		if command.method in ["move_to", "move_to_part"] and (not _humanoid_moves.has(peer) or int(command.value.token) != int(_humanoid_moves[peer].token)): continue
		_dispatch_humanoid_command(character, peer, room, str(command.method), command.value, command.get("fallback_position", Vector3.ZERO))

func send_character_move_to_part(character: Node, point: Vector3, part: Node3D) -> bool:
	if role(character) != "server" or not networked() or not multiplayer.is_server(): return false
	var workspace := workspace_for(character)
	var room := str(workspace.get_meta("room_id", ""))
	# Existing replicated place references survive across processes. A part
	# outside this room cannot be dereferenced by the target device; keep only
	# the requested world-point snapshot in that case.
	if not is_instance_valid(part) or workspace_for(part) != workspace or not _rooms.has(room):
		return send_character_command(character, "move_to", point)
	return send_character_command(character, "move_to_part", {"point": point, "part_ref": _id(part, _rooms[room].roots), "part_local_point": part.global_transform.affine_inverse() * point})

func _valid_character_command(method: String, value: Variant) -> bool:
	match method:
		"set_lua_position", "set_lua_body_position", "set_lua_linear_velocity", "apply_external_impulse", "set_humanoid_move":
			return value is Vector3 and value.is_finite()
		"set_lua_root_cframe":
			return value is Transform3D and CharacterFrame.frame_error(value).is_empty()
		"set_health":
			return (value is int or value is float) and not is_nan(float(value)) and float(value) >= 0.0
		"request_humanoid_state":
			return value is int and HumanoidStates.STATE_NAMES.has(value) and value != 18
		"set_humanoid_property":
			if not value is Dictionary or not value.get("key") is String: return false
			var key: String = value.key
			var property_value: Variant = value.get("value")
			if key in ["AutoRotate", "UseJumpPower", "Sit", "PlatformStand", "BreakJointsOnDeath", "AutoJumpEnabled"]:
				return property_value is bool
			if key in ["WalkSpeed", "JumpPower", "JumpHeight", "HipHeight", "MaxHealth"]:
				return (property_value is int or property_value is float) and (is_finite(float(property_value)) or (key == "MaxHealth" and float(property_value) == INF)) and (key == "HipHeight" or float(property_value) >= 0.0)
			return false
		"set_humanoid_state_enabled":
			return value is Dictionary and value.get("state") is int and HumanoidStates.STATE_NAMES.has(value.state) and value.get("enabled") is bool
		"move_to", "move_to_part":
			if not value is Dictionary or not value.get("point") is Vector3 or not value.point.is_finite() or not value.get("token") is int or int(value.token) <= 0: return false
			return method == "move_to" or (value.get("part_ref") is String and not str(value.part_ref).is_empty() and str(value.part_ref).length() <= 512 and value.get("part_local_point") is Vector3 and value.part_local_point.is_finite())
	return false

@rpc("authority", "call_remote", "reliable")
func _character_command(room: String, method: String, value: Variant) -> void:
	if _client.is_empty() or room != _client.room: return
	if multiplayer.get_remote_sender_id() not in [0, 1]: return
	if method == ACTOR_FRAME_MESSAGE:
		if value is Dictionary and value.get("replica_token") is int and value.get("actor_token") is int:
			_character_actor(room,int(value.replica_token),int(value.actor_token))
		return
	if method == "set_lua_position" and bool(_client.get(ROOT_FRAME_CAPABILITY, false)): return
	var wire_value: Variant = value
	if method in HUMANOID_COMMANDS:
		if not value is Dictionary or not value.get("replica_token") is int or int(value.replica_token) != int(_client.token): return
		if not value.get("actor_token") is int or int(value.actor_token) <= 0: return
		value = value.get("value")
	if not _valid_character_command(method, value): return
	if method in HUMANOID_COMMANDS:
		if not bool(_client.get("ready", false)) or int(_client.get("actor_token", 0)) == 0:
			_queue_character_command(method, wire_value)
			return
		if int(wire_value.actor_token) != int(_client.actor_token): return
		if bool(_client.get("actor_waiting", false)):
			if bool(_client.get("awaiting_local_actor", false)): _queue_character_command(method, wire_value)
			return
	for character in get_tree().get_nodes_in_group("roblox_live_characters"):
		if character.get_multiplayer_authority() != multiplayer.get_unique_id() or workspace_for(character) != _client.workspace: continue
		if method in HUMANOID_COMMANDS and int(_client.get("command_actor_id", 0)) > 0 and character.get_instance_id() != int(_client.command_actor_id): continue
		if method in ["move_to", "move_to_part"]:
			var point: Vector3 = value.point + (_client.workspace as Node3D).global_position
			if method == "move_to_part":
				var part: Variant = _client.nodes.get(str(value.part_ref))
				if not is_instance_valid(part):
					_queue_character_command(method, wire_value)
					return
				if not part is Node3D or workspace_for(part) != _client.workspace: return
				point = part.global_transform * value.part_local_point
				character.call("move_to_part", point, part)
			else:
				character.call("move_to", point)
			character.set_meta("bobux_remote_move_token", int(value.token))
		else:
			if method in ["set_humanoid_move", "set_lua_position"] or method in TELEPORT_COMMANDS:
				character.remove_meta("bobux_remote_move_token")
			if method in ["set_lua_position", "set_lua_body_position"]: value += (_client.workspace as Node3D).global_position
			elif method == "set_lua_root_cframe": value.origin += (_client.workspace as Node3D).global_position
			if method == "set_lua_position" and OS.get_cmdline_user_args().has("--trace-imported-network"):
				print("[place-net] character receive position=", value, " workspace_origin=", (_client.workspace as Node3D).global_position, " room=", room)
			if method == "set_humanoid_property":
				var humanoid: Node = character.get_node_or_null("Humanoid")
				if humanoid != null: get_node("/root/LuaScriptEngine").BobuxInstance.wrap(humanoid)._set(StringName(value.key), value.value)
			elif method == "set_humanoid_state_enabled":
				var humanoid: Node = character.get_node_or_null("Humanoid")
				if humanoid != null: get_node("/root/LuaScriptEngine").BobuxInstance.wrap(humanoid).SetStateEnabled(int(value.state), bool(value.enabled))
			else:
				character.call("set_lua_position" if method == "set_lua_body_position" else method, value)
		return
	_queue_character_command(method, wire_value)

func _queue_character_command(method: String, value: Variant) -> void:
	if method in HUMANOID_COMMANDS:
		var pending: Array = _coalesce_character_intents(_client.get("humanoid_command_queue", []), method)
		var packet: Dictionary = value.duplicate()
		if not packet.has("queued_msec"): packet["queued_msec"] = Time.get_ticks_msec()
		pending.append({"method": method, "value": packet})
		_client["humanoid_command_queue"] = pending
		return
	var waiting: Dictionary = _client.get("character_commands", {})
	if method in ["move_to", "move_to_part", "set_humanoid_move"]:
		for previous in ["move_to", "move_to_part", "set_humanoid_move"]: waiting.erase(previous)
	if method in ["move_to", "move_to_part"] and value is Dictionary:
		value = value.duplicate()
		if not value.has("queued_msec"): value["queued_msec"] = Time.get_ticks_msec()
	# Keep independent property/state writes when the avatar has not arrived.
	var queue_key := method
	if method == "set_humanoid_property": queue_key += ":" + str(value.key)
	elif method == "set_humanoid_state_enabled": queue_key += ":" + str(value.state)
	waiting[queue_key] = value
	_client["character_commands"] = waiting

func _flush_character_commands() -> void:
	if _client.is_empty(): return
	var pending: Array = _client.get("humanoid_command_queue", [])
	_client.erase("humanoid_command_queue")
	for command in pending:
		var method: String = command.method
		var wire: Dictionary = command.value
		if int(wire.get("replica_token", -1)) != int(_client.token): continue
		if method in ["move_to", "move_to_part"] and Time.get_ticks_msec() - int(wire.get("queued_msec", Time.get_ticks_msec())) > roundi(HumanoidConfigData.float_value("MoveTo.TimeoutSeconds") * 1000.0):
			_send_humanoid_move_finished(str(_client.room),int(wire.value.token),false,int(_client.token))
			continue
		_character_command(str(_client.room), method, wire)
	var waiting: Dictionary = _client.get("character_commands", {})
	_client.erase("character_commands")
	for method in waiting:
		_character_command(str(_client.room), method, waiting[method])

func notify_humanoid_move_finished(character: Node, reached: bool) -> void:
	var token := int(character.get_meta("bobux_remote_move_token", 0))
	character.remove_meta("bobux_remote_move_token")
	if token <= 0 or role(character) != "client" or not networked() or not character.is_multiplayer_authority(): return
	if _client.is_empty() or workspace_for(character) != _client.workspace: return
	_send_humanoid_move_finished(str(_client.room),token,reached,int(_client.token))

func _send_humanoid_move_finished(room: String, token: int, reached: bool, replica_token: int) -> void:
	_humanoid_move_finished.rpc_id(1, room, token, reached, replica_token)

@rpc("any_peer", "call_remote", "reliable")
func _humanoid_move_finished(room: String, token: Variant, reached: Variant, replica_token: Variant) -> void:
	if not multiplayer.is_server() or not token is int or not reached is bool or not replica_token is int: return
	var peer := multiplayer.get_remote_sender_id()
	if not _humanoid_moves.has(peer): return
	var active: Dictionary = _humanoid_moves[peer]
	if token != int(active.token) or room != str(active.room) or room != _room_for_peer(peer) or replica_token != int(active.get("replica_token", -1)): return
	var character: Variant = active.character
	if not is_instance_valid(character) or character.get_multiplayer_authority() != peer or workspace_for(character) != active.workspace or not _rooms.has(room) or _rooms[room].nodes.get("character:%d" % peer) != character: return
	_humanoid_moves.erase(peer)
	get_node("/root/LuaScriptEngine").fire_roblox_instance_event(character.get_node_or_null("Humanoid"), "MoveToFinished", [reached])

func _expire_humanoid_moves() -> void:
	for peer in _pending_humanoid_commands.keys():
		if not multiplayer.get_peers().has(peer):
			_pending_humanoid_commands.erase(peer)
			continue
		_pending_humanoid_commands[peer] = (_pending_humanoid_commands[peer] as Array).filter(func(command): return is_instance_valid(command.character) and str(command.room) == _room_for_peer(peer) and _current_server_character(command.character, peer, str(command.room)))
		if _pending_humanoid_commands[peer].is_empty(): _pending_humanoid_commands.erase(peer)
	for peer in _humanoid_moves.keys():
		var active: Dictionary = _humanoid_moves[peer]
		var character: Variant = active.character
		if not is_instance_valid(character) or not multiplayer.get_peers().has(peer) or str(active.room) != _room_for_peer(peer):
			_humanoid_moves.erase(peer)
			continue
		if Time.get_ticks_msec() >= int(active.deadline):
			_cancel_humanoid_move(peer, true)

func _cancel_humanoid_move(peer: int, notify: bool) -> void:
	if not _humanoid_moves.has(peer): return
	var active: Dictionary = _humanoid_moves[peer]
	_humanoid_moves.erase(peer)
	var character: Variant = active.character
	if notify and is_instance_valid(character):
		get_node("/root/LuaScriptEngine").fire_roblox_instance_event(character.get_node_or_null("Humanoid"), "MoveToFinished", [false])

func forward_gui_click(target: Node) -> void:
	if role(target) != "client" or not _client.get("ready", false): return
	_gui_click.rpc_id(1, str(target.get_meta("roblox_ref", "")))

func seat_entry_allowed(character: Node, seat: Node) -> bool:
	var mode := role(character)
	if mode.is_empty(): return true
	if mode == "client":
		if bool(character.get_meta("bobux_seat_command_applying", false)): return true
		if character.is_multiplayer_authority() and _client.get("ready", false) and _client.nodes.get(str(seat.get_meta("roblox_ref", ""))) == seat:
			_seat_action.rpc_id(1, "enter", str(seat.get_meta("roblox_ref", "")))
		return false
	var workspace := workspace_for(character)
	return workspace_for(seat) == workspace and _room_for_peer(character.get_multiplayer_authority()) == str(workspace.get_meta("room_id", "")) and SeatAuthority.can_sit(seat, character, workspace)

func seat_state_changed(character: Node, seat: Node, seated: bool) -> void:
	if role(character) != "server": return
	var peer := character.get_multiplayer_authority()
	if is_instance_valid(seat):
		seat.set_meta("BobuxSeatOccupantPeer", peer if seated else 0)
		mark_changed(seat, "Occupant")
	if seated:
		_seat_drivers[peer] = {"character": character, "seat": seat, "input_msec": Time.get_ticks_msec()}
	else:
		_seat_drivers.erase(peer)
	if multiplayer.get_peers().has(peer):
		var workspace := workspace_for(character)
		var room := str(workspace.get_meta("room_id", ""))
		_seat_command.rpc_id(peer, room, _id(seat, _rooms[room].roots) if seated and _rooms.has(room) else "")

func forward_seat_input(character: Node, seat: Node, input: Vector2) -> void:
	if role(character) != "client" or not character.is_multiplayer_authority() or bool(character.get_meta("bobux_seat_command_applying", false)): return
	if not _client.get("ready", false): return
	var now := Time.get_ticks_msec()
	var changed: bool = character.get_meta("bobux_last_seat_input", Vector2(INF, INF)) != input
	var since := now - int(character.get_meta("bobux_last_seat_input_msec", 0))
	if since < 50 or (not changed and since < 200): return
	character.set_meta("bobux_last_seat_input", input)
	character.set_meta("bobux_last_seat_input_msec", now)
	_seat_input.rpc_id(1, str(seat.get_meta("roblox_ref", "")), input)

func forward_seat_leave(character: Node, seat: Node) -> void:
	if role(character) == "client" and character.is_multiplayer_authority() and not bool(character.get_meta("bobux_seat_command_applying", false)):
		_seat_action.rpc_id(1, "leave", str(seat.get_meta("roblox_ref", "")))

func _seat_actor(peer: int) -> Dictionary:
	var room := _room_for_peer(peer)
	if not _rooms.has(room) or not _subscriptions.has(peer) or _subscriptions[peer].room != room: return {}
	var state: Dictionary = _rooms[room]
	var actor: Variant = state.nodes.get("character:%d" % peer)
	if not is_instance_valid(actor) or actor.get_multiplayer_authority() != peer or workspace_for(actor) != state.workspace: return {}
	return {"state": state, "character": actor}

@rpc("any_peer", "call_remote", "reliable")
func _seat_action(action: String, ref: String) -> void:
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if not _accept_remote(peer): return
	var actor := _seat_actor(peer)
	if actor.is_empty(): return
	var seat: Variant = actor.state.nodes.get(ref)
	if action == "enter" and SeatAuthority.can_sit(seat, actor.character, actor.state.workspace, true):
		actor.character.call("_enter_seat", seat)
	elif action == "leave" and SeatAuthority.assigned_seat(actor.character) == seat and seat != null:
		actor.character.call("_leave_seat", false)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _seat_input(ref: String, input: Vector2) -> void:
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if not _accept_remote(peer): return
	var actor := _seat_actor(peer)
	if actor.is_empty(): return
	var seat: Variant = actor.state.nodes.get(ref)
	if not SeatAuthority.can_drive(seat, actor.character, actor.state.workspace, input): return
	actor.character.call("_set_seat_input", seat, input)
	if _seat_drivers.has(peer): _seat_drivers[peer].input_msec = Time.get_ticks_msec()

@rpc("authority", "call_remote", "reliable")
func _seat_command(room: String, ref: String) -> void:
	if _client.is_empty() or room != _client.room: return
	_client["seat_command"] = ref
	_apply_waiting_seat_command()

func _apply_waiting_seat_command() -> void:
	if _client.is_empty() or not _client.has("seat_command"): return
	var ref := str(_client.seat_command)
	var seat: Variant = _client.nodes.get(ref)
	if not ref.is_empty() and not is_instance_valid(seat): return
	for character in get_tree().get_nodes_in_group("roblox_live_characters"):
		if not character.is_multiplayer_authority() or workspace_for(character) != _client.workspace: continue
		if not character.has_method("_enter_seat"): continue
		_client.erase("seat_command")
		apply_authoritative_seat_pose(character, seat)
		return

func apply_authoritative_seat_pose(character: Node, seat: Node) -> void:
	if not is_instance_valid(character) or not character.is_multiplayer_authority(): return
	character.set_meta("bobux_seat_command_applying", true)
	if is_instance_valid(seat): character.call("_enter_seat", seat)
	else: character.call("_leave_seat", false)
	character.remove_meta("bobux_seat_command_applying")

func _refresh_seat_views() -> void:
	if _client.is_empty(): return
	var seats: Dictionary = _client.get("seats", {})
	for ref in seats.keys():
		if not is_instance_valid(seats[ref]): seats.erase(ref); continue
		SeatAuthority.apply_view(seats[ref], _client, get_node("/root/LuaScriptEngine"))

func _maintain_seat_drivers() -> void:
	for peer in _seat_drivers.keys():
		var driver: Dictionary = _seat_drivers[peer]
		var character: Variant = driver.character
		var seat: Variant = driver.seat
		if not is_instance_valid(character):
			if is_instance_valid(seat):
				seat.set_meta("Occupant", null)
				seat.set_meta("BobuxSeatOccupantPeer", 0)
				for key in ["ThrottleFloat", "SteerFloat", "Throttle", "Steer"]: seat.set_meta(key, 0)
				var weld: Node = seat.get_node_or_null("SeatWeld")
				if weld != null: seat.remove_child(weld); weld.queue_free()
				mark_changed(seat, "Occupant")
			_seat_drivers.erase(peer)
			continue
		if not multiplayer.get_peers().has(peer) or _room_for_peer(peer) != str(workspace_for(character).get_meta("room_id", "")) or not SeatAuthority.can_sit(seat, character, workspace_for(character)):
			_seat_drivers.erase(peer)
			character.call("_leave_seat", false)
		elif Time.get_ticks_msec() - int(driver.input_msec) > 600:
			character.call("_set_seat_input", seat, Vector2.ZERO)

func forward_interaction(target: Node, event_name: String) -> bool:
	if role(target) != "client" or not _client.get("ready", false): return false
	if preload("res://addons/roblox_runtime/roblox_interaction_authority.gd").event_for(target) != event_name: return false
	var ref := str(target.get_meta("roblox_ref", ""))
	if ref.is_empty() or _client.nodes.get(ref) != target: return false
	_interaction_input.rpc_id(1, ref, event_name)
	return true

@rpc("any_peer", "call_remote", "reliable")
func _interaction_input(ref: String, event_name: String) -> void:
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if not _accept_remote(peer): return
	_activate_interaction_for_peer(peer, ref, event_name)

func _activate_interaction_for_peer(peer: int, ref: String, event_name: String) -> bool:
	var room := _room_for_peer(peer)
	if not _rooms.has(room) or not _subscriptions.has(peer) or _subscriptions[peer].room != room: return false
	var state: Dictionary = _rooms[room]
	var target: Variant = state.nodes.get(ref)
	var player: Variant = state.nodes.get("player:%d" % peer)
	var character: Variant = state.nodes.get("character:%d" % peer)
	if not is_instance_valid(target) or not is_instance_valid(player) or not is_instance_valid(character): return false
	if int(player.get_meta("bobux_peer_id", 0)) != peer or character.get_multiplayer_authority() != peer: return false
	if workspace_for(character) != state.workspace: return false
	if not preload("res://addons/roblox_runtime/roblox_interaction_authority.gd").can_activate(target, character, state.workspace, event_name): return false
	return bool(get_node("/root/LuaScriptEngine").fire_roblox_instance_event(target, event_name, [player]))

@rpc("any_peer", "call_remote", "reliable")
func _gui_click(ref: String) -> void:
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	var room := _room_for_peer(peer)
	if not _rooms.has(room): return
	var node: Variant = _rooms[room].nodes.get(ref)
	if not is_instance_valid(node) or _private_owner(node) != peer or str(node.get_meta("roblox_class", "")) not in ["TextButton", "ImageButton"]: return
	var wrapper = get_node("/root/LuaScriptEngine").BobuxInstance.wrap(node)
	wrapper.Activated.Fire()
	wrapper.MouseButton1Click.Fire()

func dispatch_remote(target: Node, method: String, arguments: Array) -> Variant:
	if OS.get_cmdline_user_args().has("--trace-imported-network"): print("[place-net] dispatch ", method, " ", target.name)
	var mode := role(target)
	var state: Dictionary = _client if mode == "client" else _rooms.get(str(workspace_for(target).get_meta("room_id", "")), {})
	if state.is_empty(): return null
	var args := arguments.duplicate(false)
	var recipients: Array = []
	if mode == "client":
		if method not in ["FireServer", "InvokeServer"]: return null
		recipients = [1]
	else:
		if method in ["FireClient", "InvokeClient"]:
			if args.is_empty() or not args[0] is LuaScriptEngine.BobuxInstance: return null
			var player: Node = args.pop_front().node
			var peer := int(player.get_meta("bobux_peer_id", 0))
			if _room_for_peer(peer) != str(state.workspace.get_meta("room_id", "")): return null
			recipients = [peer]
		elif method == "FireAllClients":
			for peer in _subscriptions:
				if _subscriptions[peer].room == str(state.workspace.get_meta("room_id", "")): recipients.append(peer)
		else: return null
	var encoded:Array=preload("res://addons/roblox_runtime/roblox_remote_values.gd").pack(args,self,state)
	if var_to_bytes(encoded).size() > CHUNK_BYTES: return null
	var ticket := 0
	if method.begins_with("Invoke"):
		_request_id += 1
		ticket = _request_id
		_remote_requests[ticket] = {"peer": recipients[0], "room": str(state.workspace.get_meta("room_id", "")), "deadline": Time.get_ticks_msec() + 15000, "done": false}
	for peer in recipients:
		_remote_call.rpc_id(peer, str(state.workspace.get_meta("room_id", "")), _id(target, state.roots), method, encoded, ticket)
	return {"__bobux_remote_ticket": ticket} if ticket > 0 else null

func poll_remote(ticket: int) -> Dictionary:
	if not _remote_requests.has(ticket): return {"done": true, "error": "Remote invocation no longer exists"}
	var request: Dictionary = _remote_requests[ticket]
	if Time.get_ticks_msec() > int(request.deadline):
		_remote_requests.erase(ticket)
		return {"done": true, "error": "Remote invocation timed out"}
	if not request.done: return {"done": false}
	_remote_requests.erase(ticket)
	var values:Array=request.get("values",[])
	return {"done": true, "values":values,"count":values.size(), "error": str(request.get("error", ""))}

func _accept_remote(peer: int) -> bool:
	var now := Time.get_ticks_msec()
	var window: Dictionary = _remote_rate.get(peer, {"at": now, "count": 0})
	if now - int(window.at) >= 1000: window = {"at": now, "count": 0}
	window.count += 1
	_remote_rate[peer] = window
	return window.count <= 120

@rpc("any_peer", "call_remote", "reliable")
func _remote_call(room: String, ref: String, method: String, arguments: Array, ticket: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if OS.get_cmdline_user_args().has("--trace-imported-network"): print("[place-net] receive ", room, " ", ref, " ", method, " sender=",sender)
	if not _accept_remote(sender) or var_to_bytes(arguments).size() > CHUNK_BYTES: return
	if method==preload("res://addons/roblox_runtime/roblox_tool_network.gd").MESSAGE:
		preload("res://addons/roblox_runtime/roblox_tool_network.gd").receive(self,sender,room,ref,arguments,ticket)
		return
	if method==preload("res://addons/roblox_runtime/roblox_tool_network.gd").STATE_MESSAGE:
		preload("res://addons/roblox_runtime/roblox_tool_network.gd").receive_state(self,sender,room,ref,arguments,ticket)
		return
	# Keep the published ten-method RPC table stable. Negotiated engine control
	# messages use bounded envelopes through the existing reliable transport.
	if method in [SNAPSHOT_REQUEST, SPATIAL_SNAPSHOT_REQUEST, WINDOW_SNAPSHOT_REQUEST, SNAPSHOT_PAGE_ACK]:
		if not multiplayer.is_server() or not ref.is_empty() or ticket != 0 or room != _room_for_peer(sender) or not _rooms.has(room):
			return
		if method != SNAPSHOT_PAGE_ACK:
			if arguments.size() == 1 and arguments[0] is int and int(arguments[0]) > 0:
				_begin_peer_snapshot(sender, room, int(arguments[0]), true, method == SPATIAL_SNAPSHOT_REQUEST, method == WINDOW_SNAPSHOT_REQUEST)
		elif arguments.size() == 2 and arguments[0] is int and arguments[1] is int:
			var subscription: Dictionary = _subscriptions.get(sender, {})
			var job: Dictionary = subscription.get("snapshot_job", {})
			var page: int = arguments[1]
			if subscription.get("token") == arguments[0] and not job.is_empty() and _accept_snapshot_ack(job, page):
				if page == int(job.get("respawn_page", -1)) and job.get("respawn_backpack") == subscription.get("streamed_respawn", {}).get("backpack"):
					subscription.erase("streamed_respawn")
					subscription["next_stream_interest_usec"] = Time.get_ticks_usec() + STREAM_INTEREST_INTERVAL_USEC
		return
	if method in [ROOT_FRAME_ACK,MOVE_FINISHED_MESSAGE]:
		if not multiplayer.is_server() or not ref.is_empty() or ticket != 0 or room != _room_for_peer(sender): return
		if not _subscriptions.has(sender) or str(_subscriptions[sender].room) != room: return
		if method == ROOT_FRAME_ACK:
			if arguments.size()==1 and arguments[0] is int:
				_request_snapshot_with_capabilities(int(arguments[0]),{ROOT_FRAME_CAPABILITY:true})
		elif arguments.size()==3:
			_humanoid_move_finished(room,arguments[0],arguments[1],arguments[2])
		return
	var state: Dictionary
	if multiplayer.is_server():
		if method not in ["FireServer", "InvokeServer"] or room != _room_for_peer(sender) or not _rooms.has(room): return
		state = _rooms[room]
	else:
		if sender != 1 or _client.is_empty() or room != _client.room or method not in ["FireClient", "FireAllClients", "InvokeClient"]: return
		state = _client
	var target: Variant = state.nodes.get(ref)
	if not is_instance_valid(target): return
	var cls := str(target.get_meta("roblox_class", ""))
	if cls != ("RemoteFunction" if method.begins_with("Invoke") else "RemoteEvent"): return
	var owner := _private_owner(target)
	if multiplayer.is_server() and owner != 0 and owner != sender: return
	var decoded:Dictionary=preload("res://addons/roblox_runtime/roblox_remote_values.gd").unpack(arguments,self,state,sender)
	if not decoded.get("ok",false) or not decoded.get("value") is Array:return
	var args:Array=decoded.value
	if multiplayer.is_server():
		var player: Variant = state.nodes.get("player:%d" % sender)
		if not is_instance_valid(player): return
		args.push_front(LuaScriptEngine.BobuxInstance.wrap(player))
	var instance = LuaScriptEngine.BobuxInstance.wrap(target)
	if not method.begins_with("Invoke"):
		instance._shared_event("OnServerEvent" if multiplayer.is_server() else "OnClientEvent").FireArgs(args)
		return
	var callback_name := "OnServerInvoke" if multiplayer.is_server() else "OnClientInvoke"
	var callback: Variant = target.get_meta(callback_name) if target.has_meta(callback_name) else null
	var returned:Variant=callback.callv(args) if callback is Callable else preload("res://addons/roblox_runtime/roblox_function_result.gd").waiting(target,callback_name,args)
	var values:Array=[]
	if returned is RefCounted and returned.get_script()==preload("res://addons/roblox_runtime/roblox_function_result.gd"):
		var deadline:=Time.get_ticks_msec()+15000
		var response:Dictionary=returned.Poll()
		while not response.done and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
			# Room teardown invalidates this invocation's transport context.
			if not multiplayer.has_multiplayer_peer() or not sender in multiplayer.get_peers():return
			if multiplayer.is_server():
				if _rooms.get(room,{}).get("workspace")!=state.workspace:return
			elif _client.get("workspace")!=state.workspace:return
			response=returned.Poll()
		if not response.done or not response.error.is_empty():
			_remote_result.rpc_id(sender,ticket,null,response.error if response.done else "Remote invocation timed out")
			return
		values=response.values
	else:values=[returned]
	var result:Variant=preload("res://addons/roblox_runtime/roblox_remote_values.gd").pack(values,self,state)
	if var_to_bytes(result).size() > CHUNK_BYTES:
		_remote_result.rpc_id(sender, ticket, null, "Remote response exceeds the payload limit")
	else: _remote_result.rpc_id(sender, ticket, result, "")

@rpc("any_peer", "call_remote", "reliable")
func _remote_result(ticket: int, result: Variant, error: String) -> void:
	if OS.get_cmdline_user_args().has("--trace-imported-network"): print("[place-net] result ",ticket," ",result," ",error)
	if not _remote_requests.has(ticket): return
	var request: Dictionary = _remote_requests[ticket]
	if multiplayer.get_remote_sender_id() != int(request.peer): return
	var state: Dictionary = _rooms.get(request.room, {}) if multiplayer.is_server() else _client
	if state.is_empty() or str(state.workspace.get_meta("room_id", "")) != request.room: return
	if not error.is_empty():
		request.error=error
		request.done=true
		return
	var decoded:Dictionary=preload("res://addons/roblox_runtime/roblox_remote_values.gd").unpack(result,self,state,multiplayer.get_remote_sender_id())
	if not decoded.get("ok",false) or not decoded.get("value") is Array:request.error="Invalid remote value";request.done=true;return
	request.values=decoded.value
	request.error = error
	request.done = true

func _exit_tree() -> void:
	if _decode_worker != null:
		_decode_worker.wait_to_finish()
		_decode_worker = null
	_serializer.free()
