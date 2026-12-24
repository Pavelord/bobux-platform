extends RefCounted
## Metadata index and one-shot local handoff for the creator library.
const Clip := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Picker := preload("res://addons/roblox_studio/studio_clip_rig_picker.gd")
const SafeClips := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const HANDOFF := &"bobux_animation_draft_open"
const META_KEY := "animation_drafts"


static func folder_for(workspace: Node) -> Node:
	if not is_instance_valid(workspace): return null
	var folder := workspace.get_node_or_null(Clip.CATALOG)
	if folder == null or folder.get_meta("roblox_class", "") != "Folder": return null
	var props: Variant = folder.get_meta("roblox_properties", {})
	return folder if props is Dictionary and props.get(Clip.CATALOG_MARKER) == true else null


static func index(workspace: Node) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	var folder := folder_for(workspace)
	if folder == null: return output
	for i in mini(Clip.MAX_CATALOG_DRAFTS, folder.get_child_count()):
		var item := folder.get_child(i)
		var sequence := item.get_node_or_null("Sequence")
		if item.get_meta("roblox_class", "") != "Animation" or sequence == null or sequence.get_meta("roblox_class", "") != "KeyframeSequence": continue
		var props: Variant = item.get_meta("roblox_properties", {})
		var content: Variant = sequence.get_meta("roblox_properties", {})
		if not props is Dictionary or not content is Dictionary: continue
		var entry := {"name": str(item.name), "category": props.get("BobuxCatalogCategory", ""),
			"rig": "R15" if content.get(Clip.R15_VERSION) == 1 else ("R6" if content.get(Clip.VERSION) == 1 else "")}
		if valid_row(entry): output.append(entry)
	return output


static func valid_row(entry: Variant) -> bool:
	if not entry is Dictionary: return false
	var name_: Variant = entry.get("name")
	return name_ is String and not name_.is_empty() and name_.length() <= 48 \
		and name_.validate_node_name() == name_ and name_ not in [".", ".."] \
		and entry.get("category") in Clip.CATALOG_CATEGORIES and entry.get("rig") in ["R6", "R15"]


static func resolve(studio: Node, requested: Variant) -> Dictionary:
	if not valid_row(requested): return {}
	var folder := folder_for(studio.placement_parent)
	if folder == null: return {}
	var asset := folder.get_node_or_null(NodePath(requested.name))
	if asset == null or requested not in index(studio.placement_parent): return {}
	var sequence := asset.get_node("Sequence")
	if sequence.get_child_count() > Clip.MAX_KEYS + Clip.MAX_EVENTS or not SafeClips._bounded(sequence): return {}
	# Use an existing compatible rig; never create or persist a replacement
	# while opening a local place. Search is intentionally bounded.
	var queue: Array[Node] = [studio.placement_parent]
	var offset := 0
	while offset < queue.size() and offset < 2048:
		var node := queue[offset]
		offset += 1
		if node is Node3D and node.get_meta("roblox_class", "") == "Model" and Picker.compatible(node):
			var sample := Clip.new()
			sample.configure(node)
			var version := Clip.R15_VERSION if requested.rig == "R15" else Clip.VERSION
			if sample.version == version and sample.load_asset(asset):
				return {"rig": node, "asset": asset}
		if node != folder:
			for i in mini(node.get_child_count(), 2048 - queue.size()):
				queue.append(node.get_child(i))
	return {}