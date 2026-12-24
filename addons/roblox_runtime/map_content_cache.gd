extends RefCounted
## Bounded cache for bytes already verified against a public, immutable map
## asset URL. No URL, user, title or map metadata becomes a filename here.
## The caller validates the current descriptor + destination first.
const ROOT := "user://cache/map-content-addressed-v1"
const LIMIT := 128 * 1024 * 1024
const MAX_ENTRY := 24 * 1024 * 1024
const MAX_FILES := 512
const Links := preload("res://addons/roblox_runtime/published_asset_links.gd")
static var _mutex := Mutex.new()

static func _valid_digest(digest: String) -> bool:
	if digest.length() != 64: return false
	for c in digest:
		if not c in "0123456789abcdef": return false
	return true

static func _bounded_file(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var size := file.get_length()
	file.close()
	return size > 0 and size <= MAX_ENTRY

static func _valid(path: String, digest: String, typed: bool) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var size := file.get_length()
	file.close()
	if size <= 0 or size > MAX_ENTRY: return false
	return Links.valid_bxms_file(path, digest) if typed else FileAccess.get_sha256(path) == digest

static func restore(digest: String, target: String, typed: bool) -> int:
	if not _valid_digest(digest): return 0
	_mutex.lock()
	var result := _restore_locked(digest, target, typed)
	_mutex.unlock()
	return result

static func _restore_locked(digest: String, target: String, typed: bool) -> int:
	var directory := DirAccess.open(ROOT)
	if directory == null or directory.is_link(digest): return 0
	var cached := ROOT.path_join(digest)
	if not _bounded_file(cached): return 0
	# Install through the caller-owned temporary sibling. Cross-process writes
	# use distinct staging paths; readers never consume incomplete blobs.
	var staged := target + ".reuse.%d.%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.copy_absolute(cached, staged) != OK:
		if FileAccess.file_exists(staged): DirAccess.remove_absolute(staged)
		return 0
	if not _valid(staged, digest, typed):
		DirAccess.remove_absolute(staged)
		return 0
	var handle := FileAccess.open(staged, FileAccess.READ)
	if handle == null:
		DirAccess.remove_absolute(staged)
		return 0
	var size := handle.get_length()
	handle.close()
	# Existing, unchanged assets do not need to be replaced.
	if _valid(target, digest, typed):
		DirAccess.remove_absolute(staged)
		return size
	if FileAccess.file_exists(target) and DirAccess.remove_absolute(target) != OK:
		DirAccess.remove_absolute(staged)
		return 0
	if DirAccess.rename_absolute(staged, target) != OK:
		DirAccess.remove_absolute(staged)
		return 0
	return size

static func remember(digest: String, source: String, typed: bool) -> void:
	if not _valid_digest(digest) or not _bounded_file(source): return
	_mutex.lock()
	_remember_locked(digest, source, typed)
	_mutex.unlock()

static func _remember_locked(digest: String, source: String, typed: bool) -> void:
	if DirAccess.make_dir_recursive_absolute(ROOT) != OK: return
	var directory := DirAccess.open(ROOT)
	if directory == null or directory.is_link(digest): return
	var output := ROOT.path_join(digest)
	if _valid(output, digest, typed): return
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null: return
	var size := file.get_length()
	file.close()
	# Never evict arbitrary files. Only generated, digest-named blobs belong to
	# this cache. Bound both bytes and file count for older Android devices.
	var known: Array[Dictionary] = []
	var total: int = size
	for name in directory.get_files():
		if not _valid_digest(name) or directory.is_link(name) or name == digest: continue
		var existing := ROOT.path_join(name)
		var handle := FileAccess.open(existing, FileAccess.READ)
		if handle == null: continue
		var bytes := handle.get_length()
		handle.close()
		total += bytes
		known.append({"path": existing, "time": FileAccess.get_modified_time(existing), "size": bytes})
	known.sort_custom(func(a, b): return int(a.time) < int(b.time))
	var resident := known.size()
	for victim in known:
		if total <= LIMIT and resident < MAX_FILES: break
		if DirAccess.remove_absolute(victim.path) != OK: return
		total -= int(victim.size)
		resident -= 1
	if total > LIMIT or resident >= MAX_FILES: return
	var staged := output + ".stage.%d.%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.copy_absolute(source, staged) != OK:
		if FileAccess.file_exists(staged): DirAccess.remove_absolute(staged)
		return
	if not _valid(staged, digest, typed):
		DirAccess.remove_absolute(staged)
		return
	if FileAccess.file_exists(output) and DirAccess.remove_absolute(output) != OK:
		DirAccess.remove_absolute(staged)
		return
	if DirAccess.rename_absolute(staged, output) != OK:
		DirAccess.remove_absolute(staged)
