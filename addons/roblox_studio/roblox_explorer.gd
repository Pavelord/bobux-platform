@tool
class_name RobloxExplorer
extends RefCounted

## Recursive Explorer builder for Bobux Studio.
##
## Walks the live RobloxDataModel node tree and produces a Tree hierarchy that
## matches Roblox Studio's Explorer panel:
##   - Top-level services (Workspace, Players, Lighting, ...) in fixed order.
##   - Each service's children recursed to full depth.
##   - Per-item metadata stores the node instance_id so selection/edits route
##     back to the real node.
##   - Collapsed/expanded state is preserved across rebuilds (Roblox Studio
##     does this; the previous Bobux explorer lost it every refresh).
##   - Icons are picked from a class-name → icon-key table so the tree reads
##     like Roblox (Part, Script, Folder, …) instead of generic Godot icons.

const ROBLOX_CLASS_META := "roblox_class"
const InstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const SERVICE_ORDER := [
	"Workspace", "Players", "Lighting", "MaterialService", "ReplicatedFirst",
	"ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui",
	"StarterPack", "StarterPlayer", "Teams", "SoundService", "TextChatService",
]

# Query-only services are available to scripts through DataModel but Roblox
# Studio does not show them as editable Explorer roots.
const API_ONLY_SERVICES := [
	"RunService", "TweenService", "Debris", "CollectionService",
	"UserInputService", "ContextActionService", "MarketplaceService",
	"BadgeService", "InsertService", "PhysicsService", "DataStoreService",
	"HttpService", "ContentProvider", "GuiService", "LocalizationService",
	"LogService", "PolicyService", "Stats", "TeleportService", "TestService",
	"UserService", "VoiceChatService", "Chat",
]

## TreeItem metadata key that records the Roblox class so context menus and the
## Properties panel can switch on it without re-querying the node.
const META_CLASS_KEY := "roblox_explorer_class"
const META_NODE_ID_KEY := "roblox_explorer_node_id"
const META_IS_SERVICE_KEY := "roblox_explorer_is_service"

## Class name → Godot EditorIcons theme name. When the EditorIcons theme is
## unavailable (exported build) we fall back to no icon, keeping text readable.
const CLASS_ICON := {
	"DataModel": "Window",
	"Workspace": "Node3D",
	"Players": "MultiplayerSpawn",
	"Lighting": "DirectionalLight3D",
	"MaterialService": "Material",
	"ReplicatedFirst": "FileSystem",
	"ReplicatedStorage": "Folder",
	"ServerScriptService": "Script",
	"ServerStorage": "Folder",
	"StarterGui": "Control",
	"StarterPack": "Backpack",
	"StarterPlayer": "CharacterBody3D",
	"StarterPlayerScripts": "Folder",
	"StarterCharacterScripts": "Folder",
	"Player": "CharacterBody3D",
	"PlayerScripts": "Script",
	"PlayerGui": "Control",
	"Backpack": "Backpack",
	"Teams": "ListSelect",
	"Team": "ListSelect",
	"SoundService": "AudioStreamPlayer",
	"TextChatService": "ChatBubble",
	"RunService": "Timer",
	"TweenService": "Animation",
	"Debris": "Timer",
	"CollectionService": "Groups",
	"UserInputService": "InputEvent",
	"ContextActionService": "InputEventAction",
	"MarketplaceService": "AssetLib",
	"BadgeService": "StatusSuccess",
	"InsertService": "Add",
	"PhysicsService": "PhysicsMaterial",

	"Part": "MeshInstance3D",
	"TrussPart": "MeshInstance3D",
	"WedgePart": "MeshInstance3D",
	"CornerWedgePart": "MeshInstance3D",
	"MeshPart": "MeshInstance3D",
	"SpawnLocation": "Marker3D",
	"Seat": "Marker3D",
	"VehicleSeat": "Marker3D",
	"UnionOperation": "MeshInstance3D",
	"NegateOperation": "MeshInstance3D",
	"IntersectOperation": "MeshInstance3D",

	"Model": "Node3D",
	"Folder": "Folder",
	"Configuration": "Folder",
	"Tool": "Backpack",
	"Accessory": "BoneAttachment3D",

	"Script": "Script",
	"LocalScript": "Script",
	"ModuleScript": "ScriptCreateDialog",

	"PointLight": "OmniLight3D",
	"SpotLight": "SpotLight3D",
	"SurfaceLight": "DirectionalLight3D",

	"Sound": "AudioStreamPlayer3D",
	"ParticleEmitter": "GPUParticles3D",
	"Fire": "GPUParticles3D",
	"Smoke": "GPUParticles3D",
	"Sparkles": "GPUParticles3D",

	"Camera": "Camera3D",
	"Attachment": "Position3D",

	"ScreenGui": "Control",
	"SurfaceGui": "Control",
	"BillboardGui": "Control",
	"Frame": "Panel",
	"TextLabel": "Label",
	"TextButton": "Button",
	"TextBox": "LineEdit",
	"ImageLabel": "TextureRect",
	"ImageButton": "TextureButton",
	"ScrollingFrame": "ScrollContainer",

	"RemoteEvent": "Signal",
	"BindableEvent": "Signal",
	"RemoteFunction": "FuncRef",
	"BindableFunction": "FuncRef",

	"BoolValue": "bool",
	"IntValue": "int",
	"NumberValue": "float",
	"StringValue": "String",
	"Vector3Value": "Vector3",
	"ObjectValue": "Object",
	"Color3Value": "Color",
	"CFrameValue": "Transform3D",
	"BrickColorValue": "ColorPick",

	"Sky": "Sky",
	"Atmosphere": "WorldEnvironment",
	"BloomEffect": "WorldEnvironment",
	"SunRaysEffect": "WorldEnvironment",
	"Terrain": "GridMap",
	"Humanoid": "CharacterBody3D",
	"Animator": "AnimationPlayer",
	"BodyColors": "ColorPick",
	"HumanoidDescription": "ResourcePreloader",
	"AnimationController": "AnimationPlayer",
	"Motor6D": "BoneAttachment3D",
	"WeldConstraint": "BoneAttachment3D",
	"Weld": "BoneAttachment3D",
	"HingeConstraint": "HingeJoint3D",
	"BallSocketConstraint": "ConeTwistJoint3D",
	"SpringConstraint": "SpringJoint3D",

	"SelectionBox": "MeshInstance3D",
	"Decal": "Decal",
	"Texture": "TextureRect",
	"SpecialMesh": "MeshInstance3D",
	"BlockMesh": "MeshInstance3D",
	"CylinderMesh": "MeshInstance3D",
}

# The exported Studio cannot access Godot's EditorIcons theme. Use the same
# crisp Lucide SVG family as the Studio toolbar there, with the generated pixel
# icons retained as a fallback for classes without a dedicated glyph.
const RUNTIME_ICON_FILE := {
	"DataModel": "boxes.svg", "Workspace": "box.svg", "Model": "boxes.svg",
	"Folder": "folder-open.svg", "Configuration": "sliders-horizontal.svg",
	"ReplicatedStorage": "folder-open.svg", "ServerStorage": "folder-open.svg",
	"ServerScriptService": "file-code-2.svg", "StarterPlayerScripts": "folder-open.svg",
	"StarterCharacterScripts": "folder-open.svg", "Script": "file-code-2.svg",
	"LocalScript": "file-code-2.svg", "ModuleScript": "file-code-2.svg",
	"Part": "box.svg", "MeshPart": "box.svg", "WedgePart": "box.svg",
	"CornerWedgePart": "box.svg", "TrussPart": "box.svg", "SpawnLocation": "anchor.svg",
	"Sound": "audio.svg", "SoundService": "audio.svg", "PointLight": "circle-dot.svg",
	"SpotLight": "circle-dot.svg", "SurfaceLight": "circle-dot.svg",
	"ScreenGui": "panels-top-left.svg", "Frame": "panels-top-left.svg",
	"TextLabel": "panels-top-left.svg", "TextButton": "panels-top-left.svg",
	"ImageLabel": "images.svg", "ImageButton": "images.svg", "Tool": "briefcase-business.svg",
	"Backpack": "briefcase-business.svg", "Humanoid": "person-standing.svg",
	"Player": "person-standing.svg", "StarterPlayer": "person-standing.svg",
	"Teams": "group.svg", "Team": "group.svg",
	"RemoteEvent": "audio.svg", "RemoteFunction": "audio.svg",
	"BindableEvent": "audio.svg", "BindableFunction": "audio.svg",
}
const RUNTIME_ICON_ROOT := "res://assets/studio/icons/lucide/"


var _collapsed: Dictionary = {} # instance ID -> bool
var _items_by_id: Dictionary = {}
const DEFERRED_CHILD_META := &"bobux_explorer_deferred_child"
var _filter_text: String = ""
var _displaying_search_results := false
var _runtime_icon_cache: Dictionary = {}
var _filter_match_cache: Dictionary = {}
# Direct hits differ from the ancestors kept to show the full hierarchy.
signal search_updated
var search_query := preload("res://addons/roblox_studio/studio_explorer_query.gd").new()
var tag_index := preload("res://addons/roblox_studio/studio_explorer_tag_index.gd").new()
var matched_ids: Array[int] = []
var _direct_matches := {}
var show_runtime: bool = false
var show_insert_buttons: bool = false
var insert_button_icon: Texture2D = null
var expand_hierarchy_when_selecting := true
var increment_names_for_new_instances := false
# Device-local overrides by service class, not by the editable display name.
var service_visibility := {}
var _ancestor_highlights: Array[TreeItem] = []
# Bobux accent, not a sampled native RGB value.
const DESCENDANT_TINT := Color("#EAF3FD")
var _descendant_highlights: Array[TreeItem] = []
var _pending_reveal: Array[int] = []

func shows_service(kind: String) -> bool:
	return bool(service_visibility.get(kind, kind not in API_ONLY_SERVICES))

func set_service_visible(kind: String, enabled: bool) -> void:
	if kind.is_empty(): return
	if enabled == (kind not in API_ONLY_SERVICES):
		service_visibility.erase(kind)
	else:
		service_visibility[kind] = enabled

func request_reveal(nodes: Array) -> void:
	_pending_reveal.clear()
	if not expand_hierarchy_when_selecting: return
	for node in nodes:
		if is_instance_valid(node): _pending_reveal.append(node.get_instance_id())


func set_filter_text(text: String) -> void:
	_filter_text = text.strip_edges().to_lower()
	tag_index.typing = true
	search_query.parse(_filter_text)
	_filter_match_cache.clear()

func remove_node_rows(nodes: Array, parents: Array) -> bool:
	if _displaying_search_results:
		# Search results include ancestor matches derived from descendants.
		return false
	for node: Node in nodes:
		var item: TreeItem = _items_by_id.get(node.get_instance_id())
		if not is_instance_valid(item):
			continue
		var pending: Array[TreeItem] = [item]
		while not pending.is_empty():
			var child_item: TreeItem = pending.pop_back()
			var id := int(child_item.get_meta(META_NODE_ID_KEY, 0))
			if _items_by_id.has(id):
				_collapsed[id] = child_item.collapsed
				_items_by_id.erase(id)
			var child := child_item.get_first_child()
			while child != null:
				pending.append(child)
				child = child.get_next()
		item.get_parent().remove_child(item)
		item.free()
	for parent: Node in parents:
		var parent_item: TreeItem = _items_by_id.get(parent.get_instance_id())
		if not is_instance_valid(parent_item):
			continue
		var marker := parent_item.get_first_child()
		if marker != null and marker.has_meta(DEFERRED_CHILD_META) and not InstanceTree.children(parent).any(_is_visible_tree_child):
			parent_item.remove_child(marker)
			marker.free()
	return true


## Build the visible Explorer hierarchy and leave closed branches deferred.
## Returns the hidden root TreeItem.
func rebuild(tree: Tree, data_model: Node) -> TreeItem:
	if tree == null or data_model == null:
		return null
	if not _displaying_search_results:
		_record_expanded_state(tree)
	_displaying_search_results = not _filter_text.is_empty()
	tag_index.begin_pass(_filter_text, data_model, show_runtime, service_visibility)
	_filter_match_cache.clear()
	_items_by_id.clear()
	_ancestor_highlights.clear()
	_descendant_highlights.clear()
	_direct_matches.clear()
	matched_ids.clear()
	tree.clear()
	# Roblox's Explorer is a single name hierarchy; putting ClassName in a
	# second column made long instance names unreadable in Bobux's narrow dock.
	tree.columns = 1
	tree.set_column_expand(0, true)
	tree.hide_root = true
	var hidden_root := tree.create_item()

	# Presentation order is separate from the logical object graph. A renamed
	# service keeps its class-keyed registry identity and appears only once.
	var logical_children := InstanceTree.children(data_model)
	var eligible := {}
	for child in logical_children:
		eligible[child.get_instance_id()] = true
	var shown := {}
	for service_name in SERVICE_ORDER:
		if not shows_service(service_name): continue
		var service: Node = null
		if data_model.has_method("get_service"):
			var resolved_service: Variant = data_model.call("get_service", service_name)
			if resolved_service is Node:
				service = resolved_service as Node
		else:
			service = data_model.get_node_or_null(service_name)
		if not is_instance_valid(service) or not eligible.has(service.get_instance_id()):
			continue
		var service_id := service.get_instance_id()
		if shown.has(service_id) or not _subtree_matches_filter(service):
			continue
		var service_class := str(service.get_meta(ROBLOX_CLASS_META, service_name))
		var item := _create_item(hidden_root, service, _display_name(service, service_class), true, service_class)
		shown[service_id] = true
		_prepare_children(item, service)
	# Extra services use class-based visibility, never their mutable Name.
	for child in logical_children:
		if shown.has(child.get_instance_id()):
			continue
		var child_class := str(child.get_meta(ROBLOX_CLASS_META, _infer_class(child)))
		if not shows_service(child_class):
			continue
		if not bool(child.get_meta("is_roblox_service", false)):
			continue
		if not _subtree_matches_filter(child):
			continue
		var item := _create_item(hidden_root, child, _display_name(child, child_class), true, child_class)
		shown[child.get_instance_id()] = true
		_prepare_children(item, child)
	tag_index.collecting = false
	search_updated.emit()
	return hidden_root


func _is_visible_tree_child(child: Node) -> bool:
	if not show_runtime and bool(child.get_meta("bobux_runtime_generated", false)):
		return false
	if bool(child.get_meta("bobux_runtime_generated", false)) and not child.has_meta(ROBLOX_CLASS_META):
		return false
	if bool(child.get_meta("bobux_internal_editor_visual", false)):
		return false
	# Selection/render helpers are not editable Roblox Instances.
	return str(child.name) not in ["SelectionBody", "CollisionBody", "SpecialVisuals", "SelectionBody3D"]


func _prepare_children(item: TreeItem, node: Node) -> void:
	if not item.collapsed:
		_populate_children(item, node)
		return
	for child in InstanceTree.children(node):
		if _is_visible_tree_child(child):
			var placeholder := item.create_child()
			placeholder.set_meta(DEFERRED_CHILD_META, true)
			placeholder.set_selectable(0, false)
			break


func populate_deferred_children(item: TreeItem) -> void:
	var placeholder := item.get_first_child()
	if placeholder == null or not placeholder.has_meta(DEFERRED_CHILD_META):
		return
	item.remove_child(placeholder)
	placeholder.free()
	var node := instance_from_id(int(item.get_meta(META_NODE_ID_KEY, 0))) as Node
	if is_instance_valid(node):
		_populate_children(item, node)


func _populate_children(parent_item: TreeItem, parent_node: Node) -> void:
	var children := InstanceTree.children(parent_node)
	children.sort_custom(func(a: Node, b: Node) -> bool:
		var order_ = preload("res://addons/roblox_studio/studio_explorer_order.gd")
		var a_rank: int = order_.rank(str(a.get_meta(ROBLOX_CLASS_META, _infer_class(a))))
		var b_rank: int = order_.rank(str(b.get_meta(ROBLOX_CLASS_META, _infer_class(b))))
		if a_rank != b_rank: return a_rank < b_rank
		var a_name := InstanceTree.name_of(a)
		var b_name := InstanceTree.name_of(b)
		return a_name < b_name if a_name != b_name else a.get_index() < b.get_index()
	)
	for child in children:
		if not _is_visible_tree_child(child):
			continue
		if not _subtree_matches_filter(child):
			continue
		var roblox_class := str(child.get_meta(ROBLOX_CLASS_META, _infer_class(child)))
		var item := _create_item(parent_item, child, _display_name(child, roblox_class), false, roblox_class)
		_prepare_children(item, child)


# Update only the affected row. Search filters, if active, must be re-evaluated.
func refresh_script_row(node: Node) -> bool:
	if _displaying_search_results: return false
	if not is_instance_valid(node) or node.get_meta("roblox_class", "") not in ["Script","LocalScript"]: return true
	var row := _items_by_id.get(node.get_instance_id()) as TreeItem
	if is_instance_valid(row): _style_script(row, node)
	return true


func _style_script(row: TreeItem, node: Node) -> void:
	if preload("res://addons/roblox_runtime/roblox_script_execution.gd").enabled(node):
		row.clear_custom_color(0)
		row.set_icon_modulate(0, Color.WHITE)
	else:
		row.set_custom_color(0, Color("#B5B5B5"))
		row.set_icon_modulate(0, Color("#B5B5B5"))


func _create_item(parent_item: TreeItem, node: Node, display: String, is_service: bool, roblox_class: String = "") -> TreeItem:
	var item: TreeItem = parent_item.create_child()
	item.set_text(0, display)
	item.set_metadata(0, node.get_instance_id())
	item.set_meta(META_NODE_ID_KEY, node.get_instance_id())
	_items_by_id[node.get_instance_id()] = item
	if roblox_class.is_empty():
		roblox_class = str(node.get_meta(ROBLOX_CLASS_META, _infer_class(node)))
	item.set_meta(META_CLASS_KEY, roblox_class)
	item.set_meta(META_IS_SERVICE_KEY, is_service)
	item.set_custom_minimum_height(20)
	item.set_icon_max_width(0,16)
	# Auto-tooltip shows only a clipped name. Hover must not produce a large
	# debug hierarchy/class/source-role overlay over ordinary Explorer rows.
	item.set_tooltip_text(0, "")
	_apply_icon(item, roblox_class)
	if roblox_class == "Team":
		var brick := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
		var team_color := brick.number(node.get_meta("TeamColor", node.get_meta("roblox_properties", {}).get("TeamColor", 194)))
		item.set_icon_modulate(0, brick.color(team_color))
	if roblox_class in ["Script", "LocalScript"]:
		_style_script(item, node)
	if show_insert_buttons and insert_button_icon != null:
		item.add_button(0, insert_button_icon, 1, true, "Insert Object")
		# Keep rows uncluttered; studio.gd reveals this glyph on the hovered row.
		item.set_button_color(0, 0, Color(0, 0, 0, 0))
	item.set_selectable(0, true)
	item.set_editable(0, false) # rename handled via dialog (F2), not inline edit

	# Preserve expansion state across rebuilds.
	var node_id := node.get_instance_id()
	if _collapsed.has(node_id):
		item.collapsed = bool(_collapsed[node_id])
	else:
		# First time we see this node: collapse non-Workspace services by
		# default (matches Roblox Studio's initial Explorer state).
		item.collapsed = roblox_class != "Workspace"
	if not _filter_text.is_empty():
		item.collapsed = false
		if _direct_matches.has(node_id):
			matched_ids.append(node_id)
		else:
			item.set_custom_color(0, Color("#748291"))
	return item


func _subtree_matches_filter(node: Node) -> bool:
	if _filter_text.is_empty():
		return true
	var node_id := node.get_instance_id()
	if _filter_match_cache.has(node_id):
		return bool(_filter_match_cache[node_id])
	if tag_index.collecting: tag_index.visit(node)
	var roblox_class := str(node.get_meta(ROBLOX_CLASS_META, _infer_class(node)))
	var display := _display_name(node, roblox_class)
	var found := search_query.matches(node, display, roblox_class)
	if found:
		_direct_matches[node_id] = true
	# On the initial tag pass, finish the visible branch even after a hit.
	# Do not rely on materializing the rows of a collapsed branch.
	if not found or tag_index.collecting:
		for child in InstanceTree.children(node):
			if not _is_visible_tree_child(child):
				continue
			if _subtree_matches_filter(child):
				found = true
			if found and not tag_index.collecting:
				break
	_filter_match_cache[node_id] = found
	return found


func _display_name(node: Node, roblox_class: String) -> String:
	var name_: String = InstanceTree.name_of(node)
	if name_.is_empty():
		name_ = str(node.name)
	if name_.is_empty():
		name_ = roblox_class
	return name_


static func is_service_item_class(roblox_class: String) -> bool:
	return roblox_class in SERVICE_ORDER or roblox_class in API_ONLY_SERVICES or roblox_class == "DataModel"


func _infer_class(node: Node) -> String:
	# Fallback heuristics when no roblox_class meta is set.
	if node.is_in_group("studio_parts"):
		return "Part"
	if node.is_in_group("bobux_scripts"):
		return str(node.get_meta("script_type", "Script"))
	if node is MeshInstance3D:
		return "Part"
	if node is Camera3D:
		return "Camera"
	if node is OmniLight3D or node is SpotLight3D or node is DirectionalLight3D:
		return "Light"
	if node is AudioStreamPlayer3D:
		return "Sound"
	if node is GPUParticles3D:
		return "ParticleEmitter"
	if node is CanvasLayer or node is Control:
		return "GuiObject"
	if node is Node3D:
		return "Folder"
	return "Instance"


func _apply_icon(item: TreeItem, roblox_class: String) -> void:
	var class_icon := preload("res://addons/roblox_studio/studio_class_icons.gd").texture(roblox_class)
	if class_icon != null:
		item.set_icon(0,class_icon)
		return
	var icon_key: String = CLASS_ICON.get(roblox_class, "")
	# EditorIcons only exist inside the Godot editor — at runtime we leave the
	# exported build gets generated 16x16 class chips so the Explorer still
	# reads like Roblox Studio instead of a plain text tree.
	if not icon_key.is_empty() and (Engine.is_editor_hint() or has_editor_theme()):
		var tex: Texture2D = _get_editor_icon(icon_key)
		if tex != null:
			item.set_icon(0, tex)
			return
	var runtime_tex := _get_runtime_icon(roblox_class)
	if runtime_tex != null:
		item.set_icon(0, runtime_tex)
		item.set_icon_modulate(0, Color.WHITE)


func has_editor_theme() -> bool:
	return Engine.is_editor_hint()


func _get_editor_icon(icon_key: String) -> Texture2D:
	# In an exported build there is no editor theme; this guard keeps the call
	# safe. We try the singleton first, then return null.
	var editor_interface := Engine.get_singleton("EditorInterface") if Engine.has_singleton("EditorInterface") else null
	if editor_interface == null:
		return null
	var gui: Control = editor_interface.get_editor_main_control() if editor_interface.has_method("get_editor_main_control") else null
	if gui == null:
		return null
	return gui.get_theme_icon(icon_key, "EditorIcons")


func _get_runtime_icon(roblox_class: String) -> Texture2D:
	if _runtime_icon_cache.has(roblox_class):
		return _runtime_icon_cache[roblox_class]
	var icon_file := str(RUNTIME_ICON_FILE.get(roblox_class, ""))
	if not icon_file.is_empty():
		var svg_icon := load(RUNTIME_ICON_ROOT + icon_file) as Texture2D
		if svg_icon != null:
			_runtime_icon_cache[roblox_class] = svg_icon
			return svg_icon
	var color := _runtime_icon_color(roblox_class)
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var border := color.darkened(0.32)
	if roblox_class in ["Model", "Folder", "Configuration", "ReplicatedStorage", "ServerStorage", "StarterPack", "Backpack"]:
		_fill_icon_rect(image, Rect2i(2, 5, 12, 9), color)
		_fill_icon_rect(image, Rect2i(3, 3, 6, 3), color.lightened(0.08))
		_draw_icon_rect(image, Rect2i(2, 5, 12, 9), border)
		_draw_icon_line(image, Vector2i(3, 5), Vector2i(8, 5), border)
	elif roblox_class in ["Script", "LocalScript", "ModuleScript", "StarterPlayerScripts", "StarterCharacterScripts", "PlayerScripts"]:
		_fill_icon_rect(image, Rect2i(3, 1, 10, 14), color.lightened(0.22))
		_draw_icon_rect(image, Rect2i(3, 1, 10, 14), border)
		_fill_icon_rect(image, Rect2i(9, 1, 4, 4), Color.WHITE)
		for y in [6, 9, 12]:
			_draw_icon_line(image, Vector2i(5, y), Vector2i(11, y), border)
	elif roblox_class in ["Part", "TrussPart", "WedgePart", "CornerWedgePart", "MeshPart", "UnionOperation", "NegateOperation", "IntersectOperation"]:
		_fill_icon_rect(image, Rect2i(3, 4, 9, 9), color)
		_draw_icon_rect(image, Rect2i(3, 4, 9, 9), border)
		_draw_icon_line(image, Vector2i(3, 4), Vector2i(7, 1), border)
		_draw_icon_line(image, Vector2i(12, 4), Vector2i(7, 1), border)
		_draw_icon_line(image, Vector2i(12, 13), Vector2i(14, 10), border)
		_draw_icon_line(image, Vector2i(14, 10), Vector2i(14, 3), border)
		_draw_icon_line(image, Vector2i(14, 3), Vector2i(12, 4), border)
	elif roblox_class in ["PointLight", "SpotLight", "SurfaceLight", "Lighting"]:
		_fill_icon_rect(image, Rect2i(5, 4, 6, 7), color)
		_draw_icon_rect(image, Rect2i(5, 4, 6, 7), border)
		_draw_icon_line(image, Vector2i(6, 13), Vector2i(10, 13), border)
		for point in [Vector2i(8, 1), Vector2i(2, 7), Vector2i(14, 7)]:
			image.set_pixelv(point, color)
	elif roblox_class in ["RemoteEvent", "BindableEvent", "RemoteFunction", "BindableFunction"]:
		_draw_icon_line(image, Vector2i(2, 8), Vector2i(13, 8), color)
		_draw_icon_line(image, Vector2i(9, 4), Vector2i(13, 8), color)
		_draw_icon_line(image, Vector2i(9, 12), Vector2i(13, 8), color)
		_fill_icon_rect(image, Rect2i(2, 6, 3, 5), color.lightened(0.12))
	elif roblox_class in ["SoundService", "Sound"]:
		_fill_icon_rect(image, Rect2i(3, 7, 4, 5), color)
		_draw_icon_line(image, Vector2i(7, 7), Vector2i(11, 4), color)
		_draw_icon_line(image, Vector2i(11, 4), Vector2i(11, 13), color)
		_draw_icon_line(image, Vector2i(11, 13), Vector2i(7, 11), color)
	else:
		# Generic/imported classes use a neutral instance glyph, not a filled chip.
		for y in range(1, 15):
			var width := mini(y - 1, 14 - y)
			_draw_icon_line(image, Vector2i(7 - width, y), Vector2i(8 + width, y), Color("#91a8c0") if width <= 1 else Color("#6684a3"))
		_draw_icon_line(image, Vector2i(6, 8), Vector2i(9, 8), Color.WHITE)
	var tex := ImageTexture.create_from_image(image)
	_runtime_icon_cache[roblox_class] = tex
	return tex

func _fill_icon_rect(image: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if x >= 0 and x < image.get_width() and y >= 0 and y < image.get_height():
				image.set_pixel(x, y, color)

func _draw_icon_rect(image: Image, rect: Rect2i, color: Color) -> void:
	_draw_icon_line(image, rect.position, Vector2i(rect.end.x - 1, rect.position.y), color)
	_draw_icon_line(image, Vector2i(rect.position.x, rect.end.y - 1), Vector2i(rect.end.x - 1, rect.end.y - 1), color)
	_draw_icon_line(image, rect.position, Vector2i(rect.position.x, rect.end.y - 1), color)
	_draw_icon_line(image, Vector2i(rect.end.x - 1, rect.position.y), Vector2i(rect.end.x - 1, rect.end.y - 1), color)

func _draw_icon_line(image: Image, from: Vector2i, to: Vector2i, color: Color) -> void:
	var delta := to - from
	var steps := maxi(absi(delta.x), absi(delta.y))
	if steps <= 0:
		image.set_pixelv(from, color)
		return
	for step in range(steps + 1):
		var point := Vector2(from).lerp(Vector2(to), float(step) / float(steps)).round()
		if point.x >= 0 and point.x < image.get_width() and point.y >= 0 and point.y < image.get_height():
			image.set_pixelv(Vector2i(point), color)


func _runtime_icon_color(roblox_class: String) -> Color:
	if roblox_class in ["Workspace", "Camera"]:
		return Color("#4D8DFF")
	if roblox_class in ["Model", "Folder", "ReplicatedStorage", "ServerStorage", "StarterPack"]:
		return Color("#5CB85C")
	if roblox_class in ["Script", "ModuleScript"]:
		return Color("#D9A441")
	if roblox_class == "LocalScript":
		return Color("#3A7BD5")
	if roblox_class in ["RemoteEvent", "BindableEvent", "RemoteFunction", "BindableFunction"]:
		return Color("#F27C38")
	if roblox_class in ["SpawnLocation", "StarterPlayer", "Player", "Humanoid"]:
		return Color("#48A868")
	if roblox_class in ["StarterPlayerScripts", "StarterCharacterScripts", "PlayerScripts"]:
		return Color("#3A7BD5")
	if roblox_class in ["Backpack", "Tool"]:
		return Color("#C58A2A")
	if roblox_class in ["PointLight", "SpotLight", "SurfaceLight", "Lighting"]:
		return Color("#F4D35E")
	if roblox_class in ["SoundService", "Sound"]:
		return Color("#3AAED8")
	if roblox_class == "Teams":
		return Color("#B05BD3")
	if roblox_class in ["ScreenGui", "Frame", "TextLabel", "TextButton", "ImageLabel", "ImageButton", "TextBox"]:
		return Color("#9C6ADE")
	if roblox_class in ["ServerScriptService", "TextChatService"]:
		return Color("#777777")
	return Color("#A7A7A7")


## Store expansion by live instance identity, including duplicate names.
func _record_expanded_state(tree: Tree) -> void:
	if tree.get_root() != null:
		for node_id in _items_by_id:
			var item: TreeItem = _items_by_id[node_id]
			if is_instance_valid(item) and is_instance_id_valid(node_id):
				_collapsed[node_id] = item.collapsed

func forget_expanded_branches() -> void:
	if not _displaying_search_results:
		_collapsed.clear()

func remember_collapse(item: TreeItem) -> void:
	if _displaying_search_results:
		return
	var id: int = int(item.get_meta(META_NODE_ID_KEY,-1))
	if id > 0: _collapsed[id] = item.collapsed
	if not item.collapsed:
		populate_deferred_children(item)


## Find the TreeItem whose metadata node_id matches the given instance id.
func find_item_for_node(tree: Tree, node: Node) -> TreeItem:
	if tree == null or not is_instance_valid(node) or not _is_visible_tree_child(node):
		return null
	var target_id := node.get_instance_id()
	if not _items_by_id.has(target_id) and not _displaying_search_results:
		var parent_item := find_item_for_node(tree, InstanceTree.parent(node))
		if parent_item != null:
			populate_deferred_children(parent_item)
	return _items_by_id.get(target_id)


## Mark the rows for the given selected nodes in the tree (prefix-free,
## selection stays handled by the Tree's own selection; this just keeps the
## scroll position + highlights parents).
func sync_selection(tree: Tree, selected_nodes: Array) -> void:
	if tree == null:
		return
	for tinted in _descendant_highlights:
		if is_instance_valid(tinted) and tinted.get_custom_bg_color(0) == DESCENDANT_TINT:
			tinted.clear_custom_bg_color(0)
	_descendant_highlights.clear()
	for old in _ancestor_highlights:
		if is_instance_valid(old): old.clear_custom_bg_color(0)
	_ancestor_highlights.clear()
	tree.deselect_all()
	var root: TreeItem = tree.get_root()
	if root == null:
		return
	var pending: Array[int] = []
	for id in _pending_reveal:
		var node := instance_from_id(id) as Node
		if not is_instance_valid(node): continue
		var item := find_item_for_node(tree,node)
		if item == null:
			pending.append(id)
			continue
		var ancestor := item.get_parent()
		while ancestor != null and ancestor != root:
			ancestor.collapsed = false
			remember_collapse(ancestor)
			ancestor = ancestor.get_parent()
		tree.scroll_to_item(item)
	_pending_reveal = pending
	var expanded: Array[TreeItem] = []
	for node in selected_nodes:
		if not is_instance_valid(node):
			continue
		var selected: TreeItem = _items_by_id.get(node.get_instance_id())
		if selected != null:
			selected.select(0)
			if not selected.collapsed and selected.get_child_count() > 0 and selected.is_visible_in_tree():
				expanded.append(selected)
		# Do not select an ancestor as a proxy: Delete must still affect the
		# actual child, even when its branch is closed or deferred.
		if not expand_hierarchy_when_selecting and not _displaying_search_results:
			var cursor := InstanceTree.parent(node)
			var marker: TreeItem
			while cursor != null:
				var candidate: TreeItem = _items_by_id.get(cursor.get_instance_id())
				if is_instance_valid(candidate) and candidate.collapsed:
					marker = candidate
				cursor = InstanceTree.parent(cursor)
			if marker != null and not _ancestor_highlights.has(marker):
				marker.set_custom_bg_color(0, Color("#DBEAFE"))
				_ancestor_highlights.append(marker)
	_tint_open_branches(expanded, root.get_custom_bg_color(0))


func _tint_open_branches(pending: Array[TreeItem], plain: Color) -> void:
	# Presentation only. Never resolve a Node or open a deferred branch here.
	while not pending.is_empty():
		var branch: TreeItem = pending.pop_back()
		for row: TreeItem in branch.get_children():
			# Nested selected rows already have their own entry in pending.
			if row.is_selected(0) or not row.visible or row.has_meta(DEFERRED_CHILD_META):
				continue
			if row.get_custom_bg_color(0) == plain:
				row.set_custom_bg_color(0, DESCENDANT_TINT)
				_descendant_highlights.append(row)
			if not row.collapsed and row.get_child_count() > 0:
				pending.append(row)
