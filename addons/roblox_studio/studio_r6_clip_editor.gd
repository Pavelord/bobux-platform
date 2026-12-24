extends AcceptDialog
## Local R6 and segmented pose authoring. Changes remain in a private preview until Save As.
const TrackList = preload("res://addons/roblox_studio/studio_clip_tracks.gd")
const ViewEnd = preload("res://addons/roblox_studio/studio_clip_view_end.gd")
const CurveView = preload("res://addons/roblox_studio/studio_clip_curve_view.gd")
const Optimizer = preload("res://addons/roblox_studio/studio_clip_optimize.gd")
const Dock = preload("res://addons/roblox_studio/studio_clip_dock.gd")
const Clip = preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Timeline = preload("res://addons/roblox_studio/studio_clip_timeline.gd")
const EventTrack = preload("res://addons/roblox_studio/studio_clip_event_track.gd")
const Picker = preload("res://addons/roblox_studio/studio_clip_rig_picker.gd")
const RotationGizmo = preload("res://addons/roblox_studio/studio_clip_rotation.gd")
const JointPick = preload("res://addons/roblox_studio/studio_clip_joint_pick.gd")
const Preview = preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Rig = preload("res://addons/roblox_studio/roblox_character_factory.gd")

var host: Node
var rig: Node3D
var clip := Clip.new()
var dock: Dock
var _docked_session := false
var _dock_rows: Array[Control] = []
var preview: Preview
var preview_picker: JointPick
var curve_view: CurveView
var track_list: TrackList
var optimize: Button
var rotate_joint: Button
var move_joint: Button
var events: EventTrack
var key_track: Timeline
const EmoteSlots := preload("res://addons/roblox_studio/studio_emote_draft_slots.gd")
const TOGGLE_PLAY_EMOTE := 10
const Clipboard := preload("res://addons/roblox_studio/studio_animation_draft_clipboard.gd")
const COPY_SAVED_DRAFT := 11
const PASTE_DRAFT := 12
const SAVE_PASTED_DRAFT := 13
const MAX_PASTED_SESSIONS := 4
var _pasted: Array[Dictionary] = []
var library: OptionButton
var catalog_button: MenuButton
var title_field: LineEdit
var target: OptionButton
var angles: Array[SpinBox] = []
var offsets: Array[SpinBox] = []
var play_button: Button
var loop_button: CheckBox
var timeline: HSlider
var time_field: SpinBox
var view_end: ViewEnd
var key_list: HBoxContainer
var summary: Label
var status: Label
var remove_key: Button
var add_key: Button
var easing_style: OptionButton
var easing_direction: OptionButton
var priority: OptionButton
var previous_key: Button
var next_key: Button
var clock := 0.0
var playing := false
var _updating := false
var _drafts := {}
var _source := -1
var _rig_entries := 2
var _copied_pose: Dictionary = {}
var _paste_button: Button


func open(studio: Node, requested_draft: Node = null) -> void:
	host = studio
	if host._is_studio_editing_locked() or host.is_restoring_history:
		queue_free()
		return
	var current := host.get_node_or_null("StudioR6ClipEditor") as Window
	if current != null and not current.is_queued_for_deletion():
		if current.visible:
			current.grab_focus()
		elif is_instance_valid(current.dock):
			current.dock.inspect_pose()
		queue_free()
		return
	var picker := host.get_node_or_null(Picker.PANEL) as Picker
	rig = host._get_selected_character_root()
	if not Picker.compatible(rig) or not host.placement_parent.is_ancestor_of(rig):
		if picker != null:
			picker.dismiss()
		elif is_instance_valid(host.viewport_container_node) and host.viewport_container_node.is_visible_in_tree():
			Picker.new().open(studio, Dock.available(host))
		else:
			Rig._status(host, "Open the 3D view to select a rig.")
		queue_free()
		return
	if picker != null:
		_docked_session = is_instance_valid(picker.dock_toggle) and picker.dock_toggle.button_pressed and Dock.available(host)
		picker.dismiss()
	name = "StudioR6ClipEditor"
	title = "Clip Editor   /   " + str(rig.name)
	ok_button_text = "Back to timeline" if _docked_session else "Close"
	exclusive = true
	transient = true
	theme = studio.theme
	host.add_child(self, true)
	clip.configure(rig)
	_build()
	preview.build(rig)
	preview_picker = JointPick.new()
	preview_picker.setup(self)
	RotationGizmo.new().setup(self, rotate_joint, move_joint)
	_refresh_library()
	var initial := _rig_entries - 1 if _rig_entries > 2 else 0
	if is_instance_valid(requested_draft):
		for index in range(_rig_entries, library.item_count):
			if library.get_item_metadata(index) == requested_draft.get_instance_id():
				initial = index
				break
	_select_source(initial)
	visibility_changed.connect(_closed)
	set_process(false)
	if _docked_session: _dock_timeline()
	else: popup_centered_clamped(Vector2i(722, 530), 0.95)


func _closed() -> void:
	if visible or is_instance_valid(dock) or is_queued_for_deletion() or not is_inside_tree(): return
	if _docked_session:
		_pause()
		# Window visibility notifications may arrive while its controls are
		# traversed. Move them only after Godot has finished the close.
		_dock_timeline.call_deferred()
	else:
		set_process(false)
		queue_free()


func _dock_timeline() -> void:
	if visible or is_instance_valid(dock) or is_queued_for_deletion() or not is_inside_tree(): return
	if not is_instance_valid(host) or host.is_queued_for_deletion() or not is_instance_valid(rig) or not is_instance_valid(host.script_editor_home):
		queue_free()
		return
	key_track.cancel()
	dock = Dock.new()
	dock.attach(self, _dock_rows)


func _show_pose(pose: Dictionary) -> void:
	if is_instance_valid(dock):
		dock.preview.show_pose(pose)
	else:
		preview.show_pose(pose)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


func _label(parent: Control, text_: String, width := 0) -> Label:
	var label := Label.new()
	label.text = text_
	label.custom_minimum_size.x = width
	parent.add_child(label)
	return label


func _button(parent: Control, text_: String, action: Callable, button := Button.new()) -> Button:
	button.text = text_
	button.custom_minimum_size.y = 26
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _configure_spin(spin: SpinBox, lower: float, upper: float, step_: float) -> void:
	spin.min_value = lower
	spin.max_value = upper
	spin.step = step_
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size.x = 78


func _axis_row(parent: Control, title_: String, fields: Array[SpinBox], limit: float, step_: float) -> void:
	_label(parent, title_)
	var row := _row(parent)
	for axis in ["X", "Y", "Z"]:
		var spin := SpinBox.new()
		_configure_spin(spin, -limit, limit, step_)
		spin.prefix = axis
		spin.value_changed.connect(_axis_changed)
		fields.append(spin)
		row.add_child(spin)


func _option(row: HBoxContainer, label: String, node_name: String, domain: String, callback: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	option.accessibility_name = label
	option.tooltip_text = label
	for item in Clip.Runtime.Enums.DEFINITIONS[domain]:
		option.add_item(item[0], item[1])
	option.item_selected.connect(callback)
	row.add_child(option)
	return option


func _build() -> void:
	# The picker, a duplicate open and a locked document must not create
	# unparented controls or preview textures.
	preview = Preview.new()
	library = OptionButton.new()
	title_field = LineEdit.new()
	target = OptionButton.new()
	play_button = Button.new()
	loop_button = CheckBox.new()
	timeline = HSlider.new()
	time_field = SpinBox.new()
	key_list = HBoxContainer.new()
	summary = Label.new()
	status = Label.new()
	remove_key = Button.new()
	add_key = Button.new()
	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(610, 398)
	panel.add_theme_constant_override("separation", 8)
	add_child(panel)
	var files := _row(panel)
	_label(files, "Clip")
	library.custom_minimum_size.x = 175
	library.fit_to_longest_item = false
	library.item_selected.connect(_select_source)
	files.add_child(library)
	title_field.placeholder_text = "Animation name"
	title_field.max_length = 48
	title_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	files.add_child(title_field)
	_label(files, "Priority")
	priority = _option(files, "Animation priority", "ClipPriority", "AnimationPriority", _change_priority)
	var save := _button(files, "Save As", _save)
	save.name = "SaveAs"
	save.tooltip_text = "Create a new Animation under this rig. Save the place to keep your clips."
	catalog_button = MenuButton.new()
	catalog_button.name = "AnimationCatalogDraft"
	catalog_button.text = "Catalog Draft"
	catalog_button.tooltip_text = "Copy this clip into the place-local catalog; nothing is uploaded."
	files.add_child(catalog_button)
	var catalog_menu := catalog_button.get_popup()
	for category in Clip.CATALOG_CATEGORIES:
		catalog_menu.add_item("Save " + category + " draft")
	catalog_menu.add_separator()
	catalog_menu.add_item("Equip for Play Emotes", TOGGLE_PLAY_EMOTE)
	catalog_menu.add_separator()
	catalog_menu.add_item("Copy Saved Draft", COPY_SAVED_DRAFT)
	catalog_menu.add_item("Paste Draft", PASTE_DRAFT)
	catalog_menu.add_item("Save Pasted Draft", SAVE_PASTED_DRAFT)
	catalog_menu.about_to_popup.connect(_sync_catalog_options)
	catalog_menu.id_pressed.connect(_catalog_action)
	var body := _row(panel)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(preview)
	var properties := VBoxContainer.new()
	properties.custom_minimum_size.x = 300
	properties.add_theme_constant_override("separation", 8)
	body.add_child(properties)
	var header := _row(properties)
	_label(header, "Joint").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for spec in clip.joints:
		target.add_item(spec[0] + "   /   " + spec[2])
	target.select(3)
	target.item_selected.connect(func(_index: int): _seek(clock))
	properties.add_child(target)
	var fields := VBoxContainer.new()
	fields.add_theme_constant_override("separation", 8)
	properties.add_child(fields)
	_axis_row(fields, "Rotation (degrees)", angles, 180.0, 0.1)
	_axis_row(fields, "Translation (studs)", offsets, 32.0, 0.01)
	curve_view = CurveView.new()
	curve_view.setup(self, header, properties, fields)
	track_list = TrackList.new()
	track_list.setup(self, header, properties, fields)
	var curves := _row(properties)
	_label(curves, "Easing")
	easing_style = _option(curves, "Easing style", "ClipEasingStyle", "PoseEasingStyle", _change_easing)
	easing_direction = _option(curves, "Easing direction", "ClipEasingDirection", "PoseEasingDirection", _change_easing)
	easing_style.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	easing_direction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edits := _row(properties)
	_button(edits, "Reset joint", _clear_joint)
	_button(edits, "Reset pose", _clear_pose)
	rotate_joint = Button.new()
	rotate_joint.name = "RotateClipJoint"
	rotate_joint.text = "Rotate"
	edits.add_child(rotate_joint)
	move_joint = Button.new()
	move_joint.name = "MoveClipJoint"
	move_joint.text = "Move"
	edits.add_child(move_joint)
	var poses := _row(properties)
	_button(poses, "Copy pose", _copy_pose)
	_paste_button = _button(poses, "Paste pose", _paste_pose)
	_paste_button.disabled = true
	_button(poses, "Mirror", _mirror_pose).tooltip_text = "Swap left and right across the rig's local X axis"
	optimize = _button(poses, "Optimize...", _optimize)
	optimize.name = "OptimizeKeyframes"
	optimize.tooltip_text = "Optimize Keyframes: preview reducing redundant linear keys before changing your draft."
	summary.custom_minimum_size.x = 280
	summary.text = "Adjusting any axis sets a key at the playhead."
	properties.add_child(summary)
	var transport := _row(panel)
	previous_key = _button(transport, "Prev", _jump_key.bind(-1))
	previous_key.tooltip_text = "Previous keyframe"
	_button(transport, "Play", _play_pause, play_button)
	_button(transport, "Stop", _stop)
	next_key = _button(transport, "Next", _jump_key.bind(1))
	next_key.tooltip_text = "Next keyframe"
	loop_button.text = "Loop"
	loop_button.toggled.connect(func(value: bool):
		var before := clip.checkpoint(clock)
		clip.looped = value
		clip.record(before, "Loop")
		key_track.sync())
	transport.add_child(loop_button)
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.step = 0.001
	timeline.value_changed.connect(_seek)
	transport.add_child(timeline)
	_configure_spin(time_field, 0.0, Clip.MAX_SECONDS, 0.001)
	time_field.suffix = "s"
	time_field.size_flags_horizontal = Control.SIZE_SHRINK_END
	time_field.custom_minimum_size.x = 100
	time_field.value_changed.connect(_seek)
	transport.add_child(time_field)
	view_end = ViewEnd.new()
	view_end.setup(self, transport)
	var event_button := Button.new()
	transport.add_child(event_button)
	events = EventTrack.new()
	panel.add_child(events)
	events.setup(self, event_button)
	key_track = Timeline.new()
	panel.add_child(key_track)
	var key_row := _row(panel)
	_button(key_row, "+ Key", _add_key, add_key)
	_button(key_row, "Remove", _remove_key, remove_key)
	key_track.setup(self, key_row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 39
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	key_row.add_child(scroll)
	scroll.add_child(key_list)
	status.clip_text = true
	status.add_theme_color_override("font_color", Color("#235E98"))
	panel.add_child(status)
	_dock_rows = [files, transport, events, key_track, key_row, status]
	if not _docked_session and Dock.available(host):
		var dock_button := add_button("Dock timeline", true)
		dock_button.name = "DockClipTimeline"
		dock_button.tooltip_text = "Move this draft below the 3D view. Keep the playhead, pose, events and Undo."
		dock_button.pressed.connect(_dock_from_inspector.bind(dock_button), CONNECT_DEFERRED)


func _optimize() -> void:
	if not visible or has_node("ClipOptimization") or clip.keys.size() < 3: return
	if not is_instance_valid(rig) or not rig.is_inside_tree() or host._is_studio_editing_locked(false): return
	Optimizer.new().open(self)


func _dock_from_inspector(button: Button) -> void:
	if not visible or _docked_session or is_queued_for_deletion(): return
	if not Dock.available(host):
		status.text = "Return to the 3D view before docking the timeline."
		return
	# Use the same ownership and deferred reparent path as the rig picker.
	# A second dialog would lose the current draft, undo stack and clipboard.
	_docked_session = true
	button.hide()
	ok_button_text = "Back to timeline"
	hide()


func _refresh_library() -> void:
	library.clear()
	library.add_item("New / Blank")
	library.add_item("Example / Wave")
	_append_library_folder(rig.get_node_or_null(Clip.FOLDER), false)
	_rig_entries = library.item_count
	if is_instance_valid(host.placement_parent):
		_append_library_folder(host.placement_parent.get_node_or_null(Clip.CATALOG), true)
	for i in _pasted.size():
		library.add_item("Pasted / " + str(_pasted[i].name))
		library.set_item_metadata(library.item_count - 1, -1 - i)


func _append_library_folder(folder: Node, is_catalog: bool) -> void:
	if folder == null or folder.get_meta("roblox_class", "") != "Folder": return
	if is_catalog and folder.get_meta("roblox_properties", {}).get(Clip.CATALOG_MARKER) != true: return
	var children := folder.get_children()
	if is_catalog and children.size() > Clip.MAX_CATALOG_DRAFTS:
		children.resize(Clip.MAX_CATALOG_DRAFTS)
	for asset in children:
		var sequence := asset.get_node_or_null("Sequence")
		if asset.get_meta("roblox_class", "") != "Animation" or sequence == null:
			continue
		if sequence.get_meta("roblox_properties", {}).get(clip.version) == 1:
			var label := str(asset.name)
			if is_catalog:
				var category: String = str(asset.get_meta("roblox_properties", {}).get("BobuxCatalogCategory", ""))
				if category not in Clip.CATALOG_CATEGORIES: continue
				label = "%s / %s" % [category, label]
			library.add_item(label)
			library.set_item_metadata(library.item_count - 1, asset.get_instance_id())


func _select_source(index: int) -> void:
	_pause()
	key_track.cancel()
	if _source >= 0:
		_drafts[_source] = {"clip": clip, "name": title_field.text, "time": clock}
	var next := Clip.new()
	next.configure(rig)
	var next_time := 0.0
	var suggested := "Wave" if index == 1 else "Untitled Animation"
	if _drafts.has(index):
		next = _drafts[index].clip
		suggested = _drafts[index].name
		next_time = _drafts[index].time
	elif index < 2:
		next.reset(index == 1)
	else:
		var asset := instance_from_id(int(library.get_item_metadata(index))) as Node
		if not next.load_asset(asset):
			if _source >= 0:
				library.select(_source)
			else:
				_select_source(0)
			status.text = "This clip has missing or incompatible keys. No changes were made."
			return
		suggested = str(asset.name) + " Copy"
	clip = next
	_source = index
	library.select(index)
	title_field.text = suggested
	loop_button.set_pressed_no_signal(clip.looped)
	priority.select(priority.get_item_index(clip.priority))
	events.refresh()
	_rebuild_keys()
	_seek(next_time)
	status.text = "Draft only. Save As creates a new local Animation without replacing an earlier one."


func _change_priority(index: int) -> void:
	var before := clip.checkpoint(clock)
	clip.priority = priority.get_item_id(index)
	clip.record(before, "Priority")
	key_track.sync()
	status.text = "Priority changed for this draft. Save As to keep it."


func _change_easing(_index: int) -> void:
	_pause()
	var before := clip.checkpoint(clock)
	if clip.set_curve(clock, target.selected, easing_style.get_selected_id(), easing_direction.get_selected_id()):
		clip.record(before, "Easing")
		status.text = "Easing applies from this key to the next, for this joint only."
	_highlight()


func _jump_key(direction: int) -> void:
	for i in clip.keys.size():
		var index: int = i if direction > 0 else clip.keys.size() - i - 1
		var time: float = clip.keys[index].time
		if (time - clock) * direction > 0.0005:
			_seek(time)
			return


func _save() -> void:
	_pause()
	if host.is_restoring_history or not is_instance_valid(rig) or not Picker.compatible(rig) or not host.placement_parent.is_ancestor_of(rig):
		status.text = "The selected rig is no longer available."
		return
	var asset := clip.save_as(host, rig, title_field.text)
	if asset == null:
		status.text = "Use an unused name without /, :, dots or brackets. This clip was not saved."
		return
	_finish_save(asset)
	status.text = "Saved Animations/" + str(asset.name) + " on the rig. Save the place to keep it."
	Rig._status(host, status.text)


func _selected_catalog_asset() -> Node:
	var selected := library.selected
	if selected < _rig_entries or selected >= library.item_count: return null
	var id := int(library.get_item_metadata(selected))
	return instance_from_id(id) as Node if id > 0 and is_instance_id_valid(id) else null


func _sync_play_emote_option() -> void:
	var popup := catalog_button.get_popup()
	var index := popup.get_item_index(TOGGLE_PLAY_EMOTE)
	var folder := EmoteSlots.Index.folder_for(host.placement_parent)
	var id := EmoteSlots.uri(_selected_catalog_asset(), folder)
	popup.set_item_disabled(index, id.is_empty())
	popup.set_item_text(index, "Remove from Play Emotes" if EmoteSlots.equipped(folder, id) else "Equip for Play Emotes")


func _sync_catalog_options() -> void:
	_sync_play_emote_option()
	var popup := catalog_button.get_popup()
	var has_local_place := not Clipboard.context(host).is_empty()
	popup.set_item_disabled(popup.get_item_index(COPY_SAVED_DRAFT), not has_local_place or _selected_catalog_asset() == null)
	popup.set_item_disabled(popup.get_item_index(PASTE_DRAFT), not has_local_place or _pasted.size() >= MAX_PASTED_SESSIONS)
	var selected := library.selected
	var chosen: Variant = library.get_item_metadata(selected) if selected >= _rig_entries else null
	popup.set_item_disabled(popup.get_item_index(SAVE_PASTED_DRAFT), not (chosen is int and chosen < 0))


func _paste_saved_catalog_draft() -> void:
	if _pasted.size() >= MAX_PASTED_SESSIONS:
		status.text = "This editor already has four pasted drafts. Save and reopen it to paste more."
		return
	var data := Clipboard.read(host, rig)
	if data.is_empty():
		status.text = "No compatible clipboard draft for this local place and rig."
		return
	_pasted.append(data)
	library.add_item("Pasted / " + str(data.name))
	var row := library.item_count - 1
	library.set_item_metadata(row, -_pasted.size())
	_drafts[row] = data
	_select_source(row)
	status.text = "Pasted into a separate preview. Save Pasted Draft to create an independent copy."


func _catalog_action(index: int) -> void:
	match index:
		COPY_SAVED_DRAFT:
			status.text = "Copied saved draft. Open another local place to paste it." if Clipboard.capture(host, rig, _selected_catalog_asset()) else "No compatible saved local draft was copied."
			return
		PASTE_DRAFT:
			_paste_saved_catalog_draft()
			return
		SAVE_PASTED_DRAFT:
			var selected := library.selected
			var chosen: Variant = library.get_item_metadata(selected) if selected >= _rig_entries else null
			if chosen is int and chosen < 0 and -chosen <= _pasted.size():
				_save_catalog_draft(Clip.CATALOG_CATEGORIES.find(_pasted[-1 - chosen].category))
			return
	if index != TOGGLE_PLAY_EMOTE:
		_save_catalog_draft(index)
		return
	var asset := _selected_catalog_asset()
	var folder := EmoteSlots.Index.folder_for(host.placement_parent)
	var id := EmoteSlots.uri(asset, folder)
	if id.is_empty(): return
	var equip := not EmoteSlots.equipped(folder, id)
	if not EmoteSlots.set_equipped(host, asset, equip):
		status.text = "Could not change Play Emotes. The place may already have eight equipped."
		return
	_sync_play_emote_option()
	status.text = "Equipped for local Play. Save the place to keep this assignment." if equip else "Removed from local Play Emotes."
	Rig._status(host, status.text)


func _save_catalog_draft(index: int) -> void:
	_pause()
	if index < 0 or index >= Clip.CATALOG_CATEGORIES.size(): return
	if host.is_restoring_history or not is_instance_valid(rig) or not Picker.compatible(rig) or not host.placement_parent.is_ancestor_of(rig):
		status.text = "The selected rig is no longer available."
		return
	var category: String = Clip.CATALOG_CATEGORIES[index]
	var asset := clip.save_as(host, rig, title_field.text, category)
	if asset == null:
		status.text = "Catalog draft not saved. Choose a new name and a compatible rig."
		return
	_finish_save(asset)
	status.text = "Saved %s draft locally. Save the place to keep it; not uploaded." % category
	Rig._status(host, status.text)


func _finish_save(asset: Node) -> void:
	# Catalog entries can reorder the library. Move unsaved sessions by source
	# identity instead of attaching them to whichever row now has the old index.
	var by_source := {}
	for index in _drafts:
		if index < 2:
			by_source[index] = _drafts[index]
		elif index < library.item_count:
			by_source[library.get_item_metadata(index)] = _drafts[index]
	if _source >= 0 and _source < library.item_count:
		var source: Variant = _source if _source < 2 else library.get_item_metadata(_source)
		by_source[source] = {"clip": clip, "name": title_field.text, "time": clock}
	_refresh_library()
	_drafts.clear()
	_source = -1
	var saved_index := 0
	for index in library.item_count:
		var source: Variant = index if index < 2 else library.get_item_metadata(index)
		if by_source.has(source): _drafts[index] = by_source[source]
		if source == asset.get_instance_id(): saved_index = index
	_select_source(saved_index)


func _set_time(value: float) -> void:
	clock = clampf(value, 0.0, Clip.MAX_SECONDS)
	timeline.set_value_no_signal(clock)
	time_field.set_value_no_signal(clock)
	var pose := clip.sample(clock)
	var frame: Transform3D = pose.get(clip.joints[target.selected][2], Transform3D.IDENTITY)
	var rotation := frame.basis.get_euler() * (180.0 / PI)
	_updating = true
	for axis in 3:
		angles[axis].set_value_no_signal(rotation[axis])
		offsets[axis].set_value_no_signal(frame.origin[axis])
	_updating = false
	_show_pose(pose)
	_highlight()


func _seek(value: float) -> void:
	_pause()
	_set_time(value)


func _axis_changed(_value: float) -> void:
	if _updating:
		return
	var degrees := Vector3(angles[0].value, angles[1].value, angles[2].value)
	var local := Vector3(offsets[0].value, offsets[1].value, offsets[2].value)
	_write_joint(Transform3D(Basis.from_euler(degrees * (PI / 180.0)), local))


func _write_joint(transform_: Transform3D) -> void:
	var pose := clip.sample(clock)
	pose[clip.joints[target.selected][2]] = transform_
	_write_pose(pose)


func _write_pose(pose: Dictionary) -> void:
	_pause()
	var before := clip.checkpoint(clock)
	if not clip.set_frame(clock, pose):
		status.text = "A clip can contain up to %d keys." % Clip.MAX_KEYS
		_set_time(clock)
		return
	clip.record(before, "Set pose")
	if before["keys"].size() != clip.keys.size():
		_rebuild_keys()
	_show_pose(pose)
	_highlight()
	status.text = "Draft changed. Save As to add this clip to your rig."


func _clear_joint() -> void:
	_write_joint(Transform3D.IDENTITY)
	_set_time(clock)


func _clear_pose() -> void:
	_write_pose({})
	_set_time(clock)


func _copy_pose() -> void:
	_copied_pose = clip.sample(clock)
	_paste_button.disabled = false
	status.text = "Pose copied. Move the playhead to paste it at a different time."


func _paste_pose() -> void:
	_write_pose(_copied_pose)
	_set_time(clock)


func _mirror_pose() -> void:
	var pose := clip.sample(clock)
	var result := {}
	var reflect := Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK)
	for spec in clip.joints:
		var limb: String = spec[2]
		var opposite := limb.replace("Left", "Right") if limb.begins_with("Left") else limb.replace("Right", "Left")
		var value: Transform3D = pose.get(opposite, Transform3D.IDENTITY)
		result[limb] = Transform3D(reflect * value.basis * reflect, reflect * value.origin)
	_write_pose(result)
	_set_time(clock)


func _add_key() -> void:
	_write_pose(clip.sample(clock))


func _remove_key() -> void:
	_pause()
	var index := clip.index_at(clock)
	if not clip.can_remove_key(index):
		return
	var before := clip.checkpoint(clock)
	clip.keys.remove_at(index)
	clip.record(before, "Remove keyframe")
	_rebuild_keys()
	_set_time(minf(clock, clip.duration()))
	status.text = "Key removed from this draft."


func _rebuild_keys() -> void:
	for child in key_list.get_children():
		key_list.remove_child(child)
		child.queue_free()
	for entry in clip.keys:
		var caption := "%.3f" % entry.time
		if entry.has("name"): caption += "   " + str(entry.name)
		var button := _button(key_list, caption, _seek.bind(entry.time))
		button.toggle_mode = true
	timeline.max_value = maxf(view_end.refresh(), 0.001)
	_highlight()


func _highlight() -> void:
	var index := clip.index_at(clock)
	for button in key_list.get_children():
		button.set_pressed_no_signal(button.get_index() == index)
	previous_key.disabled = clock <= float(clip.keys.front().time) + 0.0005
	next_key.disabled = clock >= clip.duration() - 0.0005
	var curve := clip.curve_at(index, clip.joints[target.selected][2])
	easing_style.disabled = index < 0
	easing_direction.disabled = index < 0 or curve.get("style", 0) in [0, 1]
	easing_style.select(easing_style.get_item_index(curve.get("style", 0)) if index >= 0 else -1)
	easing_direction.select(easing_direction.get_item_index(curve.get("direction", 0)) if index >= 0 else -1)
	easing_style.tooltip_text = "Easing for this joint on the selected key" if index >= 0 else "Select or add a keyframe first"
	optimize.disabled = clip.keys.size() < 3
	remove_key.disabled = not clip.can_remove_key(index)
	remove_key.tooltip_text = "Move later events before shortening the clip" if remove_key.disabled and index > 0 and clip.keys.size() > 2 else "Remove pose key"
	events.sync()
	key_track.sync()
	curve_view.sync()
	track_list.sync()
	add_key.disabled = index >= 0 or clip.keys.size() >= Clip.MAX_KEYS
	summary.text = "%d keys   /   %.3f s\nClick a limb to pose it. Drag to orbit." % [clip.keys.size(), clip.duration()]


func _play_pause() -> void:
	if playing:
		_pause()
		return
	if clock >= clip.duration():
		_set_time(0.0)
	playing = true
	play_button.text = "Pause"
	set_process(true)


func _pause() -> void:
	playing = false
	play_button.text = "Play"
	set_process(false)


func _stop() -> void:
	_pause()
	_set_time(0.0)


func _process(delta: float) -> void:
	if not playing:
		return
	var next := clock + delta
	if next >= clip.duration():
		if not clip.looped:
			_pause()
			_set_time(clip.duration())
			return
		next = fmod(next, clip.duration())
	_set_time(next)

