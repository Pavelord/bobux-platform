extends RefCounted
## A row represents a local model ID, never a cached asset or a file path.
## All three views re-read that ID under the identity which supplied the row.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const Canonical := preload("res://scripts/creation_hub/canonical_model.gd")
const Materials := preload("res://addons/rbxl_importer/material_cache.gd")
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached := preload("res://addons/roblox_studio/studio_detached_instance.gd")
const Wire := preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const DRAFT_PIVOT := "bobux_draft_model_pivot_v1"
const MAX_EDITABLE_PARTS := 4096

const MISSING := "This model is no longer available. Refresh your inventory."
const DAMAGED := "Cannot insert an incomplete model. Check its parts in Develop."
const BUSY := "Stop Play or wait for Studio to finish before inserting."

static func profile() -> String:
	# Two account names can normalize to the same folder (spaces, underscores).
	var id := str(UserSession.user_id).strip_edges()
	return "id:" + id if not id.is_empty() else "name:" + str(UserSession.username).strip_edges().to_lower()

static func has_asset_position(owner: String, id: String) -> bool:
	return owner == profile() and _editable_position(Drafts.read("models", id))

static func _editable_position(record: Dictionary) -> bool:
	# Only our own saved primitives have coordinates we can place directly.
	# Baked GLB proxy parts are bounds, not authored transforms.
	if not record.get("owner_user_id") is String or record.owner_user_id != UserSession.user_id: return false
	if not record.get("owner_username") is String: return false
	if record.owner_user_id.is_empty() and record.owner_username.strip_edges().to_lower() != UserSession.username.strip_edges().to_lower(): return false
	if not record.get("local_only") is bool or not record.local_only or record.get("source_model_loaded", false): return false
	if not str(record.get("cloud_model_id", "")).strip_edges().is_empty(): return false
	if not record.get("name") is String or record.name.strip_edges().is_empty(): return false
	if not record.get("parts") is Array or record.parts.is_empty() or record.parts.size() > MAX_EDITABLE_PARTS: return false
	for part in record.parts:
		if not part is Dictionary or part.get("kind") not in ["Block", "Sphere", "Cylinder"] or not _valid_part(part): return false
	return true

static func insert(host: Node, owner: String, id: String, at_asset_position := false) -> Dictionary:
	var result := _insert(host, owner, id, at_asset_position)
	if is_instance_valid(host) and is_instance_valid(host.toolbar_status_label):
		host.toolbar_status_label.text = result.error if result.has("error") else "Inserted model: " + str(result.name)
	return result

static func _insert(host: Node, owner: String, id: String, at_asset_position: bool) -> Dictionary:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion() \
			or not is_instance_valid(host.placement_parent) or host.placement_parent.is_queued_for_deletion() \
			or host._is_studio_editing_locked() or host.is_restoring_history or host.studio_playtest_active:
		return {"error": BUSY}
	if owner != profile(): return {"error": MISSING}
	var record := Drafts.read("models", id)
	if record.is_empty(): return {"error": MISSING}
	if not record.get("name") is String or record.name.strip_edges().is_empty() or record.parts.is_empty():
		return {"error": DAMAGED}
	var imported := false
	if at_asset_position:
		# Revalidate the fresh record; do not fall back to camera on stale rows.
		if not _editable_position(record): return {"error": MISSING}
	else:
		for part in record.parts:
			if not part is Dictionary or not _valid_part(part): return {"error": DAMAGED}
			if part.kind.begins_with("Imported"): imported = true

	var model := Node3D.new()
	model.name = str(record.name).strip_edges().validate_node_name()
	model.set_meta("roblox_class", "Model")
	model.set_meta("toolbox_model_draft", id)
	# Assemble off-tree. Do not select, publish, mutate the current place or
	# touch either history stack until the entire model is ready.
	if imported:
		if not _add_baked(host, model, record):
			model.free()
			return {"error": Canonical.DAMAGED}
	elif not _add_editable(host, model, record.parts, at_asset_position, record.get(DRAFT_PIVOT)):
		model.free()
		return {"error": DAMAGED}
	var drop: Vector3 = model.position if at_asset_position else host._get_editor_drop_position(10.0)
	if not drop.is_finite():
		model.free()
		return {"error": DAMAGED}
	host.placement_parent.add_child(model, true)
	model.set_meta("block_name", str(model.name))
	model.global_position = drop
	host._refresh_explorer()
	host._set_editor_selection([model])
	host._commit_editor_history("Insert local model")
	# The normal geometry-only snapshot cannot remove/restore the wrapper.
	host.undo_history[-1]["creation_edit"] = [{
		"node": TreeEdit._endpoint(host, model), "state": TreeEdit._state(host, model),
		"owner": Detached.acquire(model)}]
	return {"ok": true, "name": str(record.name)}

static func _numeric(data: Variant, size: int) -> bool:
	if not data is Array or data.size() != size: return false
	for component in data:
		if not (component is float or component is int) or not is_finite(float(component)): return false
	return true

static func _valid_part(part: Dictionary) -> bool:
	if part.get("kind") not in ["Block", "Sphere", "Cylinder", "ImportedScene", "ImportedMesh", "ImportedMeshPart"]: return false
	if not part.get("name") is String or part.name.strip_edges().is_empty(): return false
	for key in ["position", "rotation_degrees", "scale"]:
		if not _numeric(part.get(key), 3): return false
		var field: Array = part[key]
		var vector := Vector3(field[0], field[1], field[2])
		if not vector.is_finite() or (key == "scale" and vector[vector.min_axis_index()] <= 0.0): return false
	for flag in ["anchored", "can_collide"]:
		if part.has(flag) and not part[flag] is bool: return false
	if part.has("editor_color"):
		if not _numeric(part.editor_color, 4): return false
		for value in part.editor_color:
			if value < 0.0 or value > 1.0: return false
	if part.has("color") and (not part.color is String or not Color.html_is_valid(part.color)): return false
	var material: Variant = part.get("material", part.get("material_type", "Plastic"))
	if not material is String or material in ["Air", "Water"] or not Materials.NAMED_MATERIAL_ENUMS.has(material): return false
	var transparency: Variant = part.get("transparency", 0.0)
	return (transparency is int or transparency is float) and transparency >= 0.0 and transparency <= 1.0

static func _add_editable(host: Node, model: Node3D, parts: Array, at_asset_position: bool, pivot: Variant = null) -> bool:
	if parts.size() > MAX_EDITABLE_PARTS: return false
	var blocks: Array[Dictionary] = []
	var center := Vector3.ZERO
	for part: Dictionary in parts:
		var data: Dictionary = host._model_part_to_studio_block(part)
		# Editor scale multiplies fixed-size meshes; Studio uses unit meshes.
		var dimensions: Vector3 = data.scale * Drafts.primitive_size(part.kind)
		if not dimensions.is_finite() or dimensions[dimensions.min_axis_index()] <= 0.0: return false
		data.scale = dimensions
		data.anchored = part.get("anchored", true)
		data.color = Drafts.primitive_color(part)
		data.transparency = float(part.get("transparency", 1.0 - data.color.a))
		data.material = part.get("material", part.get("material_type", "Plastic"))
		data.name = str(data.name).validate_node_name()
		center += data.position
		blocks.append(data)
	center /= float(blocks.size())
	if pivot != null:
		if not pivot is Dictionary or not Codec.valid_record(pivot): return false
		var frame: Variant = Codec.decode(pivot)
		if not Wire.valid(frame): return false
		frame.origin -= center
		if not Wire.valid(frame): return false
		model.set_meta(Wire.AUTHORED, true)
		model.set_meta(Wire.LOCAL, frame)
	# Keep the same centered children and pivot for both placement modes.
	if at_asset_position:
		if not center.is_finite(): return false
		model.position = center
	for data in blocks:
		var relative: Vector3 = data.position - center
		if not relative.is_finite(): return false
		var block := host._create_block_from_clipboard(data, -center, true) as MeshInstance3D
		if block == null: return false
		block.name = data.name
		model.add_child(block, true)
	return true

static func _add_baked(host: Node, model: Node3D, record: Dictionary) -> bool:
	# Imported bounds are descriptive, not substitute geometry. Read only the
	# editor's canonical GLB; reject overwritten or non-self-contained files.
	var path := Drafts.canonical_mesh(record)
	if path.is_empty(): return false
	var verified := Canonical.read(path)
	var scene := Canonical.load_mesh(verified)
	if scene == null: return false
	model.add_child(scene, true)
	if not scene is Node3D: return false
	Materials.enable_embedded_vertex_colors(scene)
	var meshes: Array[MeshInstance3D] = []
	host._collect_mesh_instances(scene, meshes)
	if meshes.is_empty(): return false
	for mesh in meshes:
		if mesh.mesh == null or mesh.mesh.get_surface_count() == 0: return false
	model.set_meta("source_asset_path", path)
	for index in meshes.size():
		var mesh := meshes[index]
		# Content-based keys keep older copies intact after a same-ID edit.
		host._model_assets_controller._configure_exact_mesh(mesh, verified.digest, index, path)
		if not mesh.has_meta("bobux_mesh_resource_asset"): return false
	return true
