extends RefCounted
## Explorer's local Wavefront geometry export. Do not serialize the scene,
## call the asset resolver, load scripts, or use authored strings as filenames.
const Edit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Paths := preload("res://addons/roblox_studio/studio_image_file.gd")
const Cylinder := preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const HINT := "New local OBJ file. Block, sphere and cylinder geometry only; no materials or scripts."
const UNSUPPORTED := "OBJ: choose only blocks, spheres, cylinders or Models containing them."
const LIMIT := "OBJ: select fewer objects (up to 2048 nodes and 65536 triangles)."
const MAX_NODES := 2048
const MAX_TRIANGLES := 65536


static func accepts(host: Node, anchor: Node) -> bool:
	return is_instance_valid(anchor) and anchor.get_meta("roblox_class", "") in ["Part", "Model"] \
		and is_instance_valid(host.placement_parent) and host.placement_parent.is_ancestor_of(anchor)


static func available(host: Node, anchor: Node) -> bool:
	return accepts(host, anchor) and not host._is_studio_editing_locked(false) and not host.is_restoring_history \
		and not anchor.is_queued_for_deletion() and host.editor_selection.get_nodes().has(anchor)


static func _status(host: Node, message: String) -> void:
	if is_instance_valid(host.toolbar_status_label):
		host.toolbar_status_label.text = message


static func choose(host: Node, anchor: Node) -> void:
	if not available(host, anchor) or host.get_node_or_null("ExplorerExportOBJ") != null: return
	var snapshot := _capture(host)
	if snapshot.has("error"):
		_status(host, snapshot.error)
		return
	var dialog := FileDialog.new()
	dialog.name = "ExplorerExportOBJ"
	dialog.title = "Export OBJ geometry only (new file)"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	if DisplayServer.get_name() == "headless": dialog.current_dir = OS.get_user_data_dir()
	dialog.filters = PackedStringArray(["*.obj ; Wavefront OBJ (geometry only)"])
	dialog.current_file = "Selection.obj"
	host.add_child(dialog)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path: String):
		if dialog.is_queued_for_deletion(): return
		dialog.queue_free()
		# A different selection or a moved Model while the picker was open
		# must never silently become this export.
		if not available(host, anchor) or _capture(host) != snapshot:
			_status(host, "OBJ: selection changed. Please start the export again.")
			return
		if path.get_extension().is_empty(): path += ".obj"
		_status(host, _write_new(path, snapshot))
	)
	dialog.popup_centered_clamped(Vector2i(840, 560), 0.92)


static func _capture(host: Node) -> Dictionary:
	var selected: Array = host.editor_selection.get_nodes()
	if selected.is_empty() or selected.size() > MAX_NODES: return {"error": LIMIT}
	var ids := []
	for node in selected:
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not accepts(host, node):
			return {"error": UNSUPPORTED}
		ids.append(node.get_instance_id())
	var stack := Edit.roots(selected)
	var parts: Array[Dictionary] = []
	var visited := 0
	var corners := 0
	var stud: float = host._get_workspace_stud_scale()
	if not is_finite(stud) or stud <= 0.0: return {"error": UNSUPPORTED}
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		visited += 1
		if visited + node.get_child_count() + stack.size() > MAX_NODES: return {"error": LIMIT}
		if not node is Node3D or node.is_queued_for_deletion() or node.get_script() != null \
				or node.get_meta("bobux_runtime_generated", false) or node.get_meta("bobux_internal_editor_visual", false):
			return {"error": UNSUPPORTED}
		if node.get_meta("roblox_class", "") in ["Model", "Folder"] and not node is VisualInstance3D:
			stack.append_array(node.get_children())
			continue
		var part := node as MeshInstance3D
		if part == null or part.get_meta("roblox_class", "") != "Part" or not part.is_in_group("studio_parts") \
				or part.has_meta("roblox_proxy_geometry") or part.has_meta("roblox_mesh_deferred") \
				or not (part.mesh is BoxMesh or part.mesh is SphereMesh or part.mesh is CylinderMesh or Cylinder.is_mesh(part.mesh)):
			return {"error": UNSUPPORTED}
		# Skip only Studio's collision and picking helpers, not authored children.
		for child in part.get_children():
			if child is StaticBody3D and child.name in [&"SelectionBody", &"CollisionBody"]:
				for shape in child.get_children():
					if not shape is CollisionShape3D or shape.get_child_count() > 0: return {"error": UNSUPPORTED}
			else:
				stack.append(child)
		var pose := part.global_transform
		if not pose.is_finite() or pose.basis.determinant() == 0.0: return {"error": UNSUPPORTED}
		var faces := part.mesh.get_faces()
		if faces.is_empty() or faces.size() % 3 != 0: return {"error": UNSUPPORTED}
		corners += faces.size()
		if corners > MAX_TRIANGLES * 3: return {"error": LIMIT}
		parts.append({"id": node.get_instance_id(), "pose": pose, "faces": faces})
	if parts.is_empty(): return {"error": UNSUPPORTED}
	return {"selection": ids, "stud": stud, "parts": parts}


static func _geometry(snapshot: Dictionary) -> PackedByteArray:
	var lines := PackedStringArray(["# Bobux Studio | world coordinates in studs | geometry only"])
	var next_index := 1
	var number := 0
	for part: Dictionary in snapshot.parts:
		number += 1
		lines.append("o Part_%d" % number)
		var pose: Transform3D = part.pose
		var points: PackedVector3Array = part.faces
		# OBJ uses counter-clockwise front faces; a reflection already
		# reverses Godot's clockwise winding. Indices span the entire file.
		var reverse := pose.basis.determinant() > 0.0
		var indices := {}
		var face := PackedInt32Array([0, 0, 0])
		var emitted := false
		for i in points.size():
			var p := (pose * points[i]) / float(snapshot.stud)
			if not p.is_finite(): return PackedByteArray()
			if not indices.has(p):
				indices[p] = next_index
				next_index += 1
				lines.append("v %.9f %.9f %.9f" % [p.x, p.y, p.z])
			face[i % 3] = indices[p]
			if i % 3 != 2 or face[0] == face[1] or face[1] == face[2] or face[0] == face[2]: continue
			lines.append("f %d %d %d" % [face[0], face[2] if reverse else face[1], face[1] if reverse else face[2]])
			emitted = true
		if not emitted: return PackedByteArray()
	return ("\n".join(lines) + "\n").to_utf8_buffer()


static func _unused(path: String) -> bool:
	return Paths.local_path(path) and not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)


static func _write_new(path: String, snapshot: Dictionary) -> String:
	if path.get_extension().to_lower() != "obj" or not _unused(path):
		return "OBJ: choose a new local .obj file. Existing files are not replaced."
	var bytes := _geometry(snapshot)
	if bytes.is_empty(): return "OBJ: invalid geometry. No file saved."
	var stage := path + ".%d.%d.part" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _unused(stage): return "OBJ: cannot create a temporary file."
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null: return "OBJ: cannot write to this folder."
	var stored := file.store_buffer(bytes)
	file.flush()
	var complete := stored and file.get_error() == OK and file.get_length() == bytes.size()
	file.close()
	if complete and _unused(path) and DirAccess.rename_absolute(stage, path) == OK:
		return "OBJ: exported %d part(s) to %s" % [snapshot.parts.size(), path.get_file()]
	DirAccess.remove_absolute(stage)
	return "OBJ: export failed. Check free space and choose a new file."
