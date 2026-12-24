extends VBoxContainer
## A separate, temporary parent moves the current fitted accessory with its
## chosen pin. The authoring poses and the live model never leave rest.
const Library := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const Motions := preload("res://addons/roblox_studio/studio_rig_motion_check.gd")
var context: Node
var view: SubViewportContainer
var modes := OptionButton.new()
var scrub := HSlider.new()
var play := Button.new()
var pivot: Node3D
var original := {}
var phase := 0.0
var mode := -1
var playing := false
var library: Library
var saved: RefCounted


func build(owner_view: Node) -> void:
	context = owner_view
	view = context.view
	name = "FitMotion"
	var controls := HBoxContainer.new()
	add_child(controls)
	modes.name = "FitMotionMode"
	modes.tooltip_text = "Try a motion here or save your own in Clip Editor. Apply fits the item at rest."
	modes.add_item("Rest")
	for i in 3: modes.add_item(Motions.CHECKS[i])
	modes.item_selected.connect(_mode)
	controls.add_child(modes)
	play.name = "FitMotionPlay"
	play.custom_minimum_size.x = 64
	play.pressed.connect(func(): _set_play(not playing))
	controls.add_child(play)
	scrub.name = "FitMotionTime"
	scrub.min_value = 0
	scrub.max_value = 1
	scrub.step = .001
	scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrub.accessibility_name = "Accessory motion time"
	scrub.tooltip_text = "Scrub to pause at a pose without changing the rig."
	scrub.value_changed.connect(_scrub)
	controls.add_child(scrub)
	set_process(false)
	hide()


func begin() -> void:
	if is_instance_valid(pivot): return
	for key in view._meshes: original[key] = view._meshes[key].transform
	pivot = Node3D.new()
	pivot.name = "FitPosePivot"
	view._stage.add_child(pivot)
	for piece in context.panel.copies: piece.reparent(pivot, false)
	context.panel.frame.reparent(pivot, false)
	var rig := instance_from_id(context.target) as Node3D
	if is_instance_valid(rig):
		library = Library.new()
		add_child(library)
		library.setup(rig)
		library.chosen.connect(_from_clip)
		library.invalid.connect(_bad_clip)
		library.visible = not library.disabled
	show()
	modes.select(0)
	_mode(0)


func finish() -> void:
	_set_play(false)
	hide()
	saved = null
	if is_instance_valid(library):
		library.free()
		library = null
	mode = -1
	original.clear()
	if not is_instance_valid(pivot): return
	for child in pivot.get_children(): child.reparent(view._stage, false)
	pivot.free()
	pivot = null


func _set_play(enabled: bool) -> void:
	if enabled and saved != null and phase >= 1.0: _seek(0.0)
	playing = enabled and mode >= 0
	play.text = "Pause" if playing else "Play"
	set_process(playing)


func _mode(choice: int) -> void:
	if choice != modes.selected or choice < 0 or choice > 3: return
	saved = null
	if is_instance_valid(library): library.select(0)
	_start(choice - 1)


func _from_clip(clip: RefCounted) -> void:
	if not context.panel._active() or not is_instance_valid(pivot) or not is_instance_valid(library) or not is_instance_valid(library.rig) \
			or library.rig.get_instance_id() != context.target or context.panel.chosen.get("id") != context.target:
		_bad_clip()
		return
	saved = clip
	modes.select(-1)
	modes.text = "Clip"
	_start(3)


func _bad_clip() -> void:
	modes.select(0)
	_mode(0)
	context.panel.hint.text = "Clip changed or incomplete. Reopen Full rig."


func _start(next: int) -> void:
	mode = next
	play.disabled = mode < 0
	scrub.editable = mode >= 0
	_set_play(mode >= 0)
	_seek(0.0)
	context._align()


func _scrub(value: float) -> void:
	_set_play(false)
	_seek(value)


func reanchor() -> void:
	if is_instance_valid(pivot): _seek(phase)


func _seek(value: float) -> void:
	if not is_instance_valid(pivot) or not is_instance_valid(context.body) or context.panel.chosen.is_empty(): return
	phase = value
	scrub.set_value_no_signal(value)
	var state: Dictionary = context.panel.chosen
	if mode < 0:
		pivot.transform = Transform3D.IDENTITY
		for key in original: view._meshes[key].transform = original[key]
		view._screen.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if saved != null: view.show_pose(saved.sample(phase * saved.duration()))
	else: view.show_pose(Motions.sample(state.kind == "R15", mode, phase, state.factor))
	var carrier: MeshInstance3D = view._meshes[state.limb]
	var live: Transform3D = carrier.transform * state.carrier_pose.affine_inverse() * state.frame
	live.basis = live.basis.scaled_local(Vector3.ONE * state.factor)
	pivot.transform = context.body.transform * live


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(pivot) or context.panel.is_queued_for_deletion():
		_set_play(false)
		return
	if not playing: return
	var duration: float = saved.duration() if saved != null else Motions.PERIODS[mode]
	var next := phase + delta / duration
	if saved != null and not saved.looped and next >= 1.0:
		_set_play(false)
		_seek(1.0)
	else:
		_seek(fposmod(next, 1.0))