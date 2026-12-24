@tool
extends RefCounted

## Read-only SmoothGrid v1, fully occupied dry solids. Work scales with RLE
## records, not cell count. Never return partial geometry on malformed or
## unsupported data. The manifest owns the original byte streams.
## Wire reference and live Studio samples: docs/BOBUX_RBXL_V2_ORACLE_RU.md.

const MAX_BYTES := 1024 * 1024
const MAX_BASE64 := 1398104 # ceil(MAX_BYTES / 3) * 4
const MAX_CHUNKS := 4096
const MAX_CELLS := 64 * 1024 * 1024
const MAX_RUNS := 262144
const MAX_SPANS := 8192
const MAX_BOXES := 512
const MAX_COORD_CELLS := 250000
const MATERIALS := [
	"Air", "Water", "Grass", "Slate", "Concrete", "Brick", "Sand", "WoodPlanks",
	"Rock", "Glacier", "Snow", "Sandstone", "Mud", "Basalt", "Ground", "CrackedLava",
	"Asphalt", "Cobblestone", "Ice", "LeafyGrass", "Salt", "Limestone", "Pavement"
]


static func _raw(value: Variant) -> PackedByteArray:
	if value is PackedByteArray:
		return value if value.size() <= MAX_BYTES else PackedByteArray()
	if value is Dictionary:
		var encoded: Variant = value.get("__bobux_binary_base64")
		if not encoded is String or encoded.length() < 4 or encoded.length() > MAX_BASE64 or encoded.length() % 4:
			return PackedByteArray()
		var byte_length: Variant = value.get("byte_length")
		if value.has("byte_length") and not (byte_length is int or byte_length is float):
			return PackedByteArray()
		var result := Marshalls.base64_to_raw(encoded)
		if result.size() > MAX_BYTES or (byte_length != null and byte_length != result.size()):
			return PackedByteArray()
		return result if Marshalls.raw_to_base64(result) == encoded else PackedByteArray()
	if value is Array and value.size() <= MAX_BYTES:
		for b in value:
			if not (b is int or b is float) or not (b >= 0 and b <= 255) or int(b) != b:
				return PackedByteArray()
		return PackedByteArray(value)
	# Older converters sometimes returned the exact 2-byte empty header as text.
	if value is String and value.length() == 2 and value.unicode_at(0) == 1 and value.unicode_at(1) <= 8:
		return value.to_ascii_buffer()
	return PackedByteArray()


static func _fail(reason: String) -> Dictionary:
	return {"status": "unparsed_smooth_grid", "reason": reason, "boxes": []}


static func decode(value: Variant) -> Dictionary:
	if value == null:
		return {"status": "missing_smooth_grid", "boxes": []}
	var raw := _raw(value)
	var end := raw.size()
	if end < 2:
		return _fail("invalid or oversized binary payload")
	if raw[0] != 1 or raw[1] > 8:
		return _fail("unsupported version or chunk size")
	var exponent := int(raw[1])
	var edge := 1 << exponent
	var count := edge * edge * edge
	var position := Vector3i.ZERO
	var chunks := {}
	var boxes: Array = []
	var runs := 0
	var occupied := 0
	var offset := 2
	while offset < end:
		if chunks.size() >= MAX_CHUNKS or (chunks.size() + 1) * count > MAX_CELLS:
			return _fail("chunk or cell budget exceeded")
		if offset + 12 > end:
			return _fail("truncated coordinates")
		# Interleaved XYZ octets, most significant first. Validate in 64 bits
		# before assigning the bounded value to a 32-bit Vector3i component.
		for axis in 3:
			var i := offset + axis
			var delta := (raw[i] << 24) | (raw[i + 3] << 16) | (raw[i + 6] << 8) | raw[i + 9]
			if delta >= 0x80000000:
				delta -= 0x100000000
			var next := position[axis] + delta
			if next * edge < -MAX_COORD_CELLS or (next + 1) * edge > MAX_COORD_CELLS:
				return _fail("coordinate out of range")
			position[axis] = next
		offset += 12
		if chunks.has(position):
			return _fail("duplicate chunk")
		chunks[position] = true
		var origin := position * edge
		var cursor := 0
		var begin := 0
		var active := 0
		while cursor < count:
			runs += 1
			if runs > MAX_RUNS:
				return _fail("run budget exceeded")
			if offset >= end:
				return _fail("truncated chunk")
			var code := int(raw[offset])
			offset += 1
			var slot := code & 63
			if slot == 1 or slot >= MATERIALS.size():
				return _fail("water or unknown material")
			if code & 64:
				if offset >= end:
					return _fail("truncated occupancy")
				if slot != 0 and raw[offset] != 255:
					return _fail("partial occupancy")
				offset += 1
			var length := 1
			if code & 128:
				if offset >= end:
					return _fail("truncated count")
				length += raw[offset]
				offset += 1
				# Count byte 0 adds an auxiliary channel to this one cell.
				if length == 1:
					return _fail("auxiliary channel")
			if cursor + length > count:
				return _fail("run past chunk boundary")
			if active != slot:
				if active != 0 and not _split(boxes, origin, exponent, begin, cursor, active):
					return _fail("span budget exceeded")
				active = slot
				begin = cursor
			cursor += length
			if slot != 0:
				occupied += length
		if active != 0 and not _split(boxes, origin, exponent, begin, cursor, active):
			return _fail("span budget exceeded")
	for axis in [0, 2, 1]:
		boxes = _merge(boxes, axis)
	if boxes.size() > MAX_BOXES:
		return _fail("preview box budget exceeded")
	return {"status": "empty_smooth_grid" if boxes.is_empty() else "solid_cells_preview",
		"boxes": boxes, "chunks": chunks.size(), "runs": runs, "cells": chunks.size() * count,
		"occupied": occupied}


# Convert a linear X-fastest, Z-next, Y-last range to exact half-open cuboids.
# Full planes and rows are consumed in one step even for very large volumes.
static func _split(boxes: Array, origin: Vector3i, exponent: int, begin: int, end: int, slot: int) -> bool:
	var edge := 1 << exponent
	var mask := edge - 1
	var plane := edge * edge
	while begin < end:
		if boxes.size() >= MAX_SPANS:
			return false
		var pos := Vector3i(begin & mask, begin >> (2 * exponent), (begin >> exponent) & mask)
		var left := end - begin
		var size := Vector3i.ONE
		if pos.x == 0 and pos.z == 0 and left >= plane:
			size = Vector3i(edge, left >> (2 * exponent), edge)
		elif pos.x == 0 and left >= edge:
			size = Vector3i(edge, 1, mini(edge - pos.z, left >> exponent))
		else:
			size.x = mini(edge - pos.x, left)
		boxes.append([origin + pos, origin + pos + size, slot])
		begin += size.x * size.y * size.z
	return true


static func _merge(boxes: Array, axis: int) -> Array:
	if boxes.size() <= 1:
		return boxes
	boxes.sort_custom(func(a: Array, b: Array) -> bool: return a[0][axis] < b[0][axis])
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	var previous := {}
	var result := []
	for box in boxes:
		var lo: Vector3i = box[0]
		var hi: Vector3i = box[1]
		var key := [box[2], lo[u], lo[v], hi[u], hi[v]]
		var last: Array = previous.get(key, [])
		if not last.is_empty() and last[1][axis] == lo[axis]:
			last[1] = hi
		else:
			result.append(box)
			previous[key] = box
	return result


static func sample(decoded: Dictionary, cell: Vector3i) -> Array:
	if decoded.get("status", "") not in ["empty_smooth_grid", "solid_cells_preview"]:
		return []
	for box in decoded.boxes:
		var lo: Vector3i = box[0]
		var hi: Vector3i = box[1]
		if cell.x >= lo.x and cell.x < hi.x and cell.y >= lo.y and cell.y < hi.y and cell.z >= lo.z and cell.z < hi.z:
			return [MATERIALS[box[2]], 1.0]
	return ["Air", 0.0]
