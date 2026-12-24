@tool
class_name RobloxCharacterFactory
extends RefCounted

## Studio Character is an authored Model, never a live CharacterBody3D.
## The player and segmented authoring rigs share local, editable geometry.
const Layout = preload("res://addons/roblox_studio/studio_rig_layout.gd")
const RigScale = preload("res://addons/roblox_studio/studio_rig_scale.gd")
const Geometry = preload("res://addons/roblox_runtime/bobux_r6_geometry.gd")
const Config = preload("res://scripts/player/humanoid/humanoid_config.tres")
const Codec = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const DataModel = preload("res://addons/roblox_studio/roblox_data_model.gd")
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const JOINTS := Layout.R6


static func create_r6(studio: Node, parent: Node3D, world_position: Vector3, character_name: String = "R6Character") -> Node3D:
	return create_rig(studio, parent, world_position, character_name, "R6", false, "Bobux")


static func create_rig(studio: Node, parent: Node3D, world_position: Vector3, character_name: String, kind: String, slender: bool, palette: String, colors: Dictionary = {}) -> Node3D:
	if not is_instance_valid(studio) or not is_instance_valid(parent) or not is_instance_valid(studio.data_model):
		return null
	var specs := Layout.parts(kind, slender, palette, colors)
	if specs.is_empty():
		return null
	var model := DataModel.create_instance("Model", character_name) as Node3D
	model.set_meta("roblox_properties", {"BobuxRig": kind})
	model.add_to_group("studio_character_models", true)
	parent.add_child(model, true)
	model.set_meta("block_name", str(model.name))
	model.set_meta("Name", str(model.name))
	var stud: float = studio._get_workspace_stud_scale()
	var feet := _feet_position(studio, world_position)
	var center: Vector3 = Geometry.parts().Torso.position
	# Face the editor camera, not an arbitrary wall. Player visuals face +Z.
	var yaw := 0.0
	if is_instance_valid(studio.camera):
		var toward: Vector3 = studio.camera.global_position - feet
		if Vector2(toward.x, toward.z).length_squared() > 0.0001:
			yaw = atan2(toward.x, toward.z)
	model.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * stud), feet + Vector3.UP * center.y * stud)
	studio.data_model._ensure_node_ref(model)
	var body_colors := {}
	var root_size: Vector3 = Config.value("R6.HumanoidRootPart.Size")
	if slender:
		root_size *= Vector3(0.82, 1.0, 0.88)
	_part(studio, model, "HumanoidRootPart", Vector3.ZERO, root_size, Color.WHITE, false, 1.0)
	for name_ in specs:
		var spec: Dictionary = specs[name_]
		var color: Color = spec.color
		var source := Geometry.mesh_source(name_)
		var part := _part(studio, model, name_, spec.position - center, spec.size, color, Config.value("R6." + source + ".CanCollide"))
		body_colors[source.replace(" ", "") + "Color3"] = [color.r, color.g, color.b]
		if name_ == "Head":
			_child(part, "Decal", "face", {"Face": 5, "Texture": Geometry.FACE, "Transparency": 0.0})
			_attachment(part, "HatAttachment", Vector3.UP * spec.size.y * 0.5)
			_attachment(part, "HairAttachment", Vector3.UP * spec.size.y * 0.42)
			_attachment(part, "FaceFrontAttachment", Vector3.BACK * spec.size.z * 0.5)
		elif name_ in ["Torso", "UpperTorso"]:
			_attachment(part, "BodyBackAttachment", Vector3.FORWARD * spec.size.z * 0.5)
			_attachment(part, "BodyFrontAttachment", Vector3.BACK * spec.size.z * 0.5)
			_attachment(part, "NeckAttachment", Vector3.UP * spec.size.y * 0.5)
		elif name_.ends_with(" Arm") or name_.ends_with("Hand"):
			_attachment(part, source.get_slice(" ", 0) + "GripAttachment", Vector3.DOWN * spec.size.y * 0.5)
		elif name_ == "LowerTorso":
			_attachment(part, "WaistFrontAttachment", Vector3.BACK * spec.size.z * 0.5)
			_attachment(part, "WaistBackAttachment", Vector3.FORWARD * spec.size.z * 0.5)
		elif name_.ends_with("Foot"):
			_attachment(part, source.get_slice(" ", 0) + "FootAttachment", Vector3.DOWN * spec.size.y * 0.5)
	var humanoid := _child(model, "Humanoid", "Humanoid", {
		"WalkSpeed": Config.float_value("WalkSpeed"), "JumpPower": Config.float_value("JumpPower"),
		"HipHeight": center.y - root_size.y * 0.5 if kind == "R15" else Config.float_value("HipHeight"), "MaxHealth": 100.0,
		"Health": 100.0, "AutoRotate": true, "RigType": kind,
	})
	_child(humanoid, "Animator", "Animator")
	_child(model, "BodyColors", "Body Colors", body_colors)
	bind_primary_part(studio, model)
	_bind_joints(studio, model)
	return model


static func _feet_position(studio: Node, position: Vector3) -> Vector3:
	# The generic drop location adds half the current tool's block height.
	# Keep snapped X/Z but remove the gap between the soles and a surface.
	if not is_instance_valid(studio.camera) or studio.camera.get_world_3d() == null:
		return position
	var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 0.01, position + Vector3.DOWN * 1.05, studio.SELECTION_RAY_MASK)
	var hit: Dictionary = studio.camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.normal.y > 0.25:
		position.y = hit.position.y
	return position


static func _child(parent: Node, kind: String, label: String, properties: Dictionary = {}) -> Node:
	var node := DataModel.create_instance(kind, label)
	node.set_meta("Name", label)
	node.set_meta("roblox_properties", properties.duplicate(true))
	parent.add_child(node, true)
	return node


static func _part(studio: Node, model: Node3D, label: String, center: Vector3, size: Vector3, color: Color, collide: bool, transparency := 0.0, shape := "Box") -> MeshInstance3D:
	var part: MeshInstance3D = studio._build_imported_block_instance(shape, color, "Plastic", transparency, collide, label)
	part.name = label
	part.position = center
	part.scale = size
	part.set_meta("Name", label)
	part.set_meta("anchored", true)
	var properties := {
		"Name": label, "Anchored": true, "CanCollide": collide, "Transparency": transparency,
		"Color": [color.r, color.g, color.b], "Size": [size.x, size.y, size.z],
	}
	var source := Geometry.mesh_source(label)
	if source in Geometry.LIMBS or label in ["HumanoidRootPart", "Handle", "Brim", "Band"]:
		properties[Geometry.KEY] = source
		Geometry.restore_part(part, {"roblox_properties": properties})
	part.set_meta("roblox_properties", properties)
	studio.data_model._ensure_node_ref(part)
	model.add_child(part, true)
	studio._update_block_collision(part)
	return part


static func _attachment(part: MeshInstance3D, label: String, offset: Vector3) -> Node3D:
	var position := Vector3(offset.x, offset.y, -offset.z)
	var attachment := _child(part, "Attachment", label, {"CFrame": Codec.encode(Transform3D(Basis.IDENTITY, position))}) as Node3D
	attachment.position = offset / part.scale
	return attachment


static func bind_primary_part(studio: Node, model: Node3D) -> void:
	var root := model.get_node_or_null("HumanoidRootPart")
	if root == null:
		return
	var reference: String = studio.data_model._ensure_node_ref(root)
	var props: Dictionary = model.get_meta("roblox_properties", {}).duplicate(false)
	props["PrimaryPart"] = reference
	model.set_meta("roblox_properties", props)
	model.set_meta("PrimaryPart", reference)


static func _bind_joints(studio: Node, model: Node3D) -> Array[Node]:
	var added: Array[Node] = []
	for spec in Layout.joints(model):
		var first := model.get_node_or_null(spec[1]) as MeshInstance3D
		var second := model.get_node_or_null(spec[2]) as MeshInstance3D
		if first == null or second == null:
			continue
		var joint := model.get_node_or_null(Layout.motor_path(spec))
		if joint == null:
			joint = model.get_node_or_null(spec[0])
		if joint == null:
			joint = _child(second if spec.size() == 4 else first, "Motor6D", spec[0])
			added.append(joint)
		if joint.get_meta("roblox_class", "") != "Motor6D":
			continue
		var pivot := second.global_position
		if spec.size() == 4:
			pivot = second.to_global(Vector3.UP * spec[3])
			var label: String = spec[0] + "RigAttachment"
			for part: MeshInstance3D in [first, second]:
				if not part.has_node(label):
					added.append(_attachment(part, label, part.to_local(pivot) * part.scale))
		elif spec[0] == "Neck":
			pivot = first.to_global(Vector3.UP * 0.5)
		elif spec[0].ends_with("Shoulder"):
			pivot = second.to_global(Vector3.UP * 0.25)
		elif spec[0].ends_with("Hip"):
			pivot = second.to_global(Vector3.UP * 0.5)
		_joint_data(studio, joint, first, second, pivot)
	return added


static func _joint_data(studio: Node, joint: Node, first: MeshInstance3D, second: MeshInstance3D, pivot: Vector3) -> void:
	var props: Dictionary = joint.get_meta("roblox_properties", {}).duplicate(false)
	var stud: float = studio._get_workspace_stud_scale()
	var anchor := Transform3D(first.global_basis.orthonormalized(), pivot)
	var mirror := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
	for index in 2:
		var part := first if index == 0 else second
		var key := "Part%d" % index
		var offset := "C%d" % index
		var local := part.global_transform.orthonormalized().affine_inverse() * anchor
		props[key] = studio.data_model._ensure_node_ref(part)
		joint.set_meta(key, props[key])
		if not props.has(offset):
			props[offset] = Codec.encode(Transform3D(mirror * local.basis * mirror, mirror * local.origin / stud))
	if not props.has("Enabled"):
		props["Enabled"] = true
	joint.set_meta("roblox_properties", props)


static func _record(studio: Node, nodes: Array, label: String) -> void:
	if nodes.is_empty() or studio.is_restoring_history or studio.studio_playtest_active:
		return
	var changes: Array[Dictionary] = []
	for node in nodes:
		changes.append({"node": TreeEdit._endpoint(studio, node), "state": TreeEdit._state(studio, node), "owner": Detached.acquire(node)})
	studio._on_data_model_gui_changed()
	studio._commit_editor_history(label)
	studio.undo_history[-1]["creation_edit"] = changes


static func record_insert(studio: Node, model: Node3D) -> void:
	_record(studio, [model], "Add %s Character" % Layout.kind(model))


static func adapt_selected(studio: Node) -> void:
	if studio._is_studio_editing_locked():
		return
	var model: Node3D = studio._get_selected_character_root()
	if model == null:
		_status(studio, "Select a character model to adapt")
		return
	for spec in Layout.joints(model):
		if not model.get_node_or_null(spec[1]) is MeshInstance3D or not model.get_node_or_null(spec[2]) is MeshInstance3D:
			_status(studio, "%s requires both %s and %s" % [Layout.kind(model), spec[1], spec[2]])
			return
	var missing := not model.has_node("Humanoid")
	var humanoid: Node = studio._ensure_character_humanoid(model)
	var added := _bind_joints(studio, model)
	if not humanoid.has_node("Animator"):
		var animator := _child(humanoid, "Animator", "Animator")
		if not missing:
			added.append(animator)
	if missing:
		added.append(humanoid)
	bind_primary_part(studio, model)
	model.set_meta("bobux_character_ready", true)
	studio._refresh_explorer()
	_record(studio, added, "Adapt %s character" % Layout.kind(model))
	_status(studio, "%s links checked, %d missing objects restored" % [Layout.kind(model), added.size()])


static func insert_accessory(studio: Node) -> void:
	if studio._is_studio_editing_locked():
		return
	var model: Node3D = studio._get_selected_character_root()
	var head := model.get_node_or_null("Head") as MeshInstance3D if model != null else null
	if head == null or head.mesh == null:
		_status(studio, "Select a character with a Head first")
		return
	var accessory := _child(model, "Accessory", "Accessory", {"AttachmentPoint": "HatAttachment"}) as Node3D
	accessory.set_meta("Name", str(accessory.name))
	var height := head.mesh.get_aabb().size.y * head.scale.y
	var top := head.position + head.basis.orthonormalized() * Vector3.UP * height * 0.5
	var mount := head.get_node_or_null("HatAttachment") as Node3D
	if mount != null:
		top = model.to_local(mount.global_position)
	accessory.transform = Transform3D(head.basis.orthonormalized(), top)
	# ScaleTo bakes the logical factor into every existing piece. New pieces
	# need it too. Old rigs still inherit it from their parent: do not double it.
	var fit := 1.0
	if RigScale.owns(model) and not RigScale._legacy(studio, model):
		fit = clampf(RigScale.factor(studio, model), RigScale.MIN_FACTOR, RigScale.MAX_FACTOR)
	var handle := _part(studio, accessory, "Handle", Vector3.UP * 0.11 * fit, Vector3(1.38, 0.44, 1.38) * fit, Color("#203044"), false, 0.0, "Cylinder")
	var brim := _part(studio, accessory, "Brim", Vector3.DOWN * 0.08 * fit, Vector3(1.84, 0.10, 1.84) * fit, Color("#203044"), false, 0.0, "Cylinder")
	var band := _part(studio, accessory, "Band", Vector3.UP * 0.035 * fit, Vector3(1.405, 0.12, 1.405) * fit, Color("#34ACF4"), false, 0.0, "Cylinder")
	_attachment(handle, "HatAttachment", -handle.position)
	_joint_data(studio, _child(handle, "Weld", "AccessoryWeld"), head, handle, accessory.global_position)
	for piece in [brim, band]:
		_joint_data(studio, _child(piece, "Weld", "Weld"), handle, piece, piece.global_position)
	studio._refresh_explorer()
	studio._set_editor_selection([accessory])
	studio._show_properties_for_node(accessory)
	_record(studio, [accessory], "Insert hat accessory")
	_status(studio, "Added an editable hat with HatAttachment and AccessoryWeld")


static func _status(studio: Node, text: String) -> void:
	if is_instance_valid(studio.toolbar_status_label):
		studio.toolbar_status_label.text = text
