extends RefCounted
## One editor insertion path for the ribbon, viewport, Explorer and Toolbox.
## Do not change the low-level block factory: RBXL and saved maps supply their own transforms.

const Geometry = preload("res://addons/roblox_studio/studio_part_geometry.gd")
const TreeEdit = preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached = preload("res://addons/roblox_studio/studio_detached_instance.gd")
const StoragePreview = preload("res://addons/roblox_studio/studio_storage_preview.gd")


static func create(host: Node, shape: String, centered: bool, parent: Node = null, requested_class: String = "", position: Variant = null) -> MeshInstance3D:
	if host._is_studio_editing_locked() or shape == "Select":
		return null
	if parent == null:
		parent = host.placement_parent if host.placement_parent != null else host
	var primitive := Geometry.SHAPES.has(shape)
	var explicit := not requested_class.is_empty()
	var class_name_ := requested_class
	if not explicit:
		class_name_ = "Part" if primitive else shape
	var basis := Geometry.default_basis(host, shape)
	# Resolve the target *before* parenting; never raycast against the new mesh.
	if position == null and centered and primitive:
		position = Geometry.column_position(host, shape)
	if position == null:
		var hit := Geometry.surface(host, centered, 10.0, host.studio_viewport_mouse_position)
		position = Geometry.drop_position(host, hit, shape)
	var color: Color = Color("#A3A2A5") if explicit else host.current_color
	var material: String = "Plastic" if explicit else host.current_material_type
	if shape == "Water":
		color = Color(0.12, 0.55, 0.92, 0.72)
		material = "Water"
	elif shape == "Spawn" and explicit:
		color = Color("#60D860")
	var label := preload("res://addons/roblox_studio/studio_instance_names.gd").suggest(host, parent, class_name_)
	var part: MeshInstance3D = host._build_block_instance(shape, color, material, 0.0, shape != "Water", label)
	part.name = label
	if explicit or primitive:
		part.set_meta("roblox_class", class_name_)
	else:
		class_name_ = str(part.get_meta("roblox_class", "Part"))
	if primitive:
		part.set_meta("anchored", false)
		part.set_meta("roblox_properties", {"TopSurface": 0, "BottomSurface": 0, "Anchored": false, "CanCollide": true})
		Geometry.set_shape(part, shape)
	if shape in ["Cone", "Wedge", "CornerWedge", "Truss"]:
		host._ensure_mesh_materials_double_sided(part)
	if class_name_ == "TrussPart":
		# Truss is not a Shape enum primitive. A new one still starts free,
		# so the first Anchor click fixes it instead of releasing it.
		part.set_meta("anchored", false)
		part.set_meta("roblox_properties", {"Anchored": false, "CanCollide": true})
		part.add_to_group("roblox_climbable")
		part.set_meta("climbable", true)
	elif class_name_ in ["Seat", "VehicleSeat"]:
		part.add_to_group("roblox_seat")
	parent.add_child(part, true)
	part.global_transform = Transform3D(basis, position)
	if host.data_model != null:
		host.data_model._ensure_node_ref(part)
	host._update_block_collision(part)
	# A newly attached Part had no previous parent. Apply the same editor
	# suppression as a move into storage, including nested Folders/Models.
	var stored := StoragePreview.in_storage(part)
	if stored:
		StoragePreview.moved(host, part, null)
	host._set_selection([part])
	host._refresh_explorer()
	# A hidden template must not support the next Home > Part placement.
	if centered and primitive and not stored:
		Geometry.remember_column(host, part)
	else:
		host.remove_meta("studio_insert_column")
	record(host, part, "Insert %s" % (class_name_ if explicit else shape))
	return part


static func record(host: Node, node: Node, label: String) -> void:
	if host.is_restoring_history or host.studio_playtest_active:
		return
	if host.data_model == null:
		host._commit_editor_history(label)
		return
	var change := {"node": TreeEdit._endpoint(host, node), "state": TreeEdit._state(host, node), "owner": Detached.acquire(node)}
	host._commit_editor_history(label)
	host.undo_history[-1]["creation_edit"] = [change]
