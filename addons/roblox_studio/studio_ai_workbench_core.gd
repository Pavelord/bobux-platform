extends RefCounted
## Local Workbench has strictly less authority than the editor's own Insert
## commands: scratch only, geometry additions only, all-or-nothing.
const Contract := preload("res://addons/roblox_studio/studio_ai_overlay_contract.gd")
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached := preload("res://addons/roblox_studio/studio_detached_instance.gd")
const Geometry := preload("res://addons/roblox_studio/studio_part_geometry.gd")

static func blocked(host: Node) -> String:
	if not is_instance_valid(host) or not host.is_inside_tree() or not host._place_lifecycle.ready:
		return "Wait for Studio to finish opening."
	if not host.current_map_folder.is_empty() or not host._place_file.is_empty() or not GameState.place_playtest.is_empty():
		return "AI Workbench alpha is available only in a new, unsaved local place. Open a scratch template first."
	if OS.get_name() not in ["Windows", "Linux", "macOS"]: return "AI Workbench alpha requires a desktop local folder."
	var tree := host.get_tree()
	if tree.current_scene != host:
		return "Only the current Studio place is eligible."
	var connected: MultiplayerPeer = tree.get_multiplayer().multiplayer_peer
	if (connected != null and not connected is OfflineMultiplayerPeer) \
			or host.has_meta(&"_bobux_collab_port"):
		return "Disconnect from shared editing before using local AI Workbench."
	if host.studio_playtest_active or host.studio_operation_busy or host.is_restoring_history or host._place_lifecycle.deciding:
		return "Stop Play and wait for Studio to finish the current operation."
	if host.is_gizmo_dragging or host.is_dragging_block or host.is_box_selecting:
		return "Finish the current editor gesture first."
	if host.undo_history.is_empty() or not is_instance_valid(host.data_model) or not is_instance_valid(host.placement_parent):
		return "The current place cannot accept an Undo transaction."
	if host.data_model.get_workspace() != host.placement_parent or host.placement_parent.global_transform != Transform3D.IDENTITY:
		return "Only the normal, untransformed Workspace is supported."
	return ""

static func _v(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

static func _identity_pose(part: Node3D) -> Array:
	var t := part.global_transform
	return [_v(t.origin), _v(t.basis.x), _v(t.basis.y), _v(t.basis.z)]

static func _in_selection(part: Node, selection: Array) -> bool:
	for selected in selection:
		if is_instance_valid(selected) and selected is Node and (selected == part or selected.is_ancestor_of(part)):
			return true
	return false

static func _reference(part: Node3D, ordinal: int, host: Node) -> Dictionary:
	if not part.get_meta("anchored", false) or part.get_meta("is_spawn", false) or part.get_meta("deals_damage", false):
		return {}
	if part.get_meta("roblox_class", "") not in ["Part", "WedgePart"]: return {}
	var shape := str(part.get_meta("shape_type", ""))
	if shape not in Contract.SHAPES: return {}
	for key in ["bobux_mesh_resource_asset", "roblox_texture_asset_file", "roblox_mesh_id", "roblox_special_mesh",
			"bobux_ai_effects", "bobux_ai_interaction"]:
		if part.has_meta(key): return {}
	var t := part.global_transform
	if not t.is_finite() or t.basis.determinant() <= 0.0: return {}
	var size := t.basis.get_scale()
	var angles := t.basis.orthonormalized().get_euler()
	if absf(angles.x) > 0.0001 or absf(angles.z) > 0.0001: return {}
	var p := t.origin.abs()
	if maxf(p.x, maxf(p.y, p.z)) > 8192.0 or minf(size.x, minf(size.y, size.z)) < 0.05 \
			or maxf(size.x, maxf(size.y, size.z)) > 4096.0:
		return {}
	var material := str(part.get_meta("material_type", "SmoothPlastic"))
	if material not in Contract.MATERIALS: material = "SmoothPlastic"
	var color: Color = host._get_bobux_block_color(part, Color.WHITE)
	return {
		"id": "part-%d" % ordinal, "name": "Part %d" % ordinal, "role": "decor",
		"position": _v(t.origin), "size": _v(size), "shape": shape,
		"yaw": clampf(rad_to_deg(angles.y), -180.0, 180.0),
		"color": "#" + color.to_html(false).to_upper(), "material": material,
	}

static func observe(host: Node, scope := "") -> Dictionary:
	var reason := blocked(host)
	if not reason.is_empty(): return {"ok": false, "why": reason}
	var all: Array[Node3D] = host._get_editor_parts()
	if all.size() > Contract.MAX_SCENE_PARTS:
		return {"ok": false, "why": "Too many parts for an exact Workbench scratch revision (maximum 512)."}
	var selection: Array = host.editor_selection.get_nodes() if scope == "selection" else []
	var context := []
	var exported: Array[Dictionary] = []
	var omitted := 0
	var ordinal := 0
	for part in all:
		if not is_instance_valid(part) or part.is_queued_for_deletion() or not part.global_transform.is_finite():
			return {"ok": false, "why": "The editor geometry is changing. Try again when it settles."}
		ordinal += 1
		# This complete primitive/transform witness stays entirely in memory.
		# No IDs, names, scripts, paths or metadata dictionaries are exported.
		var color: Color = host._get_bobux_block_color(part, Color.WHITE)
		context.append([
			part.get_instance_id(), part.get_parent().get_instance_id(), _identity_pose(part),
			str(part.get_meta("shape_type", "")), str(part.get_meta("material_type", "")), color.to_html(),
			bool(part.get_meta("anchored", false)), bool(part.get_meta("can_collide", false)),
			bool(part.get_meta("locked", false)), float(part.get_meta("transparency", 0.0)),
		])
		if scope.is_empty() or (scope == "selection" and not _in_selection(part, selection)): continue
		var reference := _reference(part, ordinal, host)
		if reference.is_empty() or exported.size() >= Contract.MAX_EXPORT:
			omitted += 1
		else:
			exported.append(reference)
	if scope == "selection" and exported.is_empty():
		return {"ok": false, "why": "Select a simple anchored part to export, or choose Workspace."}
	var stamp := {
		"open_document": host._place_lifecycle.recovery_token,
		"history": host._place_lifecycle._current_revision(), "geometry": context,
	}
	var signature := Contract.content_sha(JSON.stringify(stamp, "", true, true).to_utf8_buffer())
	return {"ok": not signature.is_empty(), "signature": signature, "parts": exported, "omitted": omitted}

static func matches(host: Node, signature: String) -> bool:
	var live := observe(host)
	return bool(live.ok) and live.get("signature", "") == signature

static func _spawn_detached(host: Node, row: Dictionary) -> MeshInstance3D:
	var color := Color.from_string(row.color, Color.WHITE)
	var solid: bool = row.role == "platform"
	var part: MeshInstance3D = host._build_block_instance(row.shape, color, row.material, 0.0, solid, row.name)
	if not is_instance_valid(part): return null
	part.name = "AIOverlay_" + str(row.id).replace("-", "_")
	part.set_meta("anchored", true)
	part.set_meta("is_spawn", false)
	part.set_meta("deals_damage", false)
	part.set_meta("damage_amount", 0)
	part.set_meta("roblox_properties", {"Name": row.name, "Anchored": true, "CanCollide": solid, "TopSurface": 0, "BottomSurface": 0})
	Geometry.set_shape(part, row.shape)
	if row.shape == "Wedge": host._ensure_mesh_materials_double_sided(part)
	var pose := Basis.from_euler(Vector3(0.0, deg_to_rad(row.yaw), 0.0))
	part.transform = Transform3D(pose.scaled_local(Contract.vector(row.size)), Contract.vector(row.position))
	return part

static func add_reviewed(host: Node, signature: String, parts: Array[Dictionary]) -> Dictionary:
	if parts.is_empty() or parts.size() > Contract.MAX_ADDED or not matches(host, signature):
		return {"ok": false, "why": "The base place changed. Apply is blocked; export a new snapshot or make a separate draft."}
	if not host._begin_studio_operation("Apply local AI geometry"):
		return {"ok": false, "why": "Studio is busy."}
	var provisional: Array[Node] = []
	for row in parts:
		var part := _spawn_detached(host, row)
		if not is_instance_valid(part):
			_drop_provisional(provisional)
			host._end_studio_operation()
			return {"ok": false, "why": "A primitive could not be prepared. Nothing was added."}
		provisional.append(part)
	var parent: Node3D = host.placement_parent
	var records: Array[Dictionary] = []
	for child in provisional:
		parent.add_child(child, true)
		if child.get_parent() != parent:
			_drop_provisional(provisional)
			host._end_studio_operation()
			return {"ok": false, "why": "The workspace refused a new part. Nothing was added."}
		host.data_model._ensure_node_ref(child)
		host._update_block_collision(child)
		records.append({"node": TreeEdit._endpoint(host, child), "state": TreeEdit._state(host, child), "owner": Detached.acquire(child)})
	host._refresh_explorer()
	host._set_editor_selection(provisional)
	# Same presence-change history as Paste. Undo removes only the batch;
	# it never recreates/replaces pre-existing geometry or scripts.
	host._commit_editor_history("AI Workbench: add %d parts" % provisional.size())
	host.undo_history[-1]["creation_edit"] = records
	host._end_studio_operation()
	return {"ok": true, "count": provisional.size()}

static func _drop_provisional(parts: Array[Node]) -> void:
	for node in parts:
		if not is_instance_valid(node): continue
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.free()
