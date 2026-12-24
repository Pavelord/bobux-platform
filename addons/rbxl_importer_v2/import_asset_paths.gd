@tool
extends RefCounted
## Only active while building a single converted V2 scene. Repeated content IDs
## often have no available local file. A miss would otherwise probe every folder
## and supported extension for every instance. Never retain misses for reimport.
const LIMIT := 4096
const MAX_SOURCE_CHARS := 512

var _paths := {}
var _hits := 0
var _active := false

func begin() -> void:
	_paths.clear()
	_hits = 0
	_active = true

func end() -> Dictionary:
	var stats := {"entries": _paths.size(), "hits": _hits}
	_active = false
	_paths.clear()
	_hits = 0
	return stats

func resolve(kind: String, source: String, lookup: Callable) -> String:
	if source.is_empty():
		return ""
	# Absolute/local/streaming paths can become available during loading.
	# Only reuse stable asset identifiers once converter prefetch has finished.
	if not _active or source.length() > MAX_SOURCE_CHARS or not (
		source.begins_with("rbxassetid://") or source.begins_with("rbxasset://")
		or source.begins_with("https://") or source.begins_with("http://") or source.is_valid_int()
	):
		return lookup.call(source)
	var key := kind + ":" + source
	if _paths.has(key):
		_hits += 1
		return _paths[key]
	var path: String = lookup.call(source)
	if _paths.size() < LIMIT and path.length() <= MAX_SOURCE_CHARS:
		_paths[key] = path
	return path
