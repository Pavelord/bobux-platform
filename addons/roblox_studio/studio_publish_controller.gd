extends RefCounted
## Publish scene adapter. All UI state is tied to the active editor.
const PublishTarget := preload("res://addons/roblox_studio/studio_publish_target.gd")

static func open(host: Control, as_new := false) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return
	if is_instance_valid(host._publish_dialog) and not host._publish_dialog.is_queued_for_deletion():
		host._publish_dialog.grab_focus()
		return
	var meta: Dictionary = host._load_map_meta(host.current_map_folder)
	var saved_artwork := {}
	for entry in [["icon", "icon.png"], ["thumbnail", "thumbnail.png"]]:
		if not host.current_map_folder.is_empty() and bool(meta.get("custom_" + entry[0], false)):
			var image: Image = host._load_image_from_path(host.current_map_folder.path_join(entry[1]))
			if image != null:
				saved_artwork[entry[0]] = image
	host._show_viewport_document()
	var dialog := preload("res://addons/roblox_studio/studio_publish_dialog.gd").new()
	dialog.name = "StudioPublishDialog"
	dialog.visible = false
	host.add_child(dialog)
	host._publish_dialog = dialog
	dialog.setup(host.current_map_name, str(meta.get("description", "")), UserSession.username if UserSession.is_logged_in else "Me",
		host._capture_studio_map_thumbnail, host._load_image_from_path, saved_artwork, PublishTarget.linked_id(meta), as_new,
		bool(meta.get("publish_pending", false)), _load_destinations, meta)
	dialog.publish_requested.connect(host._submit_studio_publish.bind(dialog))
	dialog.popup_centered_clamped(Vector2i(960, 640), 0.92)

static func _load_destinations() -> Dictionary:
	return await PublishTarget.list_owned(CloudAPI)

static func _overwrite_selection(details: Dictionary) -> Dictionary:
	return {
		"id": str(details.get("target_id", "")).strip_edges(),
		"owner_id": str(details.get("target_owner_id", "")).strip_edges(),
		"cloud_version_id": str(details.get("target_version_id", "")).strip_edges(),
		"name": str(details.get("name", "")).strip_edges(),
		"description": details.get("description"),
	}

static func _same_selection(first: Dictionary, second: Dictionary) -> bool:
	for key in ["id", "owner_id", "cloud_version_id", "name", "description"]:
		if str(first.get(key, "")) != str(second.get(key, "")):
			return false
	return not str(first.get("id", "")).is_empty()

static func _same_fork_link(first: Dictionary, second: Dictionary) -> bool:
	for key in ["cloud_map_id", "cloud_owner_id", "cloud_version_id", "pending_cloud_map_id", "pending_cloud_owner_id", "pending_cloud_version_id"]:
		if first.get(key) != second.get(key):
			return false
	return true

static func submit(host: Control, details: Dictionary, dialog: Window) -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		dialog.show_error("Wait for the current operation to finish.")
		return
	var script_error: String = host._prepare_script_documents_for_save()
	if not script_error.is_empty():
		dialog.show_error(script_error)
		return
	var local_only := bool(details.get("local_only", false))
	var overwrite := bool(details.get("overwrite_existing", false))
	if overwrite and (local_only or not bool(details.get("copy", false))):
		dialog.show_error("Select an existing public destination again. Local drafts cannot overwrite a cloud map.")
		return
	if not host._begin_studio_operation("Save Local Draft" if local_only else "Publish"):
		dialog.show_error("Another operation is in progress.")
		return
	dialog.hide()
	var previous_name: String = host.current_map_name
	var previous_icon: bool = host.custom_icon_set
	var folder: String = host.current_map_folder
	if overwrite:
		# Publishing over another map must not rebind the document the user
		# currently has open. Retain a separate local copy keyed to the exact
		# reviewed destination so a recoverable failure can reuse it.
		var selection := _overwrite_selection(details)
		var attempted: Variant = dialog.get_meta("bobux_overwrite_selection", {})
		var attempted_folder := str(dialog.get_meta("bobux_overwrite_folder", ""))
		if attempted is Dictionary and _same_selection(attempted, selection) and not attempted_folder.is_empty():
			folder = attempted_folder
		else:
			folder = host._new_studio_folder(details.name)
			dialog.set_meta("bobux_overwrite_selection", selection)
			dialog.set_meta("bobux_overwrite_folder", folder)
		host.custom_icon_set = false
	elif folder.is_empty() or details.get("copy", false):
		folder = host._new_studio_folder(details.name)
		host.custom_icon_set = false
	host.current_map_name = details.name
	var result: Dictionary = await host._publish_map(folder, details)
	if overwrite:
		host.current_map_name = previous_name
		host.custom_icon_set = previous_icon
		if host.toolbar_status_label:
			if result.get("ok", false):
				host.toolbar_status_label.text = "Updated %s on Bobux. The source place remains open." % str(details.name)
			else:
				host.toolbar_status_label.text = str(result.get("error", "The destination was not confirmed."))
	elif result.get("local_saved", false):
		host._use_saved_local_place(folder)
		if host.toolbar_status_label:
			if local_only and result.get("ok", false): host.toolbar_status_label.text = "Saved local draft: " + host.current_map_name
			elif local_only: host.toolbar_status_label.text = "Scene saved. Check the draft details."
			elif result.get("ok", false): host.toolbar_status_label.text = "Published: " + host.current_map_name
			elif result.get("cloud_saved", false): host.toolbar_status_label.text = "Published. Reopen the cloud map to refresh its link."
			else: host.toolbar_status_label.text = "Local draft saved. Publication not confirmed."
	else:
		host.current_map_name = previous_name
		host.custom_icon_set = previous_icon
		if host.toolbar_status_label: host.toolbar_status_label.text = str(result.get("error", "Could not save this map."))
	host._end_studio_operation()
	if not is_instance_valid(dialog): return
	if result.get("ok", false):
		dialog.queue_free()
	else:
		if is_instance_valid(host.publish_progress_dialog): host.publish_progress_dialog.hide()
		var current_link := PublishTarget.linked_id(host._load_map_meta(folder)) if result.get("local_saved", false) and not overwrite else ""
		dialog.show_error(str(result.get("error", "Publish failed.")), result.get("local_saved", false),
			result.get("cloud_saved", false), str(result.get("recovery", "")), current_link)
		dialog.popup_centered_clamped(Vector2i(960, 640), 0.92)

static func save_and_publish(host: Control, folder: String, details: Dictionary) -> Dictionary:
	var map_name: String = details.name
	var local_only := bool(details.get("local_only", false))
	var existing: Dictionary = host._load_map_meta(folder)
	var overwrite := bool(details.get("overwrite_existing", false))
	var prepared := {}
	var remote_details := {}
	if overwrite:
		if local_only or not bool(details.get("copy", false)) or folder == host.current_map_folder:
			return {"ok": false, "error": "Choose a separate existing destination from Publish As."}
		if existing.is_empty() and FileAccess.file_exists(folder.path_join("map_data.json")):
			return {"ok": false, "error": "The local copy is already occupied. Close Publish and choose the map again."}
		var selection := _overwrite_selection(details)
		# Match the pinned selection before writing locally or uploading any
		# assets. A later change is also checked by the guarded upload itself.
		var guard: Dictionary = await PublishTarget.link_copy(CloudAPI, existing, selection)
		if not guard.get("ok", false):
			guard["recovery"] = "reselect_destination"
			return guard
		if host._load_map_meta(folder) != existing or (existing.is_empty() and FileAccess.file_exists(folder.path_join("map_data.json"))):
			return {"ok": false, "error": "The local copy changed while checking the destination. Close Publish and choose the map again."}
		prepared = guard.meta
		if guard.get("target") is Dictionary:
			remote_details = guard.target
	elif details.has("target_id") and details.target_id != PublishTarget.linked_id(existing):
		return {"ok": false, "error": "The destination changed. Close Publish and choose the map again."}
	if not local_only: host._show_publish_progress("Publishing Map", "Saving local draft...", 0.04)
	# Save the scene first. Never mark a folder for deletion on exit when
	# a network upload fails or the user cancels after a failed attempt.
	var original_icon: bool = host.custom_icon_set
	# Do not let the general save path overwrite the old icon with a
	# screenshot before the complete cover pair can be staged.
	if details.has("icon"): host.custom_icon_set = true
	var saved: bool = await host._save_map(folder)
	host.custom_icon_set = original_icon
	if not saved:
		return {"ok": false, "error": "Could not save this map locally. Check free space and folder permissions."}
	var meta: Dictionary = host._load_map_meta(folder)
	if overwrite and not _same_fork_link(meta, existing):
		return {"ok": false, "local_saved": true, "error": "The local copy changed. Nothing was sent to Bobux."}
	if details.has("icon") and details.has("thumbnail"):
		var artwork_error := _save_artwork(host, folder, details)
		if artwork_error != OK:
			return {"ok": false, "local_saved": true, "error": "Could not save the map images: " + error_string(artwork_error)}
		meta["custom_icon"] = details.custom_icon
		meta["custom_thumbnail"] = details.custom_thumbnail
	elif not local_only:
		return {"ok": false, "local_saved": true, "error": "Choose an icon and thumbnail before publishing."}
	meta["name"] = map_name
	meta["description"] = str(remote_details.get("description", details.description))
	meta["creator"] = UserSession.username if UserSession.is_logged_in else str(meta.get("creator", "Unknown"))
	meta["draft_unsaved"] = false
	if overwrite:
		# Copy only verified destination state. The remaining metadata belongs
		# to the new draft, not to the existing public map or the source.
		for key in ["cloud_map_id", "cloud_owner_id", "cloud_version_id", "is_published", "visibility"]:
			if prepared.has(key):
				meta[key] = prepared[key]
	meta["publish_pending"] = not local_only or meta.has("pending_cloud_version_id")
	if not PublishTarget.write_meta(folder, meta):
		return {"ok": false, "local_saved": true, "error": "Scene saved, but the map details could not be written. Upload stopped."}
	if local_only: return {"ok": true, "local_saved": true}
	host._show_publish_progress("Publishing Map", "Checking the cloud destination...", 0.24)
	var result: Dictionary = await host._upload_published_map_to_cloud(folder, map_name)
	result["local_saved"] = true
	if result.get("ok", false):
		var message := "Published '%s' to Bobux. Local copy saved." % map_name
		if overwrite:
			message = "Updated '%s' on Bobux. Your source place is still open; a separate local copy was saved." % map_name
		host._finish_publish_progress(true, message)
	return result

static func _save_artwork(host: Control, folder: String, details: Dictionary) -> Error:
	var error := preload("res://addons/roblox_studio/studio_publish_artwork.gd").save_pair(folder, details)
	if error == OK: host.custom_icon_set = true
	return error

static func capture(host: Control) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var source_viewport: SubViewport = host._get_studio_subviewport()
	if source_viewport == null or source_viewport.get_texture() == null:
		return null
	var image := source_viewport.get_texture().get_image()
	return image if image != null and not image.is_empty() else null

static func _ensure_progress(host: Control) -> void:
	if host.publish_progress_dialog != null and is_instance_valid(host.publish_progress_dialog):
		return
	host.publish_progress_dialog = AcceptDialog.new()
	host.publish_progress_dialog.title = "Publishing Map"
	host.publish_progress_dialog.min_size = Vector2(460, 170)
	host.publish_progress_dialog.exclusive = true

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(420, 110)
	host.publish_progress_dialog.add_child(box)

	host.publish_progress_label = Label.new()
	host.publish_progress_label.text = "Preparing..."
	host.publish_progress_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.publish_progress_label.add_theme_font_size_override("font_size", 14)
	box.add_child(host.publish_progress_label)

	host.publish_progress_bar = ProgressBar.new()
	host.publish_progress_bar.min_value = 0.0
	host.publish_progress_bar.max_value = 100.0
	host.publish_progress_bar.value = 0.0
	host.publish_progress_bar.show_percentage = false
	host.publish_progress_bar.custom_minimum_size = Vector2(0, 18)
	box.add_child(host.publish_progress_bar)
	host.add_child(host.publish_progress_dialog)

static func progress(host: Control, title: String, message: String, progress_ratio: float) -> void:
	_ensure_progress(host)
	host.publish_progress_dialog.title = title
	if host.publish_progress_label:
		host.publish_progress_label.text = message
	if host.publish_progress_bar:
		host.publish_progress_bar.value = clampf(progress_ratio, 0.0, 1.0) * 100.0
	var ok_button: Button = host.publish_progress_dialog.get_ok_button()
	if ok_button:
		ok_button.visible = false
	if not host.publish_progress_dialog.visible:
		host.publish_progress_dialog.popup_centered()

static func finish(host: Control, success: bool, message: String) -> void:
	_ensure_progress(host)
	host.publish_progress_dialog.title = "Publish Complete" if success else "Publish Failed"
	if host.publish_progress_label:
		host.publish_progress_label.text = message
	if host.publish_progress_bar:
		host.publish_progress_bar.value = 100.0 if success else 0.0
	var ok_button: Button = host.publish_progress_dialog.get_ok_button()
	if ok_button:
		ok_button.visible = true
		ok_button.text = "Done" if success else "Close"
	if not host.publish_progress_dialog.visible:
		host.publish_progress_dialog.popup_centered()
