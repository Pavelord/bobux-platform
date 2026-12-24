extends RefCounted
## Stage both images before moving either previous cover. An I/O error while
## staging or switching one side must not leave new/old artwork mixed.
const NAMES := ["icon", "thumbnail"]

static func save_pair(folder: String, details: Dictionary) -> Error:
	var directory := DirAccess.open(folder)
	if directory == null: return ERR_FILE_BAD_PATH
	var token := Crypto.new().generate_random_bytes(12).hex_encode()
	if token.length() != 24: return ERR_CANT_CREATE
	var files: Array[Dictionary] = []
	for kind in NAMES:
		var image := details.get(kind) as Image
		var name: String = kind + ".png"
		if image == null or image.is_empty(): return ERR_INVALID_DATA
		if directory.is_link(name) or directory.dir_exists(name): return ERR_FILE_BAD_PATH
		var prefix := ".publish-" + token + "-" + name
		files.append({"name": name, "image": image, "temporary": prefix + ".tmp", "previous": prefix + ".bak",
			"backed_up": false, "installed": false})
	for item in files:
		var buffer: PackedByteArray = item.image.save_png_to_buffer()
		if buffer.is_empty() or buffer.size() > 24 * 1024 * 1024:
			return _restore(directory, files, ERR_INVALID_DATA)
		var stage := FileAccess.open(folder.path_join(item.temporary), FileAccess.WRITE)
		if stage == null: return _restore(directory, files, ERR_FILE_CANT_WRITE)
		var written := stage.store_buffer(buffer)
		stage.flush()
		var intact := written and stage.get_error() == OK and stage.get_length() == buffer.size()
		stage.close()
		if not intact: return _restore(directory, files, ERR_FILE_CANT_WRITE)
	for item in files:
		if directory.file_exists(item.name):
			var moved := directory.rename(item.name, item.previous)
			if moved != OK: return _restore(directory, files, moved)
			item.backed_up = true
		var placed := directory.rename(item.temporary, item.name)
		if placed != OK: return _restore(directory, files, placed)
		item.installed = true
	for item in files:
		if item.backed_up and directory.remove(item.previous) != OK:
			push_warning("Could not remove the previous local artwork backup: " + str(item.previous))
	return OK

static func _restore(directory: DirAccess, files: Array[Dictionary], error: Error) -> Error:
	for item in files:
		if item.installed: directory.remove(item.name)
		if item.backed_up and directory.rename(item.previous, item.name) != OK:
			push_warning("Previous artwork retained in " + str(item.previous))
		if directory.file_exists(item.temporary): directory.remove(item.temporary)
	return error
