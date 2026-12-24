extends OptionButton
## Read-only Check Body palette. Only compatible sequences saved by the
## local Clip Editor on this very rig. No animation service or event dispatch.
const Clip := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Probe := preload("res://addons/roblox_studio/studio_rig_probe.gd")
const MAX_ITEMS := 128
const MAX_NODES := 17 * Clip.MAX_KEYS + 2 * Clip.MAX_EVENTS
signal chosen(clip: RefCounted)
signal invalid
var rig: Node3D
var format_id := ""
var choices: Array[Dictionary] = []


func setup(model: Node3D) -> void:
	name = "SavedRigClips"
	rig = model
	var sample := Clip.new()
	sample.configure(rig)
	format_id = sample.version
	fit_to_longest_item = false
	clip_text = true
	custom_minimum_size.y = 27
	tooltip_text = "Preview a clip saved on this rig. No scripts, events or external animations."
	add_item("Saved clips on this rig…")
	set_item_disabled(0, true)
	var folder := rig.get_node_or_null(Clip.FOLDER)
	if _plain(folder, "Folder"):
		for i in mini(MAX_ITEMS, folder.get_child_count()):
			var asset := folder.get_child(i)
			var row := _entry(asset)
			if not row.is_empty():
				choices.append(row)
				add_item(str(asset.name))
	select(0)
	disabled = choices.is_empty()
	if disabled: set_item_text(0, "Save a clip on this rig in Clip Editor")
	item_selected.connect(_choose)


static func _plain(node: Node, kind: String) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion() \
			and node.get_script() == null and not node.is_in_group("bobux_scripts") \
			and node.get_meta("roblox_class", "") == kind and node.get_meta("roblox_properties", {}) is Dictionary


func _entry(asset: Node) -> Dictionary:
	if not _plain(asset, "Animation") or asset.get_child_count() != 1 or not is_instance_valid(rig): return {}
	var folder := rig.get_node_or_null(Clip.FOLDER)
	if not _plain(folder, "Folder") or asset.get_parent() != folder: return {}
	var sequence := asset.get_node_or_null("Sequence")
	if not _plain(sequence, "KeyframeSequence") or sequence.get_child_count() > Clip.MAX_KEYS + Clip.MAX_EVENTS: return {}
	var data: Dictionary = sequence.get_meta("roblox_properties", {})
	if data.get(format_id) != 1 or not data.get("Loop") is bool: return {}
	var ref: Variant = sequence.get_meta("roblox_ref", "")
	if not ref is String or ref.is_empty() or ref.length() > 512: return {}
	var uri: Variant = asset.get_meta("roblox_properties", {}).get("AnimationId")
	if not uri is String or uri != Clip.Runtime.PLACE_CLIP_PREFIX + ref: return {}
	return {"id": asset.get_instance_id(), "sequence": sequence.get_instance_id(), "label": asset.name, "uri": uri}


static func _bounded(sequence: Node) -> bool:
	# Validate the shape and total traversal budget before passing the keys
	# to the same deterministic decoder that drives the authoring timeline.
	var seen := 0
	for frame in sequence.get_children():
		if not _plain(frame, "Keyframe") or frame.get_child_count() > Clip.MAX_EVENTS + 1: return false
		var time: Variant = frame.get_meta("roblox_properties", {}).get("Time")
		if not (time is int or time is float) or not is_finite(time): return false
		var nodes: Array[Node] = frame.get_children()
		while not nodes.is_empty():
			seen += 1
			if seen > MAX_NODES: return false
			var part: Node = nodes.pop_back()
			if _plain(part, "KeyframeMarker") and part.get_parent() == frame and part.get_child_count() == 0: continue
			if not _plain(part, "Pose") or part.get_child_count() > 16: return false
			if part.get_parent() == frame:
				if part.name != &"HumanoidRootPart": return false
			elif Probe._frame(part.get_meta("roblox_properties", {}).get("CFrame")) == null: return false
			nodes.append_array(part.get_children())
	return true


func _choose(index: int) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion() or disabled or index != selected or index < 1 or index > choices.size(): return
	var row := choices[index - 1]
	if is_instance_valid(rig) and rig.is_inside_tree() and not rig.is_queued_for_deletion() and is_instance_id_valid(row.id):
		var asset := instance_from_id(row.id) as Node
		if _entry(asset) == row and _bounded(asset.get_node("Sequence")):
			var sample := Clip.new()
			sample.configure(rig)
			if sample.version == format_id and sample.load_asset(asset) and sample.duration() >= .0005:
				chosen.emit(sample)
				return
	select(0)
	invalid.emit()