extends RefCounted

## A room-local directory. Never fetch arbitrary accounts, fabricate IDs or
## reuse information from another DataModel. Bobux account IDs are opaque
## strings; Studio also uses numeric IDs (including signed-out test players).
const InstanceTree := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const METHODS := ["GetPlayerByUserId", "GetUserIdFromNameAsync", "GetNameFromUserIdAsync"]
const BULK := "GetUserInfosByUserIdsAsync"
const MAX_SAFE_NUMBER := 9007199254740991

static func joined(player: Node) -> bool:
	return is_instance_valid(player) and not player.is_queued_for_deletion() \
		and player.get_meta("roblox_class", "") == "Player" \
		and bool(player.get_meta("bobux_player_joined", false))

static func display_name(player: Node) -> String:
	var display := str(player.get_meta("DisplayName", ""))
	return InstanceTree.name_of(player) if display.is_empty() else display

static func _id_key(id: Variant) -> String:
	if id is String: return id if not id.strip_edges().is_empty() else ""
	if id is int or id is float:
		if not is_finite(float(id)) or id < -MAX_SAFE_NUMBER or id > MAX_SAFE_NUMBER or int(id) != id: return ""
		return str(int(id))
	return ""

static func lookup(players: Node, method: String, arg: Variant) -> Variant:
	var by_name := method == "GetUserIdFromNameAsync"
	var key := ""
	if by_name:
		if arg is String: key = arg.to_lower()
	else:
		key = _id_key(arg)
	if key.is_empty():
		return Policy.error_value("Players.%s expects a valid %s" % [method, "username" if by_name else "user ID"])
	var found: Node = null
	for player in players.get_children():
		if not joined(player): continue
		var candidate := _id_key(player.get_meta("UserId", ""))
		if candidate.is_empty(): continue
		if by_name: candidate = InstanceTree.name_of(player).to_lower()
		if candidate != key: continue
		if found != null:
			# A malformed room or two equal hints must not select an arbitrary account.
			return Policy.error_value("Players.%s: ambiguous player in this session" % method)
		found = player
	if method == "GetPlayerByUserId": return found
	if found == null:
		return Policy.error_value("Players.%s: user not available in this session" % method)
	return found.get_meta("UserId") if by_name else InstanceTree.name_of(found)

static func user_infos(service: Node, ids: Variant) -> Variant:
	var root := service.get_parent()
	if not InstanceTree.is_root(root): return Policy.error_value("UserService is not attached to a DataModel")
	var players: Node = root.get_service("Players")
	if not is_instance_valid(players): return Policy.error_value("Players is unavailable")
	# The native bridge may use a Dictionary for an empty Lua table or an
	# indexed table. A sparse dictionary is not a request array.
	if ids is Dictionary:
		var array := []
		for i in range(1, ids.size() + 1):
			if ids.has(i): array.append(ids[i])
			elif ids.has(float(i)): array.append(ids[float(i)])
			else: return Policy.error_value("Expected a dense user ID array")
		ids = array
	if not ids is Array: return Policy.error_value("Expected a user ID array")
	var requested := {}
	for id in ids:
		var key := _id_key(id)
		if key.is_empty() or (key.is_valid_int() and key.to_int() <= 0): continue
		requested[key] = true
	var result := {}
	for player in players.get_children():
		if not joined(player): continue
		var id: Variant = player.get_meta("UserId", "")
		var key := _id_key(id)
		if not requested.has(key): continue
		if result.has(key): return Policy.error_value("Duplicate player ID in this session")
		result[key] = {
			"Id": id, "Username": InstanceTree.name_of(player), "DisplayName": display_name(player),
			"HasVerifiedBadge": is_same(player.get_meta("HasVerifiedBadge", false), true),
		}
	return result.values()
