extends RefCounted
## Local inventories only. Map metadata can identify a reference, never grant
## permission to read an arbitrary file or fetch a URL.
const TYPES := {
	"mesh_file": "Mesh", "image_file": "Image", "audio_file": "Audio",
	"video_file": "Video", "plugin": "Plugin", "model_draft": "Model",
	"builtin_model": "Model", "insert_shape": "Part", "insert_class": "Instance",
}
const FIELDS := {
	"Image": "Image", "Texture": "Image", "TextureId": "Image", "TextureID": "Image",
	"SoundId": "Audio", "Video": "Video", "MeshId": "Mesh", "AnimationId": "Animation",
	"source_asset_path": "Mesh", "toolbox_model_draft": "Model", "bobux_builtin_asset": "Model",
}
const FORMATS := {
	"png": "image_file", "jpg": "image_file", "jpeg": "image_file", "webp": "image_file",
	"mp3": "audio_file", "wav": "audio_file", "ogg": "audio_file", "ogv": "video_file",
	"obj": "mesh_file", "glb": "mesh_file", "gltf": "mesh_file", "fbx": "mesh_file",
}
const ICONS := {"Mesh": "Part", "Model": "Group", "Audio": "Audio", "Video": "Play", "Animation": "Character", "Place": "Open"}

var inventories: Dictionary = {}
var imports: Dictionary = {}
var by_ref: Dictionary = {}
var _tokens := RegEx.new()

func _init() -> void:
	_tokens.compile('"[^"]+"|\\S+')

func _row(label: String, kind: String, ref: String, source: String, entry: Dictionary = {}) -> Dictionary:
	return {
		"label": label, "type": kind, "ref": ref, "source": source, "entry": entry,
		"id": kind + ":" + (ref if not ref.is_empty() else label),
		"icon": ICONS.get(kind, entry.get("icon", "Assets")), "users": [],
	}

func index_files(paths: PackedStringArray) -> Dictionary:
	var added := 0
	var skipped := 0
	for raw in paths:
		if raw.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"] and not raw.begins_with("res://") \
				and not preload("res://addons/roblox_studio/studio_image_file.gd").local_path(raw):
			skipped += 1
			continue
		var path := raw.simplify_path()
		var action := str(FORMATS.get(path.get_extension().to_lower(), ""))
		if action == "" or not path.is_absolute_path() or not FileAccess.file_exists(path):
			skipped += 1
			continue
		if not imports.has(path):
			added += 1
		imports[path] = _row(path.get_file(), TYPES[action], path, "Session", {"action": action, "path": path})
	return {"added": added, "skipped": skipped, "existing": paths.size() - added - skipped}

func rebuild(studio: Control) -> void:
	inventories = {"Project": [], "Places": [], "Inventory": [], "Recent": [], "Bundled": [], "Tools": []}
	by_ref.clear()
	for ref in imports:
		if imports[ref].type == "Image" and not ref.begins_with("res://") and not preload("res://addons/roblox_studio/studio_image_file.gd").local_path(ref):
			continue
		if not FileAccess.file_exists(ref):
			continue
		inventories.Recent.append(imports[ref])
		inventories.Inventory.append(imports[ref])
		by_ref[ref] = imports[ref]
	for category in ["Models", "Meshes", "Decals", "Audio", "Video", "Plugins"]:
		for entry: Dictionary in studio._get_toolbox_entries(category):
			var action := str(entry.get("action", ""))
			var kind := str(TYPES.get(action, ""))
			if kind.is_empty():
				continue
			var scope := "Bundled"
			var ref := str(entry.get("path", ""))
			var source := "Built-in"
			if action == "model_draft":
				var data: Dictionary = entry.payload
				ref = str(data.get("draft_id", data.get("id", data.get("draft_path", ""))))
				source = "Local draft"
				scope = "Inventory"
			elif action in ["insert_class", "insert_shape"]:
				scope = "Tools"
			elif ref.begins_with("user://"):
				source = "Local cache"
				scope = "Inventory"
			if not ref.is_empty() and by_ref.has(ref):
				continue
			var row := _row(str(entry.label), kind, ref, source, entry)
			inventories[scope].append(row)
			if not ref.is_empty():
				by_ref[ref] = row
			elif action == "builtin_model":
				by_ref["builtin:" + str(entry.value).to_lower()] = row
	refresh_project(studio)

func refresh_project(studio: Control) -> void:
	var refs := {}
	var place := _row(studio.current_map_name, "Place", "", "Open place")
	if is_instance_valid(studio.placement_parent):
		place.users.append(studio.placement_parent.get_instance_id())
	inventories.Places = [place]
	var pending: Array[Node] = []
	for branch in [studio.data_model, studio.placement_parent]:
		if is_instance_valid(branch):
			pending.append(branch)
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion():
			continue
		pending.append_array(node.get_children())
		var props: Variant = node.get_meta("roblox_properties", {})
		for field in FIELDS:
			var raw: Variant = node.get_meta(field) if node.has_meta(field) else (props.get(field) if props is Dictionary else null)
			if not (raw is String or raw is StringName or raw is int):
				continue
			var ref := str(raw).strip_edges()
			if ref in ["", "0", "rbxassetid://0", "<null>"] or ref.length() > 1024 or ref.begins_with("data:"):
				continue
			var kind := str(FIELDS[field])
			var key := kind + ":" + ref
			if not refs.has(key):
				var lookup := "builtin:" + ref if field == "bobux_builtin_asset" else ref
				var existing: Dictionary = by_ref.get(lookup, {})
				var label := ref.get_file().get_slice("?", 0)
				if label.is_empty() or label.is_valid_int():
					label = str(node.name)
				if existing.get("type") == kind:
					label = existing.label
				else:
					existing = {}
				refs[key] = _row(label, kind, ref, "Project", existing.get("entry", {}))
			var users: Array = refs[key].users
			if users.is_empty() or users.back() != node.get_instance_id():
				users.append(node.get_instance_id())
	inventories.Project = refs.values()

func results(scope: String, query: String, kind: String, order: String, descending: bool) -> Array:
	var result := []
	var terms := _tokens.search_all(query.strip_edges().to_lower())
	for row: Dictionary in inventories[scope]:
		if kind != "" and row.type != kind:
			continue
		if not terms.is_empty() and not _matches(row, terms):
			continue
		result.append(row)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var cmp := str(a[order]).naturalnocasecmp_to(str(b[order]))
		if cmp == 0:
			cmp = str(a.label).naturalnocasecmp_to(str(b.label))
		if cmp == 0:
			cmp = str(a.id).casecmp_to(str(b.id))
		return cmp > 0 if descending else cmp < 0
	)
	return result

func _matches(row: Dictionary, terms: Array) -> bool:
	var haystack := ("%s %s %s %s" % [row.label, row.type, row.source, row.ref]).to_lower()
	for hit: RegExMatch in terms:
		var term := hit.get_string()
		if term.begins_with("asset_id:"):
			if term.trim_prefix("asset_id:") != str(row.ref).trim_prefix("rbxassetid://").to_lower():
				return false
		elif term.begins_with("-") or term.begins_with("exclude:"):
			var excluded := term.trim_prefix("-").trim_prefix("exclude:")
			if excluded != "" and haystack.contains(excluded):
				return false
		elif not haystack.contains(term.trim_prefix('"').trim_suffix('"')):
			return false
	return true
