extends RefCounted
## Server-side verifier for character_skins.mjs v1/v2. No key default.
## Clients render server-approved state; the shared secret stays in server env.
const REM_SKIN_ID := "rem_rezero"
const SECRET_ENV := "BOBUX_APPEARANCE_TICKET_SECRET"
const MAX_TTL := 120
const MAX_SAFE_INTEGER := 9007199254740991.0
const BASE64URL := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
const CLAIM_KEYS := ["v", "sub", "skin_id", "room_id", "iat", "exp"]

static func _failure(code: String = "invalid_appearance_ticket") -> Dictionary:
	return {"ok": false, "error": code}

static func _valid_identifier(value: Variant, maximum: int) -> bool:
	if not value is String or value.is_empty() or value != value.strip_edges(): return false
	# Node's string.length is UTF-16; keep the same boundary for Unicode room IDs.
	var units := 0
	for index in value.length():
		var codepoint: int = value.unicode_at(index)
		if codepoint < 32 or (codepoint >= 127 and codepoint <= 159): return false
		units += 2 if codepoint > 65535 else 1
	return units <= maximum

static func _safe_integer(value: Variant) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and absf(number) <= MAX_SAFE_INTEGER and floor(number) == number

static func valid_challenge(value: Variant) -> bool:
	if not value is String or value.length() != 64: return false
	for character in value:
		if not "0123456789abcdef".contains(character): return false
	return true

static func _encode(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").replace("=", "")

static func _decode(encoded: String) -> PackedByteArray:
	if encoded.is_empty() or encoded.length() % 4 == 1: return PackedByteArray()
	for character in encoded:
		if not BASE64URL.contains(character): return PackedByteArray()
	var padded := encoded.replace("-", "+").replace("_", "/")
	padded += "=".repeat((4 - padded.length() % 4) % 4)
	return Marshalls.base64_to_raw(padded)

static func _valid_utf8(bytes: PackedByteArray) -> bool:
	# Validate before get_string_from_utf8 so malformed authenticated bytes fail
	# without producing Godot decoder errors in the server log.
	var index := 0
	while index < bytes.size():
		var first := int(bytes[index])
		if first <= 127:
			index += 1
			continue
		var count := 0
		var second_min := 128
		var second_max := 191
		if first >= 194 and first <= 223: count = 2
		elif first >= 224 and first <= 239:
			count = 3
			if first == 224: second_min = 160
			if first == 237: second_max = 159
		elif first >= 240 and first <= 244:
			count = 4
			if first == 240: second_min = 144
			if first == 244: second_max = 143
		else: return false
		if index + count > bytes.size(): return false
		if bytes[index + 1] < second_min or bytes[index + 1] > second_max: return false
		for offset in range(2, count):
			if bytes[index + offset] < 128 or bytes[index + offset] > 191: return false
		index += count
	return true

static func verify(ticket: Variant, secret: Variant, room_id: Variant, now: int = -1, subject: Variant = null, challenge: Variant = null) -> Dictionary:
	if not secret is String or secret.to_utf8_buffer().size() < 32:
		return _failure("appearance_signing_unavailable")
	if now == -1: now = int(Time.get_unix_time_from_system())
	if not ticket is String or ticket.length() > 2048 or not _valid_identifier(room_id, 160) or now < 0 or float(now) > MAX_SAFE_INTEGER:
		return _failure()
	var parts: PackedStringArray = ticket.split(".")
	if parts.size() != 2 or parts[1].length() != 43: return _failure()
	var received := _decode(parts[1])
	if received.size() != 32 or _encode(received) != parts[1]: return _failure()
	# Validate alphabet before HMAC; only ASCII base64url is signed.
	for character in parts[0]:
		if not BASE64URL.contains(character): return _failure()
	var crypto := Crypto.new()
	var expected := crypto.hmac_digest(HashingContext.HASH_SHA256, secret.to_utf8_buffer(), parts[0].to_utf8_buffer())
	if expected.size() != 32 or not crypto.constant_time_compare(expected, received): return _failure()
	var bytes := _decode(parts[0])
	if bytes.is_empty() or _encode(bytes) != parts[0] or not _valid_utf8(bytes): return _failure()
	var text := bytes.get_string_from_utf8()
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary: return _failure()
	var claims: Dictionary = parser.data
	var version_two: bool = _safe_integer(claims.get("v")) and int(claims.v) == 2
	if claims.size() != CLAIM_KEYS.size() + (1 if version_two else 0): return _failure()
	for key in CLAIM_KEYS:
		if not claims.has(key): return _failure()
	if not _safe_integer(claims.v) or int(claims.v) not in [1, 2] or not _valid_identifier(claims.sub, 80) or not _valid_identifier(claims.room_id, 160) or claims.room_id != room_id:
		return _failure()
	if version_two and (subject == null or challenge == null or not valid_challenge(claims.get("challenge"))): return _failure()
	# Passing an expected connection challenge also forbids all legacy v1 grants.
	if challenge != null and (not valid_challenge(challenge) or not version_two or claims.challenge != challenge): return _failure()
	if subject != null and (not _valid_identifier(subject, 80) or claims.sub != subject): return _failure()
	if not _safe_integer(claims.iat) or not _safe_integer(claims.exp): return _failure()
	var issued := int(claims.iat)
	var expires := int(claims.exp)
	if issued < 0 or issued > now or expires <= now or expires <= issued or expires - issued > MAX_TTL: return _failure()
	if not claims.skin_id is String or claims.skin_id not in ["", REM_SKIN_ID]: return _failure()
	# Nonempty skin grants are authorized by the private authenticated issuer.
	# This verifier trusts only the signed subject/room/challenge and known skin ID.
	# Require the issuer's exact compact field order/number syntax. HMAC still
	# covers the received encoded segment, never a JSON re-serialization.
	var canonical := '{"v":%d,"sub":%s,"skin_id":%s,"room_id":%s,"iat":%d,"exp":%d' % [int(claims.v), JSON.stringify(claims.sub), JSON.stringify(claims.skin_id), JSON.stringify(claims.room_id), issued, expires]
	if version_two: canonical += ',"challenge":%s' % JSON.stringify(claims.challenge)
	canonical += '}'
	if text != canonical: return _failure()
	var verified := {"v": int(claims.v), "sub": str(claims.sub), "skin_id": str(claims.skin_id), "room_id": str(claims.room_id), "iat": issued, "exp": expires}
	if version_two: verified["challenge"] = str(claims.challenge)
	return {"ok": true, "claims": verified}
