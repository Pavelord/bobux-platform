extends RefCounted
## One-shot offline preview; no saved link, runtime script, setting, or editor history.
const Draft := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Runtime := preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const Safe := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const Rig := preload("res://addons/roblox_studio/roblox_character_factory.gd")
const MAX_SEARCH := 12000

static func _reference(node: Node) -> String:
	var value: Variant = node.get_meta("roblox_ref", "") if is_instance_valid(node) else ""
	return value if value is String and value.length() <= 512 else ""

static func _request(host: Node, asset: Node) -> Dictionary:
	if not is_instance_valid(host) or not Safe._plain(asset, "Animation"): return {}
	var folder := asset.get_parent()
	if not Safe._plain(folder, "Folder") or folder.name != &"Animations": return {}
	var model := folder.get_parent() as Node3D
	if model == null or not host.placement_parent.is_ancestor_of(model) or model.has_method("set_roblox_animation_pose"): return {}
	if model.get_meta("roblox_properties", {}).get("BobuxRig") != "R15": return {}
	if not model.has_node("Humanoid/Animator") or Rig.Layout.kind(model) != "R15": return {}
	for joint in Rig.Layout.joints(model):
		var part := model.get_node_or_null(NodePath(joint[2]))
		if not part is MeshInstance3D or not bool(part.get_meta("anchored", part.get_meta("Anchored", false))): return {}
		if not part.get_meta("roblox_properties", {}) is Dictionary: return {}
	var root_part := model.get_node_or_null("HumanoidRootPart")
	if root_part == null or not bool(root_part.get_meta("anchored", root_part.get_meta("Anchored", false))): return {}
	var seq := asset.get_node_or_null("Sequence")
	if asset.get_child_count() != 1 or not Safe._plain(seq, "KeyframeSequence") or not Safe._bounded(seq): return {}
	if seq.get_meta("roblox_properties", {}).get(Draft.R15_VERSION) != 1: return {}
	if seq.get_child_count() > Draft.MAX_KEYS + Draft.MAX_EVENTS: return {}
	var refs := [_reference(model), _reference(asset), _reference(seq)]
	if "" in refs or refs[0] == refs[1] or refs[1] == refs[2] or refs[0] == refs[2]: return {}
	if Runtime.property_value(asset, "AnimationId") != Runtime.PLACE_CLIP_PREFIX + refs[2]: return {}
	return {"rig": model, "asset": asset, "sequence": seq, "refs": refs}

static func _unique(workspace: Node, request: Dictionary) -> bool:
	var pending: Array[Node] = [workspace]
	var expected := {request.refs[0]: request.rig, request.refs[1]: request.asset, request.refs[2]: request.sequence}
	var seen := 0
	var visited := 0
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node.is_queued_for_deletion(): continue
		visited += 1
		if visited > MAX_SEARCH: return false
		var ref := _reference(node)
		if expected.has(ref):
			if expected[ref] != node: return false
			seen += 1
		pending.append_array(node.get_children())
	return seen == expected.size()

static func build(panel: RefCounted, parent: VBoxContainer, asset: Node) -> void:
	var host: Node = panel._studio
	if _request(host, asset).is_empty(): return
	var button := Button.new()
	button.name = "PreviewR15NPCInPlay"
	button.text = "Start Play and Preview NPC"
	button.tooltip_text = "Starts local Studio Play, then plays this clip once on its anchored R15 NPC. Does not change your controlled avatar or save a link."
	button.disabled = host.studio_playtest_active or host.studio_operation_busy
	button.pressed.connect(func(): _start(host, asset))
	panel._row(parent, "R15 NPC Preview", button)

static func _current(host: Node, generation: int) -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and not host.is_queued_for_deletion() 		and host.studio_playtest_active and not host._studio_playtest_stopping and host.studio_playtest_generation == generation

static func _start(host: Node, asset: Node) -> void:
	if not is_instance_valid(host) or host._is_studio_editing_locked(false) or host.studio_playtest_active 		or host._studio_playtest_stopping or host.is_restoring_history or host.editor_selection.get_nodes() != [asset]: return
	var request := _request(host, asset)
	if request.is_empty() or not _unique(host.placement_parent, request): return
	var engine := host.get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var clip := Runtime.capture(request.sequence, engine.BobuxInstance.wrap)
	var length_ := float(clip.get("length", 0.0))
	if not is_finite(length_) or length_ < .05 or length_ > 60.0 or clip.get("channels", {}).is_empty(): return
	var expected_generation: int = host.studio_playtest_generation + 1
	await host._start_studio_playtest()
	if not _current(host, expected_generation): return
	var live := _request(host, asset)
	if live.is_empty() or live != request or not _unique(host.placement_parent, live): return
	var animator: Node = live.rig.get_node_or_null("Humanoid/Animator")
	if animator == null: return
	var track: Variant = engine.BobuxInstance.wrap(animator).LoadAnimation(engine.BobuxInstance.wrap(asset))
	if not track is RefCounted or not track.has_method("contributes"): return
	track.Looped = false
	track.Play(null, 0.0, 1.0, 1.0)
	while _current(host, expected_generation) and track.IsPlaying and is_instance_valid(animator) and animator.is_inside_tree():
		await host.get_tree().process_frame
	track.Destroy()
