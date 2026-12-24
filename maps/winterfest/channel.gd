extends Node

const Layout := preload("res://maps/winterfest/layout.gd")
const Session := preload("res://maps/winterfest/session.gd")
const HUD := preload("res://maps/winterfest/hud.gd")

var studio := false
var main: Node
var players: Node3D
var dedicated := false
var _rooms: Dictionary = {}
var _preview_session: Node
var _village: Node3D
var _hud: CanvasLayer
var _elapsed := 0.0
var _unverified: Dictionary = {}

func mount(village: Node3D, room: String, preview: bool) -> void:
	var lost_star := village.has_meta("lost_star")
	if dedicated or preview:
		var session: Node = preload("res://maps/lost_star/session.gd").new() if lost_star else Session.new()
		session.village = village
		session.preview = preview
		session.cue.connect(_publish)
		if preview:
			_preview_session = session
		else:
			_rooms[room] = session
		village.add_child(session)
	if not dedicated:
		_village = village
		_hud = preload("res://maps/lost_star/hud.gd").new() if lost_star else HUD.new()
		_hud.village = village
		_hud.channel = self
		_hud.preview = preview
		village.add_child(_hud)

func _physics_process(delta: float) -> void:
	if studio and not input_enabled(): return
	if _rooms.is_empty() and not is_instance_valid(_preview_session):
		return
	_elapsed += delta
	if _elapsed < 0.07:
		return
	_elapsed = 0.0
	if is_instance_valid(_preview_session):
		var body := local_body()
		if body != null:
			var account := UserSession.user_id if not UserSession.user_id.is_empty() else "local"
			_preview_session.sync_peer(1, account, body)
			_preview_session.sample()
	for room: String in _rooms.keys():
		var session: Variant = _rooms[room]
		if not is_instance_valid(session):
			_rooms.erase(room)
			continue
		var peers: Array[int] = NetworkManager.get_room_member_peer_ids(room)
		for peer: int in session.peer_ids():
			if peer not in peers:
				session.remove_peer(peer)
		for peer in peers:
			var body := players.get_node_or_null(str(peer)) as CharacterBody3D
			if body == null:
				continue
			var account := str(NetworkManager.get_runtime_player(peer).get("user_id", ""))
			if account.is_empty():
				if not _unverified.has(peer):
					_unverified[peer] = true
					_receive_cue.rpc_id(peer, "notice", {"text": "Не удалось подтвердить аккаунт Bobux. Перезайдите в игру."})
				continue
			session.sync_peer(peer, account, body)
		session.sample()
	for peer: int in _unverified.keys():
		if NetworkManager.get_peer_room_id(peer).is_empty():
			_unverified.erase(peer)

func local_body() -> CharacterBody3D:
	return main.call("_get_studio_playtest_player" if studio else "_get_local_player") as CharacterBody3D

# Reset can originate from the pause menu, where ordinary input is disabled.
func reset_rider(peer: int) -> void:
	if dedicated:
		var session: Node = _rooms.get(NetworkManager.get_peer_room_id(peer))
		if is_instance_valid(session) and session.has_method("reset_rider"):
			session.reset_rider(peer)
	elif is_instance_valid(_preview_session):
		if _preview_session.has_method("reset_rider"): _preview_session.reset_rider(1)
	elif is_instance_valid(_hud) and _hud.has_method("release_sled"):
		_hud.release_sled()

func input_enabled() -> bool:
	if studio: return main.studio_playtest_active and not main.studio_playtest_paused
	return not GameState.network_gameplay_frozen and not bool(main.call("is_runtime_menu_open"))

func send_input(kind: String, pointer: Vector2 = Vector2.INF) -> void:
	if not is_instance_valid(_village) or not input_enabled():
		return
	var aim := Vector3.ZERO
	if kind == "throw":
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		var screen := pointer if pointer.is_finite() else get_viewport().get_visible_rect().size * 0.5
		var near := camera.project_ray_origin(screen)
		var far := near + camera.project_ray_normal(screen) * 65.0
		var ray := PhysicsRayQueryParameters3D.create(near, far, Layout.TARGET_LAYER | 1)
		var body := local_body()
		if body != null: ray.exclude = [body.get_rid()]
		var hit := _village.get_world_3d().direct_space_state.intersect_ray(ray)
		aim = _village.to_local(hit.get("position", far))
	if is_instance_valid(_preview_session):
		_preview_session.action(1, kind, aim)
	elif multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_request_action.rpc_id(1, kind, aim)

func send_steering(input: Vector2) -> void:
	if not is_instance_valid(_village) or not _village.has_meta("lost_star") or not input_enabled() or not input.is_finite():
		return
	var axis := Vector3(input.x, input.y, 0)
	if is_instance_valid(_preview_session):
		_preview_session.action(1, "axis", axis)
	elif multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_request_axis.rpc_id(1, axis)

@rpc("any_peer", "unreliable_ordered")
func _request_axis(axis: Vector3) -> void:
	if not dedicated or not axis.is_finite(): return
	var peer := multiplayer.get_remote_sender_id()
	var session: Node = _rooms.get(NetworkManager.get_peer_room_id(peer))
	if is_instance_valid(session) and session.village.has_meta("lost_star"):
		session.action(peer, "axis", axis)

@rpc("any_peer", "reliable")
func _request_action(kind: String, aim: Vector3) -> void:
	if not dedicated:
		return
	var peer := multiplayer.get_remote_sender_id()
	var room := NetworkManager.get_peer_room_id(peer)
	var session: Variant = _rooms.get(room)
	if is_instance_valid(session) and kind.length() <= 6:
		session.action(peer, kind, aim)

func _publish(peer: int, kind: String, data: Dictionary) -> void:
	if kind == "warp":
		var aim_camera: bool = data.spot in ["firing_line", "arena"]
		if dedicated:
			var target: Vector3 = data.position
			if data.spot == "spawn":
				target = main.call("_get_spawn_position_for_peer", peer)
			main.call("_teleport_peer_to_position", peer, target)
			if aim_camera: _receive_cue.rpc_id(peer, "aim", {})
		else:
			var body := local_body()
			if body != null:
				body.teleport_to_position(data.position)
			if aim_camera: _face_targets()
	elif dedicated:
		if not NetworkManager.get_peer_room_id(peer).is_empty():
			_receive_cue.rpc_id(peer, kind, data)
	else:
		_receive_cue(kind, data)

@rpc("authority", "reliable")
func _receive_cue(kind: String, data: Dictionary) -> void:
	if kind == "aim":
		_face_targets()
	elif is_instance_valid(_hud):
		_hud.present(kind, data)

func _face_targets() -> void:
	var body := local_body()
	if body != null:
		var pivot := body.get_node_or_null("CameraPivot") as Node3D
		if pivot != null:
			var yaw := 0.0 if is_instance_valid(_village) and _village.has_meta("lost_star") else PI
			pivot.rotation = Vector3(-0.03, yaw, 0)
