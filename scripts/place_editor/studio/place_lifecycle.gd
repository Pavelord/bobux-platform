extends "res://scripts/place_editor/studio/controller.gd"
## One local place and its recovery snapshot. Never deletes a saved place or
## a snapshot from another document. A Team Create/cloud save is a separate operation.
const NEW_REQUEST := &"bobux_studio_new_place"
const HISTORY_ID := &"_place_edit_revision"
const RECOVERY_ROOT := "user://autosave"
const OWNER_FILE := ".studio-recovery-owner"

class ChoiceDialog extends ConfirmationDialog:
	signal answered(choice: String)
	var completed := false

	func wire() -> void:
		confirmed.connect(finish.bind("save"))
		canceled.connect(finish.bind("cancel"))
		close_requested.connect(finish.bind("cancel"))
		custom_action.connect(finish)

	func finish(choice: String) -> void:
		if completed: return
		completed = true
		hide()
		answered.emit(choice)
		queue_free()

var ready := false
var deciding := false
var template_source := ""
var recovery_token := ""
var _returned_dirty := false
var _sequence := 0
var _saved_revision := 0
var _saved_fields := {}
var _tree: SceneTree
var _auto_quit := true
var _back_quit := true
var _owns_quit := false

func install_quit_guard() -> void:
	_tree = host.get_tree()
	if _tree == null or _tree.has_meta(GameState.STUDIO_CLOSE_GUARD): return
	_auto_quit = _tree.auto_accept_quit
	_back_quit = _tree.quit_on_go_back
	_tree.set_meta(GameState.STUDIO_CLOSE_GUARD, host.get_instance_id())
	_tree.auto_accept_quit = false
	_tree.quit_on_go_back = false
	_owns_quit = true

func restore_quit_guard() -> void:
	if not _owns_quit or not is_instance_valid(_tree): return
	if _tree.get_meta(GameState.STUDIO_CLOSE_GUARD, 0) != host.get_instance_id(): return
	_tree.remove_meta(GameState.STUDIO_CLOSE_GUARD)
	_tree.auto_accept_quit = _auto_quit
	_tree.quit_on_go_back = _back_quit
	_owns_quit = false

func start_document(source := "", return_is_dirty := false, return_token := "") -> void:
	template_source = source
	recovery_token = return_token if _valid_token(return_token) else Crypto.new().generate_random_bytes(16).hex_encode()
	ready = true
	_saved_revision = _current_revision()
	_saved_fields = _fields()
	_returned_dirty = return_is_dirty

func stamp_history(snapshot: Dictionary) -> void:
	_sequence += 1
	snapshot[HISTORY_ID] = _sequence

func _current_revision() -> int:
	if host.undo_history.is_empty(): return 0
	return int(host.undo_history.back().get(HISTORY_ID, -1))

func _fields() -> Dictionary:
	# Camera/selection/dock state aren't edits. Compare non-Undo scene controls
	# without serializing all parts, images or terrain on every exit.
	return {
		"title": host.current_map_name,
		"player": host._get_current_player_settings(),
		"mode": host._authored_mode.duplicate(true),
		"time": host.time_slider.value if is_instance_valid(host.time_slider) else 12.0,
		"music": host.current_music_source_paths.duplicate(),
		"music_volume": host.studio_music_volume,
		"music_enabled": host.studio_music_toggle_enabled,
		"sky": host.current_sky_source_path
	}

func scripts_dirty() -> bool:
	for key in host.open_scripts:
		var pane := host.open_scripts[key] as Control
		if not is_instance_valid(pane) or pane.is_queued_for_deletion(): continue
		var code: CodeEdit = host._find_code_edit(pane)
		if is_instance_valid(code) and host._script_editor_has_unsaved_changes(code): return true
	return false

func is_dirty(include_buffers := true) -> bool:
	return ready and (_returned_dirty or _current_revision() != _saved_revision or _fields() != _saved_fields
		or (include_buffers and scripts_dirty()))

func mark_saved() -> void:
	if not ready: return
	_returned_dirty = false
	_saved_revision = _current_revision()
	_saved_fields = _fields()
	forget_recovery()

func can_make_decision() -> bool:
	if deciding: return false
	if not ready or host.studio_operation_busy or host.studio_playtest_active or host.is_restoring_history:
		if is_instance_valid(host.toolbar_status_label):
			host.toolbar_status_label.text = "Stop Play or wait for the current Studio operation to finish."
		return false
	if host.is_gizmo_dragging or host.is_box_selecting or host.is_dragging_block:
		if is_instance_valid(host.toolbar_status_label):
			host.toolbar_status_label.text = "Finish or cancel the current edit first."
		return false
	return true

func confirm_transition() -> bool:
	if not can_make_decision(): return false
	if is_instance_valid(host.roblox_terrain_editor): host.roblox_terrain_editor.end_stroke()
	if not is_dirty(): return true
	deciding = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dialog := ChoiceDialog.new()
	dialog.name = "StudioUnsavedPlace"
	dialog.title = host.tr("Unsaved Changes")
	dialog.dialog_text = host.tr("Save changes to “%s” before closing this place?") % host.current_map_name
	dialog.ok_button_text = host.tr("Save")
	dialog.cancel_button_text = host.tr("Cancel")
	dialog.add_button(host.tr("Don't Save"), true, "discard")
	host.add_child(dialog)
	dialog.wire()
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()
	var choice: String = await dialog.answered
	var proceed := choice == "discard"
	if choice == "save": proceed = await host._place_files_controller.save_before_transition()
	deciding = false
	return proceed

func request_app_close() -> void:
	if not _owns_quit: return
	if not await confirm_transition(): return
	forget_recovery()
	Analytics.finish_session()
	_tree.quit()

func recovery_path() -> String:
	if not _valid_token(recovery_token): return ""
	return RECOVERY_ROOT.path_join("studio_" + recovery_token)

func prepare_recovery() -> String:
	var folder := recovery_path()
	if folder.is_empty(): return ""
	var user := DirAccess.open("user://")
	if user == null or user.is_link("autosave"): return ""
	if not user.dir_exists("autosave") and user.make_dir("autosave") != OK: return ""
	var parent := DirAccess.open(RECOVERY_ROOT)
	if parent == null or parent.is_link(folder.get_file()): return ""
	if parent.dir_exists(folder.get_file()):
		return folder if _owns_recovery(folder) else ""
	if parent.make_dir(folder.get_file()) != OK: return ""
	var marker := FileAccess.open(folder.path_join(OWNER_FILE), FileAccess.WRITE)
	if marker == null: return ""
	marker.store_string(recovery_token)
	marker.close()
	return folder if _owns_recovery(folder) else ""

func _valid_token(value: String) -> bool:
	if value.length() != 32: return false
	for c in value:
		if not "0123456789abcdef".contains(c): return false
	return true

func _owns_recovery(folder: String) -> bool:
	if folder.is_empty() or folder != recovery_path(): return false
	var user := DirAccess.open("user://")
	if user == null or user.is_link("autosave"): return false
	var parent := DirAccess.open(RECOVERY_ROOT)
	if parent == null or parent.is_link(folder.get_file()): return false
	var child := DirAccess.open(folder)
	if child == null or child.is_link(OWNER_FILE): return false
	var marker := FileAccess.open(folder.path_join(OWNER_FILE), FileAccess.READ)
	return marker != null and marker.get_length() == 32 and marker.get_as_text() == recovery_token

func forget_recovery() -> void:
	var folder := recovery_path()
	if not _owns_recovery(folder): return
	# Remove only files inside this document's generated and verified recovery
	# directory. Never recurse through a link or touch older recovery slots.
	var absolute := ProjectSettings.globalize_path(folder).simplify_path()
	var recovery_root := ProjectSettings.globalize_path(RECOVERY_ROOT).simplify_path()
	if absolute.get_base_dir() != recovery_root or absolute.get_file() != "studio_" + recovery_token: return
	var child := DirAccess.open(absolute)
	if child == null: return
	child.include_hidden = true
	# Hide the place itself first, including fallback data left by atomic JSON.
	for name in ["map_data.json", "map_data.json.previous", "meta.json"]:
		if child.file_exists(name) and not child.is_link(name):
			child.remove(name)
	_remove_owned_recovery_tree(absolute, absolute)

func _remove_owned_recovery_tree(path: String, boundary: String) -> void:
	if path != boundary and not path.begins_with(boundary + "/"): return
	var up := DirAccess.open(path.get_base_dir())
	var dir := DirAccess.open(path)
	if up == null or dir == null or up.is_link(path.get_file()): return
	dir.include_hidden = true
	for file in dir.get_files():
		if not dir.is_link(file): dir.remove(file)
	for subfolder in dir.get_directories():
		if subfolder.is_valid_filename() and subfolder not in [".", ".."] and not dir.is_link(subfolder):
			_remove_owned_recovery_tree(path.path_join(subfolder), boundary)
	up.remove(path.get_file())
