extends RefCounted
## Single-process, local-profile animation clipboard. Never stores an asset, path,
## external URI, sequence ref, script or emote assignment in the payload.
const Clip := preload("res://addons/roblox_studio/studio_r6_clip.gd")
const Index := preload("res://addons/roblox_studio/studio_animation_draft_index.gd")
const Safe := preload("res://addons/roblox_studio/studio_rig_clip_library.gd")
const KEY := &"bobux_local_animation_clipboard"
const MAX_AGE_MS := 3600000


static func context(host: Node) -> String:
	var session := host.get_tree().root.get_node_or_null("UserSession")
	if session == null: return ""
	var folder := ProjectSettings.globalize_path(host.current_map_folder).replace("\\", "/").trim_suffix("/")
	var raw_root: String = session.get_maps_root_path()
	var maps := ProjectSettings.globalize_path(raw_root).replace("\\", "/").trim_suffix("/")
	if raw_root.is_empty() or host.current_map_folder.is_empty() or folder.simplify_path() != folder: return ""
	var matches := folder.get_base_dir().nocasecmp_to(maps) == 0 if OS.get_name() == "Windows" else folder.get_base_dir() == maps
	if not matches or folder.get_file().begins_with(".") or not FileAccess.file_exists(folder.path_join("map_data.json")): return ""
	var directory := DirAccess.open(maps)
	if directory == null or directory.is_link(folder.get_file()) or directory.is_link(folder.get_file().path_join("map_data.json")): return ""
	return "%s:%s" % [str(session.user_id), str(session.username)]


static func capture(host: Node, rig: Node3D, asset: Node) -> bool:
	var owner := context(host)
	var folder := Index.folder_for(host.placement_parent)
	if owner.is_empty() or not is_instance_valid(rig) or not is_instance_valid(asset) or folder == null or asset.get_parent() != folder: return false
	if not Safe._plain(asset, "Animation") or asset.get_child_count() != 1: return false
	var sequence := asset.get_node_or_null("Sequence")
	if not Safe._plain(sequence, "KeyframeSequence") or sequence.get_child_count() > Clip.MAX_KEYS + Clip.MAX_EVENTS or not Safe._bounded(sequence): return false
	var category: Variant = asset.get_meta("roblox_properties", {}).get("BobuxCatalogCategory")
	var fresh := Clip.new()
	fresh.configure(rig)
	var row := {"name": str(asset.name), "category": category, "rig": "R15" if fresh.version == Clip.R15_VERSION else "R6"}
	if not Index.valid_row(row) or not fresh.load_asset(asset): return false
	var frame := fresh.checkpoint(0.0)
	if not _valid(frame, fresh): return false
	host.get_tree().set_meta(KEY, {"owner": owner, "version": fresh.version, "created": Time.get_ticks_msec(), "row": row, "frame": frame})
	return true


static func read(host: Node, rig: Node3D) -> Dictionary:
	var owner := context(host)
	var tree := host.get_tree()
	if owner.is_empty() or not tree.has_meta(KEY) or not is_instance_valid(rig): return {}
	var data: Variant = tree.get_meta(KEY)
	if not data is Dictionary or data.get("owner") != owner or not data.get("created") is int \
			or Time.get_ticks_msec() - data.created > MAX_AGE_MS:
		tree.remove_meta(KEY)
		return {}
	var fresh := Clip.new()
	fresh.configure(rig)
	if fresh.version != data.get("version") or not Index.valid_row(data.get("row")) or not _valid(data.get("frame"), fresh): return {}
	var frame: Dictionary = data.frame.duplicate(true)
	fresh.keys.assign(frame["keys"])
	fresh.events.assign(frame["events"])
	fresh.looped = frame.looped
	fresh.priority = frame.priority
	return {"clip": fresh, "name": str(data.row.name).left(43) + " Copy", "time": 0.0, "category": str(data.row.category)}


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _valid(frame: Variant, clip: RefCounted) -> bool:
	if not frame is Dictionary or not frame.get("looped") is bool or Clip.Runtime.enum_value("AnimationPriority", frame.get("priority")) == null: return false
	var keys: Variant = frame.get("keys")
	var events: Variant = frame.get("events")
	if not keys is Array or keys.size() < 2 or keys.size() > Clip.MAX_KEYS or not events is Array or events.size() > Clip.MAX_EVENTS: return false
	var last := -1.0
	for key in keys:
		if not key is Dictionary or not _number(key.get("time")) or key.time < 0.0 or key.time > Clip.MAX_SECONDS or key.time - last < 0.0005: return false
		last = float(key.time)
		var label: Variant = key.get("name", "")
		var pose: Variant = key.get("pose")
		var curves: Variant = key.get("curves")
		if not label is String or label.length() > Clip.MAX_KEY_NAME or not pose is Dictionary or not curves is Dictionary: return false
		if pose.size() != clip.joints.size() or curves.size() != clip.joints.size(): return false
		for joint in clip.joints:
			var transform_: Variant = pose.get(joint[2])
			var curve: Variant = curves.get(joint[2])
			if not transform_ is Transform3D or not transform_.is_finite() or not transform_.basis.is_conformal() or transform_.basis.determinant() < 0.001: return false
			if not curve is Dictionary or curve.size() != 3 or not _number(curve.get("weight")) or curve.weight < 0.0 or curve.weight > 1.0: return false
			if Clip.Runtime.enum_value("PoseEasingStyle", curve.get("style")) == null or Clip.Runtime.enum_value("PoseEasingDirection", curve.get("direction")) == null: return false
	for event in events:
		if not event is Dictionary or not _number(event.get("time")) or event.time < 0.0 or event.time > last + 0.0005: return false
		if not event.get("name") is String or event.name.is_empty() or event.name.length() > Clip.MAX_EVENT_NAME: return false
		if not event.get("value") is String or event.value.length() > Clip.MAX_PARAMETER: return false
	return true