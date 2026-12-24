extends Node

signal cue(peer: int, kind: String, data: Dictionary)

const Layout := preload("res://maps/winterfest/layout.gd")
const SOURCE := "res://maps/winterfest/rounds.luau"
const PREVIEW_SAVE := "user://winterfest_preview.cfg"
const INPUTS := ["use", "throw", "cancel", "trail", "halo", "wisp", "off"]

var village: Node3D
var preview := false
var _context: Node
var _input_event: Node
var _lua: Node
var _players: Dictionary = {}
var _preview_progress := ConfigFile.new()
var _closing := false

func _ready() -> void:
	_lua = get_node("/root/LuaScriptEngine")
	if preview:
		_preview_progress.load(PREVIEW_SAVE)
	_context = _instance("WinterfestRounds", "Script", self)
	_input_event = _instance("Input", "BindableEvent", _context)
	var output := _instance("Output", "BindableFunction", _context)
	output.set_meta("OnInvoke", _output)
	var result: Dictionary = _lua.start_script(FileAccess.get_file_as_string(SOURCE), _context, {"realm": "server", "retain": true})
	if not bool(result.get("ok", false)):
		push_error("Winterfest Luau failed: " + str(result.get("error", result)))
		return
	var stands := {}
	for id: String in Layout.STANDS:
		stands[id] = _point(Layout.STANDS[id])
	var doors := []
	for i in 5:
		doors.append(_point(Layout.door(i)))
	var checks := []
	var heights := []
	for step in Layout.OBSTACLES.size():
		checks.append(step + 1 in Layout.CHECKPOINTS)
		heights.append(Layout.OBSTACLES[step].y)
	_fire(0, "configure", {"hidden": Layout.GIFTS.keys(), "stands": stands, "doors": doors, "checkpoints": checks, "heights": heights, "preview": preview})

func sync_peer(peer: int, account: String, body: CharacterBody3D) -> void:
	if account.is_empty():
		return
	if _players.has(peer):
		_players[peer].body = body
	else:
		_players[peer] = {"account": account, "body": body, "action": "", "action_time": -1000, "aim": Vector3.ZERO}

func peer_ids() -> Array:
	return _players.keys()

func remove_peer(peer: int) -> void:
	_players.erase(peer)
	_fire(peer, "leave", {})

func action(peer: int, kind: String, aim: Vector3) -> void:
	if kind not in INPUTS or not _players.has(peer) or not aim.is_finite():
		return
	var player: Dictionary = _players[peer]
	var now := _clock_msec()
	if kind != "cancel" and (not player.action.is_empty() or now - int(player.action_time) < 90):
		return
	player.action_time = now
	player.action = kind
	player.aim = aim

func sample() -> void:
	var now := _clock_msec() / 1000.0
	if _closing:
		return
	if not preview and not Layout.active():
		_closing = true
		for peer in _players:
			cue.emit(peer, "notice", {"text": "Winterfest завершился. Награды сохранены в инвентаре."})
		return
	for peer: int in _players.keys():
		var player: Dictionary = _players[peer]
		var body: CharacterBody3D = player.body
		if not is_instance_valid(body) or not body.is_inside_tree():
			continue
		# Dedicated rooms receive the established Bobux wire position in server
		# coordinates. A headless avatar's scene transform may still be at spawn.
		var world_position: Vector3 = body.global_position if preview else body.get("network_position")
		if not world_position.is_finite():
			continue
		var position := village.to_local(world_position)
		var tick := {
			"account": player.account, "now": now, "position": _point(position),
			"visibleGifts": _visible_gifts(position, body), "pad": village.pad_below(position),
			"inCourse": position.x >= 24 and position.x <= 70 and position.z >= -49 and position.z <= -6,
			"atLine": position.x >= 38 and position.x <= 58 and position.z >= 24.5 and position.z <= 30.6 and absf(position.y) <= 1.6,
			"target": 0, "impact": _point(position),
		}
		var input: String = player.action
		player.action = ""
		if input == "throw" and tick.atLine:
			_trace_throw(body, position, player.aim, tick)
		_fire(peer, input if not input.is_empty() else "tick", tick)

func _clock_msec() -> int:
	# A recording advances gameplay in fixed steps regardless of encoding speed.
	if preview:
		return roundi(1000.0 * Engine.get_physics_frames() / Engine.physics_ticks_per_second)
	return Time.get_ticks_msec()

func _visible_gifts(position: Vector3, body: CharacterBody3D) -> Array:
	var ids := []
	for id: String in Layout.GIFTS:
		var spot := Layout.gift_center(id)
		if absf(position.y + 0.73 - spot.y) > 1.65 or Vector2(position.x - spot.x, position.z - spot.z).length_squared() > 3.35:
			continue
		if _cast(body, position + Vector3.UP * 1.23, spot, 1).is_empty():
			ids.append(id)
	return ids

func _trace_throw(body: CharacterBody3D, position: Vector3, aim: Vector3, tick: Dictionary) -> void:
	var start := position + Vector3.UP * 3.55
	var delta := aim - start
	if delta.length_squared() < 0.01:
		return
	var finish := start + delta.limit_length(30)
	var hit := _cast(body, start, finish, 1 | Layout.TARGET_LAYER)
	if hit.is_empty():
		tick.impact = _point(finish)
		return
	tick.impact = _point(village.to_local(hit.position))
	tick.target = int(hit.collider.get_meta("winterfest_target", 0))

func _cast(body: CharacterBody3D, from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var exclusions: Array[RID] = [body.get_rid()]
	for player: Dictionary in _players.values():
		if is_instance_valid(player.body) and player.body != body:
			exclusions.append(player.body.get_rid())
	var query := PhysicsRayQueryParameters3D.create(village.to_global(from), village.to_global(to), mask, exclusions)
	return village.get_world_3d().direct_space_state.intersect_ray(query)

func _output(peer: int, kind: String, data: Dictionary) -> Variant:
	if not _players.has(peer):
		return null
	if kind in ["preview_read", "preview_write"]:
		if not preview:
			return null
		if kind == "preview_read":
			return _preview_progress.get_value("progress", data.account, {})
		_preview_progress.set_value("progress", data.account, data.document)
		return _preview_progress.save(PREVIEW_SAVE) == OK
	if kind == "warp":
		var point := Layout.FIRING_LINE
		if data.spot == "checkpoint":
			point = Layout.OBBY_START + Vector3.UP * 0.28
			var step := int(data.step)
			if step > 0:
				point = Layout.OBSTACLES[step - 1] + Vector3.UP * 0.32
		data["position"] = village.to_global(point)
	cue.emit(peer, kind, data)
	return null

func _fire(peer: int, action_name: String, data: Dictionary) -> void:
	if is_instance_valid(_input_event):
		_lua.fire_roblox_instance_event(_input_event, "Event", [peer, action_name, data])

func _exit_tree() -> void:
	if is_instance_valid(_lua) and is_instance_valid(_context):
		_lua.stop_script(_context)

static func _point(at: Vector3) -> Array:
	return [at.x, at.y, at.z]

static func _instance(node_name: String, class_name_value: String, parent: Node) -> Node:
	var node := Node.new()
	node.name = node_name
	node.set_meta("roblox_class", class_name_value)
	parent.add_child(node)
	return node
