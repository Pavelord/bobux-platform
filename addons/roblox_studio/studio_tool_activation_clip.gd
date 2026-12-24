@tool
extends RefCounted
## Optional local clip on Tool.Activated, without changing default animation or attacks.
const Clip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const Model = preload("res://addons/roblox_studio/roblox_data_model.gd")
const History = preload("res://addons/roblox_studio/studio_gui_history.gd")
const Names = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const BUNDLE := "BobuxActivationClip"
const SOURCE := """
local bundle = script.Parent
local tool = bundle.Parent
local animation = bundle:FindFirstChildOfClass("Animation")
local animator, track, id
local function clear()
	if track then
		track:Stop(0)
		track:Destroy()
	end
	animator, track, id = nil, nil, nil
end
tool.Unequipped:Connect(clear)
tool.Activated:Connect(function()
	if not animation or animation.AnimationId == "" then return end
	local humanoid = tool.Parent:FindFirstChildOfClass("Humanoid")
	local current = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not current then return end
	if current ~= animator or animation.AnimationId ~= id then
		clear()
		local ok, loaded = pcall(function() return current:LoadAnimation(animation) end)
		if not ok or not loaded then return end
		animator, track, id = current, loaded, animation.AnimationId
	end
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = false
	track:Play(0.04, 1, 1)
	track.TimePosition = 0
end)
"""

static func build(panel: RefCounted, parent: VBoxContainer, tool: Node) -> void:
	var host: Node = panel._studio
	if not _supported(host, tool): return
	var folder := tool.get_node_or_null(BUNDLE)
	var animation := _managed_animation(folder)
	if folder != null and animation == null: return
	var id := str(Clip.property_value(animation, "AnimationId")) if animation else ""
	var picker := OptionButton.new()
	picker.tooltip_text = "Play a saved R6 Action animation when this starter tool is activated. This does not add damage."
	picker.add_item("None")
	for sequence: Node in host.data_model.find_all_of_class("KeyframeSequence"):
		if tool.is_ancestor_of(sequence): continue
		if not _compatible(sequence): continue
		var ref: String = Clip.PLACE_CLIP_PREFIX + host.data_model._ensure_node_ref(sequence)
		picker.add_item(Names.full_name(sequence))
		var pos := picker.item_count - 1
		picker.set_item_metadata(pos, sequence.get_instance_id())
		if ref == id: picker.select(pos)
	picker.item_selected.connect(func(index: int):
		var chosen: Node = instance_from_id(int(picker.get_item_metadata(index))) as Node if index > 0 else null
		_assign(host, tool, chosen))
	panel._row(parent, "Activation Clip", picker)

static func _compatible(sequence: Node) -> bool:
	var priority: Variant = Clip.enum_value("AnimationPriority", Clip.property_value(sequence, "Priority"))
	if priority == null or int(priority) < 2 or int(priority) > 5: return false
	var nodes: Array[Node] = [sequence]
	var visited := 0
	var timed := false
	var motion := false
	const R6 := ["HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg"]
	while not nodes.is_empty():
		var child: Node = nodes.pop_back()
		visited += 1
		if visited > 2048: return false
		var kind := str(child.get_meta("roblox_class", ""))
		if kind == "Keyframe":
			var timing := float(Clip.property_value(child, "Time"))
			if not is_finite(timing): return false
			timed = timed or timing > 0.0
		elif kind == "Pose":
			var label := Names.name_of(child)
			if label not in R6: return false
			if label != "HumanoidRootPart" and float(Clip.property_value(child, "Weight")) > 0.0: motion = true
		nodes.append_array(Names.children(child))
	return timed and motion

static func _supported(host: Node, tool: Node) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(tool) or not is_instance_valid(host.data_model): return false
	var pack: Node = host.data_model.get_service("StarterPack")
	return pack != null and tool.get_parent() == pack and tool.get_meta("roblox_class", "") == "Tool"

static func _managed_animation(folder: Node) -> Node:
	if folder == null or folder.get_meta("roblox_class", "") != "Folder": return null
	var script_node := folder.get_node_or_null("PlayClip")
	var animation := folder.get_node_or_null("Animation")
	if folder.get_child_count() != 2 or script_node == null or animation == null: return null
	if script_node.get_meta("roblox_class", "") != "LocalScript" or str(script_node.get_meta("code", script_node.get_meta("lua_source", ""))).strip_edges() != SOURCE.strip_edges(): return null
	return animation if animation.get_meta("roblox_class", "") == "Animation" else null

static func _assign(host: Node, tool: Node, sequence: Node) -> void:
	if not _supported(host, tool) or host._is_studio_property_editing_locked() or host.editor_selection.get_nodes() != [tool]: return
	var id := ""
	if sequence != null:
		if not host.is_ancestor_of(sequence) or sequence.get_meta("roblox_class", "") != "KeyframeSequence" or tool.is_ancestor_of(sequence) or not _compatible(sequence): return
		id = Clip.PLACE_CLIP_PREFIX + host.data_model._ensure_node_ref(sequence)
	var folder := tool.get_node_or_null(BUNDLE)
	var animation := _managed_animation(folder)
	if folder != null:
		if animation != null and str(Clip.property_value(animation, "AnimationId")) != id:
			History.edit(host, animation, {"AnimationId": id}, "Set Tool Activation Clip")
		return
	if id.is_empty(): return
	folder = Model.create_instance("Folder", BUNDLE)
	animation = Model.create_instance("Animation", "Animation")
	animation.set_meta("roblox_properties", {"AnimationId": id})
	var player := Model.create_instance("LocalScript", "PlayClip")
	player.set_meta("code", SOURCE)
	player.set_meta("lua_source", SOURCE)
	folder.add_child(animation, true)
	folder.add_child(player, true)
	tool.add_child(folder, true)
	History.inserted(host, folder, "Set Tool Activation Clip")
	host._refresh_explorer()
