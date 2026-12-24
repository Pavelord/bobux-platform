extends RefCounted
const PartGeometry = preload("res://addons/roblox_studio/studio_part_geometry.gd")
const Names = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Resolver = preload("res://addons/roblox_studio/studio_metadata_history.gd")
const CollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const COMMON = ["Archivable", "ClassName", "Name", "Parent"]
const PART = ["BrickColor", "Color", "Material", "Reflectance", "Transparency", "Locked", "Anchored", "CanCollide", "CanQuery", "CanTouch", "Massless"]
const META = {"Transparency":"transparency", "Anchored":"anchored", "CanCollide":"can_collide", "Material":"material_type"}

static func keys(nodes: Array) -> Array:
	var result := COMMON.duplicate()
	var all_faces:=not nodes.is_empty()
	for node in nodes: all_faces=all_faces and is_instance_valid(node) and node.has_method("has_face_property")
	if all_faces:
		for key in preload("res://addons/roblox_runtime/roblox_face_texture.gd").KEYS:
			var shared:=true
			for node in nodes: shared=shared and node.has_face_property(key)
			if shared: result.append(key)
		return result
	var all_parts := not nodes.is_empty()
	for node in nodes: all_parts = all_parts and is_instance_valid(node) and node is MeshInstance3D and node.is_in_group("studio_parts")
	if all_parts:
		result = ["BrickColor","Color","Material","Reflectance","Transparency","Archivable","ClassName","Locked","Name","Parent","Anchored","CanCollide","CanQuery","CanTouch","CollisionGroup","Massless"]
		if nodes.size()==1: result.append_array(["Position","Orientation","Size"])
	return result

static func read(host: Node, node: Node, key: String) -> Variant:
	if node.has_method("has_face_property") and node.has_face_property(key): return node.face_property(key)
	match key:
		"Name": return Names.name_of(node)
		"ClassName": return str(node.get_meta("roblox_class","Instance"))
		"Parent": return Names.name_of(Names.parent(node)) if Names.parent(node) != null else ""
		"Color": return host._get_bobux_block_color(node,Color.WHITE)
		"Orientation": return PartGeometry.orientation(node)
		"Position": return host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(node).GetProperty("Position")
		"CollisionGroup": return CollisionGroups.part_group(node, CollisionGroups.for_queries(CollisionGroups.find_world(node)))
		"Size": return preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").read(node,host._get_workspace_stud_scale())
		"BrickColor": return preload("res://addons/roblox_runtime/roblox_brick_color.gd").nearest(host._get_bobux_block_color(node,Color.WHITE))
		"Material": return str(node.get_meta("material_type","Plastic"))
		"Transparency", "Reflectance": return float(node.get_meta(META.get(key,key),0.0))
		"Locked": return preload("res://addons/roblox_studio/studio_viewport_selection.gd").locked(node)
		"Anchored":
			# Play and the standalone map loader both treat an explicit Dynamic
			# override as unanchored, even in older contradictory saved records.
			if str(node.get_meta("bobux_physics_mode", "")).strip_edges().to_lower() == "dynamic": return false
			return bool(node.get_meta("anchored", node.get_meta("roblox_properties", {}).get(key, true)))
		"Massless": return bool(node.get_meta(key,false))
		_: return bool(node.get_meta(META.get(key,key),node.get_meta("roblox_properties",{}).get(key,true)))

static func _write(host: Node, node: Node, key: String, value: Variant) -> void:
	if key == "CollisionGroup" or (node.has_method("has_face_property") and node.has_face_property(key)):
		host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(node).SetProperty(key,value)
	elif key in ["Position","Orientation","Size"]:
		if key=="Position": host.get_node("/root/LuaScriptEngine").BobuxInstance.wrap(node).SetProperty("Position",value)
		elif key=="Orientation":
			var part := node as MeshInstance3D
			part.global_basis = PartGeometry.rotation(value).scaled_local(part.global_basis.get_scale())
		else: preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").write(node,value,host._get_workspace_stud_scale())
		host._update_block_collision(node)
		host._update_transform_gizmo()
	elif key == "Name":
		host.roblox_properties._set_instance_name(value,node)
		host._sync_script_document_name(node)
	else:
		node.set_meta(META.get(key,key),value)
		if key == "Locked": node.set_meta("locked", value)
		if key == "Anchored" and value and str(node.get_meta("bobux_physics_mode", "")).strip_edges().to_lower() == "dynamic":
			node.set_meta("bobux_physics_mode", "Static")
		var props: Dictionary = node.get_meta("roblox_properties",{}).duplicate(true)
		props[key] = value
		node.set_meta("roblox_properties",props)
		if node is Light3D:
			if key == "Color" and value is Array and value.size() == 3:
				node.light_color = Color(value[0], value[1], value[2])
			elif key == "Brightness":
				node.light_energy = maxf(0.0, float(value))
			elif key == "Enabled":
				node.visible = bool(value)
			elif key == "Range":
				var distance: float = maxf(0.0, float(value)) * host._get_workspace_stud_scale()
				if node is SpotLight3D: node.spot_range = distance
				elif node is OmniLight3D: node.omni_range = distance
			elif key == "Angle" and node is SpotLight3D:
				# Roblox stores the full apex; Godot stores the angular radius.
				node.spot_angle = clampf(float(value), 0.0, 180.0) * 0.5
		if node is MeshInstance3D:
			if key in ["Material","Reflectance","Transparency"]: host._rebuild_block_material(node)
			elif key == "CanCollide": host._rebuild_block_helpers(node)
			elif key == "Anchored": host._update_block_collision(node)

static func edit(host: Node, nodes: Array, key: String, value: Variant) -> bool:
	for node in nodes:
		if not is_instance_valid(node) or not node is Node: return false
	if host._is_studio_property_editing_locked() or nodes.is_empty() or not keys(nodes).has(key) or key in ["ClassName","Parent","Color","BrickColor"]: return false
	var changes: Array[Dictionary] = []
	for node in nodes:
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node): return false
		var before: Variant = read(host,node,key)
		var is_face:bool=node.has_method("has_face_property") and node.has_face_property(key)
		if is_face:
			value=node.normalize_face_property(key,value)
			if value==null: return false
		if typeof(before) != typeof(value): return false
		if key == "CollisionGroup" and not CollisionGroups.name_error(value, true).is_empty(): return false
		if value is Vector3 and (not value.is_finite() or (key=="Size" and (value.x<=0 or value.y<=0 or value.z<=0))): return false
		if key=="Size":
			var units: Vector3=preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").unit_size(node)
			if units.x<=0 or units.y<=0 or units.z<=0: return false
		if value is float and (not is_finite(value) or (not is_face and (value<0 or value>1))): return false
		if key == "Name" and (bool(node.get_meta("is_roblox_service",false)) or value.is_empty()): return false
		if before != value: changes.append({"target":weakref(node),"ref":host.data_model._ensure_node_ref(node),"key":key,"before":before,"after":value})
	if changes.is_empty(): return true
	for change in changes:
		if key in ["Position","Orientation","Size"]: change["before_transform"]=change.target.get_ref().transform
		if key == "Anchored" and value and change.target.get_ref().has_meta("bobux_physics_mode"):
			change["before_mode"] = change.target.get_ref().get_meta("bobux_physics_mode")
			change["before"] = bool(change.target.get_ref().get_meta("anchored", change.before))
		_write(host,change.target.get_ref(),key,value)
		if key in ["Position","Orientation","Size"]: change["after_transform"]=change.target.get_ref().transform
	host._refresh_explorer()
	if key in ["Locked", "Anchored"]:
		host._refresh_part_flags()
		if key == "Locked": host._update_transform_gizmo()
	if host.studio_playtest_active:return true
	host._commit_editor_history("Edit " + key)
	host.undo_history[-1]["property_edit"] = changes
	return true

# Interaction fields can have an implicit default, a runtime override, or both layers.
# Snapshot only one field. An absent value must stay absent after Undo.
static func is_interaction_value(key: String, value: Variant) -> bool:
	if key == "Enabled": return value is bool
	return key == "MaxActivationDistance" and (value is int or value is float) and is_finite(float(value)) and value >= 0


static func interaction_state(node: Node, key: String) -> Dictionary:
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.is_read_only() or props.is_typed(): return {}
	var prior := {"had_props": node.has_meta("roblox_properties")}
	if node.has_meta(key): prior["meta"] = node.get_meta(key)
	if props.has(key): prior["prop"] = props[key]
	return prior if _valid_interaction_state(key, prior) else {}


static func _valid_interaction_state(key: String, prior: Dictionary) -> bool:
	if not prior.get("had_props") is bool or (not prior.had_props and prior.has("prop")): return false
	if prior.size() != 1 + int(prior.has("meta")) + int(prior.has("prop")): return false
	for field in ["meta", "prop"]:
		if prior.has(field) and not is_interaction_value(key, prior[field]): return false
	return true


static func interaction_value(prior: Dictionary, key: String, detector: bool) -> Variant:
	var fallback: Variant = 32.0 if detector else 10.0
	if key == "Enabled": fallback = true
	return prior.get("meta", prior.get("prop", fallback))


static func _apply_interaction(host: Node, change: Dictionary, state: String) -> bool:
	if host._is_studio_editing_locked(false) or host.is_restoring_history or not is_instance_valid(host.data_model): return false
	if state not in ["before", "after"] or not change.get("target") is WeakRef or not change.get("ref") is String: return false
	var detector := change.has("detector_before")
	if detector == change.has("prompt_before"): return false
	var marker := "detector_before" if detector else "prompt_before"
	if not change.get("key") is String or not change.get(marker) is Dictionary: return false
	var node := change.target.get_ref() as Node
	var key: String = change.key
	var prior: Dictionary = change[marker]
	if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node): return false
	if detector:
		if key != "MaxActivationDistance": return false
		if node.get_meta("roblox_class", "") != "ClickDetector" or not node.is_in_group("roblox_click_detectors"): return false
	elif node.get_meta("roblox_class", "") != "ProximityPrompt" or not node.is_in_group("roblox_proximity_prompts"): return false
	if not is_interaction_value(key, change.get("after")) or not _valid_interaction_state(key, prior): return false
	if interaction_value(prior, key, detector) == change.after: return false
	var current := interaction_state(node, key)
	var edited := {"had_props": true, "meta": change.after, "prop": change.after}
	if current.is_empty() or change.ref.strip_edges().is_empty() or Resolver._resolve_ref(host, change.ref) != node: return false
	# A sibling field may have been added after the original (empty) state.
	if state == "after" and not prior.had_props and not node.get_meta("roblox_properties", {}).is_empty():
		current.had_props = false
	if current != (edited if state == "before" else prior): return false
	var next := prior if state == "before" else edited
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	if next.has("prop"): props[key] = next.prop
	else: props.erase(key)
	if next.has("meta"): node.set_meta(key, next.meta)
	else: node.remove_meta(key)
	if next.had_props or not props.is_empty(): node.set_meta("roblox_properties", props)
	else: node.remove_meta("roblox_properties")
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true


static func apply(host: Node, changes: Array, state: String) -> bool:
	var nodes: Array[Node] = []
	for change in changes:
		if change.has("orientation_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_screen_orientation.gd").apply(host, change, state)
		if change.has("chat_alignment_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_chat_alignment.gd").apply(host, change, state)
		if change.has("script_enabled_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_script_enabled.gd").apply(host, change, state)
		if change.has("context_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_script_context.gd").apply(host, change, state)
		if change.has("tool_piece_pose_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_tool_piece_pose.gd").apply(host, change, state)
		if change.has("tool_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_tool_settings.gd").apply(host, change, state)
		if change.has("variant_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_variant_inspector.gd").apply(host, change, state)
		if change.has("respawn_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_players_settings.gd").apply(host, change, state)
		if change.has("world_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_workspace_physics.gd").apply(host, change, state)
		if change.has("sound_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_sound_properties.gd").apply(host, change, state)
		if change.has("origin_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_camera_origin.gd").apply(host, change, state)
		if change.has("camera_before"):
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_camera_fov.gd").apply(host, change, state)
		if change.has("attachment_before"):
			if change.has("prompt_before") or change.has("detector_before"): return false
			return changes.size() == 1 and preload("res://addons/roblox_studio/studio_attachment_properties.gd").apply(host, change, state)
		if change.has("prompt_before") or change.has("detector_before"):
			return changes.size() == 1 and _apply_interaction(host, change, state)
		var node: Node = change.target.get_ref()
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not host.is_ancestor_of(node): node = Resolver._resolve_ref(host,change.ref)
		if not is_instance_valid(node): return false
		nodes.append(node)
	for index in changes.size():
		if changes[index].has(state+"_transform"):
			nodes[index].transform=changes[index][state+"_transform"]
			if changes[index].key=="Size": preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").remember(nodes[index],changes[index][state],host._get_workspace_stud_scale())
			host._update_block_collision(nodes[index])
		else:
			_write(host,nodes[index],changes[index].key,changes[index][state])
			if state == "before" and changes[index].has("before_mode"):
				nodes[index].set_meta("bobux_physics_mode", changes[index].before_mode)
	host._refresh_explorer()
	host._refresh_part_flags()
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	host._update_transform_gizmo()
	return true
