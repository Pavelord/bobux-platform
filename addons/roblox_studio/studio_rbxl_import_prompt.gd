extends RefCounted

## Consent belongs to the interactive picker, not unattended API calls.
## Neither cancelling nor a failed preflight should touch the current place.
const Recovery := preload("res://addons/roblox_studio/studio_rbxl_import_recovery.gd")
const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")
const CANCEL := 0
const ACCEPT := 1
const DISCARD := 2

static func server_conversion(host: Node) -> bool:
	var choice := await _choose(host, "Convert on the Bobux server?",
		"This file needs online conversion.\nSend the entire place, including its scripts,\nto the Bobux server? It won't be published.",
		"Send and convert")
	return choice == ACCEPT

static func replace_document(host: Node) -> int:
	return await _choose(host, "Import Roblox Place",
		"Importing opens a new document.\nSave a separate local copy of the current place?\nYou can reopen it from File > Open Local Place.",
		"Save local copy", "Don't save")

static func _choose(host: Node, title: String, message: String, confirm: String, alternative := "") -> int:
	var dialog := ConfirmationDialog.new()
	dialog.title = host.tr(title)
	dialog.dialog_text = host.tr(message)
	dialog.ok_button_text = host.tr(confirm)
	dialog.cancel_button_text = host.tr("Cancel")
	var choice := [CANCEL]
	dialog.confirmed.connect(func() -> void: choice[0] = ACCEPT)
	if not alternative.is_empty():
		dialog.add_button(host.tr(alternative), true, "discard")
		dialog.custom_action.connect(func(action: StringName) -> void:
			if action == &"discard":
				choice[0] = DISCARD
				dialog.hide()
		)
	host.add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(430, 170), 0.96)
	while is_instance_valid(dialog) and dialog.visible:
		await host.get_tree().process_frame
	if is_instance_valid(dialog):
		dialog.queue_free()
	return int(choice[0])

## Reuse the already-written, isolated checkpoint after successful installation.
## No second serialization, cloud association or write to the previous file.
## A failed promotion must leave the complete original checkpoint on disk.
static func keep_local_copy(host: Node, recovery: Dictionary) -> Dictionary:
	var source := str(recovery.get("folder", ""))
	var failed := {"ok": false, "folder": source}
	if not Recovery._valid_folder(source):
		return failed
	var app_dir := DirAccess.open("user://")
	var recovery_dir := DirAccess.open(Recovery.ROOT)
	if app_dir == null or app_dir.is_link(Recovery.ROOT.get_file()) or recovery_dir == null or recovery_dir.is_link(source.get_file()):
		return failed
	var display_name := str(recovery.get("name", "Untitled Place")).left(64) + " (before import)"
	var dest: String = host._new_studio_folder("Import backup " + source.get_file().trim_prefix("place_"))
	var parent := DirAccess.open(dest.get_base_dir())
	if parent == null or parent.dir_exists(dest.get_file()) or parent.file_exists(dest.get_file()) or parent.is_link(dest.get_file()):
		return failed
	var meta: Dictionary = host._load_map_meta(source)
	if meta.is_empty() or not FileAccess.file_exists(MapJson.readable_path(source.path_join("map_data.json"))):
		return failed
	meta["name"] = display_name
	if not bool(MapJson.write_document(source.path_join("meta.json"), meta).get("ok", false)):
		return failed
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(dest)) != OK:
		return failed
	return {"ok": true, "folder": dest, "name": display_name}

static func show_copy_location(host: Node, retained: Dictionary) -> void:
	if retained.get("ok", false):
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Previous place saved in File > Open Local Place: %s. " % retained.name + host.toolbar_status_label.text
		return
	var prompt := AcceptDialog.new()
	prompt.title = host.tr("Local recovery copy")
	prompt.dialog_text = host.tr("The previous place was saved, but couldn't be added to Local Places.\nRecovery folder:") + "\n" + ProjectSettings.globalize_path(str(retained.get("folder", "")))
	prompt.confirmed.connect(prompt.queue_free)
	prompt.canceled.connect(prompt.queue_free)
	host.add_child(prompt)
	prompt.popup_centered_clamped(Vector2i(550, 170), 0.96)
