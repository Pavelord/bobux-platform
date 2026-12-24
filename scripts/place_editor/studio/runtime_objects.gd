extends "res://scripts/place_editor/studio/controller.gd"

func _collect_runtime_objects_for_save() -> Array[Dictionary]:
	var objects: Array[Dictionary] = []
	var parent: Node = host.placement_parent if host.placement_parent else host
	var runtime_nodes: Array[Node] = []
	host._collect_nodes_in_group_recursive(parent, State.RBXL_RUNTIME_OBJECT_GROUP, runtime_nodes)
	for node_index in range(runtime_nodes.size()):
		objects.append(_runtime_object_data_from_node(runtime_nodes[node_index]))
		if node_index > 0 and node_index % 256 == 0:
			await host.get_tree().process_frame
	return objects

func _runtime_object_data_from_node(node: Node) -> Dictionary:
	if node.has_method("runtime_record"): return node.runtime_record()
	var data: Dictionary = {}
	if node.has_meta("runtime_object_data") and node.get_meta("runtime_object_data") is Dictionary:
		data = (node.get_meta("runtime_object_data") as Dictionary).duplicate(true)
	if node is Node3D:
		var node3d := node as Node3D
		var pos := node3d.position
		var angles := node3d.rotation_degrees
		if node is Camera3D and data.get("class", node.get_meta("roblox_class", "")) == "Camera":
			# Match the live manifest lens rather than the initial template.
			data["fov"] = node.fov
		if node is Light3D and data.get("origin") == "bobux.rbxl.v2.light" and host.placement_parent is Node3D and \
				node.get_parent() != host.placement_parent and host.placement_parent.is_ancestor_of(node):
			# Runtime rows are spawned flat, then attached under the imported Part
			# with keep_global_transform=true. Don't write the nested local pose.
			var pose: Transform3D = host.placement_parent.global_transform.affine_inverse() * node3d.global_transform
			pos = pose.origin
			angles = pose.basis.orthonormalized().get_euler() * (180.0 / PI)
			data["roblox_ref"] = str(node.get_meta("roblox_ref", data.get("roblox_ref", "")))
		data["px"] = snappedf(pos.x, 0.001)
		data["py"] = snappedf(pos.y, 0.001)
		data["pz"] = snappedf(pos.z, 0.001)
		data["rx"] = snappedf(angles.x, 0.001)
		data["ry"] = snappedf(angles.y, 0.001)
		data["rz"] = snappedf(angles.z, 0.001)
	data["name"] = str(data.get("name", node.name)).strip_edges()
	if not data.has("class"):
		data["class"] = str(node.get_meta("roblox_class", "RuntimeObject"))
	return data

func _load_runtime_objects_from_map(raw_objects: Variant) -> void:
	if not (raw_objects is Array):
		return
	host.current_roblox_place_manifest = preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").bind_runtime_assets(host.current_roblox_place_manifest, raw_objects)
	var parent: Node = host.placement_parent if host.placement_parent else host
	# Index only when a decal actually needs a parent. Looking up the entire
	# scene once per face made reload quadratic on texture-heavy places.
	var parents_by_ref := {}
	var face_importer: State.RbxlRuntimeImporterV2
	for object_variant in raw_objects:
		if not (object_variant is Dictionary):
			continue
		var face_data: Dictionary=object_variant
		if str(face_data.get("class","")) in ["Decal","Texture"]:
			if face_importer == null:
				face_importer = State.RbxlRuntimeImporterV2.new()
				face_importer.scale_factor = host._get_workspace_stud_scale()
				for part in host._get_editor_parts():
					var ref := str(part.get_meta("roblox_ref", "")).strip_edges()
					if not ref.is_empty() and not parents_by_ref.has(ref):
						parents_by_ref[ref] = part
			var parent_ref := str(face_data.get("parent_ref", "")).strip_edges()
			var source_parent: Node3D = parents_by_ref.get(parent_ref)
			if source_parent != null:
				var restored:=face_data.duplicate(true)
				for key in ["file","resolved_path","path"]:
					var source: String = host._resolve_existing_file_path_for_folder(str(face_data.get(key,"")),host.current_map_folder)
					if not source.is_empty():
						restored["resolved_path"]=source
						break
				if face_importer._apply_decal_runtime_to_parent(source_parent,restored): continue
		var runtime_node := _create_runtime_object_node_from_data(object_variant as Dictionary)
		if runtime_node == null:
			continue
		parent.add_child(runtime_node)

func _create_runtime_object_node_from_data(data: Dictionary) -> Node3D:
	var roblox_class := str(data.get("class", "RuntimeObject"))
	if roblox_class in ["Decal","Texture"]:
		var face:=preload("res://addons/roblox_runtime/roblox_face_texture.gd").new()
		face.load_runtime_record(data)
		return face
	var runtime_node: Node3D
	match roblox_class:
		"PointLight", "SurfaceLight":
			var light := OmniLight3D.new()
			light.light_color = _runtime_object_color(data)
			light.light_energy = float(data.get("brightness", 1.0)) * 2.0
			light.omni_range = float(data.get("range", 8.0))
			runtime_node = light
		"SpotLight":
			var light := SpotLight3D.new()
			light.light_color = _runtime_object_color(data)
			light.light_energy = float(data.get("brightness", 1.0)) * 2.0
			light.spot_range = float(data.get("range", 8.0))
			light.spot_angle = float(data.get("angle", 45.0))
			runtime_node = light
		"Sound":
			runtime_node = Node3D.new()
			var player := AudioStreamPlayer3D.new()
			player.name = "AudioPreview"
			var volume := maxf(float(data.get("volume", 1.0)), 0.0001)
			player.volume_db = linear_to_db(volume)
			runtime_node.add_child(player)
		"ParticleEmitter", "Fire", "Smoke", "Sparkles":
			var particles := GPUParticles3D.new()
			particles.amount = maxi(1, int(data.get("rate", 16.0)))
			particles.emitting = bool(data.get("enabled", true))
			runtime_node = particles
		"Camera":
			var cam := Camera3D.new()
			cam.fov = float(data.get("fov", 70.0))
			runtime_node = cam
		_:
			runtime_node = Node3D.new()
	runtime_node.name = str(data.get("name", roblox_class)).strip_edges()
	if runtime_node.name.is_empty():
		runtime_node.name = roblox_class
	runtime_node.position = Vector3(float(data.get("px", 0.0)), float(data.get("py", 0.0)), float(data.get("pz", 0.0)))
	runtime_node.rotation_degrees = Vector3(float(data.get("rx", 0.0)), float(data.get("ry", 0.0)), float(data.get("rz", 0.0)))
	runtime_node.add_to_group(State.RBXL_RUNTIME_OBJECT_GROUP)
	runtime_node.set_meta("runtime_object_data", data.duplicate(true))
	if runtime_node is GPUParticles3D:
		runtime_node.set_meta("roblox_class", roblox_class)
		runtime_node.set_meta("roblox_properties", data.get("properties", {"Enabled": data.get("enabled", true), "Rate": data.get("rate", 16)}))
		preload("res://addons/roblox_runtime/roblox_particles.gd").configure(runtime_node)
	runtime_node.set_meta("roblox_class", roblox_class)
	return runtime_node

func _runtime_object_color(data: Dictionary) -> Color:
	var raw: Variant = data.get("color", [1.0, 1.0, 1.0])
	if raw is Array:
		var arr := raw as Array
		return Color(
			float(arr[0]) if arr.size() > 0 else 1.0,
			float(arr[1]) if arr.size() > 1 else 1.0,
			float(arr[2]) if arr.size() > 2 else 1.0
		)
	return Color.WHITE

func _runtime_object_texture(data: Dictionary) -> Texture2D:
	var paths: Array[String] = []
	for key in ["resolved_path", "path", "file"]:
		var candidate := str(data.get(key, "")).strip_edges()
		if not candidate.is_empty():
			paths.append(candidate)
	var texture_id := str(data.get("texture", "")).strip_edges()
	if texture_id.begins_with("rbxasset://"):
		var asset_path := texture_id.substr("rbxasset://".length()).strip_edges()
		while asset_path.begins_with("/"):
			asset_path = asset_path.substr(1)
		paths.append("res://addons/rbxl_importer/builtin_assets/%s" % asset_path)
		paths.append("res://images/%s" % asset_path.get_file())
		if asset_path.to_lower() == "textures/spawnlocation.png":
			paths.append(State.SPAWN_DECAL_PATH)
	for path in paths:
		if not FileAccess.file_exists(path):
			continue
		var resource := load(path)
		if resource is Texture2D:
			return resource as Texture2D
	return null

func _runtime_decal_size(data: Dictionary) -> Vector3:
	var parent_scale: Vector3 = host._vector3_from_variant(data.get("parent_scale", []), Vector3(4.0, 4.0, 4.0))
	return Vector3(
		maxf(absf(parent_scale.x), 0.5),
		maxf(absf(parent_scale.y), 0.5),
		maxf(absf(parent_scale.z), 0.5)
	) + Vector3(0.08, 0.08, 0.08)
