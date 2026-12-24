extends RefCounted

const Library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
const Prefabs = preload("res://addons/roblox_studio/studio_prefab_library.gd")
enum Kind { MODELS, SOUNDS, PREFABS, SCRIPTS, EFFECTS, ART }
const PROJECT_GROUPS := {Kind.EFFECTS: "Visual Effects", Kind.ART: "2D Assets"}


static func project_items(host: Node, kind: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if kind not in PROJECT_GROUPS or not is_instance_valid(host):
		return result
	for record: Dictionary in host._get_toolbox_entries(PROJECT_GROUPS[kind]):
		var action := str(record.get("action", ""))
		if action == "insert_class":
			if record.value in ["Script", "LocalScript", "ModuleScript"]:
				continue
		elif action == "image_file":
			var path := str(record.path)
			if not path.begins_with("res://") or not ResourceLoader.exists(path, "Texture2D"):
				continue
		else:
			continue
		var key := str(record.get("value", record.get("path", "")))
		var label := str(record.label)
		var type := "Изображение" if action == "image_file" else ("Эффект" if kind == Kind.EFFECTS else "Интерфейс")
		result.append({"type": "project", "id": "project:%s:%s" % [kind, key.sha256_text()],
				"name": label, "description": type + " · " + label, "category": type, "record": record})
	return result


static func categories(kind: int, project: Array = []) -> Array[String]:
	if kind in PROJECT_GROUPS:
		var values: Array[String] = []
		for entry in project:
			if entry.category not in values:
				values.append(entry.category)
		return values
	if kind != Kind.PREFABS:
		return Library.categories("model" if kind == Kind.MODELS else "sound")
	var names: Array[String] = []
	for entry in Prefabs.entries():
		if entry.category not in names:
			names.append(entry.category)
	names.sort()
	return names


static func lookup_kind(text: String) -> int:
	var key := text.strip_edges().to_lower().trim_prefix("id:").strip_edges()
	if key.is_empty():
		return -1
	if key.begins_with("prefab:") and Prefabs.entries().any(func(e): return "prefab:" + str(e.id) == key):
		return Kind.PREFABS
	if key.begins_with("project:") and key.get_slice_count(":") == 3 and Library.Cache.valid_hash(key.get_slice(":", 2)):
		for kind in PROJECT_GROUPS:
			if key.get_slice(":", 1) == str(kind):
				return int(kind)
	match Library.type_for_id(key):
		"model": return Kind.MODELS
		"sound": return Kind.SOUNDS
	return -1


static func query(kind: int, text: String, category: String, limit: int, offset: int, shelf: Variant, filters: Dictionary = {}, project: Array = []) -> Dictionary:
	var term := text.strip_edges().to_lower()
	var strict := term.begins_with("id:")
	if strict:
		if lookup_kind(term) != kind:
			return {"items": [], "total": 0}
		term = term.trim_prefix("id:").strip_edges()
	if kind in [Kind.MODELS, Kind.SOUNDS]:
		var type := "model" if kind == Kind.MODELS else "sound"
		return Library.search_page(term, type, category, limit, offset, shelf, filters)
	var hits: Array[Dictionary] = []
	var prefabs: Array = Prefabs.entries() if kind == Kind.PREFABS else project
	for entry in prefabs:
		var id := "prefab:" + str(entry.id) if kind == Kind.PREFABS else str(entry.id)
		if strict and id != term:
			continue
		if not category.is_empty() and category != entry.category:
			continue
		if shelf is Array and id not in shelf:
			continue
		var search := "%s %s %s %s" % [entry.name, entry.description, entry.category, id]
		if not term.is_empty() and term not in search.to_lower():
			continue
		var result: Dictionary = entry.duplicate()
		result["id"] = id
		result["type"] = "prefab" if kind == Kind.PREFABS else "project"
		hits.append(result)
	if shelf is Array:
		hits.sort_custom(func(a: Dictionary, b: Dictionary): return shelf.find(a.id) < shelf.find(b.id))
	return {"items": hits.slice(offset, offset + limit), "total": hits.size()}


static func caption(entry: Dictionary) -> String:
	if entry.type == "sound":
		return "♪ %s   ·   %.2f с" % [entry.name, float(entry.get("duration", 0.0))]
	return str(entry.name)


static func details(entry: Dictionary) -> String:
	if entry.type in ["prefab", "project"]:
		return str(entry.description)
	return "%s · %s\n%s · CC0" % [entry.name, entry.category, entry.get("source", "")]


static func thumbnail(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var bitmap := Image.load_from_file(path)
		if bitmap != null and not bitmap.is_empty():
			return ImageTexture.create_from_image(bitmap)
	return null
