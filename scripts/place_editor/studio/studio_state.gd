extends Control
## Shared, per-window state. Studio loads this before creating its controllers.
## Exported scene links and service handles must be available to every tool.
## Do not preload the controllers here: this class is the dependency boundary.

const StudioEdit := preload("res://addons/roblox_studio/studio_edit_commands.gd")
const StudioClipboard := preload("res://addons/roblox_studio/studio_clipboard_commands.gd")
const StudioGroups := preload("res://addons/roblox_studio/studio_group_commands.gd")
const StudioJoint := preload("res://addons/roblox_studio/studio_constraint_commands.gd")
const PublishTarget := preload("res://addons/roblox_studio/studio_publish_target.gd")
const ViewportDrag := preload("res://addons/roblox_studio/studio_viewport_drag.gd")
const AudioFileLoader = preload("res://addons/roblox_runtime/audio_file_loader.gd")
const MapJson = preload("res://addons/roblox_runtime/bobux_map_json.gd")
const BobuxPlaceFile := preload("res://addons/roblox_studio/bobux_place_file.gd")
const AuthoredPartDetails := preload("res://addons/roblox_runtime/authored_part_details.gd")
const PlaceLighting := preload("res://addons/roblox_runtime/place_lighting.gd")
const WinterHuntRuntime := preload("res://addons/roblox_runtime/winter_hunt_runtime.gd")
const RobloxInstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const CASCADIA_MONO_FONT = preload("res://assets/fonts/CascadiaMono.ttf")

const ACCELERATION = 10.0
const MAX_SPEED = 25.0
const MOUSE_SENSITIVITY = 0.005
const SPAWN_DECAL_PATH = "res://images/spawn.png"
const BOX_SELECT_MIN_DRAG: float = 8.0
const GIZMO_MIN_SCALE: float = 1.2
const GIZMO_SCALE_DISTANCE_FACTOR: float = 0.12
const MIN_BLOCK_SCALE: float = 0.25
const MOVE_GRID_SNAP: float = 1.0 # Displayed in studs, not in Godot units.
const SCALE_GRID_SNAP: float = 0.25
const ROTATION_SNAP_DEGREES: float = 15.0
const SELECTION_BODY_NAME: String = "SelectionBody"
const COLLISION_BODY_NAME: String = "CollisionBody"
const SPECIAL_VISUALS_NAME: String = "SpecialVisuals"
const STUDIO_TOP_BAR_HEIGHT: float = 110.0
const SELECTION_RAY_MASK: int = 1
# Layer 2 is reserved for player-to-player collision in Play mode. Editor
# handles must live on a separate ray-only layer or the character can stand on
# an invisible gizmo instead of touching the map.
const GIZMO_RAY_MASK: int = 1 << 3
const COLLISION_PREVIEW_MASK: int = 1 << 2
const ILLEGAL_MAP_NAME_CHARS: Array[String] = ["<", ">", ":", "\"", "/", "\\", "|", "?", "*"]
const DEFAULT_PLAYER_MOVE_SPEED: float = 16.0
const DEFAULT_PLAYER_SPRINT_MULTIPLIER: float = 1.25
const DEFAULT_PLAYER_JUMP_VELOCITY: float = 53.15
const ROBLOX_DEFAULT_WALK_SPEED: float = 16.0
const ROBLOX_DEFAULT_JUMP_POWER: float = 50.0
const DEFAULT_MODE_MUSIC_VOLUME: float = 0.65
const MODE_MUSIC_FILE_BASENAME: String = "mode_music"
const MODE_SKY_FILE_BASENAME: String = "mode_sky"
const DEFAULT_BLOCK_DAMAGE: float = 25.0
const SHAPE_OPTIONS: Array[String] = [
	"Select", "Box", "Sphere", "Cylinder", "Wedge", "CornerWedge",
	"Truss", "Water", "Spawn", "Checkpoint", "Teleport"
]
const CLOUD_MAP_ASSET_FAILURES_KEY: String = "__bobux_publish_asset_failures"
const STUDIO_AUTOSAVE_INTERVAL_SECONDS: float = 300.0
const STUDIO_AUTOSAVE_FOLDER: String = "user://autosave/studio_latest"
const STUDIO_MODEL_CACHE_FOLDER: String = "user://studio_model_cache"
# Keep editor input responsive while large imported places are copied into the
# isolated Play session. These batches target sub-50 ms work slices on modest
# PCs instead of minimizing the number of rendered preparation frames.
const PLAYTEST_SCRIPT_START_BATCH: int = 24
const LARGE_IMPORTED_PLACE_SIZE := 16_384
const PLAYTEST_SNAPSHOT_BATCH: int = 32
const STUDIO_PLAYTEST_PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const STUDIO_PLAYTEST_COLLISION_MASK: int = 1 << 2
const PlaytestRenderBatches = preload("res://addons/roblox_runtime/roblox_render_batches.gd")
const PlaytestCheckpoint = preload("res://addons/roblox_studio/studio_playtest_checkpoint.gd")
const InlineStaticShape = preload("res://addons/roblox_runtime/roblox_inline_static_shape.gd")
const PlaytestServices = preload("res://addons/roblox_studio/studio_playtest_services.gd")
const RobloxNoCollision = preload("res://addons/roblox_runtime/roblox_no_collision_constraint.gd")

# ── RBXL importer integration ───────────────────────────────────────────────
# preload the runtime importer that converts .rbxl / .rbxlx place files into
# studio_parts blocks (see addons/rbxl_importer/).
const RbxlRuntimeImporter = preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd")
const RbxlRuntimeImporterV2 = preload("res://addons/rbxl_importer_v2/rbxl_runtime_importer_v2.gd")
const DeferredPartProperties = preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const ImportHistoryFile = preload("res://addons/roblox_runtime/bobux_record_file.gd")
const RbxlWedgeMeshBuilder = preload("res://addons/rbxl_importer/wedge_mesh_builder.gd")
const RobloxGuiRuntime = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const RobloxSkyMaterial = preload("res://addons/rbxl_importer/roblox_sky_material.gd")
const RobloxMeshJsonLoader = preload("res://addons/rbxl_importer/roblox_mesh_json_loader.gd")
const RbxlMaterialCache = preload("res://addons/rbxl_importer/material_cache.gd")
const RBXL_RUNTIME_OBJECT_GROUP: String = "studio_runtime_objects"

# ── Roblox Studio emulation (live DataModel, Explorer, Properties) ──────────
# These modules turn the editor into a Roblox Studio look-alike: a real
# DataModel node tree (Workspace/Players/Lighting/...), a recursive Explorer
# that mirrors it, and a categorized Properties panel. See
# addons/roblox_studio/.
const RobloxDataModelClass = preload("res://addons/roblox_studio/roblox_data_model.gd")
const RobloxExplorerClass = preload("res://addons/roblox_studio/roblox_explorer.gd")
const RobloxPropertiesClass = preload("res://addons/roblox_studio/roblox_properties.gd")
const RobloxTerrainEditorClass = preload("res://addons/roblox_studio/roblox_terrain_editor.gd")
const RobloxCharacterFactoryClass = preload("res://addons/roblox_studio/roblox_character_factory.gd")
const RuntimeObjLoaderClass = preload("res://addons/roblox_studio/runtime_obj_loader.gd")
const RobloxInventoryControllerClass = preload("res://addons/roblox_runtime/roblox_inventory_controller.gd")
const StudioGuideDataClass = preload("res://scripts/creation_hub/studio_guide_data.gd")

@export var camera: Camera3D
@export var placement_parent: Node3D
@export var sun_light: DirectionalLight3D

## Live Roblox DataModel node (game). Holds Workspace, Players, Lighting, … as
## real child nodes so the Explorer and Lua engine share one source of truth.
var data_model: RobloxDataModelClass = null
## Helper that builds the Explorer tree from `data_model`. Stateless across
## rebuilds (collapsed/expanded state is remembered internally).
var roblox_explorer: RobloxExplorerClass = null
## Helper that builds the Properties panel for the current selection.
var roblox_properties: RobloxPropertiesClass = null
var roblox_terrain_editor: RobloxTerrainEditorClass = null
var editor_selection := preload("res://addons/roblox_studio/studio_selection.gd").new()
var explorer_selection_pending := false
var explorer_selected_node: Node = null
var syncing_explorer_selection: bool = false
## True once the DataModel has been wired into the scene. Guards against
## `_refresh_explorer` running before services exist (e.g. during _build_*).
var roblox_data_model_ready: bool = false
var rbxl_material_cache := RbxlMaterialCache.new()
var _imported_primitive_meshes: Dictionary = {}
var _imported_mesh_collision_cache: Dictionary = {}
var _imported_primitive_shapes: Dictionary = {}

var velocity = Vector3.ZERO
var is_dragging = false
var is_orbit_dragging: bool = false
var orbit_pivot: Vector3 = Vector3.ZERO
var ray_length = 1000.0
var current_color = Color("#A3A2A5")
var current_shape: String = "Select" # Select, Box, Sphere, Wedge, Cylinder
var current_material_type: String = "Plastic"
var selected_block: Node3D = null
var is_dragging_block: bool = false
var drag_plane: Plane

# UI references built at runtime
var explorer_tree: Tree = null
var explorer_search_edit: LineEdit = null
var explorer_filter_text: String = ""
var inspector_panel: VBoxContainer = null
var player_settings_panel: VBoxContainer = null
var authored_player_settings: Dictionary = {}
var atmosphere_settings_panel: VBoxContainer = null
var toolbar_hbox: HBoxContainer = null
var name_edit: LineEdit = null
var transparency_slider: HSlider = null
var can_collide_check: CheckBox = null
var damage_enabled_check: CheckBox = null
var damage_amount_spin: SpinBox = null
var material_option: OptionButton = null
var color_picker: Button = null
var time_slider: HSlider = null
var toolbar_status_label: Label = null
var inspector_summary_label: Label = null
var player_move_speed_spin: SpinBox = null
var player_sprint_multiplier_spin: SpinBox = null
var player_jump_velocity_spin: SpinBox = null
var atmosphere_music_path_edit: LineEdit = null
var atmosphere_music_list: VBoxContainer = null
var atmosphere_music_volume_slider: HSlider = null
var atmosphere_music_volume_label: Label = null
var atmosphere_sky_path_edit: LineEdit = null
var music_file_dialog: FileDialog = null
var studio_music_dialog: AcceptDialog = null
var studio_music_player: AudioStreamPlayer = null
var studio_music_volume := DEFAULT_MODE_MUSIC_VOLUME
var studio_music_toggle_enabled := false
var studio_music_toggle_check: CheckButton
var studio_music_toggle_gui: CanvasLayer
var studio_music_track := 0
var sky_file_dialog: FileDialog = null
var rbxl_file_dialog: FileDialog = null
var rbxl_v2_file_dialog: FileDialog = null
var asset_import_dialog: FileDialog = null
var last_rbxl_import_report: Dictionary = {}
var toolbox_dialog: AcceptDialog = null
var toolbox_asset_entries: Array[Dictionary] = []
var toolbox_active_category: String = "3D Assets"
var toolbox_cloud_model_cache: Array[Dictionary] = []
var toolbox_cloud_models_loaded: bool = false
var toolbox_cloud_models_loading: bool = false
var publish_progress_dialog: AcceptDialog = null
var publish_progress_label: Label = null
var publish_progress_bar: ProgressBar = null
var mobile_studio_controls_layer: CanvasLayer = null
var mobile_studio_joystick_base: Panel = null
var mobile_studio_joystick_knob: Panel = null
var mobile_studio_move_vector: Vector2 = Vector2.ZERO
var mobile_studio_joystick_touch_index: int = -1
var mobile_studio_look_touch_active: bool = false
var mobile_studio_action_panel: PanelContainer = null
var mobile_studio_action_buttons: Dictionary = {}
var mobile_studio_view_touches: Dictionary = {}
var mobile_studio_primary_touch_index: int = -1
var mobile_studio_primary_touch_origin: Vector2 = Vector2.ZERO
var mobile_studio_primary_touch_moved: bool = false
var mobile_studio_pinch_distance: float = 0.0
var mobile_studio_force_runtime_for_tests: bool = false
var studio_viewport_mouse_position: Vector2 = Vector2.ZERO

# Map data
var current_map_name: String = "Untitled Place"
var current_map_folder: String = ""
var _place_file: String = ""
var _place_file_folder: String = ""
var _authored_mode: Dictionary = {}
var _lighting_restore: Dictionary = {}
var custom_icon_set: bool = false
var current_music_source_paths: Array[String] = []
var current_sky_source_path: String = ""
var current_imported_sound_assets: Array[Dictionary] = []
var current_roblox_environment_settings: Dictionary = {}
var current_roblox_place_manifest: Dictionary = {}
var roblox_gui_preview_generation: int = 0

# Selection & transform state
var selected_blocks: Array[Node3D] = []
var selection_highlight_root: Node3D = null
var selection_highlight_material: StandardMaterial3D = null
var transform_gizmo_root: Node3D = null
var shape_buttons: Dictionary = {}
var transform_mode_buttons: Dictionary = {}
var current_transform_mode: String = "move"
var active_gizmo_axis: String = ""
var active_gizmo_mode: String = ""
var active_gizmo_sign: int = 1
var gizmo_drag_plane: Plane
var gizmo_drag_axis_world: Vector3 = Vector3.ZERO
var gizmo_drag_start_hit: Vector3 = Vector3.ZERO
var gizmo_drag_start_position: Vector3 = Vector3.ZERO
var gizmo_drag_start_scale: Vector3 = Vector3.ONE
var gizmo_drag_start_basis: Basis = Basis.IDENTITY
var gizmo_drag_start_vector: Vector3 = Vector3.ZERO
var gizmo_drag_start_pivot: Vector3 = Vector3.ZERO
var gizmo_drag_start_positions: Dictionary = {}
var gizmo_drag_start_scales: Dictionary = {}
var gizmo_drag_start_bases: Dictionary = {}
var gizmo_drag_start_offsets: Dictionary = {}
var gizmo_drag_start_transforms: Dictionary = {}
var is_gizmo_dragging: bool = false
var gizmo_drag_start_mouse: Vector2 = Vector2.ZERO
var gizmo_drag_screen_axis: Vector2 = Vector2.RIGHT
var gizmo_drag_units_per_pixel: float = 0.02
var is_scaling: bool = false
var scale_start_mouse: Vector2 = Vector2.ZERO
var scale_start_val: Vector3 = Vector3.ONE

# Box select UI
var selection_overlay_layer: CanvasLayer = null
var selection_box_rect: Panel = null
var box_select_start: Vector2 = Vector2.ZERO
var box_select_current: Vector2 = Vector2.ZERO
var is_box_selecting: bool = false
var viewport_grab_point := Vector3.ZERO
var box_select_additive: bool = false
var box_select_pending_block: Node3D = null
var block_clipboard: Array = []
var undo_history: Array = []
var redo_history: Array = []
var is_restoring_history: bool = false
var studio_playtest_active: bool = false
var _studio_playtest_stopping := false
var studio_playtest_paused: bool = false
var studio_playtest_snapshot: Dictionary = {}
var _studio_playtest_pending_roots: Array = []
var studio_playtest_editor_camera: Dictionary = {}
var studio_test_mode: String = "Test"
var studio_playtest_generation: int = 0
var _studio_playtest_preparing := false
var _studio_playtest_previous_disable_3d := false
var studio_playtest_player: CharacterBody3D = null
var studio_inventory_controller: CanvasLayer = null
var studio_test_control_buttons: Dictionary = {}
var viewport_capture := preload("res://addons/roblox_studio/studio_viewport_capture.gd").new()
var studio_playtest_control_state: Array[Dictionary] = []
var studio_playtest_respawn_triggers: Array[Area3D] = []
var studio_autosave_timer: Timer = null
var studio_operation_busy: bool = false
var studio_operation_name: String = ""
var _operation_progress_layer: CanvasLayer
var _operation_progress: PanelContainer
var studio_layout_path := "user://studio/layout-v1.json"
var studio_layout_state: Node

# ===== UI: TOOLBAR =====
# Toolbar and document layout
var main_container: VBoxContainer = null
var left_panel: TabContainer = null
var right_side: VSplitContainer = null
var script_editor_tabs: TabContainer = null
var script_editor_home: Control = null
var script_editor_window: Window = null
var script_editor_window_content: Control = null
var viewport_container_node: SubViewportContainer = null
var explorer_popup: PopupMenu = null
var explorer_hover_item: TreeItem = null
var open_scripts: Dictionary = {}
var properties_dock_panel: PanelContainer = null
var properties_title_label: Label = null
var properties_filter_edit: LineEdit = null
var explorer_dock_panel: PanelContainer = null
var toolbox_dock_panel: PanelContainer = null
var toolbox_content_tabs: TabContainer = null
var toolbox_items_list: ItemList = null
var viewport_frame_panel: PanelContainer = null
var terrain_editor_slot: HBoxContainer = null
var command_line_edit: Control = null # Desktop CodeEdit / mobile LineEdit
var command_history: Array[String] = []
var command_history_cursor: int = 0
var studio_ai_window: Window = null
var studio_ai_dock: Control = null
var studio_ai_prompt_edit: TextEdit = null
var studio_ai_result_label: RichTextLabel = null
var studio_ai_submit_button: Button = null
var studio_ai_request_active: bool = false
var studio_ai_last_errors: Array[String] = []
var document_tab_button: Button = null
var document_tabs_container: HBoxContainer = null
var document_tab_spacer: Control = null
var script_document_buttons: Dictionary = {}
var active_document_script_id: int = 0
var _script_focus_mode: bool = false
var _script_focus_restore: Dictionary = {}
var studio_grid_root: Node3D = null
var ribbon_tab_buttons: Dictionary = {}
var active_ribbon_tab: String = "Home"
var ribbon_tools_container: HBoxContainer = null
var current_editor_tool: String = "select"
var studio_color_paint_cursor:Texture2D
var studio_color_paint_cursor_inside:=false
var studio_material_recent:Array[String]=[]
var studio_material_picker_state:Dictionary={}
var studio_material_thumbnails:Dictionary={}
var material_picker:Button
var snap_enabled_check: CheckBox = null
var angle_snap_enabled_check: CheckBox = null
var snap_step_spin: SpinBox = null
var angle_snap_step_spin: SpinBox = null
# A construction guide is an explicit Edit tool, not a template material.
var show_grid_enabled: bool = false
var show_colliders_enabled: bool = false
var studio_wireframe_enabled: bool = false
var studio_gui_preview_enabled: bool = true
var studio_audio_muted: bool = false
var studio_toolbar_icon_cache: Dictionary = {}
const STUDIO_ICON_ROOT := "res://assets/studio/icons/lucide"
const STUDIO_ICON_FILES := {
	"Select": "mouse-pointer-2.svg", "Move": "move.svg", "Scale": "scaling.svg",
	"Rotate": "rotate-cw.svg", "Transform": "boxes.svg", "Geometric": "box-select.svg",
	"Part": "box.svg", "Terrain": "mountain.svg", "Audio": "audio.svg", "Character": "person-standing.svg",
	"GUI": "panels-top-left.svg", "Script": "file-code-2.svg", "Local": "file-code-2.svg",
	"Module": "file-code-2.svg", "Templates": "file-code-2.svg", "Import": "download.svg",
	"Material": "circle-dot.svg", "Color": "palette.svg", "Group": "group.svg", "Lock": "lock.svg",
	"Anchor": "anchor.svg", "Explorer": "list-tree.svg", "Properties": "sliders-horizontal.svg",
	"Toolbox": "briefcase-business.svg", "Assets": "images.svg", "Play": "play.svg",
	"Pause": "pause.svg", "Stop": "square.svg", "Reset": "refresh-cw.svg", "Record": "circle.svg",
	"Refresh": "refresh-cw.svg", "Close": "x.svg", "More": "ellipsis.svg",
	"Search": "search.svg", "History": "history.svg", "Command": "terminal.svg",
	"AI": "boxes.svg",
		"Save": "save.svg", "Open": "folder-open.svg", "Add": "plus.svg",
		"Delete": "trash-2.svg", "Copy": "copy.svg", "Undo": "undo-2.svg", "Redo": "redo-2.svg",
		"ChevronDown": "chevron-down.svg",
	}

var root_services: Dictionary = {}

var _publish_dialog: Window

var _saving_map_folders: Dictionary = {}
