extends AcceptDialog
## Bobux Avatar Setup: test a generated body on a detached viewport. Changing
## tabs, moving the scrubber or closing the dialog never writes a pose or rig.
const Probe := preload("res://addons/roblox_studio/studio_rig_probe.gd")
const Emotes := preload("res://addons/roblox_studio/studio_rig_emotes.gd")
const Motion := preload("res://addons/roblox_studio/studio_rig_setup_movement.gd")
const Preview := preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Rig := preload("res://addons/roblox_studio/roblox_character_factory.gd")
const Compare := preload("res://addons/roblox_studio/studio_rig_compare.gd")
const Closet := preload("res://addons/roblox_studio/studio_rig_clothing_trial.gd")
const Outfit := preload("res://addons/roblox_studio/studio_rig_outfit_editor.gd")
const ViewControls := preload("res://addons/roblox_studio/studio_rig_view_controls.gd")
const Library := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const PANEL := "StudioRigBodyCheck"
var host: Node
var model: Node3D
var preview := Preview.new()
var controls: ViewControls
var closet: Closet
var comparison: Compare
var status := Label.new()
var tabs := TabContainer.new()
var cursor := HSlider.new()
var clock := Label.new()
var play := Button.new()
var checks := ButtonGroup.new()
var rest_button: Button
var speeds := OptionButton.new()
var library: Library
var saved: RefCounted
var wearing := {}
var gesture := -1
var current := 0
var fraction := 0.0
var playing := false
var ratio := 1.0
var segmented := false
var base_colors := {}


# A zero-width wrapped Label can make an embedded, auto-sized dialog
# several screens tall on first layout. Give it an explicit measuring width.
static func inspect(studio: Node, selection: Node3D) -> void:
	var inspector := preload("res://addons/roblox_studio/studio_avatar_setup.gd").new()
	inspector.wrap_controls = false
	inspector.min_size = Vector2i(400, 258)
	inspector.size = Vector2i(530, 312)
	inspector.open(studio, selection)


static func handle(studio: Node, rig: Node3D) -> bool:
	var selected: Array = studio.editor_selection.get_nodes()
	if selected != [rig] or not rig.is_in_group("studio_character_models") or not Rig.RigScale.owns(rig): return false
	if studio.is_restoring_history or studio._is_studio_editing_locked(false) or studio.studio_playtest_active \
			or studio.active_document_script_id != 0 or studio._script_focus_mode: return true
	var prior := studio.get_node_or_null(PANEL) as Window
	if is_instance_valid(prior):
		if not prior.is_queued_for_deletion(): prior.grab_focus()
		return true
	var window := new()
	window._open(studio, rig)
	return true


func _text(parent: Control, text: String, height := 42) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(286, height)
	label.size = Vector2(286, height)
	parent.add_child(label)
	return label


func _page(label: String) -> VBoxContainer:
	var pad := MarginContainer.new()
	pad.name = label
	for side in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + side, 12)
	tabs.add_child(pad)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	pad.add_child(page)
	return page


func _open(studio: Node, rig: Node3D) -> void:
	host = studio
	model = rig
	segmented = Rig.Layout.kind(model) == "R15"
	name = PANEL
	title = "Avatar Setup   /   Check Body"
	exclusive = true
	theme = studio.theme
	ok_button_text = "Close"
	wrap_controls = false
	min_size = Vector2i(402, 202)
	size = Vector2i(430, 214)
	host.add_child(self)
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	set_process(false)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)
	status.name = "CheckBodyReport"
	status.clip_text = true
	status.add_theme_font_size_override("font_size", 14)
	var report := HBoxContainer.new()
	layout.add_child(report)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	report.add_child(status)
	var result := Probe.capture(model)
	if result.has("error"):
		for unused in [preview, tabs, cursor, clock, play, speeds]: unused.free()
		status.text = "%s   /   Check the rig" % rig.name
		_text(layout, result.error, 68).name = "CheckBodyIssue"
		_text(layout, "Nothing changed. Adapt can restore missing links on a complete body.", 52)
		popup_centered_clamped(Vector2i(430, 214), .96)
		return
	# Match the existing successful Setup action: expose Humanoid properties,
	# but do not run the repair command implicitly on a healthy selection.
	host._set_editor_selection([model.get_node("Humanoid")])
	host._show_properties_for_node(model.get_node("Humanoid"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(row)
	controls = ViewControls.new()
	row.add_child(controls)
	controls.mount(preview)
	wearing = Probe.populate(preview, model, result)
	ratio = 1.0 if Rig.RigScale._legacy(host, model) else Rig.RigScale.factor(host, model)
	preview._stage.scale = Vector3.ONE / maxf(.001, ratio)
	preview.custom_minimum_size = Vector2(292, 266)
	tabs.name = "CheckBodyTabs"
	tabs.custom_minimum_size = Vector2(347, 312)
	row.add_child(tabs)
	_motion_page()
	_layers_page()
	_color_page()
	comparison = Compare.new()
	report.add_child(comparison)
	comparison.capture(self)
	status.text = "%s   /   %s   ·   %d joints   ·   maximum rest gap %.3f studs" % [rig.name, Rig.Layout.kind(rig), result.links.size(), result.largest]
	var note := "Drag to orbit. Scroll to zoom. No scripts or clip events run. Preview changes do not affect your place."
	if wearing.missed > 0: note += " Skipped %d unavailable or unsupported parts." % wearing.missed
	_text(layout, note, 44)
	min_size = Vector2i(690, 448)
	size = Vector2i(736, 472)
	popup_centered_clamped(Vector2i(736, 472), .97)
	_pick(Motion.IDLE)


func _motion_page() -> void:
	var page := _page("Animations")
	var grid := GridContainer.new()
	var heading := Emotes.new()
	page.add_child(heading)
	grid.columns = 4
	page.add_child(grid)
	for i: int in Motion.ORDER:
		var button := Button.new()
		button.text = Motion.CHECKS[i]
		button.name = "Check" + button.text.replace(" ", "")
		button.tooltip_text = Motion.HINTS[i]
		button.toggle_mode = true
		button.button_group = checks
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 30
		button.pressed.connect(_pick.bind(i))
		grid.add_child(button)
		if i == Motion.REST: rest_button = button
		if i == Motion.IDLE: button.set_pressed_no_signal(true)
	heading.build(page, grid, checks, _emote)
	library = Library.new()
	page.add_child(library)
	library.setup(model)
	library.chosen.connect(_from_clip)
	library.invalid.connect(_bad_clip)
	var row := HBoxContainer.new()
	page.add_child(row)
	play.name = "PlayMotion"
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play.pressed.connect(func(): _set_playing(not playing))
	row.add_child(play)
	speeds.name = "PlaybackRate"
	for value in ["0.25×", "0.5×", "1×", "2×"]: speeds.add_item(value)
	speeds.select(2)
	row.add_child(speeds)
	cursor.name = "MotionTime"
	cursor.tooltip_text = "Scrub to pause at a pose. Rest returns to the bind pose."
	cursor.min_value = 0.0
	cursor.max_value = 1.0
	cursor.step = .001
	cursor.value_changed.connect(_scrub)
	page.add_child(cursor)
	clock.name = "MotionClock"
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(clock)


func _layers_page() -> void:
	var page := _page("Clothing")
	var art := _toggle(page, "ShowBodyArt", "Body decals", wearing.clothes)
	closet = Closet.new()
	page.add_child(closet)
	var edit := Button.new()
	edit.name = "OpenClassicClothing"
	edit.text = "Edit Classic Clothing…"
	edit.pressed.connect(_edit)
	page.add_child(edit)
	closet.build(self, art, edit)
	_text(page, "Review carries your choices into the editor. Only Apply Outfit changes the model.", 58)
	page = _page("Accessories")
	_toggle(page, "ShowHeadwear", "Mounted items", wearing.extras)
	var trial := preload("res://addons/roblox_studio/studio_rig_project_trial.gd").new()
	page.add_child(trial)
	trial.build(self)


func _toggle(page: Control, id: String, title_: String, copies: Array) -> CheckBox:
	var toggle := CheckBox.new()
	toggle.name = id
	toggle.text = "%s   /   %s pieces" % [title_, copies.size()]
	toggle.set_pressed_no_signal(true)
	toggle.disabled = copies.is_empty()
	toggle.toggled.connect(func(enabled: bool):
		for mesh: MeshInstance3D in copies: mesh.visible = enabled
		preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE)
	page.add_child(toggle)
	return toggle


func _color_page() -> void:
	var page := _page("Body")
	_text(page, "Compare one preview tone with the six authored body colors.", 46)
	var picker := ColorPickerButton.new()
	picker.name = "PreviewTone"
	picker.color = Color("#E9A471")
	picker.custom_minimum_size.y = 32
	picker.edit_alpha = false
	picker.color_changed.connect(_paint)
	page.add_child(picker)
	var reset := Button.new()
	reset.name = "OriginalTone"
	reset.text = "Restore original colors"
	reset.pressed.connect(func():
		for mesh in base_colors: mesh.material_override = base_colors[mesh]
		base_colors.clear()
		comparison.refresh()
		preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE)
	page.add_child(reset)
	_text(page, "For permanent changes select Body Colors in Explorer.", 60)


func _paint(tone: Color) -> void:
	for mesh: MeshInstance3D in preview._meshes.values():
		if not mesh.material_override is StandardMaterial3D: continue
		if not base_colors.has(mesh):
			base_colors[mesh] = mesh.material_override
			mesh.material_override = mesh.material_override.duplicate(false)
		var material := mesh.material_override as StandardMaterial3D
		material.albedo_color = Color(tone.r, tone.g, tone.b, material.albedo_color.a)
	comparison.refresh()
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _edit() -> void:
	if not visible or is_queued_for_deletion() or not is_instance_valid(model) or not model.is_inside_tree() \
			or not is_instance_valid(host) or host.is_restoring_history or host._is_studio_editing_locked(false) \
			or host.editor_selection.get_nodes() != [model.get_node_or_null("Humanoid")]: return
	if not closet.can_review(): return
	host._set_editor_selection([model])
	if Outfit.selected(host) != model:
		host._set_editor_selection([model.get_node("Humanoid")])
		status.text = "This character changed or is locked. Reselect it in Explorer."
		return
	hide()
	Outfit.new().open(host, model, closet.selected_trial())
	queue_free()


func _from_clip(clip: RefCounted) -> void:
	if not is_visible() or is_queued_for_deletion() or not is_instance_valid(host) or not is_instance_valid(model) \
			or not model.is_inside_tree() or host.editor_selection.get_nodes() != [model.get_node_or_null("Humanoid")]:
		_bad_clip()
		return
	for button in checks.get_buttons(): button.set_pressed_no_signal(false)
	gesture = -1
	saved = clip
	_activate(Motion.CHECKS.size())


func _bad_clip() -> void:
	_pick(Motion.REST)
	rest_button.set_pressed_no_signal(true)
	clock.text = "Clip changed or incomplete. Reopen Setup."


func _emote(index: int) -> void:
	if not is_visible() or is_queued_for_deletion() or index < 0 or index >= Emotes.LABELS.size(): return
	gesture = index
	saved = null
	library.select(0)
	_activate(Motion.CHECKS.size() + 1)


func _pick(index: int) -> void:
	gesture = -1
	saved = null
	library.select(0)
	_activate(index)


func _activate(index: int) -> void:
	current = index
	var can_play := index != Motion.REST
	play.disabled = not can_play
	cursor.editable = can_play
	speeds.disabled = not can_play
	var size_ := 8.0 if index == Motion.JUMP or saved != null or gesture >= 0 else 7.25
	if index in [Motion.RANGE, Motion.FALL]: size_ = 8.7
	controls.frame(size_)
	_set_playing(can_play)
	_seek(0)


func _scrub(value: float) -> void:
	_set_playing(false)
	_seek(value)


func _set_playing(value: bool) -> void:
	if value and (saved != null or current == Motion.FALL) and fraction >= 1.0: _seek(0.0)
	playing = value and current != Motion.REST
	play.text = "Pause" if playing else "Play"
	set_process(playing)


func _seek(value: float) -> void:
	fraction = value
	cursor.set_value_no_signal(value)
	var seconds := _seconds()
	clock.text = "%.2f s   /   %.2f s" % [value * seconds, seconds] if current != Motion.REST else "Rest"
	if gesture >= 0:
		clock.text = Emotes.LABELS[gesture] + "   " + clock.text
		preview.show_pose(Emotes.sample(segmented, gesture, value))
	elif saved != null: preview.show_pose(saved.sample(value * seconds))
	else: preview.show_pose(Motion.sample(segmented, current, value, ratio))
	comparison.follow_pose()


func _seconds() -> float:
	if gesture >= 0: return Emotes.PERIODS[gesture]
	return saved.duration() if saved != null else Motion.PERIODS[current]


func _process(delta: float) -> void:
	if not is_visible() or is_queued_for_deletion() or not is_instance_valid(model) or not model.is_inside_tree():
		_set_playing(false)
		return
	if playing:
		var rate: float = [.25, .5, 1.0, 2.0][speeds.selected]
		var next := fraction + delta * rate / _seconds()
		var once: bool = current == Motion.FALL or (saved != null and not saved.looped)
		if once and next >= 1.0:
			_set_playing(false)
			_seek(1.0)
		else:
			_seek(fposmod(next, 1.0))
