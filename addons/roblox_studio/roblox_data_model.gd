@tool
class_name RobloxDataModel
extends Node
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const DeferredPartProperties = preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")

## Live Roblox DataModel for Bobux Studio — NON-DESTRUCTIVE design.
##
## The DataModel is a SEPARATE node tree that mirrors the Roblox service
## hierarchy WITHOUT reparenting the studio's existing world container:
##
##   game (RobloxDataModel, plain Node, sibling of World3D)
##   ├── Players           (Node)
##   ├── Lighting          (Node)
##   ├── ReplicatedFirst   (Node)
##   ├── ReplicatedStorage (Node)
##   ├── ServerScriptService (Node)
##   ├── ServerStorage     (Node)
##   ├── StarterGui        (CanvasLayer — GUI preview)
##   ├── StarterPack       (Node)
##   ├── StarterPlayer     (Node) → StarterPlayerScripts
##   ├── Teams             (Node)
##   ├── SoundService      (Node)
##   └── TextChatService   (Node)
##
## Workspace is NOT a child of the DataModel. Instead the studio's
## `placement_parent` (the real "Blocks" container that holds every Part) is
## registered as a **workspace alias**. The Explorer recurses into that alias
## to display parts, but the node itself never moves — so the camera, physics
## picking, LuaScriptEngine path resolution, save/load and the RBXL importer
## all keep working unchanged.

const SERVICE_GROUP := "roblox_services"
const ROBLOX_CLASS_META := "roblox_class"
const WORKSPACE_ROOT_META := "_bobux_workspace_data_model"

## Ordered list of Roblox services shown in the Explorer, matching the order
## Roblox Studio uses (top → bottom). Workspace is intentionally first.
const DEFAULT_SERVICES := [
	"Workspace",
	"Players",
	"Lighting",
	"MaterialService",
	"ReplicatedFirst",
	"ReplicatedStorage",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPack",
	"StarterPlayer",
	"SoundService",
	"TextChatService",
	"RunService",
	"TweenService",
	"Debris",
	"CollectionService",
	"DataStoreService",
	"UserInputService",
	"ContextActionService",
	"MarketplaceService",
	"BadgeService",
	"InsertService",
	"PhysicsService",
]

## Services that should exist as 3D nodes (so parts/decals/lights can live in
## world space). Everything else is a plain Node container. Workspace is
## excluded — it is aliased, not created.
const SERVICE_3D := ["Lighting"]

## Services that own GUI trees and render through a CanvasLayer overlay.
const SERVICE_CANVAS_LAYER := ["StarterGui"]

var workspace_alias: Node3D = null
var lighting: Node3D = null
var starter_gui: CanvasLayer = null
var starter_player: Node = null

var _services: Dictionary = {} # service_name -> Node
var _initialized: bool = false
var _authored_ref_counter: int = 0


func _ready() -> void:
	if not _initialized:
		_initialize()


func _initialize() -> void:
	if not _initialized:
		_initialized = true
		name = "RobloxDataModel"
		add_to_group(SERVICE_GROUP)
		set_meta(ROBLOX_CLASS_META, "DataModel")

	# Build every NON-Workspace service as a real node. Workspace is registered
	# separately via register_workspace_alias() so we never move placement_parent.
	for service_name in DEFAULT_SERVICES:
		if service_name == "Workspace":
			continue
		var registered_variant: Variant = _services.get(service_name, null)
		if is_instance_valid(registered_variant) and not (registered_variant as Node).is_queued_for_deletion():
			continue
		_services.erase(service_name)
		var existing := get_node_or_null(NodePath(service_name))
		if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
			_services[service_name] = existing
			continue
		var node := _create_service_node(service_name)
		add_child(node, true)
		_services[service_name] = node

	lighting = _valid_service_node("Lighting") as Node3D
	starter_gui = _valid_service_node("StarterGui") as CanvasLayer
	starter_player = _valid_service_node("StarterPlayer")

	# StarterPlayer owns both script templates in Roblox. They are copied to the
	# local player's PlayerScripts and Character when a play session starts.
	if starter_player:
		for container_name in ["StarterPlayerScripts", "StarterCharacterScripts"]:
			if _has_starter_container(starter_player,container_name):
				continue
			var script_container := Node.new()
			script_container.name = container_name
			script_container.set_meta(ROBLOX_CLASS_META, container_name)
			starter_player.add_child(script_container)

func _has_starter_container(parent_: Node, class_name_: String) -> bool:
	for child in InstanceTree.children(parent_):
		if str(child.get_meta(ROBLOX_CLASS_META,""))==class_name_: return true
	return false


func _create_service_node(service_name: String) -> Node:
	var node: Node
	if service_name in SERVICE_CANVAS_LAYER:
		node = CanvasLayer.new()
	elif service_name in SERVICE_3D:
		node = Node3D.new()
	else:
		node = Node.new()
	node.name = service_name
	node.set_meta(ROBLOX_CLASS_META, service_name)
	node.set_meta("is_roblox_service", true)
	node.add_to_group("roblox_service")
	return node


## Register the studio's world container as the Workspace WITHOUT reparenting
## it. The Explorer recurses into this node to display parts. The node itself
## keeps its original parent (World3D), so nothing else in the engine breaks.
func register_workspace_alias(world_container: Node3D) -> void:
	_initialize()
	# The weak reciprocal edge is for script hierarchy reads only. Never move
	# the world or let a replaced/cloned Workspace retain a former room root.
	if is_instance_valid(workspace_alias):
		var old_reference: Variant = workspace_alias.get_meta(WORKSPACE_ROOT_META) if workspace_alias.has_meta(WORKSPACE_ROOT_META) else null
		if old_reference is WeakRef and old_reference.get_ref() == self:
			workspace_alias.remove_meta(WORKSPACE_ROOT_META)
	if is_instance_valid(world_container):
		var previous_reference: Variant = world_container.get_meta(WORKSPACE_ROOT_META) if world_container.has_meta(WORKSPACE_ROOT_META) else null
		var previous_root: Variant = previous_reference.get_ref() if previous_reference is WeakRef else null
		if is_instance_valid(previous_root) and previous_root is RobloxDataModel and previous_root != self and previous_root.get_workspace() == world_container:
			previous_root.register_workspace_alias(null)
		world_container.set_meta(WORKSPACE_ROOT_META, weakref(self))
	workspace_alias = world_container
	# Tag the real container so the Explorer shows it as a Workspace row.
	if world_container != null:
		world_container.set_meta(ROBLOX_CLASS_META, "Workspace")
		if not world_container.has_meta("Name"):
			world_container.set_meta("Name", "Workspace")
		world_container.set_meta("bobux_workspace_alias", true)
		world_container.set_meta("is_roblox_service", true)
		if not world_container.is_in_group("roblox_service"):
			world_container.add_to_group("roblox_service")
		_services["Workspace"] = world_container


## Return the Workspace node (= the studio placement_parent), or null.
func get_workspace() -> Node3D:
	return workspace_alias if is_instance_valid(workspace_alias) and not workspace_alias.is_queued_for_deletion() else null


func get_service(service_name: String) -> Node:
	if service_name == "Workspace":
		return workspace_alias if is_instance_valid(workspace_alias) else null
	_initialize()
	return _valid_service_node(service_name)


func has_service(service_name: String) -> bool:
	if service_name == "Workspace":
		return is_instance_valid(workspace_alias)
	_initialize()
	return _valid_service_node(service_name) != null


## Ensure a service node exists (for services added dynamically, e.g. by the
## RBXL importer or Lua `GetService`). Returns the node.
func ensure_service(service_name: String) -> Node:
	_initialize()
	if service_name == "Workspace":
		return workspace_alias if is_instance_valid(workspace_alias) else null
	var existing := _valid_service_node(service_name)
	if existing != null:
		return existing
	var node := _create_service_node(service_name)
	add_child(node, true)
	_services[service_name] = node
	if service_name == "Lighting" and lighting == null:
		lighting = node
	elif service_name == "StarterGui" and starter_gui == null:
		starter_gui = node
	return node


func _valid_service_node(service_name: String) -> Node:
	var service_variant: Variant = _services.get(service_name, null)
	if not is_instance_valid(service_variant):
		_services.erase(service_name)
		return null
	var service := service_variant as Node
	if service == null or service.is_queued_for_deletion():
		_services.erase(service_name)
		return null
	return service


## Roblox-style GetService — returns the service node, creating it if needed.
func get_service_roblox(service_name: String) -> Node:
	return ensure_service(service_name)


func get_service_names() -> Array[String]:
	var names: Array[String] = []
	for service_name in DEFAULT_SERVICES:
		if has_service(service_name):
			names.append(service_name)
	for service_name_variant in _services.keys():
		var service_name := str(service_name_variant)
		if not names.has(service_name):
			names.append(service_name)
	return names


## Create a Roblox-style instance under a parent node. Mirrors the subset of
## `Instance.new` behavior the studio Explorer needs. Returns the created node.
static func create_instance(class_name_: String, name_: String = "") -> Node:
	var node: Node = null
	match class_name_:
		"Part", "TrussPart", "SpawnLocation", "Seat", "VehicleSeat", \
		"WedgePart", "CornerWedgePart", "MeshPart", "UnionOperation", \
		"NegateOperation", "IntersectOperation":
			var mesh_instance := MeshInstance3D.new()
			var primitive := BoxMesh.new()
			primitive.size = Vector3.ONE
			mesh_instance.mesh = primitive
			if class_name_ == "WedgePart": mesh_instance.mesh = preload("res://addons/rbxl_importer/wedge_mesh_builder.gd").build_wedge(Vector3.ONE)
			elif class_name_ == "CornerWedgePart": mesh_instance.mesh = preload("res://addons/rbxl_importer/wedge_mesh_builder.gd").build_corner_wedge(Vector3.ONE)
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(0.64, 0.64, 0.64, 1.0)
			mesh_instance.material_override = material
			# The constructor material is a fallback for a new blank Part. A
			# manifest or replica must be able to replace it with the authored one.
			mesh_instance.set_meta("bobux_manifest_part_override", true)
			node = mesh_instance
			node.set_meta("anchored", false)
			node.set_meta("can_collide", true)
			node.set_meta("shape_type", "Box")
			node.add_to_group("studio_parts")
		"Model", "WorldModel", "Folder", "Configuration", "Tool", "Accoutrement", "Accessory", "Terrain", "Explosion":
			node = Node3D.new()
		"Humanoid", "Animator", "BodyColors", "Motor6D", "Weld", "WeldConstraint", \
		"StarterPlayerScripts", "StarterCharacterScripts", "PlayerScripts", "Backpack", "PlayerGui":
			node = Node.new()
		"Script", "LocalScript", "ModuleScript":
			node = Node.new()
			node.add_to_group("bobux_scripts")
			node.set_meta("script_type", class_name_)
		"SpotLight":
			node = SpotLight3D.new()
		"PointLight", "SurfaceLight":
			node = OmniLight3D.new()
		"Sound":
			node = AudioStreamPlayer3D.new()
		"Decal", "Texture":
			node = preload("res://addons/roblox_runtime/roblox_face_texture.gd").new()
		"SurfaceAppearance":
			node = preload("res://addons/roblox_runtime/roblox_surface_appearance.gd").new()
		"SelectionBox":
			node = preload("res://addons/roblox_runtime/roblox_selection_box.gd").new()
		"BodyVelocity", "BodyAngularVelocity", "BodyForce", "BodyThrust":
			node = preload("res://addons/roblox_runtime/roblox_velocity_mover.gd").new()
		"HingeConstraint":
			node = load("res://addons/roblox_runtime/roblox_hinge_constraint.gd").new()
		"NoCollisionConstraint":
			node = preload("res://addons/roblox_runtime/roblox_no_collision_constraint.gd").new()
		"ParticleEmitter", "Fire", "Smoke", "Sparkles":
			node = GPUParticles3D.new()
		"Attachment":
			node = Node3D.new()
		"Camera", "ViewportCamera":
			var camera := Camera3D.new()
			camera.fov = 70.0
			camera.transform = Transform3D(Basis(Vector3.RIGHT, PI / 4.0), Vector3(0.0, 10.0, -10.0))
			node = camera
		"ScreenGui", "SurfaceGui", "BillboardGui", "CanvasGroup":
			node = Control.new()
			(node as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
		"Frame", "ViewportFrame":
			node = Panel.new()
		"TextLabel":
			node = Label.new()
		"TextButton":
			node = Button.new()
		"TextBox":
			node = LineEdit.new()
		"ImageLabel":
			node = TextureRect.new()
		"ImageButton":
			node = TextureButton.new()
		"ScrollingFrame":
			node = ScrollContainer.new()
		"UIPageLayout":
			node = preload("res://addons/roblox_runtime/roblox_page_layout.gd").new()
		"UIDragDetector":
			node = preload("res://addons/roblox_runtime/roblox_ui_drag_detector.gd").new()
		"UICorner", "UIStroke", "UIGradient", "UIPadding", "UIScale", \
		"UIListLayout", "UIGridLayout", "UITableLayout", \
		"UIAspectRatioConstraint", "UISizeConstraint", "UITextSizeConstraint":
			node = Node.new()
		"RemoteEvent", "BindableEvent", "RemoteFunction", "BindableFunction":
			node = Node.new()
		"BoolValue", "IntValue", "NumberValue", "StringValue", \
		"Vector3Value", "ObjectValue", "Color3Value", "CFrameValue", "BrickColorValue":
			node = Node.new()
		_:
			node = Node.new()
	node.set_meta(ROBLOX_CLASS_META, class_name_)
	if node is GPUParticles3D:
		preload("res://addons/roblox_runtime/roblox_particles.gd").configure(node)
	if class_name_ == "WorldModel":
		node.set_meta("roblox_properties", {"UseWorkspaceCollisionGroups": false})
	if class_name_ == "UIScale":
		node.set_meta("roblox_properties", {"Scale": 1.0})
	if class_name_ == "SoundGroup":
		node.set_meta("roblox_properties", {"Volume": 0.5})
	if class_name_ == "Team":
		node.set_meta("roblox_properties", {"AutoAssignable": true, "TeamColor": 194})
	node.name = name_ if not name_.is_empty() else class_name_
	if class_name_ == "ProximityPrompt": node.add_to_group("roblox_proximity_prompts")
	if class_name_ == "ClickDetector": node.add_to_group("roblox_click_detectors")
	if class_name_ in ["Tool", "HopperBin"]:
		node.add_to_group("roblox_tools")
		node.set_meta("inventory_source", true)
		node.set_meta("roblox_properties", {
			"Archivable": true,
			"CanBeDropped": true,
			"Enabled": true,
			"ManualActivationOnly": false,
			"RequiresHandle": true,
			"ToolTip": "",
			"TextureId": "",
			"GripPos": [0.0, 0.0, 0.0],
			"GripForward": [0.0, 0.0, -1.0],
			"GripRight": [1.0, 0.0, 0.0],
			"GripUp": [0.0, 1.0, 0.0],
		})
	if node is Control:
		var control := node as Control
		# These are script-owned DataModel instances. The GUI runtime renders
		# their visible counterparts in the correct game viewport. Drawing both
		# made dynamic labels/buttons appear twice and intercept editor input.
		control.visibility_layer = 0
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not class_name_ in ["ScreenGui", "SurfaceGui", "BillboardGui", "CanvasGroup"]:
			control.position = Vector2(32, 32)
			control.size = Vector2(240, 120)
		node.set_meta("roblox_properties", {
			"Visible": true,
			"Enabled": true,
			"Position": {"x": {"scale": 0.0, "offset": control.position.x}, "y": {"scale": 0.0, "offset": control.position.y}},
			"Size": {"x": {"scale": 0.0, "offset": control.size.x}, "y": {"scale": 0.0, "offset": control.size.y}},
		})
	return node


## Determine which service an instance class should live under by default
## (used when adding instances via the Explorer context menu).
static func default_service_for_class(class_name_: String) -> String:
	match class_name_:
		"Script", "ModuleScript":
			return "ServerScriptService"
		"LocalScript":
			return "StarterPlayer"
		"ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel", \
		"TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame", "ViewportFrame", "CanvasGroup":
			return "StarterGui"
		"TextChannel", "TextChatCommand":
			return "TextChatService"
		"Tool", "HopperBin":
			return "StarterPack"
		"Team":
			return "Teams"
		"Sound", "SoundGroup":
			return "SoundService"
		"Part", "Model", "WedgePart", "MeshPart", "Folder", "TrussPart", \
		"SpawnLocation", "Seat", "VehicleSeat", "CornerWedgePart", \
		"UnionOperation", "NegateOperation", "IntersectOperation":
			return "Workspace"
		_:
			return "ReplicatedStorage"


## Walk the whole DataModel (services + the workspace alias) and return every
## node with the given Roblox class.
func find_all_of_class(class_name_: String) -> Array:
	var result: Array = []
	var seen := {}
	for child in InstanceTree.children(self):
		_collect_by_class(child, class_name_, result, seen)
	return result


## Serialize the editable DataModel into the same manifest contract used by
## RBXL import and the game runtime. This is the single persistence boundary
## for authored Scripts, GUI, Tools, remotes, values and storage hierarchy.
func build_manifest(existing_manifest: Dictionary = {}, keep_file_backed_properties: bool = false) -> Dictionary:
	_initialize()
	var manifest := existing_manifest.duplicate(not keep_file_backed_properties)
	var workspace := get_workspace()
	if workspace != null:
		manifest["stud_scale"] = float(workspace.get_meta("roblox_stud_scale", existing_manifest.get("stud_scale", 1.0)))
	var services: Array[Dictionary] = []
	var scripts: Array[Dictionary] = []
	var gui: Array[Dictionary] = []
	var tools: Array[Dictionary] = []
	var instances: Array[Dictionary] = []
	var hierarchy_by_key: Dictionary = {}
	var existing_hierarchy: Array = manifest.get("hierarchy", []) if manifest.get("hierarchy", []) is Array else []
	for edge_variant in existing_hierarchy:
		if not (edge_variant is Dictionary):
			continue
		var edge: Dictionary = edge_variant
		var child_ref := str(edge.get("child", "")).strip_edges()
		var parent_ref := str(edge.get("parent", "")).strip_edges()
		if not child_ref.is_empty():
			hierarchy_by_key[child_ref] = {"parent": parent_ref, "child": child_ref}

	var existing_service_entries: Dictionary = {}
	var existing_services: Array = manifest.get("services", []) if manifest.get("services", []) is Array else []
	for service_variant in existing_services:
		if service_variant is Dictionary:
			var service_data: Dictionary = service_variant
			var service_name := str(service_data.get("name", service_data.get("class", ""))).strip_edges()
			if not service_name.is_empty():
				existing_service_entries[service_name] = service_data

	for service_name in get_service_names():
		var service := get_service(service_name)
		if service == null or not is_instance_valid(service):
			continue
		var prior: Dictionary = existing_service_entries.get(service_name, {})
		if service_name == "Chat" and prior.is_empty() and preload("res://addons/roblox_studio/studio_text_chat.gd").untouched(service):
			continue
		var service_ref := str(prior.get("ref", "")).strip_edges()
		if service_ref.is_empty():
			service_ref = _ensure_node_ref(service)
		else:
			service.set_meta("roblox_ref", service_ref)
		var entry := {
			"ref": service_ref,
			"class": service_name,
			"name": service_name,
			"parent_ref": "",
			"root_ref": service_ref,
			"root_class": service_name,
			"root_name": service_name,
		}
		var properties: Variant = service.get_meta("roblox_properties", prior.get("properties", {}))
		if properties is Dictionary and not properties.is_empty():
			entry["properties"] = properties.duplicate(true)
		services.append(entry)
		_collect_manifest_children(service, service_ref, service_name, service_ref, scripts, gui, tools, instances, hierarchy_by_key, keep_file_backed_properties)

	_collect_installed_roots(existing_manifest, hierarchy_by_key, instances)
	manifest["schema"] = "bobux.roblox_manifest.v2"
	manifest["services"] = services
	manifest["scripts"] = scripts
	manifest["gui"] = gui
	manifest["tools"] = tools
	manifest["instances"] = instances
	manifest["hierarchy"] = hierarchy_by_key.values()
	manifest["total_instances"] = services.size() + scripts.size() + gui.size() + tools.size() + instances.size()
	return manifest


# -1 is the imported DataModel. Only the exact live object indexed for this
# workspace may back a direct non-service record (never find one by name).
func _installed_root_instances() -> Dictionary:
	var world := get_workspace()
	var result := {}
	if world == null: return result
	var index: Variant = world.get_meta("_bobux_manifest_refs", {})
	if not index is Dictionary or index.get("-1") != self: return result
	for child in get_children():
		if child.is_queued_for_deletion() or child.get_meta("is_roblox_service", false) or child.is_in_group("roblox_service"):
			continue
		var ref := str(child.get_meta("roblox_ref", ""))
		if ref.is_empty() or _should_skip_serialized_node(child): continue
		var installed: Variant = index.get(ref)
		if is_instance_valid(installed) and installed == child:
			result[ref] = child
	return result


func _collect_installed_roots(previous: Dictionary, edges: Dictionary, out: Array[Dictionary]) -> void:
	var live := _installed_root_instances()
	if live.is_empty() or not previous.get("instances") is Array: return
	# Source order and root descriptors survive, but the live properties win.
	for row in previous.instances:
		if not row is Dictionary or row.get("parent_ref") != "-1" or row.has("source"): continue
		var ref := str(row.get("ref", ""))
		var child := live.get(ref) as Node
		if child == null or edges.get(ref, {}).get("parent") != "-1": continue
		if child.get_meta(ROBLOX_CLASS_META, "") != row.get("class"): continue
		var record: Dictionary = row.duplicate(false)
		var props: Dictionary = child.get_meta("roblox_properties", {}).duplicate(true)
		# A placeholder Node3D must not add synthetic pose fields to metadata.
		var title := str(child.get_meta("block_name", child.get_meta("Name", child.name)))
		if props.has("Name") or title != record.get("name"):
			props["Name"] = title
		if props.get("Attributes") is Dictionary:
			props["Attributes"] = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode_map(props.Attributes)
		record["properties"] = props
		record["name"] = title
		record["root_name"] = title
		out.append(record)
		live.erase(ref)
		if live.is_empty(): return


func _collect_manifest_children(parent: Node, parent_ref: String, service_name: String, root_ref: String,
		scripts: Array[Dictionary], gui: Array[Dictionary], tools: Array[Dictionary],
		instances: Array[Dictionary], hierarchy_by_key: Dictionary, keep_file_backed_properties: bool) -> void:
	for child in parent.get_children():
		if _should_skip_serialized_node(child):
			continue
		var roblox_class := str(child.get_meta(ROBLOX_CLASS_META, _infer_roblox_class(child))).strip_edges()
		if roblox_class.is_empty():
			roblox_class = "Instance"
		var child_ref := _ensure_node_ref(child)
		var is_workspace_part := service_name == "Workspace" and child.is_in_group("studio_parts")
		if not is_workspace_part:
			var entry := _serialize_manifest_entry(child, roblox_class, child_ref, parent_ref, service_name, root_ref, keep_file_backed_properties)
			if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
				scripts.append(entry)
			elif _is_gui_class(roblox_class):
				gui.append(entry)
			elif roblox_class in ["Tool", "HopperBin"]:
				tools.append(entry)
			else:
				instances.append(entry)
		# A child has exactly one current parent. Old imported edges must not
		# survive a live reparent and move it back when the map is reopened.
		hierarchy_by_key[child_ref] = {"parent": parent_ref, "child": child_ref}
		_collect_manifest_children(child, child_ref, service_name, root_ref, scripts, gui, tools, instances, hierarchy_by_key, keep_file_backed_properties)


func _serialize_manifest_entry(node: Node, roblox_class: String, ref: String, parent_ref: String,
		service_name: String, root_ref: String, keep_file_backed_properties: bool) -> Dictionary:
	var entry := {
		"ref": ref,
		"class": roblox_class,
		"name": str(node.get_meta("block_name", node.get_meta("Name", node.name))),
		"parent_ref": parent_ref,
		"parent_class": str(node.get_parent().get_meta(ROBLOX_CLASS_META, _infer_roblox_class(node.get_parent()))) if node.get_parent() != null else "",
		"root_ref": root_ref,
		"root_class": service_name,
		"root_name": service_name,
		"service_name": service_name,
		"properties": _serialize_node_properties(node, roblox_class),
	}
	if node.has_meta(DeferredPartProperties.STORE_KEY):
		entry[DeferredPartProperties.STORE_KEY] = node.get_meta(DeferredPartProperties.STORE_KEY)
		entry[DeferredPartProperties.OFFSET_KEY] = node.get_meta(DeferredPartProperties.OFFSET_KEY)
		if not keep_file_backed_properties:
			var expanded := DeferredPartProperties.expand_for_save(entry)
			if not expanded.is_empty():
				entry = expanded
	if roblox_class in ["Script", "LocalScript", "ModuleScript"]:
		var source := str(node.get_meta("code", node.get_meta("lua_source", "")))
		entry["source"] = source
		entry["source_length"] = source.length()
		for key in ["original_source", "compatibility_upgrade", "compatibility_source_sha256"]:
			if node.has_meta(key): entry[key] = node.get_meta(key)
		entry["disabled"] = not preload("res://addons/roblox_runtime/roblox_script_execution.gd").enabled(node)
	return entry


func _serialize_node_properties(node: Node, roblox_class: String, expand_archived: bool = false, deep_copy: bool = true) -> Dictionary:
	var properties: Dictionary = {}
	if node.get_meta("roblox_properties", {}) is Dictionary:
		var authored: Dictionary = DeferredPartProperties.read_on_node(node) if expand_archived else node.get_meta("roblox_properties", {})
		properties = authored.duplicate(deep_copy)
	properties["Name"] = str(node.get_meta("block_name", node.get_meta("Name", node.name)))
	if properties.get("Attributes") is Dictionary:
		properties["Attributes"] = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode_map(properties.Attributes)
	if node.has_method("serializable_properties") and roblox_class in ["Decal","Texture"]:
		var face_props:Dictionary=node.serializable_properties()
		face_props.merge(properties,false)
		return face_props
	if node is MeshInstance3D:
		properties["Anchored"] = bool(node.get_meta("anchored", properties.get("Anchored", true)))
		properties["CanCollide"] = bool(node.get_meta("can_collide", properties.get("CanCollide", true)))
		properties["Transparency"] = float(node.get_meta("transparency", properties.get("Transparency", 0)))
		var material := node.get_active_material(0) as StandardMaterial3D if node.mesh != null else null
		if node.has_meta("bobux_color") or properties.has("Color") or properties.has("BrickColor") or material != null:
			var authored: Color = preload("res://addons/rbxl_importer/material_cache.gd").part_color_from_properties(properties) if properties.has("Color") or properties.has("BrickColor") else material.albedo_color if material != null else Color.WHITE
			var color: Color = node.get_meta("bobux_color", authored)
			properties["Color"] = [color.r, color.g, color.b]
		if node.has_meta("bobux_mesh_bxms_asset"):
			properties["BobuxMeshBxmsAsset"] = str(node.get_meta("bobux_mesh_bxms_asset"))
			properties.erase("BobuxMeshResource")
		elif node.has_meta("bobux_mesh_resource_asset"): properties["BobuxMeshResource"] = str(node.get_meta("bobux_mesh_resource_asset"))
	if node is Node3D:
		var node_3d := node as Node3D
		properties["BobuxPosition"] = [node_3d.position.x, node_3d.position.y, node_3d.position.z]
		properties["BobuxRotation"] = [node_3d.rotation_degrees.x, node_3d.rotation_degrees.y, node_3d.rotation_degrees.z]
		properties["BobuxSize"] = [node_3d.scale.x, node_3d.scale.y, node_3d.scale.z]
		if roblox_class == "Model":
			preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd").store(node_3d, properties)
		if node is Camera3D:
			properties["FieldOfView"] = node.fov
		if node is GPUParticles3D:
			for key in ["Size", "Heat", "RiseVelocity", "Opacity", "Rate"]:
				if node.has_meta(key): properties[key] = node.get_meta(key)
			properties["Enabled"] = node.emitting
	if node is Control:
		var control := node as Control
		properties["Visible"] = control.visible
		# The hidden DataModel has no screen dimensions. Keep authored scale terms.
		if not properties.has("Position"): properties["Position"] = _udim2_from_control_vector(control.position)
		if not properties.has("Size"): properties["Size"] = _udim2_from_control_vector(control.size)
		if not properties.has("AnchorPoint"): properties["AnchorPoint"] = [0.0, 0.0]
		properties["Rotation"] = control.rotation_degrees
		if not properties.has("ZIndex"): properties["ZIndex"] = control.z_index
	if node is Label:
		properties["Text"] = (node as Label).text
	elif node is Button:
		properties["Text"] = (node as Button).text
	elif node is LineEdit:
		properties["Text"] = (node as LineEdit).text
	if roblox_class.ends_with("Value"):
		if node.has_meta("Value"):
			properties["Value"] = node.get_meta("Value")
		elif node.has_meta("value"):
			properties["Value"] = node.get_meta("value")
		else:
			properties["Value"] = null
	return properties


func _udim2_from_control_vector(value: Vector2) -> Dictionary:
	return {
		"x": {"scale": 0.0, "offset": value.x},
		"y": {"scale": 0.0, "offset": value.y},
	}


func _ensure_node_ref(node: Node) -> String:
	var ref := str(node.get_meta("roblox_ref", "")).strip_edges()
	if not ref.is_empty():
		return ref
	_authored_ref_counter += 1
	ref = "bobux_%d_%d" % [Time.get_ticks_usec(), _authored_ref_counter]
	node.set_meta("roblox_ref", ref)
	return ref


func _should_skip_serialized_node(node: Node) -> bool:
	if node.has_meta("_studio_inherited_chat_config") and preload("res://addons/roblox_studio/studio_text_chat.gd").untouched(node): return true
	if node.has_method("face_property"): return false
	if bool(node.get_meta("bobux_runtime_generated", false)) or bool(node.get_meta("roblox_face_decal", false)):
		return true
	if node.name in ["SelectionBody", "CollisionBody", "SpecialVisuals", "SelectionBody3D"]:
		return true
	return false


func _infer_roblox_class(node: Node) -> String:
	if node == null:
		return "Instance"
	if node.is_in_group("bobux_scripts"):
		return str(node.get_meta("script_type", "Script"))
	if node.is_in_group("studio_parts") or node is MeshInstance3D:
		return str(node.get_meta("roblox_class", "Part"))
	if node is CanvasLayer:
		return "ScreenGui"
	if node is Button:
		return "TextButton"
	if node is Label:
		return "TextLabel"
	if node is LineEdit:
		return "TextBox"
	if node is TextureRect:
		return "ImageLabel"
	if node is TextureButton:
		return "ImageButton"
	if node is ScrollContainer:
		return "ScrollingFrame"
	if node is Control:
		return "Frame"
	if node is Node3D:
		return "Model"
	return "Instance"


func _is_gui_class(roblox_class: String) -> bool:
	return roblox_class in [
		"ScreenGui", "SurfaceGui", "BillboardGui", "CanvasGroup", "Frame",
		"TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton",
		"ScrollingFrame", "ViewportFrame", "VideoFrame", "UICorner", "UIStroke",
		"UIGradient", "UIPadding", "UIScale", "UIListLayout", "UIGridLayout",
		"UITableLayout", "UIPageLayout", "UIDragDetector", "UIAspectRatioConstraint",
		"UISizeConstraint", "UITextSizeConstraint",
	]


func _collect_by_class(node: Node, class_name_: String, out: Array, seen: Dictionary) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion(): return
	var id := node.get_instance_id()
	if seen.has(id): return
	seen[id] = true
	if str(node.get_meta(ROBLOX_CLASS_META, "")) == class_name_:
		out.append(node)
	for child in InstanceTree.children(node):
		_collect_by_class(child, class_name_, out, seen)


## Reset the non-Workspace services to a clean state (used by RBXL import /
## New map). The workspace alias and its children stay under Studio ownership.
## Authored referents belong to the discarded document, including the alias.
func clear_services(replacing_studio_document: bool = false) -> void:
	_initialize()
	# Direct imported roots don't belong to the registered service subtrees.
	# Drop only these exact document-bound nodes on Studio document replacement.
	if replacing_studio_document:
		for node in _installed_root_instances().values():
			remove_child(node)
			node.free()
	for service_name in _services.keys():
		var service := _valid_service_node(str(service_name))
		if service == null:
			continue
		if service_name == "Teams":
			_services.erase(service_name)
			remove_child(service)
			service.free()
			continue
		if service.has_meta("roblox_ref"):
			service.remove_meta("roblox_ref")
		if service_name == "Lighting" and service.has_meta(&"_bobux_lighting_watch"):
			# Disconnect the Studio-only observer before a bulk manifest install.
			# A document switch is not an edit to the old map's lighting.
			var callback: Callable = service.get_meta(&"_bobux_lighting_watch")
			if service.child_order_changed.is_connected(callback):
				service.child_order_changed.disconnect(callback)
			service.remove_meta(&"_bobux_lighting_watch")
		if replacing_studio_document and service_name == "Players":
			# An old document's delay must not become a new place's default.
			if service.has_meta("RespawnTime"): service.remove_meta("RespawnTime")
			var timing: Variant = service.get_meta("roblox_properties", {})
			if timing is Dictionary and timing.has("RespawnTime"):
				var kept: Dictionary = timing.duplicate(false)
				kept.erase("RespawnTime")
				service.set_meta("roblox_properties", kept)
		if replacing_studio_document and service_name == "StarterPlayer":
			# Do not inherit a place-specific speed when the new map omits it.
			if service.has_meta("CharacterWalkSpeed"): service.remove_meta("CharacterWalkSpeed")
			var prior_settings: Variant = service.get_meta("roblox_properties", {})
			if prior_settings is Dictionary and prior_settings.has("CharacterWalkSpeed"):
				var remaining: Dictionary = prior_settings.duplicate(false)
				remaining.erase("CharacterWalkSpeed")
				service.set_meta("roblox_properties", remaining)
		if replacing_studio_document and service_name in ["StarterGui", "Lighting"] and service.has_meta("roblox_properties"):
			service.remove_meta("roblox_properties")
		if replacing_studio_document and service_name in ["TextChatService", "Chat"]:
			if service.has_meta("roblox_properties"): service.remove_meta("roblox_properties")
			for key in preload("res://addons/roblox_studio/studio_text_chat.gd").DEFAULTS[service_name]:
				if service.has_meta(key): service.remove_meta(key)
		if service_name == "Workspace":
			continue
		for child in service.get_children():
			if is_instance_valid(child):
				service.remove_child(child)
				child.free()
	_initialize()
	starter_player = _valid_service_node("StarterPlayer")
	if starter_player != null and is_instance_valid(starter_player):
		for container_name in ["StarterPlayerScripts", "StarterCharacterScripts"]:
			if _has_starter_container(starter_player,container_name):
				continue
			var script_container := Node.new()
			script_container.name = container_name
			script_container.set_meta(ROBLOX_CLASS_META, container_name)
			starter_player.add_child(script_container)
