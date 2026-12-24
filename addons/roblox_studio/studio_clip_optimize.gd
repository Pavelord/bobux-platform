extends ConfirmationDialog
## Private animation preview. A slider rebuilds a trial from the original
## keys, never from the previously reduced draft. Only Apply can commit it.
const Clip = preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Preview = preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Plan = preload("res://addons/roblox_studio/studio_clip_reduction.gd")
var editor: Window
var source: RefCounted
var preview := Preview.new()
var trial := Clip.new()
var plan := Plan.new()
var total := HSlider.new()
var scrub := HSlider.new()
var play := Button.new()
var heading := Label.new()
var time := Label.new()
var _before := {}
var _playing := false
var _clock := 0.0


func open(inspector: Window) -> void:
	editor = inspector
	editor._pause()
	editor.key_track.cancel()
	source = editor.clip
	_before = source.checkpoint(editor.clock)
	plan.build(source)
	trial.configure(editor.rig)
	trial.events = source.events.duplicate(true)
	trial.looped = source.looped
	trial.priority = source.priority
	name = "ClipOptimization"
	title = "Optimize Keyframes"
	theme = inspector.theme
	exclusive = true
	transient = true
	dialog_hide_on_ok = false
	ok_button_text = "Apply"
	inspector.add_child(self)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	column.add_child(preview)
	preview.build(editor.rig)
	preview._stage.rotation = editor.preview._stage.rotation
	column.add_child(heading)
	total.name = "TargetKeys"
	total.min_value = plan.minimum
	total.max_value = plan.count
	total.step = 1
	total.editable = plan.minimum < plan.count
	total.tooltip_text = "Number of whole-pose keys to keep"
	total.set_value_no_signal(plan.count)
	total.value_changed.connect(_change_count)
	column.add_child(total)
	var row := HBoxContainer.new()
	column.add_child(row)
	play.name = "PlayOptimization"
	play.text = "Play"
	play.custom_minimum_size.x = 52
	play.pressed.connect(_toggle)
	row.add_child(play)
	scrub.name = "OptimizeTime"
	scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrub.max_value = source.duration()
	scrub.step = .001
	scrub.value_changed.connect(_seek)
	row.add_child(scrub)
	time.custom_minimum_size.x = 76
	row.add_child(time)
	var note := Label.new()
	note.custom_minimum_size.x = 350
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Only redundant linear poses can be removed. Named keys, event timing and curves are protected. Local tolerance: 0.001 studs. Automatic key numbers may change."
	column.add_child(note)
	confirmed.connect(_apply)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	set_process(false)
	_clock = clampf(editor.clock, 0.0, source.duration())
	_change_count(plan.count)
	popup_centered_clamped(Vector2i(445, 498), .93)


func _change_count(value: float) -> void:
	var n := int(value)
	trial.keys = plan.frames(n)
	get_ok_button().disabled = n >= plan.count
	if plan.minimum == plan.count:
		heading.text = "No redundant linear keys found (%d keys)." % n
	else:
		heading.text = "Keep %d of %d keys    /    Remove %d" % [n, plan.count, plan.count - n]
	_sample(_clock)


func _sample(value: float) -> void:
	_clock = clampf(value, 0.0, trial.duration())
	scrub.set_value_no_signal(_clock)
	time.text = "%.3f s" % _clock
	preview.show_pose(trial.sample(_clock))


func _seek(value: float) -> void:
	_playing = false
	play.text = "Play"
	set_process(false)
	_sample(value)


func _toggle() -> void:
	if _playing:
		_seek(_clock)
		return
	if _clock >= trial.duration(): _sample(0.0)
	_playing = true
	play.text = "Pause"
	set_process(true)


func _process(delta: float) -> void:
	if not visible or not editor.visible:
		_seek(_clock)
		return
	var next := _clock + delta
	if next >= trial.duration():
		if not trial.looped:
			_seek(trial.duration())
			return
		next = fmod(next, trial.duration())
	_sample(next)


func _current() -> bool:
	return is_instance_valid(editor) and editor.visible and not editor.is_queued_for_deletion() \
		and editor.clip == source and is_instance_valid(editor.rig) and editor.rig.is_inside_tree() \
		and not editor.host.is_restoring_history and not editor.host._is_studio_editing_locked(false) \
		and source.keys == _before["keys"] and source.events == _before.events \
		and source.priority == _before.priority and source.looped == _before.looped


func _apply() -> void:
	if not _current():
		if is_instance_valid(editor): editor.status.text = "The draft changed. No keys were removed."
		hide()
		queue_free()
		return
	var target := int(total.value)
	if target >= plan.count or target < plan.minimum: return
	source.keys = plan.frames(target)
	source.record(_before, "Optimize keyframes")
	editor._rebuild_keys()
	editor._seek(_before.time)
	editor.status.text = "Removed %d keys in this draft. Save As to keep it." % (plan.count - target)
	hide()
	queue_free()
