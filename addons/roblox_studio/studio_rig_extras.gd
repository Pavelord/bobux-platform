extends HBoxContainer
## A current Bobux outfit is not an inventory browser. Only snapshot the
## already equipped primitive geometry. Never instantiate a player, fetch a
## source or retain record names, references, scripts or account fields.
signal changed
const Fit := preload("res://addons/roblox_studio/studio_accessory_fit.gd")
const Clothing := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const Player := preload("res://scripts/player/player.gd")
const Mask := preload("res://scripts/player/avatar_decal_mask.gd")
const SOURCES := ["data", "model_data", "metadata", "asset_data", "asset", "model", "source", "payload", "record", "row"]
const BLOCKED := ["source_url", "source_file_url", "source_model_path", "canonical_source_model_path",
	"model_url", "mesh_url", "path", "texture", "texture_url", "script", "scripts", "script_source", "covers_head"]
const SHAPES := {"Block": "Box", "Box": "Box", "Sphere": "Sphere", "Cylinder": "Cylinder"}
const MAX_HATS := 8
var hats := CheckBox.new()
var badge := CheckBox.new()
var _state: Node
var _snapshot: Dictionary
var _custom_hats := false
var _badges := {}
var _extra_layer := {}


func configure() -> void:
	_state = get_node_or_null("/root/GameState")
	_snapshot = _equipped()
	hats.name = "MyHats"
	hats.text = "My hats (%d)" % _snapshot.plans.size()
	hats.disabled = _snapshot.plans.is_empty()
	hats.tooltip_text = "My Avatar includes equipped, local block hats. Turn this off to omit them. File-based and layered items are not imported."
	badge.name = "ChestBadge"
	badge.text = "Chest badge"
	badge.disabled = not _snapshot.badge
	badge.tooltip_text = "Opt in to a separate, editable Decal of the equipped Bobux emblem. Custom image paths are not loaded."
	add_child(hats)
	add_child(badge)
	hats.toggled.connect(func(_on: bool):
		_custom_hats = true
		changed.emit())
	badge.toggled.connect(func(_on: bool): changed.emit())


func use_equipped() -> void:
	if not _custom_hats and not hats.disabled: hats.set_pressed_no_signal(true)


func unchanged(quick: bool) -> bool:
	if not quick and not hats.button_pressed and not badge.button_pressed: return true
	return _snapshot == _equipped() and (not badge.button_pressed or not _extra_layer.is_empty())


func summary() -> String:
	var omitted: int = _snapshot.skipped
	return ("%d unsupported item(s) omitted." % omitted) if omitted else "Local block hats only. No 3D skins."


func _equipped() -> Dictionary:
	var result := {"plans": [], "skipped": 0, "badge": false}
	if not is_instance_valid(_state): return result
	var path: Variant = _state.get("avatar_chest_badge_texture_path")
	result.badge = path is String and path == Player.DEFAULT_CHEST_BADGE_TEXTURE_PATH
	if path is String and not path.is_empty() and not result.badge: result.skipped += 1
	var items: Variant = _state.get("avatar_equipped_items")
	if not items is Array: return result
	# Bound work independently of list size. Real clothing is resolved by
	# the local template controls, never an arbitrary item payload.
	for i in mini(items.size(), 32):
		var item: Variant = items[i]
		if item is Dictionary and item.get("item_kind", item.get("category", "")) in ["shirt", "pants"]: continue
		var plan := _hat(item) if item is Dictionary and result.plans.size() < MAX_HATS else {}
		if plan.is_empty(): result.skipped += 1
		else: result.plans.append(plan)
	result.skipped += maxi(0, items.size() - 32)
	return result


static func _safe(row: Dictionary) -> bool:
	for key in BLOCKED:
		if row.get(key): return false
	if row.has("visible") and (not row.visible is bool or not row.visible): return false
	for key in ["transparency", "Transparency"]:
		if row.has(key) and (not (row[key] is int or row[key] is float) or row[key] != 0): return false
	return not row.has("owned") or (row.owned is bool and row.owned)


static func _vector(raw: Variant) -> Vector3:
	if not raw is Array or raw.size() != 3: return Vector3.INF
	for n in raw:
		if not (n is int or n is float) or not is_finite(n) or absf(n) > 3600: return Vector3.INF
	return Vector3(raw[0], raw[1], raw[2])


static func _pose(row: Dictionary) -> Transform3D:
	var pos := _vector(row.get("position", row.get("pos", row.get("translation", [0, 0, 0]))))
	var euler := _vector(row.get("rotation_degrees", row.get("rotation", row.get("rotation_deg", [0, 0, 0]))))
	var dims := _vector(row.get("scale", row.get("size", [1, 1, 1])))
	if pos.length() > 64 or not euler.is_finite() or dims.length() > 64 or dims[dims.min_axis_index()] < .001:
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	return Transform3D(Basis.from_euler(euler * (PI / 180.0)).scaled_local(dims), pos)


static func _rgb(row: Dictionary) -> Color:
	var v: Variant = row.get("color", row.get("Color", row.get("Color3")))
	if v is String and v.length() <= 9:
		var hex: String = v.trim_prefix("#")
		if hex.length() in [6, 8] and Color.html_is_valid(hex): return Color.html(hex)
	if v is Array and v.size() in [3, 4]:
		var rgb := _vector(v.slice(0, 3))
		if rgb[rgb.min_axis_index()] < 0 or rgb[rgb.max_axis_index()] > 255: return Color.TRANSPARENT
		var bytes := rgb[rgb.max_axis_index()] > 1.0
		if bytes: rgb /= 255.0
		if v.size() == 4 and (not (v[3] is int or v[3] is float) or (v[3] != 1 and not (bytes and v[3] == 255))):
			return Color.TRANSPARENT
		return Color(rgb.x, rgb.y, rgb.z)
	return Color.TRANSPARENT


static func _hat(item: Dictionary) -> Dictionary:
	# Support the canonical local lobby model and its metadata wrappers.
	# Refuse ambiguous source trees, JSON strings, malformed or external
	# geometry. Do not invent a placeholder for a missing part.
	var queue: Array[Dictionary] = [item]
	var rows: Array = []
	var root_pose := {}
	var anchor := ""
	var model := false
	var i := 0
	while i < queue.size():
		var data := queue[i]
		i += 1
		if not _safe(data) or data.get("attachment_slot", "Head") != "Head": return {}
		if data.get("category", "") in ["shirt", "pants", "tshirt"]: return {}
		if data.get("item_kind", data.get("category", "")) == "model": model = true
		if data.has("attachment_anchor"):
			if data.attachment_anchor != "head_top": return {}
			anchor = "head_top"
		if data.has("attachment_transform"):
			if not data.attachment_transform is Dictionary or not _safe(data.attachment_transform): return {}
			if root_pose.is_empty(): root_pose = data.attachment_transform
		elif data.has("position") or data.has("rotation_degrees") or data.has("scale"):
			return {}
		if data.has("parts"):
			if not data.parts is Array or data.parts.size() > Fit.MAX_PARTS: return {}
			if rows.is_empty(): rows = data.parts
		for key in SOURCES:
			if not data.has(key): continue
			if queue.size() >= 12 or not data[key] is Dictionary: return {}
			queue.append(data[key])
	if not model or rows.is_empty(): return {}
	var base := _pose(root_pose)
	if not base.is_finite(): return {}
	# The player uses Godot axes directly. The normal anchor sits 0.6
	# above center, whereas head_top overrides position at the true AABB.
	var head: Dictionary = Fit.Factory.Geometry.parts().get("Head", {})
	if head.is_empty(): return {}
	if anchor == "head_top": base.origin = Vector3.UP * .025
	else: base.origin.y += .6 - head.size.y * .5
	var pieces: Array[Dictionary] = []
	for part in rows:
		if not part is Dictionary or not _safe(part): return {}
		var shape: Variant = part.get("kind", part.get("shape"))
		if not shape is String or not SHAPES.has(shape): return {}
		var pose := _pose(part)
		var color := _rgb(part)
		if not pose.is_finite() or color.a != 1.0: return {}
		pieces.append({"shape": SHAPES[shape], "pose": base * pose, "color": color})
	var fit := Fit.adjusted({"pieces": pieces}, "Hat", Vector3.ZERO, Vector3.ZERO, 1.0)
	if not fit.get("fits", false): return {}
	return {"pieces": pieces, "poses": fit.poses, "bounds": fit.bounds}


func _badge(kind: String) -> Dictionary:
	if _badges.has(kind): return _badges[kind]
	# Fixed built-in only. Match player.gd's edge cleanup and 0.38-square
	# badge at (+.46, +.32) on a 2x2 torso. The upper R15 segment contains
	# that entire window. The badge stays independent of the shirt beneath.
	const PATH := Player.DEFAULT_CHEST_BADGE_TEXTURE_PATH
	if not ResourceLoader.exists(PATH): return {}
	var art := load(PATH) as Texture2D
	if art == null: return {}
	var image := art.get_image()
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK): return {}
	image.convert(Image.FORMAT_RGBA8)
	var longest := maxi(image.get_width(), image.get_height())
	if longest > Player.AVATAR_DECAL_PREPROCESS_MAX_SIDE:
		var ratio := float(Player.AVATAR_DECAL_PREPROCESS_MAX_SIDE) / longest
		image.resize(maxi(1, roundi(image.get_width() * ratio)), maxi(1, roundi(image.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
	Mask.remove_edge_background(image)
	image = Mask.crop_visible(image)
	if image.get_used_rect().size == Vector2i.ZERO: return {}
	const WIDTH := 512
	var height := roundi(WIDTH * float(Clothing.Geometry.SEGMENTS.Torso[0][1])) if kind == "R15" else WIDTH
	var canvas := Image.create_empty(WIDTH, height, false, Image.FORMAT_RGBA8)
	canvas.fill(Color.TRANSPARENT)
	var edge := roundi(.19 * WIDTH)
	image.resize(edge, edge, Image.INTERPOLATE_LANCZOS)
	canvas.blit_rect(image, Rect2i(0, 0, edge, edge), Vector2i(roundi(.635 * WIDTH), roundi(.245 * WIDTH)))
	_badges[kind] = {"part": "UpperTorso" if kind == "R15" else "Torso", "name": "BobuxBadge", "face": 5, "image": canvas}
	return _badges[kind]


func layers(panels: Array[Dictionary]) -> Array[Dictionary]:
	var all := panels.duplicate()
	if not _extra_layer.is_empty(): all.append(_extra_layer)
	return all


func show_outfit(host: Node, preview: Node, kind: String, panels: Array[Dictionary]) -> void:
	_extra_layer = _badge(kind) if badge.button_pressed else {}
	Clothing.show(preview, layers(panels))
	if not _extra_layer.is_empty():
		var decal := preview._meshes[_extra_layer.part].get_node("BobuxBadge") as MeshInstance3D
		decal.material_override.render_priority = 8
	var head: MeshInstance3D = preview._meshes.Head
	for child in head.get_children():
		if child.has_meta("outfit_hat"): child.free()
	var camera := preview._screen.get_camera_3d() as Camera3D
	var half := 3.625
	if hats.button_pressed:
		var start := Transform3D(Basis.IDENTITY, Vector3.UP * head.scale.y * .5)
		var local := Transform3D(Basis.from_scale(Vector3.ONE / head.scale), Vector3.ZERO) * start
		for plan: Dictionary in _snapshot.plans:
			for piece: Dictionary in plan.pieces:
				var copy := MeshInstance3D.new()
				copy.set_meta("outfit_hat", true)
				copy.mesh = host._create_mesh_for_shape(piece.shape)
				copy.transform = local * piece.pose
				var material := StandardMaterial3D.new()
				material.albedo_color = piece.color
				copy.material_override = material
				head.add_child(copy)
			half = maxf(half, head.position.y + head.scale.y * .5 + plan.bounds.end.y + .6)
	if camera != null: camera.size = half * 2.0
	preview._screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func attach(host: Node, rig: Node3D, panels: Array[Dictionary]) -> void:
	Clothing.attach(host, rig, layers(panels))
	if not _extra_layer.is_empty():
		rig.get_node(NodePath(_extra_layer.part + "/BobuxBadge")).write_face_property("ZIndex", 8)
	if not hats.button_pressed: return
	var pin := rig.get_node("Head/HatAttachment") as Node3D
	var frame := Transform3D(Basis.IDENTITY, rig.to_local(pin.global_position))
	var state := {"frame": frame, "slot": "Hat", "factor": 1.0}
	for plan: Dictionary in _snapshot.plans:
		Fit._attach_copy(host, rig, state, plan.pieces, plan.poses)