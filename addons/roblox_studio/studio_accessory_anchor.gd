extends RefCounted
## Shared by fitting and both detached pose views. Resolve bounded known
## attachment names only; never treat scene metadata as a node path.
const TORSO := ["BodyFrontAttachment", "BodyBackAttachment", "NeckAttachment"]
const WAIST := ["WaistFrontAttachment", "WaistBackAttachment"]
const HEAD := ["HatAttachment", "HairAttachment", "FaceFrontAttachment"]


static func part_name(kind: String, point: String) -> String:
	if point in HEAD: return "Head"
	if point in TORSO and kind in ["R6", "R15"]: return "UpperTorso" if kind == "R15" else "Torso"
	if point in WAIST and kind == "R15": return "LowerTorso"
	return ""


static func display_part(model: Node3D, item: Node, legacy := false) -> MeshInstance3D:
	# Before torso fitting the Clip Editor showed legacy hats with no Weld
	# metadata. Retain that compatibility only for non-torso attachments.
	var payload: Variant = item.get_meta("roblox_properties", {})
	if not payload is Dictionary: return null
	var point: Variant = payload.get("AttachmentPoint", "")
	if legacy and point not in TORSO and point not in WAIST: return model.get_node_or_null("Head") as MeshInstance3D
	if not point is String: return null
	var body: Variant = model.get_meta("roblox_properties", {})
	if not body is Dictionary: return null
	var label := part_name(str(body.get("BobuxRig", "")), point)
	if label.is_empty(): return null
	var limb := model.get_node_or_null(NodePath(label)) as MeshInstance3D
	var handle := item.get_node_or_null("Handle") as MeshInstance3D
	var weld := item.get_node_or_null("Handle/AccessoryWeld")
	if limb == null or handle == null or weld == null or weld.get_meta("roblox_class", "") != "Weld": return null
	var props: Variant = weld.get_meta("roblox_properties", {})
	if not props is Dictionary or props.get("Enabled", true) != true: return null
	if str(props.get("Part0", "")) != str(limb.get_meta("roblox_ref", "?")) \
			or str(props.get("Part1", "")) != str(handle.get_meta("roblox_ref", "?")): return null
	return limb
