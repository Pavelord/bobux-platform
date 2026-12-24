extends "res://scripts/place_editor/studio/controller.gd"

func _is_studio_editing_locked(show_message: bool = true) -> bool:
	if host.studio_operation_busy:
		if show_message and host.toolbar_status_label:
			host.toolbar_status_label.text = "%s is still running" % (host.studio_operation_name if not host.studio_operation_name.is_empty() else "Studio operation")
		return true
	if not host.studio_playtest_active:
		return false
	if show_message and host.toolbar_status_label:
		host.toolbar_status_label.text = "Stop Play before editing the scene"
	return true

func _is_studio_property_editing_locked() -> bool:
	return host.studio_operation_busy or host.is_restoring_history or (host.studio_playtest_active and host.studio_playtest_snapshot.is_empty())

func _begin_studio_operation(operation_name: String) -> bool:
	State.StudioJoint.cancel_pick(host)
	if host.studio_operation_busy:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "%s is already running" % (host.studio_operation_name if not host.studio_operation_name.is_empty() else "Studio operation")
		return false
	host.studio_operation_busy = true
	host.studio_operation_name = operation_name.strip_edges()
	return true

func _end_studio_operation() -> void:
	host.studio_operation_busy = false
	host.studio_operation_name = ""

func _open_operation_progress(title: String, file_name: String = "", cancel: Callable = Callable()) -> void:
	_close_operation_progress()
	host._operation_progress_layer = CanvasLayer.new()
	host._operation_progress_layer.layer = 60
	host.add_child(host._operation_progress_layer)
	var scrim := ColorRect.new()
	scrim.color = Color(0.05, 0.08, 0.13, 0.44)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	host._operation_progress_layer.add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.theme = host.theme
	scrim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := preload("res://addons/roblox_studio/studio_operation_progress.gd").new()
	host._operation_progress = panel
	var fit_card := func(): panel.custom_minimum_size.x = minf(445.0, maxf(center.size.x - 28.0, 192.0))
	center.resized.connect(fit_card)
	center.add_child(panel)
	fit_card.call()
	panel.dismissed.connect(_close_operation_progress)
	panel.begin(title, file_name, cancel)

func _show_operation_stage(message: String, done: int = 0, total: int = 0) -> void:
	if is_instance_valid(host._operation_progress):
		host._operation_progress.call("show_stage", message, done, total)

func _close_operation_progress() -> void:
	if is_instance_valid(host._operation_progress_layer):
		host._operation_progress_layer.hide()
		host._operation_progress_layer.queue_free()
	host._operation_progress_layer = null
	host._operation_progress = null

func _finish_rbxl_import() -> void:
	_end_studio_operation()
	if bool(host.last_rbxl_import_report.get("ok", false)):
		_close_operation_progress()
	elif is_instance_valid(host._operation_progress):
		host._operation_progress.call("show_failure", host.tr("Roblox import failed"), str(host.last_rbxl_import_report.get("error", "Could not import this place.")))

func _setup_studio_autosave() -> void:
	if host.studio_autosave_timer != null and is_instance_valid(host.studio_autosave_timer):
		return
	host.studio_autosave_timer = Timer.new()
	host.studio_autosave_timer.name = "StudioAutosaveTimer"
	host.studio_autosave_timer.wait_time = State.STUDIO_AUTOSAVE_INTERVAL_SECONDS
	host.studio_autosave_timer.one_shot = false
	host.studio_autosave_timer.timeout.connect(_autosave_current_studio_place)
	host.add_child(host.studio_autosave_timer)
	host.studio_autosave_timer.start()

func _autosave_current_studio_place() -> void:
	# Keep original saved maps and the active document binding untouched.
	if not host._place_lifecycle.can_make_decision() or not host._place_lifecycle.is_dirty(false):
		return
	var folder: String = host._place_lifecycle.prepare_recovery()
	if folder.is_empty() or not host._begin_studio_operation("Autosave"): return
	var save_ok: bool = await host._save_map(folder, false)
	if save_ok:
		var meta: Dictionary = host._load_map_meta(folder)
		meta["autosave"] = true
		meta["autosaved_from"] = host.current_map_folder
		meta["autosaved_at_unix"] = Time.get_unix_time_from_system()
		save_ok = State.PublishTarget.write_meta(folder, meta)
	host._end_studio_operation()
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Recovery snapshot saved" if save_ok else "Autosave failed"

func _ensure_directory_path(folder: String) -> void:
	if folder.strip_edges().is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
