extends ConfirmationDialog
## Preview ordinary, local classic clothing on a selected generated rig.
## Edits are per-slot; unrelated user Decals, badges, face and hats stay put.
const Cloth := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const History := preload("res://addons/roblox_studio/studio_rig_outfit_history.gd")
const Rig := preload("res://addons/roblox_studio/roblox_character_factory.gd")
const Preview := preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Wardrobe := preload("res://addons/roblox_studio/studio_rig_wardrobe.gd")
const Designer := preload("res://addons/roblox_studio/studio_rig_designer.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
var host: Node
var target: Node3D
var preview := Preview.new()
var wardrobe := Wardrobe.new()
var design: Designer
var note := Label.new()
var _stamp := []
var _copies := {}
var _panels: Array[Dictionary] = []
var _remove: Array[Node] = []
var _layers := {}
var _protected := 0


static func selected(studio: Node) -> Node3D:
	if not is_instance_valid(studio) or not studio.is_inside_tree() or studio.is_queued_for_deletion() \
			or studio.is_restoring_history or studio._is_studio_editing_locked(false) or studio.studio_playtest_active \
			or studio.active_document_script_id != 0 or studio._script_focus_mode: return null
	var nodes: Array = studio.editor_selection.get_nodes()
	var rig := nodes[0] as Node3D if nodes.size() == 1 else null
	if not History.unlocked(rig) or not Rig.RigScale.owns(rig) or rig.get_parent() != studio.placement_parent \
			or rig.get_script() != null or not rig.is_in_group("studio_character_models") or not rig.is_visible_in_tree(): return null
	var controller := rig.get_node_or_null("Humanoid")
	if controller == null or controller.get_meta("roblox_class", "") != "Humanoid": return null
	for joint in Rig.Layout.joints(rig):
		var part := rig.get_node_or_null(NodePath(joint[2])) as MeshInstance3D
		if not History.unlocked(part) or part.top_level or part.mesh == null or part.get_script() != null \
				or not part.is_visible_in_tree() or not part.transform.is_finite() or part.scale[part.scale.min_axis_index()] < .001 \
				or part.get_meta("roblox_properties", {}).get(Rig.Geometry.KEY) != Rig.Geometry.mesh_source(joint[2]): return null
	return rig


func _fingerprint() -> Array:
	if not is_instance_valid(target) or selected(host) != target: return []
	var signature := [target.get_instance_id(), target.global_transform, host.current_map_folder, host.placement_parent.get_instance_id()]
	for spec in Rig.Layout.joints(target):
		var part := target.get_node(NodePath(spec[2])) as MeshInstance3D
		signature.append([part.get_instance_id(), part.transform, part.mesh.get_instance_id(), part.get_child_count()])
		for child in part.get_children():
			if child.get_script() != Face: continue
			var face := child as Face
			signature.append([face.get_instance_id(), face.get_meta("roblox_ref", ""), face.name, face.is_queued_for_deletion(),
					face.face_property("Texture"), face.face_property("Face"), face.face_property("ZIndex"),
					face.face_property("Color3"), face.face_property("Transparency"), History.owned(face, str(part.name))])
	return signature


func open(studio: Node, rig: Node3D, trial: Wardrobe = null) -> void:
	host = studio
	target = rig
	_stamp = _fingerprint()
	if _stamp.is_empty():
		queue_free()
		return
	name = "StudioRigOutfitEditor"
	title = "Classic Clothing"
	exclusive = true
	dialog_hide_on_ok = false
	ok_button_text = "Apply Outfit"
	theme = host.theme
	host.add_child(self)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	add_child(body)
	var heading := Label.new()
	heading.text = "%s   /   %s" % [target.name, Rig.Layout.kind(target)]
	heading.clip_text = true
	heading.add_theme_font_size_override("font_size", 14)
	body.add_child(heading)
	body.add_child(preview)
	_build_preview()
	body.add_child(wardrobe)
	wardrobe.configure(true)
	design = wardrobe.mount_design(body)
	if trial != null and not wardrobe.seed_from(trial):
		wardrobe.issue = "Trial changed. Select the clothing again."
	wardrobe.outfit_changed.connect(_refresh)
	note.custom_minimum_size = Vector2(338, 58)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	body.add_child(note)
	confirmed.connect(_apply)
	close_requested.connect(queue_free)
	canceled.connect(queue_free)
	_refresh()
	popup_centered_clamped(Vector2i(418, 496), .96)


func _build_preview() -> void:
	# Use the geometry and resolved textures already on screen, including a
	# resized body, its custom decals and accessories. Never clone the rig.
	preview.build_stage()
	var factor := Rig.RigScale.factor(host, target)
	var unscale := Vector3.ONE / maxf(factor, .001)
	for spec in Rig.Layout.joints(target):
		var part := target.get_node(NodePath(spec[2])) as MeshInstance3D
		var copy := preview._mesh_copy(part, preview._stage)
		copy.transform = part.transform.scaled(unscale)
		preview._meshes[spec[2]] = copy
		for child in part.get_children():
			if child.get_script() != Face: continue
			var layer := child as Face
			var kind := History.owned(layer, str(part.name))
			if not kind.is_empty(): _layers[layer] = kind
			elif str(layer.name).begins_with("Classic"): _protected += 1
			var view := layer.face_renderer()
			if view != null and view.mesh != null and view.is_visible_in_tree():
				var patch := preview._mesh_copy(view, copy)
				patch.transform = layer.transform * view.transform
				_copies[layer] = patch
	for item in target.get_children():
		if item.get_meta("roblox_class", "") != "Accessory" or not item is Node3D: continue
		for part in item.get_children():
			if part is MeshInstance3D and part.mesh != null and part.is_visible_in_tree():
				var source := part as MeshInstance3D
				var copy := preview._mesh_copy(source, preview._stage)
				copy.transform = (target.global_transform.affine_inverse() * source.global_transform).scaled(unscale)
				var camera := preview._screen.get_camera_3d()
				if camera != null:
					var top := (copy.transform * copy.mesh.get_aabb()).end.y
					camera.size = maxf(camera.size, 2.0 * (top + .55))


func _blocked() -> bool:
	if _stamp != _fingerprint():
		note.text = "The rig changed. Reopen Character with that rig selected."
	elif not wardrobe.issue.is_empty():
		note.text = wardrobe.issue
	elif not wardrobe.unchanged():
		note.text = "The draft changed. Select the template again."
	else: return false
	get_ok_button().disabled = true
	return true


func _refresh() -> void:
	if _blocked(): return
	_remove.clear()
	_panels.clear()
	var garments := wardrobe.garments()
	var shirt := wardrobe.operation("shirt")
	var pants := wardrobe.operation("pants")
	var keep_shirt := false
	for layer: Face in _layers:
		var kind: String = _layers[layer]
		var torso := Rig.Geometry.mesh_source(str(layer.get_parent().name)) == "Torso"
		var changing := shirt != "keep" if kind == "shirt" else pants != "keep" or (torso and shirt == "replace")
		if kind == "shirt" and not changing: keep_shirt = true
		if changing: _remove.append(layer)
		if _copies.has(layer): _copies[layer].visible = not changing
	# Only the shirt covers the torso when both templates are present.
	# When removing a shirt, reselect the pants for a new torso fallback;
	# an old place stores only its originally visible panels.
	var got := {"shirt": false, "pants": false}
	for piece in Cloth.panels(Rig.Layout.kind(target), garments):
		if keep_shirt and Rig.Geometry.mesh_source(piece.part) == "Torso": continue
		_panels.append(piece)
		got["shirt" if piece.name.begins_with("ClassicShirt") else "pants"] = true
	if (shirt == "replace" and not got.shirt) or (pants == "replace" and not got.pants):
		_panels.clear()
		for copy in _copies.values(): copy.show()
		Cloth.show(preview, _panels)
		get_ok_button().disabled = true
		note.text = "This template has no visible panels for that slot."
		return
	Cloth.show(preview, _panels)
	get_ok_button().disabled = _panels.is_empty() and _remove.is_empty()
	note.text = "Keep, replace or remove each slot. No changes until Apply."
	if not get_ok_button().disabled: note.text = "New panels: %d   /   Previous: %d." % [_panels.size(), _remove.size()]
	if design.visible: note.text += " Design goes on this rig only."
	if _protected > 0: note.text += " Untagged or customized decals stay."
	if shirt == "remove" and pants == "keep": note.text += " Select pants to restore their torso."


func _apply() -> void:
	if not visible or is_queued_for_deletion() or get_ok_button().disabled or _blocked(): return
	if not design.current():
		_refresh()
		return
	var result := History.commit(host, target, _remove, _panels)
	if result < 0:
		note.text = "Could not verify all local images and layers. The rig is unchanged."
		return
	if result == 0:
		get_ok_button().disabled = true
		note.text = "The selected outfit is already on this rig."
		return
	Rig._status(host, "Updated classic clothing on %s." % target.name)
	hide()
	queue_free()