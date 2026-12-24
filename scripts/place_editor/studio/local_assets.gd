extends "res://scripts/place_editor/studio/controller.gd"

func _insert_local_mesh_asset(path: String) -> void:
	if path.is_empty():
		return
	if path.get_extension().to_lower() == "obj":
		var obj_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
		var obj_mesh := State.RuntimeObjLoaderClass.load_mesh(obj_path)
		if obj_mesh == null:
			if host.toolbar_status_label: host.toolbar_status_label.text = "Could not load OBJ: %s" % path.get_file()
			return
		var obj_part: MeshInstance3D = host._build_imported_block_instance("Box", Color.WHITE, "Plastic", 0.0, true, path.get_basename().get_file())
		obj_part.mesh = obj_mesh
		if obj_mesh.surface_get_material(0) != null:
			obj_part.set_surface_override_material(0, null)
		obj_part.set_meta("roblox_class", "MeshPart")
		obj_part.set_meta("shape_type", "MeshPart")
		obj_part.set_meta("source_asset_path", path)
		host._cache_exact_model_mesh(obj_part, "local_%s_%d" % [path.sha256_text(), Time.get_ticks_usec()], 0)
		if not obj_part.has_meta("bobux_mesh_resource_asset"):
			obj_part.free()
			if host.toolbar_status_label: host.toolbar_status_label.text = "Could not bundle mesh: %s" % path.get_file()
			return
		var obj_parent: Node = host._resolve_studio_3d_parent(host._get_selected_editor_node())
		if not (obj_parent is Node3D): obj_parent = host.placement_parent
		(obj_parent as Node3D).add_child(obj_part, true)
		obj_part.global_position = host._get_editor_drop_position(10.0)
		host._update_block_collision(obj_part)
		host._set_selection([obj_part])
		host._refresh_explorer()
		host._commit_editor_history("Insert OBJ asset")
		if host.toolbar_status_label: host.toolbar_status_label.text = "Inserted model: %s" % path.get_file()
		return
	var target_parent: Node = host._resolve_studio_3d_parent(host._get_selected_editor_node())
	if not (target_parent is Node3D):
		target_parent = host.placement_parent
	var loaded: Resource = null
	var external_scene: Node3D = null
	if path.get_extension().to_lower() in ["glb", "gltf"] or (path.get_extension().to_lower() == "fbx" and not path.begins_with("res://")):
		external_scene = host._load_external_model_scene(path)
	elif path.to_lower().ends_with(".mesh.json"):
		loaded = State.RobloxMeshJsonLoader.load_mesh(ProjectSettings.globalize_path(path))
	else:
		loaded = ResourceLoader.load(path)
	if loaded is Mesh:
		var block: MeshInstance3D = host._build_imported_block_instance("Box", Color.WHITE, "Plastic", 0.0, true, path.get_basename().get_file())
		block.mesh = loaded as Mesh
		if block.mesh.surface_get_material(0) != null:
			block.set_surface_override_material(0, null)
		block.set_meta("roblox_class", "MeshPart")
		block.set_meta("shape_type", "MeshPart")
		block.set_meta("source_asset_path", path)
		host._cache_exact_model_mesh(block, "local_%s_%d" % [path.sha256_text(), Time.get_ticks_usec()], 0)
		if not block.has_meta("bobux_mesh_resource_asset"):
			block.free()
			if host.toolbar_status_label: host.toolbar_status_label.text = "Could not bundle mesh: %s" % path.get_file()
			return
		(target_parent as Node3D).add_child(block, true)
		block.global_position = host._get_editor_drop_position(10.0)
		host._update_block_collision(block)
		host._set_selection([block])
	elif loaded is PackedScene or external_scene != null:
		var instance := external_scene if external_scene != null else (loaded as PackedScene).instantiate()
		var wrapper := Node3D.new()
		wrapper.name = path.get_basename().get_file()
		wrapper.set_meta("roblox_class", "Model")
		wrapper.set_meta("source_asset_path", path)
		(target_parent as Node3D).add_child(wrapper, true)
		wrapper.global_position = host._get_editor_drop_position(10.0)
		wrapper.add_child(instance, true)
		var mesh_nodes: Array[MeshInstance3D] = []
		_collect_mesh_instances(instance, mesh_nodes)
		var bundle_key := "local_%s_%d" % [path.sha256_text(), Time.get_ticks_usec()]
		for mesh_index in range(mesh_nodes.size()):
			var mesh_node := mesh_nodes[mesh_index]
			mesh_node.add_to_group("studio_parts")
			mesh_node.set_meta("roblox_class", "MeshPart")
			mesh_node.set_meta("block_name", mesh_node.name)
			mesh_node.set_meta("shape_type", "MeshPart")
			mesh_node.set_meta("can_collide", true)
			mesh_node.set_meta("transparency", 0.0)
			mesh_node.set_meta("source_asset_path", path)
			host._cache_exact_model_mesh(mesh_node, bundle_key, mesh_index)
			if not mesh_node.has_meta("bobux_mesh_resource_asset"):
				wrapper.queue_free()
				if host.toolbar_status_label: host.toolbar_status_label.text = "Could not bundle mesh: %s" % path.get_file()
				return
			host._update_block_collision(mesh_node)
		if not mesh_nodes.is_empty():
			host._set_selection([mesh_nodes[0]])
		host._set_editor_selection([wrapper])
	else:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Unsupported mesh asset: %s" % path.get_file()
		return
	host._refresh_explorer()
	host._commit_editor_history("Insert mesh asset")
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Inserted mesh: %s" % path.get_file()

func _collect_mesh_instances(root: Node, result: Array[MeshInstance3D]) -> void:
	if root is MeshInstance3D:
		result.append(root as MeshInstance3D)
	for child in root.get_children():
		_collect_mesh_instances(child, result)

const ImageDialog := preload("res://addons/roblox_studio/studio_image_dialog.gd")
const Images := preload("res://addons/roblox_studio/studio_image_file.gd")
const GuiDesign := preload("res://addons/roblox_studio/studio_gui_design.gd")
var image_picker: FileDialog
var image_dialog: ImageDialog
var _pending_images: Array[String] = []


func pick_image_on_part() -> void:
	if host._is_studio_editing_locked() or host.is_restoring_history or is_instance_valid(image_dialog) or is_instance_valid(image_picker):
		return
	if host.explorer_selection_pending: host._apply_explorer_selection()
	var part := ImageDialog.target(host)
	if part == null:
		if host.toolbar_status_label: host.toolbar_status_label.text = ImageDialog.SELECT_HINT
		return
	image_picker = FileDialog.new()
	image_picker.name = "ImageOnPartPicker"
	image_picker.title = "Image on Part"
	image_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	image_picker.access = FileDialog.ACCESS_FILESYSTEM
	image_picker.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images (PNG, JPEG, WebP)"])
	image_picker.use_native_dialog = true
	image_picker.canceled.connect(image_picker.queue_free)
	image_picker.file_selected.connect(_picked_image.bind(part.get_instance_id()), CONNECT_ONE_SHOT)
	host.add_child(image_picker)
	image_picker.popup_centered_clamped(Vector2i(784, 520), 0.94)


func _picked_image(path: String, id: int) -> void:
	if not is_instance_valid(image_picker) or image_picker.is_queued_for_deletion(): return
	image_picker.queue_free()
	var part := ImageDialog.target(host)
	if part == null or part.get_instance_id() != id or path.begins_with("res://"):
		if host.toolbar_status_label: host.toolbar_status_label.text = ImageDialog.SELECT_HINT
		return
	request_image(path, "part")


func _insert_local_image_asset(path: String) -> void:
	if is_instance_valid(image_dialog) and not image_dialog.is_queued_for_deletion():
		# The general Import picker can return multiple images. Never open
		# simultaneous exclusive dialogs or decode an entire batch ahead.
		_pending_images.append(path)
		return
	request_image(path)


func request_image(path: String, destination := "auto") -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history or not is_instance_valid(host.data_model):
		return false
	if host.explorer_selection_pending: host._apply_explorer_selection()
	var part := ImageDialog.target(host)
	if destination == "part" and part == null:
		if host.toolbar_status_label: host.toolbar_status_label.text = ImageDialog.SELECT_HINT
		return false
	if destination == "auto" and part == null and host.editor_selection.get_nodes().any(func(n): return n is MeshInstance3D):
		if host.toolbar_status_label: host.toolbar_status_label.text = ImageDialog.SELECT_HINT
		return false
	var snapshot := Images.read(path)
	if snapshot.has("error"):
		if host.toolbar_status_label: host.toolbar_status_label.text = snapshot.error
		return false
	snapshot["title"] = path.get_file().get_basename().validate_node_name().left(80)
	if destination == "gui" or part == null:
		return insert_gui_snapshot(snapshot)
	if is_instance_valid(image_dialog): return false
	if is_instance_valid(_manager): _manager.hide()
	image_dialog = ImageDialog.new()
	image_dialog.canceled.connect(func(): _pending_images.clear())
	image_dialog.tree_exited.connect(_next_image.bind(part.get_instance_id()), CONNECT_DEFERRED)
	image_dialog.open(host, part, snapshot, path.get_file(), destination == "part")
	return true


func _next_image(id: int) -> void:
	if _pending_images.is_empty(): return
	var part := ImageDialog.target(host)
	if part == null or part.get_instance_id() != id or not request_image(_pending_images.pop_front()):
		_pending_images.clear()


func insert_gui_snapshot(snapshot: Dictionary) -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history:
		return false
	var content: String = snapshot.resource if snapshot.has("resource") else Images.cache(snapshot)
	if content.is_empty():
		if host.toolbar_status_label: host.toolbar_status_label.text = "Could not cache this image."
		return false
	var existing_screens := host.data_model.ensure_service("StarterGui").get_children()
	var gui: Node = host._ensure_starter_screen_gui()
	if gui == null: return false
	var image_label := State.RobloxDataModelClass.create_instance("ImageLabel", snapshot.title) as TextureRect
	GuiDesign.initialize(image_label, "ImageLabel")
	image_label.texture = snapshot.texture if snapshot.has("texture") else ImageTexture.create_from_image(snapshot.image)
	image_label.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_label.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image_label.size = Vector2(256, 256)
	image_label.set_meta("Image", content)
	var props: Dictionary = image_label.get_meta("roblox_properties", {})
	props.merge({"Image": content, "Size": GuiDesign.record(image_label.size), "BackgroundTransparency": 1.0, "ScaleType": 3}, true)
	image_label.set_meta("roblox_properties", props)
	gui.add_child(image_label, true)
	host._on_data_model_gui_changed()
	host._set_editor_selection([image_label])
	host._refresh_explorer()
	host._show_properties_for_node(image_label)
	preload("res://addons/roblox_studio/studio_gui_history.gd").inserted(host, image_label if gui in existing_screens else gui, "Insert ImageLabel")
	return true

func _insert_local_audio_asset(path: String) -> void:
	var stream := State.AudioFileLoader.load_stream(path, false)
	if stream == null or host.data_model == null:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Could not load audio: %s" % path.get_file()
		return
	var sound := State.RobloxDataModelClass.create_instance("Sound", path.get_basename().get_file()) as AudioStreamPlayer3D
	sound.stream = stream
	sound.set_meta("SoundId", path)
	sound.set_meta("Volume", 1.0)
	sound.set_meta("PlaybackSpeed", 1.0)
	sound.set_meta("Looped", false)
	sound.set_meta("Playing", false)
	sound.set_meta("roblox_properties", {"SoundId": path, "Volume": 1.0, "PlaybackSpeed": 1.0, "Looped": false, "Playing": false})
	var selected: Node = host._get_selected_editor_node()
	var parent: Node = selected if selected is MeshInstance3D and not bool(selected.get_meta("is_roblox_service", false)) else host.data_model.ensure_service("SoundService")
	parent.add_child(sound, true)
	sound.position = Vector3.ZERO
	host._set_editor_selection([sound])
	host._refresh_explorer()
	host._show_properties_for_node(sound)
	host._commit_editor_history("Insert audio asset")

func _insert_local_video_asset(path: String) -> void:
	var stream := ResourceLoader.load(path) as VideoStream
	if stream == null:
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Could not load video: %s" % path.get_file()
		return
	var gui: Node = host._ensure_starter_screen_gui()
	if gui == null:
		return
	var player := VideoStreamPlayer.new()
	player.name = path.get_basename().get_file()
	player.stream = stream
	player.autoplay = false
	player.position = Vector2(48, 48)
	player.size = Vector2(480, 270)
	player.set_meta("roblox_class", "VideoFrame")
	player.set_meta("Video", path)
	gui.add_child(player, true)
	host._set_editor_selection([player])
	host._on_data_model_gui_changed()
	host._refresh_explorer()
	host._show_properties_for_node(player)
	host._commit_editor_history("Insert video asset")

var _manager: Window

func _open_assets_dialog() -> void:
	if not is_instance_valid(_manager):
		_manager = load("res://scripts/place_editor/studio/asset_manager.gd").new()
		_manager.setup(host)
		host.add_child(_manager)
	_manager.open()

# The Toolbox browser also uses this callback for its existing asset list.
func _on_assets_dialog_item_activated(index: int, list: ItemList) -> void:
	if list == null or index < 0 or index >= list.item_count:
		return
	var entry_variant: Variant = list.get_item_metadata(index)
	if entry_variant is Dictionary:
		host._activate_toolbox_entry(entry_variant as Dictionary)
