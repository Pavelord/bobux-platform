extends RefCounted
## Opt-in bobux.rbxl_rows.v2 extension. No external resources, object decoding
## or deserialization: each entry is strictly one canonical base64 byte string.

const SCHEMA := "bobux.rbxl_rows.v2"
const CODEC := "base64-pool-v1"
const MAX_LINE_BYTES := 32 * 1024 * 1024
const MAX_BLOB_BYTES := 8 * 1024 * 1024
const MAX_POOL_BYTES := 64 * 1024 * 1024
const MAX_ENTRIES := 65536
const MAX_BINDINGS := 500000
const MAX_REFERENCED_BYTES := 2 * 1024 * 1024 * 1024

var _entries: Array[Dictionary] = []
var _pool_bytes := 0
var _bindings := 0
var _referenced_bytes := 0


## Check byte lengths before FileAccess.get_line can allocate a huge string.
## Every line wholly inside a block is bounded by the block itself; check
## only the first line and trailing fragment crossing block boundaries.
static func valid_lines(file: FileAccess, max_bytes: int = MAX_LINE_BYTES) -> bool:
	var length := file.get_length()
	if length <= max_bytes:
		return true
	var trailing := 0
	while file.get_position() < length:
		var chunk := file.get_buffer(mini(mini(1024 * 1024, max_bytes), length - file.get_position()))
		if chunk.is_empty():
			return false
		var first := chunk.find(10)
		if first < 0:
			trailing += chunk.size()
			if trailing > max_bytes:
				return false
		else:
			if trailing + first + 1 > max_bytes:
				return false
			trailing = chunk.size() - chunk.rfind(10) - 1
	file.seek(0)
	return true


static func _integer_between(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and int(value) == value


func append(row: Array) -> bool:
	if row.size() != 3 or _entries.size() >= MAX_ENTRIES or not row[2] is Dictionary:
		return false
	if not _integer_between(row[1], _entries.size(), _entries.size()):
		return false # sequential, no invalidation of already validated offsets
	var marker: Dictionary = row[2]
	var encoded: Variant = marker.get("__bobux_binary_base64")
	if marker.size() != 3 or not encoded is String or marker.get("encoding") != "base64":
		return false
	if not _integer_between(marker.get("byte_length"), 1, MAX_BLOB_BYTES):
		return false
	var size := int(marker.byte_length)
	@warning_ignore("integer_division")
	var encoded_size := 4 * ((size + 2) / 3)
	if size > MAX_POOL_BYTES - _pool_bytes or encoded.length() != encoded_size:
		return false
	var raw := Marshalls.base64_to_raw(encoded)
	if raw.size() != size or Marshalls.raw_to_base64(raw) != encoded:
		return false
	marker.make_read_only()
	_entries.append(marker)
	_pool_bytes += size
	return true


## Normalize only explicit blob rows. Bare property dictionaries never carry
## pointers, so user-authored values cannot collide with special map keys.
## Archive replays use the same validated table but do not consume the budget
## again. Each result owns its wrapper; the immutable base64 String is shared.
func expand(row: Array, preflight: bool) -> bool:
	if row.size() != 5 or not row[3] is Dictionary or not row[4] is Dictionary:
		return false
	var props: Dictionary = row[3]
	var refs: Dictionary = row[4]
	var count := _bindings if preflight else 0
	var total := _referenced_bytes if preflight else 0
	if refs.is_empty() or refs.size() > MAX_BINDINGS - count:
		return false
	for key in refs:
		if not key is String or not props.has(key) or props[key] != null:
			return false
		var index: Variant = refs[key]
		if not _integer_between(index, 0, _entries.size() - 1):
			return false
		var marker := _entries[int(index)]
		total += int(marker.byte_length)
		if total > MAX_REFERENCED_BYTES:
			return false
		props[key] = marker.duplicate(false)
	if preflight:
		_bindings = count + refs.size()
		_referenced_bytes = total
	row[0] = "instance" if row[0] == "instance_blobs" else "instance_full"
	row.pop_back()
	return true
