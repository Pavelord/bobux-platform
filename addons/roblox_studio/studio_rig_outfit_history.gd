extends RefCounted
## One reversible structural edit for partial, full or transparent templates.
## Only individually tagged Bobux layers are eligible, never a whole limb or
## a name match. Replay operates on the original live Nodes or fails closed.
const Cloth := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Rig := preload("res://addons/roblox_studio/roblox_character_factory.gd")


static func unlocked(node: Node) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion(): return false
	var properties: Variant = node.get_meta("roblox_properties", {})
	return properties is Dictionary and not properties.get("Locked", false) and not node.get_meta("locked", false) and not node.get_meta("Locked", false)


static func owned(layer: Node, limb: String) -> String:
	var kind := Cloth.garment(layer, limb)
	if kind.is_empty() or not unlocked(layer): return ""
	var face := layer as Face
	# A customized decal remains an ordinary authored object. In particular
	# a child script, user tag, tint or adjusted opacity must not disappear.
	var renderer := face.face_renderer()
	if face.get_child_count() != (1 if renderer != null else 0): return ""
	if renderer != null and (renderer.get_script() != null or renderer.get_child_count() > 0 \
			or not renderer.get_meta("bobux_runtime_generated", false)): return ""
	if face.face_property("Color3") != Color.WHITE or face.face_property("ZIndex") != 0 \
			or face.face_property("Transparency") != 0.0 or face.face_property("LocalTransparencyModifier") != 0.0 \
			or face.face_property("ResampleMode") != 0: return ""
	var metadata := Rig.TreeEdit.Resolver.capture(face)
	if not metadata.tags.is_empty() or not metadata.attributes.is_empty(): return ""
	return kind


static func _entry(part: Node, layer: Face, index: int) -> Dictionary:
	return {"part": weakref(part), "owner": Rig.Detached.acquire(layer), "index": index,
		"ref": layer.get_meta("roblox_ref"), "tag": layer.get_meta("roblox_properties")[Cloth.LAYER_KEY]}


static func _key(limb: String, slot: String, face: int, image: String) -> String:
	return "%s/%s/%s/%s" % [limb, slot, face, Cloth.Images.marker(image)]


static func _delta(old: Array[Node], panels: Array[Dictionary]) -> Dictionary:
	# Preserve refs and identity for identical panels. Picking the same outfit
	# twice must leave the existing undo and redo stacks intact.
	var remaining := old.duplicate()
	var wanted: Array[Dictionary] = []
	var keys := {}
	for layer: Face in remaining:
		var limb := str(layer.get_parent().name)
		keys[_key(limb, owned(layer, limb), layer.face_property("Face"), layer.face_property("Texture"))] = layer
	for piece in panels:
		var kind := "shirt" if piece.name.begins_with("ClassicShirt") else "pants"
		var key := _key(piece.part, kind, piece.face, piece.texture)
		if keys.has(key):
			remaining.erase(keys[key])
			keys.erase(key)
		else: wanted.append(piece)
	return {"old": remaining, "new": wanted}


static func commit(host: Node, rig: Node3D, remove: Array[Node], panels: Array[Dictionary]) -> int:
	if host.is_restoring_history or host._is_studio_editing_locked(false) or not Cloth.cache(panels): return -1
	var change := _delta(remove, panels)
	if change.old.is_empty() and change.new.is_empty(): return 0
	var edit := {"rig": weakref(rig), "before": [], "after": []}
	var reserved := {}
	for node: Face in change.old:
		edit.before.append(_entry(node.get_parent(), node, node.get_index()))
	for piece: Dictionary in change.new:
		var part := rig.get_node(NodePath(piece.part))
		var fresh := piece.duplicate(false)
		var label: String = piece.name
		var index := 1
		# Keep user decals with even the exact same prefix and name.
		while index < 256:
			var name_key: String = piece.part + "/" + label
			var occupied := part.get_node_or_null(NodePath(label))
			if (occupied == null or occupied in change.old) and not reserved.has(name_key):
				reserved[name_key] = true
				break
			index += 1
			label = piece.name + str(index)
		if index == 256: return -1
		fresh.name = label
		var layer := Cloth.make_layer(host, fresh)
		edit.after.append(_entry(part, layer, part.get_child_count() + edit.after.size()))
	if not apply(host, edit, "after"): return -1
	host._commit_editor_history("Edit classic outfit")
	host.undo_history[-1]["outfit_edit"] = edit
	return 1


static func _validate(host: Node, rig: Node3D, outgoing: Array, incoming: Array) -> bool:
	var seen := {}
	var outgoing_nodes := {}
	for row: Dictionary in outgoing + incoming:
		var part := row.part.get_ref() as MeshInstance3D
		var layer := row.owner.node as Face
		if not unlocked(part) or part.get_parent() != rig or not unlocked(layer) or row.ref.is_empty() \
				or layer.get_meta("roblox_ref", "") != row.ref or seen.has(row.ref): return false
		if owned(layer, str(part.name)).is_empty() or layer.get_meta("roblox_properties").get(Cloth.LAYER_KEY) != row.tag: return false
		seen[row.ref] = layer
	for row: Dictionary in outgoing:
		var layer := row.owner.node as Face
		if layer.get_parent() != row.part.get_ref(): return false
		outgoing_nodes[layer] = true
	for row: Dictionary in incoming:
		var layer := row.owner.node as Face
		if layer.get_parent() != null: return false
		var other := (row.part.get_ref() as Node).get_node_or_null(NodePath(layer.name))
		if other != null and not outgoing_nodes.has(other): return false
	for node in host.get_tree().get_nodes_in_group("studio_runtime_objects"):
		if not host.is_ancestor_of(node): continue
		var key: Variant = node.get_meta("roblox_ref", "")
		if seen.has(key) and seen[key] != node: return false
	return true


static func apply(host: Node, edit: Dictionary, direction: String) -> bool:
	if host.is_restoring_history or host._is_studio_editing_locked(false) or direction not in ["after", "before"]: return false
	var rig := edit.rig.get_ref() as Node3D
	if not unlocked(rig) or rig.get_parent() != host.placement_parent or not Rig.RigScale.owns(rig): return false
	var outgoing: Array = edit.before if direction == "after" else edit.after
	var incoming: Array = edit[direction]
	if not _validate(host, rig, outgoing, incoming):
		Rig._status(host, "Outfit not changed: a layer was edited, moved or locked.")
		return false
	var refs := {}
	for row: Dictionary in outgoing:
		var layer := row.owner.node as Face
		refs[row.ref] = true
		layer.get_parent().remove_child(layer)
	# Rebuilding the live manifest below re-emits all present Decals; clear
	# removed refs first so no old hierarchy or texture entry survives Save.
	Rig.TreeEdit._remove_manifest_entries(host.current_roblox_place_manifest, refs)
	for row: Dictionary in incoming:
		var layer := row.owner.node as Face
		var part := row.part.get_ref() as MeshInstance3D
		part.add_child(layer)
		part.move_child(layer, mini(row.index, part.get_child_count() - 1))
		layer.refresh_face()
	host._on_data_model_gui_changed()
	host._refresh_explorer()
	host._set_editor_selection([rig])
	host._show_properties_for_node(rig)
	return true