extends Node

const Clip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Joint = preload("res://addons/roblox_runtime/roblox_joint_runtime.gd")
var loaded: Array[WeakRef] = []
var active: Array[RefCounted] = []
var wrap: Callable
var _controlled: Dictionary = {}
var _character: WeakRef
var _character_motors: Dictionary = {}

func _ready() -> void:
	set_physics_process(false)

func activate(track: RefCounted) -> void:
	if not active.has(track):
		active.append(track)
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine != null and engine._scripts_paused:
		return
	var controller := get_parent().get_parent()
	var rig := controller.get_parent() if controller != null else null
	if rig == null:
		return
	var channels := {}
	var ended: Array[RefCounted] = []
	for track in active.duplicate():
		track.advance(delta)
		if not track.contributes():
			active.erase(track)
			ended.append(track)
			continue
		for key in track.clip.channels:
			var pose := Clip.sample(track.clip.channels[key], track.TimePosition)
			var weight: float = track.WeightCurrent * pose.weight
			if weight > 0.0:
				if not channels.has(key):
					channels[key] = []
				var priority: int = track.priority
				channels[key].append({"transform": pose.transform, "weight": weight, "priority": -1 if priority == 1000 else priority})
	_apply_channels(rig, channels)
	for track in ended:
		track.finish_if_idle()
	if active.is_empty():
		set_physics_process(false)

func _apply_channels(rig: Node, channels: Dictionary) -> void:
	var current := {}
	var ordered := {}
	var character_poses := {}
	var character_motors := {}
	var use_player_visuals := rig.has_method("set_roblox_animation_pose")
	var preview_root: Node3D
	if not use_player_visuals and rig.get_meta("roblox_properties", {}).get("BobuxRig") == "R15":
		var ancestor := rig.get_parent()
		while ancestor != null:
			if bool(ancestor.get_meta("_bobux_studio_playtest_simulating", false)):
				preview_root = rig.get_node_or_null("HumanoidRootPart") as Node3D
				break
			ancestor = ancestor.get_parent()
	if not channels.is_empty():
		var pending: Array[Node] = [rig]
		while not pending.is_empty():
			var node: Node = pending.pop_back()
			pending.append_array(InstanceTree.children(node))
			if node.get_meta("roblox_class", "") != "Motor6D":
				continue
			var motor: Variant = wrap.call(node)
			if not bool(motor._get(&"Enabled")):
				continue
			var part0: Variant = motor._get(&"Part0")
			var part1: Variant = motor._get(&"Part1")
			if part0 == null or part1 == null or not (part0.node is Node3D and part1.node is Node3D):
				continue
			var key := [InstanceTree.name_of(part0.node), InstanceTree.name_of(part1.node)]
			if not channels.has(key):
				continue
			var pose := _blend(channels[key])
			if use_player_visuals and part1.node.get_meta("bobux_character_part_proxy", false):
				character_poses[key[1]] = pose
				node.set_meta("_bobux_animated_motor_transform", Transform3D.IDENTITY.interpolate_with(pose.transform, pose.weight))
				character_motors[node.get_instance_id()] = weakref(node)
				continue
			var adapter := node.get_node_or_null("RobloxJointRuntime")
			if adapter == null:
				adapter = Joint.new()
				adapter.name = "RobloxJointRuntime"
				adapter.set_meta("bobux_runtime_generated", true)
				node.add_child(adapter)
			ordered[part1.node.get_instance_id()] = {"parent": part0.node.get_instance_id(), "adapter": adapter, "first": part0, "second": part1, "motor": motor, "pose": Transform3D.IDENTITY.interpolate_with(pose.transform, pose.weight)}
	while not ordered.is_empty():
		var progressed := false
		for id in ordered.keys():
			var entry: Dictionary = ordered[id]
			if ordered.has(entry.parent):
				continue
			ordered.erase(id)
			progressed = true
			if entry.adapter.apply_animation(entry.motor, entry.first, entry.second, entry.pose, preview_root):
				current[entry.adapter.get_instance_id()] = weakref(entry.adapter)
		if not progressed:
			break
	_release_missing(current)
	_controlled = current
	if use_player_visuals:
		_character = weakref(rig)
		rig.set_roblox_animation_pose(character_poses)
	_clear_character_motors(character_motors)
	_character_motors = character_motors

func _blend(samples: Array) -> Dictionary:
	samples.sort_custom(func(a: Dictionary, b: Dictionary): return a.priority > b.priority)
	var result := Transform3D.IDENTITY
	var consumed := 0.0
	var index := 0
	while index < samples.size() and consumed < 1.0:
		var priority: int = samples[index].priority
		var sum := 0.0
		var layer := Transform3D.IDENTITY
		while index < samples.size() and samples[index].priority == priority:
			var entry: Dictionary = samples[index]
			sum += entry.weight
			layer = layer.interpolate_with(entry.transform, entry.weight / sum)
			index += 1
		var used := minf(sum, 1.0 - consumed)
		consumed += used
		result = result.interpolate_with(layer, used / consumed)
	return {"transform": result, "weight": consumed}

func _release_missing(current: Dictionary) -> void:
	for id in _controlled:
		if not current.has(id):
			var adapter: Variant = _controlled[id].get_ref()
			if is_instance_valid(adapter):
				adapter.release_animation()

func _exit_tree() -> void:
	_release_missing({})
	_controlled.clear()
	var character: Variant = _character.get_ref() if _character != null else null
	if is_instance_valid(character):
		character.set_roblox_animation_pose({})
	_clear_character_motors({})
	active.clear()

func _clear_character_motors(current: Dictionary) -> void:
	for id in _character_motors:
		if not current.has(id):
			var joint: Variant = _character_motors[id].get_ref()
			if is_instance_valid(joint):
				joint.remove_meta("_bobux_animated_motor_transform")
