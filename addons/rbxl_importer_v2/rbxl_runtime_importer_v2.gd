@tool
class_name RbxlRuntimeImporterV2
extends RefCounted

## Runtime bridge used by Bobux Studio. It imports .rbxl/.rbxlx directly into
## the live place editor using Bobux-native map primitives wherever possible:
## parts become studio_parts, SpawnLocation becomes a Spawn block, and important
## non-part instances become serializable runtime_objects.

const _Converter := preload("res://addons/rbxl_importer_v2/rbxl_converter_bridge_v2.gd")
const StudioRows := preload("res://addons/rbxl_importer_v2/studio_rows.gd")
const DeferredProperties := preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const RobloxCylinder := preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const PartDimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const InlineStaticShape := preload("res://addons/roblox_runtime/roblox_inline_static_shape.gd")
const _Materials := preload("res://addons/rbxl_importer/material_cache.gd")
const _WedgeBuilder := preload("res://addons/rbxl_importer/wedge_mesh_builder.gd")
const _RobloxSky := preload("res://addons/rbxl_importer/roblox_sky_material.gd")
const _MeshProxy := preload("res://addons/rbxl_importer/roblox_mesh_proxy.gd")
const _MeshJsonLoader := preload("res://addons/rbxl_importer/roblox_mesh_json_loader.gd")
const _CsgPhysicsLoader := preload("res://addons/rbxl_importer/roblox_csg_physics_loader.gd")
const _TerrainBuilder := preload("res://addons/rbxl_importer_v2/smooth_grid_preview.gd")

const RUNTIME_OBJECT_GROUP := "studio_runtime_objects"
const RowPolicy := preload("res://addons/rbxl_importer_v2/studio_row_policy.gd")
const StudioCache := preload("res://addons/rbxl_importer_v2/studio_cache.gd")
const AssetPolicy := preload("res://addons/rbxl_importer_v2/import_asset_policy.gd")
const SOUND_CACHE_DIR := StudioCache.ASSETS
var _asset_lookup_roots := StudioCache.read_roots()
const SOUND_CACHE_EXTENSIONS_CSV := "ogg,mp3,wav"
const MAX_IMPORT_POSITION_ABS := 1000000.0
const MAX_IMPORT_BASIS_ABS := 8.0
const MAX_IMPORT_SCALE_ABS := 10000.0
const MAX_EAGER_STORAGE_PARTS := 4096
const MAX_PREPARED_JSON_BYTES := 384 * 1024 * 1024
const PREPARED_CACHE_REUSE_SECONDS := 1800
const PREPARED_CACHE_CAPACITY := 2
const NON_FINITE_MARKER_KEY := "__roblox_non_finite_number"
static var _prepared_cache_mutex := Mutex.new()

signal import_started()
signal import_progress(done: int, total: int, message: String)
signal import_finished(report: Dictionary)
signal import_failed(reason: String)

var target_parent_override: Node = null
var scale_factor: float = 0.5
var import_lighting: bool = true
var replace_existing: bool = false
var parts_per_frame: int = 96
var meta_per_frame: int = 192
var max_runtime_preview_nodes: int = 12000
var max_texture_preview_nodes: int = 5000
var apply_standard_mesh_children: bool = true
## Studio performs one authoritative Explorer rebuild after the Roblox
## DataModel has been installed. Skipping the intermediate rebuild avoids
## walking a large imported world twice while the import overlay is active.
var defer_studio_explorer_refresh: bool = false
var defer_studio_history_commit: bool = false
## Set only when the caller hands off a private converter document.
var consume_converted_properties: bool = false
var store_part_properties_on_disk: bool = false
## Set by the local File/Assets controller. Other callers keep their row API.
var use_studio_row_policy := false

var _runtime_objects: Array[Dictionary] = []
var _sound_assets: Array[Dictionary] = []
var _runtime_warnings: Array[String] = []
var _material_cache := _Materials.new()
var _runtime_preview_nodes_created: int = 0
var _texture_preview_nodes_created: int = 0
var _runtime_preview_nodes_skipped: int = 0
var _mesh_proxy_nodes_improved: int = 0
var _exact_mesh_nodes_applied: int = 0
var _standard_mesh_nodes_applied: int = 0
var _csg_fallback_nodes_preserved: int = 0
var _terrain_status_counts: Dictionary = {}
var _asset_paths := preload("res://addons/rbxl_importer_v2/import_asset_paths.gd").new()
var _mesh_asset_cache: Dictionary = {}
var _embedded_hull_cache: Dictionary = {}
var _double_sided_part_materials: Dictionary = {}
var _unknown_class_counts: Dictionary = {}
var _non_finite_marker_count: int = 0


func import_file(path: String, studio: Node) -> Dictionary:
	if not is_instance_valid(studio):
		return _fail("studio node is not valid")

	var placement_parent: Node3D = null
	if is_instance_valid(target_parent_override) and target_parent_override is Node3D:
		placement_parent = target_parent_override as Node3D
	elif studio.get("placement_parent") is Node3D:
		placement_parent = studio.get("placement_parent") as Node3D
	if placement_parent == null:
		placement_parent = studio as Node3D
	if placement_parent == null:
		return _fail("placement parent is not available")

	import_started.emit()
	var cache_dir := StudioCache.intermediate()
	if cache_dir.is_empty():
		return _fail("No writable local V2 conversion folder. Check free space and app storage permissions.")
	var json_path := _unique_intermediate_json_path(cache_dir, path)
	var bridge := _Converter.new()
	var conv_err: int = bridge.convert_file(path, json_path)
	if conv_err != OK:
		return _fail("RBXL converter failed: %s" % bridge.last_error, {"converter_error": conv_err})

	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		return _fail("cannot open intermediate JSON: %s" % json_path)
	var json_text := file.get_as_text()
	file.close()
	DirAccess.remove_absolute(json_path)

	var parsed: Variant = StudioRows.parse_json(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _fail("intermediate JSON is malformed")
	var problem := validate_place_data(parsed)
	if not problem.is_empty():
		return _fail("V2 preflight: %s" % problem)
	return import_json(parsed as Dictionary, placement_parent, studio)


func import_file_async(path: String, studio: Node) -> Dictionary:
	var prepared := await prepare_file_async(path, studio)
	if not bool(prepared.get("ok", false)):
		return _fail(str(prepared.get("error", "V2 preflight failed")))
	var placement_parent := _resolve_placement_parent(studio)
	if placement_parent == null:
		return _fail("placement parent is not available")
	return await import_json_async(prepared.get("json", {}), placement_parent, studio)


## Parse and validate without changing the current Studio scene. The editor calls
## this before clearing the user's map so a parse/size failure is non-destructive.
func prepare_file_async(path: String, studio: Node, index_rows: bool = false) -> Dictionary:
	if path.strip_edges().is_empty():
		return {"ok": false, "error": "input path is empty"}
	if is_instance_valid(studio):
		import_started.emit()
	var cache_dir := StudioCache.intermediate()
	if cache_dir.is_empty():
		return {"ok": false, "error": "No writable local V2 conversion folder. Check free space and app storage permissions.", "code": "V2_CACHE_UNWRITABLE"}
	var cache_fallback := cache_dir == ProjectSettings.globalize_path(StudioCache.LOCAL)
	var cache_result: Variant = await _run_threaded(
		_read_prepared_cache.bind(path, cache_dir, index_rows), studio, "V2: checking local import cache"
	)
	if not cache_result is Dictionary or cache_result.get("ok", true) == false:
		return cache_result if cache_result is Dictionary else {"ok": false, "error": "V2 cache worker failed"}
	var cache: Dictionary = cache_result
	if cache.has("prepared"):
		cache["prepared"]["cache_fallback"] = cache_fallback
		cache["prepared"]["converter_backend"] = "validated_v2_cache"
		return cache["prepared"]
	var json_path := _unique_intermediate_json_path(cache_dir, path) + "l"
	var progress_path := json_path + ".progress"
	var convert_result: Dictionary
	var output_bytes := 0
	# Two attempts only for auto/plain that *actually* overflows. Do not retry
	# malformed input, permission errors, unsupported files or a pooled limit.
	for attempt in 2:
		var message := "V2: converting Roblox place" if attempt == 0 else "V2: reducing repeated binary values"
		import_progress.emit(0, 1, message)
		var convert_result_variant: Variant = await _run_threaded(
			_thread_convert_file.bind(path, json_path, progress_path, str(cache.get("wire", "")), attempt > 0),
			studio, message, progress_path
		)
		if FileAccess.file_exists(progress_path):
			DirAccess.remove_absolute(progress_path)
		if not convert_result_variant is Dictionary:
			return {"ok": false, "error": "V2 converter thread returned an invalid result"}
		convert_result = convert_result_variant
		if convert_result.get("ok", true) == false:
			return convert_result
		var conv_err := int(convert_result.get("error", ERR_BUG))
		if conv_err == OK:
			output_bytes = FileAccess.get_size(json_path)
			if output_bytes < 0:
				return {"ok": false, "error": "cannot inspect V2 intermediate JSON"}
			if output_bytes <= MAX_PREPARED_JSON_BYTES:
				break
		if FileAccess.file_exists(json_path) and DirAccess.remove_absolute(json_path) != OK:
			return {"ok": false, "error": "Cannot release the V2 staging file. Check local storage."}
		var too_large := output_bytes > MAX_PREPARED_JSON_BYTES or bool(convert_result.get("inline_limit", false))
		if too_large and attempt == 0 and cache.get("retry_compact", false):
			cache["wire"] = "compact"
			if cache.has("compact_path"):
				cache["path"] = cache.compact_path
			continue
		if too_large:
			return {
				"ok": false, "code": "V2_INTERMEDIATE_TOO_LARGE",
				"error": "V2 safety limit: intermediate data exceeds %.0f MiB; current Studio scene was preserved." % (float(MAX_PREPARED_JSON_BYTES) / 1048576.0),
				"intermediate_bytes": output_bytes
			}
		return {"ok": false, "error": "V2 converter failed: %s" % str(convert_result.get("last_error", "")), "converter_error": conv_err}
	import_progress.emit(0, 1, "V2: loading typed place data")
	var load_result_variant: Variant = await _run_threaded(
		_read_and_keep_prepared_rows.bind(json_path, path, cache, index_rows),
		studio,
		"V2: loading typed place data"
	)
	if FileAccess.file_exists(json_path) and not (load_result_variant is Dictionary and load_result_variant.has("rows")):
		DirAccess.remove_absolute(json_path)
	if not (load_result_variant is Dictionary):
		return {"ok": false, "error": "V2 intermediate loader returned an invalid result"}
	var load_result: Dictionary = load_result_variant
	if not bool(load_result.get("ok", false)):
		return {"ok": false, "error": str(load_result.get("error", "V2 intermediate JSON is malformed"))}
	if not load_result.get("json") is Dictionary:
		return {"ok": false, "error": "V2 intermediate JSON is malformed"}
	load_result["intermediate_bytes"] = output_bytes
	load_result["conversion_cache_hit"] = false
	load_result["row_retried"] = bool(convert_result.get("row_retried", false))
	load_result["cache_fallback"] = cache_fallback
	load_result["converter_backend"] = str(convert_result.get("converter_backend", ""))
	load_result["source_sha256"] = cache.get("source_hash", "")
	return load_result


func prepare_downloaded_rows_async(path: String, studio: Node) -> Dictionary:
	if is_instance_valid(studio):
		import_started.emit()
	var result: Variant = await _run_threaded(
		_read_downloaded_rows.bind(path), studio, "V2: checking downloaded place"
	)
	if result is Dictionary and bool(result.get("ok", false)):
		return result
	DirAccess.remove_absolute(path)
	if result is Dictionary:
		return result
	return {"ok": false, "error": "V2 download reader failed."}


func _read_downloaded_rows(path: String) -> Dictionary:
	var length := FileAccess.get_size(path)
	if length <= 0 or length > MAX_PREPARED_JSON_BYTES:
		return {"ok": false, "error": "Invalid V2 download size."}
	var result := _thread_load_studio_rows(path, true)
	var rows: StudioRows = result.get("rows")
	if rows != null:
		rows.temporary_path = path
		result["intermediate_bytes"] = length
	return result


func _read_prepared_cache(source_path: String, cache_dir: String, index_rows: bool = false) -> Dictionary:
	# Do this cheap header probe in the same worker as hashing. No other API,
	# non-indexed consumer or downloaded conversion opts into the extension.
	var lookup := {}
	if use_studio_row_policy and index_rows:
		var mode := RowPolicy.mode()
		var pooled := mode == "compact" or (mode == "auto" and RowPolicy.likely_repeated_bytes(source_path))
		lookup["wire"] = "compact" if pooled else "plain"
		lookup["retry_compact"] = mode == "auto" and not pooled
	# Authenticated asset access may have changed since the last conversion.
	var retry_setting := OS.get_environment("RBXL_ASSET_RETRY_SECONDS")
	var age_limit := PREPARED_CACHE_REUSE_SECONDS
	if retry_setting.is_valid_int():
		age_limit = mini(age_limit, int(retry_setting))
	if age_limit <= 0:
		return lookup
	var source_hash := FileAccess.get_sha256(source_path)
	var converter_hash := _Converter.cache_fingerprint(source_path)
	if source_hash.is_empty() or converter_hash.is_empty():
		return lookup
	var folder := cache_dir.path_join("validated")
	var compact: bool = lookup.get("wire") == "compact"
	var retry := bool(lookup.get("retry_compact", false))
	lookup["source_hash"] = source_hash
	if compact or retry:
		var compact_key := ("%s|%s" % [source_hash, RowPolicy.compact_fingerprint(converter_hash)]).sha256_text()
		lookup["compact_path"] = folder.path_join(compact_key + ".jsonl")
	var key := ("%s|%s" % [source_hash, converter_hash]).sha256_text()
	lookup["path"] = lookup.compact_path if compact else folder.path_join(key + ".jsonl")
	var prepared := _try_prepared_cache(lookup.path, age_limit, index_rows, compact)
	# If the limited probe misses an oversized input, the previous auto retry
	# has already produced a separately keyed, bounded compact document.
	if retry and prepared.is_empty():
		prepared = _try_prepared_cache(lookup.compact_path, age_limit, index_rows, true)
	if not prepared.is_empty() and FileAccess.get_sha256(source_path) == source_hash:
		prepared["source_sha256"] = source_hash
		lookup["prepared"] = prepared
	return lookup


func _try_prepared_cache(cached_path: String, age_limit: int, index_rows: bool, compact: bool) -> Dictionary:
	if not FileAccess.file_exists(cached_path):
		return {}
	var length := FileAccess.get_size(cached_path)
	if length <= 0 or length > MAX_PREPARED_JSON_BYTES:
		return {}
	var age := Time.get_unix_time_from_system() - FileAccess.get_modified_time(cached_path)
	if age < 0 or age >= age_limit:
		return {}
	var result := _read_local_studio_rows(cached_path, index_rows, compact)
	if not bool(result.get("ok", false)):
		return {}
	result["conversion_cache_hit"] = true
	result["intermediate_bytes"] = length
	result["row_retried"] = false
	return result


func _read_local_studio_rows(path: String, index_rows: bool, compact: bool) -> Dictionary:
	var result := _thread_load_studio_rows(path, index_rows, compact)
	if not bool(result.get("ok", false)):
		return result
	var rows: StudioRows = result.get("rows")
	# The shared reader intentionally understands both schemas. A local
	# cache slot or a newly produced file must match its exact request.
	if compact != (rows != null and rows.blob_pool != null):
		return {"ok": false, "error": "V2 row schema does not match the selected local converter."}
	result["row_schema"] = StudioRows.BlobPool.SCHEMA if compact else RowPolicy.PLAIN_SCHEMA
	result["row_codec"] = StudioRows.BlobPool.CODEC if compact else "inline"
	return result


func _read_and_keep_prepared_rows(staged_path: String, source_path: String, cache: Dictionary, index_rows: bool) -> Dictionary:
	var result := _read_local_studio_rows(staged_path, index_rows, cache.get("wire") == "compact")
	var rows: StudioRows = result.get("rows")
	if rows != null:
		rows.temporary_path = staged_path
	if bool(result.get("ok", false)) and cache.has("path"):
		if FileAccess.get_sha256(source_path) != cache.get("source_hash"):
			return {"ok": false, "error": "Source place changed during conversion. Import it again when the file is stable."}
		var cached_path: String = cache["path"]
		var folder := cached_path.get_base_dir()
		_prepared_cache_mutex.lock()
		if DirAccess.make_dir_recursive_absolute(folder) in [OK, ERR_ALREADY_EXISTS]:
			# The indexed reader owns the staged file through scene construction.
			# Publish a separate cache copy so pruning can't affect its reads.
			var promotion_path := staged_path
			if rows != null:
				promotion_path += ".cache"
				if DirAccess.copy_absolute(staged_path, promotion_path) != OK:
					if FileAccess.file_exists(promotion_path):
						DirAccess.remove_absolute(promotion_path)
					promotion_path = ""
			if not promotion_path.is_empty():
				if DirAccess.rename_absolute(promotion_path, cached_path) == OK:
					_trim_prepared_cache(folder, cached_path.get_file())
				elif rows != null:
					DirAccess.remove_absolute(promotion_path)
		_prepared_cache_mutex.unlock()
	if rows == null and FileAccess.file_exists(staged_path):
		DirAccess.remove_absolute(staged_path)
	return result


static func _trim_prepared_cache(folder: String, newest: String) -> void:
	var previous: Array[String] = []
	for file_name in DirAccess.get_files_at(folder):
		if file_name != newest and file_name.get_extension() == "jsonl" and file_name.get_basename().length() == 64 and file_name.get_basename().is_valid_hex_number(false):
			previous.append(file_name)
	previous.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(folder.path_join(a)) > FileAccess.get_modified_time(folder.path_join(b)))
	for index in range(PREPARED_CACHE_CAPACITY - 1, previous.size()):
		DirAccess.remove_absolute(folder.path_join(previous[index]))


func _resolve_placement_parent(studio: Node) -> Node3D:
	if is_instance_valid(target_parent_override) and target_parent_override is Node3D:
		return target_parent_override as Node3D
	if is_instance_valid(studio) and studio.get("placement_parent") is Node3D:
		return studio.get("placement_parent") as Node3D
	return studio as Node3D if is_instance_valid(studio) and studio is Node3D else null


func validate_place_data(json: Dictionary, indexed_rows: bool = false) -> String:
	var instances_variant: Variant = json.get("instances", null)
	if not (instances_variant is Dictionary):
		return "the place has no instance dictionary"
	var instances: Dictionary = instances_variant
	if instances.is_empty():
		return "the place contains no instances"
	var hierarchy_variant: Variant = json.get("hierarchy", null)
	if not (hierarchy_variant is Array):
		return "the place has no hierarchy array"
	if instances.has("-1") or instances.has(""):
		return "the place uses a reserved instance referent"
	if not indexed_rows:
		for ref_id_variant in instances:
			var instance_variant: Variant = instances[ref_id_variant]
			if not (instance_variant is Dictionary):
				return "instance %s is not an object" % str(ref_id_variant)
			var instance_data: Dictionary = instance_variant
			if not instance_data.get("class") is String or str(instance_data["class"]).strip_edges().is_empty():
				return "instance %s has no class" % str(ref_id_variant)
			var properties_variant: Variant = instance_data.get("properties", {})
			if not (properties_variant is Dictionary):
				return "instance %s has invalid properties" % str(ref_id_variant)
	var seen_children: Dictionary = {}
	for edge_variant in hierarchy_variant:
		if not (edge_variant is Dictionary):
			return "the hierarchy contains a malformed edge"
		var edge: Dictionary = edge_variant
		var child_ref := _normalize_ref_id(edge.get("child", ""))
		var parent_ref := _normalize_ref_id(edge.get("parent", "-1"))
		if child_ref.is_empty() or not instances.has(child_ref):
			return "the hierarchy refers to a missing child instance"
		if parent_ref.is_empty():
			parent_ref = "-1"
		if parent_ref != "-1" and not instances.has(parent_ref):
			return "instance %s has a missing parent %s" % [child_ref, parent_ref]
		if seen_children.has(child_ref):
			return "instance %s has multiple hierarchy parents" % child_ref
		seen_children[child_ref] = parent_ref
	# Both V2 encodings give roots an explicit -1 parent. An omitted edge
	# here would detach a valid object during installation, after map clear.
	if seen_children.size() != instances.size() and (indexed_rows or json.get("format") in ["binary", "xml"]):
		return "incomplete hierarchy: %d instances, %d parents" % [instances.size(), seen_children.size()]
	# Parent pointers form a forest. Reuse this private table as a three-state
	# walk (String = new, null = visiting, true = complete), not a depth cap.
	var path: Array[String] = []
	for start in seen_children:
		if not seen_children[start] is String:
			continue
		var cursor := str(start)
		while seen_children.get(cursor) is String:
			path.append(cursor)
			var next: String = seen_children[cursor]
			seen_children[cursor] = null
			cursor = next
		if seen_children.has(cursor) and seen_children[cursor] == null:
			return "hierarchy cycle at instance %s" % cursor
		for id in path:
			seen_children[id] = true
		path.clear()
	return ""



func _count_non_finite_instance_properties(instances: Dictionary) -> int:
	var count := 0
	for ref_id_variant in instances.keys():
		var instance_variant: Variant = instances[ref_id_variant]
		if not (instance_variant is Dictionary):
			continue
		var instance_data: Dictionary = instance_variant
		var props_variant: Variant = instance_data.get("properties", {})
		if props_variant is Dictionary:
			count += _count_non_finite_markers(props_variant)
	return count


static func _count_non_finite_markers(value: Variant) -> int:
	var count := 0
	if value is Dictionary:
		var dictionary_value: Dictionary = value
		if dictionary_value.has(NON_FINITE_MARKER_KEY):
			return 1
		for key in dictionary_value:
			count += _count_non_finite_markers(dictionary_value[key])
	elif value is Array:
		for child in value:
			count += _count_non_finite_markers(child)
	return count


static func _runtime_safe_import_value(value: Variant) -> Variant:
	if not _has_non_finite_marker(value):
		return value
	return _replace_non_finite_markers(value.duplicate(true))


static func _has_non_finite_marker(value: Variant) -> bool:
	if value is Dictionary:
		var dictionary_value: Dictionary = value
		if dictionary_value.has(NON_FINITE_MARKER_KEY):
			return true
		for key in dictionary_value:
			if _has_non_finite_marker(dictionary_value[key]):
				return true
	if value is Array:
		for child in value:
			if _has_non_finite_marker(child):
				return true
	return false


static func _replace_non_finite_markers(value: Variant) -> Variant:
	if value is Dictionary:
		var dictionary_value: Dictionary = value
		if dictionary_value.has(NON_FINITE_MARKER_KEY):
			return 0.0
		for key in dictionary_value.keys():
			dictionary_value[key] = _replace_non_finite_markers(dictionary_value[key])
		return dictionary_value
	if value is Array:
		var array_value: Array = value
		for index in range(array_value.size()):
			array_value[index] = _replace_non_finite_markers(array_value[index])
		return array_value
	return value


func _sum_dictionary_values(values: Dictionary) -> int:
	var total := 0
	for key in values:
		total += int(values[key])
	return total


func _thread_convert_file(source_path: String, output_path: String, progress_path: String = "",
		wire: String = "", skip_fetch: bool = false) -> Dictionary:
	var bridge := _Converter.new()
	bridge.local_row_mode = wire
	bridge.skip_asset_fetch = skip_fetch
	var conv_err: int = bridge.convert_file(source_path, output_path, true, progress_path)
	return {"error": conv_err, "last_error": bridge.last_error, "converter_backend": bridge.last_backend,
		"inline_limit": bridge.last_inline_limit, "row_retried": skip_fetch}


func _thread_load_studio_rows(json_path: String, index_rows: bool = false, allow_blob_rows: bool = false,
		buffered_scan: bool = false) -> Dictionary:
	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "cannot open intermediate data: %s" % json_path}
	if allow_blob_rows and (file.get_length() > MAX_PREPARED_JSON_BYTES or not StudioRows.BlobPool.valid_lines(file)):
		return {"ok": false, "error": "V2 shared rows exceed the file or line safety limit"}
	var header: Variant = StudioRows.parse_json(file.get_line())
	if not header is Dictionary or not header.get("place") is Dictionary:
		return {"ok": false, "error": "invalid V2 intermediate header"}
	var blobs: StudioRows.BlobPool
	if allow_blob_rows and header.get("schema") == StudioRows.BlobPool.SCHEMA and header.get("blob_codec") == StudioRows.BlobPool.CODEC:
		blobs = StudioRows.BlobPool.new()
	elif header.get("schema") != "bobux.rbxl_rows.v1" or not header.get("blob_codec") in [null, ""]:
		return {"ok": false, "error": "unsupported V2 intermediate schema or codec"}
	var instances := {}
	var hierarchy := []
	var defaults := {}
	var archive := StudioRows.new() if index_rows else null
	var reader: StudioRows.RowBuffer
	if buffered_scan and archive != null and blobs != null:
		reader = StudioRows.RowBuffer.new(file)
	var row_number := 1
	var length := file.get_length()
	while (reader.position if reader != null else file.get_position()) < length:
		row_number += 1
		var offset := reader.position if reader != null else file.get_position()
		var line := reader.next_line(file) if reader != null else file.get_line()
		var row: Variant = StudioRows.parse_json(line)
		if blobs != null and row is Array and not row.is_empty():
			if row[0] == "blob":
				if not blobs.append(row):
					return {"ok": false, "error": "invalid V2 shared payload %d" % row_number}
				continue
			if row[0] in ["instance_blobs", "instance_full_blobs"] and not blobs.expand(row, true):
				return {"ok": false, "error": "invalid V2 shared binding %d" % row_number}
		if not row is Array or not _read_studio_row(row, instances, hierarchy, defaults, archive, offset):
			return {"ok": false, "error": "invalid V2 intermediate record %d" % row_number}
		if archive != null and row[0] in ["instance", "instance_full"]:
			if reader != null:
				reader.remember(offset)
			if NON_FINITE_MARKER_KEY in line:
				archive.non_finite_count += _count_non_finite_markers(row[3])
	if reader != null:
		reader.finish()
	if instances.size() != int(header.get("instance_count", -1)) or hierarchy.size() != int(header.get("edge_count", -1)):
		return {"ok": false, "error": "incomplete V2 intermediate data"}
	var place: Dictionary = header.place
	place["instances"] = instances
	place["hierarchy"] = hierarchy
	var validation_error := validate_place_data(place, archive != null)
	if not validation_error.is_empty():
		return {"ok": false, "error": "V2 preflight: %s" % validation_error}
	var result := {"ok": true, "json": place}
	if archive != null:
		archive.file = file
		archive.defaults = defaults
		archive.blob_pool = blobs
		archive.row_buffer = reader
		result["rows"] = archive
	return result


static func _read_studio_row(row: Array, instances: Dictionary, hierarchy: Array, defaults: Dictionary,
		archive: StudioRows = null, row_offset: int = 0) -> bool:
	match row.front() if not row.is_empty() else "":
		"defaults":
			if row.size() != 3 or not row[1] is String or not row[2] is Dictionary or defaults.has(row[1]):
				return false
			for value in row[2].values():
				if value is Dictionary or value is Array:
					return false
			defaults[row[1]] = row[2]
		"instance", "instance_full":
			if row.size() != 4 or not row[1] is String or not row[2] is String or not row[3] is Dictionary or instances.has(row[1]):
				return false
			if row[2].strip_edges().is_empty():
				return false
			if row[0] == "instance" and not defaults.has(row[2]):
				return false
			if archive == null:
				instances[row[1]] = {"class": row[2], "properties": StudioRows.properties_from_row(row, defaults)}
			else:
				var record := [row[2], row_offset]
				var name: Variant = null
				if row[3].has("Name"):
					name = row[3]["Name"]
				elif row[0] == "instance" and defaults[row[2]].has("Name"):
					name = defaults[row[2]]["Name"]
				else:
					name = _prop_static(StudioRows.properties_from_row(row, defaults), "Name", &"missing")
				if not name is StringName:
					record.append(_runtime_safe_import_value(name))
				instances[row[1]] = record
		"edge":
			if row.size() != 2 or not row[1] is Dictionary:
				return false
			if archive == null:
				hierarchy.append(row[1])
			else:
				hierarchy.append({
					"child": _normalize_ref_id(row[1].get("child", "")),
					"parent": _normalize_ref_id(row[1].get("parent", "")),
				})
		_:
			return false
	return true


func _unique_intermediate_json_path(cache_dir: String, source_path: String) -> String:
	# Multiple editor/test processes may import the same file concurrently.
	# A filename-only key allowed one converter to truncate another job's JSON.
	# Keep the intermediate name short even for long, Unicode picker paths.
	var base_name := source_path.sha256_text().left(12)
	var token := "%d_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec(), get_instance_id()]
	return cache_dir.path_join("%s.%s.intermediate.json" % [base_name, token])


func _run_threaded(callable: Callable, studio: Node, message: String, progress_path: String = "") -> Variant:
	var thread := Thread.new()
	var start_err := thread.start(callable)
	if start_err != OK:
		return {"ok": false, "error": "cannot start worker thread", "code": start_err}
	var pulse := 0
	var next_progress_msec := 0
	while thread.is_alive():
		var now := Time.get_ticks_msec()
		if now >= next_progress_msec:
			pulse += 1
			var progress: Variant = null
			if not progress_path.is_empty() and FileAccess.file_exists(progress_path):
				progress = JSON.parse_string(FileAccess.get_file_as_string(progress_path))
			if progress is Array and progress.size() == 3:
				import_progress.emit(int(progress[1]), int(progress[2]), str(progress[0]))
			else:
				import_progress.emit(0, 1, "%s%s" % [message, ".".repeat(pulse % 4)])
			next_progress_msec = now + 200
		await _process_frame_signal(studio)
	return thread.wait_to_finish()


func _process_frame_signal(studio: Node) -> Signal:
	if is_instance_valid(studio) and studio.is_inside_tree():
		return studio.get_tree().process_frame
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		return tree.process_frame
	return RenderingServer.frame_post_draw


func import_json(json: Dictionary, placement_parent: Node3D, studio: Node) -> Dictionary:
	_asset_lookup_roots = StudioCache.read_roots()
	_runtime_objects.clear()
	_sound_assets.clear()
	_runtime_warnings.clear()
	_material_cache.clear()
	_runtime_preview_nodes_created = 0
	_texture_preview_nodes_created = 0
	_runtime_preview_nodes_skipped = 0
	_mesh_proxy_nodes_improved = 0
	_exact_mesh_nodes_applied = 0
	_standard_mesh_nodes_applied = 0
	_csg_fallback_nodes_preserved = 0
	_terrain_status_counts.clear()
	_asset_paths.begin()
	_mesh_asset_cache.clear()
	_embedded_hull_cache.clear()
	_double_sided_part_materials.clear()
	_unknown_class_counts.clear()
	_non_finite_marker_count = 0

	var instances: Dictionary = json.get("instances", {})
	var hierarchy: Array = json.get("hierarchy", [])
	var parent_map := _build_parent_map(hierarchy)
	var import_scope := _build_import_scope(instances, _build_children_map(hierarchy))
	var roblox_manifest := _build_roblox_place_manifest(json, instances, hierarchy, parent_map, true, import_scope.children_map)
	_non_finite_marker_count = _count_non_finite_instance_properties(instances)
	if is_instance_valid(placement_parent):
		placement_parent.set_meta("roblox_stud_scale", scale_factor)
	if is_instance_valid(studio):
		# The manifest can contain tens of thousands of immutable entries. A deep
		# copy here multiplied peak memory before Studio had created the first part.
		studio.set_meta("roblox_place_manifest", roblox_manifest.duplicate(false))

	if replace_existing:
		_clear_existing_editor_content(placement_parent, studio)

	var part_refs: Array[String] = []
	for ref_id in instances:
		if _is_part_class(_instance_class(instances[ref_id])) and _should_import_world_ref(str(ref_id), import_scope):
			part_refs.append(str(ref_id))

	var block_map: Dictionary = {}
	var part_count := 0
	var errors := 0
	var done := 0
	for ref_id in part_refs:
		var inst: Dictionary = instances[ref_id]
		var block := _spawn_part_block(ref_id, str(inst.get("class", "")), inst.get("properties", {}), placement_parent, studio)
		if block != null:
			block_map[ref_id] = block
			part_count += 1
		else:
			errors += 1
		done += 1
		import_progress.emit(done, part_refs.size(), str(inst.get("class", "")))

	var meta_count := 0
	var skipped := 0
	var skipped_classes: Dictionary = {}
	var part_fallbacks_handled := 0
	var part_fallbacks_skipped := 0
	for ref_id in instances:
		if block_map.has(str(ref_id)):
			continue
		var inst: Dictionary = instances[ref_id]
		var roblox_class := str(inst.get("class", ""))
		if _is_part_class(roblox_class) and not _should_import_world_ref(str(ref_id), import_scope):
			continue
		var props: Dictionary = inst.get("properties", {})
		var meta_handled := _spawn_meta_instance(str(ref_id), roblox_class, props, placement_parent, studio, parent_map, block_map, instances, import_scope)
		if meta_handled:
			meta_count += 1
			if _is_part_class(roblox_class):
				part_fallbacks_handled += 1
		elif not _is_structural_class(roblox_class):
			skipped += 1
			skipped_classes[roblox_class] = int(skipped_classes.get(roblox_class, 0)) + 1
			if _is_part_class(roblox_class):
				part_fallbacks_skipped += 1

	if not defer_studio_explorer_refresh and studio.has_method("_refresh_explorer"):
		studio._refresh_explorer()
	if studio.has_method("_clear_selection"):
		studio._clear_selection()
	if not defer_studio_history_commit and studio.has_method("_commit_editor_history"):
		studio._commit_editor_history("Import RBXL")
	if studio.has_method("_refresh_music_source_ui"):
		studio._refresh_music_source_ui()

	var warnings: Array = []
	var json_warnings: Variant = json.get("warnings", [])
	if json_warnings is Array:
		warnings = (json_warnings as Array).duplicate()
	if errors > 0:
		warnings.append("%d Roblox part(s) could not be created as world nodes; inspect the import report." % errors)
	if skipped > 0:
		warnings.append("%d instance(s) could not be represented; per-class counts are in skipped_classes." % skipped)
	for warning in _runtime_warnings:
		warnings.append(warning)
	var blocked_count := int(roblox_manifest.get("blocked_asset_count", 0))
	if blocked_count > 0:
		warnings.append("%d unsupported or local asset reference(s) kept as metadata only. See blocked_asset_fields." % blocked_count)
	if _runtime_preview_nodes_skipped > 0:
		warnings.append("%d runtime preview node(s) were preserved as metadata only to keep the editor responsive." % _runtime_preview_nodes_skipped)
	if _exact_mesh_nodes_applied > 0:
		warnings.append("%d imported Roblox mesh asset(s) were applied exactly from cached .mesh data." % _exact_mesh_nodes_applied)
	if _standard_mesh_nodes_applied > 0:
		warnings.append("%d Roblox standard mesh child node(s) were materialized procedurally." % _standard_mesh_nodes_applied)
	if _mesh_proxy_nodes_improved > 0:
		warnings.append("%d Roblox mesh asset(s) were unavailable and used fallback geometry." % _mesh_proxy_nodes_improved)
	if _csg_fallback_nodes_preserved > 0:
		warnings.append("%d Roblox CSG operation(s) kept exact AssetId metadata and received editable fallback bodies." % _csg_fallback_nodes_preserved)
	if _non_finite_marker_count > 0:
		warnings.append("%d non-finite numeric value(s) remain in source metadata and are read as 0 in runtime previews." % _non_finite_marker_count)
	var unknown_class_instance_count := _sum_dictionary_values(_unknown_class_counts)
	if unknown_class_instance_count > 0:
		warnings.append("%d instance(s) across %d unimplemented Roblox class(es) were kept as metadata-only objects." % [unknown_class_instance_count, _unknown_class_counts.size()])
	var import_coverage := _build_import_coverage_report(instances, import_scope, part_refs, part_count, errors, meta_count, skipped, part_fallbacks_handled, part_fallbacks_skipped)
	if not bool(import_coverage.get("complete", false)):
		warnings.append("Import coverage accounting mismatch: %d source instance(s), %d classified; part balance %d, non-part balance %d." % [
			int(import_coverage.get("source_instances", 0)),
			int(import_coverage.get("classified_instances", 0)),
			int(import_coverage.get("part_outcome_balance", 0)),
			int(import_coverage.get("non_part_balance", 0)),
		])

	var report := {
		"ok": true,
		"parts": part_count,
		"runtime_objects": _runtime_objects.size(),
		"sounds": _sound_assets.size(),
		"nodes": part_count + meta_count,
		"skipped": skipped,
		"skipped_classes": skipped_classes,
		"importer_backend": "experimental_v2",
		"terrain_status_counts": _terrain_status_counts.duplicate(),
		"unknown_classes": _unknown_class_counts.duplicate(true),
		"unknown_class_instances": unknown_class_instance_count,
		"non_finite_values": _non_finite_marker_count,
		"errors": errors,
		"total_instances": instances.size(),
		"coverage_complete": bool(import_coverage.get("complete", false)),
		"import_coverage": import_coverage,
		"hidden_parts": int(import_scope.get("hidden_part_count", 0)),
		"workspace_parts": int(import_scope.get("world_part_count", part_count)),
		"workspace_filter": bool(import_scope.get("use_workspace_filter", false)),
		"workspace_ref_count": int((import_scope.get("workspace_refs", []) as Array).size()) if import_scope.get("workspace_refs", []) is Array else 0,
		"world_ref_count": int((import_scope.get("world_refs", {}) as Dictionary).size()) if import_scope.get("world_refs", {}) is Dictionary else 0,
		"asset_refs": int((roblox_manifest.get("assets", []) as Array).size()) if roblox_manifest.get("assets", []) is Array else 0,
		"script_refs": int((roblox_manifest.get("scripts", []) as Array).size()) if roblox_manifest.get("scripts", []) is Array else 0,
		"constraint_refs": int((roblox_manifest.get("constraints", []) as Array).size()) if roblox_manifest.get("constraints", []) is Array else 0,
		"tool_refs": int((roblox_manifest.get("tools", []) as Array).size()) if roblox_manifest.get("tools", []) is Array else 0,
		"gui_refs": int((roblox_manifest.get("gui", []) as Array).size()) if roblox_manifest.get("gui", []) is Array else 0,
		"storage_libraries": int((roblox_manifest.get("storage_libraries", []) as Array).size()) if roblox_manifest.get("storage_libraries", []) is Array else 0,
		"preview_nodes": _runtime_preview_nodes_created,
		"preview_skipped": _runtime_preview_nodes_skipped,
		"warnings": warnings,
	}
	report.merge(_sound_availability(roblox_manifest))
	report["blocked_asset_count"] = blocked_count
	report["asset_path_cache"] = _asset_paths.end()
	import_finished.emit(report)
	print("[RBXL Runtime] Imported %d parts, %d runtime objects, %d sound asset(s). Skipped %d, errors %d." %
		[part_count, _runtime_objects.size(), _sound_assets.size(), skipped, errors])
	return report


func import_json_async(json: Dictionary, placement_parent: Node3D, studio: Node, rows: StudioRows = null) -> Dictionary:
	var profile := OS.get_cmdline_user_args().has("--profile-playtest")
	var started := Time.get_ticks_msec()
	var initial_frame := Engine.get_process_frames()
	_asset_lookup_roots = StudioCache.read_roots()
	_runtime_objects.clear()
	_sound_assets.clear()
	_runtime_warnings.clear()
	_material_cache.clear()
	_runtime_preview_nodes_created = 0
	_texture_preview_nodes_created = 0
	_runtime_preview_nodes_skipped = 0
	_mesh_proxy_nodes_improved = 0
	_exact_mesh_nodes_applied = 0
	_standard_mesh_nodes_applied = 0
	_csg_fallback_nodes_preserved = 0
	_terrain_status_counts.clear()
	_asset_paths.begin()
	_mesh_asset_cache.clear()
	_embedded_hull_cache.clear()
	_double_sided_part_materials.clear()
	_unknown_class_counts.clear()
	_non_finite_marker_count = 0

	var instances: Dictionary = json.get("instances", {})
	var prepared: Variant = await _run_threaded(_prepare_scene_plan.bind(json, rows), studio, "V2: building manifest")
	var plan: Dictionary = prepared if prepared is Dictionary and prepared.has("manifest") else _prepare_scene_plan(json, rows)
	var parent_map: Dictionary = plan.parent_map
	var import_scope: Dictionary = plan.scope
	var roblox_manifest: Dictionary = plan.manifest
	var property_store: DeferredProperties = plan.get("property_store")
	var workspace_store: Resource = rows if store_part_properties_on_disk and rows != null else property_store
	_non_finite_marker_count = int(plan.non_finite_count)
	_resolve_manifest_gui_image_paths(roblox_manifest.gui)
	if profile:
		print("[rbxl-v2] manifest_ms=", Time.get_ticks_msec() - started, " editor_frames=", Engine.get_process_frames() - initial_frame)
	if is_instance_valid(placement_parent):
		placement_parent.set_meta("roblox_stud_scale", scale_factor)
	if is_instance_valid(studio):
		studio.set_meta("roblox_place_manifest", roblox_manifest.duplicate(false))

	if replace_existing:
		_clear_existing_editor_content(placement_parent, studio)
		await _process_frame_signal(studio)

	var part_refs: Array[String] = []
	for ref_id in instances:
		if _is_part_class(_instance_class(instances[ref_id])) and _should_import_world_ref(str(ref_id), import_scope):
			part_refs.append(str(ref_id))

	var block_map: Dictionary = {}
	var part_count := 0
	var errors := 0
	var done := 0
	var batch_size: int = maxi(parts_per_frame, 1)
	var part_usec := 0
	var part_started := Time.get_ticks_msec()
	for ref_id in part_refs:
		var inst: Variant = instances[ref_id]
		var step_started := Time.get_ticks_usec() if profile else 0
		var props: Dictionary = inst.get("properties", {}) if rows == null else rows.read_properties(inst)
		var row_offset := int(inst[StudioRows.OFFSET_FIELD]) if rows != null else -1
		var block := _spawn_part_block(ref_id, _instance_class(inst), props, placement_parent, studio, workspace_store, row_offset)
		if profile: part_usec += Time.get_ticks_usec() - step_started
		if block != null:
			block_map[ref_id] = block
			part_count += 1
		else:
			errors += 1
		done += 1
		if profile and done % 8192 == 0:
			print("[rbxl-v2] parts_done=", done, " host_free_mib=", int(OS.get_memory_info().get("free", -1)) >> 20)
		if done % batch_size == 0:
			import_progress.emit(done, part_refs.size(), "Parts")
			await _process_frame_signal(studio)
	if done % batch_size != 0:
		import_progress.emit(done, part_refs.size(), "Parts")
	if profile:
		print("[rbxl-v2] part_elapsed_ms=", Time.get_ticks_msec() - part_started, " part_work_ms=", part_usec / 1000.0, " count=", part_count)

	var meta_count := 0
	var skipped := 0
	var skipped_classes: Dictionary = {}
	var part_fallbacks_handled := 0
	var part_fallbacks_skipped := 0
	var meta_done := 0
	var meta_batch_size: int = maxi(meta_per_frame, 1)
	var meta_started := Time.get_ticks_msec()
	for ref_id in instances:
		if block_map.has(str(ref_id)):
			continue
		var inst: Variant = instances[ref_id]
		var roblox_class := _instance_class(inst)
		if _is_part_class(roblox_class) and not _should_import_world_ref(str(ref_id), import_scope):
			continue
		var props: Dictionary = inst.get("properties", {}) if rows == null else {}
		var meta_handled := _spawn_meta_instance(str(ref_id), roblox_class, props, placement_parent, studio, parent_map, block_map, instances, import_scope, rows)
		if meta_handled:
			meta_count += 1
			if _is_part_class(roblox_class):
				part_fallbacks_handled += 1
		elif not _is_structural_class(roblox_class):
			skipped += 1
			skipped_classes[roblox_class] = int(skipped_classes.get(roblox_class, 0)) + 1
			if _is_part_class(roblox_class):
				part_fallbacks_skipped += 1
		meta_done += 1
		if meta_done % meta_batch_size == 0:
			import_progress.emit(0, 1, "Importing metadata")
			await _process_frame_signal(studio)
	if profile:
		print("[rbxl-v2] metadata_ms=", Time.get_ticks_msec() - meta_started, " visited=", meta_done)
	if property_store != null and not property_store.finish():
		return _fail("Could not write imported part properties to disk.")
	if profile and property_store != null:
		print("[rbxl-v2] property_archive_bytes=", property_store.byte_count())

	if not defer_studio_explorer_refresh and studio.has_method("_refresh_explorer"):
		studio._refresh_explorer()
	if studio.has_method("_clear_selection"):
		studio._clear_selection()
	if not defer_studio_history_commit and studio.has_method("_commit_editor_history"):
		studio._commit_editor_history("Import RBXL")
	if studio.has_method("_refresh_music_source_ui"):
		studio._refresh_music_source_ui()

	var warnings: Array = []
	var json_warnings: Variant = json.get("warnings", [])
	if json_warnings is Array:
		warnings = (json_warnings as Array).duplicate()
	if errors > 0:
		warnings.append("%d Roblox part(s) could not be created as world nodes; inspect the import report." % errors)
	if skipped > 0:
		warnings.append("%d instance(s) could not be represented; per-class counts are in skipped_classes." % skipped)
	for warning in _runtime_warnings:
		warnings.append(warning)
	var blocked_count := int(roblox_manifest.get("blocked_asset_count", 0))
	if blocked_count > 0:
		warnings.append("%d unsupported or local asset reference(s) kept as metadata only. See blocked_asset_fields." % blocked_count)
	if _runtime_preview_nodes_skipped > 0:
		warnings.append("%d runtime preview node(s) were preserved as metadata only to keep the editor responsive." % _runtime_preview_nodes_skipped)
	if _exact_mesh_nodes_applied > 0:
		warnings.append("%d imported Roblox mesh asset(s) were applied exactly from cached .mesh data." % _exact_mesh_nodes_applied)
	if _standard_mesh_nodes_applied > 0:
		warnings.append("%d Roblox standard mesh child node(s) were materialized procedurally." % _standard_mesh_nodes_applied)
	if _mesh_proxy_nodes_improved > 0:
		warnings.append("%d Roblox mesh asset(s) were unavailable and used fallback geometry." % _mesh_proxy_nodes_improved)
	if _csg_fallback_nodes_preserved > 0:
		warnings.append("%d Roblox CSG operation(s) kept exact AssetId metadata and received editable fallback bodies." % _csg_fallback_nodes_preserved)
	if _non_finite_marker_count > 0:
		warnings.append("%d non-finite numeric value(s) remain in source metadata and are read as 0 in runtime previews." % _non_finite_marker_count)
	var unknown_class_instance_count := _sum_dictionary_values(_unknown_class_counts)
	if unknown_class_instance_count > 0:
		warnings.append("%d instance(s) across %d unimplemented Roblox class(es) were kept as metadata-only objects." % [unknown_class_instance_count, _unknown_class_counts.size()])
	var import_coverage := _build_import_coverage_report(instances, import_scope, part_refs, part_count, errors, meta_count, skipped, part_fallbacks_handled, part_fallbacks_skipped)
	if not bool(import_coverage.get("complete", false)):
		warnings.append("Import coverage accounting mismatch: %d source instance(s), %d classified; part balance %d, non-part balance %d." % [
			int(import_coverage.get("source_instances", 0)),
			int(import_coverage.get("classified_instances", 0)),
			int(import_coverage.get("part_outcome_balance", 0)),
			int(import_coverage.get("non_part_balance", 0)),
		])

	var report := {
		"ok": true,
		"parts": part_count,
		"runtime_objects": _runtime_objects.size(),
		"sounds": _sound_assets.size(),
		"nodes": part_count + meta_count,
		"skipped": skipped,
		"skipped_classes": skipped_classes,
		"importer_backend": "experimental_v2",
		"terrain_status_counts": _terrain_status_counts.duplicate(),
		"unknown_classes": _unknown_class_counts.duplicate(true),
		"unknown_class_instances": unknown_class_instance_count,
		"non_finite_values": _non_finite_marker_count,
		"errors": errors,
		"total_instances": instances.size(),
		"coverage_complete": bool(import_coverage.get("complete", false)),
		"import_coverage": import_coverage,
		"hidden_parts": int(import_scope.get("hidden_part_count", 0)),
		"workspace_parts": int(import_scope.get("world_part_count", part_count)),
		"workspace_filter": bool(import_scope.get("use_workspace_filter", false)),
		"workspace_ref_count": int((import_scope.get("workspace_refs", []) as Array).size()) if import_scope.get("workspace_refs", []) is Array else 0,
		"world_ref_count": int((import_scope.get("world_refs", {}) as Dictionary).size()) if import_scope.get("world_refs", {}) is Dictionary else 0,
		"asset_refs": int((roblox_manifest.get("assets", []) as Array).size()) if roblox_manifest.get("assets", []) is Array else 0,
		"script_refs": int((roblox_manifest.get("scripts", []) as Array).size()) if roblox_manifest.get("scripts", []) is Array else 0,
		"constraint_refs": int((roblox_manifest.get("constraints", []) as Array).size()) if roblox_manifest.get("constraints", []) is Array else 0,
		"tool_refs": int((roblox_manifest.get("tools", []) as Array).size()) if roblox_manifest.get("tools", []) is Array else 0,
		"gui_refs": int((roblox_manifest.get("gui", []) as Array).size()) if roblox_manifest.get("gui", []) is Array else 0,
		"storage_libraries": int((roblox_manifest.get("storage_libraries", []) as Array).size()) if roblox_manifest.get("storage_libraries", []) is Array else 0,
		"preview_nodes": _runtime_preview_nodes_created,
		"preview_skipped": _runtime_preview_nodes_skipped,
		"warnings": warnings,
	}
	report.merge(_sound_availability(roblox_manifest))
	report["blocked_asset_count"] = blocked_count
	report["asset_path_cache"] = _asset_paths.end()
	import_finished.emit(report)
	print("[RBXL Runtime] Imported %d parts, %d runtime objects, %d sound asset(s). Skipped %d, errors %d." %
		[part_count, _runtime_objects.size(), _sound_assets.size(), skipped, errors])
	return report


func _prepare_scene_plan(json: Dictionary, rows: StudioRows = null) -> Dictionary:
	var instances: Dictionary = json.get("instances", {})
	var hierarchy: Array = json.get("hierarchy", [])
	var parent_map := _build_parent_map(hierarchy)
	var children_map := _build_children_map(hierarchy)
	var property_store: DeferredProperties
	if store_part_properties_on_disk and rows == null:
		property_store = DeferredProperties.new()
		if not property_store.open_new("user://cache/rbxl_properties"):
			property_store = null
	var non_finite_count := _count_non_finite_instance_properties(instances) if rows == null else rows.non_finite_count
	return {
		"parent_map": parent_map,
		"scope": _build_import_scope(instances, children_map),
		"manifest": _build_roblox_place_manifest(json, instances, hierarchy, parent_map, false, children_map, rows, property_store),
		"non_finite_count": non_finite_count,
		"property_store": property_store,
	}


func _fail(reason: String, extra: Dictionary = {}) -> Dictionary:
	_asset_paths.end()
	push_error("[RBXL Runtime] " + reason)
	import_failed.emit(reason)
	var report := {"ok": false, "error": reason}
	for key in extra:
		report[key] = extra[key]
	return report


func _build_import_coverage_report(instances: Dictionary, import_scope: Dictionary, part_refs: Array[String],
		parts_created: int, part_errors: int, metadata_handled: int, metadata_skipped: int,
		part_fallbacks_handled: int, part_fallbacks_skipped: int) -> Dictionary:
	var source_instances := instances.size()
	var part_candidates := part_refs.size()
	var total_part_instances := int(import_scope.get("total_part_count", part_candidates))
	var workspace_filtered_parts := maxi(total_part_instances - part_candidates, 0)
	var non_part_instances := maxi(source_instances - total_part_instances, 0)
	var non_parts_classified := metadata_handled + metadata_skipped - part_fallbacks_handled - part_fallbacks_skipped
	var classified_instances := part_candidates + workspace_filtered_parts + non_parts_classified
	var balance := source_instances - classified_instances
	var part_outcome_balance := part_candidates - parts_created - part_errors
	var non_part_balance := non_part_instances - non_parts_classified
	var coverage_complete := balance == 0 and part_outcome_balance == 0 and non_part_balance == 0
	return {
		"complete": coverage_complete,
		"source_instances": source_instances,
		"classified_instances": classified_instances,
		"unclassified_instances": maxi(balance, 0),
		"overclassified_instances": maxi(-balance, 0),
		"balance": balance,
		"part_candidates": part_candidates,
		"parts_created": parts_created,
		"part_errors": part_errors,
		"part_outcome_balance": part_outcome_balance,
		"part_fallbacks_handled": part_fallbacks_handled,
		"part_fallbacks_skipped": part_fallbacks_skipped,
		"workspace_filtered_parts": workspace_filtered_parts,
		"non_part_instances": non_part_instances,
		"metadata_handled": metadata_handled,
		"metadata_skipped": metadata_skipped,
		"non_part_balance": non_part_balance,
	}


func _clear_existing_editor_content(placement_parent: Node3D, studio: Node) -> void:
	if studio.has_method("_get_editor_parts"):
		for block in studio._get_editor_parts():
			if is_instance_valid(block):
				block.queue_free()
	for child in placement_parent.get_children():
		if child.is_in_group(RUNTIME_OBJECT_GROUP):
			child.queue_free()


func _build_parent_map(hierarchy: Array) -> Dictionary:
	var parent_map := {}
	for edge_variant in hierarchy:
		if not (edge_variant is Dictionary):
			continue
		var edge: Dictionary = edge_variant
		var child_id := _normalize_ref_id(edge.get("child", ""))
		if child_id.is_empty():
			continue
		parent_map[child_id] = _normalize_ref_id(edge.get("parent", ""))
	return parent_map


func _build_children_map(hierarchy: Array) -> Dictionary:
	var children_map := {}
	for edge_variant in hierarchy:
		if not (edge_variant is Dictionary):
			continue
		var edge: Dictionary = edge_variant
		var child_id := _normalize_ref_id(edge.get("child", ""))
		var parent_id := _normalize_ref_id(edge.get("parent", ""))
		if child_id.is_empty():
			continue
		if not children_map.has(parent_id):
			children_map[parent_id] = []
		(children_map[parent_id] as Array).append(child_id)
	return children_map


static func _normalize_ref_id(value: Variant) -> String:
	var text := str(value).strip_edges()
	if text.ends_with(".0") and text.is_valid_float():
		return str(int(round(text.to_float())))
	return text


func _build_import_scope(instances: Dictionary, children_map: Dictionary) -> Dictionary:
	var workspace_refs: Array[String] = []
	for ref_id_variant in instances:
		var ref_id := str(ref_id_variant)
		var inst: Variant = instances[ref_id]
		var roblox_class := _instance_class(inst)
		if roblox_class == "Workspace":
			workspace_refs.append(ref_id)

	var world_refs: Dictionary = {}
	for workspace_ref in workspace_refs:
		_collect_descendant_refs(workspace_ref, children_map, world_refs)

	var total_part_count := 0
	var world_part_count := 0
	for ref_id_variant in instances:
		var ref_id := str(ref_id_variant)
		if not _is_part_class(_instance_class(instances[ref_id])):
			continue
		total_part_count += 1
		if world_refs.has(ref_id):
			world_part_count += 1

	# An empty Workspace is valid (e.g. spawn everything at runtime). Never
	# confuse a named folder or a hidden storage template with scene geometry.
	var use_workspace_filter := not workspace_refs.is_empty()
	return {
		"use_workspace_filter": use_workspace_filter,
		"workspace_refs": workspace_refs,
		"world_refs": world_refs,
		"world_part_count": world_part_count if use_workspace_filter else total_part_count,
		"total_part_count": total_part_count,
		"hidden_part_count": maxi(total_part_count - world_part_count, 0) if use_workspace_filter else 0,
		"children_map": children_map,
	}


func _collect_descendant_refs(root_ref: String, children_map: Dictionary, out_refs: Dictionary) -> void:
	var stack: Array[String] = [root_ref]
	var guard := 0
	while not stack.is_empty() and guard < 1000000:
		var ref_id: String = stack.pop_back()
		if out_refs.has(ref_id):
			guard += 1
			continue
		out_refs[ref_id] = true
		var children: Array = children_map.get(ref_id, [])
		for child_variant in children:
			stack.append(str(child_variant))
		guard += 1


func _should_import_world_ref(ref_id: String, import_scope: Dictionary) -> bool:
	if not bool(import_scope.get("use_workspace_filter", false)):
		return true
	var world_refs: Dictionary = import_scope.get("world_refs", {})
	return world_refs.has(ref_id)


func _build_roblox_place_manifest(json: Dictionary, instances: Dictionary, hierarchy: Array, parent_map: Dictionary,
		resolve_gui_paths: bool = true, children_map: Dictionary = {}, rows: StudioRows = null,
		property_store: DeferredProperties = null) -> Dictionary:
	var class_counts: Dictionary = {}
	var services: Array[Dictionary] = []
	var scripts: Array[Dictionary] = []
	var assets: Array[Dictionary] = []
	var blocked_asset_fields := {}
	var blocked_asset_count := 0
	var constraints: Array[Dictionary] = []
	var motion: Array[Dictionary] = []
	var tools: Array[Dictionary] = []
	var gui: Array[Dictionary] = []
	var runtime_instances: Array[Dictionary] = []
	var hierarchy_edges: Array = hierarchy if rows != null else []
	if children_map.is_empty():
		children_map = _build_children_map(hierarchy)
	var parents := {}
	var eager_template_selection := _select_eager_template_part_refs(instances, parent_map, parents)
	var eager_template_refs: Dictionary = eager_template_selection.get("refs", {})

	if rows == null:
		for edge_variant in hierarchy:
			if edge_variant is Dictionary:
				var edge: Dictionary = edge_variant
				hierarchy_edges.append({
					"child": _normalize_ref_id(edge.get("child", "")),
					"parent": _normalize_ref_id(edge.get("parent", "")),
				})

	for ref_id_variant in instances:
		var ref_id := str(ref_id_variant)
		var inst: Variant = instances[ref_id]
		var roblox_class := _instance_class(inst, "Instance")
		# Only the native Node name needs escaping, not Instance.Name.
		var name := str(_source_name(inst, roblox_class))
		class_counts[roblox_class] = int(class_counts.get(roblox_class, 0)) + 1
		var parent_ref := str(parent_map.get(ref_id, ""))
		var parent := _manifest_parent_info(parent_ref, parent_map, instances, parents)
		var is_service := _is_manifest_service_class(roblox_class)
		var service_name: String = roblox_class if is_service else parent.get("service_name", "")
		var props: Dictionary = inst.get("properties", {}) if rows == null else {}
		if rows != null:
			# Ordinary Workspace parts are read later, when their Nodes are built.
			# Only their class, name, parent and any asset references enter this pass.
			if not (_is_part_class(roblox_class) and service_name == "Workspace" and _manifest_asset_properties_for_class(roblox_class).is_empty()):
				props = rows.read_properties(inst)

		# Never let untrusted Content double as a local picker result. Keep the
		# original typed fields separate from the active GUI/scene/save view.
		var authored_props := props
		var blocked := AssetPolicy.blocked_fields(roblox_class, props)
		if not blocked.is_empty():
			blocked_asset_fields[ref_id] = blocked
			blocked_asset_count += blocked.size()
			props = AssetPolicy.active_view(props, blocked)

		var base := {
			"ref": ref_id,
			"class": roblox_class,
			"name": name,
			"parent_ref": parent_ref,
			"parent_class": parent.get("class", ""),
			"root_ref": parent.get("root_ref", ref_id),
			"root_class": parent.get("root_class", _instance_class(inst)),
			"root_name": parent.get("root_name", name),
			"service_name": service_name,
		}

		if is_service:
			var service_data := base.duplicate(true)
			service_data["properties"] = _runtime_manifest_properties(roblox_class, props, roblox_class)
			services.append(service_data)

		if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
			var script_data := base.duplicate(true)
			var source := str(_prop(props, "Source", ""))
			script_data["source"] = source
			script_data["source_length"] = source.length()
			script_data["properties"] = _pick_manifest_properties(props, ["RunContext", "Enabled", "Disabled"])
			script_data["disabled"] = bool(_prop(props, "Disabled", not bool(_prop(props, "Enabled", true))))
			# Source is already carried once, verbatim, on the script record.
			_keep_authored_properties(script_data.properties, props, true)
			scripts.append(script_data)

		if roblox_class in ["Tool", "HopperBin"]:
			var tool_data := base.duplicate(true)
			tool_data["properties"] = _pick_manifest_properties(props, [
				"ToolTip", "TextureId", "RequiresHandle", "CanBeDropped",
				"Enabled", "Grip", "GripForward", "GripPos", "GripRight", "GripUp"
			])
			_keep_authored_properties(tool_data.properties, props)
			tool_data.merge(_summarize_descendants(ref_id, children_map, instances), true)
			tools.append(tool_data)

		if _is_gui_class(roblox_class):
			var gui_data := base.duplicate(true)
			gui_data["properties"] = _pick_manifest_properties(props, [
				"Text", "Image", "ImageContent", "HoverImage", "PressedImage", "Visible", "Enabled",
				"Size", "Position", "AnchorPoint", "Rotation",
				"BackgroundColor3", "TextColor3", "ImageColor3", "BackgroundTransparency",
				"TextTransparency", "ImageTransparency", "Transparency",
				"TextSize", "TextScaled", "TextWrapped", "TextXAlignment", "TextYAlignment",
				"TextStrokeColor3", "TextStrokeTransparency", "RichText", "LineHeight",
				"Font", "FontFace", "ZIndex", "DisplayOrder", "IgnoreGuiInset",
				"ZIndexBehavior", "ResetOnSpawn", "ScreenInsets", "ClipToDeviceSafeArea", "SafeAreaCompatibility",
				"BorderSizePixel", "ClipsDescendants", "LayoutOrder",
				"ScaleType", "SliceCenter", "Style", "ClearTextOnFocus", "AutomaticSize", "ImageRectOffset",
				"ImageRectSize", "TileSize", "SizeConstraint", "CanvasSize", "CanvasPosition", "AutomaticCanvasSize",
				"ScrollingEnabled", "ScrollingDirection", "ScrollBarThickness",
				"CornerRadius", "TopLeftRadius", "TopRightRadius", "BottomRightRadius", "BottomLeftRadius",
				"Thickness", "MinSize", "MaxSize", "MinTextSize", "MaxTextSize",
				"TextMinimumSize", "TextMaximumSize",
				"Color", "StrokeColor3", "ApplyStrokeMode", "Scale",
				"Padding", "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight",
				"FillDirection", "HorizontalAlignment", "VerticalAlignment",
				"SortOrder", "CellSize", "CellPadding", "AspectRatio",
				"DominantAxis", "AspectType"
			])
			_keep_authored_properties(gui_data.properties, props)
			var image_content := preload("res://addons/rbxl_importer/roblox_gui_runtime.gd").image_source(gui_data.properties)
			if not image_content.is_empty():
				gui_data["properties"]["Image"] = image_content
				gui_data["properties"]["ImageAssetId"] = AssetPolicy.asset_id(image_content)
			gui.append(gui_data)

		if _should_emit_runtime_manifest_instance(
			ref_id,
			roblox_class,
			str(base.get("service_name", "")),
			eager_template_refs
		):
			var runtime_data := base.duplicate(true)
			runtime_data["properties"] = _runtime_manifest_properties(
				roblox_class,
				props,
				str(base.get("service_name", ""))
			)
			if _is_part_class(roblox_class):
				runtime_data["properties"]["BobuxDeferredGeometry"] = not eager_template_refs.has(ref_id)
				if bool(runtime_data.properties.BobuxDeferredGeometry):
					var archive: Resource
					var offset := -1
					if rows != null and store_part_properties_on_disk:
						# The indexed converter already stores the complete source row.
						# Share it with Workspace and retain the runtime overrides on the entry.
						archive = rows
						offset = int(inst[StudioRows.OFFSET_FIELD])
					elif property_store != null:
						archive = property_store
						offset = property_store.append(runtime_data.properties)
					if offset >= 0:
						runtime_data[DeferredProperties.STORE_KEY] = archive
						runtime_data[DeferredProperties.OFFSET_KEY] = offset
						runtime_data["properties"] = DeferredProperties.preview(runtime_data.properties)
						AssetPolicy.clear_fields(runtime_data.properties, blocked)
			runtime_instances.append(runtime_data)

		_collect_manifest_assets(ref_id, roblox_class, name, authored_props, parent_ref, str(base.parent_class), assets)

		if _is_manifest_constraint_class(roblox_class):
			var constraint_data := base.duplicate(true)
			constraint_data["properties"] = _pick_manifest_properties(props, [
				"Part0", "Part1", "Attachment0", "Attachment1", "C0", "C1",
				"Transform", "Enabled", "LimitsEnabled", "ActuatorType",
				"TargetAngle", "AngularVelocity", "MotorMaxTorque",
				"TargetPosition", "Speed", "ServoMaxForce", "DesiredAngle",
				"MaxVelocity", "BaseAngle"
			])
			constraints.append(constraint_data)

		if _is_manifest_motion_class(roblox_class):
			var motion_data := base.duplicate(true)
			motion_data["properties"] = _pick_manifest_properties(props, [
				"Velocity", "MaxForce", "P", "D", "Position", "CFrame",
				"AngularVelocity", "MaxTorque", "Force", "Torque",
				"Attachment0", "Attachment1", "RelativeTo", "Enabled"
			])
			motion.append(motion_data)

	if resolve_gui_paths:
		_resolve_manifest_gui_image_paths(gui)
	# Keep the wire service flags and unrecognised opaque chunks as data,
	# without duplicating every non-service class's full referent table.
	var source_services := {}
	var source_classes: Variant = json.get("classes", {})
	if source_classes is Dictionary:
		for class_id in source_classes:
			var schema: Variant = source_classes[class_id]
			if schema is Dictionary and schema.has("service_flags"):
				source_services[class_id] = schema
	return {
		"schema": "bobux.roblox_manifest.v1",
		"format": str(json.get("format", "")),
		"source_metadata": json.get("metadata", {}),
		"source_service_records": source_services,
		"source_extra_chunks": json.get("extra_chunks", []),
		"stud_scale": scale_factor,
		"version": int(json.get("version", 0)),
		"total_instances": instances.size(),
		"class_counts": class_counts,
		"hierarchy": hierarchy_edges,
		"services": services,
		"scripts": scripts,
		"assets": assets,
		"blocked_asset_fields": blocked_asset_fields,
		"blocked_asset_count": blocked_asset_count,
		"constraints": constraints,
		"motion": motion,
		"tools": tools,
		"gui": gui,
		"instances": runtime_instances,
		"eager_template_parts": eager_template_refs.size(),
		"lazy_template_parts": int(eager_template_selection.get("total", 0)) - eager_template_refs.size(),
		"storage_libraries": _build_storage_libraries(instances, children_map, parent_map),
	}


func _resolve_manifest_gui_image_paths(gui: Array[Dictionary]) -> void:
	# The media resolver can access the scene tree. Keep it on the main thread
	# and leave the rest of the manifest construction independent of Nodes.
	for entry in gui:
		var props: Dictionary = entry.properties
		if not props.has("ImageAssetId"): continue
		var path := _resolve_texture_content_to_local_path(props.get("Image", ""))
		if not path.is_empty(): props["ResolvedImagePath"] = path


func _manifest_parent_info(parent_ref: String, parent_map: Dictionary, instances: Dictionary, cached: Dictionary) -> Dictionary:
	var parent := parent_ref.strip_edges()
	if parent.is_empty() or parent == "-1" or not instances.has(parent):
		return {}
	if cached.has(parent):
		return cached[parent]
	# Resolve each ancestor once regardless of source order. The old three
	# 255-step walks could classify a deep Workspace part as a storage copy.
	var cursor := parent
	var pending: Array[String] = []
	while instances.has(cursor) and not cached.has(cursor):
		if pending.size() >= instances.size():
			return {} # Defensive guard for callers bypassing file validation.
		pending.append(cursor)
		cursor = str(parent_map.get(cursor, ""))
	var inherited: Dictionary = cached.get(cursor, {})
	while not pending.is_empty():
		var id: String = pending.pop_back()
		var kind := _instance_class(instances[id])
		inherited = {
			"class": kind,
			"root_ref": inherited.get("root_ref", id),
			"root_class": inherited.get("root_class", kind),
			"root_name": _name_of_ref(id, instances) if inherited.is_empty() else inherited.root_name,
			"service_name": kind if _is_manifest_service_class(kind) else inherited.get("service_name", ""),
			"tool_ancestor": kind in ["Tool", "HopperBin", "Accessory"] or inherited.get("tool_ancestor", false),
		}
		cached[id] = inherited
	return cached[parent]


func _should_emit_runtime_manifest_instance(ref_id: String, roblox_class: String, service_name: String,
		eager_template_refs: Dictionary) -> bool:
	if roblox_class.is_empty() or roblox_class == "DataModel":
		return false
	if _is_manifest_service_class(roblox_class):
		return false
	if roblox_class in ["Script", "LocalScript", "ModuleScript", "Tool", "HopperBin"]:
		return false
	if _is_gui_class(roblox_class):
		return false
	# Workspace parts are already materialized by the geometry importer. Parts in
	# storage services stay as lightweight templates so Clone()/WaitForChild()
	# can resolve them without spilling hidden map libraries into the world.
	if _is_part_class(roblox_class) and service_name == "Workspace":
		return false
	if _is_part_class(roblox_class):
		return true
	return true


func _select_eager_template_part_refs(instances: Dictionary, parent_map: Dictionary, parents: Dictionary) -> Dictionary:
	var priority: Array[String] = []
	var regular: Array[String] = []
	for ref_variant in instances:
		var ref_id := str(ref_variant)
		var roblox_class := _instance_class(instances[ref_id])
		if not _is_part_class(roblox_class):
			continue
		var parent := _manifest_parent_info(str(parent_map.get(ref_id, "")), parent_map, instances, parents)
		if parent.get("service_name", "") == "Workspace":
			continue
		if parent.get("tool_ancestor", false):
			priority.append(ref_id)
		else:
			regular.append(ref_id)
	var selected: Dictionary = {}
	for ref_id in priority:
		selected[ref_id] = true
	var remaining := maxi(MAX_EAGER_STORAGE_PARTS - selected.size(), 0)
	for index in range(mini(remaining, regular.size())):
		selected[regular[index]] = true
	return {"refs": selected, "total": priority.size() + regular.size()}


func _keep_authored_properties(picked: Dictionary, props: Dictionary, script_record: bool = false) -> void:
	# GUI, scripts and tools are installed from their dedicated sections only.
	# Renderer lists select aliases, not an exhaustive set of serialized fields.
	for key in props:
		if picked.has(key) or (script_record and key == "Source"):
			continue
		# The converter must never control local asset resolution or internal
		# preview flags. These keys are generated separately inside Bobux.
		if key in ["ResolvedImagePath", "ImageAssetId"] or str(key).begins_with("Bobux"):
			continue
		picked[key] = _runtime_safe_import_value(props[key])


const RUNTIME_PROPERTY_KEYS: Array[String] = [
	"Name", "Archivable", "Value", "Enabled", "Visible", "Disabled",
	"PrimaryPart", "WorldPivot", "ModelStreamingMode",
	"Size", "CFrame", "Position", "Orientation", "Rotation",
	"Color", "Color3", "Color3uint8", "BrickColor", "Material", "MaterialVariant",
	"Transparency", "Reflectance", "Anchored", "CanCollide", "CanTouch",
	"CanQuery", "CollisionGroup", "CollisionGroupId", "Massless", "CastShadow", "Shape",
	"MeshId", "MeshID", "TextureId", "TextureID", "MeshType", "Scale", "Offset",
	"Part0", "Part1", "Attachment0", "Attachment1", "C0", "C1",
	"Transform", "LimitsEnabled", "ActuatorType", "TargetAngle",
	"AngularVelocity", "MotorMaxTorque", "TargetPosition", "Speed",
	"SoundId", "Volume", "PlaybackSpeed", "Looped", "Playing", "TimePosition",
	"Brightness", "Range", "Shadows", "Angle", "Face",
	"Texture", "StudsPerTileU", "StudsPerTileV",
	"RequiresHandle", "CanBeDropped", "ToolTip", "Grip", "GripForward",
	"GripPos", "GripRight", "GripUp", "Graphic", "BinType", "Active",
	"DesiredAngle", "MaxVelocity", "BaseAngle", "TonemapperPreset",
	"Attributes", "Tags", "TeamColor", "AutoAssignable", "Neutral", "AllowTeamChangeOnTouch",
	"Health", "Health_XML", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "HipHeight",
	"MaxActivationDistance", "KeyboardKeyCode", "ActionText", "ObjectText", "HoldDuration",
	"UsePartColor", "VertexColor", "TopSurface", "BottomSurface", "LeftSurface", "RightSurface", "FrontSurface", "BackSurface",
]
var _runtime_aliases: Dictionary = {}


func _runtime_manifest_properties(roblox_class: String, props: Dictionary, service_name: String) -> Dictionary:
	# Keep every serialized property. Index the canonical aliases once per
	# importer, then visit only fields actually present on each source object.
	# This avoids ~100 missing-key lookups per Folder/Value/Attachment.
	if _runtime_aliases.is_empty():
		for key in RUNTIME_PROPERTY_KEYS:
			var lower := key.to_lower()
			if not _runtime_aliases.has(lower):
				_runtime_aliases[lower] = []
			_runtime_aliases[lower].append(key)
	var reuse := consume_converted_properties and _is_part_class(roblox_class) and service_name != "Workspace"
	var picked := props if reuse else {}
	var extra := {}
	for key in props:
		picked[key] = _runtime_safe_import_value(props[key])
		var lower := str(key).to_lower()
		var alias := lower.trim_suffix("_xml")
		if _runtime_aliases.has(alias):
			for canonical in _runtime_aliases[alias]:
				if not props.has(canonical) and not extra.has(canonical):
					extra[canonical] = alias if props.has(alias) else key
		# A lower-case literal "health_xml" is both an alias of Health
		# and the lowercase fallback for the Health_XML property itself.
		if lower != alias and key == lower and _runtime_aliases.has(lower):
			for canonical in _runtime_aliases[lower]:
				if not props.has(canonical):
					extra[canonical] = key
	for canonical in extra:
		var value: Variant = picked[extra[canonical]]
		if value != null:
			picked[canonical] = value
	if _is_part_class(roblox_class):
		# Missing defaults in sparse XML must agree for live and stored parts.
		# Each class accepted by _is_part_class was checked against DB 0.741.19.
		if not picked.has("Anchored"):
			picked["Anchored"] = roblox_class == "NegateOperation"
		if not picked.has("CanCollide"):
			picked["CanCollide"] = roblox_class != "NegateOperation"
		var import_transform := _cframe_to_transform(_prop(props, "CFrame", null), scale_factor)
		if _is_transform_import_safe(import_transform):
			picked["BobuxPosition"] = [import_transform.origin.x, import_transform.origin.y, import_transform.origin.z]
			var rotation := import_transform.basis.get_euler()
			picked["BobuxRotation"] = [rad_to_deg(rotation.x), rad_to_deg(rotation.y), rad_to_deg(rotation.z)]
		var part_size := PartDimensions.imported_size(_get_part_size_vector3(props, roblox_class), scale_factor)
		if _is_vector3_finite_and_limited(part_size, MAX_IMPORT_SCALE_ABS):
			picked["BobuxSize"] = [part_size.x, part_size.y, part_size.z]
		picked["BobuxTemplateOnly"] = service_name != "Workspace"
	return picked


func materialize_template_part(part: MeshInstance3D) -> void:
	var roblox_class := str(part.get_meta("roblox_class", "Part"))
	var props: Dictionary = part.get_meta("roblox_properties", {})
	if _is_csg_operation_class(roblox_class):
		props = DeferredProperties.read_on_node(part)
	var shape := _roblox_class_to_shape(roblox_class, props)
	part.mesh = RobloxCylinder.shared_mesh() if shape == "Cylinder" else _create_import_mesh_for_shape(shape)
	part.set_meta("shape_type", shape)
	var exact := _apply_exact_import_mesh_if_needed(part, roblox_class, props)
	if not exact and (roblox_class == "MeshPart" or _is_csg_operation_class(roblox_class)):
		if roblox_class == "MeshPart": props = DeferredProperties.read_on_node(part)
		exact = _apply_embedded_csg_hull_if_needed(part, props)
	_apply_material_to_mesh_surfaces(part, _material_cache.get_part_material(_runtime_safe_import_value(props), roblox_class))
	_apply_mesh_texture_to_parent(part, _content_to_string(_prop(props, "TextureID", _prop(props, "TextureId", ""))), exact)
	for child in part.get_children():
		var child_class := str(child.get_meta("roblox_class", ""))
		var child_props: Dictionary = child.get_meta("roblox_properties", {})
		var ref := str(child.get_meta("roblox_ref", ""))
		var parent_ref := str(part.get_meta("roblox_ref", ""))
		if child_class in ["SpecialMesh", "BlockMesh", "CylinderMesh"]:
			_build_mesh_runtime_object(ref, child_class, child_props, {ref: parent_ref}, {parent_ref: part}, {}, null)
		elif child_class in ["Decal", "Texture"]:
			if child.has_method("refresh_face"): child.refresh_face()
			else:
				_build_decal_runtime_object(ref, child_class, child_props, {ref: parent_ref}, {parent_ref: part}, {})
	part.set_meta("bobux_deferred_geometry", false)


func restore_part_children(part: MeshInstance3D) -> void:
	# Published places restore a Part before its mesh/decal children. Reapply
	# those children after hierarchy installation, using the Studio renderer.
	# Do not rebuild custom saved mesh resources when the author edited them.
	for child in part.get_children():
		if bool(child.get_meta("roblox_face_decal", false)):
			part.remove_child(child)
			child.queue_free()
	for child in part.get_children():
		var kind := str(child.get_meta("roblox_class", ""))
		var props: Dictionary = child.get_meta("roblox_properties", {})
		var ref := str(child.get_meta("roblox_ref", ""))
		var parent_ref := str(part.get_meta("roblox_ref", ""))
		if kind in ["BlockMesh", "CylinderMesh", "SpecialMesh"] and not part.has_meta("bobux_mesh_resource_asset"):
			_build_mesh_runtime_object(ref, kind, props, {ref: parent_ref}, {parent_ref: part}, {}, null)
		elif kind in ["Decal", "Texture"]:
			if child.has_method("refresh_face"): child.refresh_face()
			else:
				_build_decal_runtime_object(ref, kind, props, {ref: parent_ref}, {parent_ref: part}, {})


func _collect_manifest_assets(ref_id: String, roblox_class: String, name: String, props: Dictionary,
		parent_ref: String, parent_class: String, out_assets: Array[Dictionary]) -> void:
	var asset_props := _manifest_asset_properties_for_class(roblox_class)
	for prop_name in asset_props:
		var raw_value: Variant = _prop(props, prop_name, "")
		if roblox_class == "Sound" and prop_name == "SoundId":
			raw_value = _prop(props, "SoundId", _prop(props, "AudioContent", ""))
		var content := _content_to_string(raw_value).strip_edges()
		if content.is_empty():
			continue
		out_assets.append({
			"ref": ref_id,
			"class": roblox_class,
			"name": name,
			"parent_ref": parent_ref,
			"parent_class": parent_class,
			"property": prop_name,
			"kind": _manifest_asset_kind(prop_name, roblox_class),
			"content": content,
			"asset_id": AssetPolicy.asset_id(content),
		})

func _sound_availability(manifest: Dictionary) -> Dictionary:
	var sources := {}
	for asset in manifest.get("assets", []):
		if asset.get("kind") == "sound":
			sources[str(asset.content)] = true
	var available := 0
	for source in sources:
		var path := _resolve_sound_content_to_local_path(source)
		if not path.is_empty() and preload("res://addons/roblox_runtime/audio_file_loader.gd").has_audio_header(path):
			available += 1
	return {"sound_sources": sources.size(), "available_sound_sources": available}


func _build_storage_libraries(instances: Dictionary, children_map: Dictionary, parent_map: Dictionary) -> Array[Dictionary]:
	var libraries: Array[Dictionary] = []
	for ref_id_variant in instances:
		var ref_id := str(ref_id_variant)
		var roblox_class := _instance_class(instances[ref_id])
		if not _is_storage_service_class(roblox_class):
			continue
		var name := _name_of_ref(ref_id, instances)
		var children: Array = children_map.get(ref_id, [])
		for child_variant in children:
			var child_ref := str(child_variant)
			if not instances.has(child_ref):
				continue
			var child_class := _instance_class(instances[child_ref])
			var child_name := _name_of_ref(child_ref, instances)
			var entry := {
				"ref": child_ref,
				"class": child_class,
				"name": child_name,
				"service_ref": ref_id,
				"service_class": roblox_class,
				"service_name": name,
			}
			entry.merge(_summarize_descendants(child_ref, children_map, instances), true)
			libraries.append(entry)
	return libraries


func _summarize_descendants(root_ref: String, children_map: Dictionary, instances: Dictionary) -> Dictionary:
	var stack: Array[String] = [root_ref]
	var visited: Dictionary = {}
	var class_counts: Dictionary = {}
	var part_count := 0
	var script_count := 0
	var tool_count := 0
	var gui_count := 0
	while not stack.is_empty() and visited.size() < 1000000:
		var ref_id: String = stack.pop_back()
		if visited.has(ref_id):
			continue
		visited[ref_id] = true
		if instances.has(ref_id):
			var roblox_class := _instance_class(instances[ref_id])
			class_counts[roblox_class] = int(class_counts.get(roblox_class, 0)) + 1
			if _is_part_class(roblox_class):
				part_count += 1
			if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
				script_count += 1
			if roblox_class == "Tool":
				tool_count += 1
			if _is_gui_class(roblox_class):
				gui_count += 1
		var children: Array = children_map.get(ref_id, [])
		for child_variant in children:
			stack.append(str(child_variant))
	return {
		"descendant_count": visited.size(),
		"part_count": part_count,
		"script_count": script_count,
		"tool_count": tool_count,
		"gui_count": gui_count,
		"class_counts": class_counts,
	}


func _name_of_ref(ref_id: String, instances: Dictionary) -> String:
	if not instances.has(ref_id):
		return ""
	var inst: Variant = instances[ref_id]
	return str(_source_name(inst, _instance_class(inst, "Instance")))


func _source_name(inst: Variant, fallback: String) -> Variant:
	if inst is Array:
		return inst[StudioRows.NAME_FIELD] if inst.size() > StudioRows.NAME_FIELD else fallback
	return _prop(inst.get("properties", {}), "Name", fallback)


static func _instance_class(inst: Variant, fallback: String = "") -> String:
	return str(inst[StudioRows.CLASS_FIELD]) if inst is Array else str(inst.get("class", fallback))


func _is_storage_service_class(roblox_class: String) -> bool:
	return roblox_class in [
		"ReplicatedStorage", "ServerStorage", "StarterGui", "StarterPack",
		"StarterPlayer", "ServerScriptService", "ReplicatedFirst",
		"Teams", "SoundService"
	]


func _is_gui_class(roblox_class: String) -> bool:
	return roblox_class in [
		"ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel",
		"TextButton", "TextBox", "ImageLabel", "ImageButton",
		"ScrollingFrame", "ViewportFrame", "CanvasGroup", "UIListLayout",
		"UIGridLayout", "UIPadding", "UICorner", "UIGradient",
		"UIAspectRatioConstraint", "UIScale", "UIStroke", "UISizeConstraint",
		"UITextSizeConstraint"
	]


func _manifest_asset_properties_for_class(roblox_class: String) -> Array[String]:
	match roblox_class:
		"Sound":
			return ["SoundId"]
		"Decal", "Texture":
			return ["Texture", "TextureContent", "NormalMap", "NormalMapContent", "MetalnessMap", "MetalnessMapContent", "RoughnessMap", "RoughnessMapContent", "TexturePack"]
		"SpecialMesh", "MeshPart", "FileMesh":
			return ["MeshId", "TextureId", "TextureID"]
		"SurfaceAppearance":
			return ["ColorMap", "ColorMapContent", "NormalMap", "NormalMapContent", "RoughnessMap", "RoughnessMapContent", "MetalnessMap", "MetalnessMapContent"]
		"Animation":
			return ["AnimationId"]
		"Sky":
			return ["SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "MoonTextureId", "SunTextureId"]
		"Shirt":
			return ["ShirtTemplate"]
		"Pants":
			return ["PantsTemplate"]
		"ShirtGraphic":
			return ["Graphic", "GraphicContent", "TextureContent"]
		"ImageLabel", "ImageButton":
			return ["Image", "HoverImage", "PressedImage"]
		"Tool", "HopperBin":
			return ["TextureId"]
		"ParticleEmitter", "Trail", "Beam":
			return ["Texture"]
		_:
			return []


func _manifest_asset_kind(prop_name: String, roblox_class: String) -> String:
	var lower := prop_name.to_lower()
	if lower.find("sound") >= 0:
		return "sound"
	if lower.find("mesh") >= 0:
		return "mesh"
	if lower.find("animation") >= 0:
		return "animation"
	if roblox_class in ["Shirt", "Pants", "ShirtGraphic"]:
		return "clothing_texture"
	return "texture"


func _pick_manifest_properties(props: Dictionary, keys: Array[String]) -> Dictionary:
	var picked: Dictionary = {}
	var aliases: Dictionary = {}
	var indexed := false
	for key in keys:
		var source: Variant = key
		if not props.has(key):
			var lower := key.to_lower()
			source = lower
			if not props.has(lower):
				# Most requested properties are absent on any one class. Index
				# case and XML aliases once instead of rescanning for each miss.
				if not indexed:
					for candidate in props:
						var alias := str(candidate).to_lower().trim_suffix("_xml")
						if not aliases.has(alias): aliases[alias] = candidate
					indexed = true
				if not aliases.has(lower): continue
				source = aliases[lower]
		var value: Variant = props[source]
		if value != null:
			picked[key] = _runtime_safe_import_value(value)
	return picked


func _is_manifest_service_class(roblox_class: String) -> bool:
	return roblox_class.ends_with("Service") or roblox_class in [
		"Workspace", "Lighting", "Players", "Teams", "ReplicatedStorage",
		"ReplicatedFirst", "ServerStorage", "ServerScriptService",
		"StarterGui", "StarterPack", "StarterPlayer", "SoundService",
		"TextChatService", "Chat", "Debris", "Selection", "VirtualInputManager"
	]


func _is_manifest_constraint_class(roblox_class: String) -> bool:
	return roblox_class in [
		"Weld", "ManualWeld", "WeldConstraint", "Motor6D", "Snap", "Motor",
		"HingeConstraint", "BallSocketConstraint", "SpringConstraint",
		"PrismaticConstraint", "CylindricalConstraint", "RodConstraint",
		"RopeConstraint", "NoCollisionConstraint", "AlignPosition",
		"AlignOrientation", "LinearVelocity", "AngularVelocity",
		"VectorForce", "Torque"
	]


func _is_manifest_motion_class(roblox_class: String) -> bool:
	return roblox_class in [
		"BodyVelocity", "BodyPosition", "BodyGyro", "BodyAngularVelocity",
		"BodyForce", "BodyThrust", "AlignPosition", "AlignOrientation",
		"LinearVelocity", "AngularVelocity", "VectorForce", "Torque",
		"HingeConstraint", "PrismaticConstraint", "RotateP", "RotateV"
	]


func _spawn_part_block(ref_id: String, roblox_class: String, props: Dictionary, placement_parent: Node3D, studio: Node,
		property_store: Resource = null, row_offset: int = -1) -> Node:
	if not studio.has_method("_build_block_instance"):
		return null

	var blocked := AssetPolicy.blocked_fields(roblox_class, props)
	props = AssetPolicy.active_view(props, blocked)
	var shape := _roblox_class_to_shape(roblox_class, props)
	var finite_props: Dictionary = _runtime_safe_import_value(props)
	var color := _Materials.part_color_from_properties(finite_props)
	var material_id: Variant = _prop(props, "Material", 256)
	var material_type := _Materials.roblox_material_to_bobux(material_id)
	var transparency := clampf(float(_prop(props, "Transparency", 0.0)), 0.0, 1.0)
	var can_collide := bool(_prop(props, "CanCollide", roblox_class != "NegateOperation"))
	var is_water_volume := material_type.strip_edges().to_lower() == "water"
	if is_water_volume:
		can_collide = false
	var authored_name := str(_prop(props, "Name", roblox_class))
	var name := authored_name.strip_edges()
	if name.is_empty():
		name = roblox_class

	var block: Node = null
	if studio.has_method("_build_imported_block_instance"):
		block = studio._build_imported_block_instance(shape, color, material_type, transparency, can_collide, name, true)
	else:
		block = studio._build_block_instance(shape, color, material_type, transparency, can_collide, name)
	if block == null or not is_instance_valid(block):
		return null
	if shape == "Cylinder" and block is MeshInstance3D:
		RobloxCylinder.apply_mesh(block)

	var cf: Variant = _prop(props, "CFrame", null)
	if cf != null:
		var import_transform := _cframe_to_transform(cf, scale_factor)
		if not _is_transform_import_safe(import_transform):
			_runtime_warnings.append("Skipped %s '%s': invalid or far-away CFrame for ref %s." % [roblox_class, name, ref_id])
			block.queue_free()
			return null
		block.transform = import_transform

	var size := _get_part_size_vector3(props, roblox_class)
	if size != Vector3.ZERO:
		if not _is_vector3_finite_and_limited(size, MAX_IMPORT_SCALE_ABS / maxf(scale_factor, 0.001)):
			_runtime_warnings.append("Skipped %s '%s': invalid Size for ref %s." % [roblox_class, name, ref_id])
			block.queue_free()
			return null
		block.scale = PartDimensions.imported_size(size, scale_factor)

	block.set_meta("roblox_ref", ref_id)
	block.set_meta("roblox_class", roblox_class)
	# Godot's internal NodePath may be sanitized; Roblox Name must not be.
	block.set_meta("Name", authored_name)
	block.set_meta("block_name", authored_name)
	if consume_converted_properties:
		# The editor's undo record and the Play snapshot can share the imported
		# data. Runtime property writes replace the top-level dictionary.
		props.make_read_only()
	block.set_meta("roblox_properties", props if consume_converted_properties else props.duplicate(false))
	block.set_meta("roblox_material_id", int(material_id))
	block.set_meta("roblox_material_name", material_type)
	block.set_meta("can_collide", can_collide)
	block.set_meta("is_spawn", shape == "Spawn")
	if roblox_class in ["MeshPart", "UnionOperation", "NegateOperation", "IntersectOperation"]:
		block.set_meta("roblox_mesh_id", _resolve_part_mesh_content(roblox_class, props))
		block.set_meta("roblox_texture_id", _content_to_string(_prop(props, "TextureID", _prop(props, "TextureId", ""))))
	block.set_meta("anchored", bool(_prop(props, "Anchored", roblox_class == "NegateOperation")))
	if property_store is StudioRows and not is_water_volume:
		block.set_meta(InlineStaticShape.STUDIO_PART_META, true)
	if roblox_class == "TrussPart":
		block.add_to_group("roblox_climbable")
		block.set_meta("climbable", true)
	if roblox_class in ["Seat", "VehicleSeat"]:
		block.add_to_group("roblox_seat")
		block.set_meta("Disabled", bool(_prop(props, "Disabled", false)))
	if is_water_volume:
		block.add_to_group("roblox_water")
		if studio.has_method("_configure_studio_water_volume"):
			studio.call_deferred("_configure_studio_water_volume", block)
	if block is MeshInstance3D:
		var mesh_block := block as MeshInstance3D
		var exact_mesh_applied := _apply_exact_import_mesh_if_needed(mesh_block, roblox_class, props)
		if not exact_mesh_applied and (roblox_class == "MeshPart" or _is_csg_operation_class(roblox_class)):
			exact_mesh_applied = _apply_embedded_csg_hull_if_needed(mesh_block, props)
		var material_props := finite_props.duplicate(false)
		material_props["BobuxStudScale"] = scale_factor
		var part_material := _material_cache.get_part_material(material_props, roblox_class)
		if exact_mesh_applied:
			var base_instance_id := part_material.get_instance_id()
			if not _double_sided_part_materials.has(base_instance_id):
				var double_sided := part_material.duplicate(false) as StandardMaterial3D
				double_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
				_double_sided_part_materials[base_instance_id] = double_sided
			part_material = _double_sided_part_materials[base_instance_id]
		_apply_material_to_mesh_surfaces(mesh_block, part_material)
		if roblox_class in ["MeshPart", "UnionOperation", "NegateOperation", "IntersectOperation"]:
			_apply_mesh_texture_to_parent(mesh_block, _content_to_string(_prop(props, "TextureID", _prop(props, "TextureId", ""))), exact_mesh_applied)
			# Roblox mesh files can carry per-vertex colors even when they do not
			# declare a material. Re-enable COLOR_0 after the Part material/texture
			# is installed so imported models do not collapse to gray.
			_Materials.enable_embedded_vertex_colors(mesh_block)
			if not exact_mesh_applied:
				_apply_import_meshpart_proxy_if_needed(mesh_block, roblox_class, props, shape)
		if studio.has_method("_update_block_collision"):
			studio._update_block_collision(block)

	if property_store != null:
		# Indexed Workspace records are already on disk. Keep their open
		# source and seek back to the original row for properties and Save.
		var offset: int = row_offset if property_store is StudioRows else property_store.append(props)
		if offset >= 0:
			var part_preview := DeferredProperties.preview(props, true)
			AssetPolicy.clear_fields(part_preview, blocked)
			part_preview.make_read_only()
			block.set_meta("roblox_properties", part_preview)
			block.set_meta(DeferredProperties.STORE_KEY, property_store)
			block.set_meta(DeferredProperties.OFFSET_KEY, offset)
	placement_parent.add_child(block, false)
	return block


func _spawn_meta_instance(ref_id: String, roblox_class: String, props: Dictionary, placement_parent: Node3D,
		studio: Node, parent_map: Dictionary, block_map: Dictionary, instances: Dictionary, import_scope: Dictionary,
		rows: StudioRows = null) -> bool:
	if not _should_register_runtime_scene_object(ref_id, roblox_class, parent_map, instances, import_scope):
		return true
	if rows != null:
		props = rows.read_properties(instances[ref_id])
	props = AssetPolicy.active_view(props, AssetPolicy.blocked_fields(roblox_class, props))
	match roblox_class:
		"Lighting":
			if import_lighting:
				_apply_lighting(studio, props)
			return true
		"Sky":
			if import_lighting:
				_apply_sky(studio, props)
			return true
		"Atmosphere":
			if import_lighting:
				_apply_atmosphere(studio, props)
			return true
		"BodyVelocity", "BodyAngularVelocity", "BodyForce", "BodyThrust", "HingeConstraint", "NoCollisionConstraint", "SurfaceAppearance":
			# The manifest installs the physical object at its authored position in the hierarchy.
			return true
		"Terrain":
			return _register_terrain_runtime_object(ref_id, props, placement_parent)
		"BloomEffect", "SunRaysEffect", "ColorCorrectionEffect", "ColorGradingEffect":
			if import_lighting:
				_apply_lighting_effect(studio, roblox_class, props)
			return true
		"PointLight", "SpotLight", "SurfaceLight":
			return _register_runtime_object(
				_build_light_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances),
				placement_parent
			)
		"Sound":
			var sound_data := _build_sound_runtime_object(ref_id, props, parent_map, block_map, instances)
			if sound_data.is_empty():
				return false
			_sound_assets.append(sound_data.duplicate(true))
			if studio.has_method("_register_imported_sound_asset"):
				studio._register_imported_sound_asset(sound_data.duplicate(true))
			if bool(sound_data.get("as_music", false)):
				return true
			return _register_runtime_object(sound_data, placement_parent)
		"ParticleEmitter", "Fire", "Smoke", "Sparkles":
			return _register_runtime_object(
				_build_particle_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances),
				placement_parent
			)
		"Camera":
			return _register_runtime_object(
				_build_camera_runtime_object(ref_id, props, parent_map, block_map, instances),
				placement_parent
			)
		"Decal", "Texture":
			return _register_runtime_object(
				_build_decal_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances),
				placement_parent
			)
		"Script", "LocalScript", "ModuleScript":
			return _register_runtime_object(
				_build_script_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances),
				placement_parent
			)
		"SpecialMesh", "BlockMesh", "CylinderMesh":
			return _register_runtime_object(
				_build_mesh_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances, studio),
				placement_parent
			)
		_:
			if _is_structural_class(roblox_class):
				return true
			_unknown_class_counts[roblox_class] = int(_unknown_class_counts.get(roblox_class, 0)) + 1
			var unknown_data := {
				"ref": ref_id,
				"class": roblox_class if not roblox_class.is_empty() else "UnknownInstance",
				"name": str(_prop(props, "Name", roblox_class)),
				"parent_ref": str(parent_map.get(ref_id, "")),
				"status": "metadata_only",
				"properties": props,
			}
			return _register_unknown_runtime_object(unknown_data, placement_parent)


func _should_register_runtime_scene_object(ref_id: String, roblox_class: String, parent_map: Dictionary,
		instances: Dictionary, import_scope: Dictionary) -> bool:
	if not bool(import_scope.get("use_workspace_filter", false)):
		return true
	if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
		return true
	if roblox_class in ["Lighting", "Sky", "Atmosphere", "BloomEffect", "SunRaysEffect", "ColorCorrectionEffect", "ColorGradingEffect"]:
		return true
	if roblox_class == "Sound":
		return _should_import_world_ref(ref_id, import_scope) or _is_global_sound(ref_id, parent_map, instances)
	if roblox_class in [
		"PointLight", "SpotLight", "SurfaceLight",
		"ParticleEmitter", "Fire", "Smoke", "Sparkles",
		"Camera", "Decal", "Texture",
		"SpecialMesh", "BlockMesh", "CylinderMesh"
	]:
		return _should_import_world_ref(ref_id, import_scope)
	return true


func _register_runtime_object(data: Dictionary, placement_parent: Node3D) -> bool:
	if data.is_empty():
		return false
	_runtime_objects.append(data.duplicate(true))
	if not _should_create_runtime_preview_node(data):
		_runtime_preview_nodes_skipped += 1
		return true
	var runtime_node := _create_runtime_object_preview_node(data)
	if runtime_node == null:
		return true
	placement_parent.add_child(runtime_node, false)
	_runtime_preview_nodes_created += 1
	return true


func _register_unknown_runtime_object(data: Dictionary, placement_parent: Node3D) -> bool:
	# Keep a shallow record for every unimplemented Roblox class, but only make
	# scene nodes for the configured preview budget. Property trees remain shared
	# with the parsed place data instead of being copied once per importer record.
	_runtime_objects.append(data.duplicate(false))
	# The manifest already registers an explicit root service in DataModel.
	# An additional inert Workspace preview would share its referent, causing
	# Save to replace the source root edge with a spurious Workspace parent.
	# Use the same class predicate as the manifest, never the object's name.
	if data.get("parent_ref") == "-1" and _is_manifest_service_class(str(data.get("class", ""))):
		_runtime_preview_nodes_skipped += 1
		return true
	if _runtime_preview_nodes_created >= maxi(max_runtime_preview_nodes, 0):
		_runtime_preview_nodes_skipped += 1
		return true
	var runtime_node := _create_runtime_object_preview_node(data)
	if runtime_node == null:
		return true
	placement_parent.add_child(runtime_node, false)
	_runtime_preview_nodes_created += 1
	return true


func _register_terrain_runtime_object(ref_id: String, props: Dictionary, placement_parent: Node3D) -> bool:
	var terrain_node := Node3D.new()
	terrain_node.name = str(_prop(props, "Name", "Terrain"))
	if terrain_node.name.strip_edges().is_empty():
		terrain_node.name = "Terrain"
	terrain_node.set_meta("roblox_ref", ref_id)
	terrain_node.set_meta("roblox_class", "Terrain")
	terrain_node.set_meta("roblox_properties", props.duplicate(true))
	_TerrainBuilder.build_into(terrain_node, _runtime_safe_import_value(props), scale_factor)
	var stats: Dictionary = terrain_node.get_meta("bobux_terrain_preview_stats", {})
	var status := str(terrain_node.get_meta("bobux_terrain_status", "unparsed_smooth_grid"))
	_terrain_status_counts[status] = int(_terrain_status_counts.get(status, 0)) + 1
	if status == "unparsed_smooth_grid":
		_runtime_warnings.append("Terrain SmoothGrid not rendered (%s). Original payload preserved." % stats.get("reason", "unsupported data"))
	elif status == "solid_cells_preview":
		var palette_note := " Missing palette colors use neutral gray." if stats.get("palette_fallback", false) else ""
		_runtime_warnings.append("Terrain: %d solid voxels rendered as %d merged region(s). Approximate collision and surface; read-only preview.%s" % [
			stats.get("occupied", 0), stats.get("boxes", 0), palette_note])
	placement_parent.add_child(terrain_node, false)
	_runtime_objects.append({
		"ref": ref_id,
		"class": "Terrain",
		"name": terrain_node.name,
		"status": status,
		"terrain_preview": stats,
	})
	return true


func _should_create_runtime_preview_node(data: Dictionary) -> bool:
	var roblox_class := str(data.get("class", ""))
	if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
		return false
	if roblox_class in ["SpecialMesh", "BlockMesh", "CylinderMesh"]:
		return false
	if roblox_class in ["Decal", "Texture"]:
		if bool(data.get("applied_to_parent", false)):
			return false
		if _texture_preview_nodes_created >= maxi(max_texture_preview_nodes, 0):
			return false
		if _runtime_preview_nodes_created >= maxi(max_runtime_preview_nodes, 0):
			return false
		_texture_preview_nodes_created += 1
		return true
	if _runtime_preview_nodes_created >= maxi(max_runtime_preview_nodes, 0):
		return false
	return true


func _build_light_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var data := _base_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances)
	data["origin"] = "bobux.rbxl.v2.light"
	var color := _Materials._color_from_array(_prop(props, "Color", [1.0, 1.0, 1.0]))
	data["color"] = [color.r, color.g, color.b]
	data["brightness"] = float(_prop(props, "Brightness", 1.0))
	data["range"] = float(_prop(props, "Range", 16.0)) * scale_factor
	data["angle"] = float(_prop(props, "Angle", 45.0))
	return data


func _build_sound_runtime_object(ref_id: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var sound_id := _content_to_string(_prop(props, "SoundId", _prop(props, "AudioContent", ""))).strip_edges()
	var data := _base_runtime_object(ref_id, "Sound", props, parent_map, block_map, instances)
	data["sound_id"] = sound_id
	data["volume"] = clampf(float(_prop(props, "Volume", 1.0)), 0.0, 10.0)
	data["looped"] = bool(_prop(props, "Looped", _prop(props, "looped", false)))
	data["playing"] = bool(_prop(props, "Playing", _prop(props, "playing", false)))
	data["resolved_path"] = _resolve_sound_content_to_local_path(sound_id)
	data["as_music"] = _is_global_sound(ref_id, parent_map, instances)
	return data


func _build_particle_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var data := _base_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances)
	data["properties"] = props.duplicate(true)
	data["enabled"] = bool(_prop(props, "Enabled", true))
	data["rate"] = float(_prop(props, "Rate", 16.0))
	return data


func _build_camera_runtime_object(ref_id: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var data := _base_runtime_object(ref_id, "Camera", props, parent_map, block_map, instances)
	data["fov"] = float(_prop(props, "FieldOfView", 70.0))
	return data


func _build_decal_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var data := _base_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances)
	data["properties"] = props.duplicate(true)
	var texture_value: Variant = _prop(props, "TextureContent", null)
	var texture := _content_to_string(texture_value)
	if texture.is_empty():
		texture = _content_to_string(_prop(props, "Texture", ""))
	data["texture"] = texture
	data["properties"]["Texture"] = texture
	data["resolved_path"] = _resolve_texture_content_to_local_path(data["texture"])
	data["face"] = int(_prop(props, "Face", 5))
	data["transparency"] = clampf(float(_prop(props, "Transparency", 0.0)), 0.0, 1.0)
	var decal_color := _Materials._color_from_array(_prop(props, "Color3", [1.0, 1.0, 1.0]))
	data["color"] = [decal_color.r, decal_color.g, decal_color.b]
	data["studs_per_tile_u"] = maxf(float(_prop(props, "StudsPerTileU", 2.0)), 0.001)
	data["studs_per_tile_v"] = maxf(float(_prop(props, "StudsPerTileV", 2.0)), 0.001)
	var parent_ref := str(parent_map.get(ref_id, ""))
	if block_map.has(parent_ref):
		var parent_node: Node = block_map[parent_ref]
		if parent_node is Node3D and is_instance_valid(parent_node):
			var parent_3d := parent_node as Node3D
			data["parent_scale"] = [parent_3d.scale.x, parent_3d.scale.y, parent_3d.scale.z]
			data["parent_rotation_degrees"] = [parent_3d.rotation_degrees.x, parent_3d.rotation_degrees.y, parent_3d.rotation_degrees.z]
			data["applied_to_parent"] = _apply_decal_runtime_to_parent(parent_3d, data)
	return data


func _apply_decal_runtime_to_parent(parent_node: Node3D, data: Dictionary) -> bool:
	if not is_instance_valid(parent_node): return false
	var face:=preload("res://addons/roblox_runtime/roblox_face_texture.gd").new()
	face.load_runtime_record(data)
	parent_node.add_child(face)
	face.refresh_face()
	return true


func _decal_face_position(face: int) -> Vector3:
	const SURFACE_OFFSET := 0.501
	match face:
		0:
			return Vector3(SURFACE_OFFSET, 0.0, 0.0)
		1:
			return Vector3(0.0, SURFACE_OFFSET, 0.0)
		2:
			# Roblox -> Godot mirrors world Z. NormalId semantic directions must
			# be mirrored as well; otherwise Back/Front decals land inside walls.
			return Vector3(0.0, 0.0, -SURFACE_OFFSET)
		3:
			return Vector3(-SURFACE_OFFSET, 0.0, 0.0)
		4:
			return Vector3(0.0, -SURFACE_OFFSET, 0.0)
		_:
			return Vector3(0.0, 0.0, SURFACE_OFFSET)


func _decal_face_rotation(face: int) -> Vector3:
	match face:
		0:
			return Vector3(0.0, PI * 0.5, 0.0)
		1:
			return Vector3(-PI * 0.5, 0.0, 0.0)
		2:
			return Vector3(0.0, PI, 0.0)
		3:
			return Vector3(0.0, -PI * 0.5, 0.0)
		4:
			return Vector3(PI * 0.5, 0.0, 0.0)
		_:
			return Vector3.ZERO


func _decal_face_dimensions(face: int, parent_dimensions: Vector3) -> Vector2:
	if face in [0, 3]:
		return Vector2(parent_dimensions.z, parent_dimensions.y)
	if face in [1, 4]:
		return Vector2(parent_dimensions.x, parent_dimensions.z)
	return Vector2(parent_dimensions.x, parent_dimensions.y)


func _build_mesh_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary, studio: Node) -> Dictionary:
	var data := _base_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances)
	data["mesh_type"] = int(_prop(props, "MeshType", 0))
	data["mesh_id"] = _content_to_string(_prop(props, "MeshId", _prop(props, "meshid", "")))
	data["texture_id"] = _content_to_string(_prop(props, "TextureId", _prop(props, "textureid", "")))
	var scale := _get_vector3(props, "Scale", Vector3.ONE)
	var offset := _get_vector3(props, "Offset", Vector3.ZERO)
	data["scale"] = [scale.x, scale.y, scale.z]
	# Keep the Roblox-local offset untouched here. It is converted exactly once
	# when the mesh is attached to its Part; pre-converting it caused a second
	# scale and a second Z flip for non-zero SpecialMesh offsets.
	data["offset"] = [offset.x, offset.y, offset.z]
	var vertex_color := _get_vector3(props, "VertexColor", Vector3.ONE)
	data["vertex_color"] = [vertex_color.x, vertex_color.y, vertex_color.z]
	data["preserved_as_metadata"] = true
	var parent_ref := str(parent_map.get(ref_id, ""))
	if block_map.has(parent_ref):
		var parent_node: Node = block_map[parent_ref]
		if is_instance_valid(parent_node):
			var applied := false
			if apply_standard_mesh_children:
				applied = _apply_mesh_runtime_to_parent(parent_node, roblox_class, data, studio)
			data["applied_to_parent"] = applied
			parent_node.set_meta("roblox_special_mesh", data.duplicate(true))
	return data


func _apply_mesh_runtime_to_parent(parent_node: Node, roblox_class: String, data: Dictionary, studio: Node) -> bool:
	if not parent_node is MeshInstance3D: return false
	var part := parent_node as MeshInstance3D
	var physical_transform := part.transform
	var applied := _apply_mesh_runtime_geometry(part, roblox_class, data, null)
	if part.mesh != null and not part.transform.is_equal_approx(physical_transform):
		# Mesh.Scale/Offset affect vertices only; Part.Size/CFrame and collision
		# stay authored. This also preserves huge, non-collidable flood/cloud meshes.
		var relative := physical_transform.affine_inverse() * part.transform
		var result := ArrayMesh.new()
		for surface in part.mesh.get_surface_count():
			var tool := SurfaceTool.new()
			tool.append_from(part.mesh, surface, relative)
			tool.set_material(part.get_active_material(surface))
			tool.commit(result)
		part.mesh = result
		part.transform = physical_transform
	if studio != null and studio.has_method("_update_block_collision"):
		studio._update_block_collision(part)
	return applied

func _apply_mesh_runtime_geometry(parent_node: Node, roblox_class: String, data: Dictionary, studio: Node) -> bool:
	if not (parent_node is MeshInstance3D):
		return false
	var mesh_id := str(data.get("mesh_id", "")).strip_edges()
	if roblox_class == "SpecialMesh" and not mesh_id.is_empty():
		var exact_applied := _apply_exact_mesh_asset_to_block(parent_node as MeshInstance3D, mesh_id, str(data.get("texture_id", "")).strip_edges())
		if exact_applied:
			var mesh_block_exact := parent_node as MeshInstance3D
			mesh_block_exact.set_meta("roblox_mesh_id", mesh_id)
			mesh_block_exact.set_meta("roblox_texture_id", str(data.get("texture_id", "")).strip_edges())
			var mesh_scale_exact := _vector3_from_array(data.get("scale", []), Vector3.ONE)
			if _is_vector3_finite_and_limited(mesh_scale_exact, 100000.0):
				# FileMesh/SpecialMesh Scale multiplies the original mesh vertices.
				# The JSON loader restores those source vertices and their pivot, so
				# normalizing back to Scale would squash every asset to unit bounds.
				mesh_block_exact.scale = Vector3(
					_signed_scaled_axis(scale_factor, mesh_scale_exact.x),
					_signed_scaled_axis(scale_factor, mesh_scale_exact.y),
					_signed_scaled_axis(scale_factor, mesh_scale_exact.z)
				)
			var offset_exact := _vector3_from_array(data.get("offset", []), Vector3.ZERO)
			if offset_exact != Vector3.ZERO and _is_vector3_finite_and_limited(offset_exact, 10000.0):
				mesh_block_exact.position += mesh_block_exact.transform.basis.orthonormalized() * _roblox_local_vector_to_godot(offset_exact, scale_factor)
			_apply_mesh_vertex_color(mesh_block_exact, data.get("vertex_color", []))
			if studio != null and studio.has_method("_update_block_collision"):
				studio._update_block_collision(mesh_block_exact)
			return true
		if _apply_procedural_special_mesh_fallback(parent_node as MeshInstance3D, data, studio):
			return true
		parent_node.set_meta("roblox_mesh_deferred", true)
		parent_node.set_meta("roblox_mesh_id", mesh_id)
		parent_node.set_meta("roblox_texture_id", str(data.get("texture_id", "")).strip_edges())
		_apply_mesh_texture_to_parent(parent_node as MeshInstance3D, str(data.get("texture_id", "")).strip_edges(), false)
		_mesh_proxy_nodes_improved += 1
		return false
	var mesh_block := parent_node as MeshInstance3D
	var shape_name := _mesh_runtime_shape_name(roblox_class, int(data.get("mesh_type", 0)))
	if shape_name.is_empty():
		_apply_mesh_texture_to_parent(mesh_block, str(data.get("texture_id", "")).strip_edges(), false)
		_mesh_proxy_nodes_improved += 1
		return false
	var previous_material := mesh_block.get_active_material(0)
	mesh_block.mesh = _create_import_mesh_for_shape(shape_name)
	if previous_material != null:
		mesh_block.set_surface_override_material(0, previous_material)
	var mesh_scale := _vector3_from_array(data.get("scale", []), Vector3.ONE)
	if _is_vector3_finite_and_limited(mesh_scale, 100000.0):
		mesh_block.scale = Vector3(
			_signed_scaled_axis(mesh_block.scale.x, mesh_scale.x),
			_signed_scaled_axis(mesh_block.scale.y, mesh_scale.y),
			_signed_scaled_axis(mesh_block.scale.z, mesh_scale.z)
		)
	var offset := _vector3_from_array(data.get("offset", []), Vector3.ZERO)
	if offset != Vector3.ZERO and _is_vector3_finite_and_limited(offset, 10000.0):
		mesh_block.position += mesh_block.transform.basis.orthonormalized() * _roblox_local_vector_to_godot(offset, scale_factor)
	_apply_mesh_vertex_color(mesh_block, data.get("vertex_color", []))
	_apply_mesh_texture_to_parent(mesh_block, str(data.get("texture_id", "")).strip_edges(), false)
	mesh_block.set_meta("shape_type", shape_name)
	mesh_block.set_meta("roblox_mesh_applied", true)
	_ensure_imported_mesh_double_sided(mesh_block)
	_standard_mesh_nodes_applied += 1
	if studio != null and studio.has_method("_update_block_collision"):
		studio._update_block_collision(mesh_block)
	return true


func _apply_procedural_special_mesh_fallback(mesh_block: MeshInstance3D, data: Dictionary, studio: Node) -> bool:
	var mesh_id := str(data.get("mesh_id", "")).strip_edges()
	if mesh_id.is_empty():
		return false
	var props: Dictionary = {}
	if mesh_block.has_meta("roblox_properties") and mesh_block.get_meta("roblox_properties") is Dictionary:
		props = (mesh_block.get_meta("roblox_properties") as Dictionary).duplicate(true)
	props["Name"] = str(mesh_block.get_meta("block_name", mesh_block.name))
	props["MeshId"] = mesh_id
	var fallback_mesh: Mesh = _MeshProxy.proxy_mesh_for_part("SpecialMesh", props, str(mesh_block.get_meta("shape_type", "Box")))
	if fallback_mesh == null:
		return false
	var previous_material := mesh_block.get_active_material(0)
	mesh_block.mesh = fallback_mesh
	if previous_material != null:
		mesh_block.set_surface_override_material(0, previous_material)
	var mesh_scale := _vector3_from_array(data.get("scale", []), Vector3.ONE)
	if _is_vector3_finite_and_limited(mesh_scale, 100000.0):
		_set_mesh_target_dimensions(mesh_block, mesh_scale.abs() * scale_factor)
	var offset := _vector3_from_array(data.get("offset", []), Vector3.ZERO)
	if offset != Vector3.ZERO and _is_vector3_finite_and_limited(offset, 10000.0):
		mesh_block.position += mesh_block.transform.basis.orthonormalized() * _roblox_local_vector_to_godot(offset, scale_factor)
	_apply_mesh_vertex_color(mesh_block, data.get("vertex_color", []))
	_apply_mesh_texture_to_parent(mesh_block, str(data.get("texture_id", "")).strip_edges(), false)
	mesh_block.set_meta("roblox_mesh_applied", true)
	mesh_block.set_meta("roblox_mesh_procedural_fallback", true)
	mesh_block.set_meta("roblox_mesh_deferred", false)
	mesh_block.set_meta("roblox_mesh_id", mesh_id)
	mesh_block.set_meta("roblox_texture_id", str(data.get("texture_id", "")).strip_edges())
	_ensure_imported_mesh_double_sided(mesh_block)
	if studio != null and studio.has_method("_update_block_collision"):
		studio._update_block_collision(mesh_block)
	return true


func _apply_exact_import_mesh_if_needed(mesh_block: MeshInstance3D, roblox_class: String, props: Dictionary) -> bool:
	if not roblox_class in ["MeshPart", "UnionOperation", "NegateOperation", "IntersectOperation"]:
		return false
	var mesh_id := _resolve_part_mesh_content(roblox_class, props).strip_edges()
	var texture_id := _content_to_string(_prop(props, "TextureID", _prop(props, "TextureId", ""))).strip_edges()
	return _apply_exact_mesh_asset_to_block(mesh_block, mesh_id, texture_id)


func _apply_embedded_csg_hull_if_needed(mesh_block: MeshInstance3D, props: Dictionary) -> bool:
	var physical_data: Variant = _prop(props, "PhysicalConfigData", null)
	if physical_data == null:
		return false
	var mesh: ArrayMesh = _CsgPhysicsLoader.load_from_property(physical_data, _embedded_hull_cache)
	if mesh == null:
		return false
	var target_dimensions := mesh_block.scale.abs()
	mesh_block.mesh = mesh
	_set_mesh_target_dimensions(mesh_block, target_dimensions)
	var kind := str(mesh_block.get_meta("roblox_class", "UnionOperation"))
	mesh_block.set_meta("shape_type", kind if kind == "MeshPart" else "UnionOperation")
	mesh_block.set_meta("roblox_mesh_applied", true)
	mesh_block.set_meta("roblox_csg_embedded_hull", true)
	mesh_block.set_meta("roblox_proxy_geometry", false)
	mesh_block.set_meta("roblox_missing_exact_mesh", true)
	_ensure_imported_mesh_double_sided(mesh_block)
	_csg_fallback_nodes_preserved += 1
	return true


func _resolve_part_mesh_content(roblox_class: String, props: Dictionary) -> String:
	var mesh_id := _content_to_string(_prop(props, "MeshId", _prop(props, "MeshID", ""))).strip_edges()
	if not mesh_id.is_empty():
		return mesh_id
	if roblox_class in ["UnionOperation", "NegateOperation", "IntersectOperation"]:
		mesh_id = _content_to_string(_prop(props, "AssetId", _prop(props, "SourceAssetId", ""))).strip_edges()
	return mesh_id


func _apply_exact_mesh_asset_to_block(mesh_block: MeshInstance3D, mesh_content: String, texture_content: String = "") -> bool:
	var asset_id := AssetPolicy.asset_id(mesh_content)
	var mesh_path := _asset_paths.resolve("mesh", asset_id, _find_cached_mesh_json_asset)
	if mesh_path.is_empty():
		return false
	var mesh: Mesh = null
	if _mesh_asset_cache.has(mesh_path):
		mesh = _mesh_asset_cache[mesh_path]
	else:
		mesh = _MeshJsonLoader.load_mesh(mesh_path)
		if mesh != null:
			_mesh_asset_cache[mesh_path] = mesh
	if mesh == null:
		return false
	# The editor block starts as a unit primitive whose scale already equals
	# the requested Roblox Part.Size. Imported meshes can have arbitrary source
	# bounds, so normalize the instance transform to that target size.
	var target_dimensions := mesh_block.scale.abs()
	mesh_block.mesh = mesh
	_set_mesh_target_dimensions(mesh_block, target_dimensions)
	mesh_block.set_meta("shape_type", "MeshPart")
	mesh_block.set_meta("roblox_mesh_applied", true)
	mesh_block.set_meta("roblox_mesh_exact_asset", asset_id)
	mesh_block.set_meta("roblox_mesh_json_asset", _cache_file_name_from_path(mesh_path))
	mesh_block.set_meta("roblox_proxy_geometry", false)
	_apply_mesh_texture_to_parent(mesh_block, texture_content, true)
	_ensure_imported_mesh_double_sided(mesh_block)
	_exact_mesh_nodes_applied += 1
	return true


func _ensure_imported_mesh_double_sided(mesh_block: MeshInstance3D) -> void:
	if mesh_block == null or mesh_block.mesh == null:
		return
	var surface_count := maxi(1, mesh_block.mesh.get_surface_count())
	for surface_index in range(surface_count):
		var material := mesh_block.get_active_material(surface_index) as StandardMaterial3D
		if material == null:
			material = StandardMaterial3D.new()
		else:
			material = material.duplicate(true) as StandardMaterial3D
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		mesh_block.set_surface_override_material(surface_index, material)


func _apply_material_to_mesh_surfaces(mesh_block: MeshInstance3D, material: Material) -> void:
	if mesh_block == null or material == null:
		return
	var surface_count := maxi(1, mesh_block.mesh.get_surface_count() if mesh_block.mesh != null else 1)
	for surface_index in range(surface_count):
		mesh_block.set_surface_override_material(surface_index, material)
	_Materials.sync_texture_scale(mesh_block, scale_factor)


func _set_mesh_target_dimensions(mesh_block: MeshInstance3D, target_dimensions: Vector3) -> void:
	if mesh_block == null or mesh_block.mesh == null:
		return
	var bounds := mesh_block.mesh.get_aabb().size.abs()
	mesh_block.scale = Vector3(
		target_dimensions.x / maxf(bounds.x, 0.0001),
		target_dimensions.y / maxf(bounds.y, 0.0001),
		target_dimensions.z / maxf(bounds.z, 0.0001)
	)


func _roblox_local_vector_to_godot(value: Vector3, scale: float) -> Vector3:
	return Vector3(value.x * scale, value.y * scale, -value.z * scale)


func _apply_import_meshpart_proxy_if_needed(mesh_block: MeshInstance3D, roblox_class: String, props: Dictionary, shape_name: String) -> void:
	if not roblox_class in ["MeshPart", "UnionOperation", "NegateOperation", "IntersectOperation"]:
		return
	var mesh_content := _resolve_part_mesh_content(roblox_class, props).strip_edges()
	var asset_id := _sanitize_asset_id(mesh_content)
	mesh_block.set_meta("roblox_mesh_id", mesh_content)
	if not asset_id.is_empty():
		mesh_block.set_meta("roblox_asset_id", asset_id)
	if _is_csg_operation_class(roblox_class):
		# Roblox CSG operations keep their AssetId as the source of truth. If
		# the private solid mesh cannot be downloaded, keep a clean editable
		# fallback body instead of flagging the object as a broken mesh.
		mesh_block.set_meta("roblox_csg_asset_id", asset_id)
		mesh_block.set_meta("roblox_csg_fallback", true)
		mesh_block.set_meta("roblox_missing_exact_mesh", false)
		mesh_block.set_meta("roblox_proxy_geometry", false)
		mesh_block.set_meta("shape_type", shape_name if not shape_name.is_empty() else "Box")
		_csg_fallback_nodes_preserved += 1
		return
	mesh_block.set_meta("roblox_missing_exact_mesh", true)
	mesh_block.set_meta("roblox_proxy_geometry", true)
	mesh_block.set_meta("roblox_asset_unavailable", true)
	_mesh_proxy_nodes_improved += 1


func _is_csg_operation_class(roblox_class: String) -> bool:
	return roblox_class in ["UnionOperation", "NegateOperation", "IntersectOperation"]


func _apply_mesh_texture_to_parent(mesh_block: MeshInstance3D, texture_content: String, use_mesh_uvs: bool = false) -> void:
	if mesh_block == null or texture_content.strip_edges().is_empty():
		return
	var texture_path := _resolve_exact_texture_content_to_local_path(texture_content)
	if texture_path.is_empty():
		return
	var texture := _load_texture_from_path(texture_path)
	if texture == null:
		return
	var surface_count := maxi(1, mesh_block.mesh.get_surface_count() if mesh_block.mesh != null else 1)
	for surface_index in range(surface_count):
		var material := mesh_block.get_active_material(surface_index) as StandardMaterial3D
		if material == null:
			material = StandardMaterial3D.new()
		else:
			material = material.duplicate(true) as StandardMaterial3D
		material.albedo_texture = texture
		material.uv1_triplanar = not use_mesh_uvs
		if not use_mesh_uvs:
			material.uv1_scale = Vector3(1.0, 1.0, 1.0)
		if material.albedo_color.a >= 0.99:
			material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		mesh_block.set_surface_override_material(surface_index, material)


func _apply_mesh_vertex_color(mesh_block: MeshInstance3D, raw_vertex_color: Variant) -> void:
	var vertex_color := _vector3_from_array(raw_vertex_color, Vector3.ONE)
	if vertex_color == Vector3.ONE:
		return
	var surface_count := maxi(1, mesh_block.mesh.get_surface_count() if mesh_block.mesh != null else 1)
	for surface_index in range(surface_count):
		var material := mesh_block.get_active_material(surface_index) as StandardMaterial3D
		if material == null:
			continue
		material = material.duplicate(true) as StandardMaterial3D
		material.albedo_color = Color(
			clampf(material.albedo_color.r * vertex_color.x, 0.0, 1.0),
			clampf(material.albedo_color.g * vertex_color.y, 0.0, 1.0),
			clampf(material.albedo_color.b * vertex_color.z, 0.0, 1.0),
			material.albedo_color.a
		)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh_block.set_surface_override_material(surface_index, material)


func _signed_scaled_axis(base_value: float, multiplier: float) -> float:
	var value := base_value * multiplier
	var sign_value := -1.0 if value < 0.0 else 1.0
	var magnitude := clampf(absf(value), 0.02, MAX_IMPORT_SCALE_ABS)
	return magnitude * sign_value


func _mesh_runtime_shape_name(roblox_class: String, mesh_type: int) -> String:
	match roblox_class:
		"BlockMesh":
			return "Box"
		"CylinderMesh":
			return "Cylinder"
		"SpecialMesh":
			match mesh_type:
				0, 1, 5, 6:
					return "Box"
				2, 7, 9, 10:
					return "Wedge"
				8:
					return "Pyramid"
				11:
					return "CornerWedge"
				3:
					return "Sphere"
				4:
					return "Cylinder"
				_:
					return ""
	return ""


func _create_import_mesh_for_shape(shape_name: String) -> Mesh:
	match shape_name:
		"Sphere":
			return SphereMesh.new()
		"Cylinder":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 32
			return cylinder
		"Wedge":
			return _WedgeBuilder.build_wedge(Vector3.ONE)
		"CornerWedge":
			return _WedgeBuilder.build_corner_wedge(Vector3.ONE)
		"Pyramid":
			return _WedgeBuilder.build_pyramid(Vector3.ONE)
		"Truss":
			return _WedgeBuilder.build_truss(Vector3(2.0, 12.0, 2.0), true)
		_:
			return BoxMesh.new()


func _build_script_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var data := _base_runtime_object(ref_id, roblox_class, props, parent_map, block_map, instances)
	data["lua_source"] = str(_prop(props, "Source", ""))
	return data


func _base_runtime_object(ref_id: String, roblox_class: String, props: Dictionary, parent_map: Dictionary,
		block_map: Dictionary, instances: Dictionary) -> Dictionary:
	var transform := _infer_instance_transform(ref_id, props, parent_map, block_map)
	var rot := transform.basis.get_euler()
	return {
		"class": roblox_class,
		"name": str(_prop(props, "Name", roblox_class)),
		"roblox_ref": ref_id,
		"parent_ref": str(parent_map.get(ref_id, "")),
		"parent_class": _class_of_ref(str(parent_map.get(ref_id, "")), instances),
		"px": snappedf(transform.origin.x, 0.001),
		"py": snappedf(transform.origin.y, 0.001),
		"pz": snappedf(transform.origin.z, 0.001),
		"rx": snappedf(rad_to_deg(rot.x), 0.001),
		"ry": snappedf(rad_to_deg(rot.y), 0.001),
		"rz": snappedf(rad_to_deg(rot.z), 0.001),
	}


func _infer_instance_transform(ref_id: String, props: Dictionary, parent_map: Dictionary, block_map: Dictionary) -> Transform3D:
	var cf: Variant = _prop(props, "CFrame", null)
	if cf != null:
		return _cframe_to_transform(cf, scale_factor)
	var parent_ref := str(parent_map.get(ref_id, ""))
	if block_map.has(parent_ref):
		var parent_node: Node3D = block_map[parent_ref]
		if parent_node != null and is_instance_valid(parent_node):
			return parent_node.transform
	return Transform3D.IDENTITY


func _create_runtime_object_preview_node(data: Dictionary) -> Node3D:
	var roblox_class := str(data.get("class", "RuntimeObject"))
	if roblox_class in ["Decal","Texture"]:
		var face:=preload("res://addons/roblox_runtime/roblox_face_texture.gd").new()
		face.load_runtime_record(data)
		return face
	var runtime_node: Node3D
	match roblox_class:
		"PointLight", "SurfaceLight":
			var light := OmniLight3D.new()
			light.light_color = _color_from_data(data)
			light.light_energy = float(data.get("brightness", 1.0)) * 2.0
			light.omni_range = float(data.get("range", 8.0))
			runtime_node = light
		"SpotLight":
			var light := SpotLight3D.new()
			light.light_color = _color_from_data(data)
			light.light_energy = float(data.get("brightness", 1.0)) * 2.0
			light.spot_range = float(data.get("range", 8.0))
			light.spot_angle = float(data.get("angle", 45.0))
			runtime_node = light
		"Sound":
			var player := AudioStreamPlayer3D.new()
			player.volume_db = linear_to_db(maxf(float(data.get("volume", 1.0)), 0.0001))
			player.stream = preload("res://addons/roblox_runtime/audio_file_loader.gd").load_stream(str(data.get("resolved_path", "")), not bool(data.get("looped", false)))
			runtime_node = player
		"ParticleEmitter", "Fire", "Smoke", "Sparkles":
			var particles := GPUParticles3D.new()
			particles.amount = maxi(1, int(data.get("rate", 16.0)))
			particles.emitting = bool(data.get("enabled", true))
			runtime_node = particles
		"Camera":
			var cam := Camera3D.new()
			cam.fov = float(data.get("fov", 70.0))
			runtime_node = cam
		_:
			runtime_node = Node3D.new()
	runtime_node.name = _safe_name(data.get("name", roblox_class))
	var source_properties: Variant = data.get("properties")
	var authored_name: Variant = source_properties.get("Name") if source_properties is Dictionary else null
	runtime_node.set_meta("Name", str(authored_name if authored_name is String else data.get("name", roblox_class)))
	runtime_node.position = Vector3(float(data.get("px", 0.0)), float(data.get("py", 0.0)), float(data.get("pz", 0.0)))
	runtime_node.rotation_degrees = Vector3(float(data.get("rx", 0.0)), float(data.get("ry", 0.0)), float(data.get("rz", 0.0)))
	runtime_node.add_to_group(RUNTIME_OBJECT_GROUP)
	var is_metadata_only := str(data.get("status", "")) == "metadata_only"
	runtime_node.set_meta("runtime_object_data", data.duplicate(not is_metadata_only))
	if is_metadata_only:
		var properties_variant: Variant = data.get("properties", {})
		if properties_variant is Dictionary:
			runtime_node.set_meta("roblox_properties", properties_variant)
	if runtime_node is GPUParticles3D:
		runtime_node.set_meta("roblox_class", roblox_class)
		runtime_node.set_meta("roblox_properties", data.get("properties", {"Enabled": data.get("enabled", true), "Rate": data.get("rate", 16)}))
		preload("res://addons/roblox_runtime/roblox_particles.gd").configure(runtime_node)
	runtime_node.set_meta("roblox_class", roblox_class)
	if data.has("ref"):
		runtime_node.set_meta("roblox_ref", str(data.get("ref", "")))
	if data.has("parent_ref"):
		runtime_node.set_meta("roblox_parent_ref", str(data.get("parent_ref", "")))
	return runtime_node


func _decal_size_from_data(data: Dictionary) -> Vector3:
	var parent_scale := _vector3_from_array(data.get("parent_scale", []), Vector3(4.0, 4.0, 4.0))
	return Vector3(
		maxf(absf(parent_scale.x), 0.5),
		maxf(absf(parent_scale.y), 0.5),
		maxf(absf(parent_scale.z), 0.5)
	) + Vector3(0.08, 0.08, 0.08)


func _apply_lighting(studio: Node, props: Dictionary) -> void:
	var brightness := float(_prop(props, "Brightness", 2.0))
	var hour := _hour_from_lighting_props(props)
	var ambient := _Materials._color_from_array(_prop(props, "Ambient", [0.45, 0.50, 0.58]))
	var outdoor := _Materials._color_from_array(_prop(props, "OutdoorAmbient", [0.55, 0.65, 0.78]))
	var fog_color := _Materials._color_from_array(_prop(props, "FogColor", [0.62, 0.76, 0.95]))
	var sun: DirectionalLight3D = studio.get("sun_light")
	if sun != null and is_instance_valid(sun):
		sun.light_energy = preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").sun_energy(brightness)
		sun.light_color = preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").sun_color()
		sun.shadow_enabled = bool(_prop(props, "GlobalShadows", true))
		preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").apply_sun_direction(sun,hour,float(_prop(props,"GeographicLatitude",41.733)))
	var env := _ensure_studio_environment(studio)
	if env != null:
		var fog_start := float(_prop(props, "FogStart", 0.0))
		var fog_end := float(_prop(props, "FogEnd", 100000.0))
		var use_fog := fog_end > fog_start and fog_end < 50000.0
		var sky_color := _roblox_sky_color_for_hour(hour).lerp(fog_color, 0.08 if use_fog else 0.0)
		_RobloxSky.apply_implicit_default(env,hour,sky_color)
		env.background_color = sky_color
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").ambient_color(ambient,outdoor)
		preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").apply_environment(env,props)
		env.glow_enabled = false
		env.glow_intensity = 0.0
		env.glow_bloom = 0.0
		env.set("fog_enabled", use_fog)
		env.set("fog_light_color", fog_color)
		env.set("fog_sky_affect", 0.08)
		if use_fog:
			env.set("fog_density", clampf(1.0 / maxf(fog_end - fog_start, 1.0), 0.000005, 0.02))
	if is_instance_valid(studio):
		studio.set_meta("roblox_lighting_properties", props.duplicate(true))
	var slider: HSlider = studio.get("time_slider")
	if slider != null and is_instance_valid(slider):
		slider.set_value_no_signal(hour)


func _apply_sky(studio: Node, props: Dictionary) -> void:
	if is_instance_valid(studio):
		studio.set_meta("roblox_sky_properties", props.duplicate(true))
	var env := _ensure_studio_environment(studio)
	if env == null:
		return
	var fallback_color := env.background_color if env.background_mode == Environment.BG_SKY else Color(0.54, 0.78, 0.98)
	if not _RobloxSky.apply_skybox_from_properties(env, props, fallback_color):
		_apply_roblox_procedural_sky(env, fallback_color)
	# A Sky controls the backdrop, not Lighting.Ambient. Do not replace the
	# authored lighting with a blue tint simply because a skybox was imported.
	if not studio.has_meta("roblox_lighting_properties"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.56, 0.66, 0.78)
		env.ambient_light_energy = maxf(env.ambient_light_energy, 0.52)


func _apply_atmosphere(studio: Node, props: Dictionary) -> void:
	if is_instance_valid(studio):
		studio.set_meta("roblox_atmosphere_properties", props.duplicate(true))
	var env := _ensure_studio_environment(studio)
	if env == null:
		return
	var atmosphere_color := _Materials._color_from_array(_prop(props, "Color", [0.78, 0.78, 0.78]))
	var density := clampf(float(_prop(props, "Density", 0.0)), 0.0, 1.0)
	var sky_color := Color(0.54, 0.78, 0.98).lerp(atmosphere_color, density * 0.18)
	var sky_props: Dictionary = studio.get_meta("roblox_sky_properties", {}) if is_instance_valid(studio) and studio.get_meta("roblox_sky_properties", {}) is Dictionary else {}
	if sky_props.is_empty() or not _RobloxSky.apply_skybox_from_properties(env, sky_props, sky_color):
		_apply_roblox_procedural_sky(env, sky_color)
	env.set("fog_light_color", atmosphere_color)
	env.set("fog_sky_affect", clampf(0.05 + density * 0.24, 0.0, 0.38))


func _apply_lighting_effect(studio: Node, roblox_class: String, props: Dictionary) -> void:
	if is_instance_valid(studio):
		studio.set_meta("roblox_%s_properties" % roblox_class.to_lower(), props.duplicate(true))
	var env := _ensure_studio_environment(studio)
	if env == null:
		return
	match roblox_class:
		"BloomEffect":
			env.glow_enabled = bool(_prop(props, "Enabled", true))
			env.glow_intensity = clampf(float(_prop(props, "Intensity", 0.35)), 0.0, 2.0)
			env.glow_bloom = clampf(float(_prop(props, "Size", 24.0)) / 160.0, 0.02, 0.45)
		"SunRaysEffect":
			if bool(_prop(props, "Enabled", true)):
				env.glow_enabled = true
				env.glow_intensity = maxf(env.glow_intensity, clampf(float(_prop(props, "Intensity", 0.02)) * 8.0, 0.02, 0.25))
		"ColorCorrectionEffect":
			if bool(_prop(props, "Enabled", true)):
				var tint := _Materials._color_from_array(_prop(props, "TintColor", [1.0, 1.0, 1.0]))
				env.adjustment_enabled = true
				env.adjustment_brightness = clampf(1.0 + float(_prop(props, "Brightness", 0.0)), 0.1, 3.0)
				env.adjustment_contrast = clampf(1.0 + float(_prop(props, "Contrast", 0.0)), 0.1, 3.0)
				env.adjustment_saturation = clampf(1.0 + float(_prop(props, "Saturation", 0.0)), 0.0, 3.0)
				env.adjustment_color_correction = null
				env.ambient_light_color = env.ambient_light_color.lerp(tint, 0.08)
		"ColorGradingEffect":
			if bool(_prop(props, "Enabled", true)):
				var preset := int(_prop(props, "TonemapperPreset", 0))
				if preset == 1:
					# Roblox Retro deliberately has softer contrast and saturation.
					env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
					env.adjustment_enabled = true
					env.adjustment_contrast = minf(env.adjustment_contrast, 0.94)
					env.adjustment_saturation = minf(env.adjustment_saturation, 0.92)
				else:
					env.tonemap_mode = Environment.TONE_MAPPER_ACES


func _ensure_studio_environment(studio: Node) -> Environment:
	var env_node := _find_studio_world_environment(studio)
	if env_node == null:
		return null
	if env_node.environment == null:
		env_node.environment = Environment.new()
	else:
		var local_env := env_node.environment.duplicate(true) as Environment
		if local_env != null:
			env_node.environment = local_env
	env_node.environment.resource_local_to_scene = true
	return env_node.environment


func _find_studio_world_environment(studio: Node) -> WorldEnvironment:
	if not is_instance_valid(studio):
		return null
	for path in ["SubViewportContainer/SubViewport/World3D/WorldEnvironment", "WorldEnvironment"]:
		var node := studio.get_node_or_null(path)
		if node is WorldEnvironment:
			return node as WorldEnvironment
	return _find_world_environment_recursive(studio)


func _find_world_environment_recursive(root: Node) -> WorldEnvironment:
	for child in root.get_children():
		if child is WorldEnvironment:
			return child as WorldEnvironment
		var nested := _find_world_environment_recursive(child)
		if nested != null:
			return nested
	return null


func _roblox_sky_color_for_hour(hour: float) -> Color:
	var t := clampf(absf(hour - 12.0) / 12.0, 0.0, 1.0)
	var noon := Color(0.52, 0.76, 0.96)
	var evening := Color(0.38, 0.50, 0.74)
	return noon.lerp(evening, t * 0.55)


func _apply_roblox_procedural_sky(env: Environment, sky_color: Color) -> void:
	if env == null:
		return
	_RobloxSky.apply_to_environment(env, sky_color)


func _hour_from_time_of_day(value: String) -> float:
	return preload("res://addons/roblox_runtime/roblox_lighting_profile.gd").hour_from_time_of_day(value)

func _hour_from_lighting_props(props: Dictionary) -> float:
	if props.has("ClockTime"):
		return clampf(float(_prop(props, "ClockTime", 14.0)), 0.0, 24.0)
	return _hour_from_time_of_day(str(_prop(props, "TimeOfDay", "14:00:00")))


static func _roblox_class_to_shape(roblox_class: String, props: Dictionary) -> String:
	match roblox_class:
		"Part":
			var shape: Variant = _prop_static(props, "Shape", _prop_static(props, "shape", 1))
			if RobloxCylinder.is_shape(shape):
				return "Cylinder"
			return "Sphere" if str(shape) in ["0", "0.0", "Ball", "Enum.PartType.Ball"] else "Box"
		"WedgePart":
			return "Wedge"
		"CornerWedgePart":
			return "CornerWedge"
		"TrussPart":
			return "Truss"
		"SpawnLocation":
			return "Spawn"
		_:
			return "Box"


func _cframe_to_transform(cf: Variant, scale: float) -> Transform3D:
	if cf == null or typeof(cf) != TYPE_DICTIONARY:
		return Transform3D.IDENTITY
	var cfd: Dictionary = cf
	var pos: Array = cfd.get("position", [0.0, 0.0, 0.0])
	var rot: Array = cfd.get("rotation", [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]])
	var r0: Array = rot[0] if rot.size() > 0 and rot[0] is Array else [1.0, 0.0, 0.0]
	var r1: Array = rot[1] if rot.size() > 1 and rot[1] is Array else [0.0, 1.0, 0.0]
	var r2: Array = rot[2] if rot.size() > 2 and rot[2] is Array else [0.0, 0.0, 1.0]
	var basis := Basis(
		Vector3(_array_float(r0, 0, 1.0), _array_float(r1, 0, 0.0), -_array_float(r2, 0, 0.0)),
		Vector3(_array_float(r0, 1, 0.0), _array_float(r1, 1, 1.0), -_array_float(r2, 1, 0.0)),
		Vector3(-_array_float(r0, 2, 0.0), -_array_float(r1, 2, 0.0), _array_float(r2, 2, 1.0))
	)
	if _is_basis_import_safe(basis) and absf(basis.determinant()) > 0.001:
		basis = basis.orthonormalized()
	var origin := Vector3(
		_array_float(pos, 0, 0.0) * scale,
		_array_float(pos, 1, 0.0) * scale,
		-_array_float(pos, 2, 0.0) * scale
	)
	return Transform3D(basis, origin)


func _is_transform_import_safe(transform: Transform3D) -> bool:
	return _is_basis_import_safe(transform.basis) and _is_vector3_finite_and_limited(transform.origin, MAX_IMPORT_POSITION_ABS)


func _is_basis_import_safe(basis: Basis) -> bool:
	return (
		_is_vector3_finite_and_limited(basis.x, MAX_IMPORT_BASIS_ABS)
		and _is_vector3_finite_and_limited(basis.y, MAX_IMPORT_BASIS_ABS)
		and _is_vector3_finite_and_limited(basis.z, MAX_IMPORT_BASIS_ABS)
	)


func _is_vector3_finite_and_limited(value: Vector3, max_abs_value: float) -> bool:
	return (
		_is_finite_number(value.x)
		and _is_finite_number(value.y)
		and _is_finite_number(value.z)
		and absf(value.x) <= max_abs_value
		and absf(value.y) <= max_abs_value
		and absf(value.z) <= max_abs_value
	)


func _is_finite_number(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)


func _array_float(values: Array, index: int, fallback: float) -> float:
	if index < 0 or index >= values.size():
		return fallback
	return _safe_float(values[index], fallback)


func _safe_float(value: Variant, fallback: float) -> float:
	if value == null:
		return fallback
	match typeof(value):
		TYPE_FLOAT, TYPE_INT:
			return float(value)
		TYPE_STRING:
			var text := str(value).strip_edges()
			if text.is_valid_float():
				return text.to_float()
			return fallback
		_:
			return fallback


func _get_vector3(props: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var v: Variant = _prop(props, key, null)
	if v == null:
		return fallback
	if v is Array:
		var a := v as Array
		return Vector3(
			_array_float(a, 0, fallback.x),
			_array_float(a, 1, fallback.y),
			_array_float(a, 2, fallback.z)
		)
	if v is Vector3:
		return v
	if v is Dictionary:
		return Vector3(
			_safe_float(v.get("x", fallback.x), fallback.x),
			_safe_float(v.get("y", fallback.y), fallback.y),
			_safe_float(v.get("z", fallback.z), fallback.z)
		)
	return fallback


func _get_part_size_vector3(props: Dictionary, roblox_class: String = "Part") -> Vector3:
	for key in ["Size", "size", "ExtentsSize", "InitialSize"]:
		var value := _get_vector3(props, key, Vector3.ZERO)
		if value != Vector3.ZERO and _is_vector3_finite_and_limited(value, MAX_IMPORT_SCALE_ABS / maxf(scale_factor, 0.001)):
			return value
	for key in props:
		if str(key).to_lower().trim_suffix("_xml") in ["size", "extentssize", "initialsize"]:
			return Vector3.ZERO
	# XML can omit a default. Constructor sizes (reflection DB 0.741.19)
	# are not the ribbon's Insert dimensions or the minimum visual size.
	if roblox_class in ["CornerWedgePart", "TrussPart"]:
		return Vector3(2, 2, 2)
	return Vector3(4, 1.2, 2)


func _vector3_from_array(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array:
		var arr := value as Array
		return Vector3(
			_array_float(arr, 0, fallback.x),
			_array_float(arr, 1, fallback.y),
			_array_float(arr, 2, fallback.z)
		)
	if value is Dictionary:
		var dict := value as Dictionary
		return Vector3(
			_safe_float(dict.get("x", fallback.x), fallback.x),
			_safe_float(dict.get("y", fallback.y), fallback.y),
			_safe_float(dict.get("z", fallback.z), fallback.z)
		)
	return fallback


func _resolve_sound_content_to_local_path(content: Variant) -> String:
	var source := _content_to_string(content).strip_edges()
	return _asset_paths.resolve("sound", source, _lookup_sound_source)


func _lookup_sound_source(source: String) -> String:
	var id := AssetPolicy.asset_id(source)
	if not id.is_empty(): return _find_cached_sound_asset(id)
	var path := AssetPolicy.builtin_relative(source, AssetPolicy.SOUNDS)
	if path.is_empty(): return ""
	var candidate := AssetPolicy.BUILTIN.path_join(path)
	return candidate if FileAccess.file_exists(candidate) or ResourceLoader.exists(candidate, "AudioStream") else ""


func _resolve_texture_content_to_local_path(content: Variant) -> String:
	var source := _content_to_string(content).strip_edges()
	return _asset_paths.resolve("texture", source, _lookup_texture_source)


func _lookup_texture_source(source: String) -> String:
	var id := AssetPolicy.asset_id(source)
	return _find_cached_texture_asset(id) if not id.is_empty() else AssetPolicy.builtin_texture(source)


func _resolve_exact_texture_content_to_local_path(content: Variant) -> String:
	var source := _content_to_string(content).strip_edges()
	return _asset_paths.resolve("exact_texture", source, _lookup_exact_texture_source)


func _lookup_exact_texture_source(source: String) -> String:
	var id := AssetPolicy.asset_id(source)
	return _find_cached_exact_texture_asset(id) if not id.is_empty() else AssetPolicy.builtin_texture(source)


func _find_cached_sound_asset(asset_id: String) -> String:
	if asset_id.is_empty():
		return ""
	for ext in SOUND_CACHE_EXTENSIONS_CSV.split(","):
		for base in _asset_lookup_roots:
			var candidate := "%s/%s.%s" % [base, asset_id, ext]
			if preload("res://addons/roblox_runtime/audio_file_loader.gd").has_audio_header(candidate):
				return candidate
	return ""


func _find_cached_mesh_json_asset(asset_id: String) -> String:
	if asset_id.is_empty():
		return ""
	for base in _asset_lookup_roots:
		var candidate := "%s/%s.mesh.json" % [base, asset_id]
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func _find_cached_texture_asset(asset_id: String) -> String:
	if asset_id.is_empty():
		return ""
	for ext in ["asset.png", "asset.jpg", "asset.jpeg", "asset.webp", "exact.png", "exact.jpg", "exact.webp", "png", "jpg", "jpeg", "webp"]:
		for base in _asset_lookup_roots:
			var candidate := "%s/%s.%s" % [base, asset_id, ext]
			if _texture_file_has_supported_magic(candidate):
				return candidate
	return ""


func _texture_file_has_supported_magic(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	if path.begins_with("res://"):
		var resource := load(path)
		return resource is Texture2D
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var bytes := file.get_buffer(mini(file.get_length(), 16))
	file.close()
	return (
		bytes.size() >= 8 and bytes.slice(0, 8) == PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
	) or (
		bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF
	) or (
		bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP"
	)


func _find_cached_exact_texture_asset(asset_id: String) -> String:
	if asset_id.is_empty():
		return ""
	for ext in [
		"asset.png", "asset.jpg", "asset.jpeg", "asset.webp",
		"exact.png", "exact.jpg", "exact.webp",
		"png", "jpg", "jpeg", "webp"
	]:
		for base in _asset_lookup_roots:
			var candidate := "%s/%s.%s" % [base, asset_id, ext]
			if _texture_file_has_supported_magic(candidate):
				return candidate
	return ""


func _cache_file_name_from_path(path: String) -> String:
	if path.begins_with(SOUND_CACHE_DIR + "/"):
		return path.substr((SOUND_CACHE_DIR + "/").length())
	return path.get_file()


func _load_runtime_texture(data: Dictionary) -> Texture2D:
	var texture_path := str(data.get("resolved_path", "")).strip_edges()
	if texture_path.is_empty():
		texture_path = _resolve_texture_content_to_local_path(data.get("texture", ""))
	if texture_path.is_empty():
		return null
	return _load_texture_from_path(texture_path)


func _load_texture_from_path(texture_path: String) -> Texture2D:
	if texture_path.strip_edges().is_empty():
		return null
	if texture_path.begins_with("res://"):
		var resource := load(texture_path)
		if resource is Texture2D:
			return resource as Texture2D
	return preload("res://autoload/map_media_stream.gd").service().request_texture(texture_path)


func _content_to_string(value: Variant) -> String:
	if value == null:
		return ""
	if value is String:
		return value
	if value is Dictionary:
		var d: Dictionary = value
		for key in ["uri", "Uri", "value", "url", "path", "asset_id", "id"]:
			var candidate := str(d.get(key, "")).strip_edges()
			if not candidate.is_empty():
				return candidate
	if value is Array:
		var a := value as Array
		if not a.is_empty():
			return _content_to_string(a[0])
	return str(value)


static func _sanitize_asset_id(value: String) -> String:
	var out := ""
	for i in range(value.length()):
		var ch := value.substr(i, 1)
		if ch >= "0" and ch <= "9":
			out += ch
	return out


func _is_global_sound(ref_id: String, parent_map: Dictionary, instances: Dictionary) -> bool:
	if _has_ancestor_class(ref_id, parent_map, instances, ["SoundService"]):
		return true
	var parent_ref := str(parent_map.get(ref_id, ""))
	return parent_ref.is_empty() or parent_ref == "-1"


func _has_ancestor_class(ref_id: String, parent_map: Dictionary, instances: Dictionary, classes: Array[String]) -> bool:
	var cursor := ref_id
	var guard := 0
	while parent_map.has(cursor) and guard < 128:
		cursor = str(parent_map.get(cursor, ""))
		if cursor == "-1" or cursor.is_empty():
			return false
		if classes.has(_class_of_ref(cursor, instances)):
			return true
		guard += 1
	return false


func _class_of_ref(ref_id: String, instances: Dictionary) -> String:
	if instances.has(ref_id):
		return _instance_class(instances[ref_id])
	return ""


func _color_from_data(data: Dictionary) -> Color:
	return _Materials._color_from_array(data.get("color", [1.0, 1.0, 1.0]))


func _prop(props: Dictionary, key: String, fallback: Variant = null) -> Variant:
	return _prop_static(props, key, fallback)


static func _prop_static(props: Dictionary, key: String, fallback: Variant = null) -> Variant:
	if props.has(key):
		return _runtime_safe_import_value(props[key])
	var lower := key.to_lower()
	if props.has(lower):
		return _runtime_safe_import_value(props[lower])
	for candidate in props.keys():
		if str(candidate).to_lower().trim_suffix("_xml") == lower:
			return _runtime_safe_import_value(props[candidate])
	return fallback


static func _safe_name(raw: Variant) -> String:
	var name := str(raw).strip_edges()
	if name.is_empty():
		name = "Instance"
	return name.replace("/", "_").replace("\\", "_").replace(":", "_")


static func _is_part_class(roblox_class: String) -> bool:
	return roblox_class in [
		"Part", "WedgePart", "CornerWedgePart", "TrussPart",
		"SpawnLocation", "VehicleSeat", "Seat", "MeshPart",
		"UnionOperation", "NegateOperation", "IntersectOperation",
	]


static func _is_structural_class(roblox_class: String) -> bool:
	return roblox_class in [
		"DataModel", "Workspace", "WorldRoot", "Model", "Folder", "Instance",
		"ReplicatedStorage", "ServerStorage", "StarterGui", "StarterPack",
		"StarterPlayer", "Players", "Teams", "Chat", "SoundService",
		"Configuration", "Humanoid", "HumanoidDescription", "Attachment",
		"Accessory", "AccessoryDescription", "Animator", "Animation",
		"AnimationController", "Keyframe", "KeyframeSequence", "Pose",
		"AvatarSettings", "BodyColors", "BodyPartDescription",
		"BubbleChatConfiguration", "ChannelTabsConfiguration",
		"ChatInputBarConfiguration", "ChatWindowConfiguration",
		"AssetService", "CSGDictionaryService", "MaterialService",
		"BindableFunction", "CollectionService", "ContextActionService",
		"CookiesService", "DataStoreService", "Debris", "GamePassService",
		"HttpService", "InsertService", "LocalizationService", "LodDataService",
		"LuaWebService", "NonReplicatedCSGDictionaryService",
		"PermissionsService", "PhysicsService", "PlayerEmulatorService",
		"ProcessInstancePhysicsService", "ProximityPromptService",
		"ReplicatedFirst", "ScriptService", "Selection", "SerializationService",
		"ServerScriptService", "ServiceVisibilityService", "TeleportService",
		"Terrain", "TestService", "TextChatService", "TimerService",
		"TouchInputService", "TweenService", "UGCAvatarService", "VRService",
		"VideoCaptureService", "VideoService", "VirtualInputManager",
		"VoiceChatService",
		"StarterCharacterScripts", "StarterPlayerScripts", "StudioData",
		"DepthOfFieldEffect", "ColorCorrectionEffect", "ColorGradingEffect",
		"ImageLabel", "UICorner", "UIGradient", "UIPadding",
		"ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel",
		"TextButton", "TextBox", "ImageButton", "ScrollingFrame",
		"ViewportFrame", "CanvasGroup", "UIListLayout", "UIGridLayout",
		"UIAspectRatioConstraint", "UIScale", "UIStroke",
		"UISizeConstraint", "UITextSizeConstraint",
		"Shirt", "Pants", "ShirtGraphic", "Tool", "HopperBin", "Backpack",
		"StringValue", "NumberValue", "Vector3Value", "CFrameValue",
		"BoolValue", "IntValue", "ObjectValue", "BrickColorValue", "Color3Value",
		"RemoteEvent", "RemoteFunction", "BindableEvent", "BindableFunction",
		"ClickDetector", "ProximityPrompt", "PackageLink",
		"Weld", "ManualWeld", "WeldConstraint", "Motor6D", "Snap", "Motor",
		"RotateP", "RotateV",
		"HingeConstraint", "BallSocketConstraint", "SpringConstraint",
		"SpecialMesh", "BlockMesh", "CylinderMesh",
	]
