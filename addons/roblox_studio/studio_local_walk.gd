extends RefCounted
## Explicit, optional place-local locomotion binding; does not replace Animate.
const Index := preload("res://addons/roblox_studio/studio_animation_draft_index.gd")
const Clip := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Safe := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const Model := preload("res://addons/roblox_studio/roblox_data_model.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const TreeCommands := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const BUNDLE := "BobuxWalkAnimation"
const SOURCE := """
local bundle = script.Parent
local character = bundle and bundle.Parent
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
local animation = bundle and bundle:FindFirstChildOfClass("Animation")
if not animator or not animation or animation.AnimationId == "" then return end
if character:FindFirstChild("Animate") then return end
local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
if not ok or not track then return end
track.Priority = Enum.AnimationPriority.Movement
track.Looped = true
local walking = false
local released = false
local running, state
local function update(speed)
	if released then return end
	local active = humanoid:GetState() == Enum.HumanoidStateType.Running and speed > 0.2
	if active and not walking then track:Play(0, 1, 1) end
	if active then track:AdjustSpeed(math.clamp(speed / 16, 0.25, 2.5)) end
	if walking and not active then track:Stop(0) end
	walking = active
end
running = humanoid.Running:Connect(update)
state = humanoid.StateChanged:Connect(function(_, nextState)
	if nextState ~= Enum.HumanoidStateType.Running then update(0) end
end)
script.Destroying:Connect(function()
	if released then return end
	released = true
	running:Disconnect()
	state:Disconnect()
	track:Stop(0)
	track:Destroy()
end)
"""

static func _uri(host: Node, asset: Node) -> String:
	var folder := Index.folder_for(host.placement_parent)
	if folder == null or not Safe._plain(asset, "Animation") or asset.get_parent() != folder or asset.get_child_count() != 1: return ""
	var props: Dictionary = asset.get_meta("roblox_properties", {})
	if props.get("BobuxCatalogCategory") != "Walk": return ""
	var sequence := asset.get_node_or_null("Sequence")
	if not Safe._plain(sequence, "KeyframeSequence") or not Safe._bounded(sequence): return ""
	var info: Dictionary = sequence.get_meta("roblox_properties", {})
	if info.get(Clip.VERSION) != 1 or info.has(Clip.R15_VERSION): return ""
	var priority: Variant = Clip.Runtime.enum_value("AnimationPriority", info.get("Priority"))
	if priority != 1 or info.get("Loop") != true: return ""
	var reference: Variant = sequence.get_meta("roblox_ref", "")
	if not reference is String or reference.is_empty() or reference.length() > 512: return ""
	var uri: String = Clip.Runtime.PLACE_CLIP_PREFIX + reference
	return uri if props.get("AnimationId") == uri else ""

static func _starter(host: Node) -> Node:
	var service: Node = host.data_model.get_service("StarterPlayer")
	return service.get_node_or_null("StarterCharacterScripts") if service != null else null

static func _managed(folder: Node) -> Node:
	if not Safe._plain(folder, "Folder") or folder.get_child_count() != 2: return null
	var script_node := folder.get_node_or_null("PlayWalk")
	var animation := folder.get_node_or_null("Animation")
	if script_node == null or script_node.is_queued_for_deletion() or script_node.get_script() != null or script_node.get_meta("roblox_class", "") != "LocalScript" or not Safe._plain(animation, "Animation"): return null
	if script_node.get_child_count() != 0 or animation.get_child_count() != 0: return null
	return animation if str(script_node.get_meta("code", script_node.get_meta("lua_source", ""))).strip_edges() == SOURCE.strip_edges() else null

static func build(panel: RefCounted, parent: VBoxContainer, asset: Node) -> void:
	var host: Node = panel._studio
	var uri := _uri(host, asset)
	if uri.is_empty(): return
	var starter := _starter(host)
	if starter == null: return
	var folder := starter.get_node_or_null(BUNDLE)
	var animation := _managed(folder)
	var set_here: bool = animation != null and Clip.Runtime.property_value(animation, "AnimationId") == uri
	var conflict := starter.get_node_or_null("Animate") != null or (folder != null and animation == null)
	var button := Button.new()
	button.name = "UseLocalWalkDraft"
	button.text = "Clear Walk" if set_here else "Use as Walk (R6)"
	button.tooltip_text = "Uses this saved local R6 clip during ground movement. Does not replace an authored Animate script."
	button.disabled = conflict and not set_here
	if button.disabled: button.tooltip_text = "Existing Animate or custom BobuxWalkAnimation left unchanged."
	button.pressed.connect(func():
		if _change(host, asset, set_here):
			host.call_deferred("_show_properties_for_node", asset))
	panel._row(parent, "Local Walk", button)

static func _name(node: Node, value: String) -> void:
	node.name = value
	node.set_meta("Name", value)
	node.set_meta("block_name", value)

static func _change(host: Node, asset: Node, clear: bool) -> bool:
	if host._is_studio_property_editing_locked() or host.is_restoring_history: return false
	if not is_instance_valid(asset) or host.editor_selection.get_nodes() != [asset]: return false
	var uri := _uri(host, asset)
	var starter := _starter(host)
	if uri.is_empty() or starter == null: return false
	var folder := starter.get_node_or_null(BUNDLE)
	var animation := _managed(folder)
	if clear:
		return animation != null and Clip.Runtime.property_value(animation, "AnimationId") == uri and TreeCommands.delete(host, [folder])
	if starter.get_node_or_null("Animate") != null: return false
	if folder != null:
		if animation == null or Clip.Runtime.property_value(animation, "AnimationId") == uri: return false
		return History.edit(host, animation, {"AnimationId": uri}, "Set Local Walk")
	folder = Model.create_instance("Folder", BUNDLE)
	animation = Model.create_instance("Animation", "Animation")
	var player := Model.create_instance("LocalScript", "PlayWalk")
	_name(folder, BUNDLE)
	_name(animation, "Animation")
	_name(player, "PlayWalk")
	animation.set_meta("roblox_properties", {"AnimationId": uri})
	player.set_meta("code", SOURCE)
	player.set_meta("lua_source", SOURCE)
	folder.add_child(animation)
	folder.add_child(player)
	starter.add_child(folder)
	History.inserted(host, folder, "Set Local Walk")
	host._refresh_explorer()
	return true
