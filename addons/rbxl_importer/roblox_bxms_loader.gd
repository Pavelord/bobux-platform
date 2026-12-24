extends RefCounted
## Inert BXMS v1. No Variant decoding, ResourceLoader, scripts, paths or wire
## material objects. All packed streams are checked before an ArrayMesh exists.
## Godot's documented ArrayMesh _surfaces representation preserves the exact
## packed normal/tangent streams (including handedness) without re-quantization.
const MAX_FILE := 24 * 1024 * 1024
const MAX_SURFACES := 64
const MAX_VERTICES := 250000
const MAX_INDICES := 1500000
const BASE := 0x800000000
const MASK := 0x103f
const LIMIT := 10000000.0
const ZERO_ID := "0000000000000000000000000000000000000000000000000000000000000000"

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

static func valid_name(name: String) -> bool:
	if name.length() != 79 or not name.begins_with("bxms_") or not name.ends_with(".mesh.bxms"):
		return false
	var hash := name.substr(5, 64)
	for c in hash:
		if not "0123456789abcdef".contains(c): return false
	return true

static func resolve_path(folder: String, name: String) -> String:
	if folder.is_empty() or not valid_name(name): return ""
	return folder.path_join(name)

static func read_file(path: String) -> Dictionary:
	if not valid_name(path.get_file()): return _fail("BXMS_NAME")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _fail("BXMS_MISSING")
	var size := file.get_length()
	if size < 132 or size > MAX_FILE: return _fail("BXMS_SIZE")
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size: return _fail("BXMS_TRUNCATED")
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK or hashing.update(bytes) != OK:
		return _fail("BXMS_HASH_UNAVAILABLE")
	if hashing.finish().hex_encode() != path.get_file().substr(5, 64):
		return _fail("BXMS_HASH_MISMATCH")
	return parse_bytes(bytes)

static func _bounded_float(value: float) -> bool:
	return is_finite(value) and absf(value) <= LIMIT

## Pure bounded decoding; safe on a worker; no native rendering objects.
static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 132 or bytes.size() > MAX_FILE: return _fail("BXMS_SIZE")
	if bytes[0] != 66 or bytes[1] != 88 or bytes[2] != 77 or bytes[3] != 83:
		return _fail("BXMS_VERSION")
	if bytes.decode_u32(4) == 3:
		return _parse_mixed(bytes)
	if bytes.decode_u32(4) == 2:
		return preload("res://addons/rbxl_importer/roblox_bxms_v2_loader.gd").parse_bytes(bytes)
	if bytes.decode_u32(4) != 1:
		return _fail("BXMS_VERSION")
	var count := bytes.decode_u32(8)
	if count < 1 or count > MAX_SURFACES: return _fail("BXMS_SURFACE_COUNT")
	var offset := 12
	var total_vertices := 0
	var total_indices := 0
	var surfaces: Array[Dictionary] = []
	var materials: PackedStringArray = []
	for _surface in count:
		if bytes.size() - offset < 84: return _fail("BXMS_HEADER_TRUNCATED")
		var fmt := bytes.decode_u64(offset)
		var n := bytes.decode_u32(offset + 8)
		var ni := bytes.decode_u32(offset + 12)
		if (fmt & ~MASK) != BASE or not (fmt & 1) or ((fmt & 4) and not (fmt & 2)):
			return _fail("BXMS_FORMAT")
		if n < 3 or n > MAX_VERTICES or ni > MAX_INDICES: return _fail("BXMS_COUNTS")
		total_vertices += n
		total_indices += ni
		if total_vertices > MAX_VERTICES or total_indices > MAX_INDICES: return _fail("BXMS_TOTAL_COUNTS")
		var pos := Vector3(bytes.decode_float(offset + 16), bytes.decode_float(offset + 20), bytes.decode_float(offset + 24))
		var size := Vector3(bytes.decode_float(offset + 28), bytes.decode_float(offset + 32), bytes.decode_float(offset + 36))
		for value in [pos.x, pos.y, pos.z, size.x, size.y, size.z]:
			if not _bounded_float(value): return _fail("BXMS_BOUNDS")
		if size.x < 0 or size.y < 0 or size.z < 0: return _fail("BXMS_BOUNDS")
		var end := pos + size
		var low := pos - Vector3(maxf(0.001, absf(pos.x) * 0.000001), maxf(0.001, absf(pos.y) * 0.000001), maxf(0.001, absf(pos.z) * 0.000001))
		var high := end + Vector3(maxf(0.001, absf(end.x) * 0.000001), maxf(0.001, absf(end.y) * 0.000001), maxf(0.001, absf(end.z) * 0.000001))
		var vlen := bytes.decode_u32(offset + 40)
		var alen := bytes.decode_u32(offset + 44)
		var ilen := bytes.decode_u32(offset + 48)
		var material_id := bytes.slice(offset + 52, offset + 84).hex_encode()
		var vstride := 12 + (4 if fmt & 2 else 0) + (4 if fmt & 4 else 0)
		var astride := (4 if fmt & 8 else 0) + (8 if fmt & 16 else 0) + (8 if fmt & 32 else 0)
		var istride := 2 if n <= 65536 else 4
		if vlen != n * vstride or alen != n * astride: return _fail("BXMS_STRIDE")
		if fmt & 4096:
			if ni < 3 or ni % 3 != 0 or ilen != ni * istride: return _fail("BXMS_INDEX_STRIDE")
		elif ni != 0 or ilen != 0 or n % 3 != 0:
			return _fail("BXMS_NONINDEXED")
		offset += 84
		if vlen + alen + ilen > bytes.size() - offset: return _fail("BXMS_STREAM_RANGE")
		var vo := offset
		var ao := vo + vlen
		var io := ao + alen
		# This version's positions are contiguous, packed oct normal/tangent
		# components follow; every u16 oct code encodes a finite direction.
		for index in n:
			var vertex := vo + index * 12
			var x := bytes.decode_float(vertex)
			var y := bytes.decode_float(vertex + 4)
			var z := bytes.decode_float(vertex + 8)
			if not _bounded_float(x) or not _bounded_float(y) or not _bounded_float(z):
				return _fail("BXMS_NONFINITE_VERTEX")
			if x < low.x or x > high.x or y < low.y or y > high.y or z < low.z or z > high.z:
				return _fail("BXMS_VERTEX_OUTSIDE_BOUNDS")
		var uv_offset := 4 if fmt & 8 else 0
		var uv_count := (2 if fmt & 16 else 0) + (2 if fmt & 32 else 0)
		if uv_count:
			for index in n:
				var at := ao + index * astride + uv_offset
				for axis in uv_count:
					if not _bounded_float(bytes.decode_float(at + axis * 4)): return _fail("BXMS_UV")
		for index in ni:
			var off := io + index * istride
			var value := bytes.decode_u16(off) if istride == 2 else bytes.decode_u32(off)
			if value >= n: return _fail("BXMS_INDEX_RANGE")
		offset = io + ilen
		surfaces.append({
			"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": fmt,
			"vertex_count": n, "vertex_data": bytes.slice(vo, ao),
			"attribute_data": bytes.slice(ao, io), "skin_data": PackedByteArray(),
			"index_count": ni, "index_data": bytes.slice(io, offset),
			"aabb": AABB(pos, size)
		})
		materials.append(material_id)
	if offset != bytes.size(): return _fail("BXMS_TRAILING_BYTES")
	return {"ok": true, "surfaces": surfaces, "material_ids": materials}

## BXMS v3 is a narrow mixed static container; each member MUST be one complete
## v1/v2 document. The original validators remain the sole owners of format,
## stream, finite-coordinate, bounds, stride, material-ID and index validation.
## No nesting/unknown versions and no arbitrary serialized Godot objects.
static func _parse_mixed(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 300 or bytes.size() > MAX_FILE: return _fail("BXMS_V3_SIZE")
	var count := bytes.decode_u32(8)
	if count < 2 or count > MAX_SURFACES: return _fail("BXMS_V3_SURFACE_COUNT")
	var offset := 12
	var total_vertices := 0
	var total_indices := 0
	var saw_v1 := false
	var saw_v2 := false
	var surfaces: Array[Dictionary] = []
	var materials: PackedStringArray = []
	for _i in count:
		if bytes.size() - offset < 4: return _fail("BXMS_V3_LENGTH_TRUNCATED")
		var length := bytes.decode_u32(offset)
		offset += 4
		if length < 132 or length > bytes.size() - offset: return _fail("BXMS_V3_MEMBER_RANGE")
		if bytes.decode_u32(offset) != 0x534d5842: return _fail("BXMS_V3_MEMBER_MAGIC")
		var version := bytes.decode_u32(offset + 4)
		if version != 1 and version != 2: return _fail("BXMS_V3_MEMBER_VERSION")
		if (version == 2 and length < 148) or bytes.decode_u32(offset + 8) != 1:
			return _fail("BXMS_V3_MEMBER_HEADER")
		# Bounds on aggregate work are checked before a member is sliced or
		# decoded. The exact per-member header offsets are common to v1/v2.
		var n := bytes.decode_u32(offset + 20)
		var ni := bytes.decode_u32(offset + 24)
		total_vertices += n
		total_indices += ni
		if total_vertices > MAX_VERTICES or total_indices > MAX_INDICES:
			return _fail("BXMS_V3_TOTAL_COUNTS")
		var member := parse_bytes(bytes.slice(offset, offset + length))
		if not member.get("ok", false): return _fail("BXMS_V3_MEMBER:" + str(member.get("error", "UNKNOWN")))
		var parsed_surfaces: Array = member["surfaces"]
		var parsed_materials: PackedStringArray = member["material_ids"]
		if parsed_surfaces.size() != 1 or parsed_materials.size() != 1:
			return _fail("BXMS_V3_MEMBER_INTERNAL")
		if parsed_surfaces[0]["vertex_count"] != n or parsed_surfaces[0]["index_count"] != ni:
			return _fail("BXMS_V3_MEMBER_COUNTS")
		surfaces.append(parsed_surfaces[0])
		materials.append(parsed_materials[0])
		saw_v1 = saw_v1 or version == 1
		saw_v2 = saw_v2 or version == 2
		offset += length
	if offset != bytes.size(): return _fail("BXMS_V3_TRAILING_BYTES")
	if not saw_v1 or not saw_v2: return _fail("BXMS_V3_EXPECTED_MIXED")
	return {"ok": true, "surfaces": surfaces, "material_ids": materials}

## Only construct using a successfully parsed record and a trusted, private
## material resolver. A nonzero unresolved identity is an error, not fallback.
static func build_mesh(record: Dictionary, resolver: Callable) -> Dictionary:
	if not bool(record.get("ok", false)): return record
	var surfaces: Array = record["surfaces"]
	var ids: PackedStringArray = record["material_ids"]
	if surfaces.is_empty() or surfaces.size() != ids.size(): return _fail("BXMS_INTERNAL")
	for i in surfaces.size():
		if ids[i] == ZERO_ID: continue
		var material: Variant = resolver.call(ids[i]) if resolver.is_valid() else null
		if not material is Material: return _fail("BXMS_MATERIAL_UNRESOLVED:" + ids[i])
		surfaces[i]["material"] = material
	var mesh := ArrayMesh.new()
	mesh.set("_surfaces", surfaces)
	if mesh.get_surface_count() != surfaces.size(): return _fail("BXMS_NATIVE_FORMAT")
	# Verify engine accepted the format and counts without adapting/dropping them.
	for i in surfaces.size():
		if mesh.surface_get_format(i) != surfaces[i]["format"] or mesh.surface_get_array_len(i) != surfaces[i]["vertex_count"] \
				or mesh.surface_get_array_index_len(i) != surfaces[i]["index_count"]:
			return _fail("BXMS_NATIVE_MISMATCH")
	return {"ok": true, "mesh": mesh}

static func load_mesh(path: String, resolver: Callable) -> Dictionary:
	return build_mesh(read_file(path), resolver)

