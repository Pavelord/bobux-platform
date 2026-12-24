extends RefCounted

const INPUT_BRIDGE = preload("res://addons/roblox_studio/roblox_input_bridge.gd")
const SOURCE := &"_bobux_textbox_source"
const FOCUS_INPUT := &"_bobux_textbox_focus_input"
const SUBMITTED := &"_bobux_textbox_submitted"


static func bind(view: LineEdit, source: LineEdit, engine: Node) -> void:
	var source_ref := weakref(source)
	view.set_meta(SOURCE, source_ref)
	view.text_changed.connect(_update_text.bind(source_ref, engine))
	view.focus_entered.connect(func():
		var target: LineEdit = source_ref.get_ref()
		if not is_instance_valid(target):
			return
		var props: Dictionary = target.get_meta("roblox_properties", {})
		if bool(props.get("ClearTextOnFocus", true)):
			view.text = ""
			_update_text("", source_ref, engine)
		engine.fire_roblox_instance_event(target, "Focused", [])
		if engine.has_method("notify_textbox_focus"): engine.notify_textbox_focus(target, true)
	)
	view.focus_exited.connect(func():
		var submitted := bool(view.get_meta(SUBMITTED, false))
		var input: Variant = view.get_meta(FOCUS_INPUT, null) if view.has_meta(FOCUS_INPUT) else null
		if view.has_meta(SUBMITTED):
			view.remove_meta(SUBMITTED)
		var target: LineEdit = source_ref.get_ref()
		if is_instance_valid(target):
			_update_text(view.text, source_ref, engine)
			engine.fire_roblox_instance_event(target, "FocusLost", [submitted, input])
		if engine.has_method("notify_textbox_focus"): engine.notify_textbox_focus(target, false)
	)
	view.text_submitted.connect(func(_text: String): release(view, true, false))


static func projected(source: LineEdit) -> LineEdit:
	var view_ref: Variant = source.get_meta("bobux_gui_view", false)
	var view: Variant = view_ref.get_ref() if view_ref is WeakRef else null
	return view as LineEdit if is_instance_valid(view) else source


static func release(view: LineEdit, submitted: bool, programmatic := true) -> void:
	if not view.has_focus():
		return
	if programmatic and view.has_meta(FOCUS_INPUT):
		view.remove_meta(FOCUS_INPUT)
	view.set_meta(SUBMITTED, submitted)
	view.release_focus()


static func track_focus_input(view: Control, data: Dictionary) -> void:
	if not is_instance_valid(view) or not view.has_meta(SOURCE) or int(data.get("UserInputState", -1)) != 0:
		return
	var input := INPUT_BRIDGE.InputObject.new(data)
	view.set_meta(FOCUS_INPUT, input)
	_clear_focus_input.call_deferred(weakref(view), input)


static func _clear_focus_input(view_ref: WeakRef, input: RefCounted) -> void:
	var view: Node = view_ref.get_ref()
	if is_instance_valid(view) and view.has_meta(FOCUS_INPUT) and view.get_meta(FOCUS_INPUT) == input:
		view.remove_meta(FOCUS_INPUT)


static func _update_text(text: String, source_ref: WeakRef, engine: Node) -> void:
	var source: LineEdit = source_ref.get_ref()
	if is_instance_valid(source) and source.text != text:
		engine.BobuxInstance.wrap(source).SetProperty("Text", text)
