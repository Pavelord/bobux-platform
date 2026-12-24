extends RefCounted
## Advisory optional-media priority only. Never decides whether collision,
## geometry, scripts, or server state can be skipped.
const FIELD := "bobux_media_priority_v1"
const EARLY := 0
const NORMAL := 1
const DISTANT := 2
const STREAMING := preload("res://addons/roblox_runtime/roblox_streaming_index.gd")
const ASSETS := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
const TEXTURES := preload("res://addons/roblox_runtime/roblox_texture_assets.gd")
const VISUAL_KEYS := ["Image", "ImageContent", "HoverImage", "PressedImage", "Texture", "TextureID", "TextureId", "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap", "ColorMapContent", "NormalMapContent", "RoughnessMapContent", "MetalnessMapContent"]

static func build(payload: Dictionary) -> Dictionary:
	var manifest: Dictionary = payload.get("roblox_manifest", {}) if payload.get("roblox_manifest") is Dictionary else {}
	var urls: Dictionary = payload.get("mode_asset_urls", {}) if payload.get("mode_asset_urls") is Dictionary else {}
	var scale := _number(manifest.get("stud_scale", 1.0), 1.0)
	if not is_finite(scale) or scale <= 0.0: return {}
	var settings := STREAMING.manifest_settings(manifest, scale)
	if settings.is_empty() or urls.is_empty(): return {}
	var blocks: Array = payload.get("blocks", []) if payload.get("blocks") is Array else []
	var spawns: Array[Vector3] = []
	for item in blocks:
		if item is Dictionary and (item.get("shape") == "Spawn" or item.get("is_spawn") == true or item.get("roblox_class") == "SpawnLocation"):
			var center := _center(item)
			if center.is_finite(): spawns.append(center)
	# Multiple team/checkpoint spawns have no one universally preferred region.
	# Unknown spawn, many spawns and malformed layouts keep default order.
	if spawns.is_empty() or spawns.size() > 32: return {}
	var entries := {}
	for section in ["services", "instances", "tools", "gui", "storage_libraries", "scripts"]:
		for entry in manifest.get(section, []) if manifest.get(section, []) is Array else []:
			if entry is Dictionary and not str(entry.get("ref", "")).is_empty():
				var ref := str(entry.ref)
				if not entries.has(ref): entries[ref] = entry
	var model_modes := {}
	for ref in entries:
		var entry: Dictionary = entries[ref]
		if entry.get("class") != "Model" or not entry.get("properties") is Dictionary: continue
		var mode: Variant = entry.properties.get("ModelStreamingMode", 0)
		if STREAMING._enum_matches(mode, "Persistent", 2) or STREAMING._enum_matches(mode, "PersistentPerPlayer", 3):
			model_modes[ref] = EARLY
		elif STREAMING._enum_matches(mode, "Atomic", 1):
			model_modes[ref] = DISTANT
	var chains := {}
	var per_ref := {}
	var rank_by_block: Array[int] = []
	for item in blocks:
		if not item is Dictionary:
			rank_by_block.append(EARLY)
			continue
		var priority := _block_rank(item, spawns, float(settings.minimum), float(settings.target))
		var ref := str(item.get("roblox_ref", ""))
		if not ref.is_empty():
			per_ref[ref] = priority
			for ancestor in _ancestors(ref, entries, chains):
				if model_modes.has(ancestor): model_modes[ancestor] = mini(int(model_modes[ancestor]), priority)
		rank_by_block.append(priority)
	_group_dependencies(manifest, entries, chains, per_ref, model_modes)
	# Atomic and Persistent model descendants share priority; do not separate
	# the visual assets of grouped geometry.
	var index := {}
	for i in blocks.size():
		var block: Variant = blocks[i]
		if not block is Dictionary: continue
		var ref := str(block.get("roblox_ref", ""))
		var priority: int = per_ref.get(ref, rank_by_block[i])
		for ancestor in _ancestors(ref, entries, chains):
			if model_modes.has(ancestor): priority = mini(priority, int(model_modes[ancestor]))
		if not ref.is_empty(): per_ref[ref] = priority
		_record_fields(index, urls, block, ["roblox_texture_asset_file"], priority)
		_record_fields(index, urls, block.get("roblox_properties", {}), VISUAL_KEYS, priority)
	for section in ["instances", "tools", "gui", "storage_libraries", "scripts"]:
		for entry in manifest.get(section, []) if manifest.get(section, []) is Array else []:
			if not entry is Dictionary: continue
			_record_fields(index, urls, entry.get("properties", {}), VISUAL_KEYS, _entry_rank(entry, per_ref, model_modes, entries, chains))
	# Runtime decals can have references outside the manifest in old saves.
	# Unknown/script-dependent media keeps default early priority.
	for entry in payload.get("runtime_objects", []) if payload.get("runtime_objects") is Array else []:
		if not entry is Dictionary: continue
		var priority := _entry_rank({"ref": str(entry.get("roblox_ref", "")), "parent_ref": str(entry.get("parent_ref", "")), "service_name": str(entry.get("service_name", "Workspace"))}, per_ref, model_modes, entries, chains)
		_record_fields(index, urls, entry, ["file", "resolved_path", "path"], priority)
	return index

static func rank(index: Dictionary, name_: String) -> int:
	var value: Variant = index.get(name_, EARLY)
	# Untrusted metadata can reorder optional work only.
	if value is int or value is float:
		var numeric := float(value)
		if is_finite(numeric) and numeric == floorf(numeric) and numeric >= EARLY and numeric <= DISTANT: return int(numeric)
	return EARLY

static func _record_fields(index: Dictionary, urls: Dictionary, fields: Variant, keys: Array, priority: int) -> void:
	if not fields is Dictionary: return
	for key in keys:
		var value := TEXTURES.uri(fields.get(key, ""))
		if value.is_empty() or ASSETS.is_asset_reference(value): continue
		if not urls.has(value):
			value = value.get_file()
			if not urls.has(value): continue
		# Unknown assets, audio, scripts and geometry are not ranked here.
		if value.get_extension().to_lower() not in ["png", "jpg", "jpeg", "webp", "bmp", "tga"]: continue
		index[value] = mini(int(index.get(value, DISTANT)), priority)

static func _entry_rank(entry: Dictionary, per_ref: Dictionary, model_modes: Dictionary, entries: Dictionary, chains: Dictionary) -> int:
	# GUI/storage/service entries may be touched by any script before spawn.
	if str(entry.get("service_name", "")) != "Workspace": return EARLY
	var ref := str(entry.get("ref", ""))
	var known := false
	var result := DISTANT
	var lookup: Array = [ref]
	lookup.append_array(_ancestors(ref, entries, chains))
	var parent := str(entry.get("parent_ref", ""))
	if not parent in lookup:
		lookup.append(parent)
		lookup.append_array(_ancestors(parent, entries, chains))
	for related in lookup:
		if per_ref.has(related):
			result = mini(result, int(per_ref[related])); known = true
		if model_modes.has(related):
			result = mini(result, int(model_modes[related])); known = true
	return result if known else EARLY

static func _ancestors(ref: String, entries: Dictionary, chains: Dictionary) -> Array:
	if chains.has(ref): return chains[ref]
	var path := []
	var current := ref
	var seen := {}
	# Bound deeply nested/cyclic malformed documents. Ordering is advisory.
	while entries.has(current) and path.size() < 64 and not seen.has(current):
		seen[current] = true
		current = str(entries[current].get("parent_ref", ""))
		if current.is_empty(): break
		path.append(current)
	chains[ref] = path
	return path

static func _number(value: Variant, default_value: float) -> float:
	if (value is float or value is int) and is_finite(float(value)): return float(value)
	return default_value

static func _center(block: Dictionary) -> Vector3:
	return Vector3(_number(block.get("px", 0.0), 0.0), _number(block.get("py", 0.0), 0.0), _number(block.get("pz", 0.0), 0.0))

static func _link(graph: Dictionary, a: String, b: String) -> void:
	if a.is_empty() or b.is_empty() or a == b: return
	if not graph.has(a): graph[a] = {}
	if not graph.has(b): graph[b] = {}
	graph[a][b] = true
	graph[b][a] = true

static func _endpoint(value: Variant, per_ref: Dictionary, entries: Dictionary, chains: Dictionary) -> String:
	# Imported references can be numeric, string, or typed lists/dictionaries.
	if value is Dictionary: value = value.get("ref", value.get("value", ""))
	var ref := str(value)
	if value is float and is_finite(value) and value == floorf(value): ref = str(int(value))
	if per_ref.has(ref): return ref
	for parent in _ancestors(ref, entries, chains):
		if per_ref.has(parent): return parent
	return ""

static func _group_dependencies(manifest: Dictionary, entries: Dictionary, chains: Dictionary, per_ref: Dictionary, groups: Dictionary) -> void:
	var graph := {}
	for ref in per_ref:
		for parent in _ancestors(ref, entries, chains):
			if groups.has(parent): _link(graph, ref, parent)
	# Weld/constraint relationships are conservatively grouped for visual
	# priority, even if a constraint does not create a native rigid assembly.
	for entry in manifest.get("constraints", []) if manifest.get("constraints") is Array else []:
		if not entry is Dictionary or not entry.get("properties") is Dictionary: continue
		var props: Dictionary = entry.properties
		var a := _endpoint(props.get("Part0", props.get("Attachment0", "")), per_ref, entries, chains)
		var b := _endpoint(props.get("Part1", props.get("Attachment1", "")), per_ref, entries, chains)
		_link(graph, a, b)
	var visited := {}
	for start in graph:
		if visited.has(start): continue
		var pending := [start]
		var component := []
		var earliest := DISTANT
		visited[start] = true
		while not pending.is_empty():
			var ref: String = pending.pop_back()
			component.append(ref)
			if per_ref.has(ref): earliest = mini(earliest, int(per_ref[ref]))
			if groups.has(ref): earliest = mini(earliest, int(groups[ref]))
			for related in graph[ref]:
				if visited.has(related): continue
				visited[related] = true
				pending.append(related)
		for ref in component:
			if per_ref.has(ref): per_ref[ref] = earliest
			if groups.has(ref): groups[ref] = earliest

static func _block_rank(block: Dictionary, spawns: Array[Vector3], minimum: float, target: float) -> int:
	var center := _center(block)
	var extent := Vector3(_number(block.get("sx", 1.0), 1.0), _number(block.get("sy", 1.0), 1.0), _number(block.get("sz", 1.0), 1.0)).abs() * 0.5
	if not center.is_finite() or not extent.is_finite(): return EARLY
	# Bounding sphere conservatively covers both rotated and oversized parts.
	var bound := extent.length()
	var distance := INF
	for spawn in spawns:
		distance = minf(distance, maxf(0.0, center.distance_to(spawn) - bound))
	return EARLY if distance <= minimum else NORMAL if distance <= target else DISTANT
