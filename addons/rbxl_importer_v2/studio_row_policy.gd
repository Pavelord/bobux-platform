@tool
extends RefCounted

## Local, indexed Studio V2 only. The probe is a scheduling hint, never a
## validator. No payload reads, decompression or filename-based decisions.
const Binary := preload("res://addons/rbxl_importer_v2/native/binary.gd")
const WriterPool := preload("res://addons/rbxl_importer_v2/native/blob_pool.gd")
const Pool := preload("res://addons/rbxl_importer_v2/studio_blob_pool.gd")
const MODE_SETTING := "bobux/rbxl/studio_row_mode"
const PLAIN_SCHEMA := "bobux.rbxl_rows.v1"
const MAX_HEADERS := 64
const PROBE_USEC := 12000
const MIN_POSSIBLE_INLINE := 16 * 1024 * 1024

static func mode() -> String:
	var setting := str(ProjectSettings.get_setting(MODE_SETTING, "auto")).to_lower()
	return setting if setting in ["compact", "plain"] else "auto"


static func likely_repeated_bytes(source_path: String) -> bool:
	var start := Time.get_ticks_usec()
	var file := FileAccess.open(source_path, FileAccess.READ)
	if file == null:
		return false
	var length := file.get_length()
	var header := file.get_buffer(32)
	if header.size() != 32 or not Binary._magic(header) or header.decode_u16(14) != 0:
		return false
	var instances := header.decode_u32(20)
	if instances < 2:
		return false
	for _i in MAX_HEADERS:
		if Time.get_ticks_usec() - start > PROBE_USEC or length - file.get_position() < 16:
			break
		var chunk := file.get_buffer(16)
		if chunk.size() != 16 or chunk.decode_u32(0) == 0x00444e45: # END
			break
		var packed := chunk.decode_u32(4)
		var expanded := chunk.decode_u32(8)
		var on_disk := packed if packed else expanded
		if on_disk > length - file.get_position() or (packed > 0 and expanded == 0):
			break
		# SSTR has a version, a count, then a 16-byte digest + length for
		# each payload. Bound the estimate before multiplying untrusted u32s.
		if chunk.decode_u32(0) == 0x52545353 and expanded >= WriterPool.MIN_BLOB_BYTES + 28:
			var possible := mini(expanded - 28, Pool.MAX_BLOB_BYTES) * instances
			if possible >= MIN_POSSIBLE_INLINE:
				return true
		var next := file.get_position() + on_disk
		file.seek(next)
		if file.get_position() != next:
			break
	return false


static func compact_fingerprint(inline_hash: String) -> String:
	var tokens := PackedStringArray([inline_hash, Pool.SCHEMA, Pool.CODEC])
	if OS.has_feature("editor"):
		for path: String in ["res://addons/rbxl_importer_v2/native/blob_pool.gd",
				"res://addons/rbxl_importer_v2/studio_blob_pool.gd"]:
			if FileAccess.file_exists(path):
				tokens.append(FileAccess.get_sha256(path))
	return "|".join(tokens).sha256_text()
