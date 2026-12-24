extends PanelContainer
## Dock only the timeline controls. Keeping the hidden inspector as controller
## preserves unsaved drafts and its 3D preview's render-resource ownership.
const Preview = preload("res://addons/roblox_studio/studio_r6_preview.gd")
var editor: Window
var host: Control
var preview: Preview
var _workspace: Node3D
var _panel: Control
var _rows: Array[Control] = []
var _indices: Array[int] = []
var _scroll := ScrollContainer.new()
var _content := HBoxContainer.new()
var _title := Label.new()


static func available(studio: Control) -> bool:
	return is_instance_valid(studio.script_editor_home) and studio.script_editor_home is VBoxContainer \
			and is_instance_valid(studio.viewport_container_node) and studio.viewport_container_node.is_visible_in_tree() \
			and not studio._is_mobile_studio_runtime() and not studio._is_studio_editing_locked(false) \
			and not studio.is_restoring_history and not studio._script_focus_mode and studio.active_document_script_id == 0


func attach(window: Window, rows: Array[Control]) -> void:
	editor = window
	host = editor.host
	_workspace = host.placement_parent
	_rows = rows
	_panel = rows[0].get_parent()
	for row in rows: _indices.append(row.get_index())
	name = "StudioClipDock"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	var style: StyleBoxFlat = host._studio_panel_style(Color("#F7F9FC"), Color("#BBC6D3"), 1, 2)
	style.set_content_margin_all(5)
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	add_child(column)
	var header: HBoxContainer = editor._row(column)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var inspect: Button = editor._button(header, "Pose inspector", inspect_pose)
	inspect.name = "ClipInspector"
	inspect.tooltip_text = "Choose joints, edit their pose and easing, or orbit the larger preview."
	var close: Button = host._create_studio_icon_button("Close", "Close Animation Editor", Vector2(24, 24))
	close.name = "CloseClipDock"
	close.tooltip_text = "Close Animation Editor and discard unsaved drafts"
	close.pressed.connect(dismiss)
	header.add_child(close)
	column.add_child(_scroll)
	_scroll.add_child(_content)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 7)
	preview = Preview.new()
	preview.name = "DockPreview"
	_content.add_child(preview)
	var tracks := VBoxContainer.new()
	tracks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tracks.custom_minimum_size.x = 550
	_content.add_child(tracks)
	host.script_editor_home.add_child(self)
	preview.build(editor.rig)
	preview.custom_minimum_size = Vector2(150, 150)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview._stage.rotation = editor.preview._stage.rotation
	preview.show_pose(editor.clip.sample(editor.clock))
	for row in _rows: row.reparent(tracks, false)
	editor.tree_exiting.connect(queue_free)
	editor.rig.renamed.connect(_update_title)
	_content.minimum_size_changed.connect(_resize_tracks)
	host.script_editor_home.resized.connect(_resize_tracks)
	_update_title()
	_resize_tracks()


func _update_title() -> void:
	_title.text = "Animation Editor   /   " + str(editor.rig.name)


func _resize_tracks() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	# The workspace must keep its existing split widths and a usable viewport.
	# When a second side panel or Events makes space scarce, scroll only here.
	var area: Vector2 = get_parent().size
	var need := _content.get_combined_minimum_size()
	var extra := 20.0 if need.x > area.x - 12.0 else 0.0
	_scroll.custom_minimum_size.y = clampf(need.y + extra, 70.0, maxf(70.0, area.y - 255.0))


func _bound() -> bool:
	return is_instance_valid(editor) and not editor.is_queued_for_deletion() and is_instance_valid(host) \
			and not host.is_queued_for_deletion() and is_instance_valid(_workspace) and _workspace == host.placement_parent \
			and is_instance_valid(editor.rig) and not editor.rig.is_queued_for_deletion() and _workspace.is_ancestor_of(editor.rig)


func _process(_delta: float) -> void:
	if is_queued_for_deletion(): return
	if not _bound():
		dismiss()
		return
	if not available(host):
		if editor.playing: editor._pause()
		hide()
		return
	if not visible:
		show()
		_resize_tracks()


func _input(event: InputEvent) -> void:
	# Delete must never fall through to the currently selected scene object,
	# even on a protected first key. Text fields still handle their own keys.
	if not event is InputEventKey or not event.pressed or not is_visible_in_tree() or not _bound(): return
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not is_ancestor_of(focus) or focus is LineEdit: return
	if focus == editor.key_track and editor.key_track.reserve_group_action(event):
		get_viewport().set_input_as_handled()
		return
	var undo_key: bool = event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]
	if not undo_key and event.keycode not in [KEY_DELETE, KEY_BACKSPACE]: return
	get_viewport().set_input_as_handled()
	if event.echo: return
	if undo_key:
		editor.key_track._restore(event.keycode == KEY_Y or event.shift_pressed)
	elif focus == editor.key_track:
		editor.key_track.cancel()
		editor._remove_key()


func inspect_pose() -> void:
	if is_queued_for_deletion() or not _bound() or not available(host): return
	hide()
	editor.key_track.cancel()
	for i in _rows.size():
		_rows[i].reparent(_panel, false)
		_panel.move_child(_rows[i], _indices[i])
	editor.dock = null
	editor.preview._stage.rotation = preview._stage.rotation
	editor._set_time(editor.clock)
	editor.popup_centered_clamped(Vector2i(722, 530), 0.95)
	queue_free()


func dismiss() -> void:
	if is_queued_for_deletion(): return
	hide()
	if is_instance_valid(editor) and not editor.is_queued_for_deletion():
		editor._pause()
		editor.queue_free()
	queue_free()
