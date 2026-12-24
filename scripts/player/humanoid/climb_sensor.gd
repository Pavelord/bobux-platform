extends RefCounted
class_name ClimbSensor

const Contact = preload("res://addons/roblox_runtime/roblox_touch_contacts.gd")
const JUMP_RELEASE := &"_bobux_climb_jump_release"
# Geometry tolerances below are engineering bounds in avatar units, not
# inferred engine constants. The fixtures cover two different rung pitches.
static var _rung_volume := BoxShape3D.new()


# Called only for an actual jump off a ladder, before clearing the grip.
# A ground jump toward a ladder is still eligible to catch it on ascent.
static func release_for_jump(body: CharacterBody3D, normal: Vector3) -> void:
	body.set_meta(JUMP_RELEASE, {
		"frame": Engine.get_physics_frames(),
		"origin": body.global_position,
		"normal": normal,
	})


static func _returning_from_jump(body: CharacterBody3D, direction: Vector3) -> bool:
	# Holding into the same face must not cancel Jumping/Freefall at the
	# apex. Allow a deliberate re-grab on release/reversal, a new jump,
	# or once descending through the launch height. No wall-clock timer.
	var launch: Dictionary = body.get_meta(JUMP_RELEASE)
	if body.get("_humanoid_jump_physics_frame") != launch.frame or body.call("get_runtime_humanoid_state") not in [3, 5]:
		return false
	var offset := body.global_position - Vector3(launch.origin)
	return offset.y > 0.0 and direction.dot(-Vector3(launch.normal)) > 0.08 \
		and Vector2(offset.x, offset.z).length() <= float(body.get("world_stud_scale"))


static func probe(body: CharacterBody3D, direction: Vector3, config: HumanoidConfig) -> Dictionary:
	var flat_direction := Vector3(direction.x, 0.0, direction.z).normalized()
	if body.has_meta(JUMP_RELEASE):
		if _returning_from_jump(body, flat_direction):
			return {}
		body.remove_meta(JUMP_RELEASE)
	if flat_direction.is_zero_approx() or body.get_world_3d() == null:
		return {}
	var active := bool(body.get("_climbing_active"))
	var scale_: float = body.get("world_stud_scale")
	var root_height := float(body.get_meta("roblox_hrp_height_above_body_origin", config.float_value("Trace.HRPHeightAboveBodyOrigin"))) * scale_
	# Probe the chest's width and height. A single centre ray can pass through
	# a truss opening, dropping Climbing every time the next rung goes past.
	var side := flat_direction.cross(Vector3.UP)
	# Search from the torso's outer face. R6 is wider than it is deep;
	# measuring one stud from its centre made the two wide sides unreachable.
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	var support := 0.0
	if torso != null and torso.shape is BoxShape3D:
		var half: Vector3 = torso.shape.size * 0.5
		support = absf(flat_direction.dot(torso.global_basis.x)) * half.x + absf(flat_direction.dot(torso.global_basis.z)) * half.z
	var reach := config.float_value("ClimbSensor.SearchDistance") * scale_ + support
	for height in [0.0, -0.65, 0.65]:
		for lateral in [0.0, -0.6, 0.6]:
			var start: Vector3 = body.global_position + Vector3.UP * (root_height + height * scale_) + side * lateral * scale_
			var hit := _ray(body, start, start + flat_direction * reach)
			if not hit.is_empty():
				return hit if active or _faces_surface(body, hit.normal) else {}
	# Ordinary Parts need actual contact. Do not use the wider TrussPart
	# search distance to pull an avatar across a gap into nearby shelves.
	if support <= 0.0 or root_height <= 0.0:
		return {}
	var previous: Variant = body.get("_climb_surface") if active else null
	var grip := _parts_ladder(body, flat_direction, root_height, support, previous if is_instance_valid(previous) else null)
	if not active and not grip.is_empty() and not _faces_surface(body, grip.normal):
		return {}
	return grip


static func _faces_surface(body: CharacterBody3D, normal: Vector3) -> bool:
	var humanoid := body.get_node_or_null("Humanoid")
	if humanoid == null or bool(humanoid.get_meta("AutoRotate", true)):
		return true
	# HRP.CFrame.LookVector maps to Godot +Z. A skin's local animation
	# or camera yaw is not an authored root pose. Only cardinal inputs
	# are measured; the intermediate cone is an engineering tolerance.
	var root: Transform3D = body.call("get_lua_root_cframe") if body.has_method("get_lua_root_cframe") else body.global_transform
	var facing := root.basis.z.slide(Vector3.UP).normalized()
	return facing.dot(-normal.slide(Vector3.UP).normalized()) > 0.5


static func _parts_ladder(body: CharacterBody3D, forward: Vector3, root_height: float, support: float, previous: Node) -> Dictionary:
	# A narrow column finds thin rungs even when every horizontal chest
	# ray would pass through an opening. Resolve shapes, not body ids: a
	# single static collider can represent an entire imported construction.
	var unit := root_height / 3.0
	var reach := support + 0.12 * unit
	var sole := body.global_position.y + ClimbController.sole_height(body)
	var height := root_height + unit
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _rung_volume
	query.collision_mask = body.collision_mask
	query.exclude = [body.get_rid()]
	var center := body.global_position + forward * reach * 0.5
	center.y = sole + height * 0.5 + 0.04 * unit
	var basis := Basis(forward.cross(Vector3.UP), Vector3.UP, -forward)
	query.transform = Transform3D(basis.scaled_local(Vector3(unit * 0.08, height, reach)), center)
	var space := body.get_world_3d().direct_space_state
	var rungs: Array[Dictionary] = []
	var grip := {}
	for contact in space.intersect_shape(query, 16):
		var face := _rung_face(body, contact, forward, reach, sole, unit)
		if face.is_empty():
			continue
		# Keep only the exact last rung above the sole when going over
		# the lip. A single low block cannot initiate a climb.
		if face.truss_part == previous:
			grip = face
		rungs.append(face)
	for upper in rungs:
		if upper.top < sole + root_height - unit or (not grip.is_empty() and upper.top <= grip.top):
			continue
		for lower in rungs:
			var gap := float(upper.bottom) - float(lower.top)
			if lower.truss_part == upper.truss_part or gap < 0.12 * unit or gap > 1.5 * unit:
				continue
			if Vector3(upper.normal).dot(lower.normal) < 0.995:
				continue
			if absf((Vector3(upper.position) - Vector3(lower.position)).dot(upper.normal)) > 0.08 * unit:
				continue
			# A facade of touching slabs must not qualify via nonadjacent
			# hits. Require actual air just inside their common front plane.
			var inside := Vector3(upper.position) - Vector3(upper.normal) * 0.04 * unit
			inside.y = float(lower.top) + 0.02 * unit
			var end := inside + Vector3.UP * (gap - 0.04 * unit)
			var clear := PhysicsRayQueryParameters3D.create(inside, end, body.collision_mask, [body.get_rid()])
			clear.hit_from_inside = true
			if space.intersect_ray(clear).is_empty():
				grip = upper
				break
	return grip


static func _rung_face(body: CharacterBody3D, contact: Dictionary, forward: Vector3, reach: float, sole: float, unit: float) -> Dictionary:
	var collider := contact.collider as CollisionObject3D
	if not (collider is StaticBody3D or (collider is RigidBody3D and collider.freeze)):
		return {}
	var index := int(contact.shape)
	var part := Contact.part_for_collider(collider, index)
	# Old locally authored maps keep a unit StaticBody on a scaled
	# visual (shape_type=Box) without a roblox_class or visual id.
	if part == null and collider.get_parent() is MeshInstance3D:
		part = collider.get_parent()
	if not is_instance_valid(part):
		return {}
	var kind := str(part.get_meta("roblox_class", ""))
	if kind != "Part" and (not kind.is_empty() or str(part.get_meta("shape_type", "")) != "Box"):
		return {}
	var owner := collider.shape_find_owner(index)
	if collider.shape_owner_get_shape_count(owner) != 1:
		return {}
	var box := collider.shape_owner_get_shape(owner, 0) as BoxShape3D
	if box == null:
		return {}
	var pose := collider.global_transform * collider.shape_owner_get_transform(owner)
	var size := pose.basis.get_scale().abs() * box.size
	if absf(pose.basis.y.normalized().y) < 0.999 or size.y > 1.1 * unit:
		return {}
	var top := pose.origin.y + size.y * 0.5
	if top <= sole + 0.06 * unit:
		return {}
	var start := body.global_position
	start.y = pose.origin.y
	var ray := PhysicsRayQueryParameters3D.create(start, start + forward * reach, body.collision_mask, [body.get_rid()])
	ray.hit_from_inside = true
	var face := body.get_world_3d().direct_space_state.intersect_ray(ray)
	if face.is_empty() or face.collider != collider or face.shape != index:
		return {}
	var normal: Vector3 = face.normal
	if normal.dot(-forward) < 0.65:
		return {}
	var lateral := normal.cross(Vector3.UP)
	var width := absf(lateral.dot(pose.basis.x)) * box.size.x + absf(lateral.dot(pose.basis.z)) * box.size.z
	var depth := absf(normal.dot(pose.basis.x)) * box.size.x + absf(normal.dot(pose.basis.z)) * box.size.z
	if width < unit or width < depth:
		return {}
	face["truss_part"] = part
	face["bottom"] = top - size.y
	face["top"] = top
	return face


# Retain a truss that the character is already climbing after the chest
# clears the lip. Do not let a foot ray start a new climb into an ordinary wall.
static func below_chest(body: CharacterBody3D, direction: Vector3, truss: Node, config: HumanoidConfig) -> Dictionary:
	if not is_instance_valid(truss) or body.get_world_3d() == null:
		return {}
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	if flat.is_zero_approx():
		return {}
	var scale_: float = body.get("world_stud_scale")
	var side := flat.cross(Vector3.UP)
	var torso := body.get_node_or_null("CollisionTorso") as CollisionShape3D
	var support := 0.0
	if torso != null and torso.shape is BoxShape3D:
		var half: Vector3 = torso.shape.size * 0.5
		support = absf(flat.dot(torso.global_basis.x)) * half.x + absf(flat.dot(torso.global_basis.z)) * half.z
	var reach := config.float_value("ClimbSensor.SearchDistance") * scale_ + support
	var sole := ClimbController.sole_height(body)
	for height in [0.03, 0.40, 1.20]:
		for lateral in [0.0, -0.6, 0.6]:
			var start := body.global_position + Vector3.UP * (sole + float(height) * scale_) + side * float(lateral) * scale_
			var hit := _ray(body, start, start + flat * reach)
			if not hit.is_empty() and hit.get("truss_part") == truss:
				return hit
	return {}


static func _ray(body: CharacterBody3D, start: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, body.collision_mask, [body.get_rid()])
	query.collide_with_bodies = true
	query.collide_with_areas = true
	# A rail can already overlap the chest sensor while climbing a seam.
	query.hit_from_inside = true
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Variant = hit.get("collider")
	var part: Variant = collider
	if is_instance_valid(collider) and collider is Node:
		var shape_parts: Dictionary = collider.get_meta("_bobux_shape_parts", {})
		var part_id := int(shape_parts.get(int(hit.get("shape", -1)), 0))
		if part_id != 0:
			part = instance_from_id(part_id)
		elif collider.has_meta("bobux_visual_instance_id"):
			part = instance_from_id(int(collider.get_meta("bobux_visual_instance_id")))
	if not is_truss(part):
		return {}
	hit["truss_part"] = part
	if Vector3(hit.get("normal", Vector3.ZERO)).length_squared() < 0.00001:
		hit["normal"] = (start - end).normalized()
	return hit


static func is_truss(value: Variant) -> bool:
	var cursor := value as Node if value is Node else null
	while cursor != null:
		if str(cursor.get_meta("roblox_class", "")) == "TrussPart" or str(cursor.get_meta("shape_type", "")) == "Truss":
			return true
		cursor = cursor.get_parent()
	return false
