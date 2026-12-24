@tool
extends RefCounted

## Checked RBXL chunk cursor. Wire integers in scalar fields are little endian;
## columns are byte-transposed and big endian. Never decode Godot objects or run
## code supplied by the file. The first fault invalidates the entire chunk.
var data: PackedByteArray
var pos := 0
var error := ""
var non_finite := 0
## Godot's JSON.stringify normally collapses both signs of zero to 0.0.
## No valid RBXL column or attribute can emit a one-element [null] sequence.
## The writer emits this internal placeholder as a JSON -0.0 numeric token.
const NEGATIVE_ZERO := {"__bobux_negative_zero": [null]}

func _init(bytes: PackedByteArray) -> void:
	data = bytes

func fail(reason: String) -> void:
	if error.is_empty():
		error = "%s at byte %d" % [reason, pos]

func take(n: int) -> int:
	if not error.is_empty():
		return -1
	if n < 0 or n > data.size() - pos:
		fail("truncated value (%d bytes needed)" % n)
		return -1
	pos += n
	return pos - n

func count(min_bytes: int, maximum: int = 100000) -> int:
	var n := u32()
	if n > maximum or n * min_bytes > data.size() - pos:
		fail("invalid item count %d" % n)
		return 0
	return n

func u8() -> int:
	var start := take(1)
	return data[start] if start >= 0 else 0

func u16() -> int:
	var start := take(2)
	return data.decode_u16(start) if start >= 0 else 0

func u32() -> int:
	var start := take(4)
	return data.decode_u32(start) if start >= 0 else 0

func s32() -> int:
	var start := take(4)
	return data.decode_s32(start) if start >= 0 else 0

func number(value: float) -> Variant:
	if is_finite(value):
		return value
	non_finite += 1
	return {"__roblox_non_finite_number": "nan" if is_nan(value) else ("+inf" if value > 0 else "-inf")}

func f32() -> Variant:
	var start := take(4)
	if start >= 0 and data.decode_u32(start) == 0x80000000:
		return NEGATIVE_ZERO
	return number(data.decode_float(start)) if start >= 0 else null

func f64() -> Variant:
	var start := take(8)
	if start >= 0 and data[start + 7] == 0x80 and data.decode_double(start) == 0.0:
		return NEGATIVE_ZERO
	return number(data.decode_double(start)) if start >= 0 else null

func vec3() -> Array:
	return [f32(), f32(), f32()]

func blob() -> PackedByteArray:
	var size := u32()
	var start := take(size)
	return data.slice(start, pos) if start >= 0 and size > 0 else PackedByteArray()

static func binary(raw: PackedByteArray) -> Dictionary:
	return {"__bobux_binary_base64": Marshalls.raw_to_base64(raw), "encoding": "base64", "byte_length": raw.size()}

## For a non-ASCII lead byte, return the sequence length or the negative
## length of the maximal invalid subpart. Do not consume the next valid byte.
static func _utf8_span(raw: PackedByteArray, pos_in_text: int) -> int:
	var lead := raw[pos_in_text]
	if lead < 0xc2 or lead > 0xf4:
		return -1
	var width := 2 if lead < 0xe0 else (3 if lead < 0xf0 else 4)
	for j in range(1, width):
		if pos_in_text + j >= raw.size():
			return -j
		var b := raw[pos_in_text + j]
		if (b & 0xc0) != 0x80:
			return -j
		if j == 1 and ((lead == 0xe0 and b < 0xa0) or (lead == 0xed and b >= 0xa0) \
				or (lead == 0xf0 and b < 0x90) or (lead == 0xf4 and b >= 0x90)):
			return -1
	return width

## Only for the human-readable Name companion of a raw NameSerialize.
## Match UTF-8 errors="replace" without feeding invalid bytes to Godot.
## A NUL is also displayed as U+FFFD so a suffix cannot be lost to a string
## terminator. The untouched bytes, including NULs, remain in NameSerialize.
static func display_name(raw: PackedByteArray) -> String:
	var replacement := PackedByteArray([0xef, 0xbf, 0xbd])
	var clean := PackedByteArray()
	var start := 0
	var i := 0
	while i < raw.size():
		var span := 1 if raw[i] < 0x80 else _utf8_span(raw, i)
		if span > 0 and raw[i] != 0:
			i += span
			continue
		if start < i:
			clean.append_array(raw.slice(start, i))
		clean.append_array(replacement)
		i += absi(span)
		start = i
	if start == 0:
		return _validated_text(raw)
	if start < raw.size():
		clean.append_array(raw.slice(start))
	return _validated_text(clean)

## Avoid lossy engine UTF-8 conversion of opaque data. Binary payloads are
## common even for wire type String (CSG, Terrain, SharedString, attributes).
static func string_value(raw: PackedByteArray) -> Variant:
	if raw.is_empty():
		return ""
	if raw.has(0):
		return binary(raw)
	# Validate UTF-8 before conversion, including overlong encodings and
	# surrogate codepoints. Otherwise Godot logs an error for every bad byte.
	var i := 0
	while i < raw.size():
		var b := raw[i]
		if b < 0x80:
			if b < 32 and b != 9 and b != 10 and b != 13:
				return binary(raw)
			i += 1
			continue
		var span := _utf8_span(raw, i)
		if span < 0:
			return binary(raw)
		i += span
	return _validated_text(raw)

static func _validated_text(raw: PackedByteArray) -> String:
	var value := raw.get_string_from_utf8()
	# Godot consumes the leading byte-order mark; it is part of this value.
	if raw.size() >= 3 and raw[0] == 0xef and raw[1] == 0xbb and raw[2] == 0xbf and value.to_utf8_buffer().size() < raw.size():
		return String.chr(0xfeff) + value
	return value

func text() -> String:
	var value: Variant = string_value(blob())
	if value is String:
		return value
	fail("expected UTF-8 text")
	return ""

func integers(n: int, signed_zigzag: bool = false, cumulative: bool = false) -> Array:
	var result := []
	var p := take(n * 4)
	if p < 0:
		return result
	result.resize(n)
	var acc := 0
	for i in n:
		var x := (data[p] << 24) | (data[p + n] << 16) | (data[p + 2 * n] << 8) | data[p + 3 * n]
		p += 1
		if signed_zigzag:
			x = (x >> 1) ^ -(x & 1)
		if cumulative:
			acc += x
			if acc < -2147483648 or acc > 2147483647:
				fail("referent overflows int32")
				return []
			x = acc
		result[i] = x
	return result

func floats(n: int) -> Array:
	var result := []
	var p := take(n * 4)
	if p < 0:
		return result
	result.resize(n)
	var word := PackedByteArray([0, 0, 0, 0])
	for i in n:
		var bits := (data[p] << 24) | (data[p + n] << 16) | (data[p + 2 * n] << 8) | data[p + 3 * n]
		p += 1
		if bits == 1:
			result[i] = NEGATIVE_ZERO
			continue
		word.encode_u32(0, (bits >> 1) | ((bits & 1) << 31))
		var value := word.decode_float(0)
		if is_finite(value):
			result[i] = value
		else:
			result[i] = number(value)
	return result

## Rotation ID encodes two perpendicular signed axes; their cross product
## gives the third. The serialized matrix, unlike Basis, is row-major.
func rotation() -> Array:
	var code := u8()
	if code == 0:
		return [vec3(), vec3(), vec3()]
	const AXES := [Vector3i.RIGHT, Vector3i.UP, Vector3i.BACK, Vector3i.LEFT, Vector3i.DOWN, Vector3i.FORWARD]
	@warning_ignore("integer_division")
	var axis0 := (code - 1) / 6
	var axis1 := (code - 1) % 6
	if axis0 >= 6 or axis0 % 3 == axis1 % 3:
		fail("unknown rotation 0x%02X" % code)
		return []
	var a: Vector3i = AXES[axis0]
	var b: Vector3i = AXES[axis1]
	var c := Vector3i(Vector3(a).cross(Vector3(b)))
	return [[a.x, b.x, c.x], [a.y, b.y, c.y], [a.z, b.z, c.z]]

## RBXL uses raw LZ4 blocks, not FastLZ or a framed LZ4 stream. Guard every
## expansion and copy repeating runs by doubling, including overlapping ones.
static func lz4(raw: PackedByteArray, size: int) -> PackedByteArray:
	var output := PackedByteArray()
	var p := 0
	while p < raw.size():
		var token := raw[p]
		p += 1
		var literals := token >> 4
		if literals == 15:
			while true:
				if p >= raw.size():
					return PackedByteArray()
				var ext := raw[p]
				p += 1
				literals += ext
				if ext != 255:
					break
		if literals > size - output.size() or literals > raw.size() - p:
			return PackedByteArray()
		if literals > 0:
			output.append_array(raw.slice(p, p + literals))
			p += literals
		if p == raw.size():
			break
		if p + 2 > raw.size():
			return PackedByteArray()
		var offset := raw.decode_u16(p)
		p += 2
		if offset == 0 or offset > output.size():
			return PackedByteArray()
		var run := (token & 15) + 4
		if run == 19:
			while true:
				if p >= raw.size():
					return PackedByteArray()
				var ext := raw[p]
				p += 1
				run += ext
				if ext != 255:
					break
		if run > size - output.size():
			return PackedByteArray()
		var start := output.size() - offset
		while run > 0:
			var amount := mini(run, output.size() - start)
			output.append_array(output.slice(start, start + amount))
			run -= amount
	return output if output.size() == size else PackedByteArray()
