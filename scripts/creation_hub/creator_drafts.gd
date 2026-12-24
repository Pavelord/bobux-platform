extends RefCounted
## Local drafts are not catalog entries. Never derive their identity from a
## title, the path to a shared source model or a hash of the current geometry.
const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")
const AVATAR_SCHEMA := "bobux.avatar_draft.v1"
const CLOTHING_DIR := "user://avatar_templates"
const MAX_DRAFT := 24 * 1024 * 1024


static func root(kind: String) -> String:
	var account := str(UserSession.user_id).strip_edges().replace("-", "")
	if account.is_empty(): account = str(UserSession.username).strip_edges().to_lower().replace(" ", "_")
	if account.is_empty(): account = "guest"
	elif not account.is_valid_filename() or "." in account or account == "guest" or account.length() > 128:
		account = "profile_" + account.sha256_text()
	return "user://studio_drafts".path_join(kind).path_join(account)


static func _folder(kind: String, create: bool) -> DirAccess:
	if kind not in ["models", "avatar_items", "archive"]: return null
	var dir := DirAccess.open("user://")
	for component in root(kind).trim_prefix("user://").split("/"):
		if dir == null or dir.is_link(component): return null
		if not dir.dir_exists(component) and (not create or dir.make_dir(component) != OK): return null
		if dir.change_dir(component) != OK: return null
	return dir


static func valid_id(id: String) -> bool:
	return id.length() <= 128 and id.is_valid_identifier() and not id.is_empty()


static func _belongs(entry: Dictionary) -> bool:
	var owner_id := str(entry.get("owner_user_id", "")).strip_edges()
	var owner_name := str(entry.get("owner_username", "")).strip_edges().to_lower()
	if not owner_id.is_empty(): return owner_id == UserSession.user_id
	if not owner_name.is_empty(): return owner_name == str(UserSession.username).strip_edges().to_lower()
	return true # legacy records already live in the current account's folder


static func read(kind: String, id: String) -> Dictionary:
	if kind not in ["models", "avatar_items"] or not valid_id(id): return {}
	var dir := _folder(kind, false)
	var file := id + ".json"
	if dir == null or dir.is_link(file) or dir.is_link(file + ".previous"): return {}
	var path := root(kind).path_join(file)
	var actual := MapJson.readable_path(path)
	if not FileAccess.file_exists(actual) or FileAccess.get_size(actual) > MAX_DRAFT: return {}
	var record: Variant = MapJson.read_document(actual)
	if not record is Dictionary or record.is_empty() or not _belongs(record): return {}
	if kind == "avatar_items" and (record.get("schema") != AVATAR_SCHEMA or record.get("item_kind") not in ["model", "shirt", "pants"]):
		return {}
	if kind == "models" and not record.get("parts") is Array: return {}
	record["draft_path"] = path
	record["draft_id"] = id
	record["_modified"] = FileAccess.get_modified_time(actual)
	return record


static func list_local(kind: String, summaries := false, with_preview := false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var dir := _folder(kind, false)
	if dir == null: return result
	var seen := {}
	for file in dir.get_files():
		if file.ends_with(".json.previous"): file = file.trim_suffix(".previous")
		if not file.ends_with(".json") or seen.has(file): continue
		seen[file] = true
		var record := read(kind, file.get_basename())
		if record.is_empty(): continue
		if not summaries:
			result.append(record)
			continue
		# A listing should not keep every model's geometry resident. Retrieve
		# the selected record again on edit, under the then-current profile.
		var summary := {"draft_id": record.draft_id, "name": str(record.get("name", "Untitled")),
			"_modified": record._modified, "updated_at": record.get("updated_at", record._modified)}
		if kind == "models":
			summary["part_count"] = record.parts.size()
			if record.get("source_format") == "bobux.studio.primitive.v1":
				summary["source_format"] = record.source_format
		else:
			for field in ["item_kind", "attachment_slot", "template_file", "template_sha256"]:
				if record.has(field): summary[field] = record[field]
		if with_preview and record.has("preview_thumbnail"): summary["preview_thumbnail"] = record.preview_thumbnail
		result.append(summary)
	result.sort_custom(func(a: Dictionary, b: Dictionary):
		if a._modified == b._modified: return str(a.draft_id) < str(b.draft_id)
		return a._modified > b._modified)
	return result


static func save(kind: String, data: Dictionary) -> Dictionary:
	if kind not in ["models", "avatar_items"]: return {"error": "Unsupported draft type."}
	var dir := _folder(kind, true)
	if dir == null: return {"error": "Cannot open the local drafts folder."}
	var record := data.duplicate(true)
	var id := str(record.get("draft_id", "")).strip_edges()
	if id.is_empty():
		id = ("model_" if kind == "models" else "avatar_") + Crypto.new().generate_random_bytes(16).hex_encode()
		if id.length() < 36 or dir.file_exists(id + ".json"): return {"error": "Cannot reserve a new draft."}
	elif not valid_id(id) or read(kind, id).is_empty():
		return {"error": "This draft is missing or belongs to a different profile. Save a new copy."}
	var file := id + ".json"
	if dir.is_link(file) or dir.is_link(file + ".previous"): return {"error": "Invalid local destination."}
	record["name"] = str(record.get("name", "")).strip_edges().left(80)
	if record.name.is_empty(): return {"error": "Enter a name before saving."}
	if kind == "models":
		if not record.get("parts") is Array or record.parts.is_empty(): return {"error": "Add at least one part."}
		record["local_only"] = str(record.get("cloud_model_id", "")).is_empty()
	else:
		record["schema"] = AVATAR_SCHEMA
		record["local_only"] = true
	record["publish_state"] = "draft"
	record["owner_user_id"] = UserSession.user_id
	record["owner_username"] = UserSession.username
	record["draft_id"] = id
	record["updated_at"] = int(Time.get_unix_time_from_system())
	for field in ["draft_path", "_modified"]: record.erase(field)
	if JSON.stringify(record, "", true, true).to_utf8_buffer().size() > MAX_DRAFT - 4096:
		return {"error": "This draft exceeds the local size limit. The earlier copy was not replaced."}
	var result := MapJson.write_document(root(kind).path_join(file), record)
	if not result.get("ok", false): return {"error": "Cannot write this draft. Check available disk space."}
	return {"ok": true, "draft_id": id, "name": record.name}


static func _project_key(folder: String) -> String:
	# Session profiles own indexes, not the maps themselves. A local archive
	# is a reversible visibility filter, never a cloud status or file move.
	if not folder.get_file().is_valid_filename(): return ""
	if folder.get_base_dir().simplify_path() != str(UserSession.get_maps_root_path()).simplify_path(): return ""
	return folder.get_file().sha256_text()

static func project_archive() -> Dictionary:
	var dir := _folder("archive", false)
	if dir == null or dir.is_link("projects.json") or dir.is_link("projects.json.previous"): return {}
	var path := root("archive").path_join("projects.json")
	if not FileAccess.file_exists(MapJson.readable_path(path)): return {}
	if FileAccess.get_size(MapJson.readable_path(path)) > 2 * 1024 * 1024: return {}
	var record: Variant = MapJson.read_document(path)
	if not record is Dictionary or not _belongs(record) or not record.get("projects") is Dictionary: return {}
	return record.projects

static func archive_project(folder: String, archived: bool) -> bool:
	var key := _project_key(folder)
	if key.is_empty() or not FileAccess.file_exists(folder.path_join("map_data.json")): return false
	var dir := _folder("archive", true)
	if dir == null or dir.is_link("projects.json") or dir.is_link("projects.json.previous"): return false
	var projects := project_archive()
	if archived: projects[key] = true
	else: projects.erase(key)
	return bool(MapJson.write_document(root("archive").path_join("projects.json"), {
		"owner_user_id": UserSession.user_id,
		"owner_username": UserSession.username,
		"projects": projects
	}).get("ok", false))


static func primitive_size(kind: String) -> Vector3:
	match kind:
		"Sphere": return Vector3.ONE * 2.4
		"Cylinder": return Vector3(2.3, 2.4, 2.3)
		_: return Vector3(4, 2, 4)

static func primitive_color(data: Dictionary) -> Color:
	var color: Variant = data.get("editor_color")
	if color is Array and color.size() == 4:
		for value in color:
			if not (value is float or value is int) or not is_finite(float(value)): return Color.WHITE
		return Color(float(color[0]), float(color[1]), float(color[2]), float(color[3]))
	return Color.from_string(str(data.get("color", "")), Color.WHITE)

static func canonical_mesh(record: Dictionary) -> String:
	const DIR := "user://studio_drafts/model_sources"
	var path := str(record.get("canonical_source_model_path", ""))
	var filename := path.get_file()
	if not filename.is_valid_filename() or not filename.ends_with(".glb") or path != DIR.path_join(filename): return ""
	var dir := DirAccess.open("user://")
	for component in ["studio_drafts", "model_sources"]:
		if dir == null or dir.is_link(component) or dir.change_dir(component) != OK: return ""
	if dir.is_link(filename) or not dir.file_exists(filename): return ""
	return path if FileAccess.get_size(path) <= 256 * 1024 * 1024 else ""


static func clothing_record(kind: String, filename: String) -> Dictionary:
	if kind not in ["shirt", "pants"] or not filename.is_valid_filename() or not filename.begins_with(kind + "_") or not filename.ends_with(".png") or filename.ends_with("_preview.png"):
		return {}
	var root_dir := DirAccess.open("user://")
	if root_dir == null or root_dir.is_link("avatar_templates"): return {}
	var dir := DirAccess.open(CLOTHING_DIR)
	if dir == null or dir.is_link(filename) or not dir.file_exists(filename):
		return {}
	var path := CLOTHING_DIR.path_join(filename)
	var preview := filename.get_basename() + "_preview.png"
	var icon := CLOTHING_DIR.path_join(preview) if not dir.is_link(preview) and dir.file_exists(preview) else path
	return {"ok": true, "kind": kind, "path": path, "atlas_path": path, "preview_path": icon,
		"template_version": "bobux_r6_square_v1"}
