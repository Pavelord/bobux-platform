extends RefCounted
## BXMS version 2: exact compressed *static* Godot triangle streams.
## Every dictionary key is constructed here, never deserialized from a wire
## Variant. V1 remains a separate validator. No bones, scripts, shader code,
## ResourceLoader, arbitrary paths or arbitrary resource dictionaries.
const MAX_FILE := 24 * 1024 * 1024
const MAX_SURFACES := 64
const MAX_VERTICES := 250000
const MAX_INDICES := 1500000
const BASE := 0x820000000
const MASK := 0x103f
const LIMIT := 10000000.0
const HEADER_BYTES := 12
const SURFACE_BYTES := 100

static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

static func _bounded_float(value: float) -> bool:
	return is_finite(value) and absf(value) <= LIMIT

## Godot's ARRAY_FLAG_COMPRESS_ATTRIBUTES encodes static positions in u16x4
## (xyz plus TBN angle), then the octahedral u16x2 axis for each vertex.
## Colors are RGBA8 and UVs are u16x2. Retain *exact* raw bytes through the
## already validated ArrayMesh constructor, including the authored uv_scale.
static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 148 or bytes.size() > MAX_FILE: return _fail("BXMS_V2_SIZE")
	if bytes[0] != 66 or bytes[1] != 88 or bytes[2] != 77 or bytes[3] != 83 or bytes.decode_u32(4) != 2:
		return _fail("BXMS_V2_VERSION")
	var count := bytes.decode_u32(8)
	if count < 1 or count > MAX_SURFACES: return _fail("BXMS_V2_SURFACE_COUNT")
	var offset := HEADER_BYTES
	var total_vertices := 0
	var total_indices := 0
	var surfaces: Array[Dictionary] = []
	var materials: PackedStringArray = []
	for _surface in count:
		if bytes.size() - offset < SURFACE_BYTES: return _fail("BXMS_V2_HEADER_TRUNCATED")
		var fmt := bytes.decode_u64(offset)
		var n := bytes.decode_u32(offset + 8)
		var ni := bytes.decode_u32(offset + 12)
		if (fmt & ~MASK) != BASE or not (fmt & 1) or (fmt & 6) != 6:
			return _fail("BXMS_V2_FORMAT")
		if n < 3 or n > MAX_VERTICES or ni > MAX_INDICES: return _fail("BXMS_V2_COUNTS")
		total_vertices += n
		total_indices += ni
		if total_vertices > MAX_VERTICES or total_indices > MAX_INDICES: return _fail("BXMS_V2_TOTAL_COUNTS")
		var px := bytes.decode_float(offset + 16)
		var py := bytes.decode_float(offset + 20)
		var pz := bytes.decode_float(offset + 24)
		var sx := bytes.decode_float(offset + 28)
		var sy := bytes.decode_float(offset + 32)
		var sz := bytes.decode_float(offset + 36)
		for value in [px, py, pz, sx, sy, sz]:
			if not _bounded_float(value): return _fail("BXMS_V2_BOUNDS")
		if sx < 0.0 or sy < 0.0 or sz < 0.0: return _fail("BXMS_V2_BOUNDS")
		var uv_scale := Vector4(bytes.decode_float(offset + 40), bytes.decode_float(offset + 44), bytes.decode_float(offset + 48), bytes.decode_float(offset + 52))
		for value in [uv_scale.x, uv_scale.y, uv_scale.z, uv_scale.w]:
			if not _bounded_float(value) or value < 0.0: return _fail("BXMS_V2_UV_SCALE")
		var vlen := bytes.decode_u32(offset + 56)
		var alen := bytes.decode_u32(offset + 60)
		var ilen := bytes.decode_u32(offset + 64)
		var material_id := bytes.slice(offset + 68, offset + SURFACE_BYTES).hex_encode()
		var vstride := 12
		var astride := (4 if fmt & 8 else 0) + (4 if fmt & 16 else 0) + (4 if fmt & 32 else 0)
		var istride := 2 if n <= 65536 else 4
		if vlen != n * vstride or alen != n * astride: return _fail("BXMS_V2_STRIDE")
		if fmt & 4096:
			if ni < 3 or ni % 3 != 0 or ilen != ni * istride: return _fail("BXMS_V2_INDEX_STRIDE")
		elif ni != 0 or ilen != 0 or n % 3 != 0:
			return _fail("BXMS_V2_NONINDEXED")
		offset += SURFACE_BYTES
		if vlen + alen + ilen > bytes.size() - offset: return _fail("BXMS_V2_STREAM_RANGE")
		var vo := offset
		var ao := vo + vlen
		var io := ao + alen
		# Every octahedral u16 axis and u16 angle encodes a finite bounded
		# orthonormal TBN in Godot. The normal/tangent pair is mandatory:
		# Godot cannot recover positions-only compressed native arrays/collision.
		# Validate dequantized coordinates rather than trusting the AABB alone.
		for index in n:
			var vertex := vo + index * 8
			var x := px + float(bytes.decode_u16(vertex)) / 65535.0 * sx
			var y := py + float(bytes.decode_u16(vertex + 2)) / 65535.0 * sy
			var z := pz + float(bytes.decode_u16(vertex + 4)) / 65535.0 * sz
			if not _bounded_float(x) or not _bounded_float(y) or not _bounded_float(z):
				return _fail("BXMS_V2_POSITION")
		# UV u16 inputs are normalized (or centered and multiplied by the
		# bounded nonnegative Vector4 scale). Colors are bytes. No float
		# attribute payload is allowed and no re-quantization is performed.
		for index in ni:
			var off := io + index * istride
			var value := bytes.decode_u16(off) if istride == 2 else bytes.decode_u32(off)
			if value >= n: return _fail("BXMS_V2_INDEX_RANGE")
		offset = io + ilen
		surfaces.append({
			"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": fmt,
			"vertex_count": n, "vertex_data": bytes.slice(vo, ao),
			"attribute_data": bytes.slice(ao, io), "skin_data": PackedByteArray(),
			"index_count": ni, "index_data": bytes.slice(io, offset),
			"aabb": AABB(Vector3(px, py, pz), Vector3(sx, sy, sz)),
			"uv_scale": uv_scale
		})
		materials.append(material_id)
	if offset != bytes.size(): return _fail("BXMS_V2_TRAILING_BYTES")
	return {"ok": true, "surfaces": surfaces, "material_ids": materials}
