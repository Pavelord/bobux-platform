extends RefCounted
## Offline canonical RFC 4648 standard Base64. A per-call cap bounds copies
## through the Lua/Godot boundary and transient ASCII allocation.
const MAX_BYTES := 16 * 1024 * 1024
const MAX_ENCODE_INPUT := (MAX_BYTES >> 2) * 3
const LIMIT_ERROR := "EncodingService Base64 exceeds Bobux 16 MiB input/output limit"
const FORMAT_ERROR := "EncodingService:Base64Decode expects canonical padded standard Base64"
static var _alphabet := RegEx.create_from_string("\\A[A-Za-z0-9+/]*+={0,2}\\z")

static func accepts_size(length: int, encoding: bool) -> bool:
	return length >= 0 and length <= (MAX_ENCODE_INPUT if encoding else MAX_BYTES)

static func encode(input: PackedByteArray) -> Dictionary:
	if not accepts_size(input.size(), true):
		return {"error": LIMIT_ERROR}
	if input.is_empty():
		return {"bytes": PackedByteArray()}
	return {"bytes": Marshalls.raw_to_base64(input).to_ascii_buffer()}

static func decode(input: PackedByteArray) -> Dictionary:
	var length := input.size()
	if not accepts_size(length, false):
		return {"error": LIMIT_ERROR}
	if length == 0:
		return {"bytes": PackedByteArray()}
	if (length & 3) != 0:
		return {"error": FORMAT_ERROR}
	var text := input.get_string_from_ascii()
	# Check the conversion did not discard a NUL before lexical validation.
	if text.length() != length or _alphabet.search(text) == null:
		return {"error": FORMAT_ERROR}
	var padding := int(input[length - 1] == 61) + int(input[length - 2] == 61)
	if padding > 0:
		var bits := _sextet(input[length - 1 - padding])
		if (bits & (15 if padding == 2 else 3)) != 0:
			return {"error": FORMAT_ERROR}
	return {"bytes": Marshalls.base64_to_raw(text)}

static func _sextet(byte: int) -> int:
	if byte >= 65 and byte <= 90: return byte - 65
	if byte >= 97 and byte <= 122: return byte - 71
	if byte >= 48 and byte <= 57: return byte + 4
	return 62 if byte == 43 else 63
