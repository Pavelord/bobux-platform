extends ConfirmationDialog
## Model ribbon authoring. Links are serialized Instance refs, not NodePaths.
## The runtime consumes Attachment0/Attachment1 and each Attachment's local
## CFrame, with its X axis along the physical hinge axis.
const Model = preload("res://addons/roblox_studio/roblox_data_model.gd")
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const Clipboard = preload("res://addons/roblox_studio/studio_clipboard_commands.gd")
const Properties = preload("res://addons/roblox_studio/studio_property_commands.gd")
const Codec = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Names = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Selection = preload("res://addons/roblox_studio/studio_viewport_selection.gd")
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const PICKER := &"_studio_constraint_picker"

var host: Node
var parts: Array[Node] = []
var attachments: Array[Node] = []
var editing: Node
var kind: OptionButton
var axis: OptionButton
var drive: OptionButton
var speed: SpinBox
var torque: SpinBox
var angle: SpinBox
var limited: CheckBox
var lower: SpinBox
var upper: SpinBox
var release: CheckBox
var note: Label
var speed_label: Label
var hinge_options: VBoxContainer

static func _status(studio: Node, message: String) -> void:
	if studio.toolbar_status_label: studio.toolbar_status_label.text = message

static func _valid(studio: Node, node: Node) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion() and studio.placement_parent.is_ancestor_of(node)

static func _part(node: Node) -> bool:
	return node is MeshInstance3D and node.is_in_group("studio_parts")

static func _attachment(node: Node) -> bool:
	return node is Node3D and node.get_meta("roblox_class", "") == "Attachment" and _part(node.get_parent())

static func cancel_pick(studio: Node) -> bool:
	if not studio.has_meta(PICKER): return false
	studio.remove_meta(PICKER)
	_status(studio, "Constraint tool cancelled")
	return true

static func picked(studio: Node) -> void:
	if not studio.has_meta(PICKER): return
	if studio._is_studio_editing_locked(false) or studio.is_restoring_history:
		cancel_pick(studio)
		return
	var state: Dictionary = studio.get_meta(PICKER)
	var first: Node = state.first.get_ref() if state.has("first") else null
	var selected: Array = studio.editor_selection.get_nodes()
	for node in selected:
		if node == first or not _valid(studio, node): continue
		if not _part(node) and not (_attachment(node) and not state.weld): continue
		if not _valid(studio, first):
			first = node
			state.first = weakref(node)
		elif _part(first) == _part(node):
			studio.remove_meta(PICKER)
			# Selection can be changing inside a Tree's callback.
			_open_pair.call_deferred(studio, [first, node], state.weld)
			return
	var noun := "Attachment" if is_instance_valid(first) and _attachment(first) else "Part"
	_status(studio, "%s: select %s %s (Esc cancels)" % ["Weld" if state.weld else "Constraint", "another" if is_instance_valid(first) else "a", noun])

static func start(studio: Node, weld := false) -> void:
	if studio._is_studio_editing_locked() or studio.is_restoring_history: return
	cancel_pick(studio)
	var selected: Array = studio.editor_selection.get_nodes()
	if not weld and selected.size() == 1 and selected[0].has_method("hinge_property"):
		_open_pair(studio, selected, false)
		return
	if selected.size() < 2:
		studio._set_shape("Select")
		studio.set_meta(PICKER, {"weld": weld})
		picked(studio)
		return
	_open_pair(studio, selected, weld)

static func _open_pair(studio: Node, nodes: Array, weld: bool) -> void:
	if not is_instance_valid(studio) or studio._is_studio_editing_locked() or studio.is_restoring_history: return
	for node in nodes:
		if not _valid(studio, node): return
	if weld:
		_weld(studio, nodes)
		return
	if studio.has_node("StudioConstraint"): return
	var dialog := load("res://addons/roblox_studio/studio_constraint_commands.gd").new() as ConfirmationDialog
	dialog.name = "StudioConstraint"
	studio.add_child(dialog)
	dialog.setup(studio, nodes)

static func _commit(studio: Node, nodes: Array, label_text: String, anchor_change: Dictionary = {}) -> void:
	var changes: Array[Dictionary] = []
	for node in nodes:
		changes.append({"node": TreeEdit._endpoint(studio, node), "state": TreeEdit._state(studio, node), "owner": Detached.acquire(node)})
	studio._refresh_explorer()
	studio._set_editor_selection([nodes.back()])
	studio._on_data_model_gui_changed()
	studio._commit_editor_history(label_text)
	studio.undo_history[-1]["creation_edit"] = changes
	if not anchor_change.is_empty():
		studio.undo_history[-1]["constraint_anchor"] = anchor_change
	_status(studio, label_text)

static func _new_attachment(studio: Node, part: Node3D, world: Transform3D, title_text: String) -> Node3D:
	var attachment: Node3D = Model.create_instance("Attachment", title_text)
	var engine := studio.get_node("/root/LuaScriptEngine")
	var local := part.global_transform.orthonormalized().affine_inverse() * world
	var frame: Transform3D = engine.BobuxInstance.wrap(part)._godot_transform_to_roblox(local, false)
	attachment.set_meta("roblox_properties", {"CFrame": Codec.encode(frame)})
	studio.data_model._ensure_node_ref(attachment)
	part.add_child(attachment, true)
	attachment.global_transform = world
	return attachment

static func insert_attachment(studio: Node) -> void:
	if studio._is_studio_editing_locked() or studio.is_restoring_history: return
	var selected: Array = studio.editor_selection.get_nodes()
	if selected.is_empty():
		_status(studio, "Select a Part to add an Attachment")
		return
	for node in selected:
		if not _valid(studio, node) or not _part(node):
			_status(studio, "Choose Parts in Workspace for Attachments")
			return
	var created: Array[Node] = []
	for part in selected:
		created.append(_new_attachment(studio, part, part.global_transform.orthonormalized(), "Attachment"))
	_commit(studio, created, "Added %d Attachment(s)" % created.size())
	studio._set_editor_selection(created)

static func _part_link(studio: Node, a: Node, b: Node, class_name_: String) -> Node:
	var link := Model.create_instance(class_name_, class_name_)
	link.set_meta("roblox_properties", {
		"Part0": studio.data_model._ensure_node_ref(a),
		"Part1": studio.data_model._ensure_node_ref(b), "Enabled": true,
	})
	a.add_child(link, true)
	return link

static func _weld(studio: Node, nodes: Array) -> void:
	if nodes.size() < 2: return
	for node in nodes:
		if not _part(node):
			_status(studio, "Select two or more Parts to weld")
			return
	var created: Array[Node] = []
	for i in range(1, nodes.size()):
		created.append(_part_link(studio, nodes[0], nodes[i], "WeldConstraint"))
	_commit(studio, created, "Added %d WeldConstraint(s)" % created.size())

func _row(parent: Control, heading: String, control: Control) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := Label.new()
	label.text = heading
	label.custom_minimum_size.x = 142
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)
	return label

func _choice(parent: Control, heading: String, key: String, choices: Array, value: int) -> OptionButton:
	var control := OptionButton.new()
	control.name = key
	for entry in choices: control.add_item(entry)
	control.select(value)
	_row(parent, heading, control)
	control.item_selected.connect(func(_value: int): _refresh())
	return control

func _number(parent: Control, caption: String, key: String, low: float, high: float, initial: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = key
	spin.min_value = low
	spin.max_value = high
	spin.step = 0.1
	spin.value = initial
	var label := _row(parent, caption, spin)
	if key == "Speed": speed_label = label
	spin.value_changed.connect(func(_value: float): _refresh())
	return spin

func setup(studio: Node, nodes: Array) -> void:
	host = studio
	if nodes.size() == 1 and nodes[0].has_method("hinge_property"):
		editing = nodes[0]
		var wrapped: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(editing)
		for key in ["Attachment0", "Attachment1"]:
			var endpoint: Variant = wrapped.GetProperty(key)
			if endpoint != null and _attachment(endpoint.node): attachments.append(endpoint.node)
	elif nodes.size() == 2:
		if _part(nodes[0]) and _part(nodes[1]): parts.assign(nodes)
		elif _attachment(nodes[0]) and _attachment(nodes[1]): attachments.assign(nodes)
	for endpoint in attachments: parts.append(endpoint.get_parent())
	if parts.size() != 2 or parts[0] == parts[1]:
		_status(host, "Select two Parts, or two Attachments on different Parts")
		queue_free()
		return
	var props: Dictionary = editing.get_meta("roblox_properties", {}) if editing != null else {}
	title = "Edit HingeConstraint" if editing != null else "Create Constraint"
	ok_button_text = "Apply" if editing != null else "Create"
	cancel_button_text = "Cancel"
	dialog_hide_on_ok = false
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 370
	body.add_theme_constant_override("separation", 7)
	add_child(body)
	var heading := Label.new()
	heading.text = "%s  /  %s" % [Names.name_of(parts[0]), Names.name_of(parts[1])]
	heading.clip_text = true
	body.add_child(heading)
	kind = _choice(body, "Constraint", "Kind", ["HingeConstraint", "NoCollisionConstraint"], 0)
	kind.disabled = not attachments.is_empty()
	hinge_options = VBoxContainer.new()
	body.add_child(hinge_options)
	axis = _choice(hinge_options, "World axis", "Axis", ["X", "Y", "Z"], 1)
	axis.get_parent().visible = attachments.is_empty()
	var actuator := clampi(int(props.get("ActuatorType", 0)), 0, 2)
	drive = _choice(hinge_options, "Actuator", "Drive", ["None", "Motor", "Servo"], actuator)
	speed = _number(hinge_options, "Speed (rad/s)", "Speed", -100.0, 100.0, float(props.get("AngularSpeed" if actuator == 2 else "AngularVelocity", 1.5)))
	var maximum: Variant = props.get("ServoMaxTorque" if actuator == 2 else "MotorMaxTorque", 100000.0)
	var torque_value := float(maximum) if maximum is int or maximum is float else 1.0e12
	torque = _number(hinge_options, "Max torque", "Torque", 0.0, 1.0e12, torque_value)
	angle = _number(hinge_options, "Target angle", "Target", -180.0, 180.0, float(props.get("TargetAngle", 60.0)))
	limited = CheckBox.new()
	limited.name = "LimitsEnabled"
	limited.text = "Limit rotation (degrees)"
	limited.button_pressed = bool(props.get("LimitsEnabled", false))
	hinge_options.add_child(limited)
	limited.toggled.connect(func(_active: bool): _refresh())
	lower = _number(hinge_options, "Lower angle", "LowerAngle", -180.0, 180.0, float(props.get("LowerAngle", -90.0)))
	upper = _number(hinge_options, "Upper angle", "UpperAngle", -180.0, 180.0, float(props.get("UpperAngle", 90.0)))
	release = CheckBox.new()
	release.name = "ReleaseSecond"
	release.text = "Unanchor " + Names.name_of(parts[1]).left(32)
	release.visible = Properties.read(host, parts[0], "Anchored") and Properties.read(host, parts[1], "Anchored")
	release.disabled = Selection.locked(parts[1])
	hinge_options.add_child(release)
	release.toggled.connect(func(_active: bool): _refresh())
	note = Label.new()
	note.name = "Explanation"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)
	confirmed.connect(_accept)
	canceled.connect(queue_free)
	_refresh()
	popup_centered()

func _refresh() -> void:
	if not is_instance_valid(note): return
	hinge_options.visible = kind.selected == 0
	speed.get_parent().visible = drive.selected != 0
	torque.get_parent().visible = drive.selected != 0
	angle.get_parent().visible = drive.selected == 2
	speed_label.text = "Speed (rad/s)" if drive.selected != 2 else "Servo speed (rad/s)"
	lower.get_parent().visible = limited.button_pressed
	upper.get_parent().visible = limited.button_pressed
	get_ok_button().disabled = false
	if kind.selected == 1:
		note.text = "Only this pair will stop colliding. Other contacts are unchanged."
	elif parts[0].has_meta("bobux_part_details") or parts[1].has_meta("bobux_part_details"):
		note.text = "Compound Parts do not support hinge physics. Select two individual Parts instead."
		get_ok_button().disabled = true
	elif limited.button_pressed and lower.value > upper.value:
		note.text = "Lower angle must not exceed the upper angle."
		get_ok_button().disabled = true
	elif drive.selected == 2 and speed.value < 0:
		note.text = "Servo speed cannot be negative."
		get_ok_button().disabled = true
	elif release.visible and not release.button_pressed:
		note.text = "Both Parts are anchored. Unanchor one for the hinge to move in Play."
	elif not attachments.is_empty():
		note.text = "Uses your existing Attachments and their X axes."
	else:
		note.text = "Creates two aligned Attachments between the Parts. Try a Motor or Servo in Play."
	if visible: reset_size()

func _pivot() -> Vector3:
	# Midpoint of the gap on separated axes; midpoint of the overlap on
	# intersecting axes. This keeps a door hinge on the jamb, not its center.
	var ranges: Array[AABB] = []
	for node in parts:
		var bounds := AABB(node.global_position, Vector3.ZERO)
		for point in host._get_node_world_corners(node): bounds = bounds.expand(point)
		ranges.append(bounds)
	return (ranges[0].position.max(ranges[1].position) + ranges[0].end.min(ranges[1].end)) * 0.5

func _accept() -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history or get_ok_button().disabled: return
	for node in parts + attachments:
		if not _valid(host, node):
			queue_free()
			return
	if kind.selected == 1:
		_commit(host, [_part_link(host, parts[0], parts[1], "NoCollisionConstraint")], "Added NoCollisionConstraint")
		queue_free()
		return
	var created: Array[Node] = []
	if attachments.is_empty():
		var x: Vector3 = AXES[axis.selected]
		var y: Vector3 = AXES[(axis.selected + 1) % 3]
		var pose := Transform3D(Basis(x, y, x.cross(y)), _pivot())
		for part in parts:
			var endpoint := _new_attachment(host, part, pose, "HingeAttachment")
			created.append(endpoint)
			attachments.append(endpoint)
	var previous: Dictionary = editing.get_meta("roblox_properties", {}) if editing != null else {}
	var props: Dictionary = previous.duplicate(true)
	props["Attachment0"] = host.data_model._ensure_node_ref(attachments[0])
	props["Attachment1"] = host.data_model._ensure_node_ref(attachments[1])
	props["Enabled"] = true
	props["ActuatorType"] = drive.selected
	props["LimitsEnabled"] = limited.button_pressed
	props["LowerAngle"] = lower.value
	props["UpperAngle"] = upper.value
	if drive.selected == 1:
		props["AngularVelocity"] = speed.value
		props["MotorMaxTorque"] = torque.value
	elif drive.selected == 2:
		props["TargetAngle"] = angle.value
		props["AngularSpeed"] = speed.value
		props["ServoMaxTorque"] = torque.value
	var anchor := {}
	if release.visible and release.button_pressed and not Selection.locked(parts[1]) and Properties.read(host, parts[1], "Anchored"):
		anchor = TreeEdit._endpoint(host, parts[1])
		Properties._write(host, parts[1], "Anchored", false)
	if editing == null:
		var joint := Model.create_instance("HingeConstraint", "HingeConstraint")
		joint.set_meta("roblox_properties", props)
		parts[0].add_child(joint, true)
		created.append(joint)
		_commit(host, created, "Added HingeConstraint", anchor)
	elif is_instance_valid(editing) and (props != previous or not anchor.is_empty()):
		editing.set_meta("roblox_properties", props)
		editing.refresh_hinge()
		host._on_data_model_gui_changed()
		host._commit_editor_history("Edit HingeConstraint")
		host.undo_history[-1]["hinge_edit"] = {"node": TreeEdit._endpoint(host, editing), "before": previous, "after": props}
		if not anchor.is_empty(): host.undo_history[-1]["constraint_anchor"] = anchor
		_status(host, "Updated HingeConstraint")
	queue_free()

static func apply(studio: Node, snapshot: Dictionary, forward: bool) -> bool:
	var anchor: Node
	if snapshot.has("constraint_anchor"):
		anchor = TreeEdit._resolve(studio, snapshot.constraint_anchor)
		if not is_instance_valid(anchor): return false
	if snapshot.has("hinge_edit"):
		var edit: Dictionary = snapshot.hinge_edit
		var hinge := TreeEdit._resolve(studio, edit.node)
		if not is_instance_valid(hinge) or not hinge.has_method("refresh_hinge"): return false
		hinge.set_meta("roblox_properties", (edit.after if forward else edit.before).duplicate(true))
		hinge.refresh_hinge()
	elif not Clipboard.apply(studio, snapshot.creation_edit, forward):
		return false
	if anchor != null: Properties._write(studio, anchor, "Anchored", not forward)
	studio._on_data_model_gui_changed()
	studio._refresh_explorer()
	studio._update_inspector()
	return true
