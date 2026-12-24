extends RefCounted
## Public data-only local file format. Validation here is mandatory even when
## the writer is the trusted Scene Kit adapter: the chosen folder is untrusted.
const SNAPSHOT_FORMAT := "bobux.studio-snapshot"
const OVERLAY_FORMAT := "bobux.studio-overlay"
const VERSION := 1
const MAX_BYTES := 131072
const MAX_EXPORT := 128
const MAX_ADDED := 64
const MAX_SCENE_PARTS := 512
const SHAPES := ["Box", "Cylinder", "Sphere", "Wedge"]
const MATERIALS := ["SmoothPlastic", "Neon", "Metal", "Concrete", "Basalt", "CrackedLava", "DiamondPlate"]
const BASE_KEYS := ["format", "version", "session", "base_sha256", "parts"]
const PART_KEYS := ["id", "name", "role", "position", "size", "color", "material"]

## Godot's generic JSON decoder accepts some nonstandard inputs and collapses
## duplicate keys. This bounded reader validates grammar and key uniqueness
## before any part records are accepted. No input is evaluated as code.
class StrictJSON:
	var source := ""
	var pos := 0
	var failed := false
	var atoms := 0

	func read(text: String) -> Dictionary:
		source = text
		var item: Variant = _value(0)
		_skip()
		return item if not failed and pos == source.length() and item is Dictionary else {}

	func _skip() -> void:
		while pos < source.length() and " \r\n\t".contains(source[pos]):
			pos += 1

	func _consume(character: String) -> bool:
		_skip()
		if pos >= source.length() or source[pos] != character:
			return false
		pos += 1
		return true

	func _value(depth: int) -> Variant:
		_skip()
		atoms += 1
		if failed or depth > 5 or atoms > 3200 or pos >= source.length():
			failed = true
			return null
		var head := source[pos]
		match head:
			"{":
				pos += 1
				var output := {}
				if _consume("}"): return output
				while not failed:
					var key := _string()
					if failed or output.has(key) or not _consume(":"):
						failed = true
						return null
					output[key] = _value(depth + 1)
					if failed: return null
					if _consume("}"): return output
					if not _consume(","): break
			"[":
				pos += 1
				var output: Array = []
				if _consume("]"): return output
				while not failed and output.size() < 128:
					output.append(_value(depth + 1))
					if failed: return null
					if _consume("]"): return output
					if not _consume(","): break
			'"': return _string()
			"t":
				if _literal("true"): return true
			"f":
				if _literal("false"): return false
			"n":
				if _literal("null"): return null
			_:
				if head == "-" or _digit(): return _number()
		failed = true
		return null

	func _literal(text: String) -> bool:
		if source.substr(pos, text.length()) != text:
			return false
		pos += text.length()
		return true

	func _string() -> String:
		_skip()
		if pos >= source.length() or source[pos] != '"':
			failed = true
			return ""
		var start := pos
		pos += 1
		while pos < source.length() and pos - start <= 512:
			var c := source[pos]
			pos += 1
			if c == '"':
				var parser := JSON.new()
				if parser.parse(source.substr(start, pos - start)) == OK and parser.data is String:
					return parser.data
				break
			if c == "\\":
				if pos >= source.length(): break
				var escape := source[pos]
				pos += 1
				if escape == "u":
					if pos + 4 > source.length(): break
					var raw_hex := source.substr(pos, 4)
					var valid := true
					for digit in raw_hex:
						if not "0123456789abcdefABCDEF".contains(digit): valid = false
					if not valid: break
					pos += 4
				elif not '"\\/bfnrt'.contains(escape):
					break
			elif c.unicode_at(0) < 32:
				break
		failed = true
		return ""

	func _digit() -> bool:
		return pos < source.length() and "0123456789".contains(source[pos])

	func _many_digits() -> void:
		while _digit(): pos += 1

	func _number() -> Variant:
		var start := pos
		if source[pos] == "-": pos += 1
		if not _digit():
			failed = true
			return null
		if source[pos] == "0":
			pos += 1
		else:
			_many_digits()
		if pos < source.length() and source[pos] == ".":
			pos += 1
			if not _digit():
				failed = true
				return null
			_many_digits()
		if pos < source.length() and source[pos] in ["e", "E"]:
			pos += 1
			if pos < source.length() and source[pos] in ["+", "-"]: pos += 1
			if not _digit():
				failed = true
				return null
			_many_digits()
		if pos - start <= 40:
			var value := source.substr(start, pos - start).to_float()
			if is_finite(value): return value
		failed = true
		return null

static func hexadecimal(s: Variant, count: int, uppercase := false) -> bool:
	if not s is String or s.length() != count: return false
	var digits := "0123456789abcdefABCDEF" if uppercase else "0123456789abcdef"
	for c in s:
		if not digits.contains(c): return false
	return true

static func content_sha(data: PackedByteArray) -> String:
	var h := HashingContext.new()
	if h.start(HashingContext.HASH_SHA256) != OK or h.update(data) != OK: return ""
	return h.finish().hex_encode()

static func identifier(s: Variant) -> bool:
	if not s is String or s.is_empty() or s.length() > 48: return false
	var lower := "abcdefghijklmnopqrstuvwxyz"
	if s in ["con", "prn", "aux", "nul"] or (s.length() == 4 and s.left(3) in ["com", "lpt"] and "123456789".contains(s[3])): return false
	if not lower.contains(s[0]) or s.ends_with("-") or s.contains("--"): return false
	for c in s:
		if not (lower + "0123456789-").contains(c): return false
	return true

static func label(s: Variant) -> bool:
	if not s is String or s.is_empty() or s.length() > 64 or s.strip_edges() != s: return false
	# Plain names only: reject path punctuation, formatting, URLs and the
	# controls/bidi marks that could reorder or hide what the owner reviews.
	var excluded := "/\\:<>\"|'?*[ ]@"
	for c in s:
		var n: int = c.unicode_at(0)
		if c == " ": continue
		if excluded.contains(c) or n < 32 or (n >= 127 and n <= 159) or (n >= 0x2000 and n <= 0x206f) \
				or n in [0x00ad, 0x061c, 0xfeff, 0xfffd]:
			return false
	return true

static func _number(v: Variant, lower: float, upper: float) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and v >= lower and v <= upper

static func _vector(v: Variant, lower: float, upper: float) -> bool:
	if not v is Array or v.size() != 3: return false
	return _number(v[0], lower, upper) and _number(v[1], lower, upper) and _number(v[2], lower, upper)

static func vector(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))

static func _keys(v: Variant, required: Array, optional: Array = []) -> bool:
	if not v is Dictionary or v.size() < required.size() or v.size() > required.size() + optional.size():
		return false
	for name in required:
		if not v.has(name): return false
	for name in v:
		if name not in required and name not in optional: return false
	return true

static func _within_world(position: Array, size: Array, yaw: float) -> bool:
	var p := vector(position).abs()
	var axis := vector(size) * 0.5
	var c := absf(cos(deg_to_rad(yaw)))
	var s := absf(sin(deg_to_rad(yaw)))
	return p.x + c*axis.x + s*axis.z <= 512.00001 and p.y + axis.y <= 512.00001 \
		and p.z + s*axis.x + c*axis.z <= 512.00001

static func _invalid(why: String) -> Dictionary:
	return {"ok": false, "why": why}

static func decode_proposal(blob: PackedByteArray, session: String, base_sha: String) -> Dictionary:
	if blob.is_empty() or blob.size() > MAX_BYTES or not hexadecimal(session, 32) or not hexadecimal(base_sha, 64):
		return _invalid("Invalid or oversized proposal.")
	var utf8 := blob.get_string_from_utf8()
	if utf8.to_utf8_buffer() != blob: return _invalid("Proposal must be UTF-8.")
	var parsed := StrictJSON.new().read(utf8)
	if not _keys(parsed, BASE_KEYS) or parsed.format != OVERLAY_FORMAT or not _number(parsed.version, VERSION, VERSION):
		return _invalid("Expected the local geometry-only overlay format v1.")
	if parsed.session != session or parsed.base_sha256 != base_sha:
		return _invalid("This proposal belongs to another snapshot. Export a fresh snapshot first.")
	if not parsed.parts is Array or parsed.parts.is_empty() or parsed.parts.size() > MAX_ADDED:
		return _invalid("Use 1 to 64 geometry records.")
	var accepted: Array[Dictionary] = []
	var identifiers := {}
	var geometry := {}
	for row in parsed.parts:
		var number := accepted.size() + 1
		if not _keys(row, PART_KEYS, ["shape", "yaw"]):
			return _invalid("Record %d contains an unsupported field or invalid structure." % number)
		if not identifier(row.id) or identifiers.has(row.id) or not label(row.name) or row.role not in ["platform", "decor"]:
			return _invalid("Record %d needs a unique safe ID, plain name and an allowed role." % number)
		if (not _vector(row.position, -512.0, 512.0) or not _vector(row.size, 0.25, 192.0)
				or not row.color is String or not row.color.begins_with("#") or not hexadecimal(row.color.substr(1), 6, true)
				or row.material not in MATERIALS):
			return _invalid("Record %d has invalid position, size, color or material." % number)
		if row.role == "platform" and (row.has("shape") or row.has("yaw")):
			return _invalid("Platforms are axis-aligned blocks, without shape or yaw fields.")
		var shape: Variant = row.get("shape", "Box")
		var angle: Variant = row.get("yaw", 0.0)
		if shape not in SHAPES or not _number(angle, -180.0, 180.0) or not _within_world(row.position, row.size, float(angle)):
			return _invalid("Record %d uses an unsupported primitive, rotation or out-of-bounds extent." % number)
		var normalized_angle := 180.0 if float(angle) == -180.0 else (0.0 if float(angle) == 0.0 else float(angle))
		var p_key: Array = row.position.map(func(n: float) -> float: return 0.0 if n == 0.0 else n)
		var geometry_key := JSON.stringify([shape, normalized_angle, p_key, row.size], "", true, true)
		if geometry.has(geometry_key): return _invalid("Two proposed parts have exactly the same geometry.")
		identifiers[row.id] = true
		geometry[geometry_key] = true
		accepted.append({
			"id": row.id, "name": row.name, "role": row.role, "shape": shape, "yaw": normalized_angle,
			"position": row.position.duplicate(), "size": row.size.duplicate(),
			"color": row.color.to_upper(), "material": row.material,
		})
	return {"ok": true, "parts": accepted, "sha256": content_sha(blob)}

static func native_draft(parts: Array[Dictionary]) -> Dictionary:
	var blocks := []
	for row in parts:
		var p := vector(row.position)
		var s := vector(row.size)
		var c := Color.from_string(row.color, Color.WHITE)
		blocks.append({
			"name": row.name, "px": p.x, "py": p.y, "pz": p.z, "sx": s.x, "sy": s.y, "sz": s.z,
			"rx": 0.0, "ry": row.yaw, "rz": 0.0, "cr": c.r, "cg": c.g, "cb": c.b, "ca": 1.0,
			"color": [c.r, c.g, c.b, 1.0], "shape": row.shape, "material": row.material,
			"anchored": true, "can_collide": row.role == "platform", "deals_damage": false,
			"damage_amount": 0, "transparency": 0.0, "is_spawn": false,
		})
	return {"blocks": blocks, "time_of_day": 12.0}
