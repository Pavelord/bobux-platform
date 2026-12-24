extends RefCounted

# A user's shortlist contains IDs only. It is intentionally outside the asset
# cache: clearing a downloaded package must not erase the user's favourites.
const Cache = preload("res://addons/roblox_studio/toolbox_cache.gd")
const PATH := "user://studio_toolbox_shelf.json"
const RECENT_LIMIT := 48
enum Scope { ALL, FAVORITES, RECENT }

var favorites: Array[String] = []
var recent: Array[String] = []


func _init() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	if file.get_length() > 1024 * 1024:
		file.close()
		return
	var json := JSON.new()
	var status := json.parse(file.get_as_text())
	file.close()
	if status != OK or not json.data is Dictionary:
		return
	_load_ids(json.data.get("favorites"), favorites, 4096)
	_load_ids(json.data.get("recent"), recent, RECENT_LIMIT)


func _load_ids(source: Variant, target: Array[String], limit: int) -> void:
	if not source is Array:
		return
	for id in source:
		if id is String and id.length() <= 256 and not id.is_empty() and id not in target:
			target.append(id)
		if target.size() >= limit:
			break


func ids(scope: int) -> Variant:
	match scope:
		Scope.FAVORITES: return favorites
		Scope.RECENT: return recent
	return null


func toggle(id: String) -> bool:
	if id.is_empty():
		return false
	if id in favorites:
		favorites.erase(id)
	else:
		favorites.push_front(id)
	return _save()


func record(id: String) -> bool:
	if id.is_empty():
		return false
	recent.erase(id)
	recent.push_front(id)
	if recent.size() > RECENT_LIMIT:
		recent.pop_back()
	return _save()


func _save() -> bool:
	var data := JSON.stringify({"favorites": favorites, "recent": recent}).to_utf8_buffer()
	return Cache.write_file(PATH, data) == OK
