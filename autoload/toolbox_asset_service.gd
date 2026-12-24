extends Node
const ReleaseProfile := preload("res://scripts/client_release_profile.gd")

signal catalog_changed
signal download_finished(asset_id: String, ok: bool)

const Library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
const Cache = preload("res://addons/roblox_studio/toolbox_cache.gd")
const INDEX_URL := "https://bobux.cc.cd/toolbox/index.json"
const CACHE := Cache.PRIMARY
const INDEX_PATH := Library.SERVER_INDEX
const MAX_PACKAGE_BYTES := 32 * 1024 * 1024

var _refreshing := false
var _refreshed := false
var _retry_after := 0
var _in_flight: Dictionary = {}
var last_error := ""
var catalog_error := ""
var catalog_path := ""


func refresh_catalog(force: bool = false) -> bool:
	if _refreshing:
		await catalog_changed
		return _refreshed
	if not force and Time.get_ticks_msec() < _retry_after:
		return false
	# The supported catalog is pinned per release. Downloading the same
	# 4 MB again on every Studio launch cannot provide a newer revision.
	if not force:
		if _refreshed and FileAccess.file_exists(catalog_path):
			return true
		# The panel may have already verified and indexed this exact file.
		var cached := Library.loaded_server_index()
		if cached.is_empty() or not FileAccess.file_exists(cached):
			cached = Library.server_index_path()
			if not cached.is_empty():
				Library.reload()
		if not cached.is_empty():
			catalog_path = cached
			_refreshed = true
			catalog_error = ""
			last_error = ""
			return true
	_refreshing = true
	catalog_error = ""
	var payload := await _request(INDEX_URL, 12 * 1024 * 1024)
	# Always finish the same way, including disk-full, a dangling cache
	# junction, offline HTTP, and a digest mismatch. Wake every waiter.
	_refreshed = _accept_catalog(payload)
	_refreshing = false
	_retry_after = 0 if _refreshed else Time.get_ticks_msec() + 10000
	last_error = catalog_error
	catalog_changed.emit()
	return _refreshed


func _accept_catalog(payload: PackedByteArray) -> bool:
	if payload.is_empty():
		catalog_error = "Сервер Toolbox недоступен. Используется локальная библиотека."
		return false
	if _sha256(payload) != Library.SERVER_INDEX_SHA256:
		catalog_error = "Каталог не прошёл проверку. Сохранена локальная версия."
		return false
	var parsed: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not parsed is Dictionary or parsed.get("version") != 2 or not parsed.get("assets") is Array:
		catalog_error = "Неверный формат каталога Toolbox."
		return false
	for entry in parsed.assets:
		if not entry is Dictionary or entry.get("license") != "CC0" or not Cache.valid_hash(str(entry.get("package_sha256", ""))) or not Cache.safe_relative(str(entry.get("entrypoint", ""))):
			catalog_error = "Некорректная запись в каталоге Toolbox."
			return false
	var saved := Cache.store_verified("index.json", payload, Library.SERVER_INDEX_SHA256)
	if saved.is_empty():
		catalog_error = "Кэш Toolbox недоступен для записи. Открыта локальная библиотека."
		return false
	catalog_path = saved
	Library.reload()
	return true


func ensure_asset(asset_id: String, require_cache: bool = false) -> bool:
	var entry := Library.get_asset(asset_id)
	if entry.is_empty():
		last_error = "Ассет не найден в каталоге: " + asset_id
		return false
	var path := str(entry.get("file", ""))
	if path.begins_with("user://") or (not require_cache and _is_bundled(entry)):
		last_error = ""
		return true
	if not entry.has("asset_url"):
		last_error = "Файл ассета недоступен. Обновите каталог Toolbox."
		return false
	if _in_flight.has(asset_id):
		while _in_flight.has(asset_id):
			await download_finished
		return not Library.cached_asset_folder(entry).is_empty()
	_in_flight[asset_id] = true
	var bytes := await _request(entry.asset_url, MAX_PACKAGE_BYTES)
	var ok := _install_package(entry, bytes)
	last_error = "" if ok else "Не удалось загрузить, проверить или сохранить ассет: " + asset_id
	_in_flight.erase(asset_id)
	download_finished.emit(asset_id, ok)
	return ok


static func _is_bundled(entry: Dictionary) -> bool:
	var path := str(entry.get("file", ""))
	if not path.begins_with("res://toolbox_assets/") or ".." in path:
		return false
	# Exported builds may contain the imported resource but not the raw file.
	if FileAccess.file_exists(path):
		return FileAccess.get_sha256(path) == str(entry.get("sha256", ""))
	return ResourceLoader.exists(path)


static func _install_package(entry: Dictionary, bytes: PackedByteArray) -> bool:
	var digest := str(entry.get("package_sha256", ""))
	if bytes.is_empty() or bytes.size() > MAX_PACKAGE_BYTES or not Cache.valid_hash(digest) or _sha256(bytes) != digest:
		return false
	for store in Cache.ROOTS:
		var destination: String = store + "/assets/" + digest
		var archive_path := "%s/download-%d-%d.zip" % [destination, OS.get_process_id(), Time.get_ticks_usec()]
		if Cache.write_file(archive_path, bytes, digest) != OK:
			continue
		var zip := ZIPReader.new()
		var ok := zip.open(archive_path) == OK
		if ok:
			ok = _extract_files(zip, entry, destination)
			zip.close()
		DirAccess.remove_absolute(archive_path)
		if ok and Cache.write_file(destination + "/.verified", digest.to_utf8_buffer()) == OK and Library.verified_entry(entry, destination):
			return true
	return false


static func _extract_files(zip: ZIPReader, entry: Dictionary, destination: String) -> bool:
	var found_entrypoint := false
	for info in entry.get("package_files", []):
		if not info is Dictionary:
			return false
		var relative := str(info.get("path", ""))
		var checksum := str(info.get("sha256", ""))
		if not Cache.safe_relative(relative) or not Cache.valid_hash(checksum) or not zip.file_exists(relative):
			return false
		var data := zip.read_file(relative)
		if data.is_empty() or data.size() != int(info.get("size", -1)) or _sha256(data) != checksum:
			return false
		if Cache.write_file(destination.path_join(relative), data, checksum) != OK:
			return false
		if relative == entry.get("entrypoint", "") and checksum == entry.get("sha256", ""):
			found_entrypoint = true
	return found_entrypoint


func ensure_thumbnail(entry: Dictionary) -> String:
	var checksum := str(entry.get("thumbnail_sha256", ""))
	var bundled := str(entry.get("thumbnail", ""))
	if not Cache.valid_hash(checksum):
		return bundled
	if bundled.begins_with("res://toolbox_assets/") and FileAccess.file_exists(bundled) and FileAccess.get_sha256(bundled) == checksum:
		return bundled
	var relative := "thumbnails/" + checksum + ".png"
	var cached := Cache.verified_path(relative, checksum)
	if not cached.is_empty():
		return cached
	var bytes := await _request(str(entry.get("thumbnail_url", "")), 2 * 1024 * 1024)
	if bytes.is_empty() or _sha256(bytes) != checksum:
		return ""
	return Cache.store_verified(relative, bytes, checksum)


func _request(url: String, limit: int) -> PackedByteArray:
	for legacy in (["http://" + ReleaseProfile.legacy_host() + "/toolbox/", "https://" + ReleaseProfile.legacy_host() + "/toolbox/"] if not ReleaseProfile.legacy_host().is_empty() else []):
		if url.begins_with(legacy):
			url = "https://bobux.cc.cd/toolbox/" + url.trim_prefix(legacy)
	if not url.begins_with("https://bobux.cc.cd/toolbox/") or ".." in url or "\\" in url:
		return PackedByteArray()
	var request := HTTPRequest.new()
	request.max_redirects = 0
	request.timeout = 20
	request.body_size_limit = limit
	add_child(request)
	if request.request(url) != OK:
		request.queue_free()
		return PackedByteArray()
	var reply: Array = await request.request_completed
	request.queue_free()
	if int(reply[0]) != HTTPRequest.RESULT_SUCCESS or int(reply[1]) != 200:
		return PackedByteArray()
	return reply[3]


static func asset_folder(entry: Dictionary) -> String:
	var cached := Library.cached_asset_folder(entry)
	return cached if not cached.is_empty() else CACHE + "/assets/" + str(entry.get("package_sha256", ""))


static func _sha256(bytes: PackedByteArray) -> String:
	var hash_ := HashingContext.new()
	hash_.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hash_.update(bytes)
	return hash_.finish().hex_encode()
