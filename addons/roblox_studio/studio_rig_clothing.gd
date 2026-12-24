extends RefCounted
## A Bobux classic template is a flat atlas, not layered 3D clothing. Only
## used panels become ordinary editable Decals. No profile paths or account
## metadata enter the Model, the manifest or the gameplay interpreter.
const Geometry := preload("res://addons/roblox_runtime/bobux_r6_geometry.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Images := preload("res://addons/roblox_studio/studio_image_file.gd")
const Model := preload("res://addons/roblox_studio/roblox_data_model.gd")
const Player := preload("res://scripts/player/player.gd")
const LAYER_KEY := "BobuxClassicPanel"
# NormalId order: +X, top, back, -X, bottom, front. Keep the same arm
# handedness and swapped pants chart as the in-game player, including caps.
const CHARTS := {
	"Torso": [
		Player.AVATAR_TEMPLATE_TORSO_LEFT_SIDE_REGION, Player.AVATAR_TEMPLATE_TORSO_UP_REGION,
		Player.AVATAR_TEMPLATE_TORSO_BACK_REGION, Player.AVATAR_TEMPLATE_TORSO_RIGHT_SIDE_REGION,
		Player.AVATAR_TEMPLATE_TORSO_DOWN_REGION, Player.AVATAR_TEMPLATE_TORSO_FRONT_REGION,
	],
	"Left Arm": [
		Player.AVATAR_TEMPLATE_LEFT_ARM_OUTER_REGION, Player.AVATAR_TEMPLATE_LEFT_ARM_UP_REGION,
		Player.AVATAR_TEMPLATE_LEFT_ARM_BACK_REGION, Player.AVATAR_TEMPLATE_LEFT_ARM_INNER_REGION,
		Player.AVATAR_TEMPLATE_LEFT_ARM_DOWN_REGION, Player.AVATAR_TEMPLATE_LEFT_ARM_FRONT_REGION,
	],
	"Right Arm": [
		Player.AVATAR_TEMPLATE_RIGHT_ARM_INNER_REGION, Player.AVATAR_TEMPLATE_RIGHT_ARM_UP_REGION,
		Player.AVATAR_TEMPLATE_RIGHT_ARM_BACK_REGION, Player.AVATAR_TEMPLATE_RIGHT_ARM_OUTER_REGION,
		Player.AVATAR_TEMPLATE_RIGHT_ARM_DOWN_REGION, Player.AVATAR_TEMPLATE_RIGHT_ARM_FRONT_REGION,
	],
	"Left Leg": [
		Player.AVATAR_TEMPLATE_RIGHT_LEG_OUTER_REGION, Player.AVATAR_TEMPLATE_RIGHT_LEG_UP_REGION,
		Player.AVATAR_TEMPLATE_RIGHT_LEG_BACK_REGION, Player.AVATAR_TEMPLATE_RIGHT_LEG_INNER_REGION,
		Player.AVATAR_TEMPLATE_RIGHT_LEG_DOWN_REGION, Player.AVATAR_TEMPLATE_RIGHT_LEG_FRONT_REGION,
	],
	"Right Leg": [
		Player.AVATAR_TEMPLATE_LEFT_LEG_INNER_REGION, Player.AVATAR_TEMPLATE_LEFT_LEG_UP_REGION,
		Player.AVATAR_TEMPLATE_LEFT_LEG_BACK_REGION, Player.AVATAR_TEMPLATE_LEFT_LEG_OUTER_REGION,
		Player.AVATAR_TEMPLATE_LEFT_LEG_DOWN_REGION, Player.AVATAR_TEMPLATE_LEFT_LEG_FRONT_REGION,
	],
}


static func _crop(atlas: Image, region: Rect2, from: float, to: float) -> Image:
	var size := Vector2(atlas.get_size())
	var bleed := Vector2i.ONE * Player.AVATAR_TEMPLATE_REGION_BLEED_PX
	var origin := Vector2i((size * region.position).round()) - bleed
	var extent := Vector2i((size * region.size).round()) + bleed * 2
	var top := roundi(from * extent.y)
	var height := roundi(to * extent.y) - top
	return atlas.get_region(Rect2i(origin.x, origin.y + top, extent.x, height))


static func panels(rig_kind: String, garments: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for limb in CHARTS:
		var kind := "pants" if limb.ends_with(" Leg") or (limb == "Torso" and not garments.has("shirt")) else "shirt"
		if not garments.has(kind): continue
		var atlas: Image = garments[kind].image
		var slices: Array = Geometry.SEGMENTS[limb] if rig_kind == "R15" else [[limb, 1.0]]
		var start := 0.0
		for index in slices.size():
			var piece: Array = slices[index]
			var end := start + float(piece[1])
			for face in 6:
				# Interior elbow, wrist, knee and ankle caps aren't in the atlas.
				if (face == 1 and index != 0) or (face == 4 and index + 1 != slices.size()): continue
				var cap := face == 1 or face == 4
				var patch := _crop(atlas, CHARTS[limb][face], 0.0 if cap else start, 1.0 if cap else end)
				if patch.get_used_rect().size == Vector2i.ZERO: continue
				result.append({"part": piece[0], "name": "Classic" + kind.capitalize() + Face.FACE_NAMES[face],
						"face": face, "image": patch})
			start = end
	return result


static func show(preview: Node, pieces: Array[Dictionary]) -> void:
	if not is_instance_valid(preview._screen): return
	for mesh in preview._meshes.values():
		for child in mesh.get_children():
			if child.has_meta("rig_clothing_preview"): child.free()
	for piece in pieces:
		var part: MeshInstance3D = preview._meshes[piece.part]
		var face: int = piece.face
		var patch := MeshInstance3D.new()
		patch.name = piece.name
		patch.set_meta("rig_clothing_preview", true)
		var bounds := part.mesh.get_aabb()
		var axis := 0 if face in [0, 3] else 1 if face in [1, 4] else 2
		var surface := QuadMesh.new()
		surface.size = Face.face_dimensions(face, bounds.size)
		patch.mesh = surface
		patch.rotation = Face.ROTATIONS[face]
		patch.position = bounds.get_center() + Face.NORMALS[face] * (bounds.size[axis] * 0.5 + 0.002 / part.scale[axis])
		var material := StandardMaterial3D.new()
		material.albedo_texture = ImageTexture.create_from_image(piece.image)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		patch.material_override = material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(patch)
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


static func cache(pieces: Array[Dictionary]) -> bool:
	# Stage assets BEFORE adding the rig. A cache failure can't leave half an
	# outfit in Workspace, and preview/cancel never writes a single texture.
	for piece in pieces:
		var encoded: PackedByteArray = piece.image.save_png_to_buffer()
		var path := Images.cache({"bytes": encoded, "ext": "png"})
		if path.is_empty(): return false
		piece["texture"] = path
	return true


# A display name is never proof of ownership. Match a saved tag to this
# exact layer and its unmodified local image on the original part/face.
static func _tag(layer: Face, limb: String) -> String:
	var leaf := Images.marker(str(layer.face_property("Texture")))
	var ref := str(layer.get_meta("roblox_ref", ""))
	if leaf.is_empty() or ref.is_empty(): return ""
	return "v1|%s|%s|%s|%s|%s" % [ref, limb, layer.get_meta("Name", ""), layer.face_property("Face"), leaf]


static func garment(layer: Node, limb: String) -> String:
	if not layer is Face or layer.get_script() != Face or layer.get_meta("roblox_class", "") != "Decal": return ""
	var props: Variant = layer.get_meta("roblox_properties", {})
	if not props is Dictionary or not props.get(LAYER_KEY) is String or props[LAYER_KEY].is_empty() \
			or props[LAYER_KEY] != _tag(layer, limb) or str(layer.name) != str(layer.get_meta("Name", "")): return ""
	if str(layer.name).begins_with("ClassicPants"): return "pants"
	if str(layer.name).begins_with("ClassicShirt"): return "shirt"
	return ""


static func make_layer(host: Node, piece: Dictionary) -> Face:
	var layer := Model.create_instance("Decal", piece.name) as Face
	layer.set_meta("Name", piece.name)
	layer.write_face_property("Texture", piece.texture)
	layer.write_face_property("Face", piece.face)
	layer.add_to_group("studio_runtime_objects")
	host.data_model._ensure_node_ref(layer)
	if str(piece.name).begins_with("Classic"):
		# A normal user Decal (default ZIndex = 1) stays above clothing.
		layer.write_face_property("ZIndex", 0)
		var props: Dictionary = layer.get_meta("roblox_properties")
		props[LAYER_KEY] = _tag(layer, piece.part)
	return layer


static func attach(host: Node, model: Node3D, pieces: Array[Dictionary]) -> void:
	for piece in pieces:
		var part := model.get_node(NodePath(piece.part)) as MeshInstance3D
		part.add_child(make_layer(host, piece), true)