extends CharacterBody3D

const AudioFileLoader = preload("res://addons/roblox_runtime/audio_file_loader.gd")
const AvatarDecalMask = preload("res://scripts/player/avatar_decal_mask.gd")
const HUMANOID_CONFIG = preload("res://scripts/player/humanoid/humanoid_config.tres")
const CharacterColliderModule = preload("res://scripts/player/humanoid/character_collider.gd")
const AvatarBodyScale = preload("res://scripts/player/avatar_body_scale.gd")
const CharacterFrameModule = preload("res://scripts/player/humanoid/character_frame.gd")
const GroundSensorModule = preload("res://scripts/player/humanoid/ground_sensor.gd")
const ExtendedStepModule = preload("res://scripts/player/humanoid/extended_step.gd")
const VisualLocomotionModule = preload("res://scripts/player/humanoid/visual_locomotion.gd")
const FootClearanceModule = preload("res://scripts/player/humanoid/foot_clearance.gd")
const ClimbSensorModule = preload("res://scripts/player/humanoid/climb_sensor.gd")
const GroundControllerModule = preload("res://scripts/player/humanoid/ground_controller.gd")
const AirControllerModule = preload("res://scripts/player/humanoid/air_controller.gd")
const ClimbControllerModule = preload("res://scripts/player/humanoid/climb_controller.gd")
const HumanoidStateMachineModule = preload("res://scripts/player/humanoid/state_machine.gd")

const RbxlMaterialCache = preload("res://addons/rbxl_importer/material_cache.gd")
const RenderResourceLifecycle = preload("res://addons/roblox_runtime/roblox_render_resource_lifecycle.gd")
const RobloxBubbleChat = preload("res://addons/roblox_runtime/roblox_bubble_chat.gd")
const WALK_CYCLE_SPEED: float = 9.0
const LIMB_SWING_ANGLE: float = 0.82
const MOUSE_SENSITIVITY: float = 0.008
const CAMERA_MIN_PITCH: float = deg_to_rad(-70.0)
const CAMERA_MAX_PITCH: float = deg_to_rad(60.0)
const CAMERA_THIRD_PERSON_HEIGHT: float = 4.0
const CAMERA_FIRST_PERSON_HEIGHT: float = 4.6
const CAMERA_INTERPOLATION_TELEPORT_THRESHOLD: float = 2.5
const CAMERA_COLLISION_MIN_DISTANCE: float = 1.2
const CAMERA_COLLISION_MARGIN: float = 0.28
const CAMERA_COLLISION_RETURN_SPEED: float = 18.0
const FALL_RESPAWN_Y: float = -60.0
const TELEPORT_COOLDOWN_MS: int = 450
const SAFE_REPOSITION_LIFT: float = 0.42
const RESPAWN_SERVER_TIMEOUT_SECONDS: float = 1.35
const VOID_HARD_RECOVERY_Y: float = FALL_RESPAWN_Y - 30.0
const MIN_SAFE_RESPAWN_Y: float = FALL_RESPAWN_Y + 12.0
const FALLBACK_RESPAWN_HEIGHT: float = 8.0
const DEFAULT_FACE_TEXTURE_PATH: String = "res://assets/avatar/default_face.png"
const DEFAULT_CHEST_BADGE_TEXTURE_PATH: String = "res://assets/avatar/bobux_chest_badge.png"
const AVATAR_DECAL_PREPROCESS_MAX_SIDE: int = 768
const AVATAR_DECAL_FINAL_MAX_SIDE: int = 512
const AVATAR_DECAL_CACHE_MAX_ENTRIES: int = 160
const AVATAR_FACE_DECAL_SIZE: Vector2 = Vector2(0.8, 0.58)
const AVATAR_FACE_DECAL_CENTER_Y: float = 0.02
const AVATAR_FACE_DECAL_RADIUS: float = 0.6
const AVATAR_FACE_DECAL_SURFACE_OFFSET: float = 0.012
const AVATAR_FACE_DECAL_SEGMENTS: int = 10
const AVATAR_TEMPLATE_REGION_BLEED_PX: int = 2
const AVATAR_TEMPLATE_TORSO_FRONT_REGION: Rect2 = Rect2(0.395, 0.151, 0.219, 0.219)
const AVATAR_TEMPLATE_TORSO_BACK_REGION: Rect2 = Rect2(0.730, 0.151, 0.219, 0.219)
const AVATAR_TEMPLATE_TORSO_RIGHT_SIDE_REGION: Rect2 = Rect2(0.284, 0.151, 0.109, 0.219)
const AVATAR_TEMPLATE_TORSO_LEFT_SIDE_REGION: Rect2 = Rect2(0.617, 0.151, 0.109, 0.219)
const AVATAR_TEMPLATE_TORSO_UP_REGION: Rect2 = Rect2(0.395, 0.039, 0.219, 0.109)
const AVATAR_TEMPLATE_TORSO_DOWN_REGION: Rect2 = Rect2(0.395, 0.370, 0.219, 0.109)
const AVATAR_TEMPLATE_RIGHT_ARM_OUTER_REGION: Rect2 = Rect2(0.035, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_ARM_BACK_REGION: Rect2 = Rect2(0.148, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_ARM_INNER_REGION: Rect2 = Rect2(0.261, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_ARM_FRONT_REGION: Rect2 = Rect2(0.373, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_ARM_UP_REGION: Rect2 = Rect2(0.373, 0.517, 0.109, 0.109)
const AVATAR_TEMPLATE_RIGHT_ARM_DOWN_REGION: Rect2 = Rect2(0.373, 0.850, 0.109, 0.109)
const AVATAR_TEMPLATE_LEFT_ARM_FRONT_REGION: Rect2 = Rect2(0.528, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_ARM_INNER_REGION: Rect2 = Rect2(0.641, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_ARM_BACK_REGION: Rect2 = Rect2(0.753, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_ARM_OUTER_REGION: Rect2 = Rect2(0.866, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_ARM_UP_REGION: Rect2 = Rect2(0.528, 0.517, 0.109, 0.109)
const AVATAR_TEMPLATE_LEFT_ARM_DOWN_REGION: Rect2 = Rect2(0.528, 0.850, 0.109, 0.109)
const AVATAR_TEMPLATE_RIGHT_LEG_OUTER_REGION: Rect2 = Rect2(0.035, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_LEG_BACK_REGION: Rect2 = Rect2(0.148, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_LEG_INNER_REGION: Rect2 = Rect2(0.261, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_LEG_FRONT_REGION: Rect2 = Rect2(0.373, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_RIGHT_LEG_UP_REGION: Rect2 = Rect2(0.373, 0.517, 0.109, 0.109)
const AVATAR_TEMPLATE_RIGHT_LEG_DOWN_REGION: Rect2 = Rect2(0.373, 0.850, 0.109, 0.109)
const AVATAR_TEMPLATE_LEFT_LEG_FRONT_REGION: Rect2 = Rect2(0.528, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_LEG_INNER_REGION: Rect2 = Rect2(0.641, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_LEG_BACK_REGION: Rect2 = Rect2(0.753, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_LEG_OUTER_REGION: Rect2 = Rect2(0.866, 0.628, 0.109, 0.219)
const AVATAR_TEMPLATE_LEFT_LEG_UP_REGION: Rect2 = Rect2(0.528, 0.517, 0.109, 0.109)
const AVATAR_TEMPLATE_LEFT_LEG_DOWN_REGION: Rect2 = Rect2(0.528, 0.850, 0.109, 0.109)
const AVATAR_TEMPLATE_NON_TEMPLATE_FRONT_REGIONS := [
	AVATAR_TEMPLATE_TORSO_FRONT_REGION,
	AVATAR_TEMPLATE_LEFT_LEG_FRONT_REGION,
	AVATAR_TEMPLATE_RIGHT_LEG_FRONT_REGION,
]
const AVATAR_TEMPLATE_GUIDE_SAMPLE_RECTS := [
	Rect2(0.020, 0.020, 0.160, 0.100),
	Rect2(0.800, 0.020, 0.160, 0.100),
	Rect2(0.040, 0.420, 0.140, 0.090),
	Rect2(0.785, 0.420, 0.140, 0.090),
	Rect2(0.410, 0.500, 0.170, 0.080),
]
const AVATAR_TEMPLATE_EDGE_GRAY_TOLERANCE: float = 0.18
const AVATAR_TEMPLATE_EDGE_SAMPLE_STEP: int = 16
const AVATAR_TEMPLATE_MIN_GLOBAL_GRAY_RATIO: float = 0.38
# Avatar decals now use the fixed Bobux R6 square atlas from assets/avatar.
const ENABLE_AVATAR_DECAL_LAYER: bool = true
const ENABLE_AVATAR_CLOTHING_DECALS: bool = true
const PLAYER_COLLISION_LAYER: int = 2
const WORLD_COLLISION_MASK: int = 1 | 4 | 32
const PLAYER_AND_WORLD_COLLISION_MASK: int = WORLD_COLLISION_MASK | PLAYER_COLLISION_LAYER
const LOCAL_TURN_LERP_SPEED: float = 8.0
const SEAT_EXIT_COOLDOWN_MSEC: int = 900
const SEAT_ATTACH_HEIGHT: float = 0.12
const StudioRespawn := preload("res://addons/roblox_runtime/roblox_preview_respawn.gd")
const DEATH_RESPAWN_DELAY_SECONDS: float = StudioRespawn.DEFAULT
const DEATH_FRAGMENT_LIFETIME_SECONDS: float = 3.0
const HITBOX_FEET_PADDING: Vector3 = Vector3(0.01, 0.01, 0.01)
const HITBOX_TORSO_PADDING: Vector3 = Vector3(0.01, 0.01, 0.01)
const HITBOX_HEAD_PADDING: Vector3 = Vector3(0.01, 0.01, 0.01)
const HITBOX_ARM_PADDING: Vector3 = Vector3(0.01, 0.01, 0.01)
const HITBOX_FEET_MIN: Vector3 = Vector3(1.9, 1.98, 0.92)
const HITBOX_TORSO_MIN: Vector3 = Vector3(1.4, 1.72, 0.46)
const HITBOX_HEAD_MIN: Vector3 = Vector3(0.96, 0.98, 0.86)
const HITBOX_ARM_MIN: Vector3 = Vector3(0.82, 1.72, 0.42)
const HITBOX_FEET_MAX: Vector3 = Vector3(2.04, 2.12, 1.02)
const HITBOX_TORSO_MAX: Vector3 = Vector3(1.64, 1.94, 0.62)
const HITBOX_HEAD_MAX: Vector3 = Vector3(1.1, 1.12, 0.98)
const HITBOX_ARM_MAX: Vector3 = Vector3(0.98, 1.9, 0.62)
const UI_PREVIEW_TARGET_HEIGHT: float = 4.4
const UI_PREVIEW_TARGET_WIDTH: float = 3.1
const UI_PREVIEW_TARGET_DEPTH: float = 2.6
const UI_PREVIEW_CENTER_HEIGHT: float = 2.45
const MAX_HEALTH: int = 100
const DEATH_SOUND_PATH: String = "res://RobloxAudioPack_2018/SFX/uuhhh.mp3"
const REMOTE_POSITION_LERP_SPEED: float = 20.0
const REMOTE_ROTATION_LERP_SPEED: float = 24.0
const CHAT_BUBBLE_MAX_LENGTH: int = 200
const CHAT_BUBBLE_RATE_LIMIT_MS: int = 1200
const ENABLE_REMOTE_INTERPOLATION: bool = true
const INTERPOLATION_BUFFER_DELAY_MS: float = 76.0
const POSITION_BUFFER_MAX_SIZE: int = 18
const BUFFER_MAX_AGE_MS: float = 500.0
const MAX_EXTRAPOLATION_MS: float = 120.0
const REMOTE_HARD_SNAP_DISTANCE: float = 7.5
const REMOTE_SNAPSHOT_POSITION_EPSILON: float = 0.012
const REMOTE_SNAPSHOT_VERTICAL_EPSILON: float = 0.026
const REMOTE_SNAPSHOT_ROTATION_EPSILON: float = deg_to_rad(1.2)
const REMOTE_SNAPSHOT_VISUAL_Y_EPSILON: float = deg_to_rad(1.2)
const REMOTE_GROUNDED_Y_SNAP_EPSILON: float = 0.16
const WEBSOCKET_DELTA_SYNC_HZ: float = 60.0
const DEFAULT_ALWAYS_SYNC_HZ: float = 30.0
const NETWORK_POSITION_SNAP_STEP: float = 0.012
const NETWORK_GROUNDED_Y_SNAP_STEP: float = 0.01
const NETWORK_AIRBORNE_Y_SNAP_STEP: float = 0.022
const NETWORK_VELOCITY_SNAP_STEP: float = 0.035
const NETWORK_ROOT_ROTATION_SNAP_STEP: float = deg_to_rad(1.0)
## Kept in humanoid_config.tres with explicit TODO_MEASURE provenance.
const UNSTUCK_STATIONARY_SECONDS: float = 0.18
const MAX_UNAUTHORISED_FRAME_DISPLACEMENT: float = 12.0

static var _avatar_decal_texture_cache: Dictionary = {}
static var _requested_textures: Dictionary = {}
static var _requested_remote_avatar_textures: Dictionary = {}
static var _failed_avatar_texture_paths: Dictionary = {}
static var _remote_avatar_texture_waiters: Dictionary = {}
static var _avatar_source_image_cache: Dictionary = {}
static var _avatar_source_image_order: Array[String] = []
static var _avatar_source_image_bytes := 0
const AVATAR_SOURCE_IMAGE_CACHE_BYTES := 16 * 1024 * 1024
const AVATAR_TEXTURE_RETRY_MSEC := 5000

enum CharacterState {
	IDLE,
	WALKING,
	RUNNING,
	JUMPING,
	FALLING,
	SEATED,
	CLIMBING,
	SWIMMING,
	DEAD
}

@export var animation_cycle: float = 0.0
@export var animation_weight: float = 0.0
@export var animation_airborne: bool = false
@export var display_name: String = "Player"
@export var is_ui_preview: bool = false
@export_range(0.25, 2.0, 0.05) var world_stud_scale: float = 1.0
@export var use_local_avatar_fallback: bool = false
@export var render_avatar_visual_decals: bool = true
@export var render_avatar_clothing_decals: bool = true
@export var current_health: float = MAX_HEALTH
@export var network_room_id: String = ""
@export var network_position: Vector3 = Vector3.ZERO
@export var network_position_origin: Vector3 = Vector3.ZERO
@export var network_rotation: Vector3 = Vector3.ZERO
@export var network_velocity: Vector3 = Vector3.ZERO
@export var network_visuals_y: float = 0.0
@export var network_grounded: bool = false
@export var network_character_state: int = CharacterState.IDLE


@export var head_color: Color = Color(0.96, 0.8, 0.2)
@export var torso_color: Color = Color(0.05, 0.4, 0.7)
@export var left_arm_color: Color = Color(0.96, 0.8, 0.2)
@export var right_arm_color: Color = Color(0.96, 0.8, 0.2)
@export var left_leg_color: Color = Color(0.65, 0.8, 0.2)
@export var right_leg_color: Color = Color(0.65, 0.8, 0.2)
@export var face_texture_path: String = ""
@export var chest_badge_texture_path: String = ""
@export var shirt_texture_path: String = ""
@export var pants_texture_path: String = ""
@export var equipped_avatar_items: Array = []

@onready var gravity_force: float = 0.0
@onready var visuals: Node3D = $Visuals
@onready var collision_humanoid_root_part: CollisionShape3D = get_node_or_null("CollisionHumanoidRootPart") as CollisionShape3D
@onready var collision_left_leg: CollisionShape3D = get_node_or_null("CollisionLeftLeg") as CollisionShape3D
@onready var collision_right_leg: CollisionShape3D = get_node_or_null("CollisionRightLeg") as CollisionShape3D
@onready var collision_torso: CollisionShape3D = get_node_or_null("CollisionTorso") as CollisionShape3D
@onready var collision_head: CollisionShape3D = get_node_or_null("CollisionHead") as CollisionShape3D
@onready var collision_left_arm: CollisionShape3D = get_node_or_null("CollisionLeftArm") as CollisionShape3D
@onready var collision_right_arm: CollisionShape3D = get_node_or_null("CollisionRightArm") as CollisionShape3D
@onready var head_mesh: MeshInstance3D = $Visuals/Head
@onready var torso_mesh: MeshInstance3D = $Visuals/Torso
@onready var left_arm_pivot: Node3D = $Visuals/LeftArmPivot
@onready var right_arm_pivot: Node3D = $Visuals/RightArmPivot
@onready var left_leg_pivot: Node3D = $Visuals/LeftLegPivot
@onready var right_leg_pivot: Node3D = $Visuals/RightLegPivot
@onready var left_arm_mesh: MeshInstance3D = $Visuals/LeftArmPivot/LeftArm
@onready var right_arm_mesh: MeshInstance3D = $Visuals/RightArmPivot/RightArm
@onready var left_leg_mesh: MeshInstance3D = $Visuals/LeftLegPivot/LeftLeg
@onready var right_leg_mesh: MeshInstance3D = $Visuals/RightLegPivot/RightLeg
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var player_camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var state_synchronizer: MultiplayerSynchronizer = get_node_or_null("StateSynchronizer")
@onready var name_label: Label3D = $Visuals/NameLabel

var applied_colors: Dictionary = {}
var is_first_person: bool = false
var is_shift_lock: bool = false
var crosshair: ColorRect = null
var respawn_position: Vector3 = Vector3.ZERO
var _teleport_ready_at_msec: int = 0
var move_speed: float = 0.0
var jump_velocity_setting: float = 0.0
var _lua_move_target := Vector3.ZERO
var _lua_move_part: Node3D = null
var _lua_move_part_offset := Vector3.ZERO
var _lua_move_deadline := 0
var _lua_move_direction := Vector3.ZERO
var _lua_move_active := false
var _humanoid_move_direction := Vector3.ZERO
var _logical_move_speed: float = 0.0
var _logical_jump_velocity: float = 0.0
var _is_respawning: bool = false
var _death_audio_player: AudioStreamPlayer = null
var _locomotion_audio_timer: float = 0.0
var spawn_points: Array[Vector3] = []
var _last_spawn_index: int = -1
var _has_checkpoint: bool = false
var _studio_touching_parts: Dictionary = {}
var _spawn_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _chat_bubble_label: Label3D = null
var _chat_bubble_back: MeshInstance3D = null
var _chat_bubble_timer: Timer = null
var _chat_bubble_message: String = ""
var _chat_bubble_full_mesh: Mesh
var _chat_bubble_small_mesh: Mesh
var _chat_bubble_mode: int = -1
var _remote_interp_initialized: bool = false
var _remote_position_buffer: Array[Dictionary] = []
var _remote_last_network_position: Vector3 = Vector3.ZERO
var _remote_last_network_rotation: Vector3 = Vector3.ZERO
var _remote_last_network_visuals_y: float = 0.0
var _remote_last_network_grounded: bool = false
var _remote_render_position: Vector3 = Vector3.ZERO
var _remote_render_rotation: Vector3 = Vector3.ZERO
var _remote_render_visuals_y: float = 0.0
var _remote_previous_render_position: Vector3 = Vector3.ZERO
var _room_visibility_filter_registered: bool = false
var _awaiting_authoritative_respawn: bool = false
var _respawn_request_token: int = 0
var _respawn_requested_at_msec: int = 0
var _default_collision_layer: int = 1
var _default_collision_mask: int = 1
var _last_chat_bubble_msec: int = 0
var _character_state: int = CharacterState.IDLE
var _visual_locomotion := VisualLocomotionModule.new()
var _visual_locomotion_frame := -1
var _roblox_humanoid_state: int = 8
var _humanoid_jump_physics_frame: int = -1
var _controlled_launch_frame: int = -1
var _humanoid_state_machine := HumanoidStateMachineModule.new()
var _requested_humanoid_state := -1
var _humanoid_speed_events: Dictionary = {}
var _gravity_workspace: WeakRef = null
var _gravity_workspace_id := 0
var _ground_sensor: RefCounted = GroundSensorModule.new()
var _extended_step := ExtendedStepModule.new()
var _jump_shelf := preload("res://scripts/player/humanoid/jump_shelf.gd").new()
var _spawn_floor_recovery_frames := 3
var _grounded_by_sensor: bool = false
var _replica_support_id := 0
var _replica_support_transform := Transform3D.IDENTITY
var _replica_support_rider_position := Vector3.ZERO
var _motion_on_floor: bool = false
var _ground_hit_normal: Vector3 = Vector3.UP
var _ground_hit_distance: float = INF
var _motion_collisions: Array[KinematicCollision3D] = []
var _motion_on_ceiling: bool = false
var _last_trace_move_direction: Vector3 = Vector3.ZERO
var _last_trace_jump: bool = false
var _trace_state_override: String = ""
var _lua_velocity_pending: bool = false
# Production-owned identity of the API root, independent of its mutable Name.
var _lua_root_part: Node3D = null
var _avatar_body_factor := 1.0
var _coyote_time_left: float = 0.0
var _jump_buffer_time_left: float = 0.0
var _last_sprinting_input: bool = false
var _climbing_active: bool = false
var _climb_surface: Node = null
var _climb_normal: Vector3 = Vector3.ZERO
var _grip_exit_turn := 0.0
var _climb_crest_target: Vector3 = Vector3.INF
var _swimming_active: bool = false
var _water_volume: Node = null
var _seated_part: Node3D = null
var _seat_collision_body: PhysicsBody3D = null
var _seat_exit_ready_at_msec: int = 0
var _death_fragment_root: Node3D = null
var _death_visual_active: bool = false
var _last_safe_position: Vector3 = Vector3.ZERO
var _previous_physics_position: Vector3 = Vector3.ZERO
var _has_safe_position: bool = false
var _camera_anchor_previous_position: Vector3 = Vector3.ZERO
var _camera_anchor_current_position: Vector3 = Vector3.ZERO
var _camera_anchor_initialized: bool = false
var _embedded_camera_dragging: bool = false
var _camera_dragging := false
var _camera_drag_origin := Vector2.ZERO
var _last_physics_timestamp_us: int = 0
var _physics_step_duration_us: int = 16667
var _camera_desired_spring_length: float = 8.5
var _stuck_timer: float = 0.0
var _motion_time := 0.0
var _pose_delta := 1.0 / 60.0
var _rest_visuals_position := Vector3.ZERO
var _pose_initialized := false
var _landing_compression := 0.0
var _last_vertical_speed := 0.0
var _external_control_lock := 0.0
var _face_decal: MeshInstance3D = null
var _chest_badge_decal: MeshInstance3D = null
var _shirt_front_decal: MeshInstance3D = null
var _shirt_back_decal: MeshInstance3D = null
var _shirt_left_side_decal: MeshInstance3D = null
var _shirt_right_side_decal: MeshInstance3D = null
var _shirt_up_decal: MeshInstance3D = null
var _shirt_down_decal: MeshInstance3D = null
var _left_arm_shirt_decal: MeshInstance3D = null
var _right_arm_shirt_decal: MeshInstance3D = null
var _left_arm_shirt_back_decal: MeshInstance3D = null
var _right_arm_shirt_back_decal: MeshInstance3D = null
var _left_arm_shirt_outer_decal: MeshInstance3D = null
var _left_arm_shirt_inner_decal: MeshInstance3D = null
var _right_arm_shirt_outer_decal: MeshInstance3D = null
var _right_arm_shirt_inner_decal: MeshInstance3D = null
var _left_arm_shirt_up_decal: MeshInstance3D = null
var _left_arm_shirt_down_decal: MeshInstance3D = null
var _right_arm_shirt_up_decal: MeshInstance3D = null
var _right_arm_shirt_down_decal: MeshInstance3D = null
var _left_pants_front_decal: MeshInstance3D = null
var _right_pants_front_decal: MeshInstance3D = null
var _left_pants_back_decal: MeshInstance3D = null
var _right_pants_back_decal: MeshInstance3D = null
var _left_pants_outer_decal: MeshInstance3D = null
var _left_pants_inner_decal: MeshInstance3D = null
var _right_pants_outer_decal: MeshInstance3D = null
var _right_pants_inner_decal: MeshInstance3D = null
var _left_pants_up_decal: MeshInstance3D = null
var _left_pants_down_decal: MeshInstance3D = null
var _right_pants_up_decal: MeshInstance3D = null
var _right_pants_down_decal: MeshInstance3D = null
var _applied_avatar_visual_key: String = ""
var _avatar_attachment_root: Node3D = null
var _applied_avatar_attachment_key: int = -1
var _avatar_attachment_covers_head := false
var _avatar_texture_retry_scheduled := false
static var _cached_custom_character_limbs: Array = []
static var _custom_character_cache_attempted: bool = false


func _process(delta: float) -> void:
	if _is_preview_instance():
		return
	if not _chat_bubble_message.is_empty():
		_update_chat_bubble_distance(RobloxBubbleChat.for_character(self))
	if not _is_local_authority_safe():
		return
	_apply_mobile_camera_delta()
	_update_local_camera_rig_render_phase(delta)

func _enter_tree() -> void:
	var synchronizer := get_node_or_null("StateSynchronizer") as MultiplayerSynchronizer
	if synchronizer != null and not _is_preview_instance():
		_configure_state_synchronizer_for(synchronizer)

func _ready() -> void:
	_spawn_rng.randomize()
	respawn_position = global_position
	current_health = MAX_HEALTH
	_last_safe_position = global_position
	_previous_physics_position = global_position
	_has_safe_position = true
	if _is_preview_instance():
		# UI previews use the authored visual rig directly. Physics, camera,
		# chat and the runtime Humanoid contract are deliberately skipped so
		# a social page can render many avatars without blocking the main loop.
		name_label.visible = false
		visuals.visible = true
		visuals.scale = Vector3.ONE
		visuals.position = Vector3.ZERO
		if (
			not bool(get_meta("bobux_default_character_preview", false))
			and not bool(get_meta("bobux_skip_custom_character_mesh", false))
		):
			_load_custom_character()
		_set_collision_enabled(false)
		if not bool(get_meta("bobux_studio_character_preview", false)):
			_fit_ui_preview_visuals()
		if not bool(get_meta("bobux_default_character_preview", false)):
			_apply_avatar_color_if_needed()
			_apply_avatar_visuals_if_needed()
		_apply_animation_pose()
		return
	_configure_humanoid_physics()
	_configure_physics_motion()
	if spring_arm != null:
		_camera_desired_spring_length = spring_arm.spring_length
	apply_world_stud_scale(world_stud_scale)
	_configure_camera_visual_stability()
	_default_collision_layer = collision_layer
	_default_collision_mask = collision_mask
	_ensure_chat_bubble_nodes()
	ensure_roblox_character_contract()
	_configure_state_synchronizer()
	if not _is_studio_playtest_instance() and NetworkManager != null and NetworkManager.has_signal("room_summaries_updated") and not NetworkManager.room_summaries_updated.is_connected(_on_room_summaries_updated):
		NetworkManager.room_summaries_updated.connect(_on_room_summaries_updated)
	spring_arm.add_excluded_object(get_rid())
	var is_auth := _is_local_authority_safe()
	player_camera.current = is_auth
	if is_auth:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var mobile_runtime: Node = _get_mobile_runtime()
		if mobile_runtime != null and bool(mobile_runtime.call("is_mobile_beta")):
			mobile_runtime.call("set_gameplay_touch_controls_enabled", true)
		
		# Setup Crosshair
		var ui_layer = CanvasLayer.new()
		add_child(ui_layer)
		crosshair = ColorRect.new()
		crosshair.custom_minimum_size = Vector2(8, 8)
		crosshair.color = Color.WHITE
		crosshair.set_anchors_preset(Control.PRESET_CENTER)
		crosshair.visible = false
		ui_layer.add_child(crosshair)
		_death_audio_player = AudioStreamPlayer.new()
		_death_audio_player.name = "DeathAudioPlayer"
		_death_audio_player.bus = "Master"
		_death_audio_player.stream = _load_audio_stream_from_path(DEATH_SOUND_PATH)
		add_child(_death_audio_player)
	else:
		_remote_interp_initialized = false
		_remote_position_buffer.clear()
		name_label.visible = true
		# AUDIT FIX MEDIUM-1: Disable collision shapes for remote players on the
		# dedicated server so the physics engine doesn't waste CPU on O(NР вЂ™Р вЂ )
		# broad-phase sweeps across 1,000 player bodies.
	name_label.text = display_name
	_load_custom_character()
	_fit_collision_shapes_to_visuals()
	_configure_collision_profile()
	_apply_avatar_color_if_needed()
	_apply_avatar_visuals_if_needed()
	_apply_animation_pose()
	_sync_authoritative_replication_state(true)
	# FIX Eye Strain Bug: Reset physics interpolation so Godot doesn't
	# interpolate from Vector3.ZERO to the actual spawn position on the
	# first rendered frame, which caused shadow jitter and camera shake.
	call_deferred("_reset_all_physics_interpolation")

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# UI previews also use direct queue_free. Detach every renderer instance
		# before child destructors release surface overrides or Label3D's internal
		# outline/font materials (Godot #85817); preserve cached shared resources.
		RenderResourceLifecycle.detach_render_tree(self)

func _exit_tree() -> void:
	set_process_input(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	if not _is_preview_instance() and _is_local_authority_safe():
		var mobile_runtime: Node = _get_mobile_runtime()
		if mobile_runtime != null:
			mobile_runtime.call("set_gameplay_touch_controls_enabled", false)

func _configure_humanoid_physics() -> void:
	for issue in HUMANOID_CONFIG.validate():
		push_warning("Humanoid config: " + issue)
	Engine.physics_ticks_per_second = HUMANOID_CONFIG.int_value("PhysicsFrequencyHz")
	_logical_move_speed = HUMANOID_CONFIG.float_value("WalkSpeed")
	_logical_jump_velocity = HUMANOID_CONFIG.float_value("JumpPower")
	move_speed = _world_units(_logical_move_speed)
	jump_velocity_setting = _world_units(_logical_jump_velocity)
	gravity_force = _world_units(HUMANOID_CONFIG.float_value("Gravity"))
	_humanoid_state_machine.configure(HUMANOID_CONFIG)
	set_meta("humanoid_physics_config_source", "res://scripts/player/humanoid/humanoid_config.tres")

func _input(event: InputEvent) -> void:
	# Release must reach us even when the cursor ends over a GUI button.
	if not _camera_dragging or not _is_local_authority_safe(): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_camera_dragging = false
		if not is_first_person and not is_shift_lock:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Input.warp_mouse(_camera_drag_origin)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_apply_camera_rotation_delta(event.relative.x * MOUSE_SENSITIVITY, event.relative.y * MOUSE_SENSITIVITY)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if bool(get_meta("bobux_system_menu_open", false)): return
	if _is_preview_instance():
		return
	if not _is_local_authority_safe():
		return
	if _is_text_input_focused():
		return
	
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SHIFT:
		var preferences := get_node_or_null("/root/ClientPreferences")
		if not is_first_person and (preferences == null or preferences.values.get("shift_lock_switch", true)):
			is_shift_lock = not is_shift_lock
			# The measured desktop R6 camera retains its lateral focus.
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_shift_lock else Input.MOUSE_MODE_VISIBLE
			if crosshair:
				crosshair.visible = is_shift_lock
			_sync_visual_rotation_to_camera_if_needed()
				
	_handle_camera_pointer_input(event)


func release_keyboard_shift_lock() -> void:
	if not _is_local_authority_safe() or not is_shift_lock:
		return
	is_shift_lock = false
	if crosshair:
		crosshair.visible = false
	if not is_first_person and not bool(get_meta("bobux_system_menu_open", false)):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func handle_embedded_playtest_pointer_input(event: InputEvent) -> void:
	if _is_preview_instance() or not _is_local_authority_safe():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_embedded_camera_dragging = button.pressed
			if not is_first_person and not is_shift_lock:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if button.pressed else Input.MOUSE_MODE_VISIBLE
			return
	if event is InputEventMouseMotion and _embedded_camera_dragging:
		var motion := event as InputEventMouseMotion
		_apply_camera_rotation_delta(motion.relative.x * MOUSE_SENSITIVITY, motion.relative.y * MOUSE_SENSITIVITY)
		return
	_handle_camera_pointer_input(event)


func _handle_camera_pointer_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not is_first_person and not is_shift_lock: # Only RMB controls camera in 3rd person naturally
				if event.pressed:
					_camera_drag_origin = event.position
					_camera_dragging = true
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					_camera_dragging = false
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_set_camera_desired_spring_length(_camera_desired_spring_length - 1.0)
			_update_first_person_mode()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_set_camera_desired_spring_length(_camera_desired_spring_length + 1.0)
			_update_first_person_mode()
			
	var mobile_runtime = _get_mobile_runtime()
	var is_mobile: bool = mobile_runtime != null and bool(mobile_runtime.call("is_mobile_beta"))
	if event is InputEventMouseMotion and not is_mobile and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or is_first_person or is_shift_lock):
		if (is_first_person or is_shift_lock) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var mouse_event: InputEventMouseMotion = event as InputEventMouseMotion
		_apply_camera_rotation_delta(mouse_event.relative.x * MOUSE_SENSITIVITY, mouse_event.relative.y * MOUSE_SENSITIVITY)

func _physics_process(delta: float) -> void:
	_trace_state_override = ""
	_pose_delta = delta
	if not _is_preview_instance():
		_motion_time += delta
	if _is_preview_instance():
		_apply_avatar_color_if_needed()
		_apply_avatar_visuals_if_needed()
		return
	if _is_network_gameplay_frozen():
		_replica_support_id = 0
		velocity = Vector3.ZERO
		_apply_avatar_color_if_needed()
		_apply_avatar_visuals_if_needed()
		_apply_animation_pose()
		return
		
	if _is_local_authority_safe():
		if is_finite(_unconstrained_ground_yaw):
			visuals.rotation.y = _unconstrained_ground_yaw
			_unconstrained_ground_yaw = INF
		if _is_respawning:
			_replica_support_id = 0
			velocity = Vector3.ZERO
			_apply_avatar_color_if_needed()
			_apply_avatar_visuals_if_needed()
			_apply_animation_pose()
			return
		if global_position.y < _get_void_respawn_y():
			_handle_void_fall()
			if _is_respawning:
				_apply_avatar_color_if_needed()
				_apply_avatar_visuals_if_needed()
				_apply_animation_pose()
				return
		# Mobile Shift Lock Sync
		var mobile_runtime = _get_mobile_runtime()
		if mobile_runtime != null and bool(mobile_runtime.call("is_mobile_beta")):
			var target_sl: bool = bool(mobile_runtime.call("is_shift_lock_enabled"))
			if is_shift_lock != target_sl:
				is_shift_lock = target_sl
				if is_shift_lock:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					if crosshair: crosshair.visible = true
					var tween = create_tween()
					tween.tween_property(spring_arm, "position:x", _world_units(1.5), 0.15)
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					if crosshair: crosshair.visible = false
					var tween = create_tween()
					tween.tween_property(spring_arm, "position:x", 0.0, 0.15)
		_move_with_replica_support()
		_run_local_movement(delta)
		_remember_replica_support()
		if _grounded_by_sensor and _character_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING] and _authored_animation_pose.is_empty() and not has_meta("_bobux_skeletal_skin"):
			var motor_yaw := visuals.rotation.y
			FootClearanceModule.constrain_visual_heading(self, visuals, collision_torso, world_stud_scale)
			if not is_equal_approx(motor_yaw, visuals.rotation.y):
				_unconstrained_ground_yaw = motor_yaw
		_emit_studio_playtest_touch_events()
		_update_safe_position_and_unstuck(delta)
		_record_local_camera_physics_anchor()
		_update_animation_state(delta)
		_sync_authoritative_replication_state()
	else:
		if multiplayer.is_server():
			# Physics queries use the latest pose, not delayed spectator rendering.
			global_position = network_position - network_position_origin
			rotation = network_rotation
			velocity = network_velocity
			_sync_humanoid_runtime_properties(network_grounded)
		elif ENABLE_REMOTE_INTERPOLATION:
			_apply_remote_interpolation(delta)
		else:
			_remote_interp_initialized = false
		_update_remote_animation_from_interpolation(delta)
	if _is_local_authority_safe():
		_update_locomotion_audio(delta)
	_apply_avatar_color_if_needed()
	_apply_avatar_visuals_if_needed()
	_apply_animation_pose()

# This function buffers remote snapshots and replays them with a small delay.
# We intentionally keep the playback simple and stable because aggressive spline
# interpolation caused visible overshoot and backtracking under WebSocket jitter.
func _apply_remote_interpolation(delta: float) -> void:
	var net_pos: Vector3 = network_position - network_position_origin
	var net_rot: Vector3 = network_rotation
	var net_vis_y: float = network_visuals_y
	if not _remote_interp_initialized:
		_remote_interp_initialized = true
		_remote_last_network_position = net_pos
		_remote_last_network_rotation = net_rot
		_remote_last_network_visuals_y = net_vis_y
		_remote_last_network_grounded = network_grounded
		_remote_render_position = net_pos
		_remote_render_rotation = net_rot
		_remote_render_visuals_y = net_vis_y
		_remote_previous_render_position = net_pos
		_remote_position_buffer.clear()
		global_position = net_pos
		rotation = net_rot
		visuals.rotation.y = net_vis_y
		return
	var horizontal_delta: Vector2 = Vector2(net_pos.x - _remote_last_network_position.x, net_pos.z - _remote_last_network_position.z)
	var vertical_delta: float = absf(net_pos.y - _remote_last_network_position.y)
	var pos_changed: bool = horizontal_delta.length() > REMOTE_SNAPSHOT_POSITION_EPSILON or vertical_delta > REMOTE_SNAPSHOT_VERTICAL_EPSILON
	var rot_changed: bool = absf(wrapf(net_rot.y - _remote_last_network_rotation.y, -PI, PI)) > REMOTE_SNAPSHOT_ROTATION_EPSILON
	var vis_changed: bool = absf(wrapf(net_vis_y - _remote_last_network_visuals_y, -PI, PI)) > REMOTE_SNAPSHOT_VISUAL_Y_EPSILON
	var grounded_changed: bool = network_grounded != _remote_last_network_grounded
	if pos_changed or rot_changed or vis_changed or grounded_changed:
		_remote_last_network_position = net_pos
		_remote_last_network_rotation = net_rot
		_remote_last_network_visuals_y = net_vis_y
		_remote_last_network_grounded = network_grounded
		_remote_position_buffer.append({
			"t": float(Time.get_ticks_msec()),
			"p": net_pos,
			"r": net_rot,
			"v": net_vis_y,
			"vel": network_velocity,
			"g": network_grounded
		})
		while _remote_position_buffer.size() > POSITION_BUFFER_MAX_SIZE:
			_remote_position_buffer.pop_front()
	var evict_threshold: float = float(Time.get_ticks_msec()) - BUFFER_MAX_AGE_MS
	while not _remote_position_buffer.is_empty() and float(_remote_position_buffer[0].get("t", 0.0)) < evict_threshold:
		_remote_position_buffer.pop_front()
	_interpolate_from_jitter_buffer(delta)
	global_position = _remote_render_position
	rotation = _remote_render_rotation
	visuals.rotation.y = _remote_render_visuals_y

func _sync_authoritative_replication_state(force: bool = false) -> void:
	if not force and not _is_local_authority_safe():
		return
	var grounded_now: bool = _sample_ground_sensor()
	var published_position: Vector3 = global_position + network_position_origin
	published_position.x = snappedf(published_position.x, NETWORK_POSITION_SNAP_STEP)
	published_position.z = snappedf(published_position.z, NETWORK_POSITION_SNAP_STEP)
	published_position.y = snappedf(published_position.y, NETWORK_GROUNDED_Y_SNAP_STEP if grounded_now else NETWORK_AIRBORNE_Y_SNAP_STEP)
	var published_velocity: Vector3 = velocity
	published_velocity.x = snappedf(published_velocity.x, NETWORK_VELOCITY_SNAP_STEP)
	published_velocity.z = snappedf(published_velocity.z, NETWORK_VELOCITY_SNAP_STEP)
	published_velocity.y = 0.0 if grounded_now and absf(published_velocity.y) <= 0.6 else snappedf(published_velocity.y, NETWORK_VELOCITY_SNAP_STEP)
	var published_rotation := Vector3.ZERO
	published_rotation.y = snappedf(rotation.y, NETWORK_ROOT_ROTATION_SNAP_STEP)
	network_position = published_position
	network_rotation = published_rotation
	network_velocity = published_velocity
	network_visuals_y = snappedf(visuals.rotation.y, NETWORK_ROOT_ROTATION_SNAP_STEP)
	network_grounded = grounded_now
	network_character_state = _character_state
	_sync_humanoid_runtime_properties(grounded_now)

func _update_remote_animation_from_interpolation(delta: float) -> void:
	if _is_local_authority_safe() or delta <= 0.0:
		return
	if network_character_state == CharacterState.SWIMMING:
		_remote_previous_render_position = global_position
		_advance_swim_animation(network_velocity, delta)
		return
	if network_character_state == CharacterState.CLIMBING:
		animation_airborne = false
		animation_weight = clampf(absf(network_velocity.y) / maxf(move_speed * HUMANOID_CONFIG.float_value("ClimbController.MoveSpeedFactor"), 0.001), 0.25, 1.0)
		animation_cycle = wrapf(animation_cycle + delta * WALK_CYCLE_SPEED * maxf(animation_weight, 0.45), 0.0, TAU)
		return
	animation_airborne = get_visual_character_state(delta) in [CharacterState.JUMPING,CharacterState.FALLING]
	var horizontal_delta: Vector3 = global_position - _remote_previous_render_position
	_remote_previous_render_position = global_position
	var rendered_horizontal_speed: float = Vector2(horizontal_delta.x, horizontal_delta.z).length() / maxf(delta, 0.001)
	var authoritative_horizontal_speed: float = Vector2(network_velocity.x, network_velocity.z).length()
	var horizontal_speed: float = maxf(rendered_horizontal_speed, authoritative_horizontal_speed)
	var target_weight: float = 0.0 if animation_airborne else clampf(horizontal_speed / maxf(move_speed, 0.001), 0.0, 1.0)
	animation_weight = move_toward(animation_weight, target_weight, delta * 8.0)
	if animation_weight > 0.035 and not animation_airborne:
		animation_cycle = wrapf(animation_cycle + delta * WALK_CYCLE_SPEED * maxf(animation_weight, 0.35), 0.0, TAU)
	elif not animation_airborne:
		animation_cycle = 0.0

func _interpolate_from_jitter_buffer(delta: float) -> void:
	if _remote_position_buffer.is_empty():
		return
	var render_time: float = float(Time.get_ticks_msec()) - INTERPOLATION_BUFFER_DELAY_MS
	var idx_before: int = -1
	var idx_after: int = -1
	for i in range(_remote_position_buffer.size()):
		if float(_remote_position_buffer[i].get("t", 0.0)) <= render_time:
			idx_before = i
		else:
			idx_after = i
			break
	if idx_before < 0:
		var first: Dictionary = _remote_position_buffer[0]
		_remote_render_position = Vector3(first.get("p", _remote_render_position))
		_remote_render_rotation = Vector3(first.get("r", _remote_render_rotation))
		_remote_render_visuals_y = float(first.get("v", _remote_render_visuals_y))
		if bool(first.get("g", false)):
			_remote_render_position.y = snappedf(_remote_render_position.y, NETWORK_GROUNDED_Y_SNAP_STEP)
		return
	if idx_after < 0:
		var last: Dictionary = _remote_position_buffer[_remote_position_buffer.size() - 1]
		var target_pos: Vector3 = Vector3(last.get("p", _remote_render_position))
		var target_rot: Vector3 = Vector3(last.get("r", _remote_render_rotation))
		var target_vis_y: float = float(last.get("v", _remote_render_visuals_y))
		var target_grounded: bool = bool(last.get("g", network_grounded))
		var extrapolation_window_ms: float = clampf(render_time - float(last.get("t", render_time)), 0.0, MAX_EXTRAPOLATION_MS)
		var estimated_velocity: Vector3 = _estimate_remote_snapshot_velocity()
		if estimated_velocity != Vector3.ZERO and extrapolation_window_ms > 0.0:
			var extrapolation_seconds: float = extrapolation_window_ms / 1000.0
			target_pos.x += estimated_velocity.x * extrapolation_seconds
			target_pos.z += estimated_velocity.z * extrapolation_seconds
		var alpha: float = clampf(delta * REMOTE_POSITION_LERP_SPEED, 0.0, 1.0)
		var vertical_alpha: float = clampf(delta * (REMOTE_POSITION_LERP_SPEED * 2.8), 0.0, 1.0)
		var rot_alpha: float = clampf(delta * REMOTE_ROTATION_LERP_SPEED, 0.0, 1.0)
		if _remote_render_position.distance_to(target_pos) > REMOTE_HARD_SNAP_DISTANCE:
			_remote_render_position = target_pos
		else:
			_remote_render_position.x = lerpf(_remote_render_position.x, target_pos.x, alpha)
			_remote_render_position.z = lerpf(_remote_render_position.z, target_pos.z, alpha)
			if target_grounded and absf(_remote_render_position.y - target_pos.y) <= REMOTE_GROUNDED_Y_SNAP_EPSILON:
				_remote_render_position.y = target_pos.y
			else:
				_remote_render_position.y = lerpf(_remote_render_position.y, target_pos.y, vertical_alpha)
		_remote_render_rotation.x = lerp_angle(_remote_render_rotation.x, target_rot.x, rot_alpha)
		_remote_render_rotation.y = lerp_angle(_remote_render_rotation.y, target_rot.y, rot_alpha)
		_remote_render_rotation.z = lerp_angle(_remote_render_rotation.z, target_rot.z, rot_alpha)
		_remote_render_visuals_y = lerp_angle(_remote_render_visuals_y, target_vis_y, rot_alpha)
		return
	var entry_a: Dictionary = _remote_position_buffer[idx_before]
	var entry_b: Dictionary = _remote_position_buffer[idx_after]
	var t_a: float = float(entry_a.get("t", 0.0))
	var t_b: float = float(entry_b.get("t", 0.0))
	var dt: float = maxf(t_b - t_a, 1.0)
	var t: float = clampf((render_time - t_a) / dt, 0.0, 1.0)
	var pos_a: Vector3 = Vector3(entry_a.get("p", Vector3.ZERO))
	var pos_b: Vector3 = Vector3(entry_b.get("p", Vector3.ZERO))
	var rot_a: Vector3 = Vector3(entry_a.get("r", Vector3.ZERO))
	var rot_b: Vector3 = Vector3(entry_b.get("r", Vector3.ZERO))
	var vis_y_a: float = float(entry_a.get("v", 0.0))
	var vis_y_b: float = float(entry_b.get("v", 0.0))
	var vel_a: Vector3 = Vector3(entry_a.get("vel", Vector3.ZERO))
	var vel_b: Vector3 = Vector3(entry_b.get("vel", vel_a))
	var grounded_a: bool = bool(entry_a.get("g", false))
	var grounded_b: bool = bool(entry_b.get("g", grounded_a))
	var delta_seconds: float = dt / 1000.0
	var interpolated_x: float = _hermite_float(pos_a.x, pos_b.x, vel_a.x * delta_seconds, vel_b.x * delta_seconds, t)
	var interpolated_z: float = _hermite_float(pos_a.z, pos_b.z, vel_a.z * delta_seconds, vel_b.z * delta_seconds, t)
	var interpolated_y: float = lerpf(pos_a.y, pos_b.y, t)
	if grounded_a and grounded_b and absf(pos_b.y - pos_a.y) <= 0.22 and absf(vel_b.y) <= 4.0:
		interpolated_y = pos_b.y if t >= 0.55 else interpolated_y
	_remote_render_position = Vector3(interpolated_x, interpolated_y, interpolated_z)
	_remote_render_rotation.x = lerp_angle(rot_a.x, rot_b.x, t)
	_remote_render_rotation.y = lerp_angle(rot_a.y, rot_b.y, t)
	_remote_render_rotation.z = lerp_angle(rot_a.z, rot_b.z, t)
	_remote_render_visuals_y = lerp_angle(vis_y_a, vis_y_b, t)

func _hermite_float(p0: float, p1: float, m0: float, m1: float, t: float) -> float:
	var tt: float = t * t
	var ttt: float = tt * t
	var h00: float = (2.0 * ttt) - (3.0 * tt) + 1.0
	var h10: float = ttt - (2.0 * tt) + t
	var h01: float = (-2.0 * ttt) + (3.0 * tt)
	var h11: float = ttt - tt
	return (h00 * p0) + (h10 * m0) + (h01 * p1) + (h11 * m1)

func _estimate_remote_snapshot_velocity() -> Vector3:
	if not network_velocity.is_zero_approx():
		return network_velocity
	if _remote_position_buffer.size() < 2:
		return Vector3.ZERO
	var latest: Dictionary = _remote_position_buffer[_remote_position_buffer.size() - 1]
	var previous: Dictionary = _remote_position_buffer[_remote_position_buffer.size() - 2]
	var latest_pos: Vector3 = Vector3(latest.get("p", Vector3.ZERO))
	var previous_pos: Vector3 = Vector3(previous.get("p", latest_pos))
	var latest_time: float = float(latest.get("t", 0.0))
	var previous_time: float = float(previous.get("t", latest_time))
	var dt_seconds: float = maxf((latest_time - previous_time) / 1000.0, 0.001)
	return (latest_pos - previous_pos) / dt_seconds

func _run_local_movement(delta: float) -> void:
	_humanoid_state_machine.tick(delta)
	if _spawn_floor_recovery_frames > 0:
		_spawn_floor_recovery_frames -= 1
		if not is_instance_valid(_seated_part): _ground_sensor.recover_spawn_overlap(self, HUMANOID_CONFIG)
	_refresh_humanoid_jump_velocity()
	_external_control_lock = maxf(_external_control_lock - delta, 0.0)
	var scripted_velocity := _lua_velocity_pending
	_lua_velocity_pending = false
	var on_floor: bool = _sample_ground_sensor()
	if on_floor or scripted_velocity or _climbing_active or _external_control_lock > 0.0:
		_controlled_launch_frame = -1
	_update_jump_timers(delta, on_floor)
	var trace_jump := bool(get_meta("bobux_trace_jump", false))
	var jump_pressed := trace_jump or Input.is_action_just_pressed("jump") or _consume_mobile_jump_pressed()
	var input_vector: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var mobile_input_vector: Vector2 = _get_mobile_move_vector()
	if mobile_input_vector.length_squared() > input_vector.length_squared():
		input_vector = mobile_input_vector
	var camera_basis := Basis.from_euler(Vector3(0.0, camera_pivot.global_rotation.y, 0.0))
	var trace_move: Variant = get_meta("bobux_trace_move_direction") if has_meta("bobux_trace_move_direction") else null
	var trace_climb_axis := float(get_meta("bobux_trace_climb_axis", 0.0))
	if trace_move is Vector3:
		var requested_world_direction := Vector3(trace_move)
		requested_world_direction.y = 0.0
		var requested_local_direction := camera_basis.inverse() * requested_world_direction
		input_vector = Vector2(requested_local_direction.x, requested_local_direction.z - trace_climb_axis)
	var input_strength := clampf(input_vector.length(), 0.0, 1.0)
	var humanoid := get_node_or_null("Humanoid")
	var platform_standing := humanoid != null and bool(humanoid.get_meta("PlatformStand", false)) and _humanoid_state_machine.is_enabled(humanoid, 14)
	if _requested_humanoid_state == 14 and not platform_standing:
		_requested_humanoid_state = -1
	if platform_standing or _requested_humanoid_state in [0, 1, 16] or (humanoid != null and bool(humanoid.get_meta("Sit", false)) and not is_instance_valid(_seated_part) and _humanoid_state_machine.is_enabled(humanoid, 13)):
		_stop_climbing()
		_humanoid_move_direction = Vector3.ZERO
		if platform_standing:
			_publish_humanoid_state(14)
		elif _requested_humanoid_state in [0, 1, 16]:
			_publish_humanoid_state(_requested_humanoid_state)
		else:
			_publish_humanoid_state(13)
		if jump_pressed and not _is_text_input_focused():
			LuaScriptEngine.notify_jump_request(self)
		if not scripted_velocity:
			velocity.y = _air_vertical(delta)
		_integrate_character_motion(delta)
		_sample_ground_sensor()
		_publish_humanoid_speed_events()
		return
	if _update_seated_movement(jump_pressed, input_vector):
		return
	_update_swimming_contact()
	if _swimming_active:
		_run_swimming_movement(delta, input_vector, jump_pressed)
		return
	if _is_text_input_focused():
		_stop_climbing()
		_humanoid_move_direction = Vector3.ZERO
		if not on_floor:
			velocity.y = _air_vertical(delta)
		else:
			velocity.y = _ground_vertical(delta)
		var stopped := GroundControllerModule.update_horizontal(velocity / world_stud_scale, Vector3.ZERO, 0.0, move_speed / world_stud_scale, delta, HUMANOID_CONFIG) * world_stud_scale
		velocity.x = stopped.x
		velocity.z = stopped.z
		_integrate_character_motion(delta, _ground_support_horizontal_velocity() if on_floor else Vector3.ZERO)
		_sample_ground_sensor()
		if _motion_on_ceiling and velocity.y > 0.0:
			velocity.y = 0.0
		_update_character_state(false)
		return
		
	var current_speed: float = move_speed
	_last_sprinting_input = false
		
	if jump_pressed:
		_jump_buffer_time_left = HUMANOID_CONFIG.float_value("Input.JumpBufferTime")
		LuaScriptEngine.notify_jump_request(self)
		# A disabled jump must not consume or launch an existing grip.
		if _climbing_active and not _humanoid_state_machine.is_enabled(get_node_or_null("Humanoid"), 3):
			jump_pressed = false
			_jump_buffer_time_left = 0.0

	var local_input_direction: Vector3 = Vector3(input_vector.x, 0.0, input_vector.y)
	var world_move_direction: Vector3 = camera_basis * local_input_direction
	world_move_direction.y = 0.0
	if input_vector.length_squared() > 0.01:
		_lua_move_active = false
	elif _lua_move_active:
		world_move_direction = _lua_move_direction
		input_strength = clampf(world_move_direction.length(), 0.0, 1.0)
	if _lua_move_deadline > 0:
		if input_vector.length_squared() > 0.01:
			_lua_move_deadline = 0
		else:
			var offset := _get_lua_move_target() - global_position
			offset.y = 0
			if offset.length() <= _world_units(1.0) or Time.get_ticks_msec() >= _lua_move_deadline:
				_lua_move_deadline = 0
				_finish_humanoid_move_to(offset.length() <= _world_units(1.0))
			else:
				world_move_direction = offset.normalized()
				input_strength = 1.0
	if trace_move is Vector3:
		world_move_direction = Vector3(trace_move)
		world_move_direction.y = 0.0
		input_strength = clampf(world_move_direction.length(), 0.0, 1.0)
	_humanoid_move_direction = world_move_direction.normalized() if world_move_direction.length_squared() > 0.001 else Vector3.ZERO
	var auto_rotate := _humanoid_auto_rotate_enabled()
	_grip_exit_turn = maxf(0.0, _grip_exit_turn - delta)
	if world_move_direction.length_squared() > 0.001:
		# Input magnitude belongs in input_strength once. AutoRotate controls
		# facing, so turning it off must not square an analog Move magnitude.
		world_move_direction = world_move_direction.normalized()
	if auto_rotate and (is_shift_lock or is_first_person):
		visuals.rotation.y = camera_pivot.rotation.y + PI
		if world_move_direction.length_squared() > 0.001:
			world_move_direction = world_move_direction.normalized()
	elif auto_rotate and _climbing_active and not _climb_normal.is_zero_approx() and not jump_pressed:
		# Movement is now up/down the ladder. Do not turn the avatar around
		# on descent. A locked camera above is still allowed to turn away.
		var face_yaw := _move_yaw_in_body(-_climb_normal, global_basis)
		visuals.rotation.y = lerp_angle(visuals.rotation.y, face_yaw, clampf(delta * 18.0, 0.0, 1.0))
	elif auto_rotate and world_move_direction.length_squared() > 0.001:
		world_move_direction = world_move_direction.normalized()
		var target_angle := _move_yaw_in_body(world_move_direction, global_basis)
		# When backing off a grip the hand release and the 180 degree
		# turn can otherwise compound into a single visible wrist pop.
		var turn := LOCAL_TURN_LERP_SPEED
		if _grip_exit_turn > 0.0 and not on_floor:
			turn *= lerpf(1.0, 0.55, smoothstep(0.0, 0.12, _grip_exit_turn))
		var yaw_step := angle_difference(visuals.rotation.y, target_angle) * clampf(delta * turn, 0.0, 1.0)
		# The R6 in Turn.studio.json turned at about 8 rad/s in flight.
		# Interpolation without a rate cap nearly triples that on reversals
		# and permits a grip before the avatar has turned toward the ledge.
		if (on_floor and jump_pressed) or (_controlled_launch_frame >= 0 and not on_floor):
			var limit := delta * (5.5 if on_floor else 8.0)
			yaw_step = clampf(yaw_step, -limit, limit)
		visuals.rotation.y += yaw_step

	# Aim the rigid contact volumes only. Keep the scripted HRP, camera,
	# authored fixed yaw and network transforms under their existing owners.
	if on_floor and not jump_pressed and not scripted_velocity and not _climbing_active and _external_control_lock <= 0.0:
		var axis := 0.0
		var wanted := not auto_rotate
		if auto_rotate and (is_shift_lock or is_first_person):
			axis = visuals.rotation.y
			wanted = true
		elif auto_rotate and world_move_direction.length_squared() > 0.001:
			axis = _move_yaw_in_body(world_move_direction, global_basis)
			wanted = true
		if wanted and _ground_sensor.turn_contact(self, axis, HUMANOID_CONFIG):
			on_floor = _sample_ground_sensor()

	if on_floor and not jump_pressed and Time.get_ticks_msec() >= _seat_exit_ready_at_msec:
		var nearby_seat := _find_seat_below()
		if nearby_seat != null:
			_enter_seat(nearby_seat)
			if is_instance_valid(_seated_part):
				_update_seated_movement(false, input_vector)
				return
	var grip_direction := world_move_direction if input_strength > 0.08 and not (_climbing_active and jump_pressed) else Vector3.ZERO
	var shelf := _jump_shelf.probe(self, grip_direction, on_floor,
		_is_local_authority_safe() and not scripted_velocity and _external_control_lock <= 0.0,
		HUMANOID_CONFIG, jump_pressed, input_strength, _humanoid_state_machine.is_enabled(get_node_or_null("Humanoid"), 12))
	if shelf.has("cancel"):
		_stop_climbing()
	elif not shelf.is_empty():
		_accept_climb_hit(shelf)
		if _climbing_active:
			_climb_crest_target = shelf.target
	var push_off := _climbing_active and jump_pressed
	if _update_climbing_movement(delta, input_vector, world_move_direction, camera_basis, jump_pressed, input_strength):
		return
	if push_off:
		# A low rung may still be within the ground sensor's reach.
		# Do not overwrite a valid launch with the ground controller.
		on_floor = false
	var horizontal_velocity: Vector3
	# A simultaneous jump and direction input starts with the existing
	# planar velocity. Air acceleration takes over on the following tick.
	if _external_control_lock > 0.0 or scripted_velocity or push_off or (on_floor and _should_consume_buffered_jump(true)):
		horizontal_velocity = Vector3(velocity.x, 0.0, velocity.z)
	elif on_floor:
		horizontal_velocity = GroundControllerModule.update_horizontal(velocity / world_stud_scale, world_move_direction, input_strength, current_speed / world_stud_scale, delta, HUMANOID_CONFIG) * world_stud_scale
	else:
		var controlled_jump := _controlled_launch_frame >= 0 and _controlled_launch_frame == _humanoid_jump_physics_frame
		horizontal_velocity = AirControllerModule.update_horizontal(velocity / world_stud_scale, world_move_direction, input_strength, current_speed / world_stud_scale, delta, HUMANOID_CONFIG, controlled_jump) * world_stud_scale
	var rising_face := _jump_shelf.approaching_face()
	if horizontal_velocity.dot(rising_face) < 0.0:
		horizontal_velocity = horizontal_velocity.slide(rising_face)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	
	if scripted_velocity:
		pass
	elif on_floor:
		if _should_consume_buffered_jump(on_floor):
			velocity.y = jump_velocity_setting
			_humanoid_jump_physics_frame = Engine.get_physics_frames()
			_controlled_launch_frame = _humanoid_jump_physics_frame
			_jump_buffer_time_left = 0.0
			_coyote_time_left = 0.0
			on_floor = false
		else:
			velocity.y = _ground_vertical(delta)
	else:
		if _should_consume_buffered_jump(on_floor):
			velocity.y = jump_velocity_setting
			_humanoid_jump_physics_frame = Engine.get_physics_frames()
			_jump_buffer_time_left = 0.0
			_coyote_time_left = 0.0
		else:
			velocity.y = _air_vertical(delta)
	floor_snap_length = 0.0
	_last_vertical_speed = velocity.y
	var guided := _extended_step.advance(self, world_move_direction, delta,
		on_floor and not jump_pressed and not scripted_velocity and _external_control_lock <= 0.0, HUMANOID_CONFIG)
	if guided:
		_motion_collisions.clear()
		_motion_on_ceiling = false
		_motion_on_floor = _sample_ground_sensor()
		_last_vertical_speed = velocity.y
	else:
		_integrate_character_motion(delta, _ground_support_horizontal_velocity() if on_floor and not scripted_velocity else Vector3.ZERO)
	if not on_floor and _sample_ground_sensor():
		_landing_compression = clampf(-_last_vertical_speed / _world_units(450.0), 0.0, 0.12)
	if on_floor and not jump_pressed and not guided:
		_try_auto_step_up(world_move_direction, delta, on_floor)
	_sample_ground_sensor()
	if _motion_on_ceiling and velocity.y > 0.0:
		velocity.y = 0.0
	_update_character_state(_last_sprinting_input)
	_last_trace_move_direction = Vector3(trace_move) if trace_move is Vector3 else Vector3.ZERO
	_last_trace_move_direction.y = trace_climb_axis
	_last_trace_jump = jump_pressed
	set_meta("bobux_trace_jump", false)

func _update_jump_timers(delta: float, on_floor: bool) -> void:
	if on_floor:
		_coyote_time_left = HUMANOID_CONFIG.float_value("Input.CoyoteTime")
	else:
		_coyote_time_left = maxf(_coyote_time_left - delta, 0.0)
	_jump_buffer_time_left = maxf(_jump_buffer_time_left - delta, 0.0)

func _should_consume_buffered_jump(on_floor: bool) -> bool:
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null and not bool(humanoid.get_meta("bobux_state_enabled_3", true)):
		return false
	return _jump_buffer_time_left > 0.0 and (on_floor or _coyote_time_left > 0.0)

func _update_character_state(is_sprinting: bool) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var next_state := CharacterState.IDLE
	if _is_respawning or current_health <= 0:
		next_state = CharacterState.DEAD
	elif _seated_part != null:
		next_state = CharacterState.SEATED
	elif _swimming_active:
		next_state = CharacterState.SWIMMING
	elif _climbing_active:
		next_state = CharacterState.CLIMBING
	elif not _sample_ground_sensor():
		next_state = CharacterState.JUMPING if velocity.y > 0.0 else CharacterState.FALLING
	elif horizontal_speed > 0.35:
		next_state = CharacterState.RUNNING if is_sprinting else CharacterState.WALKING
	_set_character_state(next_state)

func _set_character_state(next_state: int) -> void:
	var landing := _character_state in [CharacterState.JUMPING, CharacterState.FALLING] and next_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING]
	var state_ids := {"Running": 8, "RunningNoPhysics": 8, "Jumping": 3, "Freefall": 5, "Seated": 13, "Climbing": 12, "Swimming": 4, "Dead": 15}
	var requested_public_state := int(state_ids.get(_character_state_name(next_state), 8))
	# The upward animation pose lasts through ascent. Public Humanoid Jumping
	# describes the impulse tick; native Roblox then enters Freefall while rising.
	if requested_public_state == 3 and Engine.get_physics_frames() > _humanoid_jump_physics_frame:
		requested_public_state = 5
	if _requested_humanoid_state == 5:
		if next_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING, CharacterState.SEATED, CharacterState.SWIMMING, CharacterState.CLIMBING, CharacterState.DEAD]:
			_requested_humanoid_state = -1
		else:
			requested_public_state = 5
	_publish_humanoid_state(requested_public_state, landing)
	_publish_humanoid_speed_events()
	if _character_state == next_state:
		return
	var previous_state := _character_state
	var was_airborne := _character_state in [CharacterState.JUMPING, CharacterState.FALLING]
	_character_state = next_state
	if next_state in [CharacterState.JUMPING, CharacterState.FALLING, CharacterState.SEATED, CharacterState.DEAD]:
		RobloxAudioPack.stop_footstep(self)
	if next_state == CharacterState.JUMPING:
		RobloxAudioPack.play_character("action_jump.mp3", self, -7.0, randf_range(0.97, 1.03))
	elif next_state == CharacterState.FALLING and previous_state == CharacterState.JUMPING:
		RobloxAudioPack.play_character("action_falling.mp3", self, -14.0)
	elif was_airborne and next_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING]:
		RobloxAudioPack.play_character("action_jump_land.mp3", self, -8.0, randf_range(0.97, 1.03))
	elif next_state == CharacterState.SWIMMING and previous_state != CharacterState.SWIMMING:
		RobloxAudioPack.play_character("impact_water.mp3", self, -5.0)
	_locomotion_audio_timer = 0.12 if was_airborne and next_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING] else 0.0
	if was_airborne and next_state in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING]:
		_trace_state_override = "Landed"
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null:
		humanoid.set_meta("HumanoidState", HumanoidStateMachineModule.state_name(get_runtime_humanoid_state()))
		humanoid.set_meta("MoveDirection", _humanoid_move_direction)

var surface_step_override: Callable

func _update_locomotion_audio(delta: float) -> void:
	_locomotion_audio_timer = maxf(_locomotion_audio_timer - delta, 0.0)
	var interval := 0.0
	if _character_state == CharacterState.WALKING or _character_state == CharacterState.RUNNING:
		if Vector2(velocity.x, velocity.z).length() > 0.35:
			interval = 0.38 if _character_state == CharacterState.RUNNING else 0.52
	elif _character_state == CharacterState.CLIMBING and not _resting_on_grip():
		interval = 0.48
	elif _character_state == CharacterState.SWIMMING and Vector2(velocity.x, velocity.z).length() + absf(velocity.y) > 0.35:
		interval = 0.78
	if interval <= 0.0 or _locomotion_audio_timer > 0.0:
		return
	_locomotion_audio_timer = interval
	var material := "Climbable" if _character_state == CharacterState.CLIMBING else _resolve_humanoid_floor_material(_sample_ground_sensor())
	if surface_step_override.is_valid() and surface_step_override.call(material): return
	RobloxAudioPack.play_footstep(material, self, -11.0 if _character_state != CharacterState.RUNNING else -9.0)

func get_runtime_humanoid_state() -> int:
	return _roblox_humanoid_state

func get_trace_move_direction() -> Vector3:
	return _last_trace_move_direction

func get_trace_jump() -> bool:
	return _last_trace_jump

func get_trace_state_name() -> String:
	return _trace_state_override if not _trace_state_override.is_empty() else _character_state_name(_character_state)

func get_trace_support_part() -> Object:
	return _ground_sensor.get("hit_part")

func reset_trace_state() -> void:
	_replica_support_id = 0
	_previous_physics_position = global_position
	_last_safe_position = global_position
	respawn_position = global_position
	_stuck_timer = 0.0
	_trace_state_override = ""
	_last_trace_move_direction = Vector3.ZERO
	_last_trace_jump = false
	_stop_climbing()
	_swimming_active = false
	_jump_buffer_time_left = 0.0
	_coyote_time_left = 0.0
	_motion_on_floor = false
	_grounded_by_sensor = false
	_set_character_state(CharacterState.IDLE)

func set_lua_linear_velocity(value: Vector3) -> void:
	if ImportedPlaceNetwork.send_character_command(self, "set_lua_linear_velocity", value):
		velocity = value
		return
	velocity = value
	_lua_velocity_pending = true
	# Forces arrive between physics ticks; do not cancel their momentum on the
	# immediately following input frame.
	_external_control_lock = maxf(_external_control_lock, 0.15)
	if value.y > 0.0:
		floor_snap_length = 0.0
		_jump_buffer_time_left = 0.0
		_coyote_time_left = 0.0

func _publish_humanoid_state(next_state: int, landing: bool = false, force: bool = false) -> void:
	var humanoid := get_node_or_null("Humanoid")
	var transition: Array[int] = _humanoid_state_machine.force_transition(humanoid, next_state) if force else _humanoid_state_machine.transition(humanoid, next_state, landing)
	if transition.is_empty():
		return
	_roblox_humanoid_state = transition[1]
	if humanoid != null:
		LuaScriptEngine.notify_humanoid_state_changed(humanoid, transition[0], transition[1])

func _publish_humanoid_speed_events() -> void:
	var humanoid := get_node_or_null("Humanoid")
	if humanoid == null:
		return
	var state := get_runtime_humanoid_state()
	var speeds := {
		"Running": Vector2(velocity.x, velocity.z).length() / world_stud_scale if state == 8 else 0.0,
		"Climbing": absf(velocity.dot(Vector3.UP)) / world_stud_scale if state == 12 else 0.0,
		"Swimming": velocity.length() / world_stud_scale if state == 4 else 0.0,
	}
	for event_name in speeds:
		var speed: float = speeds[event_name]
		if not _humanoid_speed_events.has(event_name) or not is_equal_approx(float(_humanoid_speed_events[event_name]), speed):
			_humanoid_speed_events[event_name] = speed
			LuaScriptEngine.fire_roblox_instance_event(humanoid, event_name, [speed])

func request_humanoid_state(state: int) -> void:
	if current_health <= 0 or _is_respawning:
		return
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null and not bool(humanoid.get_meta("bobux_state_enabled_%d" % state, true)):
		return
	ImportedPlaceNetwork.send_character_command(self, "request_humanoid_state", state)
	_refresh_humanoid_jump_velocity()
	match state:
		3: # An explicit Lua ChangeState(Jumping) must also work in mid-air.
			if get_runtime_humanoid_state() == 3:
				return
			# A public Jump also leaves this guide, before its real velocity write.
			_extended_step.clear()
			_requested_humanoid_state = -1
			_stop_climbing()
			velocity.y = jump_velocity_setting
			_humanoid_jump_physics_frame = Engine.get_physics_frames()
			floor_snap_length = 0.0
			_jump_buffer_time_left = 0.0
			_coyote_time_left = 0.0
			_set_character_state(CharacterState.JUMPING)
		5:
			# Freefall is airborne motion, including ascent. Changing an API
			# state must not discard a script's upward impulse.
			_requested_humanoid_state = 5
			_publish_humanoid_state(5, false, true)
		8, 10, 2:
			_requested_humanoid_state = -1
			if humanoid != null:
				humanoid.set_meta("PlatformStand", false)
				humanoid.set_meta("Sit", false)
			if is_instance_valid(_seated_part):
				_leave_seat(false)
			_publish_humanoid_state(state, false, true)
		0, 1, 14, 16:
			_requested_humanoid_state = state
			_stop_climbing()
			if is_instance_valid(_seated_part):
				_leave_seat(false)
			if humanoid != null:
				humanoid.set_meta("PlatformStand", state == 14)
			_publish_humanoid_state(state, false, true)
		13:
			if humanoid != null:
				humanoid.set_meta("Sit", true)
			_publish_humanoid_state(13, false, true)
		15:
			set_health(0.0)
		_:
			return

func move_to(destination: Vector3) -> void:
	if not destination.is_finite():
		return
	ImportedPlaceNetwork.send_character_command(self, "move_to", destination)
	_lua_move_active = false
	_lua_move_part = null
	_lua_move_target = destination
	_lua_move_deadline = Time.get_ticks_msec() + roundi(HUMANOID_CONFIG.float_value("MoveTo.TimeoutSeconds") * 1000.0)

func move_to_part(destination: Vector3, part: Node3D) -> void:
	if not destination.is_finite(): return
	ImportedPlaceNetwork.send_character_move_to_part(self, destination, part)
	_lua_move_active = false
	_lua_move_part = null
	_lua_move_target = destination
	_lua_move_deadline = Time.get_ticks_msec() + roundi(HUMANOID_CONFIG.float_value("MoveTo.TimeoutSeconds") * 1000.0)
	if is_instance_valid(part) and part.is_inside_tree():
		_lua_move_part = part
		_lua_move_part_offset = part.global_transform.affine_inverse() * destination

func _get_lua_move_target() -> Vector3:
	if is_instance_valid(_lua_move_part) and _lua_move_part.is_inside_tree():
		return _lua_move_part.global_transform * _lua_move_part_offset
	return _lua_move_target

func set_humanoid_move(direction: Vector3) -> void:
	if not direction.is_finite():
		return
	ImportedPlaceNetwork.send_character_command(self, "set_humanoid_move", direction)
	_lua_move_deadline = 0
	_lua_move_part = null
	_lua_move_direction = Vector3(direction.x, 0.0, direction.z).limit_length(1.0)
	_lua_move_active = true

func _finish_humanoid_move_to(reached: bool) -> void:
	ImportedPlaceNetwork.notify_humanoid_move_finished(self, reached)
	LuaScriptEngine.fire_roblox_instance_event(get_node("Humanoid"), "MoveToFinished", [reached])

func get_humanoid_move_direction() -> Vector3:
	return _humanoid_move_direction

func _humanoid_auto_rotate_enabled() -> bool:
	var humanoid := get_node_or_null("Humanoid")
	return humanoid == null or bool(humanoid.get_meta("AutoRotate", true))

func apply_external_impulse(delta_velocity: Vector3) -> void:
	if not delta_velocity.is_finite() or current_health <= 0 or _is_preview_instance(): return
	if ImportedPlaceNetwork.send_character_command(self, "apply_external_impulse", delta_velocity): return
	set_lua_linear_velocity(velocity + delta_velocity)
	_external_control_lock = 0.25

func _update_climbing_movement(delta: float, _input_vector: Vector2, world_move_direction: Vector3, _camera_basis: Basis, jump_pressed: bool, input_strength: float = 1.0) -> bool:
	if not _humanoid_state_machine.is_enabled(get_node_or_null("Humanoid"), 12):
		_stop_climbing()
		return false
	if _climbing_active and jump_pressed:
		ClimbSensorModule.release_for_jump(self, _climb_normal)
		# R6 ladder.studio.json: at 11.2 up, the first airborne sample
		# was ~32.4 out and ~40.4 up after one gravity tick. Preserve
		# some upward motion, but never amplify a scripted fast ascent.
		var carry := clampf(velocity.y * 0.6, 0.0, jump_velocity_setting * 0.13)
		var launch := (Vector3.UP * 0.707 + _climb_normal * 0.618) * jump_velocity_setting + Vector3.UP * carry
		_stop_climbing()
		_jump_buffer_time_left = 0.0
		_coyote_time_left = 0.0
		velocity = launch
		_humanoid_jump_physics_frame = Engine.get_physics_frames()
		_controlled_launch_frame = _humanoid_jump_physics_frame
		return false
	if _climbing_active and not _faces_climb(_climb_normal):
		_stop_climbing()
		return false
	var probe_direction := -_climb_normal if _climbing_active else world_move_direction
	if _climbing_active and _climb_crest_target.is_finite():
		if _jump_shelf.descending():
			var speed := _world_units(maxf(0.0, _logical_move_speed)) * HUMANOID_CONFIG.float_value("ClimbController.MoveSpeedFactor")
			var distance := speed * delta * clampf(input_strength * world_move_direction.dot(_climb_normal), 0.0, 1.0)
			if not _jump_shelf.can_descend(self, distance):
				_grip_exit_turn = 0.15
				_stop_climbing()
				return false
			velocity = Vector3.DOWN * (distance / maxf(delta, 0.000001))
			floor_snap_length = 0.0
			_integrate_character_motion(delta)
			_sample_ground_sensor()
			_set_character_state(CharacterState.CLIMBING)
			return true
		if _jump_shelf.holding():
			# The shelf probe has revalidated the actor, face, support and
			# complete exit sweep this tick. No fake floor or positional pin.
			velocity = Vector3.ZERO
			floor_snap_length = 0.0
			_motion_collisions.clear()
			_motion_on_ceiling = false
			_motion_on_floor = false
			_sample_ground_sensor()
			_set_character_state(CharacterState.CLIMBING)
			return true
		var crest_input := _climb_input(world_move_direction, input_strength)
		if crest_input > 0.08 and is_instance_valid(_climb_surface):
			return _move_over_climb_crest(delta, input_strength)
		# A transfer has its own velocity. Releasing input above the
		# deck should not propel the avatar across a narrow top rung.
		if world_move_direction.is_zero_approx() and _climb_crest_target.y <= global_position.y + safe_margin:
			velocity = Vector3.ZERO
		_stop_climbing()
		return false
	var climb_hit := ClimbSensorModule.probe(self, probe_direction, HUMANOID_CONFIG)
	if _climbing_active:
		if climb_hit.is_empty():
			# The torso goes over the top before the feet. Pause/descend while
			# the legs still reach the same truss. Only forward input starts
			# a transfer to the landing, and the route must be clear.
			climb_hit = ClimbSensorModule.below_chest(self, probe_direction, _climb_surface, HUMANOID_CONFIG)
			if climb_hit.is_empty() and _climb_input(world_move_direction, input_strength) > 0.08 and is_instance_valid(_climb_surface) and velocity.y > 0.0:
				_climb_crest_target = ClimbControllerModule.crest_target(self, probe_direction, HUMANOID_CONFIG)
				if _climb_crest_target.is_finite():
					return _move_over_climb_crest(delta)
		if climb_hit.is_empty():
			_stop_climbing()
			return false
		_accept_climb_hit(climb_hit)
	elif not climb_hit.is_empty():
		var hit_normal: Vector3 = Vector3(climb_hit.get("normal", Vector3.ZERO))
		if world_move_direction.length_squared() > 0.001 and world_move_direction.dot(-hit_normal) > 0.08:
			_accept_climb_hit(climb_hit)

	if not _climbing_active:
		return false
	var vertical_input := _climb_input(world_move_direction, input_strength)
	velocity = ClimbControllerModule.velocity_for(velocity / world_stud_scale, _climb_surface, _climb_normal, vertical_input, _logical_move_speed, delta, HUMANOID_CONFIG) * world_stud_scale
	floor_snap_length = 0.0
	_integrate_character_motion(delta)
	_sample_ground_sensor()
	_set_character_state(CharacterState.CLIMBING)
	return true


func _climb_input(world_move_direction: Vector3, input_strength: float) -> float:
	# Humanoid:Move(..., false) speaks world coordinates. Rotating the camera
	# must not invert an active truss climb.
	var vertical := clampf(world_move_direction.dot(-_climb_normal), -1.0, 1.0) * clampf(input_strength, 0.0, 1.0)
	# While actually on the face, a lateral command is a climb, not a
	# horizontal slide. It must never force a step across the top.
	if (absf(world_move_direction.dot(_climb_normal)) <= 0.08 and input_strength > 0.08 and not world_move_direction.is_zero_approx()
			and (not _climb_crest_target.is_finite() or _jump_shelf.within_grip(self))):
		vertical = input_strength
	return clampf(vertical + float(get_meta("bobux_trace_climb_axis", 0.0)), -1.0, 1.0)


func _move_over_climb_crest(delta: float, effort: float = 1.0) -> bool:
	var start := global_position
	var offset := _climb_crest_target - start
	var planar := Vector3(offset.x, 0.0, offset.z)
	var margin := _world_units(HUMANOID_CONFIG.float_value("Motion.SafeMargin"))
	var speed := _world_units(maxf(0.0, _logical_move_speed))
	if _jump_shelf.within_grip(self):
		speed *= HUMANOID_CONFIG.float_value("ClimbController.MoveSpeedFactor") * clampf(effort, 0.0, 1.0)
	if planar.length() <= margin or speed <= 0.0:
		_stop_climbing()
		_update_character_state(false)
		return false
	# Follow the same upward-then-forward path that was tested by the
	# planner. Moving diagonally up into a higher deck can catch the shins
	# on its lip even if the full swept path is otherwise free.
	var motion := Vector3.UP * minf(offset.y, speed * delta) if offset.y > margin else planar.limit_length(speed * delta)
	velocity = motion / maxf(delta, 0.000001)
	floor_snap_length = 0.0
	_integrate_character_motion(delta)
	var progress := (global_position - start).dot(motion.normalized())
	if progress <= minf(margin, motion.length() * 0.25):
		_stop_climbing()
		velocity.y = 0.0
		_update_character_state(false)
		return true
	if Vector2(global_position.x - _climb_crest_target.x, global_position.z - _climb_crest_target.z).length() <= margin:
		_stop_climbing()
		# This last displacement was a motor correction to a measured
		# point. Do not launch off a narrow rung with its residual speed.
		velocity = Vector3.ZERO
		_update_character_state(false)
	else:
		_set_character_state(CharacterState.CLIMBING)
	return true

func _update_swimming_contact() -> void:
	var water := _find_overlapping_special_node(["roblox_water"], ["Water"], ["TerrainWater", "Water"])
	_swimming_active = water != null and _humanoid_state_machine.is_enabled(get_node_or_null("Humanoid"), 4)
	_water_volume = water
	if _swimming_active:
		_stop_climbing()
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		floor_snap_length = 0.0
	elif motion_mode != CharacterBody3D.MOTION_MODE_GROUNDED:
		motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		floor_snap_length = 0.0

# Convert only the render yaw. The collision root, camera, velocity and
# published schema deliberately keep their existing ownership/frame.
func _move_yaw_in_body(world_direction: Vector3, parent_basis: Basis) -> float:
	var legacy := atan2(world_direction.x, world_direction.z)
	var up := parent_basis.y.normalized()
	# Parent tilt can couple the swim animation's pitch into its world
	# heading. Do not reinterpret arbitrary authored tilted CFrames here.
	if not up.is_finite() or up.y <= 0.0 or Vector2(up.x, up.z).length_squared() > 0.0000000001:
		return legacy
	var right := Vector2(parent_basis.x.x, parent_basis.x.z)
	var forward := Vector2(parent_basis.z.x, parent_basis.z.z)
	var determinant := right.cross(forward)
	if not is_finite(determinant) or absf(determinant) <= 0.00000001 * right.length() * forward.length():
		return legacy
	var heading := Vector2(world_direction.x, world_direction.z)
	# Solve the two horizontal columns for a local direction. Division by
	# the determinant's magnitude cancels in atan2; its sign matters.
	var side := signf(determinant)
	return atan2(heading.cross(forward) * side, right.cross(heading) * side)


func _run_swimming_movement(delta: float, input_vector: Vector2, jump_pressed: bool) -> void:
	var camera_basis := Basis.from_euler(Vector3(0.0, camera_pivot.global_rotation.y, 0.0))
	var direction := camera_basis * Vector3(input_vector.x, 0.0, input_vector.y)
	direction.y = 0.0
	if _is_text_input_focused():
		direction = Vector3.ZERO
	elif input_vector.length_squared() > 0.01:
		_lua_move_active = false
		_lua_move_deadline = 0
	elif _lua_move_active:
		direction = _lua_move_direction
	elif _lua_move_deadline > 0:
		var offset := _get_lua_move_target() - global_position
		offset.y = 0.0
		if offset.length() <= _world_units(1.0) or Time.get_ticks_msec() >= _lua_move_deadline:
			_lua_move_deadline = 0
			_finish_humanoid_move_to(offset.length() <= _world_units(1.0))
		else:
			direction = offset.normalized()
	_humanoid_move_direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.ZERO
	var input_strength := clampf(direction.length(), 0.0, 1.0)
	if direction.length_squared() > 0.001:
		direction = direction.normalized()
		var target_angle := _move_yaw_in_body(direction, global_basis)
		if _humanoid_auto_rotate_enabled():
			visuals.rotation.y = lerp_angle(visuals.rotation.y, target_angle, clampf(delta * LOCAL_TURN_LERP_SPEED, 0.0, 1.0))
	var vertical_input := 1.0 if Input.is_action_pressed("jump") or jump_pressed else -0.08
	# Public Humanoid.WalkSpeed contract: swimming is 87.5% of WalkSpeed.
	var target_velocity := direction * _world_units(_logical_move_speed * HUMANOID_CONFIG.float_value("Swimming.MoveSpeedFactor")) * input_strength
	target_velocity.y = (
		_world_units(HUMANOID_CONFIG.float_value("Swimming.VerticalSpeed")) * vertical_input
		if vertical_input > 0.0
		else -_world_units(HUMANOID_CONFIG.float_value("Swimming.IdleSinkSpeed"))
	)
	velocity = velocity.move_toward(target_velocity, _world_units(HUMANOID_CONFIG.float_value("Swimming.Acceleration")) * delta)
	_integrate_character_motion(delta)
	_set_character_state(CharacterState.SWIMMING)

func _seat_from_contact(collider: Variant, shape_index: int) -> Node3D:
	if not is_instance_valid(collider): return null
	var part: Node = LuaScriptEngine.BobuxInstance.wrap(self)._part_from_raycast_collider(collider, shape_index)
	var candidate := _special_ancestor(part, [], ["Seat", "VehicleSeat"], [])
	if not candidate is Node3D or bool(candidate.get_meta("Disabled", candidate.get_meta("disabled", false))): return null
	var occupant: Variant = candidate.get_meta("Occupant") if candidate.has_meta("Occupant") else null
	if is_instance_valid(occupant) and occupant.get_parent() != self: return null
	return candidate as Node3D

func _find_seat_below() -> Node3D:
	if get_world_3d() == null: return null
	# A foot can land on the edge while the centre ray misses the cushion.
	# Resolve the actual shape of a welded assembly, not its chassis owner.
	for contact in _motion_collisions:
		if contact.get_normal().dot(Vector3.UP) < 0.5: continue
		var seat := _seat_from_contact(contact.get_collider(), contact.get_collider_shape_index())
		if seat != null: return seat
	for offset in [Vector3.ZERO, Vector3(0.45,0,0), Vector3(-0.45,0,0), Vector3(0,0,0.35), Vector3(0,0,-0.35)]:
		var origin: Vector3 = global_position + (Vector3.UP * 1.2 + offset) * _world_units(1.0)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * _world_units(2.0))
		query.exclude = [get_rid()]
		query.collision_mask = _get_player_and_world_collision_mask()
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		var seat := _seat_from_contact(hit.get("collider"), int(hit.get("shape", -1)))
		if seat != null: return seat
	return null

func _enter_seat(seat: Node3D) -> void:
	if not _humanoid_state_machine.is_enabled(get_node_or_null("Humanoid"), 13):
		return
	if seat == null or _seated_part == seat or bool(seat.get_meta("Disabled", seat.get_meta("disabled", false))):
		return
	var bridge := get_node_or_null("/root/ImportedPlaceNetwork")
	if bridge != null and not bridge.seat_entry_allowed(self, seat): return
	var occupant: Variant = preload("res://addons/roblox_runtime/roblox_seat_authority.gd").occupant(seat)
	if is_instance_valid(occupant) and occupant.get_parent() != self: return
	if is_instance_valid(_seated_part) and _seated_part != seat: _leave_seat(false)
	if bool(seat.get_meta("attribute_BobuxVehicle", false)):
		preload("res://addons/roblox_runtime/roblox_vehicle_motor.gd").ensure(seat)
	elif bool(seat.get_meta("attribute_BobuxAircraft", false)):
		preload("res://addons/roblox_runtime/roblox_aircraft_motor.gd").ensure(seat)
	_seated_part = seat
	_seat_collision_body = preload("res://addons/roblox_runtime/roblox_part_physics.gd").body_for(seat)
	if is_instance_valid(_seat_collision_body):
		add_collision_exception_with(_seat_collision_body)
		_seat_collision_body.add_collision_exception_with(self)
	_stop_climbing()
	velocity = Vector3.ZERO
	var humanoid := _ensure_humanoid_api_node()
	humanoid.set_meta("Sit", true)
	humanoid.set_meta("SeatPart", seat)
	seat.set_meta("Occupant", humanoid)
	var weld := seat.get_node_or_null("SeatWeld")
	var create_weld := weld == null
	if create_weld: weld = Node.new()
	weld.name = "SeatWeld"
	weld.set_meta("roblox_class", "Weld")
	weld.set_meta("bobux_seat_weld", true)
	weld.set_meta("Part0", seat)
	weld.set_meta("Part1", get_node_or_null("Torso"))
	weld.set_meta("C0", LuaScriptEngine.BobuxCFrame.new(Transform3D(Basis.IDENTITY, Vector3(0, absf(seat.scale.y) / _world_units(2.0) + 1.5, 0))))
	LuaScriptEngine.BobuxInstance.wrap(seat) # Install the ChildAdded/Removed bridge before parenting.
	if create_weld: seat.add_child(weld)
	_seat_property_changed(seat, "Occupant")
	_seat_property_changed(humanoid, "Sit")
	_seat_property_changed(humanoid, "SeatPart")
	_set_character_state(CharacterState.SEATED)
	if bridge != null: bridge.seat_state_changed(self, seat, true)

func _seat_property_changed(target: Node, property_name: String) -> void:
	var bridge := get_node_or_null("/root/ImportedPlaceNetwork")
	if bridge != null: bridge.mark_changed(target, property_name)
	LuaScriptEngine.fire_roblox_instance_event(target, "PropertyChanged_" + property_name, [])
	LuaScriptEngine.fire_roblox_instance_event(target, "Changed", [property_name])

func _set_seat_input(seat: Node, input_vector: Vector2) -> void:
	if str(seat.get_meta("roblox_class", "")) != "VehicleSeat": return
	var values := {"ThrottleFloat": -input_vector.y, "SteerFloat": input_vector.x, "Throttle": int(signf(-input_vector.y)), "Steer": int(signf(input_vector.x))}
	for key in values:
		if seat.get_meta(key, 0) != values[key]:
			seat.set_meta(key, values[key])
			_seat_property_changed(seat, key)
	var bridge := get_node_or_null("/root/ImportedPlaceNetwork")
	if bridge != null: bridge.forward_seat_input(self, seat, input_vector)

func _update_seated_movement(jump_pressed: bool, input_vector: Vector2 = Vector2.ZERO) -> bool:
	# Do not restart the exit cooldown on every ordinary walking frame.
	if _seated_part == null: return false
	if not is_instance_valid(_seated_part) or not _seated_part.is_inside_tree():
		_leave_seat(false)
		return false
	if jump_pressed and bool(_seated_part.get_meta("bobux_seat_jump_exit", true)):
		_leave_seat(true)
		return false
	_set_seat_input(_seated_part, Vector2.ZERO if _is_text_input_focused() else input_vector)
	var up := _seated_part.global_basis.y.normalized()
	var seat_half_height := maxf(absf(_seated_part.scale.y) * 0.5, _world_units(0.2))
	var target_position := _seated_part.global_position + up * (seat_half_height + _world_units(SEAT_ATTACH_HEIGHT))
	var weld := _seated_part.get_node_or_null("SeatWeld")
	if weld != null and get_node_or_null("Torso") != null:
		var wrapper = LuaScriptEngine.BobuxInstance.wrap(_seated_part)
		var weld_wrapper = LuaScriptEngine.BobuxInstance.wrap(weld)
		var target_frame: Transform3D = wrapper._get(&"CFrame").transform * weld_wrapper._get(&"C0").transform * weld_wrapper._get(&"C1").transform.affine_inverse()
		target_position = wrapper._roblox_point_to_godot(target_frame.origin) - global_basis * get_node("Torso").position
	global_position = target_position
	rotation.y = _seated_part.global_rotation.y
	visuals.rotation.y = 0
	_unconstrained_ground_yaw = INF
	velocity = Vector3.ZERO
	floor_snap_length = 0.0
	_set_character_state(CharacterState.SEATED)
	return true

func _leave_seat(apply_jump: bool) -> void:
	# Walking directions are world-space; the seat temporarily rotates the
	# character root. Preserve the camera's view while returning to an upright
	# root, otherwise W and the foot collision remain rotated by the vehicle.
	# A repeated authoritative empty-seat state must not rotate a character
	# that never entered a seat (for example after a queued CFrame teleport).
	# A real/stale seat binding still receives the existing upright cleanup.
	var had_seat_transform := _seated_part != null or is_instance_valid(_seat_collision_body) or _character_state == CharacterState.SEATED
	if had_seat_transform:
		var camera_frame := camera_pivot.global_transform if camera_pivot != null else Transform3D.IDENTITY
		var facing := visuals.global_rotation.y if visuals != null else global_rotation.y
		rotation = Vector3.ZERO
		if camera_pivot != null: camera_pivot.global_transform = camera_frame
		if visuals != null: visuals.global_rotation.y = facing
	if is_instance_valid(_seat_collision_body):
		remove_collision_exception_with(_seat_collision_body)
		_seat_collision_body.remove_collision_exception_with(self)
	_seat_collision_body = null
	var was_seated := is_instance_valid(_seated_part)
	var old_seat: Node = _seated_part if was_seated else null
	var bridge := get_node_or_null("/root/ImportedPlaceNetwork")
	if bridge != null and old_seat != null: bridge.forward_seat_leave(self, old_seat)
	if _seated_part != null and is_instance_valid(_seated_part):
		_set_seat_input(_seated_part, Vector2.ZERO)
		_seated_part.set_meta("Occupant", null)
		_seat_property_changed(_seated_part, "Occupant")
		var weld := _seated_part.get_node_or_null("SeatWeld")
		if weld != null:
			_seated_part.remove_child(weld)
			weld.queue_free()
	_seated_part = null
	_seat_exit_ready_at_msec = Time.get_ticks_msec() + SEAT_EXIT_COOLDOWN_MSEC
	var humanoid := _ensure_humanoid_api_node()
	humanoid.set_meta("Sit", false)
	humanoid.set_meta("SeatPart", null)
	if was_seated:
		_seat_property_changed(humanoid, "Sit")
		_seat_property_changed(humanoid, "SeatPart")
		# Publish the state exit after clearing SeatPart; the common Humanoid
		# event bridge emits Seated(false, nil) exactly once.
		_publish_humanoid_state(8, false, true)
	floor_snap_length = 0.0 if apply_jump else 0.0
	if apply_jump:
		velocity = Vector3.UP * jump_velocity_setting
		_humanoid_jump_physics_frame = Engine.get_physics_frames()
	_reset_all_physics_interpolation()
	if bridge != null and was_seated: bridge.seat_state_changed(self, old_seat, false)

func _find_overlapping_special_node(groups: Array[String], classes: Array[String], material_names: Array[String]) -> Node:
	if get_world_3d() == null:
		return null
	for collision_shape in [collision_humanoid_root_part, collision_left_leg, collision_right_leg, collision_torso, collision_head, collision_left_arm, collision_right_arm]:
		if collision_shape == null or collision_shape.disabled or collision_shape.shape == null:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = collision_shape.shape
		query.transform = collision_shape.global_transform
		query.margin = 0.08
		query.collision_mask = 0x7FFFFFFF
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = [get_rid()]
		for result in get_world_3d().direct_space_state.intersect_shape(query, 32):
			var node := _special_ancestor(result.get("collider"), groups, classes, material_names)
			if node != null:
				return node
	return null

func _node_has_special_role(value: Variant, groups: Array[String], classes: Array[String]) -> bool:
	return _special_ancestor(value, groups, classes, []) != null

func _special_ancestor(value: Variant, groups: Array[String], classes: Array[String], material_names: Array[String]) -> Node:
	var cursor := value as Node if value is Node else null
	while cursor != null:
		for group_name in groups:
			if cursor.is_in_group(group_name):
				return cursor
		var roblox_class := str(cursor.get_meta("roblox_class", ""))
		if roblox_class in classes:
			return cursor
		var material_name := str(cursor.get_meta("material_type", cursor.get_meta("roblox_material_name", "")))
		if material_name in material_names:
			return cursor
		cursor = cursor.get_parent()
	return null

func _faces_climb(normal: Vector3) -> bool:
	if not _humanoid_auto_rotate_enabled():
		return ClimbSensorModule._faces_surface(self, normal)
	# Local movement turns the visible torso without rotating the authored
	# HRP. In lock modes the torso follows the camera, not the movement.
	# 30 degrees is a conservative engineering cone, not a native constant.
	var heading := visuals.global_basis.z.slide(Vector3.UP).normalized()
	return heading.dot(-normal.slide(Vector3.UP).normalized()) > 0.8660254


func _accept_climb_hit(hit: Dictionary) -> void:
	if not _faces_climb(hit.get("normal", Vector3.ZERO)):
		_stop_climbing()
		return
	_climbing_active = true
	_climb_surface = hit.get("truss_part", hit.get("collider")) as Node if hit.get("truss_part", hit.get("collider")) is Node else null
	_climb_normal = Vector3(hit.get("normal", Vector3.ZERO)).normalized()
	_climb_normal.y = 0.0
	if _climb_normal.length_squared() > 0.001:
		_climb_normal = _climb_normal.normalized()
	_coyote_time_left = 0.0
	_jump_buffer_time_left = 0.0

func _stop_climbing() -> void:
	_climb_crest_target = Vector3.INF
	_climbing_active = false
	_climb_surface = null
	_climb_normal = Vector3.ZERO

func _character_state_name(state: int) -> String:
	match state:
		CharacterState.WALKING, CharacterState.RUNNING:
			return "Running"
		CharacterState.JUMPING:
			return "Jumping"
		CharacterState.FALLING:
			return "Freefall"
		CharacterState.SEATED:
			return "Seated"
		CharacterState.CLIMBING:
			return "Climbing"
		CharacterState.SWIMMING:
			return "Swimming"
		CharacterState.DEAD:
			return "Dead"
		_:
			return "RunningNoPhysics" if state == CharacterState.IDLE else "None"

func _try_auto_step_up(move_direction: Vector3, delta: float, was_on_floor: bool) -> bool:
	return GroundControllerModule.try_step(self, move_direction, delta, was_on_floor, _motion_collisions, HUMANOID_CONFIG)

# The solver/config use studs. These adapters only support saved pre-migration
# maps whose entire world was authored at 0.5 Godot units per stud.
func _air_vertical(delta: float) -> float:
	return AirControllerModule.update_vertical(velocity.y / world_stud_scale, delta, HUMANOID_CONFIG, _get_current_gravity() / world_stud_scale) * world_stud_scale

func _ground_vertical(delta: float) -> float:
	if _ground_sensor.get("hit_part") == null:
		return velocity.y - _get_current_gravity() * delta
	return GroundControllerModule.update_vertical(velocity.y / world_stud_scale, _ground_hit_distance, _ground_sensor.get("hit_part") != null, delta, HUMANOID_CONFIG) * world_stud_scale

func _sample_ground_sensor() -> bool:
	_ground_sensor.call("sense", self, HUMANOID_CONFIG)
	_ground_hit_distance = float(_ground_sensor.get("hit_distance"))
	_ground_hit_normal = Vector3(_ground_sensor.get("hit_normal"))
	_grounded_by_sensor = bool(_ground_sensor.call("is_grounded", HUMANOID_CONFIG))
	if _extended_step.supports(self):
		_grounded_by_sensor = true
		return true
	return _grounded_by_sensor and velocity.y <= _world_units(HUMANOID_CONFIG.float_value("GroundController.GroundTolerance")) * Engine.physics_ticks_per_second

func _ground_support_horizontal_velocity() -> Vector3:
	var support := _ground_sensor.hit_part as RigidBody3D
	if not is_instance_valid(support) or support.freeze:
		return Vector3.ZERO
	# The collision witness may be any corner of the sole. Carry yaw at
	# the rider's centre so the axis itself stays still. Keep the actual
	# contact height for the horizontal components of pitch and roll.
	var contact := Vector3(global_position.x, _ground_sensor.hit_position.y, global_position.z)
	var offset := contact - support.global_position
	var surface_velocity: Vector3 = support.linear_velocity + support.angular_velocity.cross(offset)
	return Vector3(surface_velocity.x, 0.0, surface_velocity.z)

func _move_with_replica_support() -> void:
	if _replica_support_id == 0 or not global_position.is_equal_approx(_replica_support_rider_position):
		return
	var support := instance_from_id(_replica_support_id) as RigidBody3D
	if not is_instance_valid(support) or not support.is_inside_tree() or not support.freeze:
		return
	# Replicas move when the server pose arrives. Apply its displacement once,
	# including rotation around the point where the rider was standing.
	var target := support.global_transform * (_replica_support_transform.affine_inverse() * global_position)
	var displacement := target - global_position
	if displacement.length_squared() > 0.0000001 and displacement.length() < _world_units(12.0):
		move_and_collide(displacement, false, safe_margin)

func _remember_replica_support() -> void:
	_replica_support_id = 0
	if is_instance_valid(_seated_part) or not _sample_ground_sensor():
		return
	var support := _ground_sensor.hit_part as RigidBody3D
	if not is_instance_valid(support) or not bool(support.get_meta("bobux_replicated_physics", false)):
		return
	_replica_support_id = support.get_instance_id()
	_replica_support_transform = support.global_transform
	_replica_support_rider_position = global_position

func _integrate_character_motion(delta: float, support_velocity := Vector3.ZERO) -> void:
	_motion_collisions.clear()
	_motion_on_ceiling = false
	_motion_on_floor = false
	var remaining := (velocity + support_velocity) * delta
	# The support spring can have a small positive Y speed while still grounded.
	# Treating that as airborne removes step clearance and makes a tiny next
	# ledge stop horizontal motion. The sensor already rejects real jump speed.
	var lower_hit: Dictionary = _ground_sensor.sweep_lower_body(self, remaining, HUMANOID_CONFIG, _sample_ground_sensor())
	if not lower_hit.is_empty() and _jump_shelf.try_jump_step(self, lower_hit.normal, remaining, delta, HUMANOID_CONFIG):
		velocity.y = 0.0
		remaining.y = 0.0
		lower_hit = _ground_sensor.sweep_lower_body(self, remaining, HUMANOID_CONFIG, false)
	if not lower_hit.is_empty():
		remaining = lower_hit.motion
		velocity = lower_hit.velocity
	var landing: Dictionary = _ground_sensor.sweep_landing(self, remaining, HUMANOID_CONFIG)
	if not landing.is_empty():
		remaining.y *= float(landing.fraction)
		velocity.y = 0.0
		_motion_on_floor = true
	# R6 legs are queryable even when their CanCollide is false. Sweep the
	# full support footprint so a fast landing cannot bury feet below the floor.
	_sample_ground_sensor()
	if velocity.y <= 0.0 and is_finite(_ground_hit_distance):
		var gap := maxf(0.0, _ground_hit_distance - HUMANOID_CONFIG.float_value("GroundController.GroundOffset")) * world_stud_scale
		# A descending character can reach the old footprint height without
		# reaching the slope at the new XZ. Don't cancel gravity in midair.
		if landing.is_empty() and not _grounded_by_sensor:
			gap += _ground_sensor.projected_drop(remaining)
		if -remaining.y >= gap:
			remaining.y = -gap
			velocity.y = 0.0
	var iteration_limit := HUMANOID_CONFIG.int_value("Motion.MaxCollisionIterations")
	var max_slope_dot := cos(deg_to_rad(HUMANOID_CONFIG.float_value("MaxSlopeAngle")))
	for _iteration in range(iteration_limit):
		if remaining.length_squared() <= 0.0000000001:
			break
		var collision := move_and_collide(remaining, false, safe_margin)
		if collision == null:
			break
		_motion_collisions.append(collision)
		var normal := collision.get_normal()
		if normal.dot(Vector3.UP) < 0.0:
			_motion_on_ceiling = true
		if normal.dot(Vector3.UP) >= max_slope_dot:
			_motion_on_floor = true
		if velocity.dot(normal) < 0.0:
			velocity = velocity.slide(normal)
		remaining = collision.get_remainder().slide(normal)
	if _motion_on_floor and velocity.y < 0.0:
		velocity.y = 0.0
	_sample_ground_sensor()
	if not landing.is_empty() and not _grounded_by_sensor and _ground_sensor.can_finish_slope(self, landing, HUMANOID_CONFIG):
		if _try_auto_step_up(Vector3.ZERO, delta, true):
			_sample_ground_sensor()
	_motion_on_floor = _motion_on_floor or _grounded_by_sensor

func _update_safe_position_and_unstuck(delta: float) -> void:
	if _is_preview_instance() or _is_network_gameplay_frozen():
		_previous_physics_position = global_position
		return
	if is_instance_valid(_seated_part):
		# A seat weld intentionally places the avatar collision boxes inside the vehicle.
		# Walking overlap recovery must never fight that attachment.
		_previous_physics_position = global_position
		_stuck_timer = 0.0
		return

	var moved_distance: float = global_position.distance_to(_previous_physics_position)
	if moved_distance > _world_units(MAX_UNAUTHORISED_FRAME_DISPLACEMENT) and Time.get_ticks_msec() >= _teleport_ready_at_msec and not _is_respawning:
		global_position = _previous_physics_position
		velocity = Vector3.ZERO
		_reset_all_physics_interpolation()
		return

	var overlaps_world: bool = _is_body_overlapping_world()
	if not _extended_step.supports(self) and _sample_ground_sensor() and not overlaps_world and (not _has_safe_position or moved_distance > _world_units(HUMANOID_CONFIG.float_value("Motion.UnstuckMinSafeDistance"))):
		_last_safe_position = global_position
		_has_safe_position = true

	# Solver jitter inside intersecting meshes is still an overlap. It must not
	# reset the timer every frame and prevent recovery indefinitely.
	if overlaps_world:
		_stuck_timer += delta
		if _stuck_timer >= UNSTUCK_STATIONARY_SECONDS:
			_recover_world_overlap()
	else:
		_stuck_timer = 0.0

	_previous_physics_position = global_position

func _recover_world_overlap() -> bool:
	var candidates: Array[Vector3] = []
	if _has_safe_position and global_position.distance_to(_last_safe_position) < _world_units(12.0):
		candidates.append(_last_safe_position + Vector3.UP * _world_units(SAFE_REPOSITION_LIFT))
	if _is_vector3_finite(respawn_position) and (_has_checkpoint or respawn_position != Vector3.ZERO):
		candidates.append(respawn_position + Vector3.UP * _world_units(SAFE_REPOSITION_LIFT))
	# A moved/resized part may engulf a stationary or newly spawned character.
	# Find a clear body-and-feet volume even when no previous safe position exists.
	for distance in [0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 8.0, 12.0, 20.0, 32.0]:
		for direction in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3(1, 0, 1).normalized(), Vector3(-1, 0, 1).normalized(), Vector3(1, 0, -1).normalized(), Vector3(-1, 0, -1).normalized()]:
			candidates.append(global_position + direction * _world_units(distance))
	for candidate in candidates:
		if _is_body_overlapping_world_at(candidate):
			continue
		global_position = candidate
		_previous_physics_position = candidate
		velocity = Vector3.ZERO
		_stuck_timer = 0.0
		_reset_all_physics_interpolation()
		return true
	_stuck_timer = 0.0
	return false

func _is_body_overlapping_world() -> bool:
	return _is_body_overlapping_world_at(global_position)


func _is_body_overlapping_world_at(target_root_position: Vector3) -> bool:
	if get_world_3d() == null:
		return false
	var shapes: Array[CollisionShape3D] = []
	for collision_shape in [collision_humanoid_root_part, collision_left_leg, collision_right_leg, collision_torso, collision_head, collision_left_arm, collision_right_arm]:
		if collision_shape != null and not collision_shape.disabled and collision_shape.shape != null:
			shapes.append(collision_shape)
	for collision_shape in shapes:
		var query_shape: Shape3D = collision_shape.shape.duplicate() as Shape3D
		if query_shape is BoxShape3D:
			var box := query_shape as BoxShape3D
			box.size = Vector3(maxf(box.size.x - 0.04, 0.05), maxf(box.size.y - 0.04, 0.05), maxf(box.size.z - 0.04, 0.05))
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = query_shape
		query.transform = collision_shape.global_transform
		query.transform.origin += target_root_position - global_position
		query.collision_mask = _get_world_collision_mask()
		query.margin = 0.0
		query.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return true
	return false

func _smooth_camera_follow(_delta: float) -> void:
	if camera_pivot == null:
		return
	if camera_pivot.top_level:
		return
	camera_pivot.position = Vector3(0.0, _world_units(CAMERA_FIRST_PERSON_HEIGHT if is_first_person else CAMERA_THIRD_PERSON_HEIGHT) * _avatar_body_factor, 0.0)

func _update_local_camera_rig_render_phase(_delta: float) -> void:
	_restore_camera_after_script()
	if _is_scriptable_camera(): return
	if camera_pivot == null:
		return
	var camera_height := _world_units(CAMERA_FIRST_PERSON_HEIGHT if is_first_person else CAMERA_THIRD_PERSON_HEIGHT) * _avatar_body_factor
	if camera_pivot.top_level:
		var render_origin := _get_local_camera_render_anchor_position()
		if render_origin.distance_to(global_position) > _world_units(CAMERA_INTERPOLATION_TELEPORT_THRESHOLD):
			render_origin = global_position
			_reset_local_camera_anchor(global_position)
		camera_pivot.global_position = render_origin + Vector3(0.0, camera_height, 0.0)
		camera_pivot.rotation.z = 0.0
	else:
		camera_pivot.position = Vector3(0.0, camera_height, 0.0)
	_update_camera_collision_distance(_delta)

func _is_scriptable_camera() -> bool:
	if player_camera == null: return false
	var camera_type: Variant = player_camera.get_meta("CameraType", "Custom")
	return str(camera_type).ends_with("Scriptable") or ((camera_type is int or camera_type is float) and int(camera_type) == 6)

func _restore_camera_after_script() -> void:
	if player_camera == null or not player_camera.has_meta("bobux_camera_written_msec"): return
	# Custom camera writes are temporary. Scriptable cameras deliberately retain
	# their pose until their script switches back to Custom.
	var camera_type: Variant = player_camera.get_meta("CameraType", "Custom")
	if str(camera_type).ends_with("Scriptable") or ((camera_type is int or camera_type is float) and int(camera_type) == 6): return
	if Time.get_ticks_msec() - int(player_camera.get_meta("bobux_camera_written_msec")) <= 200: return
	player_camera.remove_meta("bobux_camera_written_msec")
	player_camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, spring_arm.get_hit_length()))
	player_camera.reset_physics_interpolation()

func _set_camera_desired_spring_length(value: float) -> void:
	_camera_desired_spring_length = clampf(value, 0.0, 20.0)
	if spring_arm != null and _camera_desired_spring_length < 0.5:
		spring_arm.spring_length = _world_units(_camera_desired_spring_length)

func _update_camera_collision_distance(delta: float) -> void:
	if spring_arm == null:
		return
	if camera_pivot == null:
		return
	if _camera_desired_spring_length <= 0.05 or is_first_person:
		spring_arm.spring_length = _world_units(_camera_desired_spring_length)
		return
	var desired_world_length := _world_units(_camera_desired_spring_length)
	var adjusted_length := desired_world_length
	var world := get_world_3d()
	if world != null and is_inside_tree():
		var origin := camera_pivot.global_position
		var direction := camera_pivot.global_transform.basis.z.normalized()
		var target := origin + direction * desired_world_length
		var query := PhysicsRayQueryParameters3D.create(origin, target)
		query.exclude = [get_rid()]
		query.collision_mask = _get_world_collision_mask()
		query.collide_with_bodies = true
		query.collide_with_areas = false
		var hit := world.direct_space_state.intersect_ray(query)
		if hit.has("position"):
			var hit_position: Vector3 = hit["position"]
			var adjusted_world_length := maxf(
				_world_units(CAMERA_COLLISION_MIN_DISTANCE),
				origin.distance_to(hit_position) - _world_units(CAMERA_COLLISION_MARGIN)
			)
			adjusted_length = minf(desired_world_length, adjusted_world_length)
	if delta <= 0.0 or adjusted_length < spring_arm.spring_length:
		spring_arm.spring_length = adjusted_length
	else:
		var alpha := clampf(delta * CAMERA_COLLISION_RETURN_SPEED, 0.0, 1.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, adjusted_length, alpha)

func _record_local_camera_physics_anchor() -> void:
	if not _is_local_authority_safe():
		return
	var now_usec := Time.get_ticks_usec()
	if not _camera_anchor_initialized:
		_reset_local_camera_anchor(global_position)
		_last_physics_timestamp_us = now_usec
		return
	_camera_anchor_previous_position = _camera_anchor_current_position
	_camera_anchor_current_position = global_position
	if _last_physics_timestamp_us > 0:
		var measured_step := now_usec - _last_physics_timestamp_us
		if measured_step >= 1000 and measured_step <= 100000:
			_physics_step_duration_us = measured_step
	_last_physics_timestamp_us = now_usec

func _reset_local_camera_anchor(anchor_position: Vector3) -> void:
	_camera_anchor_previous_position = anchor_position
	_camera_anchor_current_position = anchor_position
	_camera_anchor_initialized = true
	_last_physics_timestamp_us = Time.get_ticks_usec()
	var physics_ticks := maxf(float(Engine.physics_ticks_per_second), 1.0)
	_physics_step_duration_us = maxi(1000, roundi(1000000.0 / physics_ticks))

func _get_local_camera_render_anchor_position() -> Vector3:
	if not _camera_anchor_initialized:
		_reset_local_camera_anchor(global_position)
	var time_since_last_physics := float(Time.get_ticks_usec() - _last_physics_timestamp_us)
	var step_duration := float(maxi(_physics_step_duration_us, 1000))
	var fraction := clampf(time_since_last_physics / step_duration, 0.0, 1.0)
	return _camera_anchor_previous_position.lerp(_camera_anchor_current_position, fraction)

func _apply_camera_rotation_delta(yaw_delta: float, pitch_delta: float) -> void:
	if camera_pivot == null:
		return
	var preferences := get_node_or_null("/root/ClientPreferences")
	if preferences != null:
		var sensitivity := float(preferences.values.get("mouse_sensitivity", 1.0))
		yaw_delta *= sensitivity
		pitch_delta *= sensitivity * (-1.0 if preferences.values.get("invert_y", false) else 1.0)
	camera_pivot.rotation.y -= yaw_delta
	camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - pitch_delta, CAMERA_MIN_PITCH, CAMERA_MAX_PITCH)
	_sync_visual_rotation_to_camera_if_needed()

func _sync_visual_rotation_to_camera_if_needed() -> void:
	if visuals == null or camera_pivot == null:
		return
	if _humanoid_auto_rotate_enabled() and (is_shift_lock or is_first_person):
		visuals.rotation.y = camera_pivot.rotation.y + PI

func get_visual_character_state(delta: float = 0.0) -> int:
	var frame := Engine.get_physics_frames()
	if frame != _visual_locomotion_frame:
		_visual_locomotion_frame = frame
		var local := _is_local_authority_safe()
		_visual_locomotion.advance(_character_state if local else network_character_state,velocity if local else network_velocity,delta,world_stud_scale)
	return _visual_locomotion.state

func _advance_swim_animation(swim_velocity: Vector3, delta: float) -> void:
	# Sink drift below the dead band is not an intentional stroke.
	var full_speed := maxf(move_speed * HUMANOID_CONFIG.float_value("Swimming.MoveSpeedFactor"), 0.001)
	var normalized_speed := swim_velocity.length() / full_speed
	var target_weight := smoothstep(0.16, 0.80, normalized_speed)
	animation_weight = lerpf(animation_weight, target_weight, 1.0 - exp(-8.0 * delta))
	animation_airborne = false
	animation_cycle = wrapf(animation_cycle + delta * lerpf(3.6, 6.1, animation_weight), 0.0, TAU)

func _resting_on_grip() -> bool:
	return _climbing_active and (_jump_shelf.holding() or
		(not _climb_crest_target.is_finite() and absf(velocity.y) < _world_units(0.02)))


func _update_animation_state(delta: float) -> void:
	get_visual_character_state(delta)
	if _character_state == CharacterState.DEAD:
		animation_weight = 0.0
		animation_airborne = false
		return
	if _character_state == CharacterState.SEATED:
		animation_weight = 0.0
		animation_airborne = false
		return
	if _character_state == CharacterState.SWIMMING:
		_advance_swim_animation(velocity, delta)
		return
	if _climbing_active:
		if _resting_on_grip():
			# Zero playback, not zero blend weight. Keep the current phase.
			animation_airborne = false
			return
		animation_weight = clampf(
			maxf(
				absf(velocity.y) / maxf(move_speed * HUMANOID_CONFIG.float_value("ClimbController.MoveSpeedFactor"), 0.001),
				Vector2(velocity.x, velocity.z).length() / maxf(move_speed * HUMANOID_CONFIG.float_value("ClimbController.MoveSpeedFactor"), 0.001)
			),
			0.25,
			1.0
		)
		animation_airborne = false
		animation_cycle = wrapf(animation_cycle + delta * WALK_CYCLE_SPEED * maxf(animation_weight, 0.45), 0.0, TAU)
		return
	var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
	animation_weight = move_toward(animation_weight, clampf(horizontal_speed / maxf(move_speed, 0.001), 0.0, 1.0), delta * 8.0)
	animation_airborne = get_visual_character_state(delta) in [CharacterState.JUMPING,CharacterState.FALLING]
	if animation_weight > 0.05 and not animation_airborne:
		animation_cycle = wrapf(animation_cycle + delta * WALK_CYCLE_SPEED * maxf(animation_weight, 0.35), 0.0, TAU)
	elif not animation_airborne:
		animation_cycle = 0.0

var _authored_animation_pose: Dictionary = {}
var _unanimated_visuals: Dictionary = {}
# A temporary render-only yaw must never become the next motor heading.
var _unconstrained_ground_yaw := INF

func set_roblox_animation_pose(pose: Dictionary) -> void:
	_authored_animation_pose = pose

func _apply_animation_pose() -> void:
	for visual in _unanimated_visuals:
		if is_instance_valid(visual):
			visual.transform = _unanimated_visuals[visual]
	_unanimated_visuals.clear()
	_apply_base_animation_pose()
	_update_equipped_tool_pose()
	_apply_roblox_animation_pose()
	var climbing := _character_state == CharacterState.CLIMBING and _climbing_active
	if ((climbing or _jump_shelf.releasing_pose()) and _authored_animation_pose.is_empty()
			and _character_state not in [CharacterState.DEAD, CharacterState.SEATED, CharacterState.SWIMMING]
			and not has_meta("_bobux_skeletal_skin") and not _is_preview_instance() and _is_local_authority_safe()):
		if climbing:
			_jump_shelf.fit_legs(self, _unanimated_visuals)
		_jump_shelf.fit_hands(self, _unanimated_visuals)
	_apply_grounded_foot_clearance()
	var skins := get_node_or_null("/root/CharacterSkins")
	if skins != null: skins.update_player(self)

func _apply_grounded_foot_clearance() -> void:
	# Presentation only. Skeletal skins own their own foot placement.
	if _is_preview_instance() or animation_airborne:
		return
	if not _is_local_authority_safe():
		_apply_remote_foot_clearance()
		return
	if not _grounded_by_sensor:
		return
	if _character_state not in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING] or not is_instance_valid(_ground_sensor.hit_part):
		return
	_ground_leg_visual(left_leg_pivot, left_leg_mesh)
	_ground_leg_visual(right_leg_pivot, right_leg_mesh)

func _apply_remote_foot_clearance() -> void:
	# Nearby remote players also have a rendered gait. Keep their physical
	# position/state untouched, skip server-only avatars and long distances.
	if _is_dedicated_server_runtime() or not network_grounded or network_character_state not in [CharacterState.IDLE, CharacterState.WALKING, CharacterState.RUNNING]:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null and global_position.distance_squared_to(camera.global_position) > pow(_world_units(48.0), 2.0):
		return
	var mask := _get_world_collision_mask()
	_ground_remote_leg_visual(left_leg_pivot, left_leg_mesh, mask)
	_ground_remote_leg_visual(right_leg_pivot, right_leg_mesh, mask)


func _ground_remote_leg_visual(pivot: Node3D, mesh: MeshInstance3D, world_mask: int) -> void:
	if not is_instance_valid(pivot) or not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
		return
	var lift := FootClearanceModule.remote_lift(mesh, self, world_mask, world_stud_scale)
	if lift <= 0.0:
		return
	if not _unanimated_visuals.has(pivot):
		_unanimated_visuals[pivot] = pivot.transform
	pivot.global_position += Vector3.UP * lift


func _ground_leg_visual(pivot: Node3D, mesh: MeshInstance3D) -> void:
	if not is_instance_valid(pivot) or not is_instance_valid(mesh) or not mesh.visible:
		return
	var raw := pivot.transform
	var lift := FootClearanceModule.lift(mesh, _ground_sensor.hit_position, _ground_sensor.hit_normal, world_stud_scale)
	if _authored_animation_pose.is_empty():
		lift = FootClearanceModule.constrain_grounded_pitch(pivot, mesh, _ground_sensor.hit_position, _ground_sensor.hit_normal, world_stud_scale, lift)
	if lift > 0.0:
		pivot.global_position += Vector3.UP * lift
	if _authored_animation_pose.is_empty():
		FootClearanceModule.constrain_obstacle_pitch(pivot, mesh, raw, _ground_sensor.hit_position, _ground_sensor.hit_normal, _ground_sensor.hit_part, world_stud_scale)
	if pivot.transform == raw:
		return
	if not _unanimated_visuals.has(pivot):
		_unanimated_visuals[pivot] = raw

func _apply_roblox_animation_pose() -> void:
	if _authored_animation_pose.is_empty() or _character_state == CharacterState.DEAD:
		return
	var mirror := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0, 0, -1))
	var limbs := {
		"Left Arm": left_arm_pivot, "Right Arm": right_arm_pivot,
		"Left Leg": left_leg_pivot, "Right Leg": right_leg_pivot,
		"Head": head_mesh, "Torso": torso_mesh,
	}
	for part_name in _authored_animation_pose:
		var visual: Node3D = limbs.get(part_name)
		if not is_instance_valid(visual):
			continue
		var base := visual.transform
		var blend: Dictionary = _authored_animation_pose[part_name]
		var pose: Transform3D = blend.transform
		var orientation := mirror * pose.basis * mirror
		# Limb offsets are local studs. Visuals already scales them by map units and body size.
		var target := Transform3D(orientation.scaled_local(base.basis.get_scale()), base.origin + mirror * pose.origin)
		_unanimated_visuals[visual] = base
		visual.transform = base.interpolate_with(target, blend.weight)
	if _authored_animation_pose.has("Right Arm"):
		for child in get_children():
			if bool(child.get_meta("bobux_tool_equipped", false)):
				LuaScriptEngine._position_equipped_tool(child)

func _update_equipped_tool_pose() -> void:
	if _character_state == CharacterState.DEAD:
		return
	for child in get_children():
		if not bool(child.get_meta("bobux_tool_equipped", false)):
			continue
		right_arm_pivot.rotation.x = deg_to_rad(-90.0)
		LuaScriptEngine._position_equipped_tool(child)

func get_tool_hand_transform() -> Transform3D:
	var skin: Variant = get_meta("_bobux_skeletal_skin") if has_meta("_bobux_skeletal_skin") else null
	if is_instance_valid(skin) and skin.has_method("get_tool_hand_transform"):
		return skin.get_tool_hand_transform()
	# The palm follows the rendered arm, including avatar size and body turning.
	var palm := right_arm_mesh.to_global(Vector3(0, -1.0, 0))
	# Roblox tools face -Z while this avatar's face is +Z. Convert axes once at
	# the grip so imported tools and library meshes point away from the body.
	var tool_basis := global_basis.inverse() * visuals.global_basis * Basis(Vector3.UP, PI)
	return Transform3D(tool_basis, to_local(palm))

func _apply_base_animation_pose() -> void:
	if not _pose_initialized:
		_rest_visuals_position = visuals.position
		_pose_initialized = true
	var state := _character_state if _is_local_authority_safe() else network_character_state
	if state == CharacterState.DEAD: return
	var arms := Vector2.ZERO
	var legs := Vector2.ZERO
	var arm_spread := 0.0
	var swim_arm_spread := Vector2.ZERO
	var body_roll := 0.0
	var body_pitch := 0.0
	var body_bob := 0.0
	var blend := 1.0 - exp(-14.0 * _pose_delta)
	var swing := sin(animation_cycle) * LIMB_SWING_ANGLE * animation_weight
	match state:
		CharacterState.SEATED:
			arms = Vector2(-0.21, -0.21)
			legs = Vector2(-1.54, -1.54)
		CharacterState.SWIMMING:
			var phase := animation_cycle
			var amount := animation_weight
			var stroke := sin(phase)
			var kick := sin(phase * 2.0 + 0.45)
			var sweep := cos(phase)
			# A wider scull holds the player upright at rest; motion blends
			# into staggered reach/pull with torso roll and a small flutter.
			arms = Vector2(-0.56 - 0.13 * sweep, -0.56 + 0.13 * sweep).lerp(
				Vector2(-1.22 - 1.10 * stroke, -1.22 + 1.10 * stroke), amount)
			swim_arm_spread = Vector2(0.45 + 0.17 * stroke, 0.45 - 0.17 * stroke).lerp(
				Vector2(0.17 + 0.12 * sweep, 0.17 - 0.12 * sweep), amount)
			legs = Vector2(-0.18 + 0.25 * stroke, -0.18 - 0.25 * stroke).lerp(
				Vector2(-0.11 + 0.28 * kick, -0.11 - 0.28 * kick), amount)
			body_pitch = lerpf(0.12, 1.04, amount)
			body_roll = 0.17 * sweep * amount
			body_bob = lerpf(0.055, 0.025, amount) * cos(phase * 2.0)
		CharacterState.CLIMBING:
			arms = Vector2(-2.3 - swing, -2.3 + swing)
			legs = Vector2(swing, -swing) * 0.72
		_:
			if animation_airborne:
				arms = Vector2(-2.65, -2.65) if state == CharacterState.JUMPING else Vector2(-2.15, -2.15)
				legs = Vector2(-0.14, 0.14)
				arm_spread = 0.1
			else:
				var idle := (1.0 - animation_weight)
				# Slow shoulder breathing and an opposing arm sway keep the R6 rig alive.
				var breath := sin(_motion_time * 1.8)
				arms = Vector2(-swing, swing) + Vector2(0.035, -0.035) * sin(_motion_time * 1.35) * idle
				legs = Vector2(swing, -swing)
				arm_spread = (0.045 + 0.025 * breath) * idle
				body_bob = 0.025 * breath * idle + 0.045 * cos(animation_cycle * 2.0) * animation_weight
				# The default R6 walk stays upright. Pitching Visuals around
				# the feet pushes the torso and head through a blocking wall.
				# Keep the previous base for layered or skin-controlled poses.
				if state in [CharacterState.JUMPING, CharacterState.FALLING] or is_ui_preview or has_meta("_bobux_skeletal_skin") or not _authored_animation_pose.is_empty():
					body_pitch = 0.055 * animation_weight
	_landing_compression = move_toward(_landing_compression, 0.0, _pose_delta * 1.8)
	# Visuals cannot scale its own translation, only its children.
	var body_scale := world_stud_scale * _avatar_body_factor
	visuals.position = _rest_visuals_position + Vector3(0, (body_bob - _landing_compression) * body_scale, 0)
	visuals.rotation.x = lerpf(visuals.rotation.x, body_pitch, blend)
	visuals.rotation.z = lerpf(visuals.rotation.z, body_roll, blend)
	left_arm_pivot.rotation = left_arm_pivot.rotation.lerp(Vector3(arms.x, 0, arm_spread + swim_arm_spread.x), blend)
	right_arm_pivot.rotation = right_arm_pivot.rotation.lerp(Vector3(arms.y, 0, -arm_spread - swim_arm_spread.y), blend)
	left_leg_pivot.rotation = left_leg_pivot.rotation.lerp(Vector3(legs.x, 0, 0), blend)
	right_leg_pivot.rotation = right_leg_pivot.rotation.lerp(Vector3(legs.y, 0, 0), blend)

func _apply_avatar_color_if_needed() -> void:
	var current_colors = {
		"head": head_color, "torso": torso_color, 
		"left_arm": left_arm_color, "right_arm": right_arm_color, 
		"left_leg": left_leg_color, "right_leg": right_leg_color
	}
	if applied_colors == current_colors:
		return
	applied_colors = current_colors
	head_mesh.material_override = _make_flat_material(head_color)
	torso_mesh.material_override = _make_flat_material(torso_color)
	left_arm_mesh.material_override = _make_flat_material(left_arm_color)
	right_arm_mesh.material_override = _make_flat_material(right_arm_color)
	left_leg_mesh.material_override = _make_flat_material(left_leg_color)
	right_leg_mesh.material_override = _make_flat_material(right_leg_color)

func _apply_avatar_visuals_if_needed() -> void:
	var resolved_face_path: String = _resolve_avatar_visual_texture_path(face_texture_path, "avatar_face_texture_path", DEFAULT_FACE_TEXTURE_PATH)
	var resolved_badge_path: String = _resolve_avatar_visual_texture_path(chest_badge_texture_path, "avatar_chest_badge_texture_path", "")
	var resolved_shirt_path: String = _resolve_avatar_visual_texture_path(shirt_texture_path, "avatar_shirt_texture_path", "")
	var resolved_pants_path: String = _resolve_avatar_visual_texture_path(pants_texture_path, "avatar_pants_texture_path", "")
	var active_face_path: String = resolved_face_path
	var active_badge_path: String = resolved_badge_path
	var active_shirt_path: String = resolved_shirt_path
	var active_pants_path: String = resolved_pants_path
	if not ENABLE_AVATAR_DECAL_LAYER:
		active_face_path = ""
		active_badge_path = ""
		active_shirt_path = ""
		active_pants_path = ""
	if not render_avatar_visual_decals:
		active_face_path = ""
		active_badge_path = ""
		active_shirt_path = ""
		active_pants_path = ""
	if not render_avatar_clothing_decals:
		active_shirt_path = ""
		active_pants_path = ""
	if not ENABLE_AVATAR_CLOTHING_DECALS:
		active_shirt_path = ""
		active_pants_path = ""
	var active_torso_clothing_path := active_shirt_path
	if active_torso_clothing_path.is_empty():
		active_torso_clothing_path = active_pants_path
	_apply_avatar_attachment_items_if_needed()
	if _avatar_attachment_covers_head: active_face_path = ""
	var visual_key: String = "%s|%s|%s|%s|%s" % [active_face_path, active_badge_path, active_shirt_path, active_pants_path, active_torso_clothing_path]
	if not use_local_avatar_fallback:
		face_texture_path = resolved_face_path
		chest_badge_texture_path = resolved_badge_path
		shirt_texture_path = resolved_shirt_path
		pants_texture_path = resolved_pants_path
	if not ENABLE_AVATAR_DECAL_LAYER:
		_applied_avatar_visual_key = visual_key
		_hide_avatar_decal_nodes()
		return
	if visual_key == _applied_avatar_visual_key:
		return
	_applied_avatar_visual_key = visual_key
	_ensure_avatar_decal_nodes((not active_shirt_path.is_empty()) or (not active_pants_path.is_empty()), not active_badge_path.is_empty())
	_set_avatar_decal_texture(_face_decal, active_face_path, true, true)
	_set_avatar_decal_texture(_shirt_front_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_FRONT_REGION)
	_set_avatar_decal_texture(_shirt_back_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_BACK_REGION)
	_set_avatar_decal_texture(_shirt_left_side_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_LEFT_SIDE_REGION)
	_set_avatar_decal_texture(_shirt_right_side_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_RIGHT_SIDE_REGION)
	_set_avatar_decal_texture(_shirt_up_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_UP_REGION)
	_set_avatar_decal_texture(_shirt_down_decal, active_torso_clothing_path, false, false, AVATAR_TEMPLATE_TORSO_DOWN_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_FRONT_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_FRONT_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_back_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_BACK_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_back_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_BACK_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_outer_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_OUTER_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_inner_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_INNER_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_outer_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_OUTER_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_inner_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_INNER_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_up_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_UP_REGION)
	_set_avatar_decal_texture(_left_arm_shirt_down_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_LEFT_ARM_DOWN_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_up_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_UP_REGION)
	_set_avatar_decal_texture(_right_arm_shirt_down_decal, active_shirt_path, false, false, AVATAR_TEMPLATE_RIGHT_ARM_DOWN_REGION)
	_set_avatar_decal_texture(_chest_badge_decal, active_badge_path, true, true)
	_set_avatar_decal_texture(_left_pants_front_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_FRONT_REGION)
	_set_avatar_decal_texture(_right_pants_front_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_FRONT_REGION)
	_set_avatar_decal_texture(_left_pants_back_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_BACK_REGION)
	_set_avatar_decal_texture(_right_pants_back_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_BACK_REGION)
	_set_avatar_decal_texture(_left_pants_outer_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_OUTER_REGION)
	_set_avatar_decal_texture(_left_pants_inner_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_INNER_REGION)
	_set_avatar_decal_texture(_right_pants_outer_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_OUTER_REGION)
	_set_avatar_decal_texture(_right_pants_inner_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_INNER_REGION)
	_set_avatar_decal_texture(_left_pants_up_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_UP_REGION)
	_set_avatar_decal_texture(_left_pants_down_decal, active_pants_path, false, false, AVATAR_TEMPLATE_RIGHT_LEG_DOWN_REGION)
	_set_avatar_decal_texture(_right_pants_up_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_UP_REGION)
	_set_avatar_decal_texture(_right_pants_down_decal, active_pants_path, false, false, AVATAR_TEMPLATE_LEFT_LEG_DOWN_REGION)

func force_avatar_visual_refresh() -> void:
	_applied_avatar_visual_key = ""
	_applied_avatar_attachment_key = -1
	_apply_avatar_visuals_if_needed()

func _hide_avatar_decal_nodes() -> void:
	var decals: Array = [
		_face_decal, _chest_badge_decal, _shirt_front_decal, _shirt_back_decal,
		_shirt_left_side_decal, _shirt_right_side_decal, _shirt_up_decal, _shirt_down_decal, _left_arm_shirt_decal,
		_right_arm_shirt_decal, _left_arm_shirt_back_decal, _right_arm_shirt_back_decal,
		_left_arm_shirt_outer_decal, _left_arm_shirt_inner_decal,
		_right_arm_shirt_outer_decal, _right_arm_shirt_inner_decal,
		_left_arm_shirt_up_decal, _left_arm_shirt_down_decal, _right_arm_shirt_up_decal, _right_arm_shirt_down_decal,
		_left_pants_front_decal, _right_pants_front_decal, _left_pants_back_decal,
		_right_pants_back_decal, _left_pants_outer_decal, _left_pants_inner_decal,
		_right_pants_outer_decal, _right_pants_inner_decal,
		_left_pants_up_decal, _left_pants_down_decal, _right_pants_up_decal, _right_pants_down_decal,
	]
	for decal in decals:
		if decal != null and is_instance_valid(decal):
			decal.set_surface_override_material(0, null)
			decal.visible = false

func _apply_avatar_attachment_items_if_needed() -> void:
	var attachment_key := hash(equipped_avatar_items)
	if attachment_key == _applied_avatar_attachment_key:
		return
	_applied_avatar_attachment_key = attachment_key
	_clear_avatar_attachment_nodes()
	if equipped_avatar_items.is_empty():
		return
	_ensure_avatar_attachment_root()
	for raw_item in equipped_avatar_items:
		if not (raw_item is Dictionary):
			continue
		var item := raw_item as Dictionary
		if _avatar_attachment_item_is_clothing(item):
			continue
		var attachment_node := _create_avatar_attachment_node(item)
		if attachment_node != null:
			_avatar_attachment_root.add_child(attachment_node)

func _ensure_avatar_attachment_root() -> void:
	if _avatar_attachment_root != null and is_instance_valid(_avatar_attachment_root):
		return
	_avatar_attachment_root = Node3D.new()
	_avatar_attachment_root.name = "AvatarAttachments"
	visuals.add_child(_avatar_attachment_root)

func _clear_avatar_attachment_nodes() -> void:
	if _avatar_attachment_root == null or not is_instance_valid(_avatar_attachment_root):
		return
	for child in _avatar_attachment_root.get_children():
		_avatar_attachment_root.remove_child(child)
		child.queue_free()
	_refresh_avatar_head_cover()

func _refresh_avatar_head_cover() -> void:
	var covered := false
	if is_instance_valid(_avatar_attachment_root):
		for child in _avatar_attachment_root.get_children():
			if bool(child.get_meta("bobux_covers_head", false)): covered = true
	if covered == _avatar_attachment_covers_head: return
	_avatar_attachment_covers_head = covered
	head_mesh.visible = not covered
	if is_instance_valid(_face_decal) and covered: _face_decal.hide()
	_applied_avatar_visual_key = ""

func _avatar_attachment_item_is_clothing(item: Dictionary) -> bool:
	var data := _avatar_attachment_item_data(item)
	var kind := str(item.get("category", item.get("type", item.get("item_kind", "")))).strip_edges().to_lower()
	if kind.is_empty() or kind in ["avatar_item", "avatar_items", "item"]:
		kind = str(data.get("category", data.get("item_kind", data.get("kind", "")))).strip_edges().to_lower()
	return kind in ["shirt", "shirts", "tshirt", "t-shirt", "tee", "pants", "pant", "trousers", "legs"]

func _create_avatar_attachment_node(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = str(item.get("name", item.get("id", "AvatarAttachment"))).strip_edges()
	if root.name.is_empty():
		root.name = "AvatarAttachment"
	var item_data := _avatar_attachment_item_data(item)
	var slot := _avatar_attachment_resolve_slot(item, item_data)
	var head_top := slot == "Head" and (str(item_data.get("attachment_anchor", "")) == "head_top" or str(item.get("id", "")) == "event_halloween_2026_gift")
	root.set_meta("bobux_head_top_anchor", head_top)
	root.set_meta("bobux_cover_head_requested", slot == "HeadCenter" and bool(item_data.get("covers_head", item.get("covers_head", false))))
	var transform_data := _avatar_attachment_resolve_transform(item, item_data)
	root.position = _avatar_attachment_slot_position(slot) + _avatar_attachment_vector3(transform_data.get("position", []), Vector3.ZERO)
	if head_top:
		# Fit to the actual rounded head, including preview/model scale. The
		# old fixed slot plus centered mesh could bury the coffin in the head.
		var head_bounds := _avatar_attachment_mesh_aabb_in_space(_avatar_attachment_root, head_mesh)
		root.position = Vector3(head_bounds.get_center().x, head_bounds.end.y + 0.025, head_bounds.get_center().z)
	root.rotation_degrees = _avatar_attachment_vector3(transform_data.get("rotation_degrees", []), Vector3.ZERO)
	root.scale = _avatar_attachment_vector3(transform_data.get("scale", []), Vector3.ONE)
	var parts := _avatar_attachment_extract_parts(item_data)
	var source_path := _avatar_attachment_source_path(item, item_data)
	if not source_path.is_empty():
		_load_avatar_attachment_source_async.call_deferred(root, source_path, parts)
		return root
	if parts.is_empty():
		parts.append({
			"name": "AttachmentPreview",
			"kind": "Block",
			"position": [0.0, 0.0, 0.0],
			"rotation_degrees": [0.0, 0.0, 0.0],
			"scale": [0.65, 0.65, 0.65],
			"color": "ffb347"
		})
	for raw_part in parts:
		if raw_part is Dictionary:
			root.add_child(_create_avatar_attachment_part(raw_part as Dictionary))
	return root

func _avatar_attachment_resolve_slot(item: Dictionary, item_data: Dictionary) -> String:
	for source in _avatar_attachment_metadata_candidates(item, item_data):
		var candidate := str((source as Dictionary).get("attachment_slot", "")).strip_edges()
		if not candidate.is_empty():
			return candidate
	return "Head"

func _avatar_attachment_resolve_transform(item: Dictionary, item_data: Dictionary) -> Dictionary:
	for source in _avatar_attachment_metadata_candidates(item, item_data):
		var raw_transform: Variant = (source as Dictionary).get("attachment_transform", {})
		var transform_dict := _avatar_attachment_dictionary_from_jsonish_variant(raw_transform)
		if not transform_dict.is_empty():
			return transform_dict
		var inline_transform := _avatar_attachment_inline_transform_from_source(source as Dictionary)
		if not inline_transform.is_empty():
			return inline_transform
	return {}

func _avatar_attachment_inline_transform_from_source(source: Dictionary) -> Dictionary:
	var has_any := false
	var transform := {
		"position": [0.0, 0.0, 0.0],
		"rotation_degrees": [0.0, 0.0, 0.0],
		"scale": [1.0, 1.0, 1.0]
	}
	for key in ["position", "pos", "translation"]:
		if source.has(key):
			transform["position"] = source.get(key)
			has_any = true
			break
	for key in ["rotation_degrees", "rotation", "rotation_deg"]:
		if source.has(key):
			transform["rotation_degrees"] = source.get(key)
			has_any = true
			break
	if source.has("scale"):
		transform["scale"] = source.get("scale")
		has_any = true
	return transform if has_any else {}

func _avatar_attachment_metadata_candidates(item: Dictionary, item_data: Dictionary) -> Array:
	var candidates: Array = []
	var queue: Array = [item, item_data]
	var visited: Dictionary = {}
	while not queue.is_empty() and candidates.size() < 32:
		var source: Variant = queue.pop_front()
		var source_dict := _avatar_attachment_dictionary_from_jsonish_variant(source)
		if source_dict.is_empty():
			continue
		var signature := JSON.stringify(source_dict)
		if visited.has(signature):
			continue
		visited[signature] = true
		candidates.append(source_dict)
		for key in ["metadata", "data", "model_data", "asset_data", "model", "asset", "source", "payload", "record", "row"]:
			if source_dict.has(key):
				queue.append(source_dict.get(key))
	return candidates

func _avatar_attachment_source_path(item: Dictionary, item_data: Dictionary) -> String:
	for source in [item, item_data]:
		if not (source is Dictionary):
			continue
		var source_dict := source as Dictionary
		for key in ["source_url", "source_file_url", "source_model_path", "model_url", "mesh_url", "path"]:
			var value := str(source_dict.get(key, "")).strip_edges()
			if not value.is_empty():
				return value
		for nested_key in ["data", "model_data", "metadata", "asset", "payload"]:
			if not source_dict.has(nested_key):
				continue
			var nested := _avatar_attachment_dictionary_from_jsonish_variant(source_dict.get(nested_key))
			if nested.is_empty():
				continue
			var nested_path := _avatar_attachment_source_path(nested, {})
			if not nested_path.is_empty():
				return nested_path
	return ""

func _load_avatar_attachment_source_async(root: Node3D, source_path: String, fallback_parts: Array = []) -> void:
	if root == null or not is_instance_valid(root):
		return
	var loaded_model := await _instantiate_avatar_attachment_source(source_path)
	if root == null or not is_instance_valid(root):
		if loaded_model != null:
			loaded_model.queue_free()
		return
	if loaded_model != null:
		for child in root.get_children():
			root.remove_child(child)
			child.queue_free()
		root.add_child(loaded_model)
		_apply_avatar_attachment_source_fallback_colors(loaded_model, fallback_parts)
		if is_inside_tree():
			await get_tree().process_frame
		if root == null or not is_instance_valid(root) or loaded_model == null or not is_instance_valid(loaded_model):
			return
		_normalize_loaded_avatar_attachment_source(root, loaded_model)
		# Mount only after model replacement has removed the temporary children.
		if source_path == "res://assets/events/winterfest/snowman.glb":
			preload("res://maps/winterfest/snow_effect.gd").mount(root, Vector3(0, 0.2, 0), 24, Vector3(0.67, 0.14, 0.67), true)
		if bool(root.get_meta("bobux_cover_head_requested", false)):
			var cover_meshes: Array[MeshInstance3D] = []
			_collect_avatar_attachment_meshes(loaded_model, cover_meshes)
			if cover_meshes.any(func(mesh): return mesh.mesh != null):
				root.set_meta("bobux_covers_head", true)
				_refresh_avatar_head_cover()
				_apply_avatar_visuals_if_needed()
		return
	if not fallback_parts.is_empty() and root.get_child_count() == 0:
		for raw_part in fallback_parts:
			if raw_part is Dictionary:
				root.add_child(_create_avatar_attachment_part(raw_part as Dictionary))
	elif root.get_child_count() == 0:
		root.add_child(_create_avatar_attachment_part({
		"name": "AttachmentPreview",
		"kind": "Block",
		"position": [0.0, 0.0, 0.0],
		"rotation_degrees": [0.0, 0.0, 0.0],
		"scale": [0.65, 0.65, 0.65],
		"color": "ffb347"
		}))
	# Failed downloads are temporary. Retry while this equipped item exists;
	# backoff bounds both network traffic and mobile work, without truncating it.
	var attempt := int(root.get_meta("bobux_source_attempt", 0)) + 1
	root.set_meta("bobux_source_attempt", attempt)
	if is_inside_tree():
		await get_tree().create_timer(minf(60.0, 5.0 * pow(2.0, mini(attempt - 1, 4)))).timeout
		if is_instance_valid(root) and root.is_inside_tree(): _load_avatar_attachment_source_async(root, source_path, fallback_parts)

const AVATAR_ATTACHMENT_CACHE_MAX_ENTRIES: int = 8
const AVATAR_ATTACHMENT_CACHE_MAX_SOURCE_BYTES: int = 32 * 1024 * 1024
static var _avatar_attachment_scene_cache: Dictionary = {}
static var _avatar_attachment_scene_cache_order: Array[String] = []
static var _avatar_attachment_scene_cache_source_bytes: int = 0

func _instantiate_avatar_attachment_source(source_path: String) -> Node:
	var local_path := await _resolve_avatar_attachment_source_path(source_path)
	if local_path.is_empty():
		return null
	for attempt in range(2):
		var fingerprint: String = _avatar_attachment_file_fingerprint(local_path)
		if _avatar_attachment_scene_cache.has(fingerprint):
			_avatar_attachment_scene_cache_order.erase(fingerprint)
			_avatar_attachment_scene_cache_order.append(fingerprint)
			return (_avatar_attachment_scene_cache[fingerprint].scene as PackedScene).instantiate()
		var model: Node = _import_avatar_attachment_source(local_path)
		if model != null:
			# Imported/exported PackedScenes need the same COLOR_0 handling as
			# raw glTF, otherwise cached/exported avatars lose their vertex colours.
			RbxlMaterialCache.enable_embedded_vertex_colors(model)
			_cache_avatar_attachment_scene(fingerprint, local_path, model)
			return model
		if attempt > 0 or not _is_remote_avatar_attachment_source(source_path):
			break
		# Repair only the exact file that failed. A second caller must never
		# remove a newer valid file or the global downloader's temporary file.
		_remove_cached_avatar_attachment_source(source_path, fingerprint)
		local_path = await _resolve_avatar_attachment_source_path(source_path)
		if local_path.is_empty():
			break
	return null

func _import_avatar_attachment_source(local_path: String) -> Node:
	# Exported GLB/FBX files are remapped to imported PackedScenes. Load those
	# before trying raw files, which may not be present inside the client PCK.
	if local_path.begins_with("res://") and ResourceLoader.exists(local_path):
		var imported: Resource = ResourceLoader.load(local_path)
		if imported is PackedScene:
			return (imported as PackedScene).instantiate()
		if imported is Mesh:
			var imported_mesh := MeshInstance3D.new()
			imported_mesh.mesh = imported
			return imported_mesh
	var extension := local_path.get_extension().to_lower()
	if extension in ["glb", "gltf", "fbx"]:
		var gltf_document: GLTFDocument = FBXDocument.new() if local_path.get_extension().to_lower() == "fbx" else GLTFDocument.new()
		var gltf_state: GLTFState = FBXState.new() if local_path.get_extension().to_lower() == "fbx" else GLTFState.new()
		var error := gltf_document.append_from_file(local_path, gltf_state)
		if error == OK:
			var scene := gltf_document.generate_scene(gltf_state)
			return scene
	elif extension == "obj":
		if ClassDB.class_exists("OBJMesh"):
			var obj_mesh: Object = ClassDB.instantiate("OBJMesh")
			if obj_mesh is Mesh:
				obj_mesh.set("file", local_path)
				var mesh_instance := MeshInstance3D.new()
				mesh_instance.mesh = obj_mesh
				return mesh_instance
	if local_path.begins_with("res://") and not local_path.contains(".."):
		if ResourceLoader.exists(local_path):
			var res := ResourceLoader.load(local_path)
			if res is PackedScene:
				return res.instantiate()
			if res is Mesh:
				var mesh_instance := MeshInstance3D.new()
				mesh_instance.mesh = res
				return mesh_instance
	return null

func _cache_avatar_attachment_scene(fingerprint: String, local_path: String, scene: Node) -> void:
	var source_file := FileAccess.open(local_path, FileAccess.READ)
	var source_bytes: int = source_file.get_length() if source_file != null else 0
	if source_bytes > AVATAR_ATTACHMENT_CACHE_MAX_SOURCE_BYTES:
		return
	var pending: Array[Node] = [scene]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		for child in current.get_children():
			child.owner = scene
			pending.append(child)
	var packed := PackedScene.new()
	if packed.pack(scene) != OK:
		return
	while not _avatar_attachment_scene_cache_order.is_empty() and (_avatar_attachment_scene_cache_order.size() >= AVATAR_ATTACHMENT_CACHE_MAX_ENTRIES or _avatar_attachment_scene_cache_source_bytes + source_bytes > AVATAR_ATTACHMENT_CACHE_MAX_SOURCE_BYTES):
		var oldest: String = _avatar_attachment_scene_cache_order.pop_front()
		_avatar_attachment_scene_cache_source_bytes -= int(_avatar_attachment_scene_cache[oldest].source_bytes)
		_avatar_attachment_scene_cache.erase(oldest)
	_avatar_attachment_scene_cache[fingerprint] = {"scene": packed, "source_bytes": source_bytes}
	_avatar_attachment_scene_cache_order.append(fingerprint)
	_avatar_attachment_scene_cache_source_bytes += source_bytes

func _avatar_attachment_file_fingerprint(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	var size: int = file.get_length() if file != null else 0
	return "%s::%d::%d" % [path, FileAccess.get_modified_time(path), size]

func _resolve_avatar_attachment_source_path(source_path: String) -> String:
	var clean_path := source_path.strip_edges()
	if clean_path.is_empty():
		return ""
	if not (clean_path.begins_with("http://") or clean_path.begins_with("https://")):
		return clean_path
	var local_path: String = _avatar_attachment_cache_path(clean_path)
	if _avatar_attachment_cached_file_valid(local_path):
		return local_path
	for attempt in range(3):
		# CloudAPI owns the job, request and .download file. Its singleflight
		# survives one preview/player being freed and is shared by all avatars.
		var result: Dictionary = await CloudAPI.download_map_asset_file(clean_path, local_path)
		if bool(result.get("ok", false)) and _avatar_attachment_cached_file_valid(local_path):
			return local_path
		if bool(result.get("ok", false)):
			_remove_cached_avatar_attachment_source(clean_path)
		if attempt < 2 and is_inside_tree():
			await get_tree().create_timer(0.35 * float(attempt + 1)).timeout
	return ""

func _avatar_attachment_cache_path(source_path: String) -> String:
	var clean_path: String = source_path.strip_edges()
	var extension: String = clean_path.split("?", false, 1)[0].get_extension().to_lower()
	if extension not in ["glb", "gltf", "fbx", "obj"]:
		extension = "glb"
	return "user://cache/avatar_attachments/attachment_%s.%s" % [clean_path.md5_text(), extension]

func _avatar_attachment_cached_file_valid(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= 32:
		return false
	var bytes: PackedByteArray = file.get_buffer(mini(int(file.get_length()), 1024))
	match path.get_extension().to_lower():
		"glb":
			return bytes.decode_u32(0) == 0x46546c67 and bytes.decode_u32(4) == 2 and bytes.decode_u32(8) == file.get_length()
		"fbx":
			return bytes.slice(0, 18).get_string_from_ascii() == "Kaydara FBX Binary" or bytes.get_string_from_utf8().strip_edges().begins_with("; FBX") or bytes.get_string_from_utf8().contains("FBXHeaderExtension")
		"gltf":
			return bytes.get_string_from_utf8().strip_edges().begins_with("{")
		"obj":
			var text: String = bytes.get_string_from_utf8().strip_edges()
			var first_word: String = text.split(" ", false, 1)[0]
			return text.begins_with("#") or first_word in ["v", "vt", "vn", "f", "o", "mtllib", "usemtl", "g", "s", "l", "p"]
	return false

func _is_remote_avatar_attachment_source(source_path: String) -> bool:
	var clean_path := source_path.strip_edges().to_lower()
	return clean_path.begins_with("http://") or clean_path.begins_with("https://")

func _remove_cached_avatar_attachment_source(source_path: String, expected_fingerprint: String = "") -> void:
	var clean_path := source_path.strip_edges()
	if not _is_remote_avatar_attachment_source(clean_path):
		return
	var local_path: String = _avatar_attachment_cache_path(clean_path)
	var job_key: String = ProjectSettings.globalize_path(local_path).replace("\\", "/").simplify_path()
	var active_jobs: Dictionary = CloudAPI.get("_asset_download_jobs")
	if active_jobs.has(job_key) or (not expected_fingerprint.is_empty() and _avatar_attachment_file_fingerprint(local_path) != expected_fingerprint):
		return
	if FileAccess.file_exists(local_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(local_path))
	# Do not delete shared .part/.download files owned by another request.

func _normalize_loaded_avatar_attachment_source(root: Node3D, loaded_model: Node) -> void:
	if root == null or loaded_model == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_avatar_attachment_meshes(loaded_model, meshes)
	if meshes.is_empty():
		return
	var bounds := AABB()
	var has_bounds := false
	for mesh_instance in meshes:
		var mesh_bounds := _avatar_attachment_mesh_aabb_in_space(root, mesh_instance)
		if mesh_bounds.size.length_squared() <= 0.0001:
			continue
		bounds = mesh_bounds if not has_bounds else bounds.merge(mesh_bounds)
		has_bounds = true
	if not has_bounds:
		return
	var loaded_node := loaded_model as Node3D
	if loaded_node == null:
		return
	var center := bounds.get_center()
	if bool(root.get_meta("bobux_head_top_anchor", false)): center.y = bounds.position.y
	var max_axis := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	var scale_factor := 1.0
	if max_axis > 2.2:
		scale_factor = 2.2 / max_axis
	loaded_node.position = (loaded_node.position - center) * scale_factor
	loaded_node.scale *= scale_factor

func _apply_avatar_attachment_source_fallback_colors(loaded_model: Node, fallback_parts: Array) -> void:
	if loaded_model == null or fallback_parts.is_empty():
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_avatar_attachment_meshes(loaded_model, meshes)
	if meshes.is_empty():
		return
	var parts_by_name: Dictionary = {}
	var ordered_parts: Array = []
	for part_variant in fallback_parts:
		if not (part_variant is Dictionary):
			continue
		var part: Dictionary = part_variant
		ordered_parts.append(part)
		var part_name := str(part.get("name", "")).strip_edges().to_lower()
		if not part_name.is_empty():
			parts_by_name[part_name] = part
	for index in range(meshes.size()):
		var mesh_instance := meshes[index]
		if mesh_instance == null or not is_instance_valid(mesh_instance):
			continue
		var mesh_name := str(mesh_instance.name).strip_edges().to_lower()
		var part_data: Dictionary = parts_by_name.get(mesh_name, {}) if parts_by_name.get(mesh_name, {}) is Dictionary else {}
		if part_data.is_empty() and index < ordered_parts.size() and ordered_parts[index] is Dictionary:
			part_data = ordered_parts[index]
		if part_data.is_empty() or not _avatar_attachment_part_has_color(part_data):
			continue
		var surface_count := maxi(1, mesh_instance.mesh.get_surface_count() if mesh_instance.mesh != null else 1)
		for surface_index in range(surface_count):
			if not _avatar_attachment_surface_needs_fallback_color(mesh_instance, surface_index):
				continue
			var fallback_color: Variant = _avatar_attachment_part_surface_color_value(part_data, surface_index)
			mesh_instance.set_surface_override_material(surface_index, _avatar_attachment_material(fallback_color))

func _avatar_attachment_mesh_needs_fallback_color(mesh_instance: MeshInstance3D) -> bool:
	if mesh_instance == null or mesh_instance.mesh == null:
		return false
	var surface_count := maxi(1, mesh_instance.mesh.get_surface_count())
	for surface_index in range(surface_count):
		if not _avatar_attachment_surface_needs_fallback_color(mesh_instance, surface_index):
			return false
	return true

func _avatar_attachment_surface_needs_fallback_color(mesh_instance: MeshInstance3D, surface_index: int) -> bool:
	if mesh_instance == null or mesh_instance.mesh == null:
		return false
	var material: Material = mesh_instance.get_active_material(surface_index)
	if material is BaseMaterial3D:
		var base_material := material as BaseMaterial3D
		# A white multiplier is valid when the GLB supplies its appearance through
		# a texture or vertex colors. Only an actually blank white surface needs
		# the serialized model-editor fallback.
		for texture_property in [
			"albedo_texture",
			"normal_texture",
			"orm_texture",
			"metallic_texture",
			"roughness_texture",
			"emission_texture"
		]:
			if base_material.get(texture_property) is Texture2D:
				return false
		if base_material.vertex_color_use_as_albedo:
			return false
		if base_material.emission_enabled:
			return false
		var color := base_material.albedo_color
		return color.a <= 0.01 or (
			absf(color.r - 1.0) <= 0.08
			and absf(color.g - 1.0) <= 0.08
			and absf(color.b - 1.0) <= 0.08
		)
	# ShaderMaterial and custom imported materials already carry appearance.
	return material == null

func _avatar_attachment_part_has_color(part_data: Dictionary) -> bool:
	for key in ["color", "Color", "Color3", "Color3uint8", "BrickColor", "BrickColorId", "brick_color", "colour", "albedo", "albedo_color", "modulate"]:
		if part_data.has(key) and not str(part_data.get(key, "")).strip_edges().is_empty():
			return true
	for surface_variant in part_data.get("surface_materials", []):
		if surface_variant is Dictionary and (surface_variant as Dictionary).has("color"):
			return true
	return false

func _avatar_attachment_part_surface_color_value(part_data: Dictionary, surface_index: int) -> Variant:
	var first_surface_color: Variant = null
	for surface_variant in part_data.get("surface_materials", []):
		if not (surface_variant is Dictionary):
			continue
		var surface_data := surface_variant as Dictionary
		if not surface_data.has("color"):
			continue
		if first_surface_color == null:
			first_surface_color = surface_data.get("color")
		if int(surface_data.get("surface", -1)) == surface_index:
			return surface_data.get("color")
	if first_surface_color != null:
		return first_surface_color
	return _avatar_attachment_part_color_value(part_data)

func _avatar_attachment_part_color_value(part_data: Dictionary) -> Variant:
	for key in ["color", "Color", "Color3", "Color3uint8", "colour", "albedo", "albedo_color", "modulate"]:
		if part_data.has(key):
			return part_data.get(key)
	for key in ["BrickColor", "BrickColorId", "brick_color"]:
		if part_data.has(key):
			return RbxlMaterialCache.roblox_brick_color_to_color(part_data.get(key))
	return "ffffff"

func _collect_avatar_attachment_meshes(node: Node, meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_avatar_attachment_meshes(child, meshes)

func _avatar_attachment_mesh_aabb_in_space(space_root: Node3D, mesh_instance: MeshInstance3D) -> AABB:
	if space_root == null or mesh_instance == null or mesh_instance.mesh == null:
		return AABB()
	var mesh_aabb := mesh_instance.get_aabb()
	var basis_points := [
		Vector3(mesh_aabb.position.x, mesh_aabb.position.y, mesh_aabb.position.z),
		Vector3(mesh_aabb.position.x + mesh_aabb.size.x, mesh_aabb.position.y, mesh_aabb.position.z),
		Vector3(mesh_aabb.position.x, mesh_aabb.position.y + mesh_aabb.size.y, mesh_aabb.position.z),
		Vector3(mesh_aabb.position.x, mesh_aabb.position.y, mesh_aabb.position.z + mesh_aabb.size.z),
		Vector3(mesh_aabb.position.x + mesh_aabb.size.x, mesh_aabb.position.y + mesh_aabb.size.y, mesh_aabb.position.z),
		Vector3(mesh_aabb.position.x + mesh_aabb.size.x, mesh_aabb.position.y, mesh_aabb.position.z + mesh_aabb.size.z),
		Vector3(mesh_aabb.position.x, mesh_aabb.position.y + mesh_aabb.size.y, mesh_aabb.position.z + mesh_aabb.size.z),
		mesh_aabb.position + mesh_aabb.size
	]
	var to_space := space_root.global_transform.affine_inverse()
	var has_point := false
	var bounds := AABB()
	for local_point in basis_points:
		var point: Vector3 = to_space * (mesh_instance.global_transform * local_point)
		var point_aabb := AABB(point, Vector3.ZERO)
		bounds = point_aabb if not has_point else bounds.merge(point_aabb)
		has_point = true
	return bounds

func _avatar_attachment_item_data(item: Dictionary) -> Dictionary:
	var candidates: Array = [item]
	for key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
		if item.has(key):
			candidates.append(item.get(key))
	for candidate in candidates:
		var candidate_dict := _avatar_attachment_dictionary_from_jsonish_variant(candidate)
		if candidate_dict.is_empty():
			continue
		if not _avatar_attachment_extract_parts(candidate_dict).is_empty():
			return candidate_dict
		for nested_key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
			if not candidate_dict.has(nested_key):
				continue
			var nested_dict := _avatar_attachment_dictionary_from_jsonish_variant(candidate_dict.get(nested_key))
			if not _avatar_attachment_extract_parts(nested_dict).is_empty():
				return nested_dict
	var data: Variant = item.get("data", {})
	var data_dict := _avatar_attachment_dictionary_from_jsonish_variant(data)
	if not data_dict.is_empty():
		return data_dict
	return {}

func _avatar_attachment_extract_parts(model_data: Dictionary) -> Array:
	for key in ["parts", "model_parts", "serialized_parts", "blocks", "objects", "nodes", "children"]:
		var candidate: Variant = model_data.get(key, [])
		if candidate is Array:
			var result: Array = []
			for part_variant in candidate:
				if part_variant is Dictionary:
					result.append(part_variant)
				elif part_variant is String:
					var parsed: Variant = JSON.parse_string((part_variant as String).strip_edges())
					if parsed is Dictionary:
						result.append(parsed)
			if not result.is_empty():
				return result
	for nested_key in ["data", "model_data", "asset_data", "metadata", "model", "asset", "source", "payload", "record", "row"]:
		if model_data.has(nested_key):
			var nested := _avatar_attachment_dictionary_from_jsonish_variant(model_data.get(nested_key))
			if nested.is_empty():
				continue
			var nested_parts := _avatar_attachment_extract_parts(nested)
			if not nested_parts.is_empty():
				return nested_parts
	return []

func _avatar_attachment_dictionary_from_jsonish_variant(value: Variant) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is String:
		var clean := (value as String).strip_edges()
		if clean.is_empty():
			return {}
		var parsed: Variant = JSON.parse_string(clean)
		if parsed is Dictionary:
			return parsed as Dictionary
	return {}

func _create_avatar_attachment_part(part_data: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.name = str(part_data.get("name", "AttachmentPart")).strip_edges()
	if node.name.is_empty():
		node.name = "AttachmentPart"
	node.position = _avatar_attachment_vector3(part_data.get("position", part_data.get("pos", part_data.get("translation", []))), Vector3.ZERO)
	node.rotation_degrees = _avatar_attachment_vector3(part_data.get("rotation_degrees", part_data.get("rotation", part_data.get("rotation_deg", []))), Vector3.ZERO)
	node.scale = _avatar_attachment_vector3(part_data.get("scale", part_data.get("size", [])), Vector3.ONE)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = _avatar_attachment_mesh(str(part_data.get("kind", part_data.get("shape", part_data.get("type", "Block")))))
	mesh_instance.set_surface_override_material(0, _avatar_attachment_material(_avatar_attachment_part_color_value(part_data)))
	node.add_child(mesh_instance)
	return node

func _avatar_attachment_mesh(kind: String) -> Mesh:
	match kind.strip_edges().to_lower():
		"sphere", "ball":
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			return sphere
		"cylinder", "tube":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			return cylinder
		"ramp", "wedge", "prism":
			return PrismMesh.new()
		_:
			var box := BoxMesh.new()
			box.size = Vector3.ONE
			return box

func _avatar_attachment_material(color_value: Variant) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var color := Color.WHITE
	if color_value is Color:
		color = color_value as Color
	elif color_value is Array:
		var arr := color_value as Array
		var r := float(arr[0]) if arr.size() > 0 else 1.0
		var g := float(arr[1]) if arr.size() > 1 else 1.0
		var b := float(arr[2]) if arr.size() > 2 else 1.0
		var a := float(arr[3]) if arr.size() > 3 else 1.0
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		color = Color(r, g, b, a)
	elif color_value is Dictionary:
		var data := color_value as Dictionary
		var r := float(data.get("r", data.get("R", data.get("x", data.get("X", 1.0)))))
		var g := float(data.get("g", data.get("G", data.get("y", data.get("Y", 1.0)))))
		var b := float(data.get("b", data.get("B", data.get("z", data.get("Z", 1.0)))))
		var a := float(data.get("a", data.get("A", 1.0)))
		if maxf(r, maxf(g, b)) > 1.0:
			r /= 255.0
			g /= 255.0
			b /= 255.0
			if a > 1.0:
				a /= 255.0
		color = Color(r, g, b, a)
	else:
		var color_text := str(color_value).strip_edges()
		if color_text.begins_with("#"):
			color_text = color_text.substr(1)
		if color_text.length() == 6 or color_text.length() == 8:
			color = Color.html(color_text)
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color.lightened(0.12)
	material.emission_energy_multiplier = 0.12
	material.roughness = 0.72
	return material

func _avatar_attachment_vector3(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		var array_value := value as Array
		return Vector3(float(array_value[0]), float(array_value[1]), float(array_value[2]))
	if value is Dictionary:
		var dict_value := value as Dictionary
		return Vector3(float(dict_value.get("x", fallback.x)), float(dict_value.get("y", fallback.y)), float(dict_value.get("z", fallback.z)))
	return fallback

func _avatar_attachment_slot_position(slot_name: String) -> Vector3:
	match slot_name:
		"HeadCenter":
			return _avatar_attachment_local_position_for_node(head_mesh, Vector3(0.0, 4.6, 0.0))
		"Head":
			return _avatar_attachment_local_position_for_node(head_mesh, Vector3(0.0, 4.6, 0.0)) + Vector3(0.0, 0.6, 0.0)
		"Torso":
			return _avatar_attachment_local_position_for_node(torso_mesh, Vector3(0.0, 3.0, 0.0))
		"LeftArm":
			return _avatar_attachment_local_position_for_node(left_arm_mesh, Vector3(1.5, 3.0, 0.0))
		"RightArm":
			return _avatar_attachment_local_position_for_node(right_arm_mesh, Vector3(-1.5, 3.0, 0.0))
		"LeftLeg":
			return _avatar_attachment_local_position_for_node(left_leg_mesh, Vector3(0.5, 1.0, 0.0))
		"RightLeg":
			return _avatar_attachment_local_position_for_node(right_leg_mesh, Vector3(-0.5, 1.0, 0.0))
		"Back":
			return _avatar_attachment_local_position_for_node(torso_mesh, Vector3(0.0, 3.0, 0.0)) + Vector3(0.0, 0.0, 0.72)
		_:
			return _avatar_attachment_local_position_for_node(head_mesh, Vector3(0.0, 4.6, 0.0)) + Vector3(0.0, 0.6, 0.0)

func _avatar_attachment_local_position_for_node(node: Node3D, fallback: Vector3) -> Vector3:
	if node == null or not is_instance_valid(node):
		return fallback
	if _avatar_attachment_root != null and is_instance_valid(_avatar_attachment_root) and _avatar_attachment_root.is_inside_tree() and node.is_inside_tree():
		return _avatar_attachment_root.to_local(node.global_transform.origin)
	return fallback

func _resolve_avatar_visual_texture_path(local_path: String, game_state_property: String, fallback: String) -> String:
	var clean_path: String = local_path.strip_edges()
	if GameState != null:
		var has_peer := _has_multiplayer_peer()
		var is_local_player := false
		if has_peer:
			is_local_player = (name == str(multiplayer.get_unique_id()))
		else:
			is_local_player = false
		
		if is_local_player or use_local_avatar_fallback:
			var game_state_path: String = str(GameState.get(game_state_property)).strip_edges()
			if game_state_path.is_empty():
				return fallback
			return game_state_path
	if clean_path.is_empty():
		return fallback
	return clean_path

func _ensure_avatar_decal_nodes(include_clothing: bool = true, include_badge: bool = true) -> void:
	if _face_decal == null:
		_face_decal = _create_avatar_face_decal("FaceDecal", head_mesh)
	if not include_clothing:
		if include_badge and _chest_badge_decal == null:
			_chest_badge_decal = _create_avatar_decal("ChestBadgeDecal", torso_mesh, Vector2(0.38, 0.38), Vector3(0.46, 0.32, 0.524))
		return
	if _shirt_front_decal == null:
		_shirt_front_decal = _create_avatar_decal("ShirtFrontDecal", torso_mesh, Vector2(2.02, 2.02), Vector3(0.0, 0.0, 0.506))
	if _shirt_back_decal == null:
		_shirt_back_decal = _create_avatar_decal("ShirtBackDecal", torso_mesh, Vector2(2.02, 2.02), Vector3(0.0, 0.0, -0.506), Vector3(0.0, 180.0, 0.0))
	if _shirt_left_side_decal == null:
		_shirt_left_side_decal = _create_avatar_decal("ShirtLeftSideDecal", torso_mesh, Vector2(1.02, 2.02), Vector3(1.006, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	if _shirt_right_side_decal == null:
		_shirt_right_side_decal = _create_avatar_decal("ShirtRightSideDecal", torso_mesh, Vector2(1.02, 2.02), Vector3(-1.006, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	if _shirt_up_decal == null:
		_shirt_up_decal = _create_avatar_decal("ShirtUpDecal", torso_mesh, Vector2(2.02, 1.02), Vector3(0.0, 1.006, 0.0), Vector3(-90.0, 0.0, 0.0))
	if _shirt_down_decal == null:
		_shirt_down_decal = _create_avatar_decal("ShirtDownDecal", torso_mesh, Vector2(2.02, 1.02), Vector3(0.0, -1.006, 0.0), Vector3(90.0, 0.0, 0.0))
	if _left_arm_shirt_decal == null:
		_left_arm_shirt_decal = _create_avatar_decal("LeftArmShirtDecal", left_arm_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, 0.506))
	if _right_arm_shirt_decal == null:
		_right_arm_shirt_decal = _create_avatar_decal("RightArmShirtDecal", right_arm_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, 0.506))
	if _left_arm_shirt_back_decal == null:
		_left_arm_shirt_back_decal = _create_avatar_decal("LeftArmShirtBackDecal", left_arm_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, -0.506), Vector3(0.0, 180.0, 0.0))
	if _right_arm_shirt_back_decal == null:
		_right_arm_shirt_back_decal = _create_avatar_decal("RightArmShirtBackDecal", right_arm_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, -0.506), Vector3(0.0, 180.0, 0.0))
	if _left_arm_shirt_outer_decal == null:
		_left_arm_shirt_outer_decal = _create_avatar_decal("LeftArmShirtOuterDecal", left_arm_mesh, Vector2(1.02, 2.02), Vector3(0.506, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	if _left_arm_shirt_inner_decal == null:
		_left_arm_shirt_inner_decal = _create_avatar_decal("LeftArmShirtInnerDecal", left_arm_mesh, Vector2(1.02, 2.02), Vector3(-0.506, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	if _right_arm_shirt_outer_decal == null:
		_right_arm_shirt_outer_decal = _create_avatar_decal("RightArmShirtOuterDecal", right_arm_mesh, Vector2(1.02, 2.02), Vector3(-0.506, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	if _right_arm_shirt_inner_decal == null:
		_right_arm_shirt_inner_decal = _create_avatar_decal("RightArmShirtInnerDecal", right_arm_mesh, Vector2(1.02, 2.02), Vector3(0.506, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	if _left_arm_shirt_up_decal == null:
		_left_arm_shirt_up_decal = _create_avatar_decal("LeftArmShirtUpDecal", left_arm_mesh, Vector2(1.02, 1.02), Vector3(0.0, 1.006, 0.0), Vector3(-90.0, 0.0, 0.0))
	if _left_arm_shirt_down_decal == null:
		_left_arm_shirt_down_decal = _create_avatar_decal("LeftArmShirtDownDecal", left_arm_mesh, Vector2(1.02, 1.02), Vector3(0.0, -1.006, 0.0), Vector3(90.0, 0.0, 0.0))
	if _right_arm_shirt_up_decal == null:
		_right_arm_shirt_up_decal = _create_avatar_decal("RightArmShirtUpDecal", right_arm_mesh, Vector2(1.02, 1.02), Vector3(0.0, 1.006, 0.0), Vector3(-90.0, 0.0, 0.0))
	if _right_arm_shirt_down_decal == null:
		_right_arm_shirt_down_decal = _create_avatar_decal("RightArmShirtDownDecal", right_arm_mesh, Vector2(1.02, 1.02), Vector3(0.0, -1.006, 0.0), Vector3(90.0, 0.0, 0.0))
	if include_badge and _chest_badge_decal == null:
		_chest_badge_decal = _create_avatar_decal("ChestBadgeDecal", torso_mesh, Vector2(0.38, 0.38), Vector3(0.46, 0.32, 0.524))
	if _left_pants_front_decal == null:
		_left_pants_front_decal = _create_avatar_decal("LeftPantsFrontDecal", left_leg_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, 0.506))
	if _right_pants_front_decal == null:
		_right_pants_front_decal = _create_avatar_decal("RightPantsFrontDecal", right_leg_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, 0.506))
	if _left_pants_back_decal == null:
		_left_pants_back_decal = _create_avatar_decal("LeftPantsBackDecal", left_leg_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, -0.506), Vector3(0.0, 180.0, 0.0))
	if _right_pants_back_decal == null:
		_right_pants_back_decal = _create_avatar_decal("RightPantsBackDecal", right_leg_mesh, Vector2(1.02, 2.02), Vector3(0.0, 0.0, -0.506), Vector3(0.0, 180.0, 0.0))
	if _left_pants_outer_decal == null:
		_left_pants_outer_decal = _create_avatar_decal("LeftPantsOuterDecal", left_leg_mesh, Vector2(1.02, 2.02), Vector3(0.506, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	if _left_pants_inner_decal == null:
		_left_pants_inner_decal = _create_avatar_decal("LeftPantsInnerDecal", left_leg_mesh, Vector2(1.02, 2.02), Vector3(-0.506, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	if _right_pants_outer_decal == null:
		_right_pants_outer_decal = _create_avatar_decal("RightPantsOuterDecal", right_leg_mesh, Vector2(1.02, 2.02), Vector3(-0.506, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	if _right_pants_inner_decal == null:
		_right_pants_inner_decal = _create_avatar_decal("RightPantsInnerDecal", right_leg_mesh, Vector2(1.02, 2.02), Vector3(0.506, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	if _left_pants_up_decal == null:
		_left_pants_up_decal = _create_avatar_decal("LeftPantsUpDecal", left_leg_mesh, Vector2(1.02, 1.02), Vector3(0.0, 1.006, 0.0), Vector3(-90.0, 0.0, 0.0))
	if _left_pants_down_decal == null:
		_left_pants_down_decal = _create_avatar_decal("LeftPantsDownDecal", left_leg_mesh, Vector2(1.02, 1.02), Vector3(0.0, -1.006, 0.0), Vector3(90.0, 0.0, 0.0))
	if _right_pants_up_decal == null:
		_right_pants_up_decal = _create_avatar_decal("RightPantsUpDecal", right_leg_mesh, Vector2(1.02, 1.02), Vector3(0.0, 1.006, 0.0), Vector3(-90.0, 0.0, 0.0))
	if _right_pants_down_decal == null:
		_right_pants_down_decal = _create_avatar_decal("RightPantsDownDecal", right_leg_mesh, Vector2(1.02, 1.02), Vector3(0.0, -1.006, 0.0), Vector3(90.0, 0.0, 0.0))

func _create_avatar_decal(node_name: String, parent_mesh: MeshInstance3D, size: Vector2, local_position: Vector3, local_rotation_degrees: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if parent_mesh == null:
		return null
	var stable_position := _stabilize_avatar_decal_position(local_position)
	var stable_size := _stabilize_avatar_decal_size(size)
	var existing := parent_mesh.get_node_or_null(node_name) as MeshInstance3D
	if existing != null:
		var existing_quad := existing.mesh as QuadMesh
		if existing_quad != null:
			existing_quad.size = stable_size
		existing.rotation_degrees = local_rotation_degrees
		existing.position = stable_position
		return existing
	var decal := MeshInstance3D.new()
	decal.name = node_name
	var quad := QuadMesh.new()
	quad.size = stable_size
	decal.mesh = quad
	decal.position = stable_position
	decal.rotation_degrees = local_rotation_degrees
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.visible = false
	parent_mesh.add_child(decal)
	return decal

func _stabilize_avatar_decal_position(local_position: Vector3) -> Vector3:
	var result := local_position
	result.x = _stabilize_avatar_decal_axis(result.x)
	result.y = _stabilize_avatar_decal_axis(result.y)
	result.z = _stabilize_avatar_decal_axis(result.z)
	return result

func _stabilize_avatar_decal_axis(value: float) -> float:
	var sign_value := signf(value)
	var abs_value := absf(value)
	if is_equal_approx(abs_value, 0.506):
		return sign_value * 0.515
	if is_equal_approx(abs_value, 1.006):
		return sign_value * 1.015
	return value

func _stabilize_avatar_decal_size(size: Vector2) -> Vector2:
	if size.x < 0.9 and size.y < 0.9:
		return size
	return Vector2(size.x + 0.026, size.y + 0.026)

func _create_avatar_face_decal(node_name: String, parent_mesh: MeshInstance3D) -> MeshInstance3D:
	if parent_mesh == null:
		return null
	var existing := parent_mesh.get_node_or_null(node_name) as MeshInstance3D
	if existing != null:
		existing.mesh = _make_curved_avatar_face_mesh()
		existing.position = Vector3.ZERO
		existing.rotation_degrees = Vector3.ZERO
		return existing
	var decal := MeshInstance3D.new()
	decal.name = node_name
	decal.mesh = _make_curved_avatar_face_mesh()
	decal.position = Vector3.ZERO
	decal.rotation_degrees = Vector3.ZERO
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.visible = false
	parent_mesh.add_child(decal)
	return decal

func _make_curved_avatar_face_mesh() -> ArrayMesh:
	var surface_radius := AVATAR_FACE_DECAL_RADIUS + AVATAR_FACE_DECAL_SURFACE_OFFSET
	var half_angle: float = asin(clampf((AVATAR_FACE_DECAL_SIZE.x * 0.5) / surface_radius, 0.05, 0.95))
	var half_height: float = AVATAR_FACE_DECAL_SIZE.y * 0.5
	var segment_count: int = maxi(2, AVATAR_FACE_DECAL_SEGMENTS)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	for row in range(2):
		var row_t: float = float(row)
		var y: float = AVATAR_FACE_DECAL_CENTER_Y + lerpf(half_height, -half_height, row_t)
		for i in range(segment_count + 1):
			var t: float = float(i) / float(segment_count)
			var angle: float = lerpf(-half_angle, half_angle, t)
			vertices.append(Vector3(sin(angle) * surface_radius, y, cos(angle) * surface_radius))
			uvs.append(Vector2(t, row_t))
	var indices := PackedInt32Array()
	var bottom_offset: int = segment_count + 1
	for i in range(segment_count):
		var top_a: int = i
		var top_b: int = i + 1
		var bottom_a: int = bottom_offset + i
		var bottom_b: int = bottom_offset + i + 1
		indices.append(top_a)
		indices.append(bottom_a)
		indices.append(top_b)
		indices.append(top_b)
		indices.append(bottom_a)
		indices.append(bottom_b)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _set_avatar_decal_texture(decal: MeshInstance3D, texture_path: String, remove_edge_background: bool = false, crop_to_visible: bool = false, template_region: Rect2 = Rect2()) -> void:
	if decal == null:
		return
	var clean_path: String = texture_path.strip_edges()
	if clean_path.is_empty():
		decal.set_surface_override_material(0, null)
		decal.visible = false
		return
	var texture := _load_texture_from_any_path(clean_path, remove_edge_background, crop_to_visible, template_region)
	if texture == null:
		decal.set_surface_override_material(0, null)
		decal.visible = false
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = Color.WHITE
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	material.disable_receive_shadows = true
	material.render_priority = 2 if template_region.size != Vector2.ZERO else 0
	decal.set_surface_override_material(0, material)
	decal.visible = true

func _load_texture_from_any_path(texture_path: String, remove_edge_background: bool = false, crop_to_visible: bool = false, template_region: Rect2 = Rect2()) -> Texture2D:
	var clean_path: String = texture_path.strip_edges()
	if clean_path.is_empty():
		return null
	if clean_path.begins_with("user://avatar_templates/") and _has_multiplayer_peer() and not is_multiplayer_authority():
		_request_texture_from_authority(clean_path)
	if _is_http_avatar_texture_path(clean_path):
		var cached_remote_path := _get_remote_avatar_texture_cache_path(clean_path)
		if FileAccess.file_exists(cached_remote_path):
			if _avatar_texture_path_failed(cached_remote_path, cached_remote_path):
				_delete_avatar_texture_cache_file(cached_remote_path)
				_request_remote_avatar_texture(clean_path, cached_remote_path)
				return null
			clean_path = cached_remote_path
		else:
			_request_remote_avatar_texture(clean_path, cached_remote_path)
			return null
	var should_prepare: bool = remove_edge_background or crop_to_visible or template_region.size != Vector2.ZERO
	var cache_key: String = ""
	if should_prepare:
		cache_key = "%s|edge=%s|crop=%s|region=%s" % [clean_path, str(remove_edge_background), str(crop_to_visible), str(template_region)]
		# A downloaded/repaired clothing file can keep its URL and cache path.
		# Do not retain the old prepared shirt/face after its source changes.
		if not clean_path.begins_with("res://"): cache_key += "|" + _avatar_texture_file_fingerprint(clean_path)
		var cached_texture: Texture2D = _avatar_decal_texture_cache.get(cache_key, null) as Texture2D
		if cached_texture != null:
			return cached_texture
	if clean_path.begins_with("res://") and ResourceLoader.exists(clean_path):
		var resource := load(clean_path)
		if not should_prepare:
			return resource as Texture2D
		if resource is Texture2D:
			var loaded_image: Image = (resource as Texture2D).get_image()
			return _cache_avatar_decal_texture(cache_key, _make_decal_texture_from_image(loaded_image, remove_edge_background, crop_to_visible, template_region))
	var resolved_path: String = _resolve_existing_file_path(clean_path)
	if resolved_path.is_empty() and clean_path.begins_with("user://"):
		var user_global_path: String = ProjectSettings.globalize_path(clean_path)
		if FileAccess.file_exists(user_global_path):
			resolved_path = user_global_path
	if resolved_path.is_empty():
		if clean_path.begins_with("user://avatar_templates/"):
			_request_texture_from_authority(clean_path)
		return null
	if _avatar_texture_path_failed(clean_path, resolved_path):
		return null
	var image := _decode_avatar_texture_file(resolved_path)
	if image == null:
		_mark_avatar_texture_load_failed(clean_path, resolved_path)
		return null
	return _cache_avatar_decal_texture(cache_key, _make_decal_texture_from_image(image, remove_edge_background, crop_to_visible, template_region))

func _avatar_texture_path_failed(path_a: String, path_b: String) -> bool:
	var blocked := false
	for path_value in [path_a, path_b]:
		if not _failed_avatar_texture_paths.has(path_value): continue
		var failure: Variant = _failed_avatar_texture_paths[path_value]
		var failed_at := int(failure.get("time", 0)) if failure is Dictionary else int(failure)
		var changed := failure is Dictionary and str(failure.get("fingerprint", "")) != _avatar_texture_file_fingerprint(path_value)
		if changed or Time.get_ticks_msec() - failed_at >= AVATAR_TEXTURE_RETRY_MSEC:
			_failed_avatar_texture_paths.erase(path_value)
		else: blocked = true
	return blocked

func _avatar_texture_file_fingerprint(path_value: String) -> String:
	if not FileAccess.file_exists(path_value): return "missing"
	var file := FileAccess.open(path_value, FileAccess.READ)
	return "%d:%d" % [FileAccess.get_modified_time(path_value), file.get_length()] if file != null else "unreadable"

func _schedule_avatar_texture_retry() -> void:
	if _avatar_texture_retry_scheduled or not is_inside_tree(): return
	_avatar_texture_retry_scheduled = true
	await get_tree().create_timer(float(AVATAR_TEXTURE_RETRY_MSEC) / 1000.0).timeout
	_avatar_texture_retry_scheduled = false
	if is_inside_tree():
		_applied_avatar_visual_key = ""
		_apply_avatar_visuals_if_needed()

func _mark_avatar_texture_load_failed(original_path: String, resolved_path: String) -> void:
	if _is_avatar_texture_cache_path(original_path) or _is_avatar_texture_cache_path(resolved_path):
		_delete_avatar_texture_cache_file(resolved_path if not resolved_path.is_empty() else original_path)
	for path_value in [original_path, resolved_path]:
		if not path_value.is_empty(): _failed_avatar_texture_paths[path_value] = {"time": Time.get_ticks_msec(), "fingerprint": _avatar_texture_file_fingerprint(path_value)}
	_schedule_avatar_texture_retry()

func _is_avatar_texture_cache_path(path_value: String) -> bool:
	var normalized := path_value.strip_edges().replace("\\", "/")
	return normalized.begins_with("user://cache/avatar_textures/") or normalized.find("/cache/avatar_textures/") != -1

func _delete_avatar_texture_cache_file(path_value: String) -> void:
	var normalized := path_value.strip_edges()
	if normalized.is_empty():
		return
	var absolute_path := ProjectSettings.globalize_path(normalized) if normalized.begins_with("user://") else normalized
	if FileAccess.file_exists(absolute_path):
		var err := DirAccess.remove_absolute(absolute_path)
		if err != OK:
			push_warning("[Player] Could not remove corrupt avatar texture cache file: %s" % absolute_path)

func _file_has_probable_image_header(path_value: String) -> bool:
	return _decode_avatar_texture_file(path_value) != null

func _decode_avatar_texture_file(path_value: String) -> Image:
	if path_value.strip_edges().is_empty() or not FileAccess.file_exists(path_value):
		return null
	var fingerprint := _avatar_texture_file_fingerprint(path_value)
	if _avatar_source_image_cache.has(path_value):
		var cached: Dictionary = _avatar_source_image_cache[path_value]
		if str(cached.fingerprint) == fingerprint:
			_avatar_source_image_order.erase(path_value)
			_avatar_source_image_order.append(path_value)
			return cached.image as Image
		_avatar_source_image_bytes -= int(cached.bytes)
		_avatar_source_image_cache.erase(path_value)
		_avatar_source_image_order.erase(path_value)
	var file := FileAccess.open(path_value, FileAccess.READ)
	if file == null:
		return null
	var file_length := int(file.get_length())
	if file_length < 12 or file_length > 32 * 1024 * 1024:
		file.close()
		return null
	var bytes := file.get_buffer(file_length)
	file.close()
	var decoded := preload("res://scripts/ui/image_byte_decoder.gd").decode(bytes)
	if decoded == null: return null
	# All clothing regions share one decode. This bounds retained source images
	# on phones and avoids decoding the same shirt dozens of times per avatar.
	var decoded_bytes := decoded.get_data_size()
	if decoded_bytes <= AVATAR_SOURCE_IMAGE_CACHE_BYTES:
		while not _avatar_source_image_order.is_empty() and (_avatar_source_image_cache.size() >= 8 or _avatar_source_image_bytes + decoded_bytes > AVATAR_SOURCE_IMAGE_CACHE_BYTES):
			var oldest: String = _avatar_source_image_order.pop_front()
			_avatar_source_image_bytes -= int(_avatar_source_image_cache[oldest].bytes)
			_avatar_source_image_cache.erase(oldest)
		_avatar_source_image_cache[path_value] = {"fingerprint": fingerprint, "bytes": decoded_bytes, "image": decoded}
		_avatar_source_image_order.append(path_value)
		_avatar_source_image_bytes += decoded_bytes
	return decoded

func _cache_avatar_decal_texture(cache_key: String, texture: Texture2D) -> Texture2D:
	if texture != null and not cache_key.is_empty():
		if _avatar_decal_texture_cache.size() >= AVATAR_DECAL_CACHE_MAX_ENTRIES and not _avatar_decal_texture_cache.has(cache_key):
			_avatar_decal_texture_cache.clear()
		_avatar_decal_texture_cache[cache_key] = texture
	return texture

func _request_texture_from_authority(clean_path: String) -> void:
	if not _has_multiplayer_peer() or is_multiplayer_authority():
		return
	var authority_id: int = get_multiplayer_authority()
	var request_key: String = "%s@%d" % [clean_path, authority_id]
	if _requested_textures.has(request_key):
		return
	_requested_textures[request_key] = true
	var file_name = clean_path.get_file()
	request_custom_texture.rpc_id(authority_id, file_name)

func _is_http_avatar_texture_path(value: String) -> bool:
	var clean := value.strip_edges()
	return clean.begins_with("http://") or clean.begins_with("https://")

func _get_remote_avatar_texture_cache_path(url: String) -> String:
	var cache_dir := "user://cache/avatar_textures"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache_dir))
	var no_query := url.get_slice("?", 0)
	var extension := no_query.get_extension().to_lower()
	if not (extension in ["png", "jpg", "jpeg", "webp"]):
		extension = "png"
	var hash_value: int = 5381
	for i in range(url.length()):
		hash_value = int((hash_value * 33 + url.unicode_at(i)) % 2147483647)
	return cache_dir.path_join("avatar_texture_%d.%s" % [hash_value, extension])

func _request_remote_avatar_texture(url: String, target_path: String) -> void:
	if not is_inside_tree() or url.is_empty() or target_path.is_empty():
		return
	var waiters: Array = _remote_avatar_texture_waiters.get(url, [])
	if not waiters.any(func(reference): return reference.get_ref() == self): waiters.append(weakref(self))
	_remote_avatar_texture_waiters[url] = waiters
	var active: Variant = _requested_remote_avatar_textures.get(url)
	if active is WeakRef and is_instance_valid(active.get_ref()): return
	_requested_remote_avatar_textures.erase(url)
	var temporary_path := target_path + ".part"
	_delete_avatar_texture_cache_file(temporary_path)
	var request := HTTPRequest.new()
	request.download_file = temporary_path
	request.timeout = 18.0
	add_child(request)
	_requested_remote_avatar_textures[url] = weakref(request)
	request.tree_exiting.connect(func():
		var current: Variant = _requested_remote_avatar_textures.get(url)
		if current is WeakRef and current.get_ref() == request:
			_requested_remote_avatar_textures.erase(url)
			_finish_remote_avatar_texture_waiters(url, false), CONNECT_ONE_SHOT)
	var start_error := CloudAPI.request_media(request, url)
	if start_error != OK:
		_requested_remote_avatar_textures.erase(url)
		_delete_avatar_texture_cache_file(temporary_path)
		request.queue_free()
		_finish_remote_avatar_texture_waiters(url, false)
		return
	request.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		var success := false
		_requested_remote_avatar_textures.erase(url)
		if is_instance_valid(request):
			request.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
			var absolute_temporary := ProjectSettings.globalize_path(temporary_path)
			var absolute_target := ProjectSettings.globalize_path(target_path)
			if FileAccess.file_exists(absolute_temporary) and _file_has_probable_image_header(absolute_temporary):
				_delete_avatar_texture_cache_file(target_path)
				if DirAccess.rename_absolute(absolute_temporary, absolute_target) == OK:
					_failed_avatar_texture_paths.erase(target_path)
					_failed_avatar_texture_paths.erase(absolute_target)
					success = true
				else:
					_delete_avatar_texture_cache_file(temporary_path)
			else:
				_delete_avatar_texture_cache_file(temporary_path)
		else:
			_delete_avatar_texture_cache_file(temporary_path)
		_finish_remote_avatar_texture_waiters(url, success)
	)

func _finish_remote_avatar_texture_waiters(url: String, success: bool) -> void:
	var waiters: Array = _remote_avatar_texture_waiters.get(url, [])
	_remote_avatar_texture_waiters.erase(url)
	for reference in waiters:
		var avatar: Node = reference.get_ref()
		if avatar == null or not avatar.is_inside_tree(): continue
		if success:
			avatar.set("_applied_avatar_visual_key", "")
			avatar.call_deferred("_apply_avatar_visuals_if_needed")
		else: avatar.call("_schedule_avatar_texture_retry")

@rpc("any_peer", "reliable")
func request_custom_texture(file_name: String) -> void:
	var requester_id = multiplayer.get_remote_sender_id()
	var local_path = "user://avatar_templates/" + file_name.get_file()
	if FileAccess.file_exists(local_path):
		var file = FileAccess.open(local_path, FileAccess.READ)
		if file:
			var bytes = file.get_buffer(file.get_length())
			file.close()
			receive_custom_texture.rpc_id(requester_id, file_name, bytes)

@rpc("any_peer", "reliable")
func receive_custom_texture(file_name: String, bytes: PackedByteArray) -> void:
	var local_path = "user://avatar_templates/" + file_name.get_file()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://avatar_templates"))
	var file = FileAccess.open(local_path, FileAccess.WRITE)
	if file:
		file.store_buffer(bytes)
		file.close()
		force_avatar_visual_refresh()

func _make_decal_texture_from_image(image: Image, remove_edge_background: bool, crop_to_visible: bool, template_region: Rect2 = Rect2()) -> Texture2D:
	if image == null or image.is_empty():
		return null
	var prepared := image.duplicate()
	if prepared.is_compressed() and prepared.decompress() != OK:
		return null
	prepared.convert(Image.FORMAT_RGBA8)
	if template_region.size != Vector2.ZERO:
		prepared = _extract_template_region(prepared, template_region)
	var initial_longest_side: int = maxi(prepared.get_width(), prepared.get_height())
	if initial_longest_side > AVATAR_DECAL_PREPROCESS_MAX_SIDE:
		var initial_ratio: float = float(AVATAR_DECAL_PREPROCESS_MAX_SIDE) / float(initial_longest_side)
		prepared.resize(maxi(1, roundi(float(prepared.get_width()) * initial_ratio)), maxi(1, roundi(float(prepared.get_height()) * initial_ratio)), Image.INTERPOLATE_LANCZOS)
	if remove_edge_background:
		AvatarDecalMask.remove_edge_background(prepared)
	if crop_to_visible:
		prepared = AvatarDecalMask.crop_visible(prepared)
	var longest_side: int = maxi(prepared.get_width(), prepared.get_height())
	if longest_side > AVATAR_DECAL_FINAL_MAX_SIDE:
		var ratio: float = float(AVATAR_DECAL_FINAL_MAX_SIDE) / float(longest_side)
		prepared.resize(maxi(1, roundi(float(prepared.get_width()) * ratio)), maxi(1, roundi(float(prepared.get_height()) * ratio)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(prepared)

func _is_front_template_region(region: Rect2) -> bool:
	for front_region in AVATAR_TEMPLATE_NON_TEMPLATE_FRONT_REGIONS:
		var typed_region: Rect2 = front_region
		if region.position.distance_to(typed_region.position) < 0.002 and region.size.distance_to(typed_region.size) < 0.002:
			return true
	return false

func _is_probable_clothing_template(image: Image) -> bool:
	if image == null or image.is_empty():
		return false
	var width: int = image.get_width()
	var height: int = image.get_height()
	if width <= 0 or height <= 0:
		return false
	var aspect: float = float(width) / float(height)
	if aspect < 0.82 or aspect > 1.22:
		return false
	if _sample_template_global_gray_ratio(image) < AVATAR_TEMPLATE_MIN_GLOBAL_GRAY_RATIO:
		return false
	# Roblox-style clothing templates have a mostly gray guide background at
	# the corners. Plain uploaded logos/screenshots must not be split over arms.
	var corner_size: int = maxi(8, floori(float(mini(width, height)) * 0.08))
	var corner_samples: int = 0
	var corner_gray_samples: int = 0
	var corner_step: int = maxi(4, floori(float(corner_size) / 5.0))
	for x_offset in [0, width - corner_size]:
		for y_offset in [0, height - corner_size]:
			for x in range(x_offset, x_offset + corner_size, corner_step):
				for y in range(y_offset, y_offset + corner_size, corner_step):
					corner_samples += 1
					if _is_gray_template_pixel(image.get_pixel(clampi(x, 0, width - 1), clampi(y, 0, height - 1))):
						corner_gray_samples += 1
	if corner_samples <= 0 or float(corner_gray_samples) / float(corner_samples) < 0.86:
		return false
	var gray_samples: int = 0
	var total_samples: int = 0
	var step: int = maxi(4, floori(float(mini(width, height)) / float(AVATAR_TEMPLATE_EDGE_SAMPLE_STEP)))
	for x in range(0, width, step):
		total_samples += 2
		if _is_gray_template_pixel(image.get_pixel(x, 0)):
			gray_samples += 1
		if _is_gray_template_pixel(image.get_pixel(x, height - 1)):
			gray_samples += 1
	for y in range(0, height, step):
		total_samples += 2
		if _is_gray_template_pixel(image.get_pixel(0, y)):
			gray_samples += 1
		if _is_gray_template_pixel(image.get_pixel(width - 1, y)):
			gray_samples += 1
	if total_samples <= 0:
		return false
	if float(gray_samples) / float(total_samples) < 0.74:
		return false
	for guide_rect in AVATAR_TEMPLATE_GUIDE_SAMPLE_RECTS:
		var typed_rect: Rect2 = guide_rect
		if _sample_template_gray_ratio(image, typed_rect) < 0.72:
			return false
	return true

func _sample_template_global_gray_ratio(image: Image) -> float:
	if image == null or image.is_empty():
		return 0.0
	var width: int = image.get_width()
	var height: int = image.get_height()
	if width <= 0 or height <= 0:
		return 0.0
	var step_x: int = maxi(1, floori(float(width) / 14.0))
	var step_y: int = maxi(1, floori(float(height) / 14.0))
	var total_samples: int = 0
	var gray_samples: int = 0
	for x in range(0, width, step_x):
		for y in range(0, height, step_y):
			total_samples += 1
			if _is_gray_template_pixel(image.get_pixel(clampi(x, 0, width - 1), clampi(y, 0, height - 1))):
				gray_samples += 1
	if total_samples <= 0:
		return 0.0
	return float(gray_samples) / float(total_samples)

func _sample_template_gray_ratio(image: Image, normalized_rect: Rect2) -> float:
	if image == null or image.is_empty():
		return 0.0
	var width: int = image.get_width()
	var height: int = image.get_height()
	var x0: int = clampi(floori(normalized_rect.position.x * float(width)), 0, width - 1)
	var y0: int = clampi(floori(normalized_rect.position.y * float(height)), 0, height - 1)
	var x1: int = clampi(ceili((normalized_rect.position.x + normalized_rect.size.x) * float(width)), 0, width)
	var y1: int = clampi(ceili((normalized_rect.position.y + normalized_rect.size.y) * float(height)), 0, height)
	x1 = maxi(x1, mini(width, x0 + 1))
	y1 = maxi(y1, mini(height, y0 + 1))
	var step_x: int = maxi(1, floori(float(x1 - x0) / 5.0))
	var step_y: int = maxi(1, floori(float(y1 - y0) / 5.0))
	var total_samples: int = 0
	var gray_samples: int = 0
	for x in range(x0, x1, step_x):
		for y in range(y0, y1, step_y):
			total_samples += 1
			if _is_gray_template_pixel(image.get_pixel(clampi(x, 0, width - 1), clampi(y, 0, height - 1))):
				gray_samples += 1
	if total_samples <= 0:
		return 0.0
	return float(gray_samples) / float(total_samples)

func _is_gray_template_pixel(color: Color) -> bool:
	if color.a < 0.2:
		return true
	var max_channel: float = maxf(color.r, maxf(color.g, color.b))
	var min_channel: float = minf(color.r, minf(color.g, color.b))
	var brightness: float = (color.r + color.g + color.b) / 3.0
	return absf(max_channel - min_channel) <= AVATAR_TEMPLATE_EDGE_GRAY_TOLERANCE and brightness > 0.35 and brightness < 0.85

func _make_center_square_region(image: Image) -> Image:
	if image == null or image.is_empty():
		return image
	var width: int = image.get_width()
	var height: int = image.get_height()
	var side: int = mini(width, height)
	if side <= 0:
		return image
	var x: int = maxi(0, floori(float(width - side) * 0.5))
	var y: int = maxi(0, floori(float(height - side) * 0.5))
	return image.get_region(Rect2i(x, y, side, side))

func _make_transparent_template_region() -> Image:
	var transparent := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	transparent.fill(Color(1.0, 1.0, 1.0, 0.0))
	return transparent

func _extract_template_region(image: Image, normalized_region: Rect2) -> Image:
	if image == null or image.is_empty():
		return image
	var width: int = image.get_width()
	var height: int = image.get_height()
	var x: int = clampi(roundi(normalized_region.position.x * float(width)), 0, width - 1)
	var y: int = clampi(roundi(normalized_region.position.y * float(height)), 0, height - 1)
	var region_width: int = clampi(roundi(normalized_region.size.x * float(width)), 1, width - x)
	var region_height: int = clampi(roundi(normalized_region.size.y * float(height)), 1, height - y)
	var right_edge: int = mini(width, x + region_width + AVATAR_TEMPLATE_REGION_BLEED_PX)
	var bottom_edge: int = mini(height, y + region_height + AVATAR_TEMPLATE_REGION_BLEED_PX)
	x = maxi(0, x - AVATAR_TEMPLATE_REGION_BLEED_PX)
	y = maxi(0, y - AVATAR_TEMPLATE_REGION_BLEED_PX)
	region_width = maxi(1, right_edge - x)
	region_height = maxi(1, bottom_edge - y)
	return image.get_region(Rect2i(x, y, region_width, region_height))

func _is_text_input_focused() -> bool:
	if bool(get_meta("bobux_system_menu_open", false)): return true
	var focused := get_viewport().gui_get_focus_owner()
	return is_instance_valid(focused) and focused.is_visible_in_tree() and (focused is LineEdit or focused is TextEdit)


func _get_mobile_runtime() -> Node:
	return get_node_or_null("/root/MobileRuntime")


func _get_mobile_move_vector() -> Vector2:
	var mobile_runtime: Node = _get_mobile_runtime()
	if mobile_runtime == null or not mobile_runtime.has_method("get_move_vector"):
		return Vector2.ZERO
	var value: Variant = mobile_runtime.call("get_move_vector")
	if value is Vector2:
		return value as Vector2
	return Vector2.ZERO


func _consume_mobile_jump_pressed() -> bool:
	var mobile_runtime: Node = _get_mobile_runtime()
	if mobile_runtime == null or not mobile_runtime.has_method("consume_jump_pressed"):
		return false
	return bool(mobile_runtime.call("consume_jump_pressed"))


func _apply_mobile_camera_delta() -> void:
	var mobile_runtime: Node = _get_mobile_runtime()
	if mobile_runtime == null or not mobile_runtime.has_method("consume_look_delta"):
		return
	if mobile_runtime.has_method("consume_zoom_delta"):
		var zoom_value: Variant = mobile_runtime.call("consume_zoom_delta")
		if zoom_value is float or zoom_value is int:
			var zoom_delta: float = float(zoom_value)
			if absf(zoom_delta) > 0.001:
				_set_camera_desired_spring_length(_camera_desired_spring_length + zoom_delta)
				_update_first_person_mode()
	var value: Variant = mobile_runtime.call("consume_look_delta")
	if not value is Vector2:
		return
	var mobile_look_delta: Vector2 = value as Vector2
	if mobile_look_delta.length_squared() <= 0.000001:
		return
	_apply_camera_rotation_delta(mobile_look_delta.x, mobile_look_delta.y)


func _is_preview_instance() -> bool:
	return is_ui_preview or (not _has_multiplayer_peer() and not _is_studio_playtest_instance())

func _ensure_humanoid_api_node() -> Node:
	var humanoid := get_node_or_null("Humanoid")
	if humanoid == null:
		humanoid = Node.new()
		humanoid.name = "Humanoid"
		add_child(humanoid, true)
	humanoid.set_meta("roblox_class", "Humanoid")
	humanoid.set_meta("bobux_character_body_instance_id", get_instance_id())
	humanoid.set_meta("Health", float(current_health))
	if not humanoid.has_meta("MaxHealth"):
		humanoid.set_meta("MaxHealth", float(MAX_HEALTH))
	humanoid.set_meta("WalkSpeed", _logical_move_speed)
	humanoid.set_meta("JumpPower", _logical_jump_velocity)
	if not humanoid.has_meta("HipHeight"):
		humanoid.set_meta("HipHeight", HUMANOID_CONFIG.float_value("HipHeight"))
	humanoid.set_meta("CollisionType", str(HUMANOID_CONFIG.value("CollisionType")))
	if not humanoid.has_meta("AutoRotate"):
		humanoid.set_meta("AutoRotate", true)
	if not humanoid.has_meta("BreakJointsOnDeath"):
		humanoid.set_meta("BreakJointsOnDeath", true)
	var rig_properties: Variant = humanoid.get_meta("roblox_properties", {})
	if not humanoid.has_meta("RigType") and not (rig_properties is Dictionary and rig_properties.has("RigType")):
		humanoid.set_meta("RigType", "R6")
	humanoid.set_meta("HumanoidState", HumanoidStateMachineModule.state_name(get_runtime_humanoid_state()))
	if humanoid.get_node_or_null("Animator") == null:
		var animator := Node.new()
		animator.name = "Animator"
		animator.set_meta("roblox_class", "Animator")
		animator.set_meta("bobux_runtime_generated", true)
		humanoid.add_child(animator, true)
	return humanoid


func ensure_roblox_character_contract() -> void:
	set_meta("roblox_class", "Model")
	set_meta("PrimaryPart", "HumanoidRootPart")
	var humanoid := _ensure_humanoid_api_node()
	var root_height := HUMANOID_CONFIG.float_value("Trace.HRPHeightAboveBodyOrigin")
	var proxy_specs := {
		"HumanoidRootPart": {"config": "R6.HumanoidRootPart", "transparency": 1.0},
		"Torso": {"config": "R6.Torso", "transparency": 0.0},
		"Head": {"config": "R6.Head", "transparency": 0.0},
		"Left Arm": {"config": "R6.Left Arm", "transparency": 0.0},
		"Right Arm": {"config": "R6.Right Arm", "transparency": 0.0},
		"Left Leg": {"config": "R6.Left Leg", "transparency": 0.0},
		"Right Leg": {"config": "R6.Right Leg", "transparency": 0.0},
	}
	var proxies: Dictionary = {}
	for proxy_name_variant in proxy_specs.keys():
		var proxy_name := str(proxy_name_variant)
		var proxy := get_lua_root_part() if proxy_name == "HumanoidRootPart" else get_node_or_null(proxy_name) as Node3D
		if proxy == null:
			proxy = get_node_or_null(proxy_name) as Node3D
		if proxy == null:
			proxy = Node3D.new()
			proxy.name = proxy_name
			add_child(proxy, true)
		if proxy_name == "HumanoidRootPart":
			_lua_root_part = proxy
		var spec: Dictionary = proxy_specs[proxy_name_variant]
		var config_prefix := str(spec["config"])
		var size: Vector3 = HUMANOID_CONFIG.value(config_prefix + ".Size")
		var relative_position: Vector3 = HUMANOID_CONFIG.value(config_prefix + ".RelativePosition")
		size *= _avatar_body_factor
		proxy.position = (Vector3.UP * root_height + relative_position) * world_stud_scale * _avatar_body_factor
		proxy.set_meta("roblox_class", "Part")
		proxy.set_meta("bobux_character_part_proxy", true)
		proxy.set_meta("bobux_character_part_stud_scale", world_stud_scale)
		proxy.set_meta("bobux_character_body_instance_id", get_instance_id())
		proxy.set_meta("bobux_runtime_generated", true)
		proxy.set_meta("Size", size)
		proxy.set_meta("CanCollide", bool(HUMANOID_CONFIG.value(config_prefix + ".CanCollide")))
		proxy.set_meta("Transparency", float(spec.get("transparency", 0.0)))
		proxy.set_meta("Anchored", false)
		proxy.set_meta("roblox_properties", {
			"Name": proxy_name,
			"Size": size,
			"CanCollide": bool(HUMANOID_CONFIG.value(config_prefix + ".CanCollide")),
			"Transparency": float(spec.get("transparency", 0.0)),
			"Anchored": false,
		})
		proxies[proxy_name] = proxy

	var body_colors := get_node_or_null("Body Colors")
	if body_colors == null:
		body_colors = Node.new()
		body_colors.name = "Body Colors"
		body_colors.set_meta("roblox_class", "BodyColors")
		body_colors.set_meta("bobux_runtime_generated", true)
		add_child(body_colors, true)
	body_colors.set_meta("roblox_properties", {
		"HeadColor3": [0.957, 0.773, 0.259],
		"LeftArmColor3": [0.957, 0.773, 0.259],
		"RightArmColor3": [0.957, 0.773, 0.259],
		"TorsoColor3": [0.18, 0.467, 0.733],
		"LeftLegColor3": [0.294, 0.682, 0.196],
		"RightLegColor3": [0.294, 0.682, 0.196],
	})

	var joint_specs := [
		["RootJoint", "HumanoidRootPart", "Torso"],
		["Neck", "Torso", "Head"],
		["Left Shoulder", "Torso", "Left Arm"],
		["Right Shoulder", "Torso", "Right Arm"],
		["Left Hip", "Torso", "Left Leg"],
		["Right Hip", "Torso", "Right Leg"],
	]
	for joint_spec in joint_specs:
		var part0: Node = proxies.get(str(joint_spec[1]), null) as Node
		if part0 == null:
			continue
		var joint := part0.get_node_or_null(str(joint_spec[0]))
		if joint == null:
			joint = Node.new()
			joint.name = str(joint_spec[0])
			part0.add_child(joint, true)
		joint.set_meta("roblox_class", "Motor6D")
		joint.set_meta("Part0", part0)
		joint.set_meta("Part1", proxies.get(str(joint_spec[2])))
		joint.set_meta("bobux_runtime_generated", true)

	if humanoid != null:
		humanoid.set_meta("bobux_character_body_instance_id", get_instance_id())

func _sync_humanoid_runtime_properties(grounded_now: bool) -> void:
	var humanoid := _ensure_humanoid_api_node()
	humanoid.set_meta("Health", float(current_health))
	humanoid.set_meta("WalkSpeed", _logical_move_speed)
	humanoid.set_meta("JumpPower", _logical_jump_velocity)
	humanoid.set_meta("HumanoidState", HumanoidStateMachineModule.state_name(get_runtime_humanoid_state()))
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	humanoid.set_meta("MoveDirection", _humanoid_move_direction if _is_local_authority_safe() else (planar_velocity.normalized() if planar_velocity.length_squared() > 0.001 else Vector3.ZERO))
	humanoid.set_meta("FloorMaterial", _resolve_humanoid_floor_material(grounded_now))

func _resolve_humanoid_floor_material(grounded_now: bool) -> String:
	if _swimming_active:
		return "Water"
	if _climbing_active:
		return "Climbable"
	if not grounded_now:
		return "Air"
	# Resolve the actual surface under the body. Imported maps and native Studio
	# maps expose the same metadata, so scripts and footsteps see one material API.
	var sensed_part: Variant = _ground_sensor.get("hit_part")
	if sensed_part is Node:
		var material_name := _material_name_from_collider(sensed_part as Node)
		if not material_name.is_empty():
			return material_name
	return "Plastic"

func _material_name_from_collider(collider: Node) -> String:
	var cursor: Node = collider
	while cursor != null:
		for metadata_key in ["surface_type", "material_type", "roblox_material_name", "Material"]:
			if cursor.has_meta(metadata_key):
				var canonical := _canonical_humanoid_material_name(str(cursor.get_meta(metadata_key)))
				if not canonical.is_empty():
					return canonical
		var properties: Variant = cursor.get_meta("roblox_properties", {})
		if properties is Dictionary:
			for property_key in (properties as Dictionary).keys():
				if str(property_key).to_lower() != "material":
					continue
				var canonical := _canonical_humanoid_material_name(str((properties as Dictionary).get(property_key)))
				if not canonical.is_empty():
					return canonical
		cursor = cursor.get_parent()
	return ""

static func _canonical_humanoid_material_name(raw_value: String) -> String:
	var normalized := raw_value.strip_edges().to_lower().replace("enum.material.", "").replace(" ", "").replace("_", "").replace("-", "")
	var canonical_by_key := {
		"air": "Air", "asphalt": "Asphalt", "basalt": "Basalt", "brick": "Brick",
		"cobblestone": "Cobblestone", "concrete": "Concrete", "corrodedmetal": "CorrodedMetal",
		"crackedlava": "CrackedLava", "diamondplate": "DiamondPlate", "fabric": "Fabric",
		"forcefield": "ForceField", "glass": "Glass", "grass": "Grass", "ground": "Ground",
		"ice": "Ice", "leafygrass": "LeafyGrass", "limestone": "Limestone", "marble": "Marble",
		"metal": "Metal", "mud": "Mud", "neon": "Neon", "pavement": "Pavement",
		"pebble": "Pebble", "plastic": "Plastic", "rock": "Rock", "roofshingles": "RoofShingles",
		"salt": "Salt", "sand": "Sand", "sandstone": "Sandstone", "slate": "Slate",
		"smoothplastic": "SmoothPlastic", "snow": "Snow", "water": "Water", "wood": "Wood",
		"woodplanks": "WoodPlanks", "climbable": "Climbable"
	}
	return str(canonical_by_key.get(normalized, ""))

func _has_multiplayer_peer() -> bool:
	return multiplayer != null and multiplayer.has_multiplayer_peer()

func _is_local_authority_safe() -> bool:
	if not _has_multiplayer_peer():
		return _is_studio_playtest_instance()
	return is_multiplayer_authority()

func _is_studio_playtest_instance() -> bool:
	return bool(get_meta("bobux_studio_playtest", false))

func _is_dedicated_server_runtime() -> bool:
	return GameState != null and GameState.has_method("is_dedicated_server_runtime") and bool(GameState.is_dedicated_server_runtime())

func set_respawn_position(new_respawn_position: Vector3) -> void:
	if _is_preview_instance() or not _is_local_authority_safe():
		return
	respawn_position = new_respawn_position
	_has_checkpoint = true

func set_initial_spawn_position(new_spawn_position: Vector3) -> void:
	respawn_position = new_spawn_position
	_has_checkpoint = false

func set_network_position_origin(origin: Vector3) -> void:
	network_position_origin = origin if _is_vector3_finite(origin) else Vector3.ZERO
	_remote_interp_initialized = false
	_remote_position_buffer.clear()

func restore_checkpoint_state(checkpoint_position: Vector3) -> void:
	respawn_position = checkpoint_position
	_has_checkpoint = true

func configure_spawn_points(points: Array, initial_index: int = -1) -> void:
	spawn_points.clear()
	for point in points:
		if point is Vector3:
			spawn_points.append(point)
	_last_spawn_index = initial_index
	if _last_spawn_index < 0 and not spawn_points.is_empty():
		for i in range(spawn_points.size()):
			if spawn_points[i].distance_squared_to(respawn_position) < 0.01:
				_last_spawn_index = i
				break

func get_respawn_position() -> Vector3:
	return respawn_position

func get_health() -> float:
	# Existing HUDs use a finite display range. Luau reads the logical getters
	# below, so infinite health does not become NaN in a ProgressBar ratio.
	return current_health if is_finite(current_health) else float(MAX_HEALTH)

func get_humanoid_health() -> float:
	return current_health

func get_max_health() -> float:
	var maximum := get_humanoid_max_health()
	return maximum if is_finite(maximum) else float(MAX_HEALTH)

func get_humanoid_max_health() -> float:
	var humanoid := get_node_or_null("Humanoid")
	return maxf(0.0, float(humanoid.get_meta("MaxHealth", MAX_HEALTH))) if humanoid != null else float(MAX_HEALTH)

func apply_world_stud_scale(value: float) -> void:
	world_stud_scale = clampf(value, 0.25, 2.0)
	if visuals != null:
		visuals.scale = Vector3.ONE * world_stud_scale * _avatar_body_factor
	gravity_force = _world_units(HUMANOID_CONFIG.float_value("Gravity"))
	move_speed = _world_units(_logical_move_speed)
	jump_velocity_setting = _world_units(_logical_jump_velocity)
	safe_margin = _world_units(HUMANOID_CONFIG.float_value("Motion.SafeMargin"))
	floor_snap_length = 0.0
	set_meta("roblox_stud_scale", world_stud_scale)
	if is_inside_tree():
		_fit_primary_collision_shape()
		ensure_roblox_character_contract()
		_reset_all_physics_interpolation()
		_update_local_camera_rig_render_phase(0.0)

func get_humanoid_walk_speed() -> float:
	return _logical_move_speed

func set_humanoid_walk_speed(value: float) -> void:
	if not is_finite(value): return
	_logical_move_speed = maxf(0.0, value)
	move_speed = _world_units(_logical_move_speed)
	ImportedPlaceNetwork.send_character_command(self, "set_humanoid_property", {"key": "WalkSpeed", "value": _logical_move_speed})

func get_humanoid_jump_power() -> float:
	return _logical_jump_velocity

func set_humanoid_jump_power(value: float) -> void:
	if not is_finite(value): return
	_logical_jump_velocity = maxf(0.0, value)
	jump_velocity_setting = _world_units(_logical_jump_velocity)
	ImportedPlaceNetwork.send_character_command(self, "set_humanoid_property", {"key": "JumpPower", "value": _logical_jump_velocity})

func set_humanoid_property(key: String, value: Variant) -> void:
	# The bridge accepts a fixed, typed Humanoid property list; no arbitrary
	# property or method can be selected by a network payload.
	ImportedPlaceNetwork.send_character_command(self, "set_humanoid_property", {"key": key, "value": value})

func set_humanoid_state_enabled(state: int, enabled: bool) -> void:
	ImportedPlaceNetwork.send_character_command(self, "set_humanoid_state_enabled", {"state": state, "enabled": enabled})

func _refresh_humanoid_jump_velocity() -> void:
	var humanoid := get_node_or_null("Humanoid")
	if humanoid == null or bool(humanoid.get_meta("UseJumpPower", true)):
		# JumpPower is a public authored value; the motor's conversion is a
		# separately recorded fit to the Studio R6 traces, not a property rewrite.
		jump_velocity_setting = _world_units(_logical_jump_velocity * HUMANOID_CONFIG.float_value("Humanoid.JumpPowerVelocityScale"))
	else:
		var height := maxf(0.0, float(humanoid.get_meta("JumpHeight", HUMANOID_CONFIG.value("Humanoid.JumpHeight"))))
		jump_velocity_setting = sqrt(2.0 * _get_current_gravity() * _world_units(height))

func _apply_avatar_body_scale(settings: Dictionary) -> void:
	var factor := AvatarBodyScale.factor(settings)
	if is_equal_approx(factor, _avatar_body_factor):
		return
	var ratio := factor / _avatar_body_factor
	_avatar_body_factor = factor
	if not is_inside_tree() or visuals == null or _is_preview_instance():
		return
	# Keep feet at the same origin. Don't scale gravity, speed, terrain, or
	# world coordinates; the avatar and its API/collision boxes change together.
	visuals.scale = Vector3.ONE * world_stud_scale * factor
	_fit_primary_collision_shape()
	if _is_respawning:
		_set_collision_enabled(false)
	# Preserve script-written names/offsets and unrelated state. A full
	# ensure_roblox_character_contract here would recreate deleted body parts.
	for part in get_children():
		if not part is Node3D or not part.get_meta("bobux_character_part_proxy", false):
			continue
		var size: Variant = part.get_meta("Size", null)
		if size is Vector3:
			part.position *= ratio
			var scaled: Vector3 = size * ratio
			part.set_meta("Size", scaled)
			var props: Dictionary = part.get_meta("roblox_properties", {}).duplicate(false)
			props["Size"] = scaled
			part.set_meta("roblox_properties", props)
	_reset_all_physics_interpolation()
	_update_local_camera_rig_render_phase(0.0)


func apply_movement_settings(settings: Dictionary) -> void:
	settings = preload("res://scripts/player/movement_settings.gd").normalize(settings)
	_apply_avatar_body_scale(settings)
	var merged_settings := {
		"move_speed": HUMANOID_CONFIG.float_value("WalkSpeed"),
		"jump_velocity": HUMANOID_CONFIG.float_value("JumpPower")
	}
	for key in settings.keys():
		merged_settings[key] = settings[key]

	set_humanoid_walk_speed(maxf(1.0, float(merged_settings.get("move_speed", HUMANOID_CONFIG.float_value("WalkSpeed")))))
	set_humanoid_jump_power(maxf(1.0, float(merged_settings.get("jump_velocity", HUMANOID_CONFIG.float_value("JumpPower")))))

func set_health(value: float) -> void:
	if is_nan(value) or value == -INF: return
	var target := clampf(value, 0.0, get_humanoid_max_health())
	if target == current_health: return
	if ImportedPlaceNetwork.send_character_command(self, "set_health", value):
		var previous := current_health
		current_health = target
		if previous != current_health:
			LuaScriptEngine.fire_roblox_instance_event(_ensure_humanoid_api_node(), "HealthChanged", [current_health])
		return
	if _is_preview_instance() or not _is_local_authority_safe() or _is_respawning or _is_network_gameplay_frozen():
		return
	var previous := current_health
	# Humanoid.Health is a number. Rounding each frame discarded low-rate
	# damage (e.g. 4*dt lava/acid) forever rather than accumulating it.
	current_health = target
	if previous != current_health:
		LuaScriptEngine.fire_roblox_instance_event(_ensure_humanoid_api_node(), "HealthChanged", [current_health])
	if current_health <= 0:
		_handle_death_and_respawn()

func take_damage(amount: float) -> void:
	if not is_finite(amount) or amount == 0.0 or LuaScriptEngine.humanoid_is_forcefield_protected(_ensure_humanoid_api_node()):
		return
	set_health(current_health - amount)

func kill_now() -> void:
	take_damage(MAX_HEALTH)

func force_respawn() -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_network_gameplay_frozen():
		return
	var token: int = _begin_respawn_request()
	if _request_authoritative_respawn():
		_watch_authoritative_respawn_timeout(token)
		return
	_awaiting_authoritative_respawn = false
	respawn_at_checkpoint()


func reload_lua_character() -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_network_gameplay_frozen(): return
	apply_authoritative_respawn_position(_get_next_spawn_position())


func reload_remote_lua_character(target: Vector3) -> void:
	# Main invokes this on its server-side proxy after dispatching the same
	# world position to the peer that owns the playable body.
	if not multiplayer.is_server() or _is_local_authority_safe(): return
	set_initial_spawn_position(target)
	global_position = target
	velocity = Vector3.ZERO
	current_health = get_humanoid_max_health()
	set_meta("_bobux_replication_health", current_health)
	_remote_interp_initialized = false
	_remote_position_buffer.clear()
	_reset_all_physics_interpolation()
	_replace_spawned_humanoid()
	LuaScriptEngine.notify_character_respawned(self)

func can_use_teleport() -> bool:
	return Time.get_ticks_msec() >= _teleport_ready_at_msec

func get_lua_root_part() -> Node3D:
	# Name is script-writable. Only ensure_roblox_character_contract installs or
	# replaces this identity when it creates/adopts the actual API root proxy.
	# A detached/freed original no longer belongs to this character assembly.
	if is_instance_valid(_lua_root_part) and is_ancestor_of(_lua_root_part):
		return _lua_root_part
	return null

func get_lua_root_cframe() -> Transform3D:
	# This is the real API root, whose authored offset need not be the body's
	# origin. Preserve the existing bridge's Gram-Schmidt CFrame convention.
	var root_part := get_lua_root_part()
	if root_part == null or not is_inside_tree():
		return Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	var root_world := root_part.global_transform
	if not CharacterFrameModule.frame_error(root_world).is_empty():
		return root_world
	return Transform3D(root_world.basis.orthonormalized(), root_world.origin)

func set_lua_root_cframe(target_root_world: Transform3D) -> bool:
	# Validate and solve before cancelling any motion or transmitting a command.
	# Scale/shear are authored body geometry; CFrame writes change the root's
	# API pose while retaining that geometry's complete scale/shear metric.
	if not is_inside_tree() or not CharacterFrameModule.frame_error(target_root_world).is_empty():
		return false
	var root_part := get_lua_root_part()
	if root_part == null:
		return false
	# A top-level node anywhere below the body breaks transform inheritance.
	# Moving the body cannot apply a requested pose to such a root subtree.
	var root_ancestor: Node = root_part
	while root_ancestor != self:
		if root_ancestor == null or (root_ancestor is Node3D and root_ancestor.top_level):
			return false
		root_ancestor = root_ancestor.get_parent()
	var body_world := global_transform
	if not CharacterFrameModule.frame_error(body_world).is_empty():
		return false
	var root_world := root_part.global_transform
	if not CharacterFrameModule.frame_error(root_world).is_empty():
		return false
	var root_in_body := body_world.affine_inverse() * root_world
	var solved := CharacterFrameModule.solve_root_frame(body_world, root_in_body,
		target_root_world, CharacterFrameModule.LEGACY_API_POSE_PRESERVE_METRIC)
	if not solved.ok:
		return false
	var keep_scriptable_camera := _is_scriptable_camera()
	var camera_world := player_camera.global_transform if keep_scriptable_camera else Transform3D.IDENTITY
	global_transform = solved.body_world
	_ground_sensor.reset_contact_heading(self)
	if keep_scriptable_camera:
		# A Scriptable camera owns its world pose, independently of its parent.
		player_camera.global_transform = camera_world
	_finish_lua_teleport()
	ImportedPlaceNetwork.send_character_command(self, "set_lua_root_cframe", target_root_world)
	return true

func set_lua_position(target_position: Vector3) -> void:
	# Preserve cancellation before forwarding: server-side MoveToFinished may
	# synchronously observe the current walking intent during this send.
	_cancel_lua_walk_for_teleport()
	# Position retains its historical body-origin and camera inheritance policy.
	ImportedPlaceNetwork.send_character_command(self, "set_lua_position", target_position)
	global_position = target_position
	_finish_lua_teleport()

func _cancel_lua_walk_for_teleport() -> void:
	_lua_move_deadline = 0
	_lua_move_part = null
	_lua_move_active = false
	_spawn_floor_recovery_frames = 3

func _finish_lua_teleport() -> void:
	# Shared intentional-teleport bookkeeping. Do not clear authored velocity or
	# move the last grounded safe position; the next unstuck tick accepts this
	# complete frame rather than rewinding its possibly offset body origin.
	_cancel_lua_walk_for_teleport()
	_stop_climbing()
	_previous_physics_position = global_position
	_teleport_ready_at_msec = Time.get_ticks_msec() + TELEPORT_COOLDOWN_MS
	_stuck_timer = 0.0
	_reset_all_physics_interpolation()

func teleport_to_position(target_position: Vector3) -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_network_gameplay_frozen():
		return
	_teleport_ready_at_msec = Time.get_ticks_msec() + TELEPORT_COOLDOWN_MS
	_stop_climbing()
	global_position = _get_safe_reposition_target(target_position)
	velocity = Vector3.ZERO
	floor_snap_length = 0.0
	# FIX Eye Strain Bug: Prevent interpolation from the old position.
	_reset_all_physics_interpolation()

func respawn_at_checkpoint() -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_network_gameplay_frozen():
		return
	var respawn_target: Vector3 = respawn_position if _has_checkpoint else _get_next_spawn_position()
	if _has_checkpoint:
		respawn_position = respawn_target
	else:
		respawn_position = respawn_target
	apply_authoritative_respawn_position(respawn_target, _has_checkpoint)

func _new_respawn_timer(tree: SceneTree) -> SceneTreeTimer:
	var seconds := DEATH_RESPAWN_DELAY_SECONDS
	if _is_studio_playtest_instance() and network_room_id.is_empty():
		var peer := tree.root.multiplayer.multiplayer_peer
		if peer == null or peer is OfflineMultiplayerPeer:
			seconds = StudioRespawn.local_delay(self)
	return tree.create_timer(seconds)


func _handle_death_and_respawn() -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_respawning or _is_network_gameplay_frozen():
		return
	var token: int = _begin_respawn_request()
	current_health = 0
	_set_character_state(CharacterState.DEAD)
	_sync_authoritative_replication_state(true)
	_play_death_sound()
	_spawn_death_fragments()
	var tree := get_tree()
	if tree != null:
		await _new_respawn_timer(tree).timeout
	if token != _respawn_request_token or not _is_respawning:
		return
	if _request_authoritative_respawn():
		_watch_authoritative_respawn_timeout(token)
		return
	_awaiting_authoritative_respawn = false
	respawn_at_checkpoint()

func _handle_void_fall() -> void:
	if _is_preview_instance() or not _is_local_authority_safe():
		return
	if _is_network_gameplay_frozen():
		return
	# The server owns death and the next spawn in an imported online place,
	# including falls that cross the emergency threshold in one frame.
	if ImportedPlaceNetwork.role(self) == "client" and ImportedPlaceNetwork.networked():
		_handle_death_and_respawn()
		return
	var hard_recovery_y := _get_void_respawn_y() - _world_units(30.0)
	if _is_respawning:
		var waited_msec: int = Time.get_ticks_msec() - _respawn_requested_at_msec
		if global_position.y < hard_recovery_y or waited_msec > int(RESPAWN_SERVER_TIMEOUT_SECONDS * 1000.0):
			_force_local_respawn_recovery()
		return
	if global_position.y < hard_recovery_y:
		_begin_respawn_request()
		_force_local_respawn_recovery()
		return
	_handle_death_and_respawn()

func _begin_respawn_request() -> int:
	if not _is_respawning:
		current_health = 0
		LuaScriptEngine.fire_roblox_instance_event(_ensure_humanoid_api_node(), "Died", [])
	_is_respawning = true
	_stop_climbing()
	_swimming_active = false
	_water_volume = null
	if _seated_part != null:
		_leave_seat(false)
	_awaiting_authoritative_respawn = true
	_respawn_request_token += 1
	_respawn_requested_at_msec = Time.get_ticks_msec()
	velocity = Vector3.ZERO
	floor_snap_length = 0.0
	_set_collision_enabled(false)
	return _respawn_request_token

func _watch_authoritative_respawn_timeout(token: int) -> void:
	# Imported player containers and spawn geometry arrive in the server's
	# replica. A local recovery would emit CharacterAdded for stale objects.
	if ImportedPlaceNetwork.role(self) == "client" and ImportedPlaceNetwork.networked():
		return
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(RESPAWN_SERVER_TIMEOUT_SECONDS).timeout
	if token != _respawn_request_token or not _is_respawning or not _awaiting_authoritative_respawn:
		return
	_force_local_respawn_recovery()

func _force_local_respawn_recovery() -> void:
	_awaiting_authoritative_respawn = false
	var respawn_base: Vector3 = respawn_position if _has_checkpoint else _get_next_spawn_position()
	var respawn_target := _get_safe_reposition_target(respawn_base)
	if not _is_vector3_finite(respawn_target):
		respawn_target = Vector3(0.0, FALLBACK_RESPAWN_HEIGHT, 0.0)
	# Keep the logical checkpoint at the surface. The safety lift belongs only to
	# this teleport; storing the lifted value would move every later respawn up.
	respawn_position = respawn_base if _is_vector3_finite(respawn_base) else respawn_target
	global_position = respawn_target
	velocity = Vector3.ZERO
	floor_snap_length = 0.0
	current_health = get_humanoid_max_health()
	_is_respawning = false
	_awaiting_authoritative_respawn = false
	_has_safe_position = true
	_last_safe_position = respawn_target
	_teleport_ready_at_msec = Time.get_ticks_msec() + TELEPORT_COOLDOWN_MS
	_stuck_timer = 0.0
	_previous_physics_position = respawn_target
	_restore_after_respawn()
	_reset_all_physics_interpolation()
	_sync_authoritative_replication_state(true)

func _request_authoritative_respawn() -> bool:
	var scene_tree: SceneTree = get_tree()
	if scene_tree == null:
		return false
	var current_scene: Node = scene_tree.current_scene
	if current_scene == null or not current_scene.has_method("request_authoritative_respawn_for_local_player"):
		return false
	current_scene.call("request_authoritative_respawn_for_local_player")
	return true

func apply_authoritative_respawn_position(target_position: Vector3, treat_as_checkpoint: bool = false) -> void:
	if _is_preview_instance() or not _is_local_authority_safe() or _is_network_gameplay_frozen():
		return
	if _seated_part != null:
		_leave_seat(false)
	respawn_position = target_position
	_has_checkpoint = treat_as_checkpoint
	global_position = _get_safe_reposition_target(target_position)
	velocity = Vector3.ZERO
	floor_snap_length = 0.0
	current_health = get_humanoid_max_health()
	_is_respawning = false
	_awaiting_authoritative_respawn = false
	_has_safe_position = true
	_last_safe_position = global_position
	_previous_physics_position = global_position
	_teleport_ready_at_msec = Time.get_ticks_msec() + TELEPORT_COOLDOWN_MS
	_restore_after_respawn()
	# FIX Eye Strain Bug: Prevent interpolation from the old position.
	_reset_all_physics_interpolation()
	_sync_authoritative_replication_state(true)

func _spawn_death_fragments() -> void:
	if _death_visual_active or visuals == null or get_parent() == null:
		return
	# Public API: keep joints/visual rig intact when scripts opt out.
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null and not bool(humanoid.get_meta("BreakJointsOnDeath", true)):
		return
	var skin: Variant = get_meta("_bobux_skeletal_skin") if has_meta("_bobux_skeletal_skin") else null
	if is_instance_valid(skin) and skin.has_method("play_death_visual") and skin.play_death_visual():
		_death_visual_active = true
		return
	_death_visual_active = true
	visuals.visible = false
	_death_fragment_root = Node3D.new()
	_death_fragment_root.name = "%s_DeathFragments" % name
	get_parent().add_child(_death_fragment_root)
	var source_meshes: Array[MeshInstance3D] = [
		head_mesh, torso_mesh, left_arm_mesh, right_arm_mesh, left_leg_mesh, right_leg_mesh
	]
	if _avatar_attachment_root != null:
		_collect_death_fragment_meshes(_avatar_attachment_root, source_meshes)
	for source in source_meshes:
		if source == null or source.mesh == null:
			continue
		var fragment := RigidBody3D.new()
		fragment.name = "%sFragment" % source.name
		fragment.mass = 0.65
		fragment.collision_layer = 0
		fragment.collision_mask = _get_world_collision_mask()
		_death_fragment_root.add_child(fragment)
		fragment.global_transform = source.global_transform
		var visual := MeshInstance3D.new()
		visual.mesh = source.mesh
		visual.material_override = source.material_override
		fragment.add_child(visual)
		var bounds := source.mesh.get_aabb()
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(bounds.size.x, 0.18), maxf(bounds.size.y, 0.18), maxf(bounds.size.z, 0.18))
		var collision := CollisionShape3D.new()
		collision.shape = shape
		fragment.add_child(collision)
		var outward := source.global_position - (global_position + Vector3.UP * 2.5)
		if outward.length_squared() <= 0.01:
			outward = Vector3(randf_range(-1.0, 1.0), 0.15, randf_range(-1.0, 1.0))
		fragment.linear_velocity = outward.normalized() * randf_range(0.7, 1.8) + Vector3.UP * randf_range(0.8, 1.8)
		fragment.angular_velocity = Vector3(randf_range(-1.8, 1.8), randf_range(-1.8, 1.8), randf_range(-1.8, 1.8))
	_cleanup_death_fragments_later(_death_fragment_root)

func _collect_death_fragment_meshes(root: Node, output: Array[MeshInstance3D]) -> void:
	for child in root.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			output.append(child as MeshInstance3D)
		_collect_death_fragment_meshes(child, output)

func _cleanup_death_fragments_later(fragment_root: Node) -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.create_timer(DEATH_FRAGMENT_LIFETIME_SECONDS).timeout
	if is_instance_valid(fragment_root):
		fragment_root.queue_free()

func _restore_after_respawn() -> void:
	RobloxAudioPack.play_character("action_get_up.mp3", self, -8.0)
	var previous_humanoid := get_node_or_null("Humanoid")
	_replace_spawned_humanoid()
	var fresh_humanoid := get_node_or_null("Humanoid")
	var peer := multiplayer.multiplayer_peer
	if _is_studio_playtest_instance() and network_room_id.is_empty() and (peer == null or peer is OfflineMultiplayerPeer) \
			and fresh_humanoid != null and fresh_humanoid != previous_humanoid:
		# The fresh Humanoid owns the spawn maximum, not a runtime mutation on the destroyed instance.
		# Set before character callbacks; set_health can reject a respawning body.
		current_health = get_humanoid_max_health()
		fresh_humanoid.set_meta("Health", current_health)
	LuaScriptEngine.notify_character_respawned(self)
	_external_control_lock = 0.0
	_requested_humanoid_state = -1
	_lua_move_active = false
	_lua_move_deadline = 0
	_humanoid_move_direction = Vector3.ZERO
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null:
		humanoid.set_meta("PlatformStand", false)
		humanoid.set_meta("Sit", false)
	if visuals != null:
		visuals.rotation.x = 0.0
		if _pose_initialized: visuals.position = _rest_visuals_position
	_death_visual_active = false
	if visuals != null:
		visuals.visible = true
	if _death_fragment_root != null and is_instance_valid(_death_fragment_root):
		_death_fragment_root.queue_free()
	_death_fragment_root = null
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_configure_collision_profile()
	_set_character_state(CharacterState.IDLE)
	var skin: Variant = get_meta("_bobux_skeletal_skin") if has_meta("_bobux_skeletal_skin") else null
	if is_instance_valid(skin) and skin.has_method("reset_after_respawn"):
		skin.reset_after_respawn()

func _replace_spawned_humanoid() -> void:
	if not has_meta("bobux_player_instance_id"): return
	var humanoid := get_node_or_null("Humanoid")
	if humanoid != null: LuaScriptEngine.BobuxInstance.wrap(humanoid).Destroy()
	_ensure_humanoid_api_node()

func _get_safe_reposition_target(target_position: Vector3) -> Vector3:
	var adjusted_target: Vector3 = _resolve_safe_respawn_base(target_position)
	adjusted_target.y += _world_units(SAFE_REPOSITION_LIFT)
	return adjusted_target

func _resolve_safe_respawn_base(target_position: Vector3) -> Vector3:
	var candidate: Vector3 = target_position
	var minimum_safe_y := _get_void_respawn_y() + _world_units(12.0)
	if not _is_vector3_finite(candidate) or candidate.y < minimum_safe_y:
		if _has_safe_position and _is_vector3_finite(_last_safe_position) and _last_safe_position.y > minimum_safe_y:
			candidate = _last_safe_position
		elif not spawn_points.is_empty() and _is_vector3_finite(spawn_points[0]):
			candidate = spawn_points[0]
		elif _is_vector3_finite(respawn_position) and respawn_position.y > minimum_safe_y:
			candidate = respawn_position
		else:
			candidate = Vector3(0.0, FALLBACK_RESPAWN_HEIGHT, 0.0)
	candidate.y = maxf(candidate.y, minimum_safe_y)
	return candidate

func _get_void_respawn_y() -> float:
	# Imported worlds may have their entire playable surface below y=-60.
	# Keep void recovery below every authored spawn instead of killing players
	# and clamping their checkpoint into empty space above the map.
	var lowest_spawn_y := 0.0
	if _is_vector3_finite(respawn_position):
		lowest_spawn_y = minf(lowest_spawn_y, respawn_position.y)
	for point in spawn_points:
		if _is_vector3_finite(point):
			lowest_spawn_y = minf(lowest_spawn_y, point.y)
	return lowest_spawn_y + _world_units(FALL_RESPAWN_Y)

func _is_vector3_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)

# This function reports whether gameplay should be temporarily frozen during host migration or reconnects.
func _is_network_gameplay_frozen() -> bool:
	if _is_studio_playtest_instance():
		return false
	return bool(GameState.network_gameplay_frozen)

func _emit_studio_playtest_touch_events() -> void:
	if not _is_studio_playtest_instance() or LuaScriptEngine == null or not LuaScriptEngine.has_method("notify_part_touched"):
		return
	var current_contacts: Dictionary = {}
	set_meta("bobux_touch_collision_count", _motion_collisions.size())
	var hit_proxy: Node = get_node_or_null("HumanoidRootPart")
	if hit_proxy == null:
		hit_proxy = self
	var contact_source: String="character:%d" % get_instance_id()
	var colliders: Array[Node]=[]
	for collision in _motion_collisions:
		var collider_variant := collision.get_collider()
		if collider_variant is Node: colliders.append(collider_variant)
	# The controller's foot sweep stops at the support plane before its root
	# body collides. Report that measured foot contact, not a fabricated slide.
	var support: Object=_ground_sensor.get("hit_part")
	var contact_gap: float=HUMANOID_CONFIG.float_value("GroundController.GroundOffset")+HUMANOID_CONFIG.float_value("Motion.SafeMargin")+0.01
	if _grounded_by_sensor and _ground_hit_distance<=contact_gap and support is Node:
		colliders.append(support)
	for collider in colliders:
		var touched_part := collider
		var visual_id: int=int(collider.get_meta("bobux_visual_instance_id",0))
		if visual_id>0:
			var visual: Variant=instance_from_id(visual_id)
			if visual is Node: touched_part=visual
		elif collider.name in ["CollisionBody", "CollisionHumanoidRootPart", "SelectionBody"] and collider.get_parent() != null:
			touched_part = collider.get_parent()
		if not touched_part.is_in_group("studio_parts"):
			continue
		if not bool(LuaScriptEngine.BobuxInstance.wrap(touched_part).GetProperty("CanTouch")) or not bool(LuaScriptEngine.BobuxInstance.wrap(hit_proxy).GetProperty("CanTouch")): continue
		var touched_id := touched_part.get_instance_id()
		if current_contacts.has(touched_id): continue
		if _studio_touching_parts.has(touched_id): current_contacts[touched_id]=weakref(touched_part)
		elif LuaScriptEngine.begin_part_contact(touched_part,hit_proxy,contact_source):
			current_contacts[touched_id]=weakref(touched_part)
			set_meta("bobux_touch_notifications", int(get_meta("bobux_touch_notifications", 0)) + 1)
	for id in _studio_touching_parts:
		if current_contacts.has(id): continue
		var previous: Node=_studio_touching_parts[id].get_ref()
		if is_instance_valid(previous): LuaScriptEngine.end_part_contact(previous,hit_proxy,contact_source)
	_studio_touching_parts = current_contacts

func _play_death_sound() -> void:
	if _death_audio_player != null:
		_death_audio_player.stop()
		_death_audio_player.stream = AudioFileLoader.load_stream(DEATH_SOUND_PATH, true)
		if _death_audio_player.stream != null:
			_death_audio_player.play()
	else:
		RobloxAudioPack.play_character("uuhhh.mp3", self, -3.0)

func _get_next_spawn_position() -> Vector3:
	if is_inside_tree():
		var lua_engine := get_tree().root.get_node_or_null("LuaScriptEngine")
		if lua_engine != null: lua_engine.refresh_local_team_spawns(self)
	if spawn_points.is_empty():
		return respawn_position
	if spawn_points.size() == 1:
		_last_spawn_index = 0
		return spawn_points[0]
	var next_index := _spawn_rng.randi_range(0, spawn_points.size() - 1)
	if next_index == _last_spawn_index:
		next_index = (next_index + 1 + _spawn_rng.randi_range(0, spawn_points.size() - 2)) % spawn_points.size()
	_last_spawn_index = next_index
	return spawn_points[next_index]

func _load_custom_character() -> void:
	if not _cached_custom_character_limbs.is_empty():
		_apply_cached_custom_character_limbs(_cached_custom_character_limbs)
		return
	if _custom_character_cache_attempted:
		return
	_custom_character_cache_attempted = true
	if not ResourceLoader.exists("res://files/RolandStudioNoHatsRBLX.obj"): return
	var obj_mesh: ArrayMesh = load("res://files/RolandStudioNoHatsRBLX.obj") as ArrayMesh
	if obj_mesh == null: return
	
	var surface_count: int = obj_mesh.get_surface_count()
	if surface_count < 6: return
	
	var limbs: Array = []
	for s in range(surface_count):
		var arrays = obj_mesh.surface_get_arrays(s)
		if arrays.size() == 0: continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.size() == 0: continue
		
		# Compute AABB for this surface
		var aabb: AABB = AABB(verts[0], Vector3.ZERO)
		for v in verts:
			aabb = aabb.expand(v)
		var center: Vector3 = aabb.get_center()
		
		# Recenter vertices around their own origin
		var new_verts: PackedVector3Array = PackedVector3Array()
		new_verts.resize(verts.size())
		for i in range(verts.size()):
			new_verts[i] = verts[i] - center
		arrays[Mesh.ARRAY_VERTEX] = new_verts
		
		var new_mesh: ArrayMesh = ArrayMesh.new()
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		limbs.append({"mesh": new_mesh, "center": center, "size": aabb.size})
	
	if limbs.size() < 6: return
	
	# Sort by Y descending: Head is highest, then arms/torso, then legs
	limbs.sort_custom(func(a, b): return a.center.y > b.center.y)
	
	head_mesh.mesh = limbs[0].mesh
	
	# Middle 3 items (indices 1,2,3) are torso + two arms
	var middle: Array = [limbs[1], limbs[2], limbs[3]]
	middle.sort_custom(func(a, b): return a.center.x < b.center.x)
	# Smallest X = left side of model
	left_arm_mesh.mesh = middle[0].mesh
	torso_mesh.mesh = middle[1].mesh
	right_arm_mesh.mesh = middle[2].mesh
	
	# Bottom 2 items (indices 4,5) are legs
	var legs: Array = [limbs[4], limbs[5]]
	legs.sort_custom(func(a, b): return a.center.x < b.center.x)
	left_leg_mesh.mesh = legs[0].mesh
	right_leg_mesh.mesh = legs[1].mesh
	_cached_custom_character_limbs = [
		head_mesh.mesh,
		torso_mesh.mesh,
		left_arm_mesh.mesh,
		right_arm_mesh.mesh,
		left_leg_mesh.mesh,
		right_leg_mesh.mesh
	]

func _apply_cached_custom_character_limbs(limb_meshes: Array) -> void:
	if limb_meshes.size() < 6:
		return
	head_mesh.mesh = limb_meshes[0] as Mesh
	torso_mesh.mesh = limb_meshes[1] as Mesh
	left_arm_mesh.mesh = limb_meshes[2] as Mesh
	right_arm_mesh.mesh = limb_meshes[3] as Mesh
	left_leg_mesh.mesh = limb_meshes[4] as Mesh
	right_leg_mesh.mesh = limb_meshes[5] as Mesh

func _fit_collision_shapes_to_visuals() -> void:
	_fit_primary_collision_shape()

func _fit_convex_collision_to_mesh(collision_shape: CollisionShape3D, mesh_instance: MeshInstance3D) -> void:
	if collision_shape == null or mesh_instance == null or mesh_instance.mesh == null:
		return
	var convex_shape: ConvexPolygonShape3D = mesh_instance.mesh.create_convex_shape(true, false)
	if convex_shape != null and not convex_shape.points.is_empty():
		collision_shape.shape = convex_shape
	_sync_collision_shape_to_mesh(collision_shape, mesh_instance)

func _sync_body_collision_transforms() -> void:
	_sync_collision_shape_to_mesh(collision_left_leg, left_leg_mesh)
	_sync_collision_shape_to_mesh(collision_right_leg, right_leg_mesh)
	_sync_collision_shape_to_mesh(collision_torso, torso_mesh)
	_sync_collision_shape_to_mesh(collision_head, head_mesh)
	_sync_collision_shape_to_mesh(collision_left_arm, left_arm_mesh)
	_sync_collision_shape_to_mesh(collision_right_arm, right_arm_mesh)

func _sync_collision_shape_to_mesh(collision_shape: CollisionShape3D, mesh_instance: MeshInstance3D) -> void:
	if collision_shape == null or mesh_instance == null or not is_inside_tree():
		return
	collision_shape.transform = global_transform.affine_inverse() * mesh_instance.global_transform

func _fit_primary_collision_shape() -> void:
	_ground_sensor.reset_contact_heading(self)
	CharacterColliderModule.configure(self, HUMANOID_CONFIG, _avatar_body_factor)

func _disable_arm_collision_shapes() -> void:
	if collision_left_arm != null:
		collision_left_arm.disabled = true
	if collision_right_arm != null:
		collision_right_arm.disabled = true

func _fit_box_collision_from_bounds(collision_shape: CollisionShape3D, bounds: AABB, padding: Vector3, min_size: Vector3, max_size: Vector3, lock_x: bool = false, lock_z: bool = false) -> void:
	if collision_shape == null or bounds.size == Vector3.ZERO:
		return
	var box_shape := collision_shape.shape as BoxShape3D
	if box_shape == null:
		return
	var expanded_size: Vector3 = bounds.size + padding
	if collision_shape == collision_torso:
		expanded_size.x *= 0.76
		expanded_size.z *= 0.42
	elif collision_shape == collision_left_arm or collision_shape == collision_right_arm:
		expanded_size.x *= 0.9
		expanded_size.z *= 0.54
	if min_size != Vector3.ZERO:
		expanded_size.x = maxf(expanded_size.x, min_size.x)
		expanded_size.y = maxf(expanded_size.y, min_size.y)
		expanded_size.z = maxf(expanded_size.z, min_size.z)
	if max_size != Vector3.ZERO:
		expanded_size.x = minf(expanded_size.x, max_size.x)
		expanded_size.y = minf(expanded_size.y, max_size.y)
		expanded_size.z = minf(expanded_size.z, max_size.z)
	box_shape.size = Vector3(
		maxf(expanded_size.x, 0.05),
		maxf(expanded_size.y, 0.05),
		maxf(expanded_size.z, 0.05)
	)
	var center: Vector3 = bounds.position + (bounds.size * 0.5)
	if lock_x:
		center.x = collision_shape.position.x
	if lock_z:
		center.z = collision_shape.position.z
	collision_shape.position = center

func _configure_collision_profile() -> void:
	if _is_preview_instance():
		_set_collision_enabled(false)
		return
	# The R6 part boxes mirror Roblox Humanoid collisions;
	# animated limbs cannot lift the character or become accidental footholds.
	# Queries both the world and player layer; interpolated remote avatars are
	# blocker-only (layer 2, mask 0), so they can be bumped into without running
	# their own collision response against stale client-side world positions.
	_set_collision_enabled(true)
	var controls_physics := _is_dedicated_server_runtime() or _is_local_authority_safe()
	collision_layer = PLAYER_COLLISION_LAYER
	if controls_physics:
		var world_mask := _get_world_collision_mask()
		collision_mask = world_mask | PLAYER_COLLISION_LAYER
	else:
		collision_mask = 0

func _set_collision_enabled(enabled: bool) -> void:
	collision_layer = PLAYER_COLLISION_LAYER if enabled else 0
	collision_mask = _get_player_and_world_collision_mask() if enabled else 0
	for collision_shape in [collision_humanoid_root_part, collision_left_leg, collision_right_leg, collision_torso, collision_head, collision_left_arm, collision_right_arm]:
		if collision_shape != null:
			var part_can_collide := bool(collision_shape.get_meta("humanoid_config_can_collide", false))
			collision_shape.disabled = not enabled or _is_preview_instance() or not part_can_collide

func _combine_mesh_bounds(mesh_nodes: Array) -> AABB:
	var merged_bounds := AABB()
	var has_bounds: bool = false
	for mesh_node in mesh_nodes:
		if not (mesh_node is MeshInstance3D):
			continue
		var mesh_bounds: AABB = _get_mesh_bounds_in_body_space(mesh_node as MeshInstance3D)
		if mesh_bounds.size == Vector3.ZERO:
			continue
		if not has_bounds:
			merged_bounds = mesh_bounds
			has_bounds = true
			continue
		for corner in _get_aabb_corners(mesh_bounds):
			merged_bounds = merged_bounds.expand(corner)
	return merged_bounds if has_bounds else AABB()

func _get_mesh_bounds_in_body_space(mesh_instance: MeshInstance3D) -> AABB:
	if mesh_instance == null or mesh_instance.mesh == null:
		return AABB()
	var bounds_points: Array[Vector3] = []
	for corner in _get_aabb_corners(mesh_instance.mesh.get_aabb()):
		bounds_points.append(to_local(mesh_instance.to_global(corner)))
	if bounds_points.is_empty():
		return AABB()
	var mesh_bounds := AABB(bounds_points[0], Vector3.ZERO)
	for i in range(1, bounds_points.size()):
		mesh_bounds = mesh_bounds.expand(bounds_points[i])
	return mesh_bounds

func _fit_ui_preview_visuals() -> void:
	var bounds := _get_visuals_bounds()
	if bounds.size == Vector3.ZERO:
		return

	var scale_factor := 1.0
	if bounds.size.y > 0.0:
		scale_factor = minf(scale_factor, UI_PREVIEW_TARGET_HEIGHT / bounds.size.y)
	if bounds.size.x > 0.0:
		scale_factor = minf(scale_factor, UI_PREVIEW_TARGET_WIDTH / bounds.size.x)
	if bounds.size.z > 0.0:
		scale_factor = minf(scale_factor, UI_PREVIEW_TARGET_DEPTH / bounds.size.z)

	visuals.scale = Vector3.ONE * scale_factor
	var bounds_center := bounds.position + (bounds.size * 0.5)
	visuals.position = Vector3(
		-bounds_center.x * scale_factor,
		UI_PREVIEW_CENTER_HEIGHT - (bounds_center.y * scale_factor),
		-bounds_center.z * scale_factor
	)

func _get_visuals_bounds() -> AABB:
	var points: Array[Vector3] = []
	_collect_mesh_bounds_points(visuals, points)
	if points.is_empty():
		return AABB()

	var bounds := AABB(points[0], Vector3.ZERO)
	for i in range(1, points.size()):
		bounds = bounds.expand(points[i])
	return bounds

func _collect_mesh_bounds_points(node: Node, points: Array[Vector3]) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh:
			var mesh_aabb := mesh_instance.mesh.get_aabb()
			for corner in _get_aabb_corners(mesh_aabb):
				points.append(visuals.to_local(mesh_instance.to_global(corner)))

	for child in node.get_children():
		_collect_mesh_bounds_points(child, points)

func _get_aabb_corners(aabb: AABB) -> Array[Vector3]:
	var min_point := aabb.position
	var max_point := aabb.position + aabb.size
	return [
		Vector3(min_point.x, min_point.y, min_point.z),
		Vector3(max_point.x, min_point.y, min_point.z),
		Vector3(min_point.x, max_point.y, min_point.z),
		Vector3(max_point.x, max_point.y, min_point.z),
		Vector3(min_point.x, min_point.y, max_point.z),
		Vector3(max_point.x, min_point.y, max_point.z),
		Vector3(min_point.x, max_point.y, max_point.z),
		Vector3(max_point.x, max_point.y, max_point.z),
	]

func _update_first_person_mode() -> void:
	var new_fp: bool = _camera_desired_spring_length < 0.5
	if new_fp != is_first_person:
		is_first_person = new_fp
		visuals.visible = not is_first_person
		if is_first_person:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED # Auto-capture in FPV
		else:
			if not is_shift_lock:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_update_local_camera_rig_render_phase(0.0)

# This function restores the expected cursor/camera control mode after host migration.
# We keep the same behavior as normal gameplay: visible cursor by default, captured only in FP/shift-lock.
func restore_mouse_mode_after_network_handover() -> void:
	if _is_preview_instance() or not _is_local_authority_safe():
		return
	refresh_camera_authority_mode()
	if is_first_person or is_shift_lock:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if crosshair:
			crosshair.visible = is_shift_lock
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if crosshair:
		crosshair.visible = false

func _configure_state_synchronizer() -> void:
	_configure_state_synchronizer_for(state_synchronizer)
	_configure_camera_visual_stability()
	_configure_collision_profile()

func refresh_camera_authority_mode() -> void:
	_configure_camera_visual_stability()
	if player_camera != null and not _is_preview_instance():
		player_camera.current = _is_local_authority_safe()
	_reset_local_camera_anchor(global_position)
	_update_local_camera_rig_render_phase(0.0)
	_reset_camera_rig_interpolation()

func assign_network_room(room_id: String) -> void:
	network_room_id = room_id.strip_edges()
	if state_synchronizer != null:
		state_synchronizer.update_visibility()
	var visibility := get_node_or_null("SpawnVisibility") as MultiplayerSynchronizer
	if visibility != null and visibility.is_inside_tree(): visibility.update_visibility()

func _on_room_summaries_updated(_summaries: Array) -> void:
	if state_synchronizer != null:
		state_synchronizer.update_visibility()
	var visibility := get_node_or_null("SpawnVisibility") as MultiplayerSynchronizer
	if visibility != null: visibility.update_visibility()

func _is_peer_visible_for_room(peer_id: int) -> bool:
	# AUDIT FIX CRITICAL-1: An empty room_id now hides the player from ALL peers
	# instead of making them visible to everyone. This closes the cross-room
	# data leakage vector during the race window between peer_connected and
	# room join confirmation.
	if network_room_id.is_empty():
		return false
	if NetworkManager == null or not NetworkManager.has_method("get_peer_room_id"):
		return false
	var peer_room: String = NetworkManager.get_peer_room_id(peer_id)
	if peer_room.is_empty():
		return false
	return peer_room == network_room_id

func _should_filter_visibility_by_room() -> bool:
	return multiplayer != null and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and is_multiplayer_authority() and not multiplayer.is_server()

func _is_state_peer_visible_for_room(peer_id: int) -> bool:
	# The server receives every owner's state; other observers need that avatar.
	return peer_id == 1 or _is_peer_visible_for_room(peer_id)

func _use_conservative_websocket_replication() -> bool:
	if NetworkManager == null or not NetworkManager.has_method("get_active_transport_label"):
		return false
	var transport_label: String = str(NetworkManager.get_active_transport_label()).to_lower()
	return transport_label.contains("websocket")

func _configure_state_synchronizer_for(synchronizer: MultiplayerSynchronizer) -> void:
	if synchronizer == null:
		return
	var conservative_websocket_replication: bool = _use_conservative_websocket_replication()
	var transform_mode: int = SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE if conservative_websocket_replication else SceneReplicationConfig.REPLICATION_MODE_ALWAYS
	var visual_rotation_mode: int = SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE if conservative_websocket_replication else SceneReplicationConfig.REPLICATION_MODE_ALWAYS
	var replication_config: SceneReplicationConfig = SceneReplicationConfig.new()
	replication_config.add_property(^":network_position")
	replication_config.property_set_spawn(^":network_position", true)
	replication_config.property_set_replication_mode(^":network_position", transform_mode)
	replication_config.add_property(^":network_rotation")
	replication_config.property_set_spawn(^":network_rotation", true)
	replication_config.property_set_replication_mode(^":network_rotation", transform_mode)
	replication_config.add_property(^":network_velocity")
	replication_config.property_set_spawn(^":network_velocity", true)
	replication_config.property_set_replication_mode(^":network_velocity", transform_mode)
	replication_config.add_property(^":network_visuals_y")
	replication_config.property_set_spawn(^":network_visuals_y", true)
	replication_config.property_set_replication_mode(^":network_visuals_y", visual_rotation_mode)
	replication_config.add_property(^":network_grounded")
	replication_config.property_set_spawn(^":network_grounded", true)
	replication_config.property_set_replication_mode(^":network_grounded", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":network_character_state")
	replication_config.property_set_spawn(^":network_character_state", true)
	replication_config.property_set_replication_mode(^":network_character_state", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	replication_config.add_property(^":current_health")
	replication_config.property_set_spawn(^":current_health", true)
	replication_config.property_set_replication_mode(^":current_health", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	
	if not conservative_websocket_replication:
		for prop in [":animation_cycle", ":animation_weight"]:
			replication_config.add_property(NodePath(prop))
			replication_config.property_set_spawn(NodePath(prop), true)
			replication_config.property_set_replication_mode(NodePath(prop), SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		
	replication_config.add_property(^":animation_airborne")
	replication_config.property_set_spawn(^":animation_airborne", true)
	replication_config.property_set_replication_mode(^":animation_airborne", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	
	replication_config.add_property(^":display_name")
	replication_config.property_set_spawn(^":display_name", true)
	replication_config.property_set_replication_mode(^":display_name", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	
	for prop in [":head_color", ":torso_color", ":left_arm_color", ":right_arm_color", ":left_leg_color", ":right_leg_color"]:
		replication_config.add_property(NodePath(prop))
		replication_config.property_set_spawn(NodePath(prop), true)
		replication_config.property_set_replication_mode(NodePath(prop), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)

	for prop in [":face_texture_path", ":chest_badge_texture_path", ":shirt_texture_path", ":pants_texture_path"]:
		replication_config.add_property(NodePath(prop))
		replication_config.property_set_spawn(NodePath(prop), true)
		replication_config.property_set_replication_mode(NodePath(prop), SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	
	synchronizer.root_path = NodePath("..")
	if conservative_websocket_replication:
		var websocket_interval: float = 1.0 / WEBSOCKET_DELTA_SYNC_HZ
		synchronizer.delta_interval = websocket_interval
		synchronizer.replication_interval = websocket_interval
	else:
		synchronizer.delta_interval = 0.0
		synchronizer.replication_interval = 1.0 / DEFAULT_ALWAYS_SYNC_HZ
	synchronizer.replication_config = replication_config
	var filter_visibility_by_room: bool = _should_filter_visibility_by_room()
	synchronizer.public_visibility = true
	if filter_visibility_by_room:
		if not _room_visibility_filter_registered:
			synchronizer.add_visibility_filter(_is_state_peer_visible_for_room)
			_room_visibility_filter_registered = true
	else:
		if _room_visibility_filter_registered:
			synchronizer.remove_visibility_filter(_is_state_peer_visible_for_room)
			_room_visibility_filter_registered = false
	synchronizer.update_visibility()
	preload("res://addons/roblox_runtime/roblox_avatar_replication.gd").configure_spawn_visibility(self)

func _ensure_chat_bubble_nodes() -> void:
	if _chat_bubble_back == null:
		var existing_back := visuals.get_node_or_null("ChatBubbleBack") as MeshInstance3D
		if existing_back:
			_chat_bubble_back = existing_back
		else:
			_chat_bubble_back = MeshInstance3D.new()
			_chat_bubble_back.name = "ChatBubbleBack"
			_chat_bubble_back.mesh = _make_chat_bubble_mesh(Vector2(2.4, 0.58))
			_chat_bubble_back.position = Vector3(0.0, 7.0, -0.015)
			var back_mat := StandardMaterial3D.new()
			back_mat.albedo_color = Color(1, 1, 1, 0.94)
			back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			back_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			back_mat.no_depth_test = false
			back_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_chat_bubble_back.set_surface_override_material(0, back_mat)
			_chat_bubble_back.visible = false
			visuals.add_child(_chat_bubble_back)
	if _chat_bubble_back != null:
		var back_mat := _chat_bubble_back.get_surface_override_material(0) as StandardMaterial3D
		if back_mat == null:
			back_mat = StandardMaterial3D.new()
			_chat_bubble_back.set_surface_override_material(0, back_mat)
		back_mat.albedo_color = Color(1, 1, 1, 0.97)
		back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		back_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		back_mat.no_depth_test = false
		back_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		back_mat.disable_receive_shadows = true
		back_mat.render_priority = 8
	if _chat_bubble_label == null:
		var existing_label := visuals.get_node_or_null("ChatBubble") as Label3D
		if existing_label:
			_chat_bubble_label = existing_label
		else:
			_chat_bubble_label = Label3D.new()
			_chat_bubble_label.name = "ChatBubble"
			_chat_bubble_label.font_size = 66
			_chat_bubble_label.outline_size = 0
			_chat_bubble_label.modulate = Color(0.02, 0.02, 0.02, 1)
			_chat_bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_chat_bubble_label.pixel_size = 0.0098
			_chat_bubble_label.position = Vector3(0.0, 7.0, 0.0)
			_chat_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_chat_bubble_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_chat_bubble_label.set("no_depth_test", false)
			_chat_bubble_label.set("shaded", false)
			_chat_bubble_label.visible = false
			visuals.add_child(_chat_bubble_label)
	if _chat_bubble_label != null:
		_chat_bubble_label.font_size = 66
		_chat_bubble_label.outline_size = 0
		_chat_bubble_label.modulate = Color(0.02, 0.02, 0.02, 1)
		_chat_bubble_label.outline_modulate = Color(1, 1, 1, 1)
		_chat_bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_chat_bubble_label.pixel_size = 0.0098
		_chat_bubble_label.position = Vector3(0.0, 7.0, 0.012)
		_chat_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_chat_bubble_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_chat_bubble_label.set("no_depth_test", false)
		_chat_bubble_label.set("shaded", false)
		_chat_bubble_label.set("render_priority", 9)
		_chat_bubble_label.set("fixed_size", false)

	if _chat_bubble_timer == null:
		var existing_timer := get_node_or_null("ChatBubbleTimer") as Timer
		if existing_timer:
			_chat_bubble_timer = existing_timer
		else:
			_chat_bubble_timer = Timer.new()
			_chat_bubble_timer.name = "ChatBubbleTimer"
			_chat_bubble_timer.one_shot = true
			add_child(_chat_bubble_timer)
		if not _chat_bubble_timer.timeout.is_connected(_hide_chat_bubble):
			_chat_bubble_timer.timeout.connect(_hide_chat_bubble)

func _hide_chat_bubble() -> void:
	_chat_bubble_message = ""
	_chat_bubble_full_mesh = null
	_chat_bubble_mode = -1
	if _chat_bubble_back:
		_chat_bubble_back.visible = false
	if _chat_bubble_label:
		_chat_bubble_label.visible = false
		_chat_bubble_label.text = ""

func _make_chat_bubble_mesh(size: Vector2) -> ArrayMesh:
	var width: float = maxf(size.x, 0.6)
	var height: float = maxf(size.y, 0.32)
	var radius: float = minf(0.22, minf(width, height) * 0.45)
	var half_w: float = width * 0.5
	var half_h: float = height * 0.5
	var segments: int = 5
	var points: PackedVector2Array = PackedVector2Array()
	_append_rounded_rect_arc(points, Vector2(half_w - radius, half_h - radius), radius, 0.0, PI * 0.5, segments)
	_append_rounded_rect_arc(points, Vector2(-half_w + radius, half_h - radius), radius, PI * 0.5, PI, segments)
	_append_rounded_rect_arc(points, Vector2(-half_w + radius, -half_h + radius), radius, PI, PI * 1.5, segments)
	_append_rounded_rect_arc(points, Vector2(half_w - radius, -half_h + radius), radius, PI * 1.5, TAU, segments)

	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var center := Vector3.ZERO
	for i in range(points.size()):
		var next_i: int = (i + 1) % points.size()
		vertices.append(center)
		vertices.append(Vector3(points[i].x, points[i].y, 0.0))
		vertices.append(Vector3(points[next_i].x, points[next_i].y, 0.0))
		normals.append(Vector3.FORWARD)
		normals.append(Vector3.FORWARD)
		normals.append(Vector3.FORWARD)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _append_rounded_rect_arc(points: PackedVector2Array, center: Vector2, radius: float, start_angle: float, end_angle: float, segments: int) -> void:
	for i in range(segments + 1):
		var t: float = float(i) / float(maxi(segments, 1))
		var angle: float = lerpf(start_angle, end_angle, t)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)

func _wrap_chat_bubble_text(message: String, max_line_chars: int = 18, max_lines: int = 3) -> PackedStringArray:
	var words: PackedStringArray = message.strip_edges().split(" ", false)
	var lines: PackedStringArray = PackedStringArray()
	var current_line: String = ""
	for word in words:
		var clean_word: String = word.strip_edges()
		if clean_word.is_empty():
			continue
		while clean_word.length() > max_line_chars:
			var chunk: String = clean_word.substr(0, max_line_chars)
			clean_word = clean_word.substr(max_line_chars)
			if not current_line.is_empty():
				lines.append(current_line)
				current_line = ""
			lines.append(chunk)
			if lines.size() >= max_lines:
				break
		if lines.size() >= max_lines:
			break
		var candidate: String = clean_word if current_line.is_empty() else "%s %s" % [current_line, clean_word]
		if candidate.length() <= max_line_chars:
			current_line = candidate
		else:
			if not current_line.is_empty():
				lines.append(current_line)
			current_line = clean_word
			if lines.size() >= max_lines:
				break
	if lines.size() < max_lines and not current_line.is_empty():
		lines.append(current_line)
	if lines.is_empty():
		lines.append(message.left(max_line_chars))
	if lines.size() > max_lines:
		lines.resize(max_lines)
	return lines

func _longest_chat_line_length(lines: PackedStringArray) -> int:
	var longest: int = 1
	for line in lines:
		longest = maxi(longest, line.length())
	return longest

func _join_chat_lines(lines: PackedStringArray) -> String:
	var result: String = ""
	for i in range(lines.size()):
		if i > 0:
			result += "\n"
		result += lines[i]
	return result

func _make_flat_material(albedo_color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = albedo_color
	material.roughness = 1.0
	# FIX Issue-3c: Explicit shading mode prevents black rendering on meshes
	# with incomplete or missing normals.
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return material

func _load_audio_stream_from_path(path: String) -> AudioStream:
	return AudioFileLoader.load_stream(path)

func _resolve_existing_file_path(path: String) -> String:
	if path.is_empty():
		return ""
	var global_path := ProjectSettings.globalize_path(path)
	var candidate_paths: Array[String] = []
	if global_path != path:
		candidate_paths.append(global_path)
	candidate_paths.append(path)
	for candidate in candidate_paths:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""

func _configure_physics_motion() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	safe_margin = _world_units(HUMANOID_CONFIG.float_value("Motion.SafeMargin"))
	floor_snap_length = 0.0
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_block_on_wall = true
	floor_max_angle = deg_to_rad(HUMANOID_CONFIG.float_value("MaxSlopeAngle"))
	wall_min_slide_angle = deg_to_rad(14.0)
	slide_on_ceiling = true
	max_slides = 14

func _configure_camera_visual_stability() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	if visuals != null:
		visuals.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	if camera_pivot != null:
		camera_pivot.top_level = false
		camera_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_update_local_camera_rig_render_phase(0.0)
	if spring_arm != null:
		spring_arm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		spring_arm.collision_mask = 0
	if player_camera != null:
		player_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		player_camera.near = 0.14
		player_camera.far = 420.0

func _reset_all_physics_interpolation() -> void:
	_reset_local_camera_anchor(global_position)
	reset_physics_interpolation()
	_reset_camera_rig_interpolation()
	if visuals != null:
		visuals.reset_physics_interpolation()

func _reset_camera_rig_interpolation() -> void:
	if camera_pivot != null:
		camera_pivot.reset_physics_interpolation()
	if spring_arm != null:
		spring_arm.reset_physics_interpolation()
	if player_camera != null and Engine.is_in_physics_frame():
		player_camera.reset_physics_interpolation()

func _world_units(value: float) -> float:
	return value * world_stud_scale

func _get_world_collision_mask() -> int:
	var mask := WORLD_COLLISION_MASK
	if _is_studio_playtest_instance():
		mask = maxi(1, int(get_meta("bobux_world_collision_mask", WORLD_COLLISION_MASK))) | 1 | 32
	var world := instance_from_id(int(get_meta("bobux_workspace_instance_id", 0))) as Node
	if world == null: world = preload("res://addons/roblox_runtime/roblox_collision_groups.gd").find_world(self)
	return preload("res://addons/roblox_runtime/roblox_collision_groups.gd").character_mask(self, world, mask)


func refresh_roblox_collision_mask() -> void:
	if collision_mask != 0:
		collision_mask = _get_player_and_world_collision_mask()

func _get_player_and_world_collision_mask() -> int:
	return _get_world_collision_mask() | PLAYER_COLLISION_LAYER

func _get_current_gravity() -> float:
	# One ballistic arc; releasing Space must not change the weight of the body.
	# Public Workspace.Gravity is measured in studs/sВІ. Never mutate the
	# shared config resource: simultaneous maps can have different gravity.
	var requested_id := int(get_meta("bobux_workspace_instance_id", 0))
	var workspace: Variant = _gravity_workspace.get_ref() if _gravity_workspace != null else null
	if not is_instance_valid(workspace) or requested_id != _gravity_workspace_id:
		workspace = instance_from_id(requested_id) if requested_id > 0 else null
		if not is_instance_valid(workspace):
			var cursor: Node = get_parent()
			while cursor != null:
				if str(cursor.get_meta("roblox_class", "")) == "Workspace":
					workspace = cursor
					break
				cursor = cursor.get_parent()
		_gravity_workspace = weakref(workspace) if is_instance_valid(workspace) else null
		_gravity_workspace_id = requested_id
	if is_instance_valid(workspace):
		var properties: Dictionary = workspace.get_meta("roblox_properties", {})
		var configured: Variant = workspace.get_meta("Gravity", properties.get("Gravity", HUMANOID_CONFIG.value("Gravity")))
		if (configured is float or configured is int) and is_finite(float(configured)) and float(configured) >= 0.0:
			gravity_force = _world_units(float(configured))
			return gravity_force
	gravity_force = _world_units(HUMANOID_CONFIG.float_value("Gravity"))
	return gravity_force

# --- Chat Bubbles ---
# AUDIT FIX VULN-2: Chat bubbles are now server-relayed. Clients call
# request_chat_bubble() which the server validates (rate-limit + length cap)
# before broadcasting via the authoritative _show_chat_bubble_authoritative().

func request_chat_bubble_local(text: String) -> void:
	var clean_text := text.strip_edges()
	if clean_text.is_empty():
		return
	if clean_text.length() > CHAT_BUBBLE_MAX_LENGTH:
		clean_text = clean_text.left(CHAT_BUBBLE_MAX_LENGTH)
	var now_msec := Time.get_ticks_msec()
	if now_msec - _last_chat_bubble_msec < CHAT_BUBBLE_RATE_LIMIT_MS:
		return
	_last_chat_bubble_msec = now_msec
	var scene_root: Node = get_tree().current_scene if get_tree() != null else null
	if scene_root != null and scene_root.has_method("_relay_chat_bubble_to_server"):
		scene_root.call("_relay_chat_bubble_to_server", get_multiplayer_authority(), clean_text)
	else:
		_display_chat_bubble(clean_text)

@rpc("any_peer", "call_local", "reliable")
func show_chat_bubble(text: String) -> void:
	# Security note: This RPC must remain "any_peer" because the dedicated
	# server (peer 1) calls it on player nodes whose authority is the owning
	# peer. Content validation and rate-limiting are enforced server-side in
	# _process_chat_bubble_on_server() before this RPC is ever invoked.
	_display_chat_bubble(text)

func _display_chat_bubble(text: String) -> void:
	var clean_text := text.strip_edges()
	if clean_text.is_empty():
		return
	if clean_text.length() > CHAT_BUBBLE_MAX_LENGTH:
		clean_text = clean_text.left(CHAT_BUBBLE_MAX_LENGTH)
	_ensure_chat_bubble_nodes()
	var wrapped_lines: PackedStringArray = _wrap_chat_bubble_text(clean_text)
	var display_text: String = _join_chat_lines(wrapped_lines)
	var settings := RobloxBubbleChat.for_character(self)
	_chat_bubble_message = display_text
	_chat_bubble_mode = -1
	if not settings.is_empty():
		var fonts = preload("res://addons/roblox_runtime/roblox_font_face.gd")
		_chat_bubble_label.font = fonts.system_font(fonts.record_from_properties(settings))
		_chat_bubble_label.font_size = roundi(66.0 * float(settings.TextSize) / 16.0)
		_chat_bubble_label.modulate = settings.TextColor3
	if _chat_bubble_back != null:
		var longest_line: int = _longest_chat_line_length(wrapped_lines)
		var line_count: int = wrapped_lines.size()
		var text_width := clampf(float(longest_line) * 0.34 + 1.34, 2.15, 6.6)
		var text_height := clampf(1.04 + float(line_count - 1) * 0.68, 1.04, 2.42)
		_chat_bubble_full_mesh = _make_chat_bubble_mesh(Vector2(text_width, text_height))
		if not settings.is_empty():
			var material := _chat_bubble_back.get_surface_override_material(0) as StandardMaterial3D
			var background: Color = settings.BackgroundColor3
			background.a = 1.0 - float(settings.BackgroundTransparency)
			material.albedo_color = background
	_update_chat_bubble_distance(settings)
	_chat_bubble_timer.start(float(settings.get("BubbleDuration", 9.0)))


func _update_chat_bubble_distance(settings: Dictionary) -> void:
	var mode := 2
	if not settings.is_empty():
		var view_camera := get_viewport().get_camera_3d()
		if view_camera != null:
			var distance := view_camera.global_position.distance_to(_chat_bubble_label.global_position)
			if distance > _world_units(float(settings.MaxDistance)):
				mode = 0
			elif distance > _world_units(float(settings.MinimizeDistance)):
				mode = 1
	if mode == _chat_bubble_mode: return
	_chat_bubble_mode = mode
	_chat_bubble_label.visible = mode != 0
	if mode != 0:
		_chat_bubble_label.text = "…" if mode == 1 else _chat_bubble_message
	if _chat_bubble_back != null:
		_chat_bubble_back.visible = mode != 0
		if mode == 1:
			if _chat_bubble_small_mesh == null:
				_chat_bubble_small_mesh = _make_chat_bubble_mesh(Vector2(1.7, 1.04))
			_chat_bubble_back.mesh = _chat_bubble_small_mesh
		elif mode == 2:
			_chat_bubble_back.mesh = _chat_bubble_full_mesh
