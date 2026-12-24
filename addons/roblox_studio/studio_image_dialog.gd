extends ConfirmationDialog
## Select the destination explicitly before touching the document. Preview
## uses the exact byte snapshot that will be included in the saved place.
const Images := preload("res://addons/roblox_studio/studio_image_file.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Model := preload("res://addons/roblox_studio/roblox_data_model.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Dims := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const NAMES := ["Right", "Top", "Back", "Left", "Bottom", "Front"]
const SELECT_HINT := "Select one rectangular Part in Workspace first."
var host: Node
var part_id := 0
var source: Dictionary
var image_mode := OptionButton.new()
var face := OptionButton.new()
var hint := Label.new()
var tiles := HBoxContainer.new()
var width_input := SpinBox.new()
var height_input := SpinBox.new()
var preview := Control.new()
var pixels: Texture2D


static func target(studio: Node) -> MeshInstance3D:
	if not is_instance_valid(studio) or not is_instance_valid(studio.placement_parent):
		return null
	var selected: Array = studio.editor_selection.get_nodes()
	if selected.size() != 1: return null
	var part := selected[0] as Node
	if not is_instance_valid(part) or part.is_queued_for_deletion(): return null
	if part is Face: part = part.get_parent()
	if not part is MeshInstance3D or not part.mesh is BoxMesh or not part.is_inside_tree() \
			or part.is_queued_for_deletion() or not part.is_in_group("studio_parts") \
			or not studio.placement_parent.is_ancestor_of(part):
		return null
	return part


static func toward_camera(part: MeshInstance3D, camera: Camera3D) -> int:
	if not is_instance_valid(camera) or is_zero_approx(part.global_basis.determinant()):
		return 5
	var bounds := part.mesh.get_aabb()
	var direction := camera.global_position - part.to_global(bounds.get_center())
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		direction = camera.global_basis.z
	# Trace the center ray back to the camera in local normalized box space.
	# This still favors the visible top of a very wide/thin, rotated Part.
	var ray := (part.global_basis.inverse() * direction) / bounds.size.abs().max(Vector3.ONE * 0.0001)
	var best := 5
	for index in 6:
		if ray.dot(Face.NORMALS[index]) > ray.dot(Face.NORMALS[best]):
			best = index
	return best


func open(studio: Node, part: MeshInstance3D, snapshot: Dictionary, label: String, on_part_only: bool) -> void:
	host = studio
	part_id = part.get_instance_id()
	source = snapshot
	name = "StudioImageOnPart"
	title = "Image on Part"
	exclusive = true
	theme = studio.theme
	host.add_child(self, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	pixels = source.get("texture")
	if pixels == null:
		pixels = ImageTexture.create_from_image(source.image)
	preview.name = "FacePreview"
	preview.custom_minimum_size = Vector2(108, 108)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.clip_contents = true
	preview.draw.connect(_draw_preview)
	left.add_child(preview)
	var filename := _label(left, label)
	filename.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	filename.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	filename.tooltip_text = label
	_label(left, "%d × %d px" % [pixels.get_width(), pixels.get_height()])
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 204
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)
	var parent := _label(right, "Target: " + str(part.get_meta("Name", part.name)))
	parent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	parent.tooltip_text = parent.text
	image_mode.name = "ImageMode"
	image_mode.accessibility_name = "Insert as"
	image_mode.add_item("Decal · Stretch to face")
	image_mode.add_item("Texture · Repeat")
	if not on_part_only: image_mode.add_item("ImageLabel · Screen UI")
	image_mode.item_selected.connect(_refresh)
	image_mode.fit_to_longest_item = false
	right.add_child(image_mode)
	face.name = "ImageFace"
	face.accessibility_name = "Part face"
	var automatic := toward_camera(part, host.camera)
	var chosen: Node = host._get_selected_editor_node()
	if chosen is Face: automatic = int(chosen.face_property("Face"))
	for id in [5, 2, 1, 4, 3, 0]:
		face.add_item("Face: " + NAMES[id], id)
	face.select(face.get_item_index(automatic))
	face.item_selected.connect(_refresh)
	right.add_child(face)
	right.add_child(tiles)
	for field: SpinBox in [width_input, height_input]:
		field.name = "StudsPerTileU" if field == width_input else "StudsPerTileV"
		field.accessibility_name = field.name
		field.tooltip_text = "Tile width in studs" if field == width_input else "Tile height in studs"
		field.prefix = "U" if field == width_input else "V"
		field.min_value = 0.01
		field.max_value = 4096
		field.step = 0.01
		field.value = 2.0
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value_changed.connect(_refresh)
		tiles.add_child(field)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.custom_minimum_size.y = 48
	right.add_child(hint)
	confirmed.connect(_insert)
	canceled.connect(queue_free)
	_refresh()
	popup_centered_clamped(Vector2i(486, 258), 0.95)
	face.grab_focus()


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	parent.add_child(label)
	return label


func _refresh(_value: Variant = null) -> void:
	face.visible = image_mode.selected != 2
	tiles.visible = image_mode.selected == 1
	hint.text = ["One image fills the selected face. Its proportions follow the Part.",
			"Width (U) and height (V) of one repeat in studs. Adjust offsets later in Properties.",
			"Creates a screen image in StarterGui, not on this Part."][image_mode.selected]
	ok_button_text = ["Insert Decal", "Insert Texture", "Insert ImageLabel"][image_mode.selected]
	preview.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED if image_mode.selected == 1 else CanvasItem.TEXTURE_REPEAT_DISABLED
	preview.queue_redraw()


func _draw_preview() -> void:
	var part := instance_from_id(part_id) as MeshInstance3D
	if part == null or part.mesh == null: return
	var span := pixels.get_size()
	if image_mode.selected != 2:
		span = Face.face_dimensions(face.get_selected_id(), Dims.read(part, host._get_workspace_stud_scale()))
	if span.x <= 0 or span.y <= 0: return
	var extent := span * minf(preview.size.x / span.x, preview.size.y / span.y)
	var origin := (preview.size - extent) * 0.5
	# Transparent areas show a checker, not a solid rectangle.
	preview.draw_rect(Rect2(origin, extent), Color("#E0E5EC"))
	for y in ceili(extent.y / 10.0):
		for x in ceili(extent.x / 10.0):
			if (x + y) % 2:
				var p := Vector2(x, y) * 10
				preview.draw_rect(Rect2(origin + p, (extent - p).min(Vector2(10, 10))), Color.WHITE)
	var repeats := span / Vector2(width_input.value, height_input.value) if image_mode.selected == 1 else Vector2.ONE
	# Single repeat-enabled quad, never thousands of preview tiles.
	preview.draw_texture_rect_region(pixels, Rect2(origin, extent), Rect2(Vector2.ZERO, pixels.get_size() * repeats), Color.WHITE, false, false)


func _insert() -> void:
	if is_queued_for_deletion(): return
	queue_free()
	if not is_instance_valid(host) or host._is_studio_editing_locked() or host.is_restoring_history or not is_instance_valid(host.data_model):
		return
	var part := target(host)
	if part == null or part.get_instance_id() != part_id:
		_note("The selection changed. Select the Part again.")
		return
	if image_mode.selected == 2:
		host._local_assets_controller.insert_gui_snapshot(source)
		return
	if image_mode.selected not in [0, 1] or face.get_selected_id() not in range(6): return
	var content := Images.cache(source)
	if content.is_empty():
		_note("Could not save an exact local copy. No image was added.")
		return
	var kind := "Texture" if image_mode.selected == 1 else "Decal"
	var layer := 1
	for child in part.get_children():
		if child is Face and child.face_property("Face") == face.get_selected_id():
			layer = maxi(layer, mini(2147483647, int(child.face_property("ZIndex")) + 1))
	var node := Model.create_instance(kind, kind) as Face
	node.write_face_property("Texture", content)
	node.write_face_property("Face", face.get_selected_id())
	node.write_face_property("ZIndex", layer)
	if kind == "Texture":
		node.write_face_property("StudsPerTileU", width_input.value)
		node.write_face_property("StudsPerTileV", height_input.value)
	node.add_to_group("studio_runtime_objects")
	host.data_model._ensure_node_ref(part)
	host.data_model._ensure_node_ref(node)
	part.add_child(node, true)
	node.set_meta("Name", str(node.name))
	if host.roblox_explorer != null: host.roblox_explorer.request_reveal([node])
	host._refresh_explorer()
	host._set_editor_selection([node])
	host._show_properties_for_node(node)
	# Non-geometry edit: keep the exact live layer and parent identity, not a
	# new copy of every block in the scene.
	History.inserted(host, node, "Insert " + kind)
	_note("%s added to %s · %s. Change Face in Properties." % [kind, part.name, NAMES[face.get_selected_id()]])


func _note(message: String) -> void:
	if host.toolbar_status_label: host.toolbar_status_label.text = message
