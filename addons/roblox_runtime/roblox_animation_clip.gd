extends RefCounted

const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Enums = preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd")
const REGISTRY := &"_bobux_local_animation_clips"
const PLACE_CLIP_PREFIX := "bobuxanimation://"
const PROPERTIES := {
	"Animation": {"AnimationId": ""},
	"KeyframeSequence": {"Loop": true, "Priority": 2},
	"Keyframe": {"Time": 0.0},
	"Pose": {"CFrame": null, "Weight": 1.0, "EasingStyle": 0, "EasingDirection": 0},
	"KeyframeMarker": {"Value": ""},
}
const ENUM_PROPERTIES := {"Priority": "AnimationPriority", "EasingStyle": "PoseEasingStyle", "EasingDirection": "PoseEasingDirection"}
const HIERARCHY_METHODS := {
	"GetKeyframes": ["KeyframeSequence", "Keyframe", "get"],
	"AddKeyframe": ["KeyframeSequence", "Keyframe", "add"],
	"RemoveKeyframe": ["KeyframeSequence", "Keyframe", "remove"],
	"GetPoses": ["Keyframe", "Pose", "get"],
	"AddPose": ["Keyframe", "Pose", "add"],
	"RemovePose": ["Keyframe", "Pose", "remove"],
	"GetMarkers": ["Keyframe", "KeyframeMarker", "get"],
	"AddMarker": ["Keyframe", "KeyframeMarker", "add"],
	"RemoveMarker": ["Keyframe", "KeyframeMarker", "remove"],
	"GetSubPoses": ["Pose", "Pose", "get"],
	"AddSubPose": ["Pose", "Pose", "add"],
	"RemoveSubPose": ["Pose", "Pose", "remove"],
}

static func enum_value(domain: String, value: Variant) -> Variant:
	if value is Object and value.has_method("enum_type"):
		var enum_type: Variant = value.enum_type()
		return value.value() if enum_type != null and enum_type.name() == domain else null
	for item in Enums.DEFINITIONS[domain]:
		if (value is String and value == item[0]) or ((value is int or value is float) and value == item[1]):
			return item[1]
	return null

static func property_value(node: Node, key: String) -> Variant:
	var defaults: Dictionary = PROPERTIES.get(str(node.get_meta("roblox_class", "")), {})
	return node.get_meta("roblox_properties", {}).get(key, defaults.get(key))

static func register(workspace: Node, sequence: Node, wrap: Callable) -> String:
	var clip := capture(sequence, wrap)
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(var_to_bytes(clip))
	var id := hash_context.finish().hex_encode().left(32)
	var clips: Dictionary = workspace.get_meta(REGISTRY, {})
	clips[id] = clip
	workspace.set_meta(REGISTRY, clips)
	return id

static func capture(sequence: Node, wrap: Callable) -> Dictionary:
	var frames: Array[Dictionary] = []
	var channels := {}
	for key in InstanceTree.children(sequence):
		if key.get_meta("roblox_class", "") != "Keyframe":
			continue
		var time := maxf(0.0, float(property_value(key, "Time")))
		if not is_finite(time):
			continue
		var markers: Array[Dictionary] = []
		for child in InstanceTree.children(key):
			match str(child.get_meta("roblox_class", "")):
				"Pose":
					_capture_pose(child, "", time, channels, wrap)
				"KeyframeMarker":
					markers.append({"name": InstanceTree.name_of(child), "value": str(property_value(child, "Value"))})
		frames.append({"time": time, "name": InstanceTree.name_of(key), "markers": markers})
	frames.sort_custom(func(first: Dictionary, second: Dictionary): return first.time < second.time)
	for keys in channels.values():
		keys.sort_custom(func(first: Dictionary, second: Dictionary): return first.time < second.time)
	var priority: Variant = enum_value("AnimationPriority", property_value(sequence, "Priority"))
	return {
		"length": float(frames.back().time) if not frames.is_empty() else 0.0,
		"loop": bool(property_value(sequence, "Loop")),
		"priority": 2 if priority == null else int(priority),
		"frames": frames,
		"channels": channels,
	}

static func _capture_pose(pose: Node, parent_name: String, time: float, channels: Dictionary, wrap: Callable) -> void:
	var name := InstanceTree.name_of(pose)
	if not parent_name.is_empty():
		var key := [parent_name, name]
		if not channels.has(key):
			channels[key] = []
		var frame: Variant = wrap.call(pose)._get(&"CFrame")
		var style: Variant = enum_value("PoseEasingStyle", property_value(pose, "EasingStyle"))
		var direction: Variant = enum_value("PoseEasingDirection", property_value(pose, "EasingDirection"))
		channels[key].append({
			"time": time,
			"transform": frame.transform,
			"weight": clampf(float(property_value(pose, "Weight")), 0.0, 1.0),
			"style": 0 if style == null else int(style),
			"direction": 0 if direction == null else int(direction),
		})
	for child in InstanceTree.children(pose):
		if child.get_meta("roblox_class", "") == "Pose":
			_capture_pose(child, name, time, channels, wrap)

static func sample(keys: Array, time: float) -> Dictionary:
	if time <= keys[0].time:
		return keys[0]
	if time >= keys.back().time:
		return keys.back()
	var high := keys.size() - 1
	var low := 0
	while high - low > 1:
		var middle := (high + low) >> 1
		if float(keys[middle].time) <= time:
			low = middle
		else:
			high = middle
	var first: Dictionary = keys[low]
	var second: Dictionary = keys[high]
	var alpha := inverse_lerp(float(first.time), float(second.time), time)
	if first.style == 1:
		alpha = 0.0
	elif first.style in [2, 3, 4, 5]:
		var curve := {2: Tween.TRANS_ELASTIC, 3: Tween.TRANS_CUBIC, 4: Tween.TRANS_BOUNCE, 5: Tween.TRANS_CUBIC}
		alpha = Tween.interpolate_value(0.0, 1.0, alpha, 1.0, curve[first.style], first.direction)
	return {
		"transform": first.transform.interpolate_with(second.transform, alpha),
		"weight": lerpf(first.weight, second.weight, alpha),
	}
