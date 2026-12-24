extends RefCounted
## Conservative Studio -> Develop conversion. This route is not a scene
## exporter: if the selection cannot be represented, leave it untouched.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Deferred := preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const Wire := preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const DRAFT_PIVOT := "bobux_draft_model_pivot_v1"
const MAX_PARTS := 4096

const ERROR := "Только непрозрачный Plastic: блок, шар или цилиндр. Скрипты, вложенные модели, материалы и особые свойства не поддерживаются."

static func capture(host: Node) -> Dictionary:
	if not is_instance_valid(host) or host._is_studio_editing_locked(false) or host.is_restoring_history or host.studio_playtest_active:
		return {"error": "Завершите тестирование или текущую операцию."}
	if host.explorer_selection_pending: host._apply_explorer_selection()
	var roots := TreeEdit.roots(host.editor_selection.get_nodes())
	if roots.is_empty(): return {"error": "Выберите детали или одну простую модель в Explorer."}
	var nodes: Array[Node] = []
	var title := "Model"
	var authored: Variant = null
	if roots.size() == 1 and roots[0].get_meta("roblox_class", "") == "Model":
		var model := roots[0] as Node3D
		if not _safe_node(host, model): return {"error": ERROR}
		title = str(model.get_meta("block_name", model.name))
		if model.get_meta(Wire.AUTHORED, false) == true:
			var props: Dictionary = model.get_meta("roblox_properties", {})
			var local: Variant = model.get_meta(Wire.LOCAL, null)
			if props.get("PrimaryPart", "") not in ["", null] or not Wire.valid(local): return {"error": ERROR}
			authored = model.global_transform * local
			if not Wire.valid(authored): return {"error": ERROR}
		if model.get_child_count() > MAX_PARTS: return {"error": "Выберите до %d деталей." % MAX_PARTS}
		nodes = model.get_children()
	else:
		nodes = roots
	if nodes.is_empty() or nodes.size() > MAX_PARTS: return {"error": "Нужно от 1 до %d деталей." % MAX_PARTS}
	var parts: Array[Dictionary] = []
	var names := {}
	# Only the caller holds this transient key. A similarly shaped object
	# (or a whole translated selection) cannot satisfy a stale save form.
	var session_key: Array = []
	var center := Vector3.ZERO
	for child in nodes:
		var mesh := child as MeshInstance3D
		if not _safe_node(host, mesh) or not _plain(mesh): return {"error": ERROR}
		var part := _record(host, mesh)
		if part.is_empty(): return {"error": "Недопустимый размер, отражение или перекос детали."}
		if names.has(part.name):
			return {"error": "Дайте деталям разные имена перед сохранением."}
		names[part.name] = true
		session_key.append([mesh.get_instance_id(), mesh.global_transform])
		center += mesh.global_position
		parts.append(part)
	# Keep every relative transform. The drop location is chosen by Studio
	# on insertion, not inherited from the source place's world coordinates.
	center /= float(parts.size())
	for i in nodes.size():
		var point := (nodes[i] as Node3D).global_position - center
		parts[i]["position"] = [point.x, point.y, point.z]
	if parts.size() == 1: title = str(parts[0].name)
	var record := {"name": title, "schema": "bobux_model_asset_v2", "parts": parts, "source_model_loaded": false,
		"source_format": "bobux.studio.primitive.v1", "_selection_session": session_key}
	if authored is Transform3D:
		authored.origin -= center
		record[DRAFT_PIVOT] = Codec.encode(authored)
	return record

static func _safe_node(host: Node, node: Node3D) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or not node.is_visible_in_tree() or node.is_queued_for_deletion(): return false
	if not is_instance_valid(host.placement_parent) or not host.placement_parent.is_ancestor_of(node): return false
	if node.get_script() != null or node.is_in_group("bobux_scripts") or node.has_meta(Deferred.STORE_KEY): return false
	if node.get_meta("locked", false) or node.get_meta("Locked", false): return false
	if node.has_meta("roblox_properties") and not node.get_meta("roblox_properties") is Dictionary: return false
	for key in node.get_meta_list():
		if str(key).begins_with("attribute_") or str(key).begins_with("bobux_physics_"): return false
	for key in ["roblox_mesh_applied", "roblox_mesh_id", "roblox_texture_id", "roblox_texture_asset_file",
			"roblox_mesh_exact_asset", "roblox_mesh_json_asset", "roblox_proxy_geometry", "roblox_mesh_deferred",
			"bobux_mesh_resource_asset", "source_asset_path"]:
		if node.has_meta(key): return false
	for key in ["roblox_tags", "roblox_special_mesh", "bobux_ai_effects", "bobux_ai_interaction"]:
		if node.has_meta(key) and not _empty(node.get_meta(key)): return false
	var props: Dictionary = Deferred.read_on_node(node)
	for key in props:
		match str(key):
			"Name", "Anchored", "CanCollide", "Color", "Size", "Position", "CFrame", "Orientation", "Shape": pass
			"Locked":
				if props[key]: return false
			"Tags", "Attributes":
				if not _empty(props[key]): return false
			_: return false
	return true

static func _empty(value: Variant) -> bool:
	return (value is Array or value is Dictionary or value is PackedStringArray) and value.is_empty()

static func _plain(part: MeshInstance3D) -> bool:
	if not part.is_in_group("studio_parts") or part.get_meta("roblox_class", "") != "Part": return false
	if part.get_meta("material_type", "") != "Plastic" or part.get_meta("deals_damage", false) or part.get_meta("is_spawn", false): return false
	if not is_zero_approx(float(part.get_meta("transparency", 0))) or not is_zero_approx(part.transparency): return false
	if part.material_overlay != null or part.mesh == null or part.mesh.get_surface_count() != 1: return false
	var material := part.get_active_material(0) as StandardMaterial3D
	if material == null or material.albedo_texture != null or material.emission_enabled or material.normal_enabled: return false
	if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or not is_equal_approx(material.albedo_color.a, 1.0): return false
	match str(part.get_meta("shape_type", "")):
		"Box":
			if not part.mesh is BoxMesh: return false
		"Sphere":
			if not part.mesh is SphereMesh or (part.mesh as SphereMesh).is_hemisphere: return false
		"Cylinder":
			var cylinder := part.mesh as CylinderMesh
			if cylinder == null or not cylinder.cap_top or not cylinder.cap_bottom or not is_equal_approx(cylinder.top_radius, cylinder.bottom_radius): return false
		_: return false
	for child in part.get_children():
		if not child is StaticBody3D or child.name not in [&"SelectionBody", &"CollisionBody"] or child.get_script() != null: return false
		for shape in child.get_children():
			if not shape is CollisionShape3D or shape.get_script() != null or shape.get_child_count() != 0: return false
	return true

static func _record(host: Node, part: MeshInstance3D) -> Dictionary:
	var kind := str(part.get_meta("shape_type", ""))
	if kind == "Box": kind = "Block"
	var raw := part.global_basis
	if not raw.is_finite() or raw.determinant() <= 0 or not part.global_position.is_finite(): return {}
	var basis := raw.orthonormalized()
	var local_scale := raw.get_scale()
	if not (basis * Basis.from_scale(local_scale)).is_equal_approx(raw): return {}
	var bounds := part.mesh.get_aabb()
	if not bounds.get_center().is_zero_approx(): return {}
	# Mesh AABBs describe tessellated vertices, not authored dimensions.
	# In particular the sphere may have no ring exactly on its equator:
	# using the AABB changes a unit diameter to ~0.998867 on every copy.
	var dimensions: Vector3
	if part.mesh is BoxMesh:
		dimensions = (part.mesh as BoxMesh).size
	elif part.mesh is SphereMesh:
		var sphere := part.mesh as SphereMesh
		dimensions = Vector3(sphere.radius * 2.0, sphere.height, sphere.radius * 2.0)
	elif part.mesh is CylinderMesh:
		var cylinder := part.mesh as CylinderMesh
		dimensions = Vector3(cylinder.top_radius * 2.0, cylinder.height, cylinder.top_radius * 2.0)
	else:
		return {}
	var scale := local_scale * dimensions / Drafts.primitive_size(kind)
	if not scale.is_finite() or scale[scale.min_axis_index()] < 0.001: return {}
	var rotation := basis.get_euler(EULER_ORDER_YXZ) * (180.0 / PI)
	var color: Color = host._get_bobux_block_color(part, Color.WHITE)
	if not is_finite(color.r) or not is_finite(color.g) or not is_finite(color.b) or not is_equal_approx(color.a, 1.0): return {}
	var caption := str(part.get_meta("block_name", part.name)).strip_edges()
	if caption.is_empty() or caption != caption.validate_node_name(): return {}
	return {
		"name": caption, "kind": kind, "color": color.to_html(false),
		"editor_color": [color.r, color.g, color.b, color.a],
		"rotation_degrees": [rotation.x, rotation.y, rotation.z],
		"scale": [scale.x, scale.y, scale.z],
		"anchored": bool(part.get_meta("anchored", true)), "can_collide": bool(part.get_meta("can_collide", true))
	}
