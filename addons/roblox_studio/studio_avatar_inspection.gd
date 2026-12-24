extends RefCounted
## Local structural report, not auto-rigging, a renderer, or a full glTF
## validator. Read only the active scene's manifest, never external resources.
const Canonical := preload("res://scripts/creation_hub/canonical_model.gd")
const Local := preload("res://addons/roblox_studio/studio_image_file.gd")
const MAX_BYTES := 16 * 1024 * 1024
const MAX_JSON := 1024 * 1024
const MAX_NODES := 1024
const MAX_SURFACES := 512
const MAX_VERTICES := 200000
const INVALID := "Cannot inspect this model. Export a self-contained GLB 2.0 with embedded geometry."
const COMPLEX := "Model too complex for inspection. Use up to 1024 nodes, 512 mesh surfaces and 200000 vertices."
const EMPTY := "No mesh geometry found. Select a model with a mesh or choose another GLB."


static func selected(model: Node3D) -> String:
	# Never follow paths stored on scene instances, even when they are local.
	var pending: Array[Node] = [model]
	var visited := 0
	var meshes := 0
	var surfaces := 0
	var bones := 0
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		visited += 1
		if visited + pending.size() + node.get_child_count() > MAX_NODES: return COMPLEX
		pending.append_array(node.get_children())
		if node is MeshInstance3D and node.mesh != null and node.mesh.get_surface_count() > 0:
			meshes += 1
			surfaces += node.mesh.get_surface_count()
			if surfaces > MAX_SURFACES: return COMPLEX
		elif node is Skeleton3D:
			bones += node.get_bone_count()
	if meshes == 0: return EMPTY
	var rig := "Skeleton bones: %d. Check joint placement." % bones if bones else "No skeleton found. A body needs a rig."
	return "Selected model\nMesh nodes: %d    Surfaces: %d\n%s" % [meshes, surfaces, rig]


static func from_file(path: String) -> String:
	if path.get_extension().to_lower() != "glb" or not Local.local_path(path):
		return "Choose a local .glb file, not a link or a scene."
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return "Cannot read this file. Select it again or choose another GLB."
	var length := file.get_length()
	if length < 28 or length > MAX_BYTES: return "Choose a complete GLB up to 16 MiB."
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length: return INVALID
	var json_size := bytes.decode_u32(12)
	if json_size > MAX_JSON: return "GLB metadata exceeds the 1 MiB inspection limit."
	if not Canonical._self_contained(bytes): return INVALID
	var chunk := 20 + json_size
	if chunk + 8 > length or bytes.decode_u32(chunk + 4) != 0x004e4942: return INVALID
	var binary := bytes.decode_u32(chunk)
	if binary != length - chunk - 8 or binary % 4 or json_size % 4: return INVALID
	# _self_contained validated this exact JSON dictionary and rejected links.
	var data: Variant = JSON.parse_string(bytes.slice(20, chunk).get_string_from_utf8())
	return _report(data, binary) if data is Dictionary else INVALID


static func _number(value: Variant, maximum: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)): return -1
	if value < 0 or value > maximum or int(value) != value: return -1
	return int(value)


static func _item(items: Variant, key: Variant) -> Dictionary:
	if not items is Array: return {}
	var index := _number(key, items.size() - 1)
	return items[index] if index >= 0 and items[index] is Dictionary else {}


static func _positions(data: Dictionary, key: Variant, binary: int) -> int:
	var accessor := _item(data.get("accessors"), key)
	if accessor.get("type") != "VEC3" or accessor.get("componentType") != 5126 or accessor.has("sparse"): return -1
	var view := _item(data.get("bufferViews"), accessor.get("bufferView"))
	if view.get("buffer") != 0: return -1
	var start := _number(view.get("byteOffset", 0), binary)
	var length := _number(view.get("byteLength"), binary)
	var offset := _number(accessor.get("byteOffset", 0), binary)
	var stride := _number(view.get("byteStride", 12), 252)
	var count := _number(accessor.get("count"), MAX_BYTES)
	if start < 0 or offset < 0 or length < 12 or stride < 12 or count < 1: return -1
	if (start + offset) % 4 or stride % 4: return -1
	if start + length > binary or offset + (count - 1) * stride + 12 > length: return -1
	return count


static func _report(data: Dictionary, binary: int) -> String:
	if not data.get("asset") is Dictionary or data.asset.get("version") != "2.0": return INVALID
	var buffer := _item(data.get("buffers"), 0)
	var size := _number(buffer.get("byteLength"), binary)
	if size <= 0 or binary - size > 3 or buffer.has("uri") or data.buffers.size() != 1: return INVALID
	var scene := _item(data.get("scenes"), data.get("scene", 0))
	if not scene.get("nodes") is Array or not data.get("nodes") is Array: return INVALID
	if data.nodes.size() > MAX_NODES or scene.nodes.size() > MAX_NODES: return COMPLEX
	var pending: Array = scene.nodes.duplicate()
	var seen := {}
	var meshes := 0
	var vertices := 0
	var surfaces := 0
	var skinned := 0
	var skin_slots := {}
	while not pending.is_empty():
		var key := _number(pending.pop_back(), data.nodes.size() - 1)
		var node := _item(data.nodes, key)
		if key < 0 or seen.has(key) or not data.nodes[key] is Dictionary: return INVALID
		seen[key] = true
		var children: Variant = node.get("children", [])
		if not children is Array or children.size() + pending.size() + seen.size() > MAX_NODES: return INVALID
		pending.append_array(children)
		if not node.has("mesh"): continue
		var mesh := _item(data.get("meshes"), node.mesh)
		if not mesh.get("primitives") is Array or mesh.primitives.is_empty(): return INVALID
		meshes += 1
		surfaces += mesh.primitives.size()
		if surfaces > MAX_SURFACES: return COMPLEX
		if node.has("skin"):
			var skin := _item(data.get("skins"), node.skin)
			if not skin.get("joints") is Array or skin.joints.is_empty() or skin.joints.size() > MAX_NODES: return INVALID
			for joint in skin.joints:
				if _number(joint, data.nodes.size() - 1) < 0: return INVALID
			skin_slots[int(node.skin)] = skin.joints
			skinned += 1
		for surface in mesh.primitives:
			if not surface is Dictionary or not surface.get("attributes") is Dictionary: return INVALID
			var attributes: Dictionary = surface.attributes
			var count := _positions(data, attributes.get("POSITION"), size)
			if count < 1: return INVALID
			vertices += count
			if vertices > MAX_VERTICES: return COMPLEX
			if node.has("skin"):
				for attribute in ["JOINTS_0", "WEIGHTS_0"]:
					var channel := _item(data.accessors, attributes.get(attribute))
					if channel.get("type") != "VEC4" or channel.get("count") != count: return INVALID
	if meshes == 0: return EMPTY
	var rig := "Skin bindings declared: %d. Check joint placement." % skinned if skinned else "No skin binding found. A body needs a rig."
	return "GLB active scene (metadata only)\nMesh nodes: %d    Surfaces: %d    Vertices: %d\n%s" % [meshes, surfaces, vertices, rig] + _r15_hint(data, skin_slots)

## Roblox-named hierarchy check only. Naming does not prove valid weights,
## deformation, cages, attachments or that a mesh can be used as a player.
static func _r15_hint(data: Dictionary, skin_slots: Dictionary) -> String:
	if skin_slots.is_empty(): return ""
	const PARENTS := {
		"LowerTorso": "", "UpperTorso": "LowerTorso", "Head": "UpperTorso",
		"LeftUpperArm": "UpperTorso", "LeftLowerArm": "LeftUpperArm", "LeftHand": "LeftLowerArm",
		"RightUpperArm": "UpperTorso", "RightLowerArm": "RightUpperArm", "RightHand": "RightLowerArm",
		"LeftUpperLeg": "LowerTorso", "LeftLowerLeg": "LeftUpperLeg", "LeftFoot": "LeftLowerLeg",
		"RightUpperLeg": "LowerTorso", "RightLowerLeg": "RightUpperLeg", "RightFoot": "RightLowerLeg"
	}
	var parents := {}
	for i in data.nodes.size():
		var source := _item(data.nodes, i)
		var children: Variant = source.get("children", [])
		if not children is Array: continue
		for child in children:
			var child_index := _number(child, data.nodes.size() - 1)
			if child_index < 0: continue
			parents[child_index] = -1 if parents.has(child_index) else i
	var lines := PackedStringArray()
	var shown := 0
	for slot in skin_slots:
		if shown >= 4:
			lines.append("Additional skin declarations omitted from report.")
			break
		shown += 1
		var named := {}
		var ambiguous := PackedStringArray()
		for raw in skin_slots[slot]:
			var idx := int(raw)
			var name_: Variant = _item(data.nodes, idx).get("name", "")
			if not name_ is String or not PARENTS.has(name_): continue
			if named.has(name_):
				if not name_ in ambiguous: ambiguous.append(name_)
			else: named[name_] = idx
		var missing := PackedStringArray()
		var wrong := PackedStringArray()
		for name_ in PARENTS:
			if not named.has(name_): missing.append(name_)
			elif PARENTS[name_] != "" and named.has(PARENTS[name_]) and parents.get(named[name_], -1) != named[PARENTS[name_]]:
				wrong.append(name_ + " → " + PARENTS[name_])
		lines.append("Skin %d: %d/15 exact R15 joint labels." % [int(slot) + 1, named.size()])
		if not missing.is_empty(): lines.append("Missing: " + ", ".join(missing))
		if not ambiguous.is_empty(): lines.append("Duplicate labels: " + ", ".join(ambiguous))
		if not wrong.is_empty(): lines.append("Expected direct parent: " + ", ".join(wrong))
		if missing.is_empty() and ambiguous.is_empty() and wrong.is_empty():
			lines.append("The named R15 body hierarchy matches.")
	lines.append("Names only. No skin-weight, deformation, accessory cage or playable-avatar certification. Use a generated R15 for local pose testing.")
	return "\n" + "\n".join(lines)