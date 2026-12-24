extends RefCounted
## Eight explicit, place-local links. No defaults or automatic category binding.
const Index := preload("res://addons/roblox_studio/studio_animation_draft_index.gd")
const Clip := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const SafeClips := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const History := preload("res://addons/roblox_studio/studio_metadata_history.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const MAX_SLOTS := 8


static func key(slot: int) -> String:
	return "BobuxEmoteSlot%d" % (slot + 1)


static func uri(asset: Node, folder: Node) -> String:
	if not is_instance_valid(asset) or folder == null or asset.get_parent() != folder or asset.is_queued_for_deletion(): return ""
	if not SafeClips._plain(asset, "Animation") or asset.get_child_count() != 1: return ""
	var props: Dictionary = asset.get_meta("roblox_properties", {})
	if props.get("BobuxCatalogCategory") != "Emote": return ""
	var sequence := asset.get_node_or_null("Sequence")
	if not SafeClips._plain(sequence, "KeyframeSequence"): return ""
	if sequence.get_meta("roblox_properties", {}).get(Clip.VERSION) != 1: return ""
	if sequence.get_child_count() > Clip.MAX_KEYS + Clip.MAX_EVENTS or not SafeClips._bounded(sequence): return ""
	var ref: Variant = sequence.get_meta("roblox_ref", "")
	if not ref is String or ref.is_empty() or ref.length() > 512: return ""
	var expected: String = Clip.Runtime.PLACE_CLIP_PREFIX + ref
	return expected if props.get("AnimationId") == expected else ""


static func equipped(folder: Node, id: String) -> bool:
	if folder == null or id.is_empty(): return false
	var attributes: Dictionary = History.capture(folder).attributes
	for slot in MAX_SLOTS:
		if attributes.get(key(slot)) == id: return true
	return false


static func set_equipped(host: Node, asset: Node, value: bool) -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history: return false
	var folder := Index.folder_for(host.placement_parent)
	var id := uri(asset, folder)
	if id.is_empty(): return false
	var before := History.capture(folder)
	var attributes: Dictionary = before.attributes.duplicate(true)
	var changed := false
	for slot in MAX_SLOTS:
		var current := key(slot)
		if attributes.get(current) == id:
			if value: return true
			attributes.erase(current)
			folder.remove_meta("attribute_" + current)
			changed = true
	if value:
		for slot in MAX_SLOTS:
			var current := key(slot)
			if attributes.has(current): continue
			attributes[current] = id
			Policy.mirror_value(folder, current, id)
			changed = true
			break
	if not changed: return not value
	var props: Dictionary = folder.get_meta("roblox_properties", {}).duplicate(true)
	props["Attributes"] = attributes.duplicate(true)
	folder.set_meta("roblox_properties", props)
	folder.set_meta("roblox_attributes", attributes)
	History.record(host, folder, before, "Equip Play Emote" if value else "Remove Play Emote")
	return true


static func entries(workspace: Node) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	var folder := Index.folder_for(workspace)
	if folder == null: return output
	var attributes: Dictionary = History.capture(folder).attributes
	var wanted := {}
	for slot in MAX_SLOTS:
		var value: Variant = attributes.get(key(slot))
		if value is String and value.begins_with(Clip.Runtime.PLACE_CLIP_PREFIX) and value.length() <= 540:
			wanted[value] = true
	if wanted.is_empty(): return output
	var by_id := {}
	var duplicate_ids := {}
	for ordinal in mini(Clip.MAX_CATALOG_DRAFTS, folder.get_child_count()):
		var asset := folder.get_child(ordinal)
		var props: Variant = asset.get_meta("roblox_properties", {})
		if not props is Dictionary or not wanted.has(props.get("AnimationId")): continue
		var id := uri(asset, folder)
		if id.is_empty(): continue
		if by_id.has(id): duplicate_ids[id] = true
		else: by_id[id] = asset
	for slot in MAX_SLOTS:
		var id: Variant = attributes.get(key(slot))
		if not by_id.has(id) or duplicate_ids.has(id): continue
		var asset: Node = by_id[id]
		output.append({"asset": weakref(asset), "uri": id, "name": str(asset.name)})
		by_id.erase(id)
	return output