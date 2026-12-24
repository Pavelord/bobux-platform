extends RefCounted

const SCENE := "res://scenes/place_editor/studio.tscn"
const BUSY := &"studio_download_active"
const MOUNTED_PIN := "bobux/mobile/studio_mounted_sha256"

static func valid_digest(digest: String) -> bool:
	return RegEx.create_from_string("^[0-9a-f]{64}$").search(digest) != null

static func mount(path: String, digest: String) -> bool:
	if not valid_digest(digest) or not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != digest: return false
	if ResourceLoader.exists(SCENE):
		return str(ProjectSettings.get_setting(MOUNTED_PIN, "")) == digest
	if not ProjectSettings.load_resource_pack(path, false) or not ResourceLoader.exists(SCENE): return false
	ProjectSettings.set_setting(MOUNTED_PIN, digest)
	return true

static func ensure(host: Control) -> bool:
	var digest := str(ProjectSettings.get_setting("bobux/mobile/studio_sha256", ""))
	if digest.is_empty() and not OS.has_feature("android") and not OS.has_feature("ios"):
		return ResourceLoader.exists(SCENE)
	if not valid_digest(digest):
		host.call("_show_lobby_notice", "Bobux Studio", "В этой сборке отсутствует корректная контрольная сумма Studio.")
		return false
	if ResourceLoader.exists(SCENE):
		if str(ProjectSettings.get_setting(MOUNTED_PIN, "")) == digest: return true
		host.call("_show_lobby_notice", "Bobux Studio", "Невозможно подтвердить установленный редактор. Перезапустите Bobux.")
		return false
	if host.has_meta(BUSY): return false
	var filename := "Studio-" + digest + ".zip"
	var path := "user://" + filename
	if mount(path, digest): return true
	host.set_meta(BUSY, true)
	var dialog := ConfirmationDialog.new()
	dialog.title = "Bobux Studio"
	dialog.dialog_text = "Для запуска Studio нужно один раз скачать редактор.
Без интернета можно продолжать играть в Bobux."
	dialog.ok_button_text = "Скачать"
	dialog.cancel_button_text = "Отмена"
	host.add_child(dialog)
	var choice := [false]
	dialog.confirmed.connect(func(): choice[0] = true)
	dialog.popup_centered()
	await dialog.visibility_changed
	await host.get_tree().process_frame
	dialog.queue_free()
	if not choice[0]:
		host.remove_meta(BUSY)
		return false
	var progress := AcceptDialog.new()
	progress.title = "Bobux Studio"
	progress.dialog_text = "Загрузка редактора…"
	progress.ok_button_text = "Отмена"
	host.add_child(progress)
	var temp := path + ".part"
	if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
	var request := HTTPRequest.new()
	request.max_redirects = 0
	request.use_threads = false
	request.timeout = 60
	request.body_size_limit = 16777216
	request.download_file = temp
	progress.add_child(request)
	progress.popup_centered()
	var result := [false]
	request.request_completed.connect(func(code: int, status: int, _headers: PackedStringArray, _body: PackedByteArray):
		result[0] = code == HTTPRequest.RESULT_SUCCESS and status == 200
		progress.hide())
	var url := MobileRuntime.DEFAULT_MOBILE_MANIFEST_URL.get_base_dir().path_join(filename)
	if url.begins_with("https://") and request.request(url) == OK:
		await progress.visibility_changed
	request.cancel_request()
	progress.queue_free()
	host.remove_meta(BUSY)
	if result[0] and FileAccess.file_exists(temp) and FileAccess.get_sha256(temp) == digest:
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) != digest:
			DirAccess.remove_absolute(path)
		if DirAccess.rename_absolute(temp, path) == OK and mount(path, digest): return true
	if FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
	host.call("_show_lobby_notice", "Bobux Studio", "Не удалось скачать или проверить редактор. Попробуйте снова при подключении к интернету. Остальная игра доступна.")
	return false
