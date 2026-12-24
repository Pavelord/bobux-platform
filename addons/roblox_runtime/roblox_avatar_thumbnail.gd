extends RefCounted

const THUMBNAIL_TYPES := ["AvatarHeadShot", "AvatarBust", "AvatarThumbnail"]
const THUMBNAIL_SIZES := [48, 180, 420, 60, 100, 150, 352]
const LEGACY_THUMBNAIL_SIZES := [48, 100, 180, 352, 420, 720, 60, 150]

static var cache: Dictionary = {}
static var pending: Dictionary = {}

# Legacy avatar URLs refer to the Player.UserId of this session. Render that
# player's Bobux outfit locally, never request an unrelated Roblox account.
static func user_id(source: String) -> String:
	var clean := source.strip_edges().to_lower()
	if clean.begins_with("rbxthumb://"):
		if not ("type=avatar" in clean): return ""
	elif not (clean.begins_with("www.roblox.com/thumbs/avatar.ashx?") or clean.begins_with("https://www.roblox.com/thumbs/avatar.ashx?") or clean.begins_with("http://www.roblox.com/thumbs/avatar.ashx?")):
		return ""
	for field in source.replace("?", "&").split("&"):
		if field.get_slice("=", 0).to_lower() == "id": return field.get_slice("=", 1).uri_decode()
	return ""

static func profile_for(target: Node, identity: String) -> Dictionary:
	var players := target
	while players != null and players.get_meta("roblox_class", "") != "Players":
		players = players.get_parent()
	if players == null or not players.is_inside_tree(): return {}
	var engine := players.get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return {}
	for player in players.get_children():
		if player.get_meta("roblox_class", "") != "Player" or _identity(player.get_meta("UserId", "")) != identity: continue
		var character: Node = engine._bound_character_for_player(player)
		var data := {}
		if is_instance_valid(character):
			for key in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]:
				data[key] = character.get(key + "_color")
			for key in ["face_texture_path", "chest_badge_texture_path", "shirt_texture_path", "pants_texture_path", "equipped_avatar_items"]:
				data[key] = character.get(key)
		else:
			var session := players.get_tree().root.get_node_or_null("UserSession")
			if session == null or player.name != &"LocalPlayer" or _identity(session.user_id) != identity: return {}
			data = session.avatar_data.duplicate(true)
		return {"id": identity, "username": player.get_meta("Name", player.name), "avatar_data": data}
	return {}

static func _identity(value: Variant) -> String:
	var text := str(value) if not value is float else str(value).trim_suffix(".0")
	return text if not text.is_empty() else "0"


static func request(players: Node, user: Variant, kind: int, pixels: int) -> Dictionary:
	var identity := _identity(user)
	var url := "rbxthumb://type=%s&id=%s&w=%d&h=%d" % [THUMBNAIL_TYPES[kind], identity.uri_encode(), pixels, pixels]
	var profile := profile_for(players, identity)
	var key := _prepare(players.get_tree(), profile, kind, pixels) if not profile.is_empty() else ""
	return {"content": url, "key": key}


static func status(key: String) -> int:
	if cache.has(key): return 1
	return 0 if pending.has(key) else -1


static func render(target: TextureRect, profile: Dictionary, source: String) -> void:
	if not target.is_inside_tree(): return
	var lower := source.to_lower()
	var kind := 2
	if "type=avatarheadshot" in lower: kind = 0
	elif "type=avatarbust" in lower: kind = 1
	var pixels := 320
	for field in lower.replace("?", "&").split("&"):
		if not field.begins_with("w="): continue
		var requested_pixels := int(field.get_slice("=", 1))
		if requested_pixels in THUMBNAIL_SIZES or requested_pixels in LEGACY_THUMBNAIL_SIZES:
			pixels = requested_pixels
		break
	var tree := target.get_tree()
	var key := _prepare(tree, profile, kind, pixels)
	var target_ref := weakref(target)
	while pending.has(key) and target_ref.get_ref() != null:
		await tree.process_frame
	var live := target_ref.get_ref() as TextureRect
	if live != null and cache.has(key):
		live.texture = cache[key]


static func _prepare(tree: SceneTree, profile: Dictionary, kind: int, pixels: int) -> String:
	var key := JSON.stringify([profile, kind, pixels]).sha256_text()
	if status(key) == -1 and DisplayServer.get_name() != "headless" and pending.size() < 16:
		pending[key] = true
		_capture.call_deferred(tree, profile, key, kind, pixels)
	return key


static func _capture(tree: SceneTree, profile: Dictionary, key: String, kind: int, pixels: int) -> void:
	# Reuse the avatar renderer used by the social UI. Keep its lifetime
	# independent of any one waiting script or ImageLabel.
	var viewport := preload("res://scripts/lobby/friends_builder.gd")._create_avatar_render_viewport(tree.root, profile)
	if viewport == null:
		pending.erase(key)
		return
	viewport.size = Vector2i(pixels, pixels)
	var camera := viewport.get_child(0) as Camera3D
	if kind != 1:
		var center := 4.35 if kind == 0 else 2.45
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 2.5 if kind == 0 else 5.6
		camera.position = Vector3(0, center, 9)
		camera.look_at(Vector3(0, center, 0))
	await tree.create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	pending.erase(key)
	if not is_instance_valid(viewport): return
	var captured := viewport.get_texture().get_image()
	if captured != null and not captured.is_empty():
		var texture := ImageTexture.create_from_image(captured)
		if cache.size() >= 64: cache.erase(cache.keys()[0])
		cache[key] = texture
	viewport.queue_free()
