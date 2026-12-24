extends RefCounted
## Proofs shared by Bobux's account API and dedicated WebSocket servers.
const Encoding = preload("res://scripts/avatar/appearance_ticket.gd")
const MEMBERSHIP_META := &"_bobux_room_groups"
const JOIN_META := &"_bobux_room_join_data"
const MAX_ACCOUNT_TICKET := 65536
const MAX_TELEPORT_TICKET := 8192
const TELEPORT_TTL := 180
const MAX_DATA_BYTES := 4096
const ACCOUNT_DOMAIN := "bobux-runtime-account:v1."
const TELEPORT_DOMAIN := "bobux-runtime-teleport:v1."

static func place_id(map_id: String) -> int:
	if map_id.is_empty(): return 0
	var digest := map_id.sha256_buffer()
	var id := 0
	for index in 6:
		id = (id << 8) | int(digest[index])
	return (1 << 48) + id

static func secret() -> String:
	return OS.get_environment(Encoding.SECRET_ENV)

static func verify_account(ticket: Variant, key: String, user: String, room: String, challenge: String, now: int) -> Dictionary:
	if user.is_empty() or not Encoding.valid_challenge(challenge): return {}
	var claims := _verify(ticket, key, ACCOUNT_DOMAIN, MAX_ACCOUNT_TICKET, 120, now)
	if claims.get("sub") != user or claims.get("room_id") != room or claims.get("challenge") != challenge: return {}
	var raw: Variant = claims.get("groups")
	if not raw is Array or raw.size() > 128: return {}
	var groups := {}
	for entry in raw:
		if not entry is Array or entry.size() != 3 or not Encoding._safe_integer(entry[0]) or int(entry[0]) <= 0: return {}
		if not Encoding._safe_integer(entry[1]) or int(entry[1]) < 1 or int(entry[1]) > 255 or not entry[2] is String or entry[2].length() > 64: return {}
		groups[int(entry[0])] = [int(entry[1]), entry[2]]
	return {"user_id": user, "groups": groups}

static func issue_teleport(key: String, user: String, room: String, source_room: String, source_map: String, target_map: String, payload: Variant, request: String, now: int) -> String:
	if key.to_utf8_buffer().size() < 32 or user.is_empty() or room.is_empty(): return ""
	var encoded := Encoding._encode(JSON.stringify({
		"sub": user, "room_id": room, "source_room": source_room, "from": source_map, "to": target_map,
		"data": payload, "nonce": request, "iat": now, "exp": now + TELEPORT_TTL,
	}).to_utf8_buffer())
	var ticket := encoded + "." + Encoding._encode(_sign(key, TELEPORT_DOMAIN, encoded))
	return ticket if ticket.length() <= MAX_TELEPORT_TICKET else ""

static func verify_teleport(ticket: Variant, key: String, user: String, room: String, map_id: String, now: int) -> Dictionary:
	if user.is_empty(): return {}
	var claims := _verify(ticket, key, TELEPORT_DOMAIN, MAX_TELEPORT_TICKET, TELEPORT_TTL, now)
	if claims.get("sub") != user or claims.get("room_id") != room or claims.get("to") != map_id: return {}
	if not Encoding._valid_identifier(claims.get("from"), 200) or not Encoding.valid_challenge(claims.get("nonce")): return {}
	if not Encoding._valid_identifier(claims.get("source_room"), 160): return {}
	return claims

static func _sign(key: String, domain: String, encoded: String) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), (domain + encoded).to_utf8_buffer())

static func _verify(ticket: Variant, key: String, domain: String, limit: int, ttl: int, now: int) -> Dictionary:
	if key.to_utf8_buffer().size() < 32 or not ticket is String or ticket.length() > limit: return {}
	var parts: PackedStringArray = ticket.split(".")
	if parts.size() != 2 or parts[1].length() != 43: return {}
	var signature := Encoding._decode(parts[1])
	if signature.size() != 32 or Encoding._encode(signature) != parts[1]: return {}
	if not Crypto.new().constant_time_compare(_sign(key, domain, parts[0]), signature): return {}
	var bytes := Encoding._decode(parts[0])
	if bytes.is_empty() or not Encoding._valid_utf8(bytes): return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary or not Encoding._safe_integer(parsed.get("iat")) or not Encoding._safe_integer(parsed.get("exp")): return {}
	var issued: int = int(parsed.iat)
	var expires: int = int(parsed.exp)
	if issued < 0 or issued > now + 5 or expires <= now or expires <= issued or expires - issued > ttl: return {}
	return parsed
