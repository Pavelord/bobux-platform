extends "res://maps/winterfest/session.gd"

const Lost := preload("res://maps/lost_star/layout.gd")
const Sled := preload("res://maps/lost_star/sled.gd")
const LOCAL_SAVE := "user://winterfest_lost_star.cfg"

var _runs: Dictionary = {}
var _cabin_names: Array[String] = []
var _pickup_spots: Dictionary[String, Vector3] = {}
var _sort_spots: Array[Vector3] = []

func _ready() -> void:
	_lua = get_node("/root/LuaScriptEngine")
	if preview and not village.studio_playtest:
		_preview_progress.load(LOCAL_SAVE)
	if not village.script_ref.is_empty():
		# Bind to the server Script already started by the imported-place scheduler.
		_context = _lua.find_instance_by_ref(village.map_root, village.script_ref)
		if not is_instance_valid(_context) or not _context.has_meta("bobux_script_runtime_id"):
			push_warning("LostStarService is missing, disabled or did not start")
			return
		_input_event = _lua.find_instance_by_ref(village.map_root, "winter_input")
		var bridge: Node = _lua.find_instance_by_ref(village.map_root, "winter_output")
		if not is_instance_valid(_input_event) or not is_instance_valid(bridge):
			push_warning("LostStarService requires Input and Output")
			return
		bridge.set_meta("OnInvoke", _output)
		var starts := {}
		starts[int(_context.get_meta("bobux_script_runtime_id"))] = true
		while _lua.count_pending_script_startup(starts) > 0:
			await get_tree().process_frame
	else:
		# Read-only compatibility for earlier local archives.
		_context = _instance("LostStarService", "Script", self)
		_input_event = _instance("Input", "BindableEvent", _context)
		var output := _instance("Output", "BindableFunction", _context)
		output.set_meta("OnInvoke", _output)
		var source: Dictionary = village.sources
		_instance("Progress", "ModuleScript", _context).set_meta("code", str(source.get("progress", "")))
		_instance("Activities", "ModuleScript", _context).set_meta("code", str(source.get("activities", "")))
		var started: Dictionary = _lua.start_script(str(source.get("story", "")), _context, {"realm": "server", "retain": true})
		if not started.get("ok", false):
			push_error("The Lost Star Luau failed: " + str(started.get("error", started)))
			return
	var gifts := {}
	var modes := {}
	var days := {}
	var heights := []
	var checks := {}
	for id: String in Lost.GIFTS:
		gifts[id] = {"name": Lost.GIFTS[id][0], "coins": 10}
		_pickup_spots[id] = village.gift_point(id, Lost.GIFTS[id][2])
	for id: String in Lost.SECRETS:
		gifts[id] = {"name": Lost.SECRETS[id][0], "coins": 25}
	for id in ["switch", "crystal"]:
		_pickup_spots[id] = village.gift_point(id, Lost.SECRETS[id][2])
	for i in Lost.SORT_PADS.size():
		_sort_spots.append(village.packing_station(i))
	for id: String in Lost.MODES:
		var mode: Dictionary = Lost.MODES[id]
		modes[id] = {"title": mode.title, "seconds": mode.seconds, "goal": mode.goal}
		gifts["trial_" + id] = {"name": "Подарок · " + mode.title, "coins": 35}
	for day: int in Lost.DAILY_CURRENCY:
		days["day_%d" % day] = Lost.DAILY_CURRENCY[day]
	for index in Lost.OBBY.size():
		heights.append(village.point("platform:%d" % index, Lost.OBBY[index]).y)
	for check: int in Lost.CHECKS: checks[str(check)] = true
	for cabin: Array in Lost.CABINS: _cabin_names.append(cabin[2])
	_fire(0, "configure", {
		"gifts": gifts, "modes": modes, "daily": days, "heights": heights, "checks": checks,
		"bells": Lost.BELL_ORDER, "clock": Lost.CLOCK_ORDER, "preview": preview,
		"fullBonus": 300, "questBonus": 50, "finaleBonus": 200,
	})

func action(peer: int, kind: String, aim: Vector3) -> void:
	if kind == "axis":
		if _runs.has(peer) and aim.is_finite():
			var run: Dictionary = _runs[peer]
			var now := _clock_msec()
			if now - int(run.get("last_input", -1000)) >= 48:
				run.steering = Vector2(aim.x, aim.y).limit_length()
				run.last_input = now
		return
	super.action(peer, kind, aim)
	if kind == "cancel" and _runs.has(peer) and aim.is_finite():
		# Release now, even if the script has to wait for the next sample.
		_stop_sled(peer)
		cue.emit(peer, "sled_stop", {})
		var player: Dictionary = _players[peer]
		if not player.get("skip_sled_return", false) and is_instance_valid(player.body):
			# Put the rider on solid ground even when the Luau tick is delayed.
			_output(peer, "warp", {"spot":"lift"})
			player.skip_sled_return = true

func remove_peer(peer: int) -> void:
	_stop_sled(peer)
	super.remove_peer(peer)

# A character reset supersedes the normal "cancel and return to lift" warp.
# Keep the Luau player and the save queue alive, including during countdown.
func reset_rider(peer: int) -> void:
	if not _players.has(peer): return
	var player: Dictionary = _players[peer]
	if not _runs.has(peer) and not player.get("sled_active", false):
		if player.get("sled_prompt", false) and player.action == "use": player.action = ""
		return
	player.skip_sled_return = true
	action(peer, "cancel", Vector3.ZERO)

func _physics_process(delta: float) -> void:
	if _runs.is_empty(): return
	if village.studio_playtest and not village.get_parent().input_enabled(): return
	for peer: int in _runs.keys():
		var run: Dictionary = _runs[peer]
		if _clock_msec() - int(run.get("last_input", -1000)) > 330:
			run.steering = Vector2.ZERO
		var seat: Variant = run.get("seat")
		if preview:
			var rider: Variant = _players[peer].body
			if not is_instance_valid(seat) or not is_instance_valid(rider) or rider.get("_seated_part") != seat:
				action(peer, "cancel", Vector3.ZERO)
				continue
		var previous: Vector3 = run.position
		Sled.advance(run, village.sled_path, delta)
		# At minimum speed the sled travels three studs per second. A missed
		# gate or finish normally waits only one sample for the Luau response.
		run.stalled = float(run.get("stalled", 0.0)) + delta if previous.is_equal_approx(run.position) else 0.0
		if not run.position.is_finite() or not is_finite(run.yaw) or run.stalled > 1.5:
			action(peer, "cancel", Vector3.ZERO)
			continue
		if is_instance_valid(seat):
			seat.position = run.position
			seat.rotation.y = run.yaw

func sample() -> void:
	if _closing: return
	var utc := Time.get_unix_time_from_system()
	if not preview and not Layout.active(utc):
		_closing = true
		for peer: int in _players:
			if _runs.has(peer):
				_stop_sled(peer)
				cue.emit(peer, "sled_stop", {})
			cue.emit(peer, "notice", {"text": "Winterfest завершился. Прогресс сохранён."})
		return
	var now := _clock_msec() / 1000.0
	for peer: int in _players.keys():
		var player: Dictionary = _players[peer]
		if not is_instance_valid(player.body) or not player.body.is_inside_tree(): continue
		var body: CharacterBody3D = player.body
		var world_pos: Vector3 = body.global_position if preview else body.get("network_position")
		var run: Dictionary = _runs.get(peer, {})
		if not run.is_empty():
			world_pos = village.to_global(run.position)
			if not preview:
				cue.emit(peer, "sled_pose", {"position": run.position, "yaw": run.yaw})
		if not world_pos.is_finite(): continue
		var at := village.to_local(world_pos)
		var tick := _sample_position(at, body)
		tick.merge({"account": player.account, "now": now, "utcDay": floori(utc / 86400),
			"day": Lost.daily_unlock_day(utc, preview), "cabins": _cabin_names, "sled": run.get("step", 0), "sledMiss": run.get("miss", false),
			"target": 0, "impact": _point(at)})
		if not run.is_empty() and int(run.step) < Lost.SLED_GATE.size():
			var lateral := float(Lost.SLED_GATE[int(run.step)]) - float(run.offset)
			tick.steerHint = "Держи курс" if absf(lateral) < 1.35 else ("← Левее" if lateral < 0 else "Правее →")
		var input: String = player.action
		player.action = ""
		if input == "throw" and tick.arena:
			var start := at + Vector3.UP * 3.55
			var finish := start + (Vector3(player.aim) - start).limit_length(44.0)
			var hit := _cast(body, start, finish, 1 | Layout.TARGET_LAYER)
			if not hit.is_empty():
				tick.target = int(hit.collider.get_meta("winterfest_target", 0))
				finish = village.to_local(hit.position)
			tick.impact = _point(finish)
		_fire(peer, input if not input.is_empty() else "tick", tick)

func _sample_position(at: Vector3, body: CharacterBody3D) -> Dictionary:
	var mode := ""
	for id: String in Lost.MODES:
		if _near(at, village.point("activity:" + id, Lost.MODES[id].point), 3.6):
			mode = id
			break
	var reachable: Array[String] = []
	for id in _pickup_spots:
		if _reach_box(at, _pickup_spots[id], body): reachable.append(id)
	if reachable.size() > 1:
		reachable.sort_custom(func(a: String, b: String): return at.distance_squared_to(_pickup_spots[a]) < at.distance_squared_to(_pickup_spots[b]))
	var door := 0
	for i in 5:
		if _near(at, village.delivery_point(i), 2.9):
			door = i + 1
			break
	var day := 0
	for i: int in Lost.DAILY_CURRENCY:
		if _near(at, village.gift_point("day_%d" % i, Lost.daily_point(i)), 1.68):
			day = i
			break
	var bell := 0
	for i in 3:
		if _near(at, Vector3(16.5 + i * 3.4, 0, 2.3), 1.62):
			bell = i + 1
			break
	var pad: int = village.pad_below(at)
	var icefall: bool = pad > 0 and village.has_icicle(pad - 1) and village.icefall_height(pad - 1) < 3.3
	return {"gift": "" if reachable.is_empty() else reachable[0], "reachableGifts": reachable,
		"mode": mode, "door": door, "daily": day, "bell": bell, "pad": pad, "height": at.y,
		"sort": _which(at, _sort_spots, 1.65), "clock": _which(at, Lost.CLOCK_PADS, 1.52),
		"gate": _near(at, Lost.FACTORY_SWITCH, 2.35), "fishing": _near(at, Lost.FISH_SPOT, 5.8),
		"bob": _near(at, Lost.BOB_APPROACH, 3.4), "finale": _near(at, Lost.STAR_BOTTOM, 3.55),
		"lift": _near(at, Lost.LIFT, 3.6), "icefall": icefall,
		"arena": absf(at.x - Lost.ARENA.x) <= 21.0 and at.z >= -24.5 and at.z <= 1.0 and at.y < 5.4,
		"outside": at.y < -12.0 or absf(at.x) > Lost.EXTENT.x + 3 or absf(at.z) > Lost.EXTENT.y + 3}

func _reach_box(from: Vector3, at: Vector3, body: CharacterBody3D) -> bool:
	if not _near(from, at, 3.15): return false
	var ribbon := at + Vector3.UP * 0.87
	return _cast(body, from + Vector3.UP * 1.65, ribbon, 1).is_empty() or _cast(body, from + Vector3.UP * 2.5, ribbon, 1).is_empty()

static func _which(at: Vector3, spots: Array, radius: float) -> int:
	for i in spots.size():
		if _near(at, spots[i], radius): return i + 1
	return 0

static func _near(at: Vector3, spot: Vector3, radius: float) -> bool:
	return absf(at.y - spot.y) < 1.85 and Vector2(at.x - spot.x, at.z - spot.z).length_squared() <= radius * radius

func _output(peer: int, kind: String, data: Dictionary) -> Variant:
	if not _players.has(peer): return null
	if kind == "preview_read" and preview:
		return _preview_progress.get_value("progress", data.account, {})
	if kind == "preview_write" and preview:
		_preview_progress.set_value("progress", data.account, data.document)
		return village.studio_playtest or _preview_progress.save(LOCAL_SAVE) == OK
	var player: Dictionary = _players[peer]
	if kind == "state":
		player.sled_active = data.mode == "sled"
		player.sled_prompt = data.get("nextMode", "") == "sled"
		if not player.sled_active:
			# The rider may already be standing on the start pad. Accept a new
			# launch as soon as the cancellation is acknowledged.
			if player.erase("skip_sled_return"): player.action_time = -1000
			if _runs.has(peer): _stop_sled(peer)
	if kind == "warp":
		if player.get("skip_sled_return", false) and data.spot == "lift": return null
		var spot: Vector3 = village.point("spawn", Lost.SPAWN)
		match str(data.spot):
			"square": spot = Lost.STAR_BOTTOM + Vector3.BACK * 3.47
			"arena": spot = Lost.FIRING
			"lift": spot = village.point("activity:sled", Lost.MODES.sled.point)
			"sled_finish": spot = village.point("sled_finish", Lost.SLED_FINISH)
			"checkpoint":
				var check := int(data.step)
				spot = village.point("platform:%d" % (check - 1), Lost.OBBY[check - 1]) if check > 0 else village.point("activity:climb", Lost.MODES.climb.point)
		data.position = village.to_global(spot + Vector3.UP * 0.18)
	elif kind == "sled_start":
		if player.get("skip_sled_return", false) or _runs.has(peer): return null
		var run := Sled.begin(village.sled_path)
		_runs[peer] = run
		if preview:
			var seat := Sled.mount(village, run.position, run.yaw)
			run.seat = seat
			_players[peer].body.call("_enter_seat", seat)
		data = {"position": run.position, "yaw": run.yaw}
	elif kind == "sled_stop":
		if not _runs.has(peer): return null
		_stop_sled(peer)
	cue.emit(peer, kind, data)
	return null

func _stop_sled(peer: int) -> void:
	var run: Dictionary = _runs.get(peer, {})
	_runs.erase(peer)
	var seat: Variant = run.get("seat")
	if is_instance_valid(seat):
		var body: Variant = _players[peer].body
		if is_instance_valid(body) and body.get("_seated_part") == seat:
			body.call("_leave_seat", false)
		seat.queue_free()

func _fire(peer: int, action_name: String, data: Dictionary) -> void:
	if is_instance_valid(_input_event):
		_lua.fire_roblox_instance_event(_input_event, "Event", [{"peer": peer, "action": action_name, "tick": data}])
