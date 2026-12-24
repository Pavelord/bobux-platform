extends RefCounted
## Editor data stays detached until Save As. A saved clip is a normal,
## inspectable Animation / KeyframeSequence tree that Animator can play.
const Rig = preload("res://addons/roblox_studio/roblox_character_factory.gd")
const Runtime = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const Codec = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const FOLDER := "Animations"
const CATALOG := "AnimationCatalog"
const CATALOG_MARKER := "BobuxAnimationCatalog"
const MAX_CATALOG_DRAFTS := 128
const CATALOG_CATEGORIES := ["Walk", "Emote", "Tool Action"]
const VERSION := "BobuxR6Clip"
const R15_VERSION := "BobuxR15Clip"
const MAX_KEYS := 64
const MAX_KEY_NAME := 48
const MAX_SECONDS := 60.0
const MAX_EVENTS := 128
const MAX_EVENT_NAME := 64
const MAX_PARAMETER := 512
const MAX_UNDO := 24

var keys: Array[Dictionary] = []
var events: Array[Dictionary] = []
var looped := true
var priority := 2 # AnimationPriority.Action
var joints := Rig.JOINTS
var version := VERSION
var undo_steps: Array[Dictionary] = []
var redo_steps: Array[Dictionary] = []


func configure(model: Node3D) -> void:
	joints = Rig.Layout.joints(model)
	version = R15_VERSION if Rig.Layout.kind(model) == "R15" else VERSION


func reset(wave := false) -> void:
	keys.clear()
	events.clear()
	undo_steps.clear()
	redo_steps.clear()
	looped = true
	priority = 2
	set_frame(0.0, {})
	if wave:
		var arm := "RightUpperArm" if version == R15_VERSION else "Right Arm"
		for sample in [[0.35, -126.0], [0.55, -158.0], [0.75, -126.0], [0.95, -158.0]]:
			set_frame(sample[0], {
				arm: Transform3D(Basis(Vector3.BACK, deg_to_rad(sample[1])), Vector3.ZERO),
				"Head": Transform3D(Basis(Vector3.UP, 0.14), Vector3.ZERO),
			})
	set_frame(1.35 if wave else 1.0, {})


func index_at(time: float) -> int:
	for index in keys.size():
		if absf(keys[index].time - time) < 0.0005:
			return index
	return -1


func set_frame(time: float, pose: Dictionary) -> bool:
	if not is_finite(time) or time < 0.0 or time > MAX_SECONDS:
		return false
	var snapped := snappedf(time, 0.001)
	var index := index_at(snapped)
	var record := {"time": snapped, "pose": pose.duplicate(), "curves": {}}
	if index >= 0:
		# Editing a transform must not silently reset its interpolation or weight.
		keys[index].pose = record.pose
	elif keys.size() < MAX_KEYS:
		keys.append(record)
		keys.sort_custom(func(a, b): return a.time < b.time)
	else:
		return false
	return true


func curve_at(index: int, limb: String) -> Dictionary:
	if index < 0 or index >= keys.size(): return {}
	return keys[index].curves.get(limb, {})


func set_curve(time: float, joint: int, style: int, direction: int) -> bool:
	var index := index_at(time)
	if index < 0 or joint < 0 or joint >= joints.size() \
			or Runtime.enum_value("PoseEasingStyle", style) == null \
			or Runtime.enum_value("PoseEasingDirection", direction) == null:
		return false
	var limb: String = joints[joint][2]
	var existing := curve_at(index, limb)
	keys[index].curves[limb] = {"style": style, "direction": direction, "weight": existing.get("weight", 1.0)}
	return true


func sample(time: float) -> Dictionary:
	if keys.is_empty():
		return {}
	if time <= keys.front().time:
		return keys.front().pose.duplicate()
	for index in range(1, keys.size()):
		var end := keys[index]
		if end.time < time:
			continue
		var start := keys[index - 1]
		var weight := inverse_lerp(start.time, end.time, time)
		var pose := {}
		for joint in joints:
			var part: String = joint[2]
			var a: Transform3D = start.pose.get(part, Transform3D.IDENTITY)
			var b: Transform3D = end.pose.get(part, Transform3D.IDENTITY)
			var curve: Dictionary = start.curves.get(part, {})
			if curve.get("style", 0) == 0:
				pose[part] = a.interpolate_with(b, weight)
			else:
				# Use the local Animator's exact easing, including Constant's end boundary.
				var first_sample := {"time": start.time, "transform": a, "style": curve.style, "direction": curve.direction, "weight": 1.0}
				var second_sample := {"time": end.time, "transform": b, "weight": 1.0}
				pose[part] = Runtime.sample([first_sample, second_sample], time).transform
		return pose
	return keys.back().pose.duplicate()


func duration() -> float:
	return 0.0 if keys.is_empty() else keys.back().time


# Event times are independent of pose keys: adding a footstep midway through
# a cubic segment must not split the interpolation into two separate curves.
func set_event(index: int, time: float, label: String, parameter: String) -> int:
	if time > duration(): return -1
	return _put_event(events, index, time, label, parameter)


static func _put_event(items: Array[Dictionary], index: int, time: float, label: String, parameter: String) -> int:
	if not is_finite(time) or time < 0.0 or time > MAX_SECONDS: return -1
	if index < -1 or index >= items.size() or (index == -1 and items.size() >= MAX_EVENTS): return -1
	if label.is_empty() or label.length() > MAX_EVENT_NAME or label.strip_edges() != label \
			or label.validate_node_name() != label or label in [".", "..", "HumanoidRootPart"] \
			or parameter.length() > MAX_PARAMETER or "\n" in parameter or "\r" in parameter: return -1
	var at := snappedf(time, 0.001)
	for i in items.size():
		if i != index and items[i].name == label and is_equal_approx(items[i].time, at): return -1
	# Keep simultaneous events in insertion order, including after editing a value.
	if index >= 0 and is_equal_approx(items[index].time, at):
		items[index] = {"time": at, "name": label, "value": parameter}
		return index
	if index >= 0: items.remove_at(index)
	var position := items.size()
	while position > 0 and items[position - 1].time > at: position -= 1
	items.insert(position, {"time": at, "name": label, "value": parameter})
	return position


# Pose names are looked up by Animator.GetTimeOfKeyframe; unlike marker
# names, each authored name identifies one point in this clip. Keep the
# generated Key_XX range for unnamed poses and Keyframe for marker rows.
func rename_key(index: int, requested: String) -> String:
	if index < 0 or index >= keys.size(): return "Select a pose key."
	var label := requested.strip_edges()
	if label.is_empty():
		keys[index].erase("name")
		return ""
	if label.length() > MAX_KEY_NAME or label.validate_node_name() != label \
			or label in [".", ".."] or "\n" in label or "\r" in label:
		return "Use a valid key name."
	if label == "Keyframe" or (label.begins_with("Key_") and label.substr(4).is_valid_int()):
		return "Reserved name. Try another."
	for i in keys.size():
		if i != index and keys[i].get("name", "") == label: return "This name is already in use."
	keys[index]["name"] = label
	return ""


func can_remove_key(index: int) -> bool:
	if index <= 0 or index >= keys.size() or keys.size() <= 2: return false
	return index < keys.size() - 1 or events.is_empty() or events.back().time <= keys[index - 1].time


# A drag moves one complete pose, including its per-joint interpolation.
# Keep the first pose at the start. Never overwrite a neighbour or truncate
# a separate event when the last pose is moved.
func can_move_key(index: int, time: float) -> bool:
	if index <= 0 or index >= keys.size() or not is_finite(time): return false
	var at := snappedf(time, 0.001)
	if at < 0.0 or at > MAX_SECONDS or at < keys[index - 1].time + 0.0005: return false
	if index + 1 < keys.size(): return at < keys[index + 1].time - 0.0005
	return events.is_empty() or at + 0.0005 >= events.back().time


func move_key(index: int, time: float) -> bool:
	if not can_move_key(index, time): return false
	var at := snappedf(time, 0.001)
	if is_equal_approx(keys[index].time, at): return false
	keys[index].time = at
	return true


# Per-draft history lives with the detached clip, not the Studio scene. A drag
# creates just one checkpoint on release and does not retain editor objects.
func checkpoint(time: float) -> Dictionary:
	return {"keys": keys.duplicate(true), "events": events.duplicate(true),
			"priority": priority, "looped": looped, "time": time}


func record(before: Dictionary, label: String) -> void:
	if keys == before["keys"] and events == before.events and looped == before.looped and priority == before.priority:
		return
	before["label"] = label
	undo_steps.append(before)
	if undo_steps.size() > MAX_UNDO: undo_steps.pop_front()
	redo_steps.clear()


func restore(time: float, redo: bool) -> float:
	var source := redo_steps if redo else undo_steps
	var destination := undo_steps if redo else redo_steps
	if source.is_empty(): return -1.0
	var prior: Dictionary = source.pop_back()
	var current := checkpoint(time)
	current["label"] = prior.label
	destination.append(current)
	keys = prior["keys"]
	events = prior.events
	priority = prior.priority
	looped = prior.looped
	return prior.time


func load_asset(asset: Node) -> bool:
	if not is_instance_valid(asset):
		return false
	var sequence := asset.get_node_or_null("Sequence")
	if sequence == null or sequence.get_meta("roblox_properties", {}).get(version) != 1:
		return false
	var saved_priority: Variant = Runtime.enum_value("AnimationPriority", Runtime.property_value(sequence, "Priority"))
	if saved_priority == null: return false
	var frames: Array[Dictionary] = []
	var loaded_events: Array[Dictionary] = []
	for key in sequence.get_children():
		if key.get_meta("roblox_class", "") != "Keyframe":
			continue
		var time := float(Runtime.property_value(key, "Time"))
		if not is_finite(time) or time < 0.0 or time > MAX_SECONDS: return false
		var only_events := key.get_child_count() > 0
		for child in key.get_children():
			if child.get_meta("roblox_class", "") != "KeyframeMarker":
				only_events = false
				continue
			var value: Variant = Runtime.property_value(child, "Value")
			if not value is String or _put_event(loaded_events, -1, time, Runtime.InstanceTree.name_of(child), value) < 0:
				return false
		if only_events: continue
		if frames.size() >= MAX_KEYS: return false
		var nodes := {"HumanoidRootPart": key.get_node_or_null("HumanoidRootPart")}
		var pose := {}
		var curves := {}
		for joint in joints:
			var parent: Node = nodes.get(joint[1])
			if parent == null:
				return false
			var child := parent.get_node_or_null(joint[2])
			if child == null or child.get_meta("roblox_class", "") != "Pose":
				return false
			var frame: Variant = Codec.decode(Runtime.property_value(child, "CFrame"))
			if not frame is Transform3D or not frame.is_finite() or not frame.basis.is_conformal() or frame.basis.determinant() < 0.001:
				return false
			var style: Variant = Runtime.enum_value("PoseEasingStyle", Runtime.property_value(child, "EasingStyle"))
			var direction: Variant = Runtime.enum_value("PoseEasingDirection", Runtime.property_value(child, "EasingDirection"))
			var weight: Variant = Runtime.property_value(child, "Weight")
			if style == null or direction == null or not (weight is int or weight is float) \
					or not is_finite(weight) or weight < 0.0 or weight > 1.0:
				return false
			nodes[joint[2]] = child
			pose[joint[2]] = frame
			curves[joint[2]] = {"style": int(style), "direction": int(direction), "weight": float(weight)}
		var record := {"time": time, "pose": pose, "curves": curves}
		var label := Runtime.InstanceTree.name_of(key)
		if not label.is_empty() and label != "Keyframe" and not (label.begins_with("Key_") and label.substr(4).is_valid_int()):
			record["name"] = label
		frames.append(record)
	if frames.size() < 2:
		return false
	frames.sort_custom(func(a, b): return a.time < b.time)
	for index in range(1, frames.size()):
		if frames[index].time - frames[index - 1].time < 0.0005:
			return false
	if not loaded_events.is_empty() and loaded_events.back().time > frames.back().time + 0.0005: return false
	keys = frames
	events = loaded_events
	undo_steps.clear()
	redo_steps.clear()
	priority = int(saved_priority)
	looped = bool(Runtime.property_value(sequence, "Loop"))
	return true


func save_as(studio: Node, model: Node3D, requested: String, category: String = "") -> Node:
	if not is_instance_valid(model) or not studio.is_ancestor_of(model) or studio._is_studio_editing_locked():
		return null
	var title := requested.strip_edges()
	if title.is_empty() or title.length() > 48 or title.validate_node_name() != title or title in [".", ".."]:
		return null
	if joints != Rig.Layout.joints(model) or keys.size() < 2 or duration() <= 0.0:
		return null
	if Runtime.enum_value("AnimationPriority", priority) == null: return null
	if not category.is_empty() and category not in CATALOG_CATEGORIES: return null
	var parent := model as Node
	var folder_name := FOLDER
	if not category.is_empty():
		parent = studio.placement_parent
		folder_name = CATALOG
	if not is_instance_valid(parent) or not studio.is_ancestor_of(parent): return null
	var folder := parent.get_node_or_null(folder_name)
	var create_folder := folder == null
	if not create_folder and folder.get_meta("roblox_class", "") != "Folder":
		return null
	if not category.is_empty() and not create_folder:
		if folder.get_meta("roblox_properties", {}).get(CATALOG_MARKER) != true or folder.get_child_count() >= MAX_CATALOG_DRAFTS:
			return null
	if create_folder:
		var properties := {} if category.is_empty() else {CATALOG_MARKER: true}
		folder = Rig._child(parent, "Folder", folder_name, properties)
	if folder.has_node(NodePath(title)):
		return null
	var asset := Rig._child(folder, "Animation", title)
	var sequence := Rig._child(asset, "KeyframeSequence", "Sequence", {version: 1, "Loop": looped, "Priority": priority})
	var reference: String = studio.data_model._ensure_node_ref(sequence)
	var asset_properties := {"AnimationId": Runtime.PLACE_CLIP_PREFIX + reference}
	if not category.is_empty():
		asset_properties["BobuxCatalogCategory"] = category
	asset.set_meta("roblox_properties", asset_properties)
	var by_time := {}
	for index in keys.size():
		var entry := keys[index]
		var label: String = entry.get("name", "Key_%02d" % index)
		var key := Rig._child(sequence, "Keyframe", label, {"Time": entry.time})
		by_time[roundi(entry.time * 1000.0)] = key
		var nodes := {"HumanoidRootPart": Rig._child(key, "Pose", "HumanoidRootPart", {"Weight": 0.0})}
		for joint in joints:
			var value: Transform3D = entry.pose.get(joint[2], Transform3D.IDENTITY)
			var curve := curve_at(index, joint[2])
			nodes[joint[2]] = Rig._child(nodes[joint[1]], "Pose", joint[2], {
				"CFrame": Codec.encode(value), "Weight": curve.get("weight", 1.0),
				"EasingStyle": curve.get("style", 0), "EasingDirection": curve.get("direction", 0),
			})
	for event in events:
		var at := roundi(event.time * 1000.0)
		if not by_time.has(at):
			# An unnamed Keyframe carries markers only, not an extra joint pose
			# or a synthetic KeyframeReached callback.
			by_time[at] = Rig._child(sequence, "Keyframe", "Keyframe", {"Time": event.time})
		Rig._child(by_time[at], "KeyframeMarker", event.name, {"Value": event.value})
	studio._refresh_explorer()
	Rig._record(studio, [folder if create_folder else asset], "Save %s clip %s" % [Rig.Layout.kind(model), title])
	return asset

