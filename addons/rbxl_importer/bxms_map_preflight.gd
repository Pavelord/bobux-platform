extends RefCounted
## Map-scoped cache and fail-closed readiness for inert authored mesh assets.
const Loader = preload("res://addons/rbxl_importer/roblox_bxms_loader.gd")
const Catalog = preload("res://addons/rbxl_importer/bxms_material_catalog.gd")
const KEY := "bobux_mesh_bxms_asset"
const MANIFEST_KEY := "BobuxMeshBxmsAsset"
const CACHE_META := "_bobux_verified_bxms_meshes"
const MAX_MAP_ASSETS := 4096
const MAX_MAP_BYTES := 192 * 1024 * 1024
const BATCH_BYTES := 8 * 1024 * 1024
const BATCH_FILES := 12
const MAX_MAP_VERTICES := 4500000
const MAX_MAP_INDICES := 15000000

static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

static func _cancelled(cancel: Callable) -> bool:
	return not cancel.is_valid() or bool(cancel.call())

static func _read_batch(paths: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for path in paths:
		var r: Dictionary = Loader.read_file(path)
		r["path"] = path
		out.append(r)
		if not r.get("ok", false): break
	return out

# Explicit typed references only. Never scan all strings or infer resource
# paths from an authored script. The resulting cache belongs to this map.
static func prepare(blocks: Array, folder: String, tree: SceneTree, cancel: Callable, manifest: Dictionary = {}) -> Dictionary:
	var files: Dictionary = {}
	var total_bytes := 0
	var names_to_verify: Array = []
	for block in blocks:
		if not block is Dictionary or not block.has(KEY): continue
		if not str(block.get("bobux_mesh_resource_asset", "")).is_empty():
			return _failure("BXMS_CONFLICTING_NATIVE_RESOURCE")
		names_to_verify.append(block[KEY])
	for section in ["instances", "storage_libraries", "tools", "gui", "services"]:
		var entries: Variant = manifest.get(section, [])
		if not entries is Array: continue
		for entry in entries:
			if not entry is Dictionary: continue
			var props: Variant = entry.get("properties", {})
			if not props is Dictionary or not props.has(MANIFEST_KEY): continue
			if not str(props.get("BobuxMeshResource", "")).is_empty():
				return _failure("BXMS_CONFLICTING_NATIVE_RESOURCE")
			names_to_verify.append(props[MANIFEST_KEY])
	for name in names_to_verify:
		if not name is String or not Loader.valid_name(name): return _failure("BXMS_INVALID_NAME")
		if files.has(name): continue
		var path: String = Loader.resolve_path(folder, name)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: return _failure("BXMS_MISSING:" + name)
		var size := file.get_length()
		file.close()
		if size < 132 or size > Loader.MAX_FILE: return _failure("BXMS_FILE_SIZE:" + name)
		total_bytes += size
		files[name] = size
		if files.size() > MAX_MAP_ASSETS or total_bytes > MAX_MAP_BYTES:
			return _failure("BXMS_MAP_RESOURCE_BUDGET")
	var meshes := {}
	if files.is_empty(): return {"ok": true, "meshes": meshes}
	# The private material registry is required only for nonzero material
	# identities. Data-only geometry with no authored materials and public
	# test fixtures remain usable without bundled private authored content.
	var catalog := Catalog.new()
	var names: Array = files.keys()
	var cursor := 0
	var total_vertices := 0
	var total_indices := 0
	while cursor < names.size():
		if _cancelled(cancel): return _failure("BXMS_CANCELLED")
		var batch: Array[String] = []
		var batch_bytes := 0
		while cursor < names.size() and batch.size() < BATCH_FILES:
			var name: String = names[cursor]
			var size: int = files[name]
			if not batch.is_empty() and batch_bytes + size > BATCH_BYTES: break
			batch.append(Loader.resolve_path(folder, name))
			batch_bytes += size
			cursor += 1
		var records: Array[Dictionary] = []
		var worker := Thread.new()
		if worker.start(_read_batch.bind(batch)) == OK:
			while worker.is_alive(): await tree.process_frame
			records = worker.wait_to_finish()
		else:
			return _failure("BXMS_WORKER_UNAVAILABLE")
		if _cancelled(cancel): return _failure("BXMS_CANCELLED")
		var started := Time.get_ticks_usec()
		for record in records:
			var path: String = record.get("path", "")
			if not record.get("ok", false):
				return _failure(str(record.get("error", "")) + ":" + path.get_file())
			for surface in record["surfaces"]:
				total_vertices += int(surface["vertex_count"])
				total_indices += int(surface["index_count"])
			if total_vertices > MAX_MAP_VERTICES or total_indices > MAX_MAP_INDICES:
				return _failure("BXMS_MAP_GEOMETRY_BUDGET")
			var made: Dictionary = Loader.build_mesh(record, catalog.resolve)
			if not made.get("ok", false):
				return _failure(str(made.get("error", "")) + ":" + path.get_file() + ":" + catalog.error)
			meshes[path.get_file()] = made["mesh"]
			record.clear()
			if Time.get_ticks_usec() - started >= 5000:
				await tree.process_frame
				if _cancelled(cancel): return _failure("BXMS_CANCELLED")
				started = Time.get_ticks_usec()
			if records.size() != batch.size(): return _failure("BXMS_INCOMPLETE_BATCH")
	return {"ok": true, "meshes": meshes, "bytes": total_bytes, "vertices": total_vertices, "indices": total_indices}

