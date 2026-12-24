extends RefCounted
## Only local, self-contained GLBs in the model store. Decoding consumes the
## exact checked buffer, not a second read from a possibly replaced file.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const DAMAGED := "The saved mesh is missing, changed or damaged. Restore it or save a new model."

static func read(path: String, preview := true) -> Dictionary:
	var result := {"ok":true}
	if Drafts.canonical_mesh({"canonical_source_model_path": path}).is_empty(): return {"error": DAMAGED}
	var digest := ""
	if preview:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() < 24 or file.get_length() > 256 * 1024 * 1024: return {"error": DAMAGED}
		var length := file.get_length()
		var bytes := file.get_buffer(length)
		file.close()
		if bytes.size() != length or not _self_contained(bytes): return {"error": DAMAGED}
		var hash := HashingContext.new()
		if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK: return {"error": DAMAGED}
		digest = hash.finish().hex_encode()
		# Decode only the exact byte buffer we verified. Do not retain it in
		# the picker, the saved record or the active fitting session.
		result["bytes"] = bytes
	else:
		digest = FileAccess.get_sha256(path)
	if digest.length() != 64: return {"error": DAMAGED}
	var filename := path.get_file().get_basename().to_lower()
	if filename.length() == 64 and filename.is_valid_hex_number(false) and filename != digest:
		return {"error": DAMAGED}
	result["digest"] = digest
	return result

static func _self_contained(bytes: PackedByteArray) -> bool:
	if bytes.decode_u32(0) != 0x46546c67 or bytes.decode_u32(4) != 2 or bytes.decode_u32(8) != bytes.size(): return false
	var length := bytes.decode_u32(12)
	if length <= 0 or length > bytes.size() - 20 or length > Drafts.MAX_DRAFT or bytes.decode_u32(16) != 0x4e4f534a: return false
	var reader := JSON.new()
	if reader.parse(bytes.slice(20, 20 + length).get_string_from_utf8()) != OK or not reader.data is Dictionary: return false
	# A mutable external URI would make a digest of the GLB alone misleading.
	for field in ["buffers", "images"]:
		var entries: Variant = reader.data.get(field, [])
		if not entries is Array: return false
		for entry in entries:
			if not entry is Dictionary: return false
			if entry.has("uri") and not str(entry.uri).begins_with("data:"): return false
	return true

static func load_mesh(result: Dictionary) -> Node:
	if not result.get("ok", false) or not result.has("bytes"): return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(result.bytes, "", state)
	result.erase("bytes")
	if err != OK: return null
	return doc.generate_scene(state)
