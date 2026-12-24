extends RefCounted
## Data-only Luau drafts. Never load these files as Resources, scenes or scripts.
const Cache = preload("res://addons/roblox_studio/toolbox_cache.gd")
const ROOT := "user://studio_toolbox_scripts"
const TYPES := ["Script", "LocalScript", "ModuleScript"]
const MAX_SOURCE := 65536
const MAX_FILE := 400000 # escaped JSON, not the raw source limit
const LIMIT := 128


static func _identity(field: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var session := tree.root.get_node_or_null("UserSession") if tree != null else null
	return str(session.get(field)).strip_edges() if session != null else ""


static func owner_key() -> String:
	var account := _identity("user_id")
	return ("account:" + account if not account.is_empty() else "guest").sha256_text()


static func session_key() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var cloud := tree.root.get_node_or_null("CloudAPI") if tree != null else null
	var account := ""
	if cloud != null and cloud.has_authenticated_session():
		account = str(cloud.get_current_user_id())
		if account.is_empty() or account != _identity("user_id"):
			return "" # profile and cloud switched at different times
	return (owner_key() + ":" + account).sha256_text()


static func _folder(create := false) -> String:
	if session_key().is_empty():
		return ""
	var root := DirAccess.open("user://")
	if root == null or root.is_link(ROOT.get_file()):
		return ""
	if not root.dir_exists(ROOT.get_file()) and (not create or root.make_dir(ROOT.get_file()) != OK):
		return ""
	var base := DirAccess.open(ROOT)
	var key := owner_key()
	if base == null or base.is_link(key):
		return ""
	if not base.dir_exists(key) and (not create or base.make_dir(key) != OK):
		return ""
	return ROOT.path_join(key)


static func valid_id(id: String) -> bool:
	return id.length() == 32 and Cache.valid_hash(id + id)


static func _safe_text(text: String, multiline: bool) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if multiline and c in [9, 10, 13]:
			continue
		if c < 32 or (c >= 127 and c <= 159) or c in [0x061c, 0x200e, 0x200f, 0xfeff] \
				or (c >= 0x2028 and c <= 0x202e) or (c >= 0x2066 and c <= 0x2069):
			return false
	return true


static func validate(title: String, kind: String, source: String) -> String:
	if title.strip_edges().is_empty() or title.length() > 80 or not _safe_text(title, false):
		return "Введите название до 80 символов без управляющих знаков."
	if kind not in TYPES:
		return "Неподдерживаемый тип скрипта."
	if source.length() > MAX_SOURCE or source.to_utf8_buffer().size() > MAX_SOURCE:
		return "Исходный текст больше 64 КиБ. Код не обрезан."
	if source.strip_edges().is_empty() or not _safe_text(source, true):
		return "Код пуст или содержит скрытые управляющие символы."
	if "\r" in source.replace("\r\n", ""):
		return "Неподдерживаемый перенос строки. Сохраните файл с LF или CRLF."
	return ""


static func _read_text(path: String, limit: int) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > limit:
		return ""
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length or bytes.has(0):
		return ""
	var value := bytes.get_string_from_utf8()
	return value if bytes == value.to_utf8_buffer() else ""


# Called only by the explicit, single-file picker. No directory traversal,
# code loading, execution, or implicit import on application startup.
static func read_luau(path: String) -> Dictionary:
	if not path.is_absolute_path() or path.get_extension().to_lower() not in ["luau", "lua"] \
			or path.begins_with("//") or path.begins_with("\\\\") or "://" in path:
		return {"error": "Выберите локальный файл .luau или .lua."}
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null or dir.is_link(path.get_file()):
		return {"error": "Не удалось открыть выбранный файл."}
	var source := _read_text(path, MAX_SOURCE)
	var error := validate("Script", "Script", source)
	if not error.is_empty():
		return {"error": "Нужен непустой текст UTF-8 до 64 КиБ без скрытых управляющих знаков."}
	return {"title": path.get_file().get_basename().left(80), "script_type": "Script", "source": source}


static func read_local(id: String) -> Dictionary:
	if not valid_id(id):
		return {}
	var folder := _folder()
	if folder.is_empty():
		return {}
	var dir := DirAccess.open(folder)
	var filename := id + ".json"
	if dir == null or dir.is_link(filename) or not dir.file_exists(filename):
		return {}
	var json := JSON.new()
	if json.parse(_read_text(folder.path_join(filename), MAX_FILE)) != OK or not json.data is Dictionary:
		return {}
	var doc: Dictionary = json.data
	if doc.get("schema") != 1 or doc.get("id") != id or doc.get("owner") != owner_key():
		return {}
	for key in ["title", "source", "script_type", "sha256", "owner_name"]:
		if not doc.get(key) is String:
			return {}
	for key in ["revision", "updated_at"]:
		if typeof(doc.get(key)) not in [TYPE_INT, TYPE_FLOAT] or doc[key] < 1 or doc[key] > 99999999999 or doc[key] != int(doc[key]):
			return {}
	if not validate(doc.title, doc.script_type, doc.source).is_empty() or doc.sha256 != doc.source.sha256_text():
		return {}
	return _document(id, doc.title, doc.script_type, doc.source, int(doc.revision), int(doc.updated_at))


static func _document(id: String, title: String, kind: String, source: String, revision: int, modified: int) -> Dictionary:
	var author := _identity("username")
	return {"schema": 1, "id": id, "title": title, "script_type": kind, "source": source,
		"revision": revision, "updated_at": modified, "status": "local", "owner": owner_key(),
		"owner_name": author if not author.is_empty() else "Guest", "size_bytes": source.to_utf8_buffer().size(),
		"sha256": source.sha256_text()}


static func _ids(folder: String) -> Array[String]:
	var result: Array[String] = []
	if folder.is_empty():
		return result
	var dir := DirAccess.open(folder)
	if dir == null or dir.list_dir_begin() != OK:
		return result
	var checked := 0
	while result.size() < LIMIT and checked < LIMIT * 4:
		var file := dir.get_next()
		if file.is_empty():
			break
		checked += 1
		if not dir.current_is_dir() and file.ends_with(".json") and valid_id(file.get_basename()) and not dir.is_link(file):
			result.append(file.get_basename())
	dir.list_dir_end()
	return result


static func list_local() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in _ids(_folder()):
		var doc := read_local(id)
		if not doc.is_empty():
			doc.erase("source")
			doc.erase("owner")
			result.append(doc)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.updated_at == b.updated_at:
			return a.title.naturalnocasecmp_to(b.title) < 0
		return a.updated_at > b.updated_at)
	return result


static func save_local(title: String, kind: String, source: String, id := "", expected_revision := 0) -> Dictionary:
	title = title.strip_edges()
	var error := validate(title, kind, source)
	if not error.is_empty():
		return {"error": error}
	var folder := _folder(true)
	if folder.is_empty():
		return {"error": "Папка скриптов недоступна. Текст остался в редакторе."}
	if id.is_empty():
		if expected_revision != 0 or _ids(folder).size() >= LIMIT:
			return {"error": "В локальной библиотеке нет свободных мест."}
		id = Crypto.new().generate_random_bytes(16).hex_encode()
		if not valid_id(id) or FileAccess.file_exists(folder.path_join(id + ".json")):
			return {"error": "Не удалось создать новый черновик."}
	else:
		var old := read_local(id)
		if old.is_empty() or old.revision != expected_revision:
			return {"error": "Черновик изменён или недоступен. Скопируйте текст и откройте его заново."}
	var dir := DirAccess.open(folder)
	if dir == null or dir.is_link(id + ".json"):
		return {"error": "Папка скриптов недоступна."}
	var doc := _document(id, title, kind, source, expected_revision + 1, int(Time.get_unix_time_from_system()))
	var json := JSON.stringify(doc)
	var path := folder.path_join(id + ".json")
	if Cache.write_file(path, json.to_utf8_buffer(), json.sha256_text()) != OK:
		return {"error": "Не удалось сохранить черновик. Текст остался в редакторе."}
	var saved := read_local(id)
	if saved != doc:
		return {"error": "Не удалось подтвердить запись. Проверьте копию на диске."}
	return saved
