extends RefCounted
## Only the explicit Save and Remove actions touch disk. Saved text is data:
## opening the list or selecting a row can never evaluate Luau.
const FILE := "user://studio/command-bookmarks-v1.json"
const MAX_ENTRIES := 32
const MAX_BYTES := 262144
const MAX_ENTRY := 16384

static func _valid(text: Variant) -> bool:
	return text is String and text.length() <= MAX_ENTRY and not text.strip_edges().is_empty() and text.to_utf8_buffer().size() <= MAX_ENTRY

static func load_saved() -> Dictionary:
	var bad := {"ok": false, "items": []}
	if not FileAccess.file_exists(FILE): return {"ok": true, "items": [], "raw": ""}
	var f := FileAccess.open(FILE, FileAccess.READ)
	if not f or f.get_length() > MAX_BYTES: return bad
	var raw := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK: return bad
	var data: Variant = parser.data
	if not data is Dictionary or data.size() != 2 or data.get("version") != 1 or not data.get("items") is Array: return bad
	if data.items.size() > MAX_ENTRIES: return bad
	var seen := {}
	for entry in data.items:
		if not _valid(entry) or seen.has(entry): return bad
		seen[entry] = true
	return {"ok": true, "items": data.items, "raw": raw}

static func edit(source: String, remove := false) -> Error:
	if not _valid(source): return ERR_INVALID_DATA
	var prior := load_saved()
	if not prior.ok: return ERR_FILE_CORRUPT
	var items: Array = prior.items
	if remove:
		if not items.has(source): return ERR_DOES_NOT_EXIST
		items.erase(source)
	else:
		if items.has(source): return ERR_ALREADY_EXISTS
		if items.size() >= MAX_ENTRIES: return ERR_OUT_OF_MEMORY
		items.push_front(source)
	var data := JSON.stringify({"version": 1, "items": items}).to_utf8_buffer()
	if data.size() > MAX_BYTES: return ERR_OUT_OF_MEMORY
	if DirAccess.make_dir_recursive_absolute(FILE.get_base_dir()) != OK: return ERR_CANT_CREATE
	var stage := FILE + ".%d.%d.next" % [OS.get_process_id(), Time.get_ticks_usec()]
	var f := FileAccess.open(stage, FileAccess.WRITE)
	if not f: return ERR_CANT_CREATE
	var wrote := f.store_buffer(data)
	f.flush()
	var complete := wrote and f.get_error() == OK and f.get_position() == data.size()
	f.close()
	var err := ERR_FILE_CANT_WRITE
	if complete:
		# Do not replace malformed or concurrently changed bookmarks.
		var latest := load_saved()
		if latest.ok and latest.raw == prior.raw:
			err = DirAccess.rename_absolute(stage, FILE)
		else:
			err = ERR_BUSY
	if err != OK: DirAccess.remove_absolute(stage)
	return err
