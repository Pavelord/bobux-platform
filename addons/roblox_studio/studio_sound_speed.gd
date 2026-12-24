@tool
extends RefCounted
## Retune already attached voices without resolving SoundId, opening a file,
## changing streams, starting a player or reconfiguring the mixer.
const Mix := preload("res://addons/roblox_runtime/roblox_sound_groups.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const KEY := "PlaybackSpeed"


static func build(panel: RefCounted, playback: VBoxContainer, sound: Node) -> void:
	var pair := HBoxContainer.new()
	var bar := HSlider.new()
	var number := SpinBox.new()
	number.name = "AudioPlaybackSpeed"
	number.custom_minimum_size.x = 56
	bar.name = "AudioPlaybackSlider"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var speed := _speed(sound)
	var enabled := _allowed(panel._studio,sound) and speed > 0.0
	for control: Range in [bar,number]:
		control.min_value = 0.05 if control == bar else 0.01
		control.max_value = 4.0 if control == bar else 8.0
		control.step = 0.05 if control == bar else 0.01
		control.set_value_no_signal(speed if speed > 0.0 else 1.0)
		control.set("editable",enabled)
		control.tooltip_text = "Playback speed. Slider: 0.05–4; number: 0.01–8." if enabled else "Original speed preserved."
		panel._style_property_control(control)
		pair.add_child(control)
	var gesture := {}
	bar.drag_started.connect(func(): gesture.drag = true)
	bar.drag_ended.connect(func(_changed: bool): gesture.clear())
	bar.value_changed.connect(_edit.bind(panel._studio,sound,bar,number,gesture))
	number.value_changed.connect(_edit.bind(panel._studio,sound,number,bar,{}))
	panel._row(playback,KEY,pair)


static func _allowed(host: Node, sound: Node) -> bool:
	return is_instance_valid(host) and is_instance_valid(sound) and sound.is_inside_tree() \
		and not sound.is_queued_for_deletion() and host.is_ancestor_of(sound) and not host.is_restoring_history \
		and sound.get_meta("roblox_class","") == "Sound" and not host.studio_playtest_active \
		and not host._is_studio_property_editing_locked() and Mix.model_of(sound) == host.data_model


static func _valid(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.01 and value <= 8.0


static func _speed(sound: Node) -> float:
	var props: Variant = sound.get_meta("roblox_properties",{})
	if not props is Dictionary or props.is_typed() or props.is_read_only(): return -1.0
	var value: Variant = sound.get_meta(KEY,sound.get_meta("Pitch",props.get(KEY,props.get("Pitch",1.0))))
	return float(value) if _valid(value) else -1.0


static func _capture(sound: Node) -> Dictionary:
	var props: Variant = sound.get_meta("roblox_properties",{})
	if not props is Dictionary or props.is_typed() or props.is_read_only(): return {}
	var state := {"had":sound.has_meta("roblox_properties")}
	if props.has(KEY): state.prop = props[KEY]
	if sound.has_meta(KEY): state.meta = sound.get_meta(KEY)
	return state


static func _preservable(state: Dictionary) -> bool:
	if not state.get("had") is bool or (not state.had and state.has("prop")): return false
	if state.size() != 1 + int(state.has("prop")) + int(state.has("meta")): return false
	for name_ in ["meta","prop"]:
		if state.has(name_) and not _valid(state[name_]): return false
	return true


static func _write(sound: Node, state: Dictionary) -> void:
	var props: Dictionary = sound.get_meta("roblox_properties",{}).duplicate(false)
	if state.has("prop"): props[KEY] = state.prop
	else: props.erase(KEY)
	if state.has("meta"): sound.set_meta(KEY,state.meta)
	elif sound.has_meta(KEY): sound.remove_meta(KEY)
	if state.had or not props.is_empty(): sound.set_meta("roblox_properties",props)
	elif sound.has_meta("roblox_properties"): sound.remove_meta("roblox_properties")
	var rate := _speed(sound)
	if rate <= 0.0: return
	if sound is AudioStreamPlayer3D or sound is AudioStreamPlayer: sound.set("pitch_scale",rate)
	for voice in [sound.get_node_or_null("GlobalAudio"),sound.get_node_or_null("AudioStreamPlayer3D")]:
		if (voice is AudioStreamPlayer or voice is AudioStreamPlayer3D) and is_same(voice.get_meta("bobux_runtime_generated",false),true):
			voice.pitch_scale = rate


static func _edit(value: float, host: Node, sound: Node, field: Range, other: Range, gesture: Dictionary) -> void:
	if not _allowed(host,sound) or not is_instance_valid(field) or not is_instance_valid(other) \
			or not field.is_inside_tree() or not host.inspector_panel.is_ancestor_of(field) \
			or host.editor_selection.get_nodes() != [sound] or host.undo_history.is_empty(): return
	var old := _speed(sound)
	var before := _capture(sound)
	if old <= 0.0 or not _valid(value) or not _preservable(before) or value < field.min_value or value > field.max_value:
		if old > 0.0: field.set_value_no_signal(old)
		return
	other.set_value_no_signal(value)
	if is_equal_approx(old,value): return
	var after := {"had":true,"prop":value,"meta":value}
	_write(sound,after)
	if gesture.get("drag",false) and gesture.has("entry") and not host.undo_history.is_empty() \
			and host.redo_history.is_empty() and is_same(gesture.entry,host.undo_history.back()):
		var change: Dictionary = gesture.entry.property_edit[0]
		if change.after == before:
			change.after = after
			if change.sound_before == after:
				host.undo_history.pop_back()
				gesture.erase("entry")
			return
	var edit := {"target":weakref(sound), "ref":host.data_model._ensure_node_ref(sound),
		"key":KEY, "kind":"Sound", "sound_before":before, "after":after}
	var entry := {"label":"Edit Sound " + KEY,"property_edit":[edit]}
	History.append(host,entry)
	if gesture.get("drag",false): gesture.entry = entry


static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before","after"] or change.size() != 6 or not change.get("target") is WeakRef: return false
	if change.get("kind") != "Sound" or change.get("key") != KEY or not change.get("ref") is String or change.ref.is_empty(): return false
	var sound := change.target.get_ref() as Node
	if not _allowed(host,sound) or sound.get_meta("roblox_ref","") != change.ref: return false
	if not change.get("sound_before") is Dictionary or not change.get("after") is Dictionary: return false
	var before: Dictionary = change.sound_before
	var after: Dictionary = change.after
	if not _preservable(before) or not _preservable(after) or after.size() != 3 or after.prop != after.meta: return false
	if _capture(sound) != (after if direction == "before" else before): return false
	_write(sound,before if direction == "before" else after)
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
