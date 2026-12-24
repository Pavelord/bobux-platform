extends RefCounted
## Pure, local avatar assets only. A map selects one of six names, not an
## arbitrary file or a serialized player. No controller ever enters the tree.
const KEY := "BobuxR6Limb"
const FACE := "res://assets/avatar/default_face.png"
const LIMBS := {
	"Torso": ["Torso", "torso"],
	"Head": ["Head", "head"],
	"Left Arm": ["LeftArmPivot/LeftArm", "left_arm"],
	"Right Arm": ["RightArmPivot/RightArm", "right_arm"],
	"Left Leg": ["LeftLegPivot/LeftLeg", "left_leg"],
	"Right Leg": ["RightLegPivot/RightLeg", "right_leg"],
}

# Local geometry is whitelisted by source. A segmented rig shares only the
# normalized mesh; each segment owns its dimensions, material and Motor6D.
const SEGMENTS := {
	"Torso": [["UpperTorso", 0.69, 1.0], ["LowerTorso", 0.31, 0.96]],
	"Left Arm": [["LeftUpperArm", 0.46, 1.0], ["LeftLowerArm", 0.36, 0.92], ["LeftHand", 0.18, 0.88]],
	"Right Arm": [["RightUpperArm", 0.46, 1.0], ["RightLowerArm", 0.36, 0.92], ["RightHand", 0.18, 0.88]],
	"Left Leg": [["LeftUpperLeg", 0.45, 1.0], ["LeftLowerLeg", 0.39, 0.95], ["LeftFoot", 0.16, 0.98]],
	"Right Leg": [["RightUpperLeg", 0.45, 1.0], ["RightLowerLeg", 0.39, 0.95], ["RightFoot", 0.16, 0.98]],
}

static func mesh_source(label: String) -> String:
	for limb in SEGMENTS:
		for piece in SEGMENTS[limb]:
			if piece[0] == label:
				return limb
	return label


static var _parts: Dictionary = {}
static var _face: ArrayMesh
static var _face_texture: Texture2D


static func parts() -> Dictionary:
	if not _parts.is_empty():
		return _parts
	# Load lazily: ordinary maps, the server and the importer do not need a
	# player scene when reading their primitive geometry.
	var scene := load("res://scenes/player/player.tscn") as PackedScene
	if scene == null:
		return {}
	var player := scene.instantiate()
	var visuals := player.get_node("Visuals")
	var meshes: Dictionary = {}
	for limb in LIMBS:
		var spec: Array = LIMBS[limb]
		var source := visuals.get_node(spec[0]) as MeshInstance3D
		meshes[limb] = source
		# These references normally get populated at _ready. Keep the template
		# off-tree instead of enabling camera, replication or account cosmetics.
		player.set(spec[1] + "_mesh", source)
	player.call("_load_custom_character")
	for limb in LIMBS:
		var source: MeshInstance3D = meshes[limb]
		var mesh: Mesh = source.mesh
		if limb == "Head" and mesh is BoxMesh:
			# A stripped export may not have the optional OBJ. Keep the curved
			# face aligned even then rather than silently spawning a cube.
			var fallback := CylinderMesh.new()
			fallback.top_radius = 0.6
			fallback.bottom_radius = 0.6
			fallback.height = 1.2
			mesh = fallback
		var size := mesh.get_aabb().size
		var pivot := source.get_parent() as Node3D
		var center := source.position if pivot == visuals else pivot.transform * source.position
		_parts[limb] = {
			"mesh": _normalized(mesh, size), "size": size, "position": center,
			"pivot": center if pivot == visuals else pivot.position,
			"color": player.get(LIMBS[limb][1] + "_color"),
		}
	# Use the same curved projection and the exact same foreground extraction
	# as the player. A flat square on a rounded head floats at the corners.
	_face = _normalized(player.call("_make_curved_avatar_face_mesh"), _parts.Head.size)
	_face_texture = player.call("_load_texture_from_any_path", FACE, true, true)
	player.free()
	return _parts


static func _normalized(source: Mesh, size: Vector3) -> ArrayMesh:
	# Studio's editable scale carries dimensions. Unit geometry keeps the
	# manipulator, saved transform, hit box and Luau Size in the same units.
	var result := ArrayMesh.new()
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in vertices.size():
		vertices[index] /= size
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if arrays[Mesh.ARRAY_NORMAL] != null:
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for index in normals.size():
			normals[index] = (normals[index] * size).normalized()
		arrays[Mesh.ARRAY_NORMAL] = normals
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func face_mesh() -> ArrayMesh:
	parts()
	return _face


static func face_texture() -> Texture2D:
	parts()
	return _face_texture


static func restore_part(part: MeshInstance3D, record: Dictionary) -> bool:
	var properties: Variant = record.get("roblox_properties")
	if not properties is Dictionary or not properties.has(KEY):
		return false
	var limb: Variant = properties[KEY]
	if not limb is String:
		return false
	if LIMBS.has(limb):
		var spec: Dictionary = parts().get(limb, {})
		if spec.is_empty():
			return false
		var material := part.get_active_material(0) if part.mesh != null else null
		part.mesh = spec.mesh
		if material != null:
			part.set_surface_override_material(0, material)
	elif limb not in ["HumanoidRootPart", "Handle", "Brim", "Band"]:
		return false
	part.set_meta("character_part", true)
	# Map readers stage parts in Workspace before they resolve the hierarchy.
	# Restore the public limb names and group only inside their actual Model.
	var on_enter := _restore_model.bind(part)
	if not part.tree_entered.is_connected(on_enter):
		part.tree_entered.connect(on_enter)
	if part.is_inside_tree():
		_restore_model(part)
	return true


static func _restore_model(part: MeshInstance3D) -> void:
	var model := part.get_parent()
	if model == null:
		return
	if model.get_meta("roblox_class", "") == "Model" and model.get_meta("roblox_properties", {}).get("BobuxRig", "") in ["R6", "R15"]:
		if not model.is_in_group("studio_character_models"):
			model.add_to_group("studio_character_models", true)
	elif model.get_meta("roblox_class", "") != "Accessory":
		return
	var public_name := str(part.get_meta("block_name", part.name))
	if mesh_source(public_name) not in LIMBS and public_name not in ["HumanoidRootPart", "Handle", "Brim", "Band"]:
		return
	if part.name != public_name and not model.has_node(public_name):
		part.name = public_name
