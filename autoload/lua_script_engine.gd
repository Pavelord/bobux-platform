extends Node

# LuaScriptEngine.gd - Autoload for in-game Lua scripting

const RobloxDataModelClass = preload("res://addons/roblox_studio/roblox_data_model.gd")
const ManifestBxms = preload("res://addons/rbxl_importer/bxms_map_preflight.gd")
const DeferredPartProperties = preload("res://addons/roblox_runtime/roblox_deferred_properties.gd")
const RobloxCylinder = preload("res://addons/roblox_runtime/roblox_cylinder.gd")
const PublishedPartPhysics = preload("res://addons/roblox_runtime/roblox_part_physics.gd")
const RobloxSoundRuntime = preload("res://addons/roblox_runtime/roblox_sound_runtime.gd")
const RobloxTweenEasing = preload("res://addons/roblox_runtime/roblox_tween_easing.gd")
const RobloxAttributePolicy = preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const RobloxHttpSerialization = preload("res://addons/roblox_runtime/roblox_http_serialization.gd")
const RobloxRoomTicket = preload("res://addons/roblox_runtime/roblox_room_ticket.gd")
const RobloxSpatialQuery = preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const RobloxShapeQueries = preload("res://addons/roblox_runtime/roblox_shape_queries.gd")
const RobloxCollisionGroups = preload("res://addons/roblox_runtime/roblox_collision_groups.gd")
const RobloxNoCollision = preload("res://addons/roblox_runtime/roblox_no_collision_constraint.gd")
const RobloxSurfaceAppearance = preload("res://addons/roblox_runtime/roblox_surface_appearance.gd")
const RobloxContentProvider = preload("res://addons/roblox_runtime/roblox_content_provider.gd")
const RobloxCollectionIndex = preload("res://addons/roblox_runtime/roblox_collection_index.gd")
const RobloxDateTime = preload("res://addons/roblox_runtime/roblox_datetime.gd")
const RobloxServerClock = preload("res://addons/roblox_runtime/roblox_server_clock.gd")
const RobloxDataStoreRuntime = preload("res://addons/roblox_runtime/persistence/datastore_luau.gd")
const LuauSourceDiagnostics = preload("res://addons/roblox_runtime/luau_source_diagnostics.gd")
const TELEPORT_DATA_META := &"_bobux_teleport_data"
const PREVIEW_GROUP_META := &"_bobux_preview_group_request"
const CLIENT_LOAD_META := &"_bobux_initial_client_load"
const DEFAULT_LOADING_REMOVED_META := &"_bobux_default_loading_removed"
const TOPBAR_TRANSPARENCY_META := &"_bobux_legacy_topbar_transparency"
const SERVER_CLOSING_META := &"_bobux_server_closing"
const CLOSE_REASON_DEVELOPER_SHUTDOWN := 2
const CLOSE_REASON_SERVER_EMPTY := 4
const SERVER_CLOSE_TIMEOUT_MSEC := 30000
const MESSAGE_OUTPUT := 0
const MESSAGE_WARNING := 2
const MESSAGE_ERROR := 3
const RobloxVelocityMover = preload("res://addons/roblox_runtime/roblox_velocity_mover.gd")
const RobloxHingeConstraint = preload("res://addons/roblox_runtime/roblox_hinge_constraint.gd")
const InlineStaticShape = preload("res://addons/roblox_runtime/roblox_inline_static_shape.gd")
const RobloxInputBridge = preload("res://addons/roblox_studio/roblox_input_bridge.gd")
const RobloxUserInputState := preload("res://addons/roblox_runtime/roblox_user_input_state.gd")
const RobloxTextBoxInput = preload("res://addons/roblox_runtime/roblox_textbox_input.gd")
const RobloxContextActions = preload("res://addons/roblox_runtime/roblox_context_actions.gd")
const RobloxNumericEnums = preload("res://addons/roblox_runtime/enums/roblox_numeric_enums.gd")
const RobloxFontFace = preload("res://addons/roblox_runtime/roblox_font_face.gd")
const RobloxTextMetrics := preload("res://addons/roblox_runtime/roblox_text_metrics.gd")
const RobloxPlayerDirectory := preload("res://addons/roblox_runtime/roblox_player_directory.gd")
const RobloxPathfinding := preload("res://addons/roblox_runtime/roblox_pathfinding.gd")
const RobloxLocalization := preload("res://addons/roblox_runtime/roblox_localization.gd")
const RobloxBubbleChat = preload("res://addons/roblox_runtime/roblox_bubble_chat.gd")
const RobloxGuiInsets = preload("res://addons/roblox_runtime/roblox_gui_insets.gd")
const RobloxGuiRuntimeClass = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const RobloxGuiValues = preload("res://addons/roblox_runtime/roblox_gui_values.gd")
const RobloxEnumRegistry = preload("res://addons/roblox_runtime/enums/roblox_enum_registry.gd")
const RobloxEnumVmBoundary = preload("res://addons/roblox_runtime/enums/roblox_enum_vm_boundary.gd")
const CharacterFrameModule = preload("res://scripts/player/humanoid/character_frame.gd")
const RobloxInstanceTree = preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const RobloxClassCatalog = preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const RobloxCameraProjection = preload("res://addons/roblox_runtime/roblox_camera_projection.gd")
const RobloxPerspectiveFov = preload("res://addons/roblox_runtime/roblox_perspective_fov.gd")
const RobloxAnimationClip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const RobloxAnimatorRuntime = preload("res://addons/roblox_runtime/roblox_animator_runtime.gd")
const RobloxJointRuntime = preload("res://addons/roblox_runtime/roblox_joint_runtime.gd")
const RobloxAvatarThumbnail = preload("res://addons/roblox_runtime/roblox_avatar_thumbnail.gd")
const RobloxRenderBatches = preload("res://addons/roblox_runtime/roblox_render_batches.gd")
signal script_message(context: Node, message: String, is_error: bool)
signal detailed_script_message(context: Node, message: String, message_type: int, is_server: bool)
signal default_loading_screen_removed(workspace: Node)
signal player_gui_topbar_changed(workspace: Node)

var _lua: Variant = null
var is_active: bool = false
var _last_property_setter_calls: int = 0
var _last_property_setter_target_type: String = ""
var _last_property_setter_target_class: String = ""
var _last_property_setter_has_set_property: bool = false
var _script_runtimes: Dictionary = {}
var _retained_lua_states: Dictionary = {}
var _shared_lua_realms: Dictionary = {}
var _pending_render_clones: Array[int] = []
const SHARED_LUA_BINDINGS := ["_G", "shared", "debug", "__bobux_realm_modules", "__bobux_realm_waits", "__bobux_realm_dispatch"]
const SHARED_DISPATCH_SETUP := """
if __bobux_realm_dispatch then
    __bobux_realm_dispatch[__bobux_context_id()] = {
        assignment = __bobux_callback_assignment,
        wrap = __bobux_wrap_invocation,
        drag = __bobux_drag_api,
        action = __bobux_action_api,
        runtime_services = __bobux_runtime_services,
        collision_groups = __bobux_collision_group_api,
        game_services = game,
        wait = task.wait,
        spawn = task.spawn,
        __bobux_connect = __bobux_local_connect,
        __bobux_once = __bobux_local_once,
        __bobux_signal_wait = __bobux_local_signal_wait,
        __bobux_fire = __bobux_fire,
        __bobux_fire_server = __bobux_fire_server,
        __bobux_fire_client = __bobux_fire_client,
        __bobux_fire_all_clients = __bobux_fire_all_clients,
        __bobux_invoke = __bobux_invoke,
        __bobux_invoke_server = __bobux_invoke_server,
        __bobux_invoke_client = __bobux_invoke_client,
    }
    __bobux_realm_dispatch, __bobux_context_id, __bobux_drag_api, __bobux_action_api = nil, nil, nil, nil
    __bobux_runtime_services, __bobux_collision_group_api = nil, nil
end
"""
const SHARED_MODULE_ENTRY := """
local source = __bobux_module_body
__bobux_module_body = nil
local record = __bobux_modules[script]
record.owner = coroutine.running()
local body, compile_error = load(source)
if body == nil then
    __bobux_fail_module(record, record.name, compile_error)
else
    __bobux_run_module(record, body)
end
"""
var _module_cache: Dictionary = {}
var _module_loading: Dictionary = {}
var _persistence_worlds: Dictionary = {}
var _server_close_hooks: Dictionary = {}
var _close_runtime_worlds: Dictionary = {}
var _next_close_hook := 0
var _module_cycle_warnings: Dictionary = {}
var _pending_script_starts: Array[Dictionary] = []
var _source_preparation_thread: Thread
var _prepared_source_cache: Dictionary = {}
var _prepared_source_cache_bytes := 0
const PREPARED_SOURCE_CACHE_LIMIT_BYTES := 8 * 1024 * 1024
var _stopped_lua_state_quarantine: Array = []
var _stopped_state_cleanup_jobs: Array[Dictionary] = []
var _next_script_runtime_id: int = 1
var _scripts_paused: bool = false
var _run_service_heartbeat: Variant = null
var _run_service_stepped: Variant = null
var _run_service_render_stepped: Variant = null
var _scheduler_cursor: int = 0
var _runtime_started_total: int = 0
var _runtime_completed_total: int = 0
var _runtime_failed_total: int = 0
var _runtime_last_errors: Array[String] = []
var _delivering_log_events: Dictionary = {}
var _runtime_resume_started_usec: Dictionary = {}
var _runtime_resume_started_vm_cpu_usec: Dictionary = {}
var _runtime_native_spans: Dictionary = {}
var _runtime_budget_exceeded: Dictionary = {}
var _service_nodes_cache: Dictionary = {}
var _task_runtime_ids: Dictionary = {}
var _function_callback_targets:Dictionary={}
var _context_action_owners: Dictionary = {}
var _bound_render_steps: Array[Dictionary] = []
var _task_scheduler_cursor: int = 0
var _runtime_tweens: Array = []
var _profile_native_enabled := false
var _profile_runtime_spans_enabled := false
var _perf_aggregate_enabled := false
var _perf_latest := {"cleanup_clone_us":0,"tasks_us":0,"events_us":0,"resumes_us":0,"resumed":0}
var _native_access_profile: Dictionary = {}
var _script_scope_profile: Dictionary = {}

const MAX_SCRIPT_PROFILE_LABELS := 512
const SCRIPT_MEMORY_LIMIT_BYTES := 32 * 1024 * 1024
const IMPORTED_SHARED_VM_SCRIPT_COUNT := 128
const IMPORTED_SHARED_VM_META := &"_bobux_imported_shared_lua_vm"
const DEFER_LOCAL_PLAYER_META := &"_bobux_defer_local_player_until_spawn"
const MAX_CONCURRENT_SCRIPTS := 2048
const MAX_SCRIPT_SOURCE_BYTES := 2 * 1024 * 1024
const SCRIPT_RESUME_BUDGET_PER_FRAME := 8
const SCRIPT_RESUME_TIME_BUDGET_USEC := 3000
# Creating a Lua state and binding the Roblox compatibility library is one
# indivisible operation. On large imported places two starts in one frame can
# exceed 120 ms even though the time budget is checked between starts.
const SCRIPT_COMPILE_BUDGET_PER_FRAME := 8
const SCRIPT_COMPILE_TIME_BUDGET_USEC := 4000
const SCRIPT_SOURCE_LOOKAHEAD := 24
const SCRIPT_SOURCE_BATCH_BYTES := 512 * 1024
const SCRIPT_INSTRUCTION_HOOK_INTERVAL := 2500
# A hard runaway watchdog is separate from the small shared frame budget.
# Native Instance traversal/resource creation can legitimately exceed 4.5 ms.
const SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC := 50000
# Native Luau can pause a stack between instructions without changing script
# source. Finite Instance walks span frames; a loop that never yields still has
# a cumulative limit, so repeated scheduler pauses cannot bypass the watchdog.
const SCRIPT_UNYIELDED_TIME_LIMIT_USEC := 500000
const SCRIPT_EVENT_CALLBACK_BUDGET_PER_FRAME := 8
const SCRIPT_EVENT_TIME_BUDGET_USEC := 1500
# LuaAPI values are state-bound. Deeply nesting separate Lua states through
# require() can overflow/crash the native extension before its instruction hook
# gets control back. Until modules execute inside their caller's Lua state, only
# one state-bound module may be active; nested graphs fail closed instead of
# taking down Studio or the game client.
const MAX_MODULE_REQUIRE_DEPTH := 1
const LUA_HOOK_MASK_COUNT := 8

class BobuxEvent extends RefCounted:
	var connections: Array = []
	var _budget_cursor: int = 0
	var _on_listener_change: Callable
	func __eq(_lua: Variant, other: Variant) -> bool:
		return is_same(self, other)
	func Connect(callback_or_self: Variant, callback: Variant = null) -> Variant:
		if callback == null and not (callback_or_self is BobuxEvent):
			callback = callback_or_self
		var connection := BobuxConnection.new()
		connection.event_ref = weakref(self)
		connection.callback = callback
		connection.Connected = callback != null
		if connection.Connected:
			connections.append(connection)
			if connections.size() == 1 and _on_listener_change.is_valid(): _on_listener_change.call_deferred()
		return connection
	func Once(callback_or_self: Variant, callback: Variant = null) -> Variant:
		if callback == null and not (callback_or_self is BobuxEvent):
			callback = callback_or_self
		var connection: BobuxConnection = Connect(callback)
		connection.once = true
		return connection
	func Disconnect(_self_arg: Variant = null) -> void:
		for connection in connections:
			if connection is BobuxConnection:
				connection.Connected = false
				connection.callback = null
				connection.event_ref = null
		connections.clear()
		if _on_listener_change.is_valid(): _on_listener_change.call_deferred()
	func Wait(_self_arg: Variant = null) -> Variant:
		return null
	func Fire(arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> void:
		var args := []
		if arg1 != null: args.append(arg1)
		if arg2 != null: args.append(arg2)
		if arg3 != null: args.append(arg3)
		FireArgs(args)

	func FireArgs(args: Array) -> void:
		for connection in connections.duplicate():
			_invoke_connection(connection, args)

	func fire_profiled(label: String, args: Array) -> void:
		for connection in connections.duplicate():
			var started := Time.get_ticks_usec()
			_invoke_connection(connection, args)
			var elapsed := Time.get_ticks_usec() - started
			if elapsed >= 5000:
				print("[frame-callback] signal=", label, " source=", connection.profile_label, " usec=", elapsed)

	func FireBudgeted(max_callbacks: int, deadline_usec: int, arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> int:
		var snapshot := connections.duplicate()
		if snapshot.is_empty() or max_callbacks <= 0:
			_budget_cursor = 0
			return 0
		var args := []
		if arg1 != null: args.append(arg1)
		if arg2 != null: args.append(arg2)
		if arg3 != null: args.append(arg3)
		var start_index := _budget_cursor % snapshot.size()
		var inspected := 0
		var invoked := 0
		while inspected < snapshot.size() and invoked < max_callbacks:
			var connection: Variant = snapshot[(start_index + inspected) % snapshot.size()]
			inspected += 1
			_invoke_connection(connection, args)
			invoked += 1
			if Time.get_ticks_usec() >= deadline_usec:
				break
		_budget_cursor = (start_index + inspected) % maxi(snapshot.size(), 1)
		return invoked

	func _invoke_connection(connection: Variant, args: Array) -> void:
		if connection is BobuxConnection:
			if not connection.Connected:
				return
			if connection.script_owner != null:
				var script_node: Variant = connection.script_owner.get_ref()
				# The running callback may have just disabled its own Script.
				# Skip its other callbacks before deferred VM cleanup executes.
				if not is_instance_valid(script_node) or bool(script_node.get_meta("disabled", false)):
					return
			var callback: Variant = connection.callback
			if callback is Callable and not callback.is_valid():
				connection.Disconnect()
				return
			if connection.once:
				connection.Disconnect()
			_invoke_connection(callback, args)
			return
		if connection is Callable:
			var callable := connection as Callable
			# LuaAPI's callable mode follows Godot's Callable contract. callv
			# expands this array into Lua parameters; call(args) would pass the
			# whole Array as arg1 and make Roblox values such as hit.Parent nil.
			var callback_result: Variant = callable.callv(args)
			if callback_result != null and callback_result is Object and (callback_result as Object).has_method("has_error") and bool((callback_result as Object).call("has_error")):
				push_warning("[LuaScriptEngine] Event callback failed: %s" % str((callback_result as Object).call("get_error")))
		elif connection is Object and (connection as Object).has_method("call"):
			(connection as Object).call("call", args)


class BobuxConnection extends RefCounted:
	var lua_metatable: Variant = null
	var Connected: bool = false
	var callback: Variant = null
	var event_ref: WeakRef = null
	var script_owner: WeakRef
	var once: bool = false
	var profile_label: String = ""
	func __index(_lua: Variant, key: Variant) -> Variant:
		match str(key):
			"Connected":
				return Connected
			"Disconnect":
				return Callable(self, "Disconnect")
			"__bobux_attribute_kind":
				return "RBXScriptConnection"
		return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("%s is not a valid member of RBXScriptConnection" % str(key))
	func __newindex(_lua: Variant, key: Variant, _value: Variant) -> Variant:
		return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Cannot assign RBXScriptConnection.%s" % str(key))
	func Disconnect(_self_arg: Variant = null) -> void:
		Connected = false
		var event: Variant = event_ref.get_ref() if event_ref != null else null
		if event != null:
			event.connections.erase(self)
			if event.connections.is_empty() and event._on_listener_change.is_valid(): event._on_listener_change.call_deferred()
		event_ref = null
		callback = null

class BobuxScriptConnections extends RefCounted:
	var _references: Array[WeakRef] = []
	var _next_prune := 64
	var script_owner: WeakRef

	func track(connection: Variant) -> Variant:
		if connection is BobuxConnection:
			connection.script_owner = script_owner
			if _references.size() >= _next_prune:
				var live: Array[WeakRef] = []
				for reference in _references:
					var current: Variant = reference.get_ref()
					if is_instance_valid(current) and current.Connected:
						live.append(reference)
				_references = live
				_next_prune = maxi(64, live.size() * 2)
			_references.append(weakref(connection))
		return connection

	func disconnect_all() -> void:
		for reference in _references:
			var connection: Variant = reference.get_ref()
			if is_instance_valid(connection):
				connection.Disconnect()
		_references.clear()

class BobuxTween extends RefCounted:
	var Completed := BobuxEvent.new()
	var PlaybackState: int = 0
	var engine: Node
	var target: BobuxInstance
	var info: Dictionary
	var goals: Dictionary
	var animation: Tween

	func Play(_self_arg: Variant = null) -> void:
		if animation != null and animation.is_valid() and PlaybackState == 3:
			animation.play()
			PlaybackState = 2
			_cancel_overlaps()
			return
		if PlaybackState in [1, 2] or not is_instance_valid(target.node) or not is_instance_valid(engine):
			return
		animation = engine.create_tween().bind_node(target.node)
		if not engine._runtime_tweens.has(self): engine._runtime_tweens.append(self)
		if not target.node.tree_exiting.is_connected(_target_exiting): target.node.tree_exiting.connect(_target_exiting)
		var duration := maxf(float(info.get("Time", 1.0)), 0.0)
		var delay_time := maxf(float(info.get("DelayTime", 0.0)), 0.0)
		if delay_time > 0.0:
			animation.tween_interval(delay_time)
			animation.tween_callback(_finish_delay)
			animation.loop_finished.connect(_begin_delay)
		var style: Variant = RobloxAnimationClip.enum_value("EasingStyle", info.get("EasingStyle", 3))
		var direction: Variant = RobloxAnimationClip.enum_value("EasingDirection", info.get("EasingDirection", 1))
		var easing_style := clampi(int(style) if style != null else 3, 0, RobloxTweenEasing.Style.CUBIC)
		var easing_direction := int(direction) if direction != null else RobloxTweenEasing.Direction.OUT
		var starts := {}
		for key in goals:
			starts[key] = target._get(str(key))
			# Controls expose their resolved pixel rectangle to Godot. Tween the
			# authored UDim/UDim2 components so scale and offset both interpolate.
			if target.node is Control and goals[key] is Dictionary:
				var properties: Dictionary = target.node.get_meta("roblox_properties", {})
				if properties.get(str(key)) is Dictionary:
					starts[key] = properties[str(key)].duplicate(true)
		animation.tween_method(_apply_fraction.bind(starts, goals, easing_style, easing_direction), 0.0, 1.0, duration)
		if bool(info.get("Reverses", false)):
			animation.tween_method(_apply_fraction.bind(goals, starts, easing_style, easing_direction), 0.0, 1.0, duration)
		var repeats := int(info.get("RepeatCount", 0))
		animation.set_loops(0 if repeats < 0 else repeats + 1)
		animation.finished.connect(_on_finished)
		PlaybackState = 1 if delay_time > 0.0 else 2
		_cancel_overlaps()

	func _finish_delay() -> void:
		PlaybackState = 2

	func _begin_delay(_iteration: int) -> void:
		PlaybackState = 1

	func _cancel_overlaps() -> void:
		for previous in engine._runtime_tweens.duplicate():
			if PlaybackState == 5 or not is_instance_valid(target.node): return
			if previous == self or previous.target.node != target.node:
				continue
			if previous.PlaybackState not in [1, 2, 3]: continue
			for property in goals:
				if previous.goals.has(property):
					previous.Cancel()
					break

	func _apply_fraction(fraction: float, starts: Dictionary, ends: Dictionary, style: int, direction: int) -> void:
		if not is_instance_valid(target.node):
			return
		fraction = RobloxTweenEasing.sample(fraction, style, direction)
		for key in ends:
			var first: Variant = starts.get(key)
			var last: Variant = ends[key]
			if first is BobuxCFrame and last is BobuxCFrame:
				target._set(str(key), first.Lerp(last, fraction))
			elif (first is float or first is int) and (last is float or last is int):
				target._set(str(key), lerpf(float(first), float(last), fraction))
			elif (first is Vector3 and last is Vector3) or (first is Color and last is Color) or (first is Vector2 and last is Vector2):
				target._set(str(key), first.lerp(last, fraction))
			elif preload("res://addons/roblox_runtime/roblox_dimensions.gd").is_kind(first,"UDim2") and preload("res://addons/roblox_runtime/roblox_dimensions.gd").is_kind(last,"UDim2"):
				target._set(str(key), first.Lerp(last, fraction))
			elif first is Dictionary and last is Dictionary:
				target._set(str(key), _interpolate_components(first, last, fraction))
			elif fraction >= 1.0:
				target._set(str(key), last)

	static func _interpolate_components(first: Dictionary, last: Dictionary, fraction: float) -> Dictionary:
		var value := last.duplicate(false)
		for key in last:
			var begin: Variant = first.get(key)
			var end: Variant = last[key]
			if (begin is float or begin is int) and (end is float or end is int):
				value[key] = lerpf(float(begin), float(end), fraction)
			elif begin is Dictionary and end is Dictionary:
				value[key] = _interpolate_components(begin, end, fraction)
		return value

	func Pause(_self_arg: Variant = null) -> void:
		if animation != null and animation.is_valid() and PlaybackState == 2:
			animation.pause()
			PlaybackState = 3

	func Cancel(_self_arg: Variant = null) -> void:
		if animation != null and animation.is_valid():
			animation.kill()
		animation = null
		PlaybackState = 5
		_untrack()
		Completed.Fire(PlaybackState)

	func _on_finished() -> void:
		animation = null
		PlaybackState = 4
		_untrack()
		Completed.Fire(PlaybackState)

	func dispose() -> void:
		Completed.Disconnect()
		if animation != null and animation.is_valid():
			animation.kill()
		animation = null
		_untrack()

	func _target_exiting() -> void:
		_check_target_detached.call_deferred()

	func _check_target_detached() -> void:
		if not is_instance_valid(target.node) or not target.node.is_inside_tree(): dispose()

	func _untrack() -> void:
		if is_instance_valid(target.node) and target.node.tree_exiting.is_connected(_target_exiting): target.node.tree_exiting.disconnect(_target_exiting)
		if is_instance_valid(engine): engine._runtime_tweens.erase(self)


class BobuxCFrame extends RefCounted:
	func _bobux_attribute_payload() -> Dictionary:
		return preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(transform)
	var transform: Transform3D = Transform3D.IDENTITY
	var Position: Vector3:
		get: return transform.origin
	var p: Vector3:
		get: return transform.origin
	var X: float:
		get: return transform.origin.x
	var Y: float:
		get: return transform.origin.y
	var Z: float:
		get: return transform.origin.z
	var LookVector: Vector3:
		get: return -transform.basis.z.normalized()
	var lookVector: Vector3:
		get: return LookVector
	var RightVector: Vector3:
		get: return transform.basis.x.normalized()
	var rightVector: Vector3:
		get: return RightVector
	var UpVector: Vector3:
		get: return transform.basis.y.normalized()
	var upVector: Vector3:
		get: return UpVector
	var Rotation: BobuxCFrame:
		get: return BobuxCFrame.new(Transform3D(transform.basis, Vector3.ZERO))

	func _init(value: Transform3D = Transform3D.IDENTITY) -> void:
		transform = value

	func __mul(_lua_api: Variant, other: Variant) -> Variant:
		if other is BobuxCFrame:
			return BobuxCFrame.new(transform * (other as BobuxCFrame).transform)
		if other is Vector3:
			return transform * (other as Vector3)
		return null

	func __add(_lua_api: Variant, other: Variant) -> Variant:
		if other is Vector3:
			var moved := transform
			moved.origin += other as Vector3
			return BobuxCFrame.new(moved)
		return null

	func __sub(_lua_api: Variant, other: Variant) -> Variant:
		if other is Vector3:
			var moved := transform
			moved.origin -= other as Vector3
			return BobuxCFrame.new(moved)
		return null

	func Inverse(_self_arg: Variant = null) -> BobuxCFrame:
		return BobuxCFrame.new(transform.affine_inverse())

	func inverse(_self_arg: Variant = null) -> BobuxCFrame:
		return Inverse()

	func ToWorldSpace(self_or_other: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_other, rest, false, false, true)

	func ToObjectSpace(self_or_other: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_other, rest, true, false, true)

	func toWorldSpace(self_or_other: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_other, rest, false, false, true)

	func toObjectSpace(self_or_other: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_other, rest, true, false, true)

	func PointToWorldSpace(self_or_point: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_point, rest, false, false, false)

	func PointToObjectSpace(self_or_point: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_point, rest, true, false, false)

	func VectorToWorldSpace(self_or_vector: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_vector, rest, false, true, false)

	func VectorToObjectSpace(self_or_vector: Variant = null, ...rest) -> Variant:
		return _transform_space_values(self_or_vector, rest, true, true, false)

	func _transform_space_values(first: Variant, rest: Array, inverse_space: bool, direction: bool, frame_input: bool) -> Variant:
		# CFrame's callable exports retain explicit Lua self. Remove that slot once;
		# a real first operand equal to the receiver still remains in the rest.
		var values := rest if is_same(first, self) else [first] + rest
		if values.is_empty() or (values.size() == 1 and values[0] == null):
			return null
		var frame := transform.affine_inverse() if inverse_space and not direction else transform
		var basis := transform.basis.inverse() if direction and inverse_space else transform.basis
		var results: Array = []
		for value in values:
			if frame_input and value is BobuxCFrame:
				results.append(BobuxCFrame.new(frame * value.transform))
			elif value is Vector3 and (not frame_input or values.size() == 1):
				# Preserve the existing unambiguous single-vector extension of the
				# CFrame space helpers; multi-value calls follow the documented types.
				results.append(basis * value if direction else frame * value)
			else:
				return RobloxAttributePolicy.error_value("Expected CFrame space transform arguments" if frame_input else "Expected Vector3 space transform arguments")
		return results[0] if results.size() == 1 else _multiple_values(results)

	func Lerp(self_or_goal: Variant, goal_or_alpha: Variant = null, maybe_alpha: Variant = null) -> BobuxCFrame:
		var goal: Variant = goal_or_alpha if (self_or_goal is Object and self_or_goal == self) else self_or_goal
		var alpha: float = float(maybe_alpha if (self_or_goal is Object and self_or_goal == self) else goal_or_alpha)
		if not (goal is BobuxCFrame):
			return BobuxCFrame.new(transform)
		var goal_transform := (goal as BobuxCFrame).transform
		var weight := clampf(alpha, 0.0, 1.0)
		return BobuxCFrame.new(Transform3D(
			transform.basis.slerp(goal_transform.basis, weight),
			transform.origin.lerp(goal_transform.origin, weight)
		))

	func GetComponents(_self_arg: Variant = null) -> Variant:
		# Lua's API returns twelve values, not one table.
		return _multiple_values(_component_values())

	func _component_values() -> Array:
		var b := transform.basis
		return [
			transform.origin.x, transform.origin.y, transform.origin.z,
			b.x.x, b.y.x, b.z.x,
			b.x.y, b.y.y, b.z.y,
			b.x.z, b.y.z, b.z.z,
		]

	func components(_self_arg: Variant = null) -> Variant:
		return GetComponents()

	func ToEulerAnglesXYZ(_self_arg: Variant = null) -> Variant:
		var angles := transform.basis.orthonormalized().get_euler(EULER_ORDER_XYZ)
		return _multiple_values([angles.x, angles.y, angles.z])

	func ToEulerAnglesYXZ(_self_arg: Variant = null) -> Variant:
		var angles := transform.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
		return _multiple_values([angles.x, angles.y, angles.z])

	func ToOrientation(_self_arg: Variant = null) -> Variant:
		return ToEulerAnglesYXZ()

	func ToAxisAngle(_self_arg: Variant = null) -> Variant:
		var rotation := transform.basis.orthonormalized().get_rotation_quaternion()
		var angle := rotation.get_angle()
		if absf(angle) <= 1e-7 or absf(TAU - angle) <= 1e-7:
			return _multiple_values([Vector3.RIGHT, 0.0])
		var axis := rotation.get_axis()
		return _multiple_values([-axis, TAU - angle] if angle > PI else [axis, angle])

	func Orthonormalize(_self_arg: Variant = null) -> BobuxCFrame:
		return BobuxCFrame.new(transform.orthonormalized())

	func FuzzyEq(self_or_other: Variant, other_or_epsilon: Variant = null, maybe_epsilon: Variant = null) -> bool:
		var colon := is_same(self_or_other, self)
		var other: Variant = other_or_epsilon if colon else self_or_other
		var epsilon: Variant = maybe_epsilon if colon else other_or_epsilon
		if not other is BobuxCFrame:
			return false
		var tolerance := 1e-5 if epsilon == null else float(epsilon)
		var target: Transform3D = other.transform
		return _within_tolerance(transform.origin, target.origin, tolerance) and \
			_within_tolerance(transform.basis.x, target.basis.x, tolerance) and \
			_within_tolerance(transform.basis.y, target.basis.y, tolerance) and \
			_within_tolerance(transform.basis.z, target.basis.z, tolerance)

	static func _within_tolerance(left: Vector3, right: Vector3, tolerance: float) -> bool:
		var distance := (left - right).abs()
		var scale := left.abs().max(right.abs()).max(Vector3.ONE)
		return distance.x <= tolerance * scale.x and distance.y <= tolerance * scale.y and distance.z <= tolerance * scale.z

	static func _multiple_values(values: Array) -> Variant:
		var tuple: Variant = ClassDB.instantiate("LuaTuple") if ClassDB.class_exists("LuaTuple") else null
		if tuple == null:
			return values
		for value in values:
			tuple.push_back(value)
		return tuple

	func __tostring(_lua_api: Variant = null) -> String:
		return "%.6f, %.6f, %.6f" % [transform.origin.x, transform.origin.y, transform.origin.z]


class BobuxAnimationTrack extends RefCounted:
	var lua_metatable: Variant = null
	var animation_source: RefCounted
	var asset_id: String
	var clip: Dictionary
	var driver: WeakRef
	var IsPlaying := false
	var Looped := false
	var Speed := 1.0
	var WeightCurrent := 0.0
	var WeightTarget := 0.0
	var TimePosition := 0.0
	var priority := 2
	var KeyframeReached: BobuxEvent = BobuxEvent.new()
	var Stopped: BobuxEvent = BobuxEvent.new()
	var Ended: BobuxEvent = BobuxEvent.new()
	var DidLoop: BobuxEvent = BobuxEvent.new()
	var _markers: Dictionary = {}
	var _fade_remaining := 0.0
	var _started := false
	var _destroyed := false
	var _mutation := 0

	func _init(source: RefCounted, id: String, asset: Dictionary, runtime: Node) -> void:
		animation_source = source
		asset_id = id
		clip = asset
		driver = weakref(runtime)
		Looped = bool(clip.loop)
		priority = int(clip.priority)

	func __index(lua: Variant, key: Variant) -> Variant:
		match str(key):
			"ClassName", "Name": return "AnimationTrack"
			"Animation": return animation_source
			"Length": return clip.length
			"Priority":
				var registry: Variant = lua.get_meta(RobloxEnumRegistry.VM_OWNER_META) if lua != null and lua.has_meta(RobloxEnumRegistry.VM_OWNER_META) else null
				if registry == null and lua != null and lua.has_meta(RobloxEnumVmBoundary.OWNER_META):
					registry = lua.get_meta(RobloxEnumVmBoundary.OWNER_META).registry
				return registry.item_from_value("AnimationPriority", priority) if registry != null else priority
			"Looped", "TimePosition", "IsPlaying", "Speed", "WeightCurrent", "WeightTarget", "KeyframeReached", "Stopped", "Ended", "DidLoop":
				return get(str(key))
			"Play", "Stop", "AdjustSpeed", "AdjustWeight", "GetMarkerReachedSignal", "GetTimeOfKeyframe", "Destroy", "IsA":
				return Callable(self, str(key))
		return _error("%s is not a valid member of AnimationTrack" % str(key))

	func __eq(_lua: Variant, other: Variant) -> bool:
		return other is BobuxAnimationTrack and other == self

	func __newindex(_lua: Variant, key: Variant, value: Variant) -> Variant:
		match str(key):
			"Looped":
				Looped = value != null and (not value is bool or value)
			"TimePosition":
				if not _number(value): return _error("TimePosition requires a finite number")
				if IsPlaying:
					TimePosition = clampf(float(value), 0.0, clip.length)
					_mutation += 1
			"Priority":
				var item: Variant = RobloxAnimationClip.enum_value("AnimationPriority", value)
				if item == null: return _error("AnimationPriority expected")
				priority = int(item)
			_:
				return _error("Cannot assign AnimationTrack.%s" % str(key))
		return null

	func Play(_self_arg: Variant = null, fade: Variant = 0.1, weight: Variant = 1.0, speed: Variant = 1.0) -> Variant:
		if not _number(fade) or not _number(weight) or not _number(speed):
			return _error("Play expects finite fadeTime, weight and speed")
		var runtime: Variant = driver.get_ref()
		if _destroyed or not is_instance_valid(runtime) or not runtime.is_inside_tree():
			return _error("AnimationTrack has no active Animator")
		_mutation += 1
		_started = true
		TimePosition = 0.0
		IsPlaying = true
		Speed = float(speed)
		_fade_to(float(weight), float(fade))
		runtime.activate(self)
		var animator := BobuxInstance.wrap(runtime.get_parent())
		animator._shared_event("AnimationPlayed").Fire(self)
		var controller: Node = runtime.get_parent().get_parent()
		if controller != null:
			BobuxInstance.wrap(controller)._shared_event("AnimationPlayed").Fire(self)
		return null

	func Stop(_self_arg: Variant = null, fade: Variant = 0.1) -> Variant:
		if not _number(fade): return _error("Stop expects a finite fadeTime")
		if _started:
			_stop(float(fade))
		return null

	func _stop(fade: float) -> void:
		var was_playing := IsPlaying
		_mutation += 1
		IsPlaying = false
		_fade_to(0.0, fade)
		if was_playing:
			Stopped.Fire()

	func AdjustSpeed(_self_arg: Variant = null, speed: Variant = 1.0) -> Variant:
		if not _number(speed): return _error("AdjustSpeed expects a finite number")
		Speed = float(speed)
		return null

	func AdjustWeight(_self_arg: Variant = null, weight: Variant = 1.0, fade: Variant = 0.1) -> Variant:
		if not _number(weight) or not _number(fade):
			return _error("AdjustWeight expects finite weight and fadeTime")
		if IsPlaying:
			_fade_to(float(weight), float(fade))
		return null

	func _fade_to(weight: float, time: float) -> void:
		WeightTarget = maxf(0.0, weight)
		_fade_remaining = maxf(0.0, time)
		if _fade_remaining == 0.0:
			WeightCurrent = WeightTarget

	func GetMarkerReachedSignal(_self_arg: Variant, marker: Variant) -> Variant:
		if not marker is String: return _error("Marker name must be a string")
		if not _markers.has(marker):
			_markers[marker] = BobuxEvent.new()
		return _markers[marker]

	func GetTimeOfKeyframe(_self_arg: Variant, name_: Variant) -> Variant:
		for frame in clip.frames:
			if frame.name == name_: return frame.time
		return _error("Keyframe %s not found" % str(name_))

	func IsA(_self_arg: Variant, class_name_: Variant) -> bool:
		return RobloxClassCatalog.derives_from("AnimationTrack", str(class_name_))

	func Destroy(_self_arg: Variant = null) -> void:
		if _destroyed:
			return
		_destroyed = true
		IsPlaying = false
		WeightCurrent = 0.0
		_mutation += 1
		for event in [KeyframeReached, Stopped, Ended, DidLoop] + _markers.values():
			event.Disconnect()
		_markers.clear()

	func contributes() -> bool:
		return not _destroyed and (IsPlaying or WeightCurrent > 0.0)

	func finish_if_idle() -> void:
		if _started and not contributes():
			_started = false
			if not _destroyed:
				Ended.Fire()

	func advance(delta: float) -> void:
		if _fade_remaining > 0.0:
			WeightCurrent = lerpf(WeightCurrent, WeightTarget, minf(delta / _fade_remaining, 1.0))
			_fade_remaining = maxf(0.0, _fade_remaining - delta)
		if not IsPlaying or is_zero_approx(Speed):
			return
		var length: float = clip.length
		if length <= 0.0:
			_stop(0.0)
			return
		var forward := Speed > 0.0
		var next := TimePosition + delta * Speed
		var first := TimePosition
		var revision := _mutation
		TimePosition = clampf(next, 0.0, length)
		_emit_keys(first, TimePosition, forward, revision)
		if revision != _mutation or (next < length if forward else next > 0.0):
			return
		if not Looped:
			_stop(0.0)
			return
		DidLoop.Fire()
		if revision != _mutation:
			return
		var wrapped := fposmod(next, length)
		TimePosition = wrapped
		_emit_keys(-1.0 if forward else length + 1.0, wrapped, forward, revision)

	func _emit_keys(first: float, last: float, forward: bool, revision: int) -> void:
		var frames: Array = clip.frames
		for index in frames.size():
			if revision != _mutation:
				return
			var frame: Dictionary = frames[index if forward else frames.size() - 1 - index]
			if (frame.time <= first or frame.time > last) if forward else (frame.time >= first or frame.time < last):
				continue
			for marker in frame.markers:
				if _markers.has(marker.name):
					_markers[marker.name].Fire(marker.value)
			if frame.name != "Keyframe":
				KeyframeReached.Fire(frame.name)

	static func _number(value: Variant) -> bool:
		return (value is float or value is int) and is_finite(float(value))

	static func _error(message: String) -> Variant:
		return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)


class BobuxRegion3 extends RefCounted:
	var lua_metatable: Variant = null
	var _minimum: Vector3
	var _maximum: Vector3
	var CFrame: BobuxCFrame:
		get: return BobuxCFrame.new(Transform3D(Basis.IDENTITY, (_minimum + _maximum) * 0.5))
	var Size: Vector3:
		get: return _maximum - _minimum

	func _init(minimum: Vector3, maximum: Vector3) -> void:
		_minimum = minimum
		_maximum = maximum

	static func create(minimum: Variant = null, maximum: Variant = null) -> Variant:
		if not minimum is Vector3 or not maximum is Vector3 or not minimum.is_finite() or not maximum.is_finite():
			return RobloxAttributePolicy.error_value("Region3.new expects two finite Vector3 corners")
		return BobuxRegion3.new(minimum, maximum)

	func __index(_lua: Variant, key: Variant) -> Variant:
		match str(key):
			"__bobux_attribute_kind": return "Region3"
			"CFrame": return CFrame
			"Size": return Size
			"ExpandToGrid": return Callable(self, "ExpandToGrid")
		return RobloxAttributePolicy.error_value("%s is not a valid member of Region3" % str(key))

	func __newindex(_lua: Variant, _key: Variant, _value: Variant) -> Variant:
		return RobloxAttributePolicy.error_value("Region3 values are immutable")

	func __eq(_lua: Variant, other: Variant) -> bool:
		return other is BobuxRegion3 and _minimum == other._minimum and _maximum == other._maximum

	func ExpandToGrid(receiver_or_resolution: Variant = null, maybe_resolution: Variant = null) -> Variant:
		var step: Variant = maybe_resolution if receiver_or_resolution is BobuxRegion3 else receiver_or_resolution
		if not (step is float or step is int) or not is_finite(float(step)) or step <= 0.0:
			return RobloxAttributePolicy.error_value("ExpandToGrid expects a positive resolution")
		var resolution := float(step)
		var lower := (_minimum / resolution).floor() * resolution
		var upper := (_maximum / resolution).ceil() * resolution
		return create(lower, upper)


class BobuxRay extends RefCounted:
	var lua_metatable: Variant = null
	var Origin: Vector3 = Vector3.ZERO
	var Direction: Vector3 = Vector3.ZERO

	func _init(origin: Variant = Vector3.ZERO, direction: Variant = Vector3.ZERO) -> void:
		Origin = origin as Vector3 if origin is Vector3 else Vector3.ZERO
		Direction = direction as Vector3 if direction is Vector3 else Vector3.ZERO

	func __index(_lua: Variant, key: Variant) -> Variant:
		match str(key):
			"__bobux_attribute_kind": return "Ray"
			"Origin", "origin": return Origin
			"Direction", "direction": return Direction
			"Unit", "unit": return BobuxRay.new(Origin, Direction.normalized())
			"ClosestPoint", "closestPoint": return Callable(self, "ClosestPoint")
			"Distance", "distance": return Callable(self, "Distance")
		return RobloxAttributePolicy.error_value("%s is not a valid member of Ray" % str(key))

	func __newindex(_lua: Variant, _key: Variant, _value: Variant) -> Variant:
		return RobloxAttributePolicy.error_value("Ray values are immutable")

	func __eq(_lua: Variant, other: Variant) -> bool:
		return other is BobuxRay and Origin == other.Origin and Direction == other.Direction

	func _project(point: Vector3) -> Vector3:
		var axis := Direction.normalized()
		return Origin + axis * maxf(0.0, (point - Origin).dot(axis))

	func ClosestPoint(receiver_or_point: Variant = null, maybe_point: Variant = null) -> Variant:
		var point: Variant = maybe_point if receiver_or_point is BobuxRay else receiver_or_point
		if not point is Vector3: return RobloxAttributePolicy.error_value("Ray:ClosestPoint expects a Vector3")
		return _project(point)

	func Distance(receiver_or_point: Variant = null, maybe_point: Variant = null) -> Variant:
		var point: Variant = maybe_point if receiver_or_point is BobuxRay else receiver_or_point
		if not point is Vector3: return RobloxAttributePolicy.error_value("Ray:Distance expects a Vector3")
		return _project(point).distance_to(point)


class BobuxRaycastParams extends RefCounted:
	var __bobux_attribute_kind: String:
		get: return "OverlapParams" if self is BobuxOverlapParams else "RaycastParams"
	var _legacy_filter: Array = []
	var _included: Variant = null
	var _excluded: Variant = null
	var FilterDescendantsInstances: Variant:
		get: return _legacy_filter.duplicate()
		set(value): _legacy_filter = value.duplicate() if value is Array else []
	var IncludeInstances: Variant:
		get: return _included.duplicate() if _included is Array else null
		set(value): _included = _copy_filter(value)
	var ExcludeInstances: Variant:
		get: return _excluded.duplicate() if _excluded is Array else null
		set(value): _excluded = _copy_filter(value)
	var FilterType: int = 0
	var IgnoreWater: bool = false
	var CollisionGroup: String = "Default"
	var RespectCanCollide: bool = false
	var BruteForceAllSlow: bool = false
	var Margin: float = 0.0

	func AddToFilter(receiver_or_value: Variant, other: Variant = null) -> Variant:
		var items: Variant = other if receiver_or_value == self else receiver_or_value
		if items is Dictionary and items.is_empty(): return null
		var added: Array = items if items is Array else [items]
		for item in added:
			if not item is BobuxInstance:
				return RobloxAttributePolicy.error_value("AddToFilter expects an Instance or an array of Instances")
		_legacy_filter.append_array(added)
		return null

	func has_instance_filter() -> bool:
		return FilterType == 1 or not _legacy_filter.is_empty() or _included != null or _excluded != null

	func ray_exclusions() -> Array:
		var list: Array = _legacy_filter.duplicate() if FilterType == 0 else []
		if _excluded is Array: list.append_array(_excluded)
		return list

	func matches(part: Node) -> bool:
		return (_included == null or _has_ancestor(part, _included)) and (_excluded == null or not _has_ancestor(part, _excluded)) and (_has_ancestor(part, _legacy_filter) == (FilterType == 1))

	func can_hit(part: Node) -> bool:
		if not matches(part): return false
		var props: Dictionary = part.get_meta("roblox_properties", {})
		if IgnoreWater and str(part.get_meta("material_type", props.get("Material", ""))).to_lower() in ["water", "enum.material.water", "2048"]: return false
		if RespectCanCollide: return bool(part.get_meta("can_collide", props.get("CanCollide", true)))
		return bool(part.get_meta("CanQuery", props.get("CanQuery", true)))

	func query_hit(part: Node, groups: RefCounted) -> bool:
		return can_hit(part) and (groups == null or not groups.restricted or groups.collidable(CollisionGroup, RobloxCollisionGroups.part_group(part, groups)))

	func query_matches(part: Node, groups: RefCounted) -> bool:
		return matches(part) and (groups == null or not groups.restricted or groups.collidable(CollisionGroup, RobloxCollisionGroups.part_group(part, groups)))

	static func _has_ancestor(part: Node, list: Array) -> bool:
		for item in list:
			if item is BobuxInstance and is_instance_valid(item.node) and (item.node == part or item.node.is_ancestor_of(part)):
				return true
		return false

	static func _copy_filter(value: Variant) -> Variant:
		if value is Array: return value.duplicate()
		if value is Dictionary and value.is_empty(): return []
		return null

class BobuxOverlapParams extends BobuxRaycastParams:
	var MaxParts: int = 0
	var Tolerance: float = 0

class BobuxRaycastResult extends RefCounted:
	var _hit: Dictionary

	func _init(hit: Dictionary) -> void:
		_hit = hit

	func _get(property: StringName) -> Variant:
		if property == &"__bobux_attribute_kind": return "RaycastResult"
		return _hit.get(str(property))


class BobuxMouse extends RefCounted:
	var _player: Node
	var Hit: BobuxCFrame:
		get: return BobuxCFrame.new(Transform3D(Basis.IDENTITY, _sample()[1]))
	var Target: Variant:
		get: return _sample()[0]
	var X: float:
		get: return _position().x
	var Y: float:
		get: return _position().y
	var Button1Down: BobuxEvent
	var Button1Up: BobuxEvent
	var KeyDown: BobuxEvent
	var KeyUp: BobuxEvent
	func _init(player: Node = null) -> void:
		_player = player
		var instance := BobuxInstance.wrap(player)
		Button1Down = instance._shared_event("Mouse_Button1Down")
		Button1Up = instance._shared_event("Mouse_Button1Up")
		KeyDown = instance._shared_event("Mouse_KeyDown")
		KeyUp = instance._shared_event("Mouse_KeyUp")
	func _viewport() -> Viewport:
		if not is_instance_valid(_player): return null
		var character := BobuxInstance.wrap(_player)._bound_character()
		return character.get_viewport() if is_instance_valid(character) else _player.get_viewport()
	func _position() -> Vector2:
		var viewport := _viewport()
		if viewport != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			return viewport.get_visible_rect().size * 0.5
		if viewport != null and viewport.has_meta("bobux_pointer_position"):
			return viewport.get_meta("bobux_pointer_position")
		return viewport.get_mouse_position() if viewport != null else Vector2.ZERO
	func _sample() -> Array:
		var viewport := _viewport()
		var camera := viewport.get_camera_3d() if viewport != null else null
		if camera == null: return [null, Vector3.ZERO]
		var owner := BobuxInstance.wrap(_player)
		var character := owner._bound_character()
		var instance := BobuxInstance.wrap(character if character != null else _player)
		var origin := camera.project_ray_origin(_position())
		var direction := camera.project_ray_normal(_position()) * 1000
		return instance._perform_roblox_raycast(BobuxRay.new(instance._godot_point_to_roblox(origin), instance._godot_velocity_to_roblox(direction)), owner.Character)


class BobuxRandom extends RefCounted:
	var lua_metatable: Variant = null
	var _generator := RandomNumberGenerator.new()

	func __index(_lua: Variant, key: Variant) -> Variant:
		match str(key):
			"__bobux_attribute_kind": return "Random"
			"NextNumber", "NextInteger", "NextUnitVector", "Clone": return Callable(self, str(key))
		return RobloxAttributePolicy.error_value("%s is not a valid member of Random" % str(key))

	func __newindex(_lua: Variant, _key: Variant, _value: Variant) -> Variant:
		return RobloxAttributePolicy.error_value("Random properties are read-only")

	func _init(seed_value: Variant = null) -> void:
		if seed_value != null and (seed_value is int or seed_value is float):
			_generator.seed = int(seed_value)
		else:
			_generator.randomize()

	func NextNumber(self_or_minimum: Variant = 0.0, minimum_or_maximum: Variant = null, maybe_maximum: Variant = null) -> float:
		var minimum := 0.0
		var maximum := 1.0
		if (self_or_minimum is Object and self_or_minimum == self):
			minimum = float(minimum_or_maximum) if minimum_or_maximum != null else 0.0
			maximum = float(maybe_maximum) if maybe_maximum != null else 1.0
		else:
			minimum = float(self_or_minimum)
			maximum = float(minimum_or_maximum) if minimum_or_maximum != null else 1.0
		if maximum < minimum:
			var swap := minimum
			minimum = maximum
			maximum = swap
		return _generator.randf_range(minimum, maximum)

	func NextInteger(self_or_minimum: Variant = 0, minimum_or_maximum: Variant = 1, maybe_maximum: Variant = null) -> int:
		var minimum := 0
		var maximum := 1
		if (self_or_minimum is Object and self_or_minimum == self):
			minimum = int(minimum_or_maximum) if minimum_or_maximum != null else 0
			maximum = int(maybe_maximum) if maybe_maximum != null else 1
		else:
			minimum = int(self_or_minimum)
			maximum = int(minimum_or_maximum) if minimum_or_maximum != null else 1
		if maximum < minimum:
			var swap := minimum
			minimum = maximum
			maximum = swap
		return _generator.randi_range(minimum, maximum)

	func NextUnitVector(_self_arg: Variant = null) -> Vector3:
		# Uniform height and azimuth give equal surface area, unlike uniform latitude.
		var height := _generator.randf_range(-1.0, 1.0)
		var azimuth := _generator.randf_range(0.0, TAU)
		var radius := sqrt(maxf(0.0, 1.0 - height * height))
		return Vector3(radius * cos(azimuth), height, radius * sin(azimuth))

	func Clone(_self_arg: Variant = null) -> BobuxRandom:
		var copy := BobuxRandom.new(_generator.seed)
		copy._generator.state = _generator.state
		return copy


class BobuxDataStorePages extends RefCounted:
	var IsFinished: bool = true
	var _items: Array = []
	var _page_size: int = 50
	var _cursor: int = 0

	func _init(items: Array, page_size: int = 50) -> void:
		_items = items.duplicate(true)
		_page_size = maxi(page_size, 1)
		_update_finished()

	func GetCurrentPage(_self_arg: Variant = null) -> Array:
		var end := mini(_cursor + _page_size, _items.size())
		return _items.slice(_cursor, end)

	func AdvanceToNextPageAsync(_self_arg: Variant = null) -> void:
		_cursor = mini(_cursor + _page_size, _items.size())
		_update_finished()

	func _update_finished() -> void:
		IsFinished = _cursor + _page_size >= _items.size()


class BobuxDataStore extends RefCounted:
	var service_node: Node
	var store_name: String
	var ordered: bool = false
	var scope: String = "global"

	func _init(owner: Node, name_value: String, is_ordered: bool = false, scope_value: String = "global") -> void:
		service_node = owner
		store_name = name_value.strip_edges() if not name_value.strip_edges().is_empty() else "Default"
		ordered = is_ordered
		scope = scope_value

	func _bucket_key() -> String:
		if scope != "global": return "scoped:" + ("ordered:" if ordered else "standard:") + JSON.stringify([store_name, scope])
		return ("ordered:" if ordered else "standard:") + store_name

	func _read_bucket() -> Dictionary:
		if not is_instance_valid(service_node):
			return {}
		var stores: Dictionary = service_node.get_meta("_bobux_data_store_values", {}) if service_node.get_meta("_bobux_data_store_values", {}) is Dictionary else {}
		var bucket: Variant = stores.get(_bucket_key(), {})
		return (bucket as Dictionary).duplicate(true) if bucket is Dictionary else {}

	func _write_bucket(bucket: Dictionary) -> void:
		if not is_instance_valid(service_node):
			return
		var stores: Dictionary = service_node.get_meta("_bobux_data_store_values", {}) if service_node.get_meta("_bobux_data_store_values", {}) is Dictionary else {}
		stores = stores.duplicate(true)
		stores[_bucket_key()] = bucket.duplicate(true)
		service_node.set_meta("_bobux_data_store_values", stores)

	func GetAsync(key_or_self: Variant, maybe_key: Variant = null) -> Variant:
		var key := str(maybe_key if (key_or_self is Object and key_or_self == self) else key_or_self)
		return _read_bucket().get(key, null)

	func SetAsync(key_or_self: Variant, key_or_value: Variant = null, maybe_value: Variant = null) -> void:
		var key := str(key_or_value if (key_or_self is Object and key_or_self == self) else key_or_self)
		var value: Variant = maybe_value if (key_or_self is Object and key_or_self == self) else key_or_value
		var bucket := _read_bucket()
		bucket[key] = value
		_write_bucket(bucket)

	func RemoveAsync(key_or_self: Variant, maybe_key: Variant = null) -> Variant:
		var key := str(maybe_key if (key_or_self is Object and key_or_self == self) else key_or_self)
		var bucket := _read_bucket()
		var previous: Variant = bucket.get(key, null)
		bucket.erase(key)
		_write_bucket(bucket)
		return previous

	func IncrementAsync(key_or_self: Variant, key_or_amount: Variant = 1, maybe_amount: Variant = null) -> Variant:
		var key := str(key_or_amount if (key_or_self is Object and key_or_self == self) else key_or_self)
		var amount: Variant = maybe_amount if (key_or_self is Object and key_or_self == self) else key_or_amount
		var bucket := _read_bucket()
		var value := float(bucket.get(key, 0.0)) + float(amount if amount != null else 1.0)
		bucket[key] = value
		_write_bucket(bucket)
		return value

	func UpdateAsync(key_or_self: Variant, key_or_callback: Variant = null, maybe_callback: Variant = null) -> Variant:
		var key := str(key_or_callback if (key_or_self is Object and key_or_self == self) else key_or_self)
		var callback: Variant = maybe_callback if (key_or_self is Object and key_or_self == self) else key_or_callback
		var bucket := _read_bucket()
		var previous: Variant = bucket.get(key, null)
		var updated: Variant = previous
		if callback is Callable:
			updated = (callback as Callable).call(previous)
		elif callback is Object and (callback as Object).has_method("call"):
			updated = (callback as Object).call("call", previous)
		if updated != null and updated is Object and (updated as Object).has_method("has_error") and bool((updated as Object).call("has_error")):
			return previous
		if updated == null:
			# Roblox cancels this write on nil; deletion is RemoveAsync only.
			return null
		bucket[key] = updated
		_write_bucket(bucket)
		return updated

	func GetSortedAsync(self_or_ascending: Variant = true, ascending_or_page_size: Variant = 50, page_size_or_minimum: Variant = null, minimum_or_maximum: Variant = null, maybe_maximum: Variant = null) -> BobuxDataStorePages:
		var ascending := true
		var page_size := 50
		var minimum: Variant = null
		var maximum: Variant = null
		if (self_or_ascending is Object and self_or_ascending == self):
			ascending = bool(ascending_or_page_size)
			page_size = int(page_size_or_minimum) if page_size_or_minimum != null else 50
			minimum = minimum_or_maximum
			maximum = maybe_maximum
		else:
			ascending = bool(self_or_ascending)
			page_size = int(ascending_or_page_size) if ascending_or_page_size != null else 50
			minimum = page_size_or_minimum
			maximum = minimum_or_maximum
		var bucket := _read_bucket()
		var items: Array = []
		for key_variant in bucket.keys():
			var value: Variant = bucket[key_variant]
			if minimum != null and float(value) < float(minimum):
				continue
			if maximum != null and float(value) > float(maximum):
				continue
			items.append({"key": str(key_variant), "value": value})
		items.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
			return float(left.get("value", 0.0)) < float(right.get("value", 0.0)) if ascending else float(left.get("value", 0.0)) > float(right.get("value", 0.0))
		)
		return BobuxDataStorePages.new(items, page_size)


class BobuxInstance extends RefCounted:
	# The native bridge checks this on every userdata operation. It is a bridge
	# field, not a Roblox property: avoid a full Node property-list fallback.
	var lua_metatable: Variant = null
	const DEFAULT_ROBLOX_STUD_SCALE: float = 0.5
	const ManifestAssets = preload("res://addons/roblox_runtime/roblox_manifest_assets.gd")
	const LightingValues = preload("res://addons/roblox_studio/roblox_lighting_values.gd")
	const LightingProfile = preload("res://addons/roblox_runtime/roblox_lighting_profile.gd")
	const STUDIO_WORLD_COLLISION_MASK: int = 1 | 2 | 4 | 16 | 64 | RobloxCollisionGroups.GROUP_LAYERS
	static var _native_property_names: Dictionary = {}
	# These built-in classes have a fixed native property schema. Scripted or
	# extension classes retain the dynamic property-list path below.
	const FIXED_PROPERTY_CLASSES := {"Node": true, "Node3D": true, "MeshInstance3D": true,
		"Control": true, "Label": true, "Button": true, "LineEdit": true,
		"Panel": true, "PanelContainer": true, "TextureRect": true,
		"HBoxContainer": true, "VBoxContainer": true, "GridContainer": true,
		"MarginContainer": true, "ScrollContainer": true}
	const JOINT_CLASSES: Array[String] = [
		"Weld", "ManualWeld", "WeldConstraint", "Motor6D", "Snap", "Motor",
		"HingeConstraint", "BallSocketConstraint", "SpringConstraint",
		"PrismaticConstraint", "CylindricalConstraint", "RodConstraint",
		"RopeConstraint", "NoCollisionConstraint"
	]
	var node: Node
	var _owns_destroyed_node := false
	var _owns_orphan_node := false
	var _orphan_parent_proxy:RefCounted
	func _notification(what: int) -> void:
		if what==NOTIFICATION_PREDELETE and (_owns_destroyed_node or _owns_orphan_node) and is_instance_valid(node) and node.get_parent()==null and not node.is_queued_for_deletion():
			node.queue_free()
	var Touched: BobuxEvent:
		get: return _shared_event("Touched")
	var Changed: BobuxEvent:
		get: return _shared_event("Changed")
	var ChildAdded: BobuxEvent:
		get: return _shared_event("ChildAdded")
	var ChildRemoved: BobuxEvent:
		get: return _shared_event("ChildRemoved")
	var AncestryChanged: BobuxEvent:
		get: return _shared_event("AncestryChanged")
	var Destroying: BobuxEvent:
		get: return _shared_event("Destroying")
	var OnServerEvent: BobuxEvent:
		get: return _shared_event("OnServerEvent")
	var OnClientEvent: BobuxEvent:
		get: return _shared_event("OnClientEvent")
	var Event: BobuxEvent:
		get: return _shared_event("Event")
	var Activated: BobuxEvent:
		get: return _shared_event("Activated")
	var Equipped: BobuxEvent:
		get: return _shared_event("Equipped")
	var Unequipped: BobuxEvent:
		get: return _shared_event("Unequipped")
	var MouseButton1Click: BobuxEvent:
		get: return _shared_event("MouseButton1Click")
	var PlayerAdded: Variant:
		get: return _get(&"PlayerAdded")
	var PlayerRemoving: Variant:
		get: return _get(&"PlayerRemoving")
	var PlayerRemoved: Variant:
		get: return _get(&"PlayerRemoved")
	var Name: Variant:
		get:
			return _get(&"Name")
		set(value):
			_set(&"Name", value)
	var ClassName: Variant:
		get:
			return _get(&"ClassName")
	var Parent: Variant:
		get:
			return _get(&"Parent")
		set(value):
			_set(&"Parent", value)
	var Value: Variant:
		get:
			return _get(&"Value")
		set(value):
			_set(&"Value", value)
	var Position: Variant:
		get:
			return _get(&"Position")
		set(value):
			_set(&"Position", value)
	var Rotation: Variant:
		get:
			return _get(&"Rotation")
		set(value):
			_set(&"Rotation", value)
	var CFrame: Variant:
		get:
			return _get(&"CFrame")
		set(value):
			_set(&"CFrame", value)
	var Velocity: Variant:
		get:
			return _get(&"Velocity")
		set(value):
			_set(&"Velocity", value)
	var AssemblyLinearVelocity: Variant:
		get:
			return _get(&"AssemblyLinearVelocity")
		set(value):
			_set(&"AssemblyLinearVelocity", value)
	var Size: Variant:
		get:
			return _get(&"Size")
		set(value):
			_set(&"Size", value)
	var Anchored: Variant:
		get:
			return _get(&"Anchored")
		set(value):
			_set(&"Anchored", value)
	var CanCollide: Variant:
		get:
			return _get(&"CanCollide")
		set(value):
			_set(&"CanCollide", value)
	var Transparency: Variant:
		get:
			return _get(&"Transparency")
		set(value):
			_set(&"Transparency", value)
	var BrickColor: Variant:
		get:
			return _get(&"BrickColor")
		set(value):
			_set(&"BrickColor", value)
	var LocalPlayer: Variant:
		get:
			return _get(&"LocalPlayer")
	var Backpack: Variant:
		get:
			return _get(&"Backpack")
	var PlayerGui: Variant:
		get:
			return _get(&"PlayerGui")
	var Character: Variant:
		get:
			return _get(&"Character")
	var TimeOfDay: Variant:
		get:
			return _get(&"TimeOfDay")
		set(value):
			_set(&"TimeOfDay", value)
	var ClockTime: Variant:
		get:
			return _get(&"ClockTime")
		set(value):
			_set(&"ClockTime", value)

	static func wrap(n: Node) -> BobuxInstance:
		if not is_instance_valid(n): return null
		var cached: Variant = n.get_meta("_bobux_instance_wrapper") if n.has_meta("_bobux_instance_wrapper") else null
		if cached is WeakRef: cached=cached.get_ref()
		# Node owns the wrapper; wrapper's Node field is non-refcounted. Keep one
		# stable identity instead of rebuilding all event adapters on every read.
		if cached is BobuxInstance: return cached
		var wrapper := BobuxInstance.new(n)
		var orphan:bool=n.get_meta("_bobux_orphan_tree",false)
		wrapper._owns_orphan_node=orphan and n.get_parent()==null
		wrapper._orphan_parent_proxy=BobuxInstance.wrap(n.get_parent()) if orphan and n.get_parent()!=null else null
		n.set_meta("_bobux_instance_wrapper", weakref(wrapper) if orphan else wrapper)
		return wrapper

	func _init(n: Node) -> void:
		node = n

	func __eq(_lua: Variant, other: Variant) -> bool:
		return other is BobuxInstance and is_instance_valid(node) and node == other.node

	func _shared_event(event_name: String) -> BobuxEvent:
		if not is_instance_valid(node):
			return BobuxEvent.new()
		var registry: Dictionary = {}
		if node.get_meta("_bobux_event_registry", {}) is Dictionary:
			registry = node.get_meta("_bobux_event_registry", {})
		if registry.has(event_name) and registry[event_name] is BobuxEvent:
			return registry[event_name] as BobuxEvent
		var event := BobuxEvent.new()
		if event_name in ["ChildAdded", "ChildRemoved", "Activated", "MouseButton1Click", "Touched"]:
			_ensure_node_signal_bridge()
		if event_name in ["Touched", "TouchEnded"] and node is MeshInstance3D:
			event._on_listener_change = PublishedPartPhysics.refresh_touch_listeners.bind(node.get_instance_id())
		registry[event_name] = event
		node.set_meta("_bobux_event_registry", registry)
		return event

	func _emit_shared_event(event_name: String, arguments: Array) -> void:
		var event: Variant = node.get_meta("_bobux_event_registry", {}).get(event_name)
		if event is BobuxEvent and not event.connections.is_empty():
			event.FireArgs(arguments)

	func _ensure_node_signal_bridge() -> void:
		if not is_instance_valid(node): return
		var owner_ref:Variant=node.get_meta("_bobux_signal_owner") if node.has_meta("_bobux_signal_owner") else null
		if owner_ref is WeakRef and owner_ref.get_ref()==self: return
		for old in node.get_meta("_bobux_signal_callbacks",[]):
			if node.is_connected(old.signal,old.callback): node.disconnect(old.signal,old.callback)
		node.set_meta("_bobux_signal_bridge", true)
		node.set_meta("_bobux_signal_owner",weakref(self))
		var bridges: Array = []
		if node.has_signal("body_entered"):
			bridges.append({"signal": "body_entered", "callback": _weak_signal_callback(weakref(self),"_on_body_entered",true)})
		if node.has_signal("child_entered_tree"):
			bridges.append({"signal": "child_entered_tree", "callback": _weak_signal_callback(weakref(self),"_on_child_entered_tree",true)})
		if node.has_signal("child_exiting_tree"):
			bridges.append({"signal": "child_exiting_tree", "callback": _weak_signal_callback(weakref(self),"_on_child_exiting_tree",true)})
		if node is BaseButton:
			bridges.append({"signal": "pressed", "callback": _weak_signal_callback(weakref(self),"_on_button_pressed",false)})
		for bridge in bridges:
			node.connect(bridge.signal, bridge.callback)
		node.set_meta("_bobux_signal_callbacks", bridges)

	static func _weak_signal_callback(owner_ref:WeakRef,method:String,with_argument:bool)->Callable:
		return func(argument:Variant=null):
			var owner:Variant=owner_ref.get_ref()
			if owner!=null:
				if with_argument: owner.call(method,argument)
				else: owner.call(method)

	func _on_child_entered_tree(child: Node) -> void:
		if _is_native_helper(child): return
		var event: BobuxEvent = node.get_meta("_bobux_event_registry", {}).get("ChildAdded")
		if event != null and not event.connections.is_empty():
			event.Fire(BobuxInstance.wrap(child))

	func _on_child_exiting_tree(child: Node) -> void:
		if _is_native_helper(child): return
		var event: BobuxEvent = node.get_meta("_bobux_event_registry", {}).get("ChildRemoved")
		if event != null and not event.connections.is_empty():
			event.Fire(BobuxInstance.wrap(child))

	func _on_button_pressed() -> void:
		Activated.Fire()
		MouseButton1Click.Fire()

	func _on_body_entered(body: Node) -> void:
		var hit_part = body
		if body.name == "CollisionBody" or body.name == "SelectionBody":
			hit_part = body.get_parent()
		Touched.Fire(BobuxInstance.wrap(hit_part))

	func _character_body() -> CharacterBody3D:
		if not is_instance_valid(node):
			return null
		if node is CharacterBody3D:
			return node as CharacterBody3D
		var body_id := int(node.get_meta("bobux_character_body_instance_id", 0))
		if body_id > 0:
			var body_variant := instance_from_id(body_id)
			if body_variant is CharacterBody3D and is_instance_valid(body_variant):
				return body_variant as CharacterBody3D
		var cursor := node.get_parent()
		while cursor != null:
			if cursor is CharacterBody3D:
				return cursor as CharacterBody3D
			cursor = cursor.get_parent()
		return null

	func _is_player_part_proxy() -> bool:
		# CharacterBody-owned API parts have metric metadata, not a scaled
		# mesh. Generic parts, NPCs, detached objects and clones keep their
		# own Size conventions. Script-visible names are not identities.
		if not node is Node3D or node is MeshInstance3D or not bool(node.get_meta("bobux_character_part_proxy", false)):
			return false
		if node.get_meta("roblox_class", "") != "Part" or not bool(node.get_meta("bobux_runtime_generated", false)):
			return false
		# A script can reparent a cloned limb back into the same player;
		# the engine rekeys every clone before exposing it to Luau.
		if str(node.get_meta("roblox_ref", "")).begins_with("clone:"):
			return false
		var actor := node.get_parent()
		return actor is CharacterBody3D and actor.has_method("get_lua_root_part") \
				and node.has_meta("bobux_character_part_stud_scale") \
				and node.get_meta("bobux_character_body_instance_id", 0) == actor.get_instance_id()

	func _player_root_body() -> CharacterBody3D:
		if not (node is Node3D) or not bool(node.get_meta("bobux_character_part_proxy", false)):
			return null
		var body := _character_body()
		if body != null and body.has_method("get_lua_root_part") and body.has_method("set_lua_root_cframe"):
			# Name is script-writable; only the player's original root owns this path.
			if body.call("get_lua_root_part") == node:
				return body
		return null

	func _forward_humanoid_property(property: String, value: Variant) -> void:
		if str(node.get_meta("roblox_class", "")) != "Humanoid": return
		if property not in ["JumpHeight", "HipHeight", "MaxHealth", "AutoRotate", "UseJumpPower", "Sit", "PlatformStand", "BreakJointsOnDeath", "AutoJumpEnabled"]: return
		var body := _character_body()
		if body != null and body.has_method("set_humanoid_property"):
			body.call("set_humanoid_property", property, value)

	func _bound_character() -> Node:
		if not is_instance_valid(node):
			return null
		var character_id := int(node.get_meta("bobux_character_instance_id", 0))
		if character_id <= 0:
			return node.get_node_or_null("Character")
		var character_variant := instance_from_id(character_id)
		return character_variant as Node if character_variant is Node and is_instance_valid(character_variant) else null

	func _node_from_instance_variant(value: Variant) -> Node:
		if value is BobuxInstance:
			var wrapped_node := (value as BobuxInstance).node
			return wrapped_node if is_instance_valid(wrapped_node) else null
		if value is Node:
			return value as Node if is_instance_valid(value) else null
		if value is Object and (value as Object).has_method("GetNode"):
			var raw_node: Variant = (value as Object).call("GetNode")
			return raw_node as Node if raw_node is Node and is_instance_valid(raw_node) else null
		return null

	func _stud_scale() -> float:
		return stud_scale_for(node)

	static func stud_scale_for(candidate: Node) -> float:
		var cursor := candidate
		while cursor != null:
			if RobloxInstanceTree.is_root(cursor):
				# Storage services use the same units as the registered Workspace.
				# The editor can change the workspace scale after creating this root.
				var workspace: Node3D = cursor.get_workspace()
				if is_instance_valid(workspace) and workspace.has_meta("roblox_stud_scale"):
					return maxf(float(workspace.get_meta("roblox_stud_scale")), 0.0001)
			if cursor.has_meta("roblox_stud_scale"):
				return maxf(float(cursor.get_meta("roblox_stud_scale")), 0.0001)
			if cursor.has_meta("_bobux_detached_stud_scale"):
				return float(cursor.get_meta("_bobux_detached_stud_scale"))
			cursor = cursor.get_parent()
		return DEFAULT_ROBLOX_STUD_SCALE

	func _coordinate_mirror_basis() -> Basis:
		return Basis(Vector3.RIGHT, Vector3.UP, Vector3(0.0, 0.0, -1.0))

	func _coordinate_origin() -> Vector3:
		var cursor := node
		while is_instance_valid(cursor):
			if str(cursor.get_meta("roblox_class", "")) == "Workspace" and cursor is Node3D:
				return _spatial_pose(cursor).origin + cursor.get_meta("bobux_authored_origin", Vector3.ZERO)
			var workspace_id := int(cursor.get_meta("bobux_workspace_instance_id", 0))
			if workspace_id != 0:
				var workspace: Variant = instance_from_id(workspace_id)
				if is_instance_valid(workspace) and workspace is Node3D:
					return workspace.global_position + workspace.get_meta("bobux_authored_origin", Vector3.ZERO)
			cursor = cursor.get_parent()
		return Vector3.ZERO

	static func _spatial_pose(spatial: Node3D) -> Transform3D:
		if spatial.is_inside_tree(): return spatial.global_transform
		var parent := spatial.get_parent() as Node3D
		if parent == null or spatial.top_level: return spatial.transform
		return _spatial_pose(parent) * spatial.transform

	static func _write_spatial_pose(spatial: Node3D, pose: Transform3D) -> void:
		if spatial.is_inside_tree():
			spatial.global_transform = pose
			return
		var parent := spatial.get_parent() as Node3D
		spatial.transform = _spatial_pose(parent).affine_inverse() * pose if parent != null and not spatial.top_level else pose

	func _reparent_preserving_pose(parent: Node) -> Node:
		var old_collection_scope := RobloxCollectionIndex.model_for(node)
		var spatial := node as Node3D
		if node.get_meta("roblox_class", "") in ["Attachment", "Bone"]:
			spatial = null
		var pose := Transform3D.IDENTITY
		var old_scale := 1.0
		if spatial != null:
			pose = _spatial_pose(spatial)
			pose.origin -= _coordinate_origin()
			old_scale = _stud_scale()
		RobloxInstanceTree.unbind_character(node)
		var previous_parent := node.get_parent()
		if previous_parent != null: previous_parent.remove_child(node)
		node.remove_meta("_bobux_detached_stud_scale")
		if spatial != null:
			if parent == null:
				spatial.transform = pose
				spatial.set_meta("_bobux_detached_stud_scale", old_scale)
			else:
				var target := BobuxInstance.wrap(parent)
				var new_scale := float(node.get_meta("roblox_stud_scale", target._stud_scale()))
				var scale_ratio := new_scale / old_scale
				pose.origin = pose.origin * scale_ratio + target._coordinate_origin()
				pose.basis = pose.basis.scaled_local(Vector3.ONE * scale_ratio)
				var spatial_parent := parent as Node3D
				spatial.transform = _spatial_pose(spatial_parent).affine_inverse() * pose if spatial_parent != null and not spatial.top_level else pose
		if parent != null:
			parent.add_child(node)
			if node.get_meta("roblox_class", "") == "Attachment":
				_write_spatial_pose(node, _attachment_world_pose())
		if node.get_meta("roblox_class", "") == "UIScale":
			var live_gui := preload("res://addons/roblox_runtime/roblox_live_gui.gd")
			live_gui.owner_scale_changed(previous_parent)
			live_gui.owner_scale_changed(parent)
		return old_collection_scope

	func _roblox_point_to_godot(value: Vector3) -> Vector3:
		var scale := _stud_scale()
		return _coordinate_origin() + Vector3(value.x * scale, value.y * scale, -value.z * scale)

	func _godot_point_to_roblox(value: Vector3) -> Vector3:
		var inverse_scale := 1.0 / _stud_scale()
		value -= _coordinate_origin()
		return Vector3(value.x * inverse_scale, value.y * inverse_scale, -value.z * inverse_scale)

	func _roblox_direction_to_godot(value: Vector3) -> Vector3:
		return Vector3(value.x, value.y, -value.z)

	func _godot_direction_to_roblox(value: Vector3) -> Vector3:
		return Vector3(value.x, value.y, -value.z)

	func _roblox_velocity_to_godot(value: Vector3) -> Vector3:
		return _roblox_direction_to_godot(value) * _stud_scale()

	func _godot_velocity_to_roblox(value: Vector3) -> Vector3:
		return _godot_direction_to_roblox(value) / _stud_scale()

	func _roblox_transform_to_godot(value: Transform3D) -> Transform3D:
		var mirror := _coordinate_mirror_basis()
		return Transform3D(
			mirror * value.basis.orthonormalized() * mirror,
			_roblox_point_to_godot(value.origin)
		)

	func _godot_transform_to_roblox(value: Transform3D, world_space: bool = true) -> Transform3D:
		var mirror := _coordinate_mirror_basis()
		return Transform3D(
			mirror * value.basis.orthonormalized() * mirror,
			_godot_point_to_roblox(value.origin) if world_space else _godot_velocity_to_roblox(value.origin)
		)

	func _attachment_local_frame() -> Transform3D:
		var raw: Variant = _stored_reference("CFrame")
		var native: Variant = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(raw)
		if native is Transform3D: return native
		if raw is Dictionary:
			var importer := preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
			return _godot_transform_to_roblox(importer._cframe_to_transform(raw, _stud_scale()), false)
		var props: Dictionary = node.get_meta("roblox_properties", {})
		var position: Variant = props.get("Position", Vector3.ZERO)
		if position is Array and position.size() == 3:
			position = Vector3(position[0], position[1], position[2])
		return Transform3D(Basis.IDENTITY, position if position is Vector3 else Vector3.ZERO)

	func _attachment_parent_pose(parent: Node3D) -> Transform3D:
		# A Part's visual dimensions are not an Attachment's coordinate scale.
		if parent.get_meta("roblox_class", "") == "Attachment":
			return BobuxInstance.wrap(parent)._attachment_world_pose()
		return _spatial_pose(parent).orthonormalized()

	func _attachment_world_pose() -> Transform3D:
		var local := _attachment_local_frame()
		var mirror := _coordinate_mirror_basis()
		local = Transform3D(mirror * local.basis * mirror, _roblox_velocity_to_godot(local.origin))
		var parent := node.get_parent() as Node3D
		if parent == null: return local
		return _attachment_parent_pose(parent) * local

	func _set_attachment_frame(property: String, value: Variant) -> bool:
		var frame := _attachment_local_frame()
		match property:
			"CFrame":
				if not value is BobuxCFrame or not CharacterFrameModule.frame_error(value.transform).is_empty(): return false
				frame = value.transform
			"Position":
				if not value is Vector3 or not value.is_finite(): return false
				frame.origin = value
			"WorldPosition":
				if not node is Node3D or not value is Vector3 or not value.is_finite(): return false
				var offset := _roblox_point_to_godot(value)
				var parent := node.get_parent() as Node3D
				if parent != null:
					# Both the physical node and the logical parent must be invertible.
					if not CharacterFrameModule.frame_error(_spatial_pose(parent)).is_empty(): return false
					var anchor := _attachment_parent_pose(parent)
					if not CharacterFrameModule.frame_error(anchor).is_empty(): return false
					offset = anchor.affine_inverse() * offset
				# This is a relative vector: undo units and Z, not Workspace origin again.
				frame.origin = _godot_velocity_to_roblox(offset)
				if not CharacterFrameModule.frame_error(frame).is_empty(): return false
			"Orientation":
				if not value is Vector3 or not value.is_finite(): return false
				frame.basis = Basis.from_euler(value * (PI / 180.0), EULER_ORDER_YXZ)
		var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
		props["CFrame"] = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(frame)
		node.set_meta("roblox_properties", props)
		node.remove_meta("CFrame")
		_write_spatial_pose(node, _attachment_world_pose())
		_notify_property_changed(property)
		return true

	func _mutate_mesh_materials(mutator: Callable) -> void:
		if not (node is MeshInstance3D) or not mutator.is_valid():
			return
		var mesh_node := node as MeshInstance3D
		# material_override takes precedence over every surface override in Godot.
		# Mutating only the latter made imported parts ignore Lua Color/Transparency.
		if mesh_node.material_override is StandardMaterial3D:
			var override := _editable_material(mesh_node.material_override)
			mutator.call(override)
			mesh_node.material_override = override
			return
		var surface_count := mesh_node.get_surface_override_material_count()
		if mesh_node.mesh != null:
			surface_count = maxi(surface_count, mesh_node.mesh.get_surface_count())
		for surface_index in range(maxi(surface_count, 1)):
			var source := mesh_node.get_active_material(surface_index) as StandardMaterial3D
			if source == null:
				continue
			var local_material := _editable_material(source)
			if local_material == null:
				continue
			mutator.call(local_material)
			mesh_node.set_surface_override_material(surface_index, local_material)

	func _editable_material(source: StandardMaterial3D) -> StandardMaterial3D:
		# Detach shared assets on the first write. Subsequent animations update
		# this part's own material instead of allocating a new GPU resource.
		if source == null: return null
		var owner_id := node.get_instance_id()
		if int(source.get_meta("bobux_material_owner_id", 0)) == owner_id: return source
		var editable := source.duplicate(false) as StandardMaterial3D
		editable.set_meta("bobux_material_owner_id", owner_id)
		return editable

	func _ui_value_to_vector2(value: Variant, parent_control: Control = null) -> Vector2:
		if value is Vector2:
			return value as Vector2
		if value is Vector3:
			return Vector2((value as Vector3).x, (value as Vector3).y)
		if not (value is Dictionary):
			return Vector2.ZERO
		var data := value as Dictionary
		var x_data: Variant = data.get("x", data.get("X", {}))
		var y_data: Variant = data.get("y", data.get("Y", {}))
		var parent_size := parent_control.size if parent_control != null else Vector2.ZERO
		var x_scale := float((x_data as Dictionary).get("scale", (x_data as Dictionary).get("Scale", 0.0))) if x_data is Dictionary else 0.0
		var x_offset := float((x_data as Dictionary).get("offset", (x_data as Dictionary).get("Offset", 0.0))) if x_data is Dictionary else 0.0
		var y_scale := float((y_data as Dictionary).get("scale", (y_data as Dictionary).get("Scale", 0.0))) if y_data is Dictionary else 0.0
		var y_offset := float((y_data as Dictionary).get("offset", (y_data as Dictionary).get("Offset", 0.0))) if y_data is Dictionary else 0.0
		return Vector2(parent_size.x * x_scale + x_offset, parent_size.y * y_scale + y_offset)

	func _get(property: StringName) -> Variant:
		var native_start := Time.get_ticks_usec()
		var result: Variant = _get_impl(property)
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null:
			engine._exclude_native_work(native_start)
			if engine._profile_native_enabled: engine._profile_native_access("get", property, native_start)
		return result

	# Ordinary animated BaseParts use the same coordinate and event paths as
	# the general dispatcher, without consulting unrelated service APIs.
	# Character proxies, custom face implementations and special classes
	# keep all of their existing handling below.
	func _is_ordinary_cframe_part(animation_class: String) -> bool:
		return node is MeshInstance3D and animation_class in ["Part", "MeshPart", "UnionOperation", "WedgePart", "CornerWedgePart", "TrussPart", "Seat", "VehicleSeat", "SpawnLocation"] and not bool(node.get_meta("bobux_character_part_proxy", false)) and not node.has_method("has_face_property")

	func _spatial_cframe_value() -> BobuxCFrame:
		var frame := _spatial_pose(node)
		frame.basis = frame.basis.orthonormalized()
		return BobuxCFrame.new(_godot_transform_to_roblox(frame))

	func _get_impl(property: StringName) -> Variant:
		if not is_instance_valid(node):
			return null
		var prop_str := str(property)
		var animation_class := str(node.get_meta("roblox_class", ""))
		if property == &"CFrame" and _is_ordinary_cframe_part(animation_class):
			return _spatial_cframe_value()
		if node is Camera3D and prop_str in ["CoordinateFrame", "focus"]:
			return _get_impl(&"CFrame" if prop_str == "CoordinateFrame" else &"Focus")
		if prop_str == "GetClosestPointOnSurface" and node is MeshInstance3D and RobloxClassCatalog.derives_from(animation_class, "BasePart"):
			return func(receiver: Variant = null, position: Variant = null) -> Variant:
				if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected BasePart receiver")
				if not position is Vector3 or not position.is_finite():
					return RobloxAttributePolicy.error_value("GetClosestPointOnSurface expects a finite Vector3")
				var frame := _godot_transform_to_roblox(_spatial_pose(node))
				return preload("res://addons/roblox_runtime/roblox_closest_surface.gd").query(node, frame, position, _stud_scale())
		if animation_class == "EncodingService" and prop_str in ["Base64Encode", "Base64Decode"]:
			return func(receiver: Variant = null, input: Variant = null) -> Variant:
				if receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected EncodingService receiver")
				if not input is PackedByteArray:
					return RobloxAttributePolicy.error_value("EncodingService:" + prop_str + " expects a buffer")
				var codec := preload("res://addons/roblox_runtime/roblox_encoding_base64.gd")
				var result := codec.encode(input) if prop_str == "Base64Encode" else codec.decode(input)
				if result.has("error"):
					return RobloxAttributePolicy.error_value(result.error)
				return result.bytes
		if prop_str == "GetAccessories" and RobloxClassCatalog.derives_from(animation_class, "Humanoid"):
			return func(receiver: Variant = null) -> Variant:
				if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected Humanoid receiver")
				var accessories: Array[BobuxInstance] = []
				for child in RobloxInstanceTree.children(RobloxInstanceTree.parent(node)):
					if _node_matches_roblox_class(child, "Accessory", true):
						accessories.append(BobuxInstance.wrap(child))
				return accessories
		if prop_str == "GetTouchingParts" and node is MeshInstance3D:
			return func(receiver: Variant = null) -> Variant:
				if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected BasePart receiver")
				return preload("res://addons/roblox_runtime/roblox_touching_parts.gd").query(node, BobuxInstance.wrap)
		if property in RobloxLocalization.PRIVATE: return null
		if RobloxLocalization.read_only(animation_class, prop_str) or (animation_class == "LocalizationTable" and prop_str == "SourceLocaleId"):
			return RobloxLocalization.read_locale(node, prop_str)
		if prop_str == "RootLocalizationTable" and RobloxLocalization.is_gui(animation_class):
			return RobloxLocalization.gui_root(node)
		if RobloxLocalization.method(animation_class, prop_str):
			return func(receiver: Variant = null, a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null, e: Variant = null) -> Variant:
				if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected %s receiver" % animation_class)
				var instance: Node = a.node if a is BobuxInstance and is_instance_valid(a.node) else null
				return RobloxLocalization.invoke(self, prop_str, [a,b,c,d,e], instance, BobuxInstance.wrap)
		if property == RobloxPathfinding.STATE: return null
		if animation_class == "Path" and node.has_meta(RobloxPathfinding.STATE):
			var state: RefCounted = node.get_meta(RobloxPathfinding.STATE)
			if prop_str == "Status": return state.status()
			if prop_str in ["Blocked", "Unblocked"]: return state.event(self, prop_str)
			if prop_str in RobloxPathfinding.METHODS:
				return func(receiver: Variant = null, a: Variant = null, b: Variant = null) -> Variant:
					return state.invoke(receiver, a, b, prop_str)
		if animation_class == "PathfindingModifier" and prop_str in ["PassThrough", "Label"]:
			var modifier_defaults: Variant = false if prop_str == "PassThrough" else ""
			return node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, modifier_defaults))
		if (animation_class == "Players" and prop_str in RobloxPlayerDirectory.METHODS) or (animation_class == "UserService" and prop_str == RobloxPlayerDirectory.BULK):
			return func(receiver: Variant = null, argument: Variant = null) -> Variant:
				if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
					return RobloxAttributePolicy.error_value("Expected %s receiver" % animation_class)
				if prop_str == RobloxPlayerDirectory.BULK: return RobloxPlayerDirectory.user_infos(node, argument)
				var result: Variant = RobloxPlayerDirectory.lookup(node, prop_str, argument)
				return BobuxInstance.wrap(result) if result is Node else result
		if animation_class == "UserInputService":
			if prop_str == "GamepadEnabled": return not Input.get_connected_joypads().is_empty()
			if prop_str in ["GamepadConnected", "GamepadDisconnected"]:
				if not node.has_meta(RobloxUserInputState.SLOTS):
					RobloxUserInputState.controller_slots(node, Input.get_connected_joypads())
				return _shared_event(prop_str)
			if prop_str in ["LastInputTypeChanged", "WindowFocused", "WindowFocusReleased", "TextBoxFocused", "TextBoxFocusReleased"]:
				return _shared_event(prop_str)
		if animation_class == "TextService":
			if prop_str == "GetTextSize": return Callable(self, "_text_service_size")
			if prop_str == "GetTextBoundsAsync": return Callable(self, "_text_service_bounds")
		if animation_class == "GetTextBoundsParams" and prop_str in RobloxTextMetrics.PARAMS:
			return RobloxTextMetrics.parameter(node, prop_str)
		if animation_class in RobloxTextMetrics.CONTROLS and node is Control:
			if prop_str in RobloxTextMetrics.READ_ONLY: return RobloxTextMetrics.read_control(node, prop_str)
			if prop_str in RobloxTextMetrics.OPTIONS: return RobloxTextMetrics.option(node, prop_str)
		if animation_class == "SurfaceAppearance" and property == &"Color":
			return RobloxSurfaceAppearance.as_color(node.get_meta("roblox_properties", {}).get("Color"))
		if animation_class == "ContentProvider" and property == &"RequestQueueSize":
			return node.get_meta(RobloxContentProvider.PendingMeta, {}).size()
		if animation_class == "DataStoreOptions":
			match prop_str:
				"AllScopes": return bool(node.get_meta("roblox_properties", {}).get(prop_str, false))
				"SetExperimentalFeatures": return _set_datastore_option_table.bind(&"_bobux_data_store_features")
		if animation_class == "DataStoreSetOptions":
			match prop_str:
				"SetMetadata": return _set_datastore_option_table.bind(&"_bobux_data_store_metadata")
				"GetMetadata":
					return func(_receiver: Variant = null) -> Dictionary:
						return node.get_meta("_bobux_data_store_metadata", {}).duplicate(true)
		if animation_class == "DataStoreGetOptions" and property == &"UseCache":
			return bool(node.get_meta("roblox_properties", {}).get(prop_str, true))
		if animation_class == "Workspace" and property == &"GetServerTimeNow":
			return _get_server_time_now
		if animation_class == "Lighting" and _is_lighting_service():
			match prop_str:
				"ClockTime": return _lighting_hours()
				"TimeOfDay": return LightingValues.clock_text(_lighting_hours())
				"GetMinutesAfterMidnight": return _get_lighting_minutes
				"GetSunDirection": return _get_lighting_sun_direction
				"SetMinutesAfterMidnight": return _set_lighting_minutes
		if animation_class == "NoCollisionConstraint" and property == &"Enabled":
			return bool(_stored_reference("Enabled")) if _stored_reference("Enabled") != null else true
		if property in [TELEPORT_DATA_META, RobloxRoomTicket.MEMBERSHIP_META, RobloxRoomTicket.JOIN_META, PREVIEW_GROUP_META, CLIENT_LOAD_META, DEFAULT_LOADING_REMOVED_META, TOPBAR_TRANSPARENCY_META, SERVER_CLOSING_META]: return null
		if property == RobloxCollisionGroups.DATA: return null
		if property == RobloxDataStoreRuntime.PREVIEW_RECORDS: return null
		if prop_str in ["CollisionGroup", "CollisionGroupId"] and RobloxClassCatalog.derives_from(animation_class, "BasePart"):
			var world := RobloxCollisionGroups.find_world(node)
			var groups := RobloxCollisionGroups.for_queries(world)
			var name_ := RobloxCollisionGroups.part_group(node, groups)
			return name_ if prop_str == "CollisionGroup" else (groups.id_for_name(name_) if groups != null else 0)
		if prop_str == "CanCollideWith" and RobloxClassCatalog.derives_from(animation_class, "BasePart"):
			return _can_collide_with
		if animation_class == "DataModel" and prop_str in ["PlaceId", "GameId", "JobId"]:
			var runtime_workspace: Node = node.get_service("Workspace")
			var location := NetworkManager.get_runtime_location(runtime_workspace) if is_instance_valid(runtime_workspace) else {"job_id": "", "place_id": 0}
			return location.job_id if prop_str == "JobId" else location.place_id
		if animation_class == "Player":
			match prop_str:
				"UserId", "userId":
					if node.has_meta("UserId"): return node.get_meta("UserId")
				"DisplayName": return RobloxPlayerDirectory.display_name(node)
				"DistanceFromCharacter":
					return func(receiver: Variant = null, point: Variant = null) -> Variant:
						if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node):
							return RobloxAttributePolicy.error_value("Expected Player receiver")
						if not point is Vector3 or not point.is_finite():
							return RobloxAttributePolicy.error_value("DistanceFromCharacter expects a finite Vector3")
						var character := _bound_character()
						if not is_instance_valid(character) or character.is_queued_for_deletion(): return 0.0
						var head := RobloxInstanceTree.find_child(character, "Head")
						if not head is Node3D: return 0.0
						var position: Variant = BobuxInstance.wrap(head)._get_impl(&"Position")
						return position.distance_to(point) if position is Vector3 else 0.0
				"HasVerifiedBadge": return is_same(node.get_meta("HasVerifiedBadge", false), true)
				"IsInGroup", "IsInGroupAsync", "GetRankInGroup", "GetRankInGroupAsync", "GetRoleInGroup", "GetRoleInGroupAsync":
					return _read_group_membership.bind(prop_str)
				"GetJoinData":
					return func(_receiver: Variant = null) -> Dictionary:
						return node.get_meta(RobloxRoomTicket.JOIN_META, {}).duplicate(true) if is_instance_valid(node) else {}
		if animation_class == "TeleportService" and prop_str in ["TeleportInitFailed", "LocalPlayerArrivedFromTeleport"]:
			return _shared_event(prop_str)
		if animation_class == "PlayerGui" and prop_str == "TopbarTransparencyChangedSignal":
			return _shared_event(prop_str)
		if animation_class == "TeleportAsyncResult" and prop_str in ["PrivateServerId", "ReservedServerAccessCode"]:
			return str(node.get_meta(prop_str, ""))
		if animation_class == "TeleportOptions":
			match prop_str:
				"GetTeleportData": return Callable(self, "_get_teleport_data")
				"SetTeleportData": return Callable(self, "_set_teleport_data")
				"ServerInstanceId", "ReservedServerAccessCode", "ReservedServerId", "VipServerId":
					var stored: Variant = _stored_reference(prop_str)
					return str(stored) if stored != null else ""
				"ShouldReserveServer", "ForcePublicServer":
					var stored: Variant = _stored_reference(prop_str)
					return stored if stored is bool else false
		if animation_class == "SelectionBox" and node.PROPERTIES.has(prop_str):
			return node.selection_property(prop_str)
		if animation_class in RobloxVelocityMover.CLASSES and node.has_method("mover_key"):
			var mover_key: String = node.mover_key(prop_str)
			if not mover_key.is_empty(): return node.mover_property(mover_key)
			if animation_class == "BodyVelocity" and prop_str in ["GetLastForce", "lastForce"]:
				# Roblox documents this deprecated method as always zero.
				return func(_receiver: Variant = null) -> Vector3: return Vector3.ZERO
		if animation_class == "HingeConstraint" and node.has_method("hinge_property"):
			if RobloxHingeConstraint.Defaults.has(prop_str) or prop_str in ["Active", "CurrentAngle"]:
				return node.hinge_property(prop_str)
		if animation_class == "Attachment":
			match prop_str:
				"CFrame": return BobuxCFrame.new(_attachment_local_frame())
				"Position": return _attachment_local_frame().origin
				"Orientation": return _attachment_local_frame().basis.get_euler(EULER_ORDER_YXZ) * (180.0 / PI)
				"Axis": return _attachment_local_frame().basis.x
				"SecondaryAxis": return _attachment_local_frame().basis.y
				"WorldCFrame": return BobuxCFrame.new(_godot_transform_to_roblox(_attachment_world_pose()))
				"WorldPosition": return _godot_point_to_roblox(_attachment_world_pose().origin)
				"WorldAxis": return _godot_direction_to_roblox(_attachment_world_pose().basis.x)
				"WorldSecondaryAxis": return _godot_direction_to_roblox(_attachment_world_pose().basis.y)
		if prop_str in ManifestAssets.CONTENT_KEYS:
			var authored: Dictionary = node.get_meta("roblox_properties", {}).get(ManifestAssets.ORIGINALS, {})
			if authored.has(prop_str): return authored[prop_str]
		if animation_class == "GuiService":
			match prop_str:
				"TopbarInset": return RobloxGuiInsets.as_lua_rect(_gui_inset_areas()[RobloxGuiInsets.TOPBAR])
				"GetGuiInset":
					return func(_receiver: Variant = null) -> Array:
						var areas := _gui_inset_areas()
						return [areas[RobloxGuiInsets.CORE].position, areas[RobloxGuiInsets.FULL].end - areas[RobloxGuiInsets.CORE].end]
				"GetInsetArea":
					return func(_receiver: Variant, selection: Variant) -> Variant:
						var area_index: Variant = RobloxAnimationClip.enum_value("ScreenInsets", selection)
						if area_index == null:
							return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Expected Enum.ScreenInsets")
						var areas := _gui_inset_areas()
						var rect := areas[int(area_index)]
						rect.position -= areas[RobloxGuiInsets.CORE].position
						return RobloxGuiInsets.as_lua_rect(rect)
				"MenuIsOpen": return bool(node.get_meta("_bobux_gui_menu_open", false))
				"MenuOpened", "MenuClosed": return _shared_event(prop_str)
				"IsTenFootInterface":
					return func(_receiver: Variant = null) -> bool: return OS.has_feature("console")
		if RobloxGuiValues.MEMBERS.has(prop_str) and RobloxGuiValues.applies(animation_class, prop_str):
			return RobloxGuiValues.read(prop_str, _stored_reference(prop_str))
		if prop_str == "ZIndexBehavior" and RobloxClassCatalog.derives_from(animation_class, "LayerCollector"):
			return preload("res://addons/roblox_runtime/roblox_live_gui.gd").z_index_behavior(node.get_meta("roblox_properties", {}))
		if animation_class == "ScreenGui":
			var gui_props: Dictionary = node.get_meta("roblox_properties", {})
			match prop_str:
				"ScreenInsets": return RobloxGuiInsets.mode(gui_props)
				"IgnoreGuiInset": return RobloxGuiInsets.mode(gui_props) != RobloxGuiInsets.CORE
				"ClipToDeviceSafeArea": return bool(gui_props.get(prop_str, true))
				"SafeAreaCompatibility":
					var compatibility: Variant = RobloxAnimationClip.enum_value(prop_str, gui_props.get(prop_str, 1))
					return 1 if compatibility == null else compatibility
		if prop_str == "SizeConstraint" and RobloxClassCatalog.derives_from(animation_class, "GuiObject"):
			var constraint: Variant = RobloxAnimationClip.enum_value(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, 0))
			return 0 if constraint == null else constraint
		if animation_class == "ScrollingFrame":
			var props: Dictionary = node.get_meta("roblox_properties", {})
			var gui := preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
			match prop_str:
				"CanvasPosition":
					return node.get_meta("_bobux_pending_canvas_position", node.get_meta("_bobux_canvas_position", gui._vector2_from_variant(props.get(prop_str), Vector2.ZERO)))
				"CanvasSize": return preload("res://addons/roblox_runtime/roblox_dimensions.gd").from_gui_record(props.get(prop_str), Vector2.ZERO) if props.has(prop_str) else preload("res://addons/roblox_runtime/roblox_dimensions.gd").from_gui_record({"y": {"scale": 2.0}}, Vector2.ZERO)
				"ScrollingEnabled": return bool(props.get(prop_str, true))
				"ScrollBarThickness": return int(props.get(prop_str, 12))
				"ScrollingDirection", "AutomaticCanvasSize":
					var domain := "AutomaticSize" if prop_str == "AutomaticCanvasSize" else prop_str
					var fallback := 0 if prop_str == "AutomaticCanvasSize" else 2
					var converted: Variant = RobloxAnimationClip.enum_value(domain, props.get(prop_str, fallback))
					return fallback if converted == null else converted
				"AbsoluteCanvasSize", "AbsoluteWindowSize":
					var reference: Variant = node.get_meta("bobux_gui_view", false)
					var view: ScrollContainer = reference.get_ref() as ScrollContainer if reference is WeakRef else null
					if not is_instance_valid(view): return Vector2.ZERO
					if prop_str == "AbsoluteCanvasSize": return view.get_meta("_bobux_absolute_canvas_size", Vector2.ZERO)
					var hbar := view.get_h_scroll_bar()
					var vbar := view.get_v_scroll_bar()
					return view.size - Vector2(vbar.size.x if vbar.visible else 0.0, hbar.size.y if hbar.visible else 0.0)
		if prop_str == "Style" and animation_class in ["TextButton", "ImageButton"]:
			return node.get_meta("Style", node.get_meta("roblox_properties", {}).get("Style", 0))
		if prop_str == "SetBubbleChatSettings" and animation_class == "Chat":
			return func(_receiver: Variant, settings: Variant):
				var root := node.get_parent()
				return RobloxBubbleChat.configure(root.get_workspace() if RobloxInstanceTree.is_root(root) else null, settings)
		if prop_str in ["Font", "FontFace"] and animation_class in ["TextLabel", "TextButton", "TextBox"]:
			var face := RobloxFontFace.record_from_properties(node.get_meta("roblox_properties", {}))
			return RobloxFontFace.legacy_enum(face) if prop_str == "Font" else RobloxFontFace.Value.new("Font", face)
		if prop_str in ["PlayerAdded", "PlayerRemoving"] and animation_class == "Players":
			return _shared_event(prop_str)
		if animation_class == "Team" and prop_str in ["PlayerAdded", "PlayerRemoved", "PlayerRemoving"]:
			return _shared_event("PlayerRemoved" if prop_str == "PlayerRemoving" else prop_str)
		var animation_method: Array = RobloxAnimationClip.HIERARCHY_METHODS.get(prop_str, [])
		if not animation_method.is_empty() and animation_method[0] == animation_class:
			return func(receiver: Variant, child: Variant = null):
				return _animation_clip_hierarchy(receiver, child, animation_method)
		if RobloxAnimationClip.PROPERTIES.get(animation_class, {}).has(prop_str):
			var saved: Variant = RobloxAnimationClip.property_value(node, prop_str)
			if RobloxAnimationClip.ENUM_PROPERTIES.has(prop_str):
				var scalar: Variant = RobloxAnimationClip.enum_value(RobloxAnimationClip.ENUM_PROPERTIES[prop_str], saved)
				return scalar if scalar != null else RobloxAnimationClip.PROPERTIES[animation_class][prop_str]
			if prop_str == "CFrame":
				var decoded: Variant = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(saved)
				if decoded is Transform3D:
					return BobuxCFrame.new(decoded)
				if saved is Dictionary:
					var importer := preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
					return BobuxCFrame.new(_godot_transform_to_roblox(importer._cframe_to_transform(saved, _stud_scale()), false))
				return BobuxCFrame.new()
			return saved
		if prop_str == "AnimationPlayed" and animation_class in ["Animator", "AnimationController", "Humanoid"]:
			return _shared_event(prop_str)
		if prop_str == "Transform" and animation_class == "Motor6D" and node.has_meta("_bobux_animated_motor_transform"):
			return BobuxCFrame.new(node.get_meta("_bobux_animated_motor_transform"))
		if prop_str == "AttributeChanged": return _shared_event("AttributeChanged")
		if node.get_meta("roblox_class", "") == "UIDragDetector" and node.has_method("has_drag_property"):
			match prop_str:
				"DragStart", "DragContinue", "DragEnd": return _shared_event(prop_str)
				"BoundingUI", "ReferenceUIInstance": return BobuxInstance.wrap(node.reference_node(prop_str))
				"GetReferencePosition": return func(_receiver: Variant = null): return node.reference_position()
				"GetReferenceRotation": return func(_receiver: Variant = null): return node.reference_rotation()
				_:
					if node.has_drag_property(prop_str):
						return node.property_value(prop_str)
		if node.get_meta("roblox_class", "") == "UIPageLayout" and node.has_method("current_page"):
			match prop_str:
				"CurrentPage": return BobuxInstance.wrap(node.current_page())
				"AbsoluteContentSize": return node.absolute_content_size()
				"PageEnter", "PageLeave", "Stopped": return _shared_event(prop_str)
				"Next": return func(_receiver: Variant = null): node.step(1)
				"Previous": return func(_receiver: Variant = null): node.step(-1)
				"JumpToIndex": return func(_receiver: Variant, index: int): node.jump_index(index)
				"JumpTo":
					return func(_receiver: Variant, page: Variant = null) -> Variant:
						if not node.jump_to(_node_from_instance_variant(page)):
							return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("UIPageLayout:JumpTo expects a visible sibling page")
						return null
				_:
					var layout_value: Variant = node.get_property_value(prop_str)
					if layout_value != null:
						return layout_value
		if animation_class == "UICorner" and (prop_str == "CornerRadius" or prop_str in RobloxGuiRuntimeClass.CORNER_PROPERTIES):
			var corner_key := "TopLeftRadius" if prop_str == "CornerRadius" else prop_str
			var corners: Dictionary = node.get_meta("roblox_properties", {})
			var raw: Variant = corners.get(corner_key, corners.get("CornerRadius"))
			return preload("res://addons/roblox_runtime/roblox_dimensions.gd").udim_from_gui_record(raw, 8)
		if node.has_method("has_face_property") and node.has_face_property(prop_str): return node.face_property(prop_str)
		if node is LineEdit and animation_class == "TextBox":
			match prop_str:
				"Focused", "FocusLost": return _shared_event(prop_str)
				"CaptureFocus": return Callable(self, "_capture_textbox_focus")
				"ReleaseFocus": return Callable(self, "_release_textbox_focus")
				"IsFocused": return Callable(self, "_is_textbox_focused")
		if animation_class in ["Sound", "SoundGroup"] and prop_str == "Volume":
			return RobloxSoundRuntime.Mix.number(node, prop_str)
		if animation_class == "Sound":
			match prop_str:
				"SoundGroup":
					var sound_group := RobloxSoundRuntime.Mix.route(node)
					return BobuxInstance.wrap(sound_group) if sound_group != null else null
				"RollOffMinDistance", "RollOffMaxDistance":
					return RobloxSoundRuntime.Mix.number(node, prop_str)
				"Play": return Callable(self, "_play_sound")
				"Stop": return Callable(self, "_stop_sound")
				"IsLoaded", "TimeLength":
					var stream := preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").loaded_stream(node)
					return stream != null if prop_str == "IsLoaded" else (stream.get_length() if stream != null else 0.0)
				"Loaded":
					preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)
					return _shared_event(prop_str)
		if node is GPUParticles3D and str(node.get_meta("roblox_class",""))=="ParticleEmitter" and prop_str in ["Lifetime","Speed","Size","Color","Transparency","Rotation","RotSpeed"]:
			var authored: Variant=_stored_reference(prop_str)
			if authored is Dictionary and authored.has("__bobux_attribute_type"): return preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(authored)
		if prop_str == "Gravity" and str(node.get_meta("roblox_class", "")) == "Workspace":
			return node.get_meta("Gravity", node.get_meta("roblox_properties", {}).get("Gravity", 196.2))
		if animation_class == "Workspace":
			if prop_str == "FallenPartsDestroyHeight": return preload("res://addons/roblox_runtime/roblox_workspace_fall_boundary.gd").height(node)
			if prop_str == "FallHeightEnabled": return preload("res://addons/roblox_runtime/roblox_workspace_fall_boundary.gd").enabled(node)
		if prop_str == "Move" and str(node.get_meta("roblox_class", "")) == "Humanoid":
			return Callable(self, "_humanoid_move")
		if prop_str == "Clear" and str(node.get_meta("roblox_class", "")) == "Terrain":
			return Callable(self, "_clear_terrain")
		if prop_str.to_lower() == "layers" and node.has_meta("_bobux_render_batch"):
			return node.get_meta("_bobux_render_batch")[2]
		if prop_str == "Terrain" and str(node.get_meta("roblox_class", "")) == "Workspace":
			var terrain_node := preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").terrain_for_workspace(node)
			return BobuxInstance.wrap(terrain_node) if terrain_node != null else null
		if prop_str == "Hit" and animation_class == "Explosion":
			return _shared_event(prop_str)
		if prop_str == "Ragdoll" and animation_class == "Humanoid":
			return _shared_event(prop_str)
		if prop_str in [
			"Button1Down", "Button1Up", "KeyDown", "KeyUp", "MouseButton1Down",
			"MouseButton1Up", "MouseButton1Click", "MouseButton2Click", "MouseEnter", "MouseLeave", "MouseClick", "Activated", "Equipped", "Unequipped", "Chatted", "Died",
			"Selected", "Deselected", "Deactivated", "InputBegan", "InputChanged",
			"InputEnded", "DeviceRotationChanged", "CharacterAdded", "Move", "Seated",
			"JumpRequest", "StateChanged", "Jumping", "FreeFalling", "DescendantAdded", "DescendantRemoving", "TouchMoved",
			"MoveToFinished", "HealthChanged", "StateEnabledChanged", "Ended", "CharacterRemoving",
			"TouchStarted", "TouchEnded", "Running", "GettingUp", "Climbing", "Swimming", "FallingDown", "PlatformStanding", "Strafing", "Triggered",
			"TriggerEnded", "PromptShown", "PromptHidden", "PromptTriggered", "PromptTriggerEnded",
			"PromptButtonHoldBegan", "PromptButtonHoldEnded",
			"PromptGamePassPurchaseFinished", "PromptProductPurchaseFinished",
			"PromptPurchaseFinished", "PromptBundlePurchaseFinished"
		]:
			return _shared_event(prop_str)
		if animation_class == "Model" and prop_str in ["GetScale", "ScaleTo", "TranslateBy"]:
			return func(receiver: Variant = null, argument: Variant = null) -> Variant:
				return _model_method(receiver, prop_str, argument)
		match prop_str:
			"CurrentCamera":
				if node.get_meta("roblox_class", "") == "ViewportFrame":
					if node.has_meta("_bobux_viewport_camera"):
						var assigned: Variant = node.get_meta("_bobux_viewport_camera")
						return assigned if assigned is BobuxInstance else null
					var camera_ref: Variant = (node.get_meta("roblox_properties", {}) as Dictionary).get("CurrentCamera")
					if camera_ref != null:
						for child in node.find_children("*", "Camera3D", true, false):
							if str(child.get_meta("roblox_ref", "")) == str(camera_ref):
								return BobuxInstance.wrap(child)
					return _resolve_instance_reference(camera_ref)
				var camera := node.get_viewport().get_camera_3d() if node.is_inside_tree() else null
				return BobuxInstance.wrap(camera) if camera != null else null
			"FieldOfViewMode", "DiagonalFieldOfView", "MaxAxisFieldOfView":
				if node is Camera3D and node.projection == Camera3D.PROJECTION_PERSPECTIVE:
					if prop_str == "FieldOfViewMode": return RobloxPerspectiveFov.mode(node)
					return RobloxPerspectiveFov.angle(node, 1 if prop_str == "DiagonalFieldOfView" else 2)
			"FieldOfView":
				if node is Camera3D:
					if not RobloxPerspectiveFov.snapshot(node).is_empty(): return RobloxPerspectiveFov.angle(node, 0)
					return node.fov
			"ViewportSize":
				if node is Camera3D:
					return RobloxCameraProjection.viewport_size(node)
			"NearPlaneZ":
				if node is Camera3D:
					return -node.near / _stud_scale()
			"Focus":
				if node is Camera3D:
					return BobuxCFrame.new(node.get_meta("bobux_camera_focus", Transform3D.IDENTITY))
			"Ambient", "LightColor", "LightDirection", "ImageColor3", "ImageTransparency":
				if node.get_meta("roblox_class", "") == "ViewportFrame":
					var viewport_api := preload("res://addons/roblox_runtime/roblox_viewport_frame.gd")
					return viewport_api.property_value(node.get_meta("roblox_properties", {}), prop_str)
			"WorldPivot":
				if animation_class == "Model":
					var assigned := _explicit_model_pivot()
					return assigned if assigned != null else GetModelCFrame()
				return _stored_cframe(prop_str)
			"C0", "C1", "Transform", "PivotOffset":
				return _stored_cframe(prop_str)
			"PrimaryPart", "Part0", "Part1", "Attachment0", "Attachment1", "Adornee", "RespawnLocation", "Team", "Occupant", "SeatPart", "WalkToPart":
				if prop_str == "Team" and animation_class == "Player": return _player_team()
				var stored: Variant = _stored_reference(prop_str)
				return _resolve_instance_reference(stored, prop_str == "PrimaryPart")
			"Neutral":
				if animation_class == "Player": return bool(node.get_meta("Neutral", true))
			"KeyboardEnabled", "MouseEnabled":
				return not OS.has_feature("mobile")
			"TouchEnabled":
				return DisplayServer.is_touchscreen_available()
			"Name":
				return RobloxInstanceTree.name_of(node)
			"ClassName", "className":
				if node is Camera3D:
					return str(node.get_meta("roblox_class", "Camera"))
				return str(node.get_meta("roblox_class", node.get_meta("shape_type", node.get_class())))
			"Archivable":
				return _clone_archivable(node)
			"userId":
				return _get(&"UserId")
			"Disabled":
				return not preload("res://addons/roblox_runtime/roblox_script_execution.gd").enabled(node)
			"Source":
				return str(node.get_meta("code", node.get_meta("lua_source", "")))
			"DataReady":
				return str(node.get_meta("roblox_class", "")) == "Player"
			"AbsoluteRotation":
				if node is Control and RobloxClassCatalog.derives_from(animation_class, "GuiBase2d"):
					return preload("res://addons/roblox_runtime/roblox_live_gui.gd").absolute_rotation(node)
			"AbsoluteSize":
				return preload("res://addons/roblox_runtime/roblox_live_gui.gd").absolute_rect(node).size if node is Control else Vector2.ZERO
			"AbsolutePosition":
				return preload("res://addons/roblox_runtime/roblox_live_gui.gd").absolute_rect(node).position if node is Control else Vector2.ZERO
			"Parent":
				var p := RobloxInstanceTree.parent(node)
				return BobuxInstance.wrap(p) if p else null
			"Value":
				if str(node.get_meta("roblox_class", "")) == "ObjectValue":
					return _resolve_instance_reference(_stored_reference("Value"))
				if node.has_meta("Value"):
					return node.get_meta("Value")
				if node.has_meta("value"):
					return node.get_meta("value")
				# Value objects created by the data model may have no authored field.
				match animation_class:
					"RayValue": return BobuxRay.new()
					"CFrameValue": return BobuxCFrame.new()
					"Color3Value": return Color.BLACK
					"BrickColorValue": return preload("res://addons/roblox_runtime/roblox_brick_color.gd").value(194)
					"Vector3Value": return Vector3.ZERO
					"StringValue", "BinaryStringValue": return ""
					"NumberValue", "IntValue": return 0
					"BoolValue": return false
				return null
			"Position":
				if node is Node3D:
					return _godot_point_to_roblox(_spatial_pose(node).origin)
				if node is Control:
					return preload("res://addons/roblox_runtime/roblox_dimensions.gd").from_gui_record((node.get_meta("roblox_properties",{}) as Dictionary).get("Position"),(node as Control).position)
			"Rotation", "Orientation":
				if node is Control and prop_str == "Rotation":
					return (node.get_meta("roblox_properties", {}) as Dictionary).get("Rotation", (node as Control).rotation_degrees)
				if node is Node3D and (prop_str == "Rotation" or node is MeshInstance3D):
					var roblox_basis := _godot_transform_to_roblox(_spatial_pose(node)).basis
					var order := EULER_ORDER_YXZ if prop_str == "Orientation" else EULER_ORDER_XYZ
					return roblox_basis.get_euler(order) * (180.0 / PI)
			"CFrame":
				if node is Camera3D and RobloxCameraProjection.is_current(node):
					return BobuxCFrame.new(_camera_render_frame(false))
				if node is Node3D:
					return _spatial_cframe_value()
			"Velocity", "AssemblyLinearVelocity":
				if bool(node.get_meta("bobux_character_part_proxy", false)):
					var assembly := _character_body()
					if assembly != null:
						return _godot_velocity_to_roblox(assembly.velocity)
				if node is CharacterBody3D:
					return _godot_velocity_to_roblox((node as CharacterBody3D).velocity)
				if node is RigidBody3D:
					return _godot_velocity_to_roblox((node as RigidBody3D).linear_velocity)
				var physics_body := preload("res://addons/roblox_runtime/roblox_part_physics.gd").body_for(node)
				if physics_body != null:
					return _godot_velocity_to_roblox(physics_body.linear_velocity)
				var stored_velocity: Variant = node.get_meta("velocity", Vector3.ZERO)
				return _godot_velocity_to_roblox(stored_velocity as Vector3) if stored_velocity is Vector3 else Vector3.ZERO
			"RotVelocity", "AssemblyAngularVelocity":
				var body := PublishedPartPhysics.body_for(node)
				if body != null:
					return body.angular_velocity * Vector3(-1.0, -1.0, 1.0)
				return node.get_meta("RotVelocity", Vector3.ZERO)
			"Size":
				if node is GPUParticles3D: return preload("res://addons/roblox_runtime/roblox_particles.gd").property(node, "Size", 5.0)
				if node is MeshInstance3D:
					return preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").read(node,_stud_scale())
				if node is Node3D:
					if _is_player_part_proxy() and not node.has_meta("_bobux_part_size_written") and (node as Node3D).scale.is_equal_approx(Vector3.ONE):
						var metric: Variant = node.get_meta("Size", null)
						if metric is Vector3 and metric.is_finite():
							return metric
					return (node as Node3D).scale.abs() / _stud_scale()
				if node is Control:
					return preload("res://addons/roblox_runtime/roblox_dimensions.gd").from_gui_record((node.get_meta("roblox_properties",{}) as Dictionary).get("Size"),(node as Control).size)
			"Text":
				if node is Button:
					return (node as Button).text
				if node is Label:
					return (node as Label).text
				if node is LineEdit:
					return (node as LineEdit).text
			"Visible":
				if node is Control:
					return (node as Control).visible
				return BobuxInstance.wrap(RobloxInstanceTree.find_child(node, prop_str))
			"Enabled":
				if str(node.get_meta("roblox_class","")) in ["Script","LocalScript"]:
					return preload("res://addons/roblox_runtime/roblox_script_execution.gd").enabled(node)
				if str(node.get_meta("roblox_class","")) in ["Tool","HopperBin"]:
					return bool(node.get_meta("Enabled",node.get_meta("roblox_properties",{}).get("Enabled",true)))
				if str(node.get_meta("roblox_class","")) in preload("res://addons/roblox_runtime/roblox_joint_graph.gd").RIGID:
					return bool(node.get_meta("Enabled",node.get_meta("roblox_properties",{}).get("Enabled",true)))
				if node is BaseButton:
					return not (node as BaseButton).disabled
				if node is GPUParticles3D:
					return (node as GPUParticles3D).emitting
				if node is Light3D:
					return (node as Light3D).visible
				if node is AudioStreamPlayer3D:
					return (node as AudioStreamPlayer3D).playing
				return (node as Control).visible if node is Control else true
			"Anchored":
				return node.get_meta("anchored", node.get_meta("Anchored", node.get_meta("roblox_properties", {}).get("Anchored", true)))
			"CanCollide":
				return node.get_meta("can_collide", node.get_meta("CanCollide", node.get_meta("roblox_properties", {}).get("CanCollide", true)))
			"CanQuery", "CanTouch":
				return node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, true))
			"Transparency":
				return node.get_meta("transparency", 0.0)
			"Shape":
				if node is MeshInstance3D:
					var properties: Dictionary = node.get_meta("roblox_properties", {})
					return properties.get("Shape", properties.get("shape", 1))
			"BrickColor":
				if node is MeshInstance3D:
					return preload("res://addons/roblox_runtime/roblox_brick_color.gd").value(preload("res://addons/roblox_runtime/roblox_brick_color.gd").nearest(_get_impl(&"Color")))
				return preload("res://addons/roblox_runtime/roblox_brick_color.gd").value(1)
			"TeamColor":
				if animation_class in ["Team", "Player", "SpawnLocation"]:
					var stored: Variant = _stored_reference(prop_str)
					var brick_color = preload("res://addons/roblox_runtime/roblox_brick_color.gd")
					return stored if preload("res://addons/roblox_runtime/roblox_dimensions.gd").is_kind(stored, "BrickColor") else brick_color.construct(194 if stored == null else stored)
				return BobuxInstance.wrap(RobloxInstanceTree.find_child(node, prop_str))
			"Material":
				if node is MeshInstance3D:
					var stored: Variant = node.get_meta("Material", node.get_meta("roblox_properties", {}).get("Material", node.get_meta("material_type", "Plastic")))
					var name_: String = preload("res://addons/rbxl_importer/material_cache.gd").resolve_material_enum(stored).name
					return preload("res://addons/rbxl_importer/material_cache.gd").NAMED_MATERIAL_ENUMS.get(name_, 256)
			"Color":
				if node is Light3D:
					return (node as Light3D).light_color
				if node is GPUParticles3D:
					var particle_material := (node as GPUParticles3D).process_material as ParticleProcessMaterial
					if particle_material != null:
						return particle_material.color
				if node is MeshInstance3D:
					if node.has_meta("bobux_color"): return node.get_meta("bobux_color")
					var props: Dictionary = node.get_meta("roblox_properties", {})
					if props.has("Color") or props.has("BrickColor"): return preload("res://addons/rbxl_importer/material_cache.gd").part_color_from_properties(props)
					var mat := node.get_active_material(0) as StandardMaterial3D
					if mat:
						if mat.has_meta("bobux_neon_source_color"): return mat.get_meta("bobux_neon_source_color")
						return mat.albedo_color
				return Color.WHITE
			"LocalPlayer":
				var local_player := node.get_node_or_null("LocalPlayer")
				return BobuxInstance.wrap(local_player) if local_player else null
			"Backpack", "PlayerGui":
				var named_child := node.get_node_or_null(prop_str)
				return BobuxInstance.wrap(named_child) if named_child else null
			"Character":
				var character := _bound_character()
				return BobuxInstance.wrap(character) if character else null
			"Health":
				if animation_class != "Humanoid" and not node is CharacterBody3D:
					var child := RobloxInstanceTree.find_child(node, prop_str)
					if child != null: return BobuxInstance.wrap(child)
				var health_body := _character_body()
				if health_body != null and health_body.has_method("get_humanoid_health"):
					return health_body.call("get_humanoid_health")
				if health_body != null and health_body.has_method("get_health"):
					return health_body.call("get_health")
				return node.get_meta("Health", 100.0)
			"MaxHealth":
				var max_health_body := _character_body()
				if max_health_body != null and max_health_body.has_method("get_humanoid_max_health"):
					return max_health_body.call("get_humanoid_max_health")
				if max_health_body != null and max_health_body.has_method("get_max_health"):
					return max_health_body.call("get_max_health")
				return node.get_meta("MaxHealth", 100.0)
			"WalkSpeed":
				var walk_body := _character_body()
				if walk_body != null and walk_body.has_method("get_humanoid_walk_speed"):
					return walk_body.call("get_humanoid_walk_speed")
				return walk_body.get("move_speed") if walk_body != null else node.get_meta("WalkSpeed", 16.0)
			"JumpPower":
				var jump_body := _character_body()
				if jump_body != null and jump_body.has_method("get_humanoid_jump_power"):
					return jump_body.call("get_humanoid_jump_power")
				return jump_body.get("jump_velocity_setting") if jump_body != null else node.get_meta("JumpPower", 50.0)
			"JumpHeight":
				return node.get_meta("JumpHeight", 7.2)
			"UseJumpPower":
				return node.get_meta("UseJumpPower", true)
			"MoveDirection":
				if str(node.get_meta("roblox_class", "")) == "Humanoid":
					var move_body := _character_body()
					if move_body != null and move_body.has_method("get_humanoid_move_direction"):
						return _godot_direction_to_roblox(move_body.call("get_humanoid_move_direction"))
					return Vector3.ZERO
				return _stored_reference(prop_str)
			"HipHeight":
				return node.get_meta("HipHeight", node.get_meta("roblox_properties", {}).get("HipHeight", 0.0))
			"RootPart":
				if str(node.get_meta("roblox_class", "")) == "Humanoid":
					var root_part := node.get_parent().get_node_or_null("HumanoidRootPart") if node.get_parent() != null else null
					return BobuxInstance.wrap(root_part) if root_part != null else null
				return _stored_reference(prop_str)
			"MaxSlopeAngle":
				return node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, 89.0))
			"CameraOffset":
				return node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, Vector3.ZERO))
			"RigType":
				var rig: Variant = node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, 0))
				return {"R6": 0, "R15": 1}.get(rig, 0) if rig is String else rig
			"AutoJumpEnabled", "BreakJointsOnDeath", "RequiresNeck":
				return node.get_meta(prop_str, node.get_meta("roblox_properties", {}).get(prop_str, true))
			"Jump":
				return node.get_meta("Jump", false)
			"PlatformStand", "Sit", "AutoRotate":
				if prop_str == "Sit" and str(node.get_meta("roblox_class", "")) in ["Seat", "VehicleSeat"]:
					return Callable(self, "_seat_sit")
				return node.get_meta(prop_str, false if prop_str != "AutoRotate" else true)
			"TimeOfDay":
				return node.get_meta("TimeOfDay", "14:00:00")
			"ClockTime":
				return node.get_meta("ClockTime", 14.0)
			"Brightness":
				if node is Light3D: return (node as Light3D).light_energy
				return _stored_reference(prop_str)
			"Range":
				if node is OmniLight3D: return (node as OmniLight3D).omni_range / _stud_scale()
				if node is SpotLight3D: return (node as SpotLight3D).spot_range / _stud_scale()
				return _stored_reference(prop_str)
			_:
				# Roblox exposes the full cone; Godot stores its angular radius.
				if prop_str == "Angle" and animation_class == "SpotLight" and node is SpotLight3D:
					return (node as SpotLight3D).spot_angle * 2.0
				var direct_child := RobloxInstanceTree.find_child(node, prop_str)
				if direct_child != null:
					return BobuxInstance.wrap(direct_child)
				if node.has_meta(prop_str):
					return node.get_meta(prop_str)
				var properties: Dictionary = node.get_meta("roblox_properties", {}) if node.get_meta("roblox_properties", {}) is Dictionary else {}
				if properties.has(prop_str): return properties[prop_str]
				for key_variant in properties.keys():
					if str(key_variant).nocasecmp_to(prop_str) == 0:
						return properties[key_variant]
				if node.has_meta(DeferredPartProperties.STORE_KEY):
					# A query for an uncommon property must not promote the
					# complete imported row to live memory on every clone.
					var archived := DeferredPartProperties.read_on_node(node)
					for key in archived:
						if str(key).nocasecmp_to(prop_str) == 0:
							return archived[key]
				var native_class := node.get_class()
				# Metadata, theme overrides and blend shapes are dynamic native
				# properties. Never negative-cache those or script-defined fields.
				if node.get_script() == null and FIXED_PROPERTY_CLASSES.has(native_class) and not "/" in prop_str:
					if not _native_property_names.has(native_class):
						var names := {}
						for info in ClassDB.class_get_property_list(native_class):
							var name: String = info.name
							var lower := name.to_lower()
							if not names.has(lower): names[lower] = name
						_native_property_names[native_class] = names
					var native_name := str(_native_property_names[native_class].get(prop_str.to_lower(), ""))
					return node.get(native_name) if not native_name.is_empty() else null
				for property_info_variant in node.get_property_list():
					if not (property_info_variant is Dictionary):
						continue
					var native_name := str((property_info_variant as Dictionary).get("name", ""))
					if native_name.nocasecmp_to(prop_str) == 0:
						return node.get(native_name)
		return null

	func _resolve_instance_reference(value: Variant, prefer_descendant: bool = false) -> BobuxInstance:
		if value is BobuxInstance: return value if is_instance_valid(value.node) else null
		if value is Node: return BobuxInstance.wrap(value) if is_instance_valid(value) else null
		if value == null or str(value) in ["", "-1", "<null>"]: return null
		var ref := str(int(value)) if value is float else str(value)
		var cursor := node
		while cursor != null:
			var refs: Dictionary = cursor.get_meta("_bobux_clone_refs", {})
			if refs.has(ref):
				var target: Variant = instance_from_id(int(refs[ref]))
				return BobuxInstance.wrap(target) if is_instance_valid(target) else null
			cursor = cursor.get_parent()
		if prefer_descendant:
			# PrimaryPart belongs to its Model. Check that subtree before indexing
			# the whole place, especially when a script clones many staged models.
			var pending := RobloxInstanceTree.children(node)
			while not pending.is_empty():
				var child: Node = pending.pop_back()
				if str(child.get_meta("roblox_ref", "")) == ref:
					return BobuxInstance.wrap(child)
				pending.append_array(RobloxInstanceTree.children(child))
		if node.is_inside_tree():
			var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
			var target: Node = engine.find_instance_by_ref(node, ref) if engine != null else null
			if target != null: return BobuxInstance.wrap(target)
		return null

	func _stored_reference(key: String) -> Variant:
		return node.get_meta(key) if node.has_meta(key) else node.get_meta("roblox_properties", {}).get(key)

	func _set_teleport_data(receiver_or_value: Variant = null, value: Variant = null) -> void:
		var payload: Variant = value if receiver_or_value == self else receiver_or_value
		node.set_meta(TELEPORT_DATA_META, payload.duplicate(true) if payload is Array or payload is Dictionary else payload)

	func _get_teleport_data(_receiver: Variant = null) -> Variant:
		var payload: Variant = node.get_meta(TELEPORT_DATA_META) if node.has_meta(TELEPORT_DATA_META) else null
		return payload.duplicate(true) if payload is Array or payload is Dictionary else payload

	func _read_group_membership(receiver: Variant, group_id: Variant, method: String) -> Variant:
		if receiver != self or not RobloxRoomTicket.Encoding._safe_integer(group_id) or int(group_id) <= 0:
			return RobloxAttributePolicy.error_value("Player.%s expects a Player and a positive group ID" % method)
		var groups: Dictionary = node.get_meta(RobloxRoomTicket.MEMBERSHIP_META, {}) if is_instance_valid(node) else {}
		var membership: Array = groups.get(int(group_id), [0, "Guest"])
		if method.begins_with("GetRank"): return membership[0]
		if method.begins_with("GetRole"): return membership[1]
		return int(membership[0]) > 0

	func _stored_cframe(key: String) -> BobuxCFrame:
		var raw: Variant = _stored_reference(key)
		if raw is BobuxCFrame: return raw
		var decoded: Variant = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(raw)
		if decoded is Transform3D: return BobuxCFrame.new(decoded)
		if raw is Dictionary:
			var importer := preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
			return BobuxCFrame.new(_godot_transform_to_roblox(importer._cframe_to_transform(raw, _stud_scale()), false))
		return BobuxCFrame.new()

	func _player_team() -> BobuxInstance:
		if bool(node.get_meta("Neutral", true)): return null
		var players := node.get_parent()
		var model := players.get_parent() if players != null else null
		if not RobloxInstanceTree.is_root(model): return null
		var teams: Node = model.get_service("Teams")
		if teams == null: return null
		var brick := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
		var color := brick.number(_stored_reference("TeamColor"))
		for candidate in teams.get_children():
			if candidate.is_queued_for_deletion() or str(candidate.get_meta("roblox_class", "")) != "Team": continue
			if brick.number(candidate.get_meta("TeamColor", candidate.get_meta("roblox_properties", {}).get("TeamColor", 194))) == color:
				return BobuxInstance.wrap(candidate)
		return null

	func _set_player_team_property(key: String, value: Variant) -> bool:
		var brick := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
		var old_team := _player_team()
		var old_color := brick.number(_stored_reference("TeamColor"))
		var was_neutral := bool(node.get_meta("Neutral", true))
		var color := old_color
		var neutral := was_neutral
		match key:
			"Team":
				var team := _node_from_instance_variant(value)
				if value != null and (team == null or str(team.get_meta("roblox_class", "")) != "Team"): return false
				neutral = team == null
				if team != null: color = brick.number(BobuxInstance.wrap(team)._get(&"TeamColor"))
			"TeamColor":
				if value == null: return false
				color = brick.number(value)
			"Neutral":
				if not value is bool: return false
				neutral = value
		node.set_meta("TeamColor", color)
		node.set_meta("Neutral", neutral)
		_publish_team_membership(old_team)
		if color != old_color: _notify_property_changed("TeamColor")
		if neutral != was_neutral: _notify_property_changed("Neutral")
		return true

	func _publish_team_membership(previous: BobuxInstance) -> void:
		var team := _player_team()
		# Keep the replicated referent for earlier peers. Membership itself
		# is resolved from Neutral and TeamColor as other clients join.
		node.set_meta("Team", team)
		if previous == team: return
		if previous != null: previous.PlayerRemoved.Fire(self)
		if team != null: team.PlayerAdded.Fire(self)
		_notify_property_changed("Team")

	func _gui_inset_areas() -> Array[Rect2]:
		if node.has_meta(RobloxGuiInsets.AREAS_META): return node.get_meta(RobloxGuiInsets.AREAS_META)
		if not node.is_inside_tree(): return [Rect2(), Rect2(), Rect2(), Rect2()]
		return RobloxGuiInsets.measure(node.get_viewport())

	func _set(property: StringName, value: Variant) -> bool:
		var native_start := Time.get_ticks_usec()
		var result: bool = _set_impl(property, value)
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null:
			engine._exclude_native_work(native_start)
			if engine._profile_native_enabled: engine._profile_native_access("set", property, native_start)
		return result

	func _write_spatial_cframe_value(target_frame: Transform3D) -> bool:
		target_frame.basis = target_frame.basis.scaled_local(_spatial_pose(node).basis.get_scale())
		_write_spatial_pose(node, target_frame)
		_notify_property_changed("CFrame")
		return true

	func _set_impl(property: StringName, value: Variant) -> bool:
		if not is_instance_valid(node):
			return false
		var prop_str := str(property)
		var animation_class := str(node.get_meta("roblox_class", ""))
		if property == &"CFrame" and value is BobuxCFrame and _is_ordinary_cframe_part(animation_class):
			# Perform the same detach as the generic property dispatcher before
			# touching geometry. Shared notification still updates physics,
			# replication, spatial queries and Changed events in original order.
			if node.has_meta("_bobux_render_batch"):
				preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach(node)
			elif node.has_meta("_bobux_contains_render_batches"):
				preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)
			return _write_spatial_cframe_value(_roblox_transform_to_godot((value as BobuxCFrame).transform))
		if animation_class == "Player" and prop_str in ["UserId", "userId", "HasVerifiedBadge"]: return false
		if animation_class == "Sound" and prop_str == "SoundGroup":
			if value != null and (not value is BobuxInstance or not is_instance_valid(value.node)): return false
			var sound_group: Node = value.node if value != null else null
			var prior_route: Variant = RobloxSoundRuntime.Mix.raw(node, prop_str)
			if not RobloxSoundRuntime.Mix.assign(node, sound_group): return false
			if prior_route != RobloxSoundRuntime.Mix.raw(node, prop_str): _notify_property_changed(prop_str)
			return true
		if (animation_class in ["Sound", "SoundGroup"] and prop_str == "Volume") or (animation_class == "Sound" and prop_str in ["RollOffMinDistance", "RollOffMaxDistance"]):
			if not (value is float or value is int) or not is_finite(float(value)) or value < 0: return false
			if prop_str == "Volume" and value > 10: return false
			if prop_str == "RollOffMinDistance" and value > RobloxSoundRuntime.Mix.number(node, "RollOffMaxDistance"): return false
			if prop_str == "RollOffMaxDistance" and value < RobloxSoundRuntime.Mix.number(node, "RollOffMinDistance"): return false
			var previous_level := RobloxSoundRuntime.Mix.number(node, prop_str)
			if not RobloxSoundRuntime.Mix.set_value(node, prop_str, float(value)): return false
			if previous_level != float(value): _notify_property_changed(prop_str)
			return true
		if animation_class == "Lighting" and prop_str in ["ClockTime", "TimeOfDay"]:
			return _write_lighting_time(prop_str, value)
		if node is Camera3D and prop_str in ["CoordinateFrame", "focus"]:
			if not value is BobuxCFrame: return false
			return _set_impl(&"CFrame" if prop_str == "CoordinateFrame" else &"Focus", value)
		if node is MeshInstance3D and prop_str in ["Rotation", "Orientation"]:
			if not value is Vector3 or not value.is_finite(): return false
			var order := EULER_ORDER_YXZ if prop_str == "Orientation" else EULER_ORDER_XYZ
			var rotation := Basis.from_euler((value as Vector3) * (PI / 180.0), order)
			var pose := _godot_transform_to_roblox(_spatial_pose(node))
			if pose.basis.is_equal_approx(rotation): return true
			pose.basis = rotation
			# Use the common world-space CFrame writer. A local Node3D.basis
			# assignment rotates a second time under a rotated Model.
			if not _set_impl(&"CFrame", BobuxCFrame.new(pose)): return false
			for alias in ["Orientation", "Rotation"]:
				_emit_shared_event("PropertyChanged_" + alias, [])
				_emit_shared_event("Changed", [alias])
			return true
		if property in RobloxLocalization.PRIVATE or RobloxLocalization.read_only(animation_class, prop_str): return false
		if animation_class == "LocalizationTable" and prop_str == "SourceLocaleId":
			var before_locale := RobloxLocalization.read_locale(node, prop_str)
			if not RobloxLocalization.write_source(node, value): return false
			if before_locale != RobloxLocalization.read_locale(node, prop_str): _notify_property_changed(prop_str)
			return true
		if prop_str == "RootLocalizationTable" and RobloxLocalization.is_gui(animation_class):
			if value != null and (not value is BobuxInstance or not is_instance_valid(value.node) or value.node.get_meta("roblox_class", "") != "LocalizationTable"): return false
			if RobloxLocalization.gui_root(node) == value: return true
			node.set_meta(RobloxLocalization.ROOT_TABLE, value)
			_notify_property_changed(prop_str)
			return true
		if property == RobloxPathfinding.STATE or (animation_class == "Path" and prop_str == "Status"): return false
		if animation_class == "PathfindingModifier" and prop_str in ["PassThrough", "Label"]:
			if (prop_str == "PassThrough" and not value is bool) or (prop_str == "Label" and not value is String): return false
			if _get_impl(property) == value: return true
			var saved: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			saved[prop_str] = value
			node.set_meta("roblox_properties", saved)
			node.set_meta(property, value)
			_notify_property_changed(prop_str)
			return true
		if animation_class == "GetTextBoundsParams" and prop_str in RobloxTextMetrics.PARAMS:
			if not RobloxTextMetrics.valid_parameter(prop_str, value): return false
			var before_param: Variant = RobloxTextMetrics.parameter(node, prop_str)
			if prop_str == "Font" and value.__eq(null, before_param): return true
			if prop_str != "Font" and before_param == value: return true
			RobloxTextMetrics.store(node, prop_str, value)
			_notify_property_changed(prop_str)
			return true
		if animation_class in RobloxTextMetrics.CONTROLS and node is Control:
			if prop_str in RobloxTextMetrics.READ_ONLY: return false
			if prop_str in RobloxTextMetrics.OPTIONS:
				if not RobloxTextMetrics.valid_parameter(prop_str, value): return false
				if RobloxTextMetrics.option(node, prop_str) == value: return true
				RobloxTextMetrics.apply_option(node, prop_str, value)
				_notify_property_changed(prop_str)
				return true
		if animation_class == "Model" and prop_str == "WorldPivot" and node is Node3D:
			if not value is BobuxCFrame or not value.transform.is_finite(): return false
			# Setting the pivot must not move any BaseParts. Store a local offset
			# so it continues to follow a parent model that is moved later.
			var pivot := _roblox_transform_to_godot(value.transform)
			node.set_meta(ModelScaling.PIVOT, _spatial_pose(node).affine_inverse() * pivot)
			_notify_property_changed("WorldPivot")
			return true
		if animation_class == "SurfaceAppearance" and prop_str == "Color":
			if not value is Color or not is_finite(value.r) or not is_finite(value.g) or not is_finite(value.b): return false
			if _get_impl(property) == value: return true
			var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			props[prop_str] = [value.r, value.g, value.b]
			node.set_meta("roblox_properties", props)
			RobloxSurfaceAppearance.configure(node)
			_notify_property_changed(prop_str)
			return true
		if animation_class == "NoCollisionConstraint" and prop_str in ["Enabled", "Part0", "Part1"]:
			if prop_str == "Enabled":
				if not value is bool: return false
			elif value != null and (not value is BobuxInstance or not value.IsA("BasePart")):
				return false
			if _get_impl(property) == value: return true
			var authored: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			authored[prop_str] = value
			node.set_meta("roblox_properties", authored)
			if node.has_meta(prop_str): node.remove_meta(prop_str)
			if node.has_method("refresh_constraint"): node.refresh_constraint()
			_notify_property_changed(prop_str)
			return true
		if property in [TELEPORT_DATA_META, RobloxRoomTicket.MEMBERSHIP_META, RobloxRoomTicket.JOIN_META, PREVIEW_GROUP_META, CLIENT_LOAD_META, DEFAULT_LOADING_REMOVED_META, TOPBAR_TRANSPARENCY_META, SERVER_CLOSING_META, RobloxDataStoreRuntime.PREVIEW_RECORDS]: return false
		if property == RobloxCollisionGroups.DATA: return false
		if prop_str in ["CollisionGroup", "CollisionGroupId"] and RobloxClassCatalog.derives_from(animation_class, "BasePart"):
			var groups := RobloxCollisionGroups.for_queries(RobloxCollisionGroups.find_world(node))
			if prop_str == "CollisionGroupId":
				if not (value is int or value is float) or not is_finite(float(value)): return false
				var id := int(value)
				value = groups.name_for_id(id) if groups != null else (RobloxCollisionGroups.DEFAULT if id == 0 else "")
			if not value is String: return false
			if value.is_empty() or RobloxCollisionGroups.part_group(node, groups) == value: return true
			if not RobloxCollisionGroups.name_error(value, true).is_empty(): return false
			var authored: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			authored["CollisionGroup"] = value
			authored.erase("CollisionGroupId")
			node.set_meta("roblox_properties", authored)
			_notify_property_changed("CollisionGroup")
			return true
		if animation_class == "DataModel" and prop_str in ["PlaceId", "GameId", "JobId"]: return false
		if animation_class == "TeleportAsyncResult" and prop_str in ["PrivateServerId", "ReservedServerAccessCode"]: return false
		if animation_class == "TeleportOptions":
			if prop_str in ["ServerInstanceId", "ReservedServerAccessCode", "ReservedServerId", "VipServerId"] and not value is String: return false
			if prop_str in ["ShouldReserveServer", "ForcePublicServer"] and not value is bool: return false
		if animation_class == "Player" and prop_str in ["Team", "TeamColor", "Neutral"]:
			return _set_player_team_property(prop_str, value)
		if animation_class == "SelectionBox" and prop_str == "Adornee":
			var target := _node_from_instance_variant(value)
			if value != null and not target is Node3D: return false
			var previous := _resolve_instance_reference(_stored_reference(prop_str))
			if (previous.node if previous != null else null) == target: return true
		if animation_class == "SelectionBox" and node.PROPERTIES.has(prop_str):
			var before: Variant = node.selection_property(prop_str)
			if not node.set_selection_property(prop_str, value): return false
			if before != node.selection_property(prop_str): _notify_property_changed(prop_str)
			return true
		if animation_class in RobloxVelocityMover.CLASSES and node.has_method("mover_key"):
			var mover_key: String = node.mover_key(prop_str)
			if not mover_key.is_empty():
				var old: Variant = node.mover_property(mover_key)
				if not node.write_mover_property(mover_key, value): return false
				if old != node.mover_property(mover_key): _notify_property_changed(mover_key)
				return true
		if animation_class == "HingeConstraint" and node.has_method("refresh_hinge"):
			if prop_str in ["Active", "CurrentAngle"]: return false
			if RobloxHingeConstraint.Defaults.has(prop_str) or prop_str in ["Attachment0", "Attachment1"]:
				if prop_str == "ActuatorType":
					value = RobloxAnimationClip.enum_value("ActuatorType", value)
					if value == null: return false
				elif prop_str in ["Attachment0", "Attachment1"]:
					if value != null and (not value is BobuxInstance or not value.IsA("Attachment")): return false
				elif prop_str in ["Enabled", "LimitsEnabled"]:
					if not value is bool: return false
				elif not (value is float or value is int) or is_nan(float(value)):
					return false
				elif not is_finite(float(value)) and prop_str not in ["MotorMaxAcceleration", "MotorMaxTorque", "ServoMaxTorque"]:
					return false
				var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
				properties[prop_str] = value
				node.set_meta("roblox_properties", properties)
				node.remove_meta(prop_str)
				if prop_str in ["Enabled", "Attachment0", "Attachment1"]: node.refresh_hinge()
				_notify_property_changed(prop_str)
				return true
		if animation_class == "Attachment" and prop_str in ["CFrame", "Position", "Orientation", "WorldPosition"]:
			return _set_attachment_frame(prop_str, value)
		if prop_str in ManifestAssets.CONTENT_KEYS and value is String:
			var properties: Dictionary = node.get_meta("roblox_properties", {})
			var authored: Dictionary = properties.get(ManifestAssets.ORIGINALS, {})
			if authored.has(prop_str):
				if value == authored[prop_str]: return true
				properties = properties.duplicate(false)
				authored = authored.duplicate(false)
				authored.erase(prop_str)
				if authored.is_empty(): properties.erase(ManifestAssets.ORIGINALS)
				else: properties[ManifestAssets.ORIGINALS] = authored
				node.set_meta("roblox_properties", properties)
		if prop_str in ["AbsolutePosition", "AbsoluteSize", "AbsoluteRotation"] and RobloxClassCatalog.derives_from(animation_class, "GuiBase2d"): return false
		if animation_class == "GuiService" and prop_str in ["TopbarInset", "MenuIsOpen"]: return false
		if RobloxGuiValues.MEMBERS.has(prop_str) and RobloxGuiValues.applies(animation_class, prop_str):
			value = RobloxGuiValues.checked(prop_str, value)
			if value == null: return false
			var previous_gui: Variant = _stored_reference(prop_str)
			if previous_gui != null and value == RobloxGuiValues.read(prop_str, previous_gui): return true
			RobloxGuiValues.store(node, prop_str, value)
			_notify_property_changed(prop_str)
			return true
		if prop_str == "ZIndexBehavior" and RobloxClassCatalog.derives_from(animation_class, "LayerCollector"):
			value = RobloxAnimationClip.enum_value(prop_str, value)
			if value == null: return false
			if value == _get_impl(property): return true
		if animation_class == "ScreenGui" and prop_str in ["ScreenInsets", "IgnoreGuiInset", "ClipToDeviceSafeArea", "SafeAreaCompatibility"]:
			return _write_screen_gui_inset(prop_str, value)
		if prop_str == "SizeConstraint" and RobloxClassCatalog.derives_from(animation_class, "GuiObject"):
			var constraint: Variant = RobloxAnimationClip.enum_value(prop_str, value)
			if constraint == null: return false
			if constraint == _get_impl(property): return true
			var gui_props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			gui_props[prop_str] = constraint
			node.set_meta("roblox_properties", gui_props)
			RobloxGuiRuntimeClass._apply_udim2_layout(node, gui_props)
			_notify_property_changed(prop_str)
			return true
		if animation_class == "ScrollingFrame" and prop_str in ["CanvasPosition", "CanvasSize", "ScrollingDirection", "AutomaticCanvasSize", "ScrollingEnabled", "ScrollBarThickness", "AbsoluteCanvasSize", "AbsoluteWindowSize"]:
			return _write_scrolling_frame(prop_str, value)
		if prop_str == "Style" and animation_class in ["ImageButton", "TextButton"]:
			value = RobloxAnimationClip.enum_value("ButtonStyle", value)
			if value == null: return false
			if value == _get_impl(property): return true
		if prop_str in ["Font", "FontFace"] and animation_class in ["TextLabel", "TextButton", "TextBox"]:
			var supplied: Variant = RobloxFontFace.from_enum(value) if prop_str == "Font" else value
			if not (supplied is RefCounted and supplied.get_script() == RobloxFontFace.Value and supplied._kind == "Font"):
				return false
			var text_properties: Dictionary = node.get_meta("roblox_properties", {})
			var before := RobloxFontFace.record_from_properties(text_properties)
			if before == supplied._data: return true
			if text_properties.is_read_only(): text_properties = text_properties.duplicate(false)
			text_properties["FontFace"] = supplied._data.duplicate()
			var legacy := RobloxFontFace.legacy_enum(supplied._data)
			text_properties["Font"] = legacy
			node.set_meta("roblox_properties", text_properties)
			RobloxFontFace.apply_to(node, text_properties)
			_notify_property_changed("FontFace")
			if legacy != RobloxFontFace.legacy_enum(before): _notify_property_changed("Font")
			return true
		if RobloxAnimationClip.PROPERTIES.get(animation_class, {}).has(prop_str):
			if RobloxAnimationClip.ENUM_PROPERTIES.has(prop_str):
				value = RobloxAnimationClip.enum_value(RobloxAnimationClip.ENUM_PROPERTIES[prop_str], value)
				if value == null: return false
			elif prop_str == "CFrame":
				if not value is BobuxCFrame or not CharacterFrameModule.frame_error(value.transform).is_empty(): return false
				value = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value.transform)
			elif prop_str in ["Time", "Weight"]:
				if not BobuxAnimationTrack._number(value): return false
				value = float(value)
			elif prop_str == "Loop":
				value = value != null and (not value is bool or value)
			elif not value is String:
				return false
			var animation_properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			animation_properties[prop_str] = value
			node.set_meta("roblox_properties", animation_properties)
			_notify_property_changed(prop_str)
			return true
		if node.get_meta("roblox_class", "") == "UIDragDetector" and node.has_method("has_drag_property") and node.has_drag_property(prop_str):
			return node.set_property_value(prop_str, value)
		if node.get_meta("roblox_class", "") == "UIPageLayout" and node.has_method("set_property_value"):
			if prop_str in ["CurrentPage", "AbsoluteContentSize"]:
				return false
			if node.get_property_value(prop_str) != null:
				return node.set_property_value(prop_str, value)
		if node.get_meta("roblox_class", "") == "ViewportFrame":
			match prop_str:
				"CurrentCamera":
					var target := _node_from_instance_variant(value)
					if value != null and not target is Camera3D:
						return false
					if _get_impl(property) == value and (value != null or not node.get_meta("roblox_properties", {}).has("BobuxViewportPose")):
						return true
					var props: Dictionary = node.get_meta("roblox_properties", {})
					props.erase("CurrentCamera")
					if target is Camera3D:
						props["BobuxViewportPose"] = preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").camera_pose(target)
					else:
						props.erase("BobuxViewportPose")
					node.set_meta("roblox_properties", props)
					node.set_meta("_bobux_viewport_camera", value if value != null else false)
					_notify_property_changed(prop_str)
					return true
				"ImageTransparency":
					value = clampf(float(value) if value is float or value is int or value is String else 0.0, 0.0, 1.0)
				"Ambient", "LightColor", "ImageColor3":
					if not value is Color:
						return false
					if _get_impl(property) == value:
						return true
					node.get_meta("roblox_properties", {})[prop_str] = [value.r, value.g, value.b]
					_notify_property_changed(prop_str)
					return true
				"LightDirection":
					if not value is Vector3:
						return false
					if _get_impl(property) == value:
						return true
					node.get_meta("roblox_properties", {})[prop_str] = [value.x, value.y, value.z]
					_notify_property_changed(prop_str)
					return true
		if node is Camera3D and node.projection == Camera3D.PROJECTION_PERSPECTIVE:
			var changed_projection := false
			match prop_str:
				"FieldOfViewMode":
					if not RobloxPerspectiveFov.set_mode(node, value): return false
					changed_projection = true
				"DiagonalFieldOfView", "MaxAxisFieldOfView":
					if not RobloxPerspectiveFov.set_angle(node, 1 if prop_str == "DiagonalFieldOfView" else 2, value): return false
					changed_projection = true
				"FieldOfView":
					if not RobloxPerspectiveFov.snapshot(node).is_empty():
						if not RobloxPerspectiveFov.set_angle(node, 0, value): return false
						changed_projection = true
			if changed_projection:
				_notify_property_changed(prop_str)
				return true
		if prop_str == "FieldOfView" and node is Camera3D:
			var angle := clampf(float(value) if value is float or value is int or value is String else 0.0, 1.0, 120.0)
			if not is_equal_approx(node.fov, angle):
				node.fov = angle
				_notify_property_changed(prop_str)
			return true
		if prop_str == "Focus" and node is Camera3D:
			if not value is BobuxCFrame or not CharacterFrameModule.frame_error(value.transform).is_empty():
				return false
			if node.get_meta("bobux_camera_focus", Transform3D.IDENTITY) != value.transform:
				node.set_meta("bobux_camera_focus", value.transform)
				_notify_property_changed(prop_str)
			return true
		if animation_class == "UICorner" and (prop_str == "CornerRadius" or prop_str in RobloxGuiRuntimeClass.CORNER_PROPERTIES):
			var dimensions := preload("res://addons/roblox_runtime/roblox_dimensions.gd")
			if not dimensions.is_kind(value, "UDim"):
				return false
			var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			var saved: Variant = dimensions.to_gui_record(value)
			var keys: Array = RobloxGuiRuntimeClass.CORNER_PROPERTIES if prop_str == "CornerRadius" else [prop_str]
			var changed: Array[String] = []
			for key in keys:
				if _get_impl(StringName(key))._data == value._data: continue
				properties[key] = saved
				changed.append(key)
			if not changed.is_empty():
				node.set_meta("roblox_properties", properties)
				for key in changed: _notify_property_changed(key)
				if changed.has("TopLeftRadius"): _notify_property_changed("CornerRadius")
			return true
		if prop_str == "Scale" and node.get_meta("roblox_class", "") == "UIScale":
			if value is bool:
				value = 0.0
			elif value is String:
				value = value.to_float()
			if not (value is int or value is float) or is_nan(float(value)):
				return false
			value = float(Vector2(clampf(float(value), 0.0000001, 1000.0), 0.0).x)
		if node.has_method("has_face_property") and node.has_face_property(prop_str):
			var before:Variant=node.face_property(prop_str)
			if not node.write_face_property(prop_str,value): return false
			if before!=node.face_property(prop_str): _notify_property_changed(prop_str)
			return true
		if prop_str=="Parent" and not _parent_write_error(value).is_empty(): return false
		if node is GPUParticles3D and str(node.get_meta("roblox_class",""))=="ParticleEmitter" and value is RefCounted and value.get_script()==preload("res://addons/roblox_runtime/roblox_typed_attribute.gd"):
			var properties:Dictionary=node.get_meta("roblox_properties",{})
			var packed_value:Variant=preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value)
			properties[prop_str]=packed_value
			node.set_meta("roblox_properties",properties)
			node.set_meta(prop_str,packed_value)
			_notify_property_changed(prop_str)
			return true
		if prop_str in ["Health", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "HipHeight", "MaxSlopeAngle"]:
			# Reject invalid numbers before conversion, metadata writes, network
			# forwarding or lazy NPC motor creation. Preserve the previous state.
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or is_nan(float(value)): return false
			# Studio permits positive infinity for logical health. Keep the common
			# math.huge invulnerability pattern, while rejecting invalid actuators.
			if not is_finite(float(value)) and not (prop_str in ["Health", "MaxHealth"] and float(value) == INF): return false
		# Only scalar equality can suppress a write. CFrame/Parent/UDim2 writes
		# always proceed; reading their old value allocated an unused proxy and
		# repeated coordinate conversion for every animated part every frame.
		var value_type := typeof(value)
		if value_type in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_COLOR]:
			var previous: Variant = _get(property)
			if typeof(previous) == value_type and previous == value: return true
		if node.has_meta("_bobux_render_batch"):
			preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach(node)
		elif prop_str in ["Parent", "CFrame", "Position", "Rotation", "Size"] and node.has_meta("_bobux_contains_render_batches"):
			preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)
		match prop_str:
			"Source":
				node.set_meta("code", str(value))
				node.set_meta("lua_source", str(value))
				return true
			"Disabled":
				node.set_meta("disabled", bool(value))
				var script_properties: Dictionary = node.get_meta("roblox_properties", {})
				script_properties["Disabled"] = bool(value)
				script_properties["Enabled"] = not bool(value)
				node.set_meta("roblox_properties", script_properties)
				_notify_property_changed("Disabled")
				_shared_event("PropertyChanged_Enabled").Fire()
				return true
			"Name":
				node.set_meta("Name", str(value))
				node.set_meta("block_name", str(value))
				if RobloxInstanceTree.workspace_root(node) == null and not node.is_in_group("roblox_live_characters"):
					node.name = str(value)
				_notify_property_changed("Name")
				return true
			"Parent":
				var native_start := Time.get_ticks_usec()
				var engine: Node = Engine.get_main_loop().root.get_node_or_null("LuaScriptEngine")
				if RobloxInstanceTree.is_root(node): return value == null
				if value==null:
					_detach_parent()
					if engine!=null: engine._exclude_native_work(native_start)
					return true
				var parent_node: Node = null
				if value is BobuxInstance and is_instance_valid(value.node):
					parent_node = value.node
				elif value != null and value is Object and (value as Object).has_method("GetNode"):
					var raw_parent: Variant = (value as Object).call("GetNode")
					if raw_parent is Node:
						parent_node = raw_parent
				if parent_node != null and is_instance_valid(parent_node):
					if parent_node == RobloxInstanceTree.parent(node): return true
					if not parent_node.is_inside_tree(): RobloxSoundRuntime.play_on_remove(node)
					var old_collection_scope := _reparent_preserving_pose(parent_node)
					preload("res://addons/roblox_runtime/roblox_instance_ownership.gd").configure(self,bool(parent_node.get_meta("_bobux_orphan_tree",false)),BobuxInstance.wrap)
					var visual_start := Time.get_ticks_usec()
					var placed_in_workspace := _is_node_under_workspace(parent_node)
					var inside_viewport := RobloxInstanceTree.viewport_frame_ancestor(node) != null
					_set_template_tree_visible(node, placed_in_workspace, inside_viewport)
					if placed_in_workspace and engine != null and node.has_meta("_bobux_large_render_clone"):
						engine._queue_render_clone(node)
					if engine != null and engine._profile_runtime_spans_enabled and Time.get_ticks_usec() - visual_start >= 100000:
						print("[runtime-parent] name=", RobloxInstanceTree.name_of(node), " prep_us=", visual_start - native_start,
							" materialize_us=", Time.get_ticks_usec() - visual_start)
					_collection_scope_changed(old_collection_scope, RobloxCollectionIndex.model_for(node))
					AncestryChanged.Fire(BobuxInstance.wrap(node), value)
					_notify_property_changed("Parent")
					if engine != null: engine._exclude_native_work(native_start)
					return true
			"Value":
				# Typed values arrive as distinct proxy objects. Compare contents
				# before firing Changed, not the identity of the wrapper.
				if animation_class == "RayValue":
					if not value is BobuxRay: return false
					if value.__eq(null, _get_impl(property)): return true
				elif animation_class == "CFrameValue":
					if not value is BobuxCFrame: return false
					var prior_frame: Variant = _get_impl(property)
					if prior_frame is BobuxCFrame and prior_frame.transform == value.transform: return true
				elif animation_class == "BrickColorValue":
					if not preload("res://addons/roblox_runtime/roblox_dimensions.gd").is_kind(value, "BrickColor"): return false
					if value.__eq(null, _get_impl(property)): return true
				elif animation_class == "Color3Value" and not value is Color:
					return false
				node.set_meta("value", value)
				node.set_meta("Value", value)
				_notify_property_changed("Value")
				return true
			"Position":
				if node is Node3D and value is Vector3:
					var target_position := _roblox_point_to_godot(value as Vector3)
					if bool(node.get_meta("bobux_character_part_proxy", false)):
						var proxy_body := _character_body()
						if proxy_body != null:
							var destination := proxy_body.global_position + target_position - (node as Node3D).global_position
							if proxy_body.has_method("set_lua_position"): proxy_body.set_lua_position(destination)
							else: proxy_body.global_position = destination
					else:
						var pose := _spatial_pose(node)
						pose.origin = target_position
						_write_spatial_pose(node, pose)
					_notify_property_changed("Position")
					return true
				if node is Control:
					var position_properties: Dictionary = node.get_meta("roblox_properties", {})
					position_properties["Position"] = preload("res://addons/roblox_runtime/roblox_dimensions.gd").to_gui_record(value)
					node.set_meta("roblox_properties", position_properties)
					preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")._apply_udim2_layout(node, position_properties)
					_notify_property_changed("Position")
					return true
			"Rotation":
				if node is Control and (value is float or value is int):
					var rotation_ := float(value)
					if not is_finite(rotation_):
						return false
					var rotation_properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
					rotation_properties[prop_str] = rotation_
					node.set_meta("roblox_properties", rotation_properties)
					(node as Control).rotation_degrees = rotation_
					_notify_property_changed(prop_str)
					return true
				if node is Node3D and value is Vector3:
					var roblox_rotation := Basis.from_euler((value as Vector3) * (PI / 180.0), EULER_ORDER_XYZ)
					(node as Node3D).basis = _roblox_transform_to_godot(Transform3D(roblox_rotation, Vector3.ZERO)).basis.scaled_local((node as Node3D).scale)
					_notify_property_changed("Rotation")
					return true
			"CameraType":
				if node is Camera3D:
					node.set_meta("CameraType", value)
					var scriptable := ((value is int or value is float) and int(value) == 6) or str(value) in ["Scriptable", "Enum.CameraType.Scriptable"]
					# SpringArm writes its child's global transform on every physics
					# tick, even when that child is top-level. A scripted camera must
					# own its pose until Custom is restored.
					var arm := node.get_parent() as SpringArm3D
					if arm != null:
						arm.set_physics_process_internal(not scriptable)
						var frame: Transform3D = node.global_transform
						(node as Camera3D).top_level = scriptable
						node.global_transform = frame
					if ((value is int or value is float) and int(value) == 5) or str(value) in ["Custom", "Enum.CameraType.Custom"]:
						node.set_meta("bobux_camera_written_msec", Time.get_ticks_msec() - 201)
					_notify_property_changed("CameraType")
					return true
			"CFrame":
				if node is Camera3D:
					if value is BobuxCFrame and not CharacterFrameModule.frame_error(value.transform).is_empty():
						return false
					node.set_meta("bobux_camera_written_msec", Time.get_ticks_msec())
					if value is BobuxCFrame and RobloxCameraProjection.is_current(node):
						var camera_basis: Basis = _coordinate_mirror_basis() * value.transform.basis.orthonormalized()
						node.global_transform = Transform3D(camera_basis, _roblox_point_to_godot(value.transform.origin))
						_notify_property_changed("CFrame")
						return true
				if node is Node3D:
					if value is BobuxCFrame:
						var root_body := _player_root_body()
						if root_body != null:
							var requested_root: Transform3D = (value as BobuxCFrame).transform
							# Reject an invalid basis before the coordinate bridge orthonormalizes it.
							if not CharacterFrameModule.frame_error(requested_root).is_empty():
								return false
							var root_frame := _roblox_transform_to_godot(requested_root)
							if not bool(root_body.call("set_lua_root_cframe", root_frame)):
								return false
							_notify_property_changed("CFrame")
							return true
						var target_frame := _roblox_transform_to_godot((value as BobuxCFrame).transform)
						if bool(node.get_meta("bobux_character_part_proxy", false)):
							var cframe_body := _character_body()
							if cframe_body != null:
								var destination := cframe_body.global_position + target_frame.origin - (node as Node3D).global_position
								if cframe_body.has_method("set_lua_position"): cframe_body.set_lua_position(destination)
								else: cframe_body.global_position = destination
								cframe_body.global_basis = target_frame.basis.orthonormalized().scaled_local(cframe_body.global_basis.get_scale())
						else:
							return _write_spatial_cframe_value(target_frame)
						_notify_property_changed("CFrame")
						return true
					if value is Transform3D:
						node.transform = value
						_notify_property_changed("CFrame")
						return true
					if value is Vector3:
						(node as Node3D).position = _roblox_point_to_godot(value as Vector3)
						_notify_property_changed("CFrame")
						return true
			"RotVelocity", "AssemblyAngularVelocity":
				if value is Vector3:
					node.set_meta("RotVelocity", value)
					if _queue_assembly_motion(Vector3(-value.x, -value.y, value.z), "angular"): return true
					var body := preload("res://addons/roblox_runtime/roblox_part_physics.gd").body_for(node, true)
					if body != null: body.angular_velocity = Vector3(-value.x, -value.y, value.z)
					_notify_property_changed(prop_str)
					return true
			"Velocity", "AssemblyLinearVelocity":
				if value is Vector3:
					var godot_velocity := _roblox_velocity_to_godot(value as Vector3)
					node.set_meta("velocity", godot_velocity)
					if _queue_assembly_motion(godot_velocity, "velocity"): return true
					var assembly := _character_body() if bool(node.get_meta("bobux_character_part_proxy", false)) or node is CharacterBody3D else null
					if assembly != null and assembly.has_method("set_lua_linear_velocity"):
						assembly.call("set_lua_linear_velocity", godot_velocity)
					elif node is CharacterBody3D:
						(node as CharacterBody3D).velocity = godot_velocity
					elif node is RigidBody3D:
						(node as RigidBody3D).linear_velocity = godot_velocity
					elif node is MeshInstance3D:
						var physics_body := preload("res://addons/roblox_runtime/roblox_part_physics.gd").body_for(node, true)
						if physics_body != null:
							physics_body.linear_velocity = godot_velocity
					_notify_property_changed(prop_str)
					return true
			"Size":
				if node is GPUParticles3D and (value is float or value is int):
					node.set_meta("Size", float(value))
					preload("res://addons/roblox_runtime/roblox_particles.gd").configure(node, _stud_scale())
					return true
				if node is Control:
					var properties: Dictionary = node.get_meta("roblox_properties", {})
					properties["Size"] = preload("res://addons/roblox_runtime/roblox_dimensions.gd").to_gui_record(value)
					node.set_meta("roblox_properties", properties)
					preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")._apply_udim2_layout(node, properties)
					_notify_property_changed("Size")
					return true
				if node is Node3D and value is Vector3:
					if node is MeshInstance3D:
						if not preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").write(node,value,_stud_scale()): return false
					else:
						(node as Node3D).scale = (value as Vector3).abs() * _stud_scale()
						# Preserve explicit script writes, including values mapping
						# to identity scale. These do not resize the motor's hull.
						if _is_player_part_proxy():
							node.set_meta("_bobux_part_size_written", true)
					_notify_property_changed("Size")
					return true
			"Text":
				var text_value := str(value)
				if value is float:
					text_value = text_value.trim_suffix(".0")
				if not (node is Button or node is Label or node is LineEdit):
					return false
				var text_properties: Dictionary = node.get_meta("roblox_properties", {}) if node.get_meta("roblox_properties", {}) is Dictionary else {}
				if node.text == text_value and text_properties.get("Text", text_value) == text_value:
					return true
				node.text = text_value
				text_properties["Text"] = text_value
				node.set_meta("roblox_properties", text_properties)
				_notify_property_changed("Text")
				return true
			"Visible":
				if node is Control:
					var visible := bool(value)
					if (node as Control).visible == visible: return true
					(node as Control).visible = visible
					node.set_meta("Visible", visible)
					_notify_property_changed("Visible")
					return true
			"Enabled":
				if str(node.get_meta("roblox_class","")) in ["Script","LocalScript"]:
					return _set(&"Disabled",not bool(value))
				if str(node.get_meta("roblox_class","")) in ["Tool","HopperBin"]:
					node.set_meta("Enabled",bool(value))
					var tool_properties:Dictionary=node.get_meta("roblox_properties",{}).duplicate()
					tool_properties["Enabled"]=bool(value)
					node.set_meta("roblox_properties",tool_properties)
					_notify_property_changed("Enabled")
					return true
				if str(node.get_meta("roblox_class","")) in preload("res://addons/roblox_runtime/roblox_joint_graph.gd").RIGID:
					pass # Shared metadata and native physics refresh below.
				elif node is BaseButton:
					(node as BaseButton).disabled = not bool(value)
				elif node is Control:
					(node as Control).visible = bool(value)
				elif node is GPUParticles3D:
					node.set_meta("Enabled", bool(value))
					(node as GPUParticles3D).emitting = bool(value)
				elif node is Light3D:
					(node as Light3D).visible = bool(value)
				elif node is AudioStreamPlayer3D:
					if bool(value):
						(node as AudioStreamPlayer3D).play()
					else:
						(node as AudioStreamPlayer3D).stop()
				else:
					return false
				node.set_meta("Enabled", bool(value))
				_notify_property_changed("Enabled")
				return true
			"Health":
				var health_body := _character_body()
				if health_body == null and str(node.get_meta("roblox_class", "")) == "Humanoid":
					health_body = preload("res://addons/roblox_runtime/roblox_humanoid_motor.gd").ensure(node)
				var previous_health := float(_get(&"Health"))
				var target_health := clampf(float(value), 0.0, float(_get(&"MaxHealth")))
				if health_body != null:
					if health_body.has_method("set_health"):
						health_body.call("set_health", target_health)
						if health_body.has_method("get_humanoid_health"): target_health = health_body.call("get_humanoid_health")
						elif health_body.has_method("get_health"): target_health = health_body.call("get_health")
				if target_health == previous_health: return true
				node.set_meta("Health", target_health)
				if health_body == null: _shared_event("HealthChanged").FireArgs([target_health])
				_notify_property_changed("Health")
				return true
			"MaxHealth":
				var maximum := maxf(0.0, float(value))
				_forward_humanoid_property(prop_str, maximum)
				node.set_meta("MaxHealth", maximum)
				_notify_property_changed("MaxHealth")
				if float(_get(&"Health")) > maximum: _set(&"Health", maximum)
				return true
			"WalkSpeed":
				var walk_body := _character_body()
				if walk_body != null:
					if walk_body.has_method("set_humanoid_walk_speed"):
						walk_body.call("set_humanoid_walk_speed", maxf(0.0, float(value)))
					else:
						walk_body.set("move_speed", maxf(0.0, float(value)))
				node.set_meta("WalkSpeed", float(value))
				_notify_property_changed("WalkSpeed")
				return true
			"JumpPower":
				var jump_body := _character_body()
				if jump_body != null:
					if jump_body.has_method("set_humanoid_jump_power"):
						jump_body.call("set_humanoid_jump_power", maxf(0.0, float(value)))
					else:
						jump_body.set("jump_velocity_setting", maxf(0.0, float(value)))
				node.set_meta("JumpPower", float(value))
				_notify_property_changed("JumpPower")
				return true
			"JumpHeight", "UseJumpPower":
				var configured: Variant = bool(value) if prop_str == "UseJumpPower" else maxf(0, float(value))
				_forward_humanoid_property(prop_str, configured)
				node.set_meta(prop_str, configured)
				_notify_property_changed(prop_str)
				return true
			"HipHeight", "MaxSlopeAngle":
				var number := float(value)
				if not is_finite(number): return false
				var configured := clampf(number, 0.0, 89.0) if prop_str == "MaxSlopeAngle" else number
				_forward_humanoid_property(prop_str, configured)
				node.set_meta(prop_str, configured)
				_notify_property_changed(prop_str)
				return true
			"AutoJumpEnabled", "BreakJointsOnDeath", "RequiresNeck":
				_forward_humanoid_property(prop_str, bool(value))
				node.set_meta(prop_str, bool(value))
				_notify_property_changed(prop_str)
				return true
			"MoveDirection", "RootPart":
				return false
			"Jump":
				node.set_meta("Jump", bool(value))
				if bool(value):
					ChangeState(3)
				_notify_property_changed(prop_str)
				return true
			"PlatformStand", "Sit", "AutoRotate":
				_forward_humanoid_property(prop_str, bool(value))
				if prop_str == "Sit" and not bool(value) and str(node.get_meta("roblox_class", "")) == "Humanoid":
					var body := _character_body()
					if body != null and body.has_method("_leave_seat"): body.call("_leave_seat", false)
				node.set_meta(prop_str, bool(value))
				_notify_property_changed(prop_str)
				return true
			"Anchored":
				node.set_meta("anchored", bool(value))
				_notify_property_changed("Anchored")
				return true
			"Shape":
				if node is MeshInstance3D:
					var material: Material = node.get_active_material(0) if node.mesh != null else null
					var shape_value: Variant = RobloxAnimationClip.enum_value("PartType", value)
					if shape_value != null: value = shape_value
					var spherical := str(value) in ["Ball", "Sphere", "0", "0.0"]
					var cylindrical := RobloxCylinder.is_shape(value)
					var wedge: bool = value is int and value in [3, 4]
					var shape_name := "Box"
					if cylindrical:
						node.mesh = RobloxCylinder.shared_mesh()
						shape_name = "Cylinder"
					elif wedge:
						var builder := preload("res://addons/rbxl_importer/wedge_mesh_builder.gd")
						node.mesh = builder.build_wedge(Vector3.ONE) if value == 3 else builder.build_corner_wedge(Vector3.ONE)
						shape_name = "Wedge" if value == 3 else "CornerWedge"
					elif spherical:
						node.mesh = SphereMesh.new()
						shape_name = "Sphere"
					else:
						node.mesh = BoxMesh.new()
					node.material_override = material
					node.set_meta("shape_type", shape_name)
					var authored: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
					authored["Shape"] = value if wedge else (2 if cylindrical else (0 if spherical else 1))
					node.set_meta("roblox_properties", authored)
					node.set_meta("Shape", authored.Shape)
					_notify_property_changed("Shape")
					return true
			"CanCollide":
				var can_collide := bool(value)
				node.set_meta("can_collide", can_collide)
				if node is MeshInstance3D and not bool(node.get_meta("bobux_character_part_proxy", false)):
					var collision_shapes := node.find_children("*", "CollisionShape3D", true, false).filter(func(shape): return not shape.get_parent() is Area3D)
					var query_props: Dictionary = node.get_meta("roblox_properties", {})
					var can_query := bool(node.get_meta("CanQuery", query_props.get("CanQuery", true)))
					# Published static shapes can live directly in PhysicsServer3D.
					# The property notification refreshes that existing collider.
					if (can_collide or can_query) and collision_shapes.is_empty() and not node.has_meta(PublishedPartPhysics.PUBLISHED_STATIC_META):
						PublishedPartPhysics.body_for(node, true)
						collision_shapes = node.find_children("*", "CollisionShape3D", true, false).filter(func(shape): return not shape.get_parent() is Area3D)
					for collision_shape in collision_shapes:
						(collision_shape as CollisionShape3D).disabled = not (can_collide or can_query)
					var physics_adapter := node.get_node_or_null("RobloxPartPhysics")
					if physics_adapter != null and physics_adapter.has_method("refresh_properties"):
						physics_adapter.call("refresh_properties")
				if node.has_method("_update_block_collision"):
					node.call("_update_block_collision", node)
				_notify_property_changed("CanCollide")
				return true
			"CanQuery":
				var can_query := bool(value)
				node.set_meta("CanQuery", can_query)
				if node is MeshInstance3D and not bool(node.get_meta("bobux_character_part_proxy", false)):
					var collision_shapes := node.find_children("*", "CollisionShape3D", true, false).filter(func(shape): return not shape.get_parent() is Area3D)
					var collide_props: Dictionary = node.get_meta("roblox_properties", {})
					var can_collide := bool(node.get_meta("can_collide", collide_props.get("CanCollide", true)))
					if (can_collide or can_query) and collision_shapes.is_empty() and not node.has_meta(PublishedPartPhysics.PUBLISHED_STATIC_META):
						PublishedPartPhysics.body_for(node, true)
						collision_shapes = node.find_children("*", "CollisionShape3D", true, false).filter(func(shape): return not shape.get_parent() is Area3D)
					for collision_shape in collision_shapes:
						(collision_shape as CollisionShape3D).disabled = not (can_collide or can_query)
					var physics_adapter := node.get_node_or_null("RobloxPartPhysics")
					if physics_adapter != null and physics_adapter.has_method("refresh_properties"):
						physics_adapter.call("refresh_properties")
				_notify_property_changed("CanQuery")
				return true
			"Transparency":
				var trans := float(value)
				node.set_meta("transparency", trans)
				_mutate_mesh_materials(func(material: StandardMaterial3D):
					material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if trans > 0.01 else BaseMaterial3D.TRANSPARENCY_DISABLED
					material.albedo_color.a = 1.0 - trans
					if material.next_pass is ShaderMaterial:
						material.next_pass = material.next_pass.duplicate()
						material.next_pass.set_shader_parameter("opacity", 1.0 - trans)
				)
				_notify_property_changed("Transparency")
				return true
			"Material":
				if not node is MeshInstance3D: return false
				if value is Object:
					value = RobloxAnimationClip.enum_value("Material", value)
					if value == null: return false
				var cache := preload("res://addons/rbxl_importer/material_cache.gd").new()
				var mapped: Dictionary = cache.resolve_material_enum(value)
				var material_id: int = cache.NAMED_MATERIAL_ENUMS.get(str(mapped.name), 256)
				var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
				var color: Color = _get_impl(&"Color")
				properties["Material"] = material_id
				properties["Color"] = [color.r, color.g, color.b]
				properties["Transparency"] = _get_impl(&"Transparency")
				properties["BobuxStudScale"] = _stud_scale()
				node.set_meta("roblox_properties", properties)
				node.set_meta("Material", material_id)
				node.set_meta("material_type", str(mapped.name))
				node.set_meta("bobux_color", color)
				(node as MeshInstance3D).material_override = cache.get_part_material(properties, animation_class)
				_notify_property_changed("Material")
				return true
			"BrickColor":
				var col: Color = preload("res://addons/roblox_runtime/brick_color_palette.gd").resolve(value)
				_store_part_color(col)
				_mutate_mesh_materials(func(material: StandardMaterial3D):
					var alpha := material.albedo_color.a
					material.albedo_color = Color(col.r, col.g, col.b, alpha)
					if material.has_meta("bobux_neon_source_color"):
						preload("res://addons/roblox_runtime/roblox_neon_transfer.gd").apply_to(material,Color(col.r,col.g,col.b,alpha))
					if material.next_pass is ShaderMaterial:
						material.next_pass = material.next_pass.duplicate(false)
						material.next_pass.set_shader_parameter("part_color", material.albedo_color)
				)
				_notify_property_changed("BrickColor")
				return true
			"Color":
				var color_value: Color = Color.WHITE
				if value is Color:
					color_value = value
				if node is Light3D:
					(node as Light3D).light_color = color_value
					node.set_meta("Color", color_value)
					_notify_property_changed("Color")
					return true
				_store_part_color(color_value)
				if node is GPUParticles3D:
					node.set_meta("Color", color_value)
					var particles := node as GPUParticles3D
					var particle_material := particles.process_material as ParticleProcessMaterial
					if particle_material == null:
						particle_material = ParticleProcessMaterial.new()
						particles.process_material = particle_material
					else:
						particle_material = particle_material.duplicate(true) as ParticleProcessMaterial
						particles.process_material = particle_material
					particle_material.color = color_value
				_mutate_mesh_materials(func(material: StandardMaterial3D):
					var alpha := material.albedo_color.a
					material.albedo_color = Color(color_value.r, color_value.g, color_value.b, alpha)
					if material.has_meta("bobux_neon_source_color"):
						preload("res://addons/roblox_runtime/roblox_neon_transfer.gd").apply_to(material,Color(color_value.r,color_value.g,color_value.b,alpha))
					if material.next_pass is ShaderMaterial:
						material.next_pass = material.next_pass.duplicate(false)
						material.next_pass.set_shader_parameter("part_color", material.albedo_color)
				)
				_notify_property_changed("Color")
				return true
			"TimeOfDay", "ClockTime":
				node.set_meta(prop_str, value)
				_notify_property_changed(prop_str)
				return true
			"Brightness":
				if node is Light3D:
					(node as Light3D).light_energy = maxf(0.0, float(value))
					node.set_meta("Brightness", maxf(0.0, float(value)))
					_notify_property_changed(prop_str)
					return true
			"Range":
				if node is OmniLight3D or node is SpotLight3D:
					var distance := maxf(0.0, float(value)) * _stud_scale()
					if node is OmniLight3D: (node as OmniLight3D).omni_range = distance
					else: (node as SpotLight3D).spot_range = distance
					node.set_meta("Range", maxf(0.0, float(value)))
					_notify_property_changed(prop_str)
					return true
			"Angle":
				if animation_class == "SpotLight" and node is SpotLight3D:
					if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)): return false
					var beam := node as SpotLight3D
					var prior_radius := beam.spot_angle
					beam.spot_angle = clampf(float(value), 0.0, 180.0) * 0.5
					if beam.spot_angle == prior_radius: return true
					# Keep the existing metadata and signal path, including for clones.
					value = beam.spot_angle * 2.0
		var properties: Dictionary = node.get_meta("roblox_properties", {}) if node.get_meta("roblox_properties", {}) is Dictionary else {}
		if properties.is_read_only():
			properties = properties.duplicate(false)
		properties[prop_str] = value
		if prop_str == "Image" and animation_class in ["ImageLabel", "ImageButton"]:
			properties["ImageContent"] = value
			properties.erase("ResolvedImagePath")
			properties.erase("ImageAssetId")
		node.set_meta("roblox_properties", properties)
		node.set_meta(prop_str, value)
		_notify_property_changed(prop_str)
		return true

	func _write_screen_gui_inset(property: String, value: Variant) -> bool:
		var props: Dictionary = node.get_meta("roblox_properties", {})
		if props.is_read_only(): props = props.duplicate(false)
		if property in ["ScreenInsets", "IgnoreGuiInset"]:
			var before := RobloxGuiInsets.mode(props)
			var after := before
			if property == "IgnoreGuiInset":
				if not value is bool: return false
				if not value: after = RobloxGuiInsets.CORE
				elif before == RobloxGuiInsets.CORE: after = RobloxGuiInsets.DEVICE
			else:
				var converted: Variant = RobloxAnimationClip.enum_value("ScreenInsets", value)
				if converted == null: return false
				after = int(converted)
			if after == before: return true
			props["ScreenInsets"] = after
			props.erase("IgnoreGuiInset")
			node.set_meta("roblox_properties", props)
			if (after == RobloxGuiInsets.CORE) != (before == RobloxGuiInsets.CORE): _notify_property_changed("IgnoreGuiInset")
			_notify_property_changed("ScreenInsets")
			return true
		if property == "SafeAreaCompatibility":
			value = RobloxAnimationClip.enum_value(property, value)
			if value == null: return false
		elif not value is bool:
			return false
		if _get_impl(StringName(property)) == value: return true
		props[property] = value
		node.set_meta("roblox_properties", props)
		_notify_property_changed(property)
		return true

	func _write_scrolling_frame(property: String, value: Variant) -> bool:
		var dimensions := preload("res://addons/roblox_runtime/roblox_dimensions.gd")
		match property:
			"AbsoluteCanvasSize", "AbsoluteWindowSize": return false
			"CanvasPosition":
				if not value is Vector2 or not value.is_finite(): return false
				value = value.max(Vector2.ZERO)
				if value == _get_impl(&"CanvasPosition"): return true
				if node.has_meta("_bobux_live_gui_projection"):
					node.set_meta("_bobux_pending_canvas_position", value)
					preload("res://addons/roblox_runtime/roblox_live_gui.gd").source_changed(node)
				else:
					node.set_meta("_bobux_canvas_position", value)
					_notify_property_changed(property)
				return true
			"CanvasSize":
				if not dimensions.is_kind(value, "UDim2"): return false
				value = dimensions.to_gui_record(value)
			"ScrollingDirection", "AutomaticCanvasSize":
				value = RobloxAnimationClip.enum_value("AutomaticSize" if property == "AutomaticCanvasSize" else property, value)
				if value == null: return false
			"ScrollBarThickness":
				if not (value is int or value is float) or not is_finite(float(value)): return false
				value = maxi(0, int(value))
			"ScrollingEnabled":
				if not value is bool: return false
		var props: Dictionary = node.get_meta("roblox_properties", {})
		if props.get(property) == value: return true
		if props.is_read_only(): props = props.duplicate(false)
		props[property] = value
		node.set_meta("roblox_properties", props)
		_notify_property_changed(property)
		return true

	func SetProperty(property_or_self: Variant, property_or_value: Variant, maybe_value: Variant = null) -> bool:
		var property_name := str(property_or_value if (property_or_self is Object and property_or_self == self) else property_or_self)
		var value: Variant = maybe_value if (property_or_self is Object and property_or_self == self) else property_or_value
		return _set(StringName(property_name), value)

	func _parent_write_error(value:Variant)->String:
		if not is_instance_valid(node): return "Instance is no longer available"
		if bool(node.get_meta("_bobux_destroyed",false)): return "The Parent property is locked after Destroy"
		if value==null: return ""
		if RobloxInstanceTree.is_root(node): return "The Parent property of the DataModel cannot be changed"
		if not value is BobuxInstance or not is_instance_valid(value.node): return "Parent must be an Instance or nil"
		if value.node==node or node.is_ancestor_of(value.node): return "Parent assignment would create a cycle"
		return ""

	func GetProperty(property_or_self: Variant, maybe_property: Variant = null) -> Variant:
		var property_name := str(maybe_property if (property_or_self is Object and property_or_self == self) else property_or_self)
		return _get(StringName(property_name))

	func GetNode() -> Node:
		return node

	func _get_server_time_now(_receiver: Variant = null) -> float:
		return RobloxServerClock.for_workspace(node)

	func _is_lighting_service() -> bool:
		if not is_instance_valid(node) or node.is_queued_for_deletion() or node.get_meta("roblox_class", "") != "Lighting":
			return false
		var model := node.get_parent() as RobloxDataModelClass
		return model != null and model.lighting == node and is_same(node.get_meta("is_roblox_service", false), true)

	func _lighting_hours() -> float:
		var props: Variant = node.get_meta("roblox_properties", {})
		return LightingValues.clock_hours(props if props is Dictionary else {})

	func _get_lighting_sun_direction(receiver: Variant = null) -> Variant:
		if not is_same(receiver, self) or not _is_lighting_service():
			return RobloxAttributePolicy.error_value("Expected Lighting receiver")
		var raw: Variant = node.get_meta("roblox_properties", {})
		var props: Dictionary = raw if raw is Dictionary else {}
		var latitude := clampf(LightingValues.number(props.get("GeographicLatitude"), 41.733), -90.0, 90.0)
		# Return Roblox coordinates; only the renderer reflects Z.
		return LightingProfile.sun_direction(LightingValues.clock_hours(props), latitude)

	func _get_lighting_minutes(receiver: Variant = null) -> Variant:
		if not is_same(receiver, self) or not _is_lighting_service():
			return RobloxAttributePolicy.error_value("Expected Lighting receiver")
		return _lighting_hours() * 60.0

	func _set_lighting_minutes(receiver: Variant = null, minutes: Variant = null) -> Variant:
		if not is_same(receiver, self) or not _is_lighting_service():
			return RobloxAttributePolicy.error_value("Expected Lighting receiver")
		if typeof(minutes) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(minutes)):
			return RobloxAttributePolicy.error_value("SetMinutesAfterMidnight expects finite minutes")
		_write_lighting_time("ClockTime", fposmod(float(minutes), 1440.0) / 60.0)
		return null

	func _write_lighting_time(primary: String, value: Variant) -> bool:
		if primary not in ["ClockTime", "TimeOfDay"] or not _is_lighting_service(): return false
		var hours: float
		if primary == "TimeOfDay":
			if not value is String: return false
			hours = LightingValues.parse_clock(value)
			if hours < 0.0: return false
		else:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)): return false
			hours = fposmod(float(value), 24.0)
		var before: Variant = node.get_meta("roblox_properties", {})
		if not before is Dictionary: return false
		var previous := LightingValues.clock_hours(before)
		if absf(previous - hours) < 1e-12: return true
		var text := LightingValues.clock_text(hours)
		var text_changed := text != LightingValues.clock_text(previous)
		if primary == "TimeOfDay" and not text_changed: return true
		# Publish one complete pair before listeners run. Never edit a shared manifest in place.
		var updated: Dictionary = before.duplicate(false)
		updated["ClockTime"] = hours
		updated["TimeOfDay"] = text
		node.set_meta("roblox_properties", updated)
		_notify_property_changed(primary)
		# The usual dirty mark already happened once; notify only the local alias.
		if text_changed and _is_lighting_service() and _lighting_hours() == hours:
			var linked := "ClockTime" if primary == "TimeOfDay" else "TimeOfDay"
			_emit_shared_event("PropertyChanged_" + linked, [])
			_emit_shared_event("Changed", [linked])
		return true

	func _can_collide_with(part_or_self: Variant, other: Variant = null) -> Variant:
		var target: Variant = other if part_or_self == self else part_or_self
		if not target is BobuxInstance or not target.IsA("BasePart"):
			return RobloxAttributePolicy.error_value("CanCollideWith expects a BasePart")
		if not bool(_get(&"CanCollide")) or not bool(target._get(&"CanCollide")): return false
		var world := RobloxCollisionGroups.find_world(node)
		if world == null or RobloxCollisionGroups.find_world(target.node) != world:
			return RobloxAttributePolicy.error_value("CanCollideWith expects both parts to be descendants of the same WorldRoot.")
		if node == target.node or RobloxNoCollision.blocks(node, target.node, world): return false
		var groups := RobloxCollisionGroups.for_queries(world)
		return groups == null or groups.collidable(RobloxCollisionGroups.part_group(node, groups), RobloxCollisionGroups.part_group(target.node, groups))

	func FillBlock(cframe_or_self: Variant, cframe_or_size: Variant = null, size_or_material: Variant = null, maybe_material: Variant = null) -> void:
		var cframe_value: Variant = cframe_or_size if cframe_or_self == self else cframe_or_self
		var size_value: Variant = size_or_material if cframe_or_self == self else cframe_or_size
		var material_value: Variant = maybe_material if cframe_or_self == self else size_or_material
		if str(node.get_meta("roblox_class", "")) != "Terrain" or not (size_value is Vector3):
			return
		var transform: Variant = _terrain_cframe_to_world(cframe_value)
		if transform == null:
			return
		var changed: int = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").fill_block(
			node, transform, (size_value as Vector3) * _stud_scale(), material_value
		)
		if changed > 0:
			_notify_property_changed("Cells")

	func FillBall(center_or_self: Variant, center_or_radius: Variant = null, radius_or_material: Variant = null, maybe_material: Variant = null) -> void:
		var center_value: Variant = center_or_radius if center_or_self == self else center_or_self
		var radius_value: Variant = radius_or_material if center_or_self == self else center_or_radius
		var material_value: Variant = maybe_material if center_or_self == self else radius_or_material
		if str(node.get_meta("roblox_class", "")) != "Terrain" or not (center_value is Vector3):
			return
		if typeof(radius_value) not in [TYPE_INT, TYPE_FLOAT]:
			return
		var changed: int = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").fill_ball(
			node, _roblox_point_to_godot(center_value), float(radius_value), material_value
		)
		if changed > 0:
			_notify_property_changed("Cells")

	func FillCylinder(cframe_or_self: Variant, cframe_or_height: Variant = null, height_or_radius: Variant = null, radius_or_material: Variant = null, maybe_material: Variant = null) -> void:
		var cframe_value: Variant = cframe_or_height if cframe_or_self == self else cframe_or_self
		var height_value: Variant = height_or_radius if cframe_or_self == self else cframe_or_height
		var radius_value: Variant = radius_or_material if cframe_or_self == self else height_or_radius
		var material_value: Variant = maybe_material if cframe_or_self == self else radius_or_material
		if str(node.get_meta("roblox_class", "")) != "Terrain" or typeof(height_value) not in [TYPE_INT, TYPE_FLOAT] or typeof(radius_value) not in [TYPE_INT, TYPE_FLOAT]:
			return
		var transform: Variant = _terrain_cframe_to_world(cframe_value)
		if transform == null:
			return
		var scale := _stud_scale()
		var changed: int = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").fill_cylinder(
			node, transform, float(height_value) * scale, float(radius_value) * scale, material_value
		)
		if changed > 0:
			_notify_property_changed("Cells")

	func FillWedge(cframe_or_self: Variant, cframe_or_size: Variant = null, size_or_material: Variant = null, maybe_material: Variant = null) -> void:
		var cframe_value: Variant = cframe_or_size if cframe_or_self == self else cframe_or_self
		var size_value: Variant = size_or_material if cframe_or_self == self else cframe_or_size
		var material_value: Variant = maybe_material if cframe_or_self == self else size_or_material
		if str(node.get_meta("roblox_class", "")) != "Terrain" or not (size_value is Vector3):
			return
		var transform: Variant = _terrain_cframe_to_world(cframe_value)
		if transform == null:
			return
		var changed: int = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").fill_wedge(
			node, transform, (size_value as Vector3) * _stud_scale(), material_value
		)
		if changed > 0:
			_notify_property_changed("Cells")

	func FillRegion(region_or_self: Variant, region_or_resolution: Variant = null, resolution_or_material: Variant = null, maybe_material: Variant = null) -> void:
		var region: Variant = region_or_resolution if region_or_self == self else region_or_self
		var resolution: Variant = resolution_or_material if region_or_self == self else region_or_resolution
		var material_value: Variant = maybe_material if region_or_self == self else resolution_or_material
		if str(node.get_meta("roblox_class", "")) != "Terrain" or not (region is BobuxRegion3 or region is Dictionary):
			return
		if typeof(resolution) not in [TYPE_INT, TYPE_FLOAT] or int(resolution) != 4:
			push_error("Terrain:FillRegion requires resolution 4")
			return
		# Legacy imported scripts can still supply the old {CFrame, Size} record.
		var transform: Variant = _terrain_cframe_to_world(region.get("CFrame"))
		var size_value: Variant = region.get("Size")
		if transform == null or not (size_value is Vector3):
			return
		var changed: int = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").fill_block(
			node, transform, (size_value as Vector3) * _stud_scale(), material_value
		)
		if changed > 0:
			_notify_property_changed("Cells")

	func _clear_terrain(_self_arg: Variant = null) -> void:
		if str(node.get_meta("roblox_class", "")) != "Terrain":
			return
		preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").clear(node)
		_notify_property_changed("Cells")

	func WorldToCell(position_or_self: Variant, maybe_position: Variant = null) -> Vector3:
		var position_value: Variant = maybe_position if position_or_self == self else position_or_self
		if str(node.get_meta("roblox_class", "")) != "Terrain" or not (position_value is Vector3):
			return Vector3.ZERO
		var cell: Vector3 = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").world_to_cell(
			node, _roblox_point_to_godot(position_value)
		)
		return Vector3(cell.x, cell.y, -cell.z)

	func CellCenterToWorld(x_or_self: Variant, y_or_x: Variant = null, z_or_y: Variant = null, maybe_z: Variant = null) -> Vector3:
		var x_value: Variant = y_or_x if x_or_self == self else x_or_self
		var y_value: Variant = z_or_y if x_or_self == self else y_or_x
		var z_value: Variant = maybe_z if x_or_self == self else z_or_y
		if str(node.get_meta("roblox_class", "")) != "Terrain" or typeof(x_value) not in [TYPE_INT, TYPE_FLOAT] or typeof(y_value) not in [TYPE_INT, TYPE_FLOAT] or typeof(z_value) not in [TYPE_INT, TYPE_FLOAT]:
			return Vector3.ZERO
		var point: Vector3 = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").cell_center_to_world(
			node, int(x_value), int(y_value), -int(z_value)
		)
		return _godot_point_to_roblox(point)

	func CellCornerToWorld(x_or_self: Variant, y_or_x: Variant = null, z_or_y: Variant = null, maybe_z: Variant = null) -> Vector3:
		var x_value: Variant = y_or_x if x_or_self == self else x_or_self
		var y_value: Variant = z_or_y if x_or_self == self else y_or_x
		var z_value: Variant = maybe_z if x_or_self == self else z_or_y
		if str(node.get_meta("roblox_class", "")) != "Terrain" or typeof(x_value) not in [TYPE_INT, TYPE_FLOAT] or typeof(y_value) not in [TYPE_INT, TYPE_FLOAT] or typeof(z_value) not in [TYPE_INT, TYPE_FLOAT]:
			return Vector3.ZERO
		var point: Vector3 = preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").cell_corner_to_world(
			node, int(x_value), int(y_value), -int(z_value)
		)
		return _godot_point_to_roblox(point)

	func CountCells(_self_arg: Variant = null) -> int:
		return preload("res://addons/roblox_runtime/roblox_terrain_runtime.gd").count_cells(node) if str(node.get_meta("roblox_class", "")) == "Terrain" else 0

	func _terrain_cframe_to_world(value: Variant) -> Variant:
		if value is BobuxCFrame:
			return _roblox_transform_to_godot((value as BobuxCFrame).transform)
		if value is Transform3D:
			return _roblox_transform_to_godot(value)
		return null

	func _child_name_argument(value: Variant) -> String:
		# Luau numbers cross the bridge as floats. Child names use "1", the
		# script's string representation of 1, including for numbered animations.
		return String.num(value).trim_suffix(".0") if value is float else str(value)

	func FindFirstChild(name_or_self: Variant, name_or_recursive: Variant = null, maybe_recursive: Variant = false) -> BobuxInstance:
		var child_name := _child_name_argument(name_or_recursive if (name_or_self is Object and name_or_self == self) else name_or_self)
		var recursive := bool(maybe_recursive if (name_or_self is Object and name_or_self == self) else (name_or_recursive if name_or_recursive != null else false))
		if not is_instance_valid(node):
			return null
		var child := RobloxInstanceTree.find_child(node, child_name, recursive)
		return BobuxInstance.wrap(child) if child else null

	func findFirstChild(name_or_self: Variant, name_or_recursive: Variant = null, maybe_recursive: Variant = false) -> BobuxInstance:
		return FindFirstChild(name_or_self, name_or_recursive, maybe_recursive)

	func FindFirstChildOfClass(class_or_self: Variant, maybe_class: Variant = null) -> BobuxInstance:
		var requested_class := str(maybe_class if (class_or_self is Object and class_or_self == self) else class_or_self)
		if not is_instance_valid(node):
			return null
		for child in RobloxInstanceTree.children(node):
			if _node_matches_roblox_class(child, requested_class, false):
				return BobuxInstance.wrap(child)
		return null

	func FindFirstChildWhichIsA(class_or_self: Variant, class_or_recursive: Variant = null, maybe_recursive: bool = false) -> BobuxInstance:
		var colon_call: bool = class_or_self is Object and class_or_self == self
		var requested_class := str(class_or_recursive if colon_call else class_or_self)
		var recursive := maybe_recursive if colon_call else bool(class_or_recursive if class_or_recursive != null else false)
		var child := _find_child_which_is_a(node, requested_class, recursive)
		return BobuxInstance.wrap(child) if child != null else null

	func _find_child_which_is_a(parent: Node, requested_class: String, recursive: bool) -> Node:
		var children := RobloxInstanceTree.children(parent)
		for child in children:
			if _node_matches_roblox_class(child, requested_class, true):
				return child
		if recursive:
			for child in children:
				var match_: Node = _find_child_which_is_a(child, requested_class, true)
				if match_ != null:
					return match_
		return null

	func FindFirstAncestor(name_or_self: Variant, maybe_name: Variant = null) -> BobuxInstance:
		var ancestor_name := str(maybe_name if (name_or_self is Object and name_or_self == self) else name_or_self)
		var cursor := RobloxInstanceTree.parent(node)
		while cursor != null:
			if str(cursor.get_meta("Name", cursor.get_meta("block_name", cursor.name))) == ancestor_name:
				return BobuxInstance.wrap(cursor)
			cursor = RobloxInstanceTree.parent(cursor)
		return null

	func FindFirstAncestorOfClass(class_or_self: Variant, maybe_class: Variant = null) -> BobuxInstance:
		var requested_class := str(maybe_class if (class_or_self is Object and class_or_self == self) else class_or_self)
		var cursor := RobloxInstanceTree.parent(node)
		while cursor != null:
			if _node_matches_roblox_class(cursor, requested_class, false):
				return BobuxInstance.wrap(cursor)
			cursor = RobloxInstanceTree.parent(cursor)
		return null

	func FindFirstAncestorWhichIsA(class_or_self: Variant, maybe_class: Variant = null) -> BobuxInstance:
		var requested_class := str(maybe_class if (class_or_self is Object and class_or_self == self) else class_or_self)
		var cursor := RobloxInstanceTree.parent(node)
		while cursor != null:
			if _node_matches_roblox_class(cursor, requested_class, true):
				return BobuxInstance.wrap(cursor)
			cursor = RobloxInstanceTree.parent(cursor)
		return null

	func GetChildren(_self_arg: Variant = null) -> Array[BobuxInstance]:
		var native_start := Time.get_ticks_usec()
		var arr: Array[BobuxInstance] = []
		if not is_instance_valid(node):
			return arr
		for c in RobloxInstanceTree.children(node):
			arr.append(BobuxInstance.wrap(c))
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)
		return arr

	func getChildren(_self_arg: Variant = null) -> Array[BobuxInstance]:
		return GetChildren()

	func children(_self_arg: Variant = null) -> Array[BobuxInstance]:
		return GetChildren()

	func QueryDescendants(selector_or_self: Variant, maybe_selector: Variant = null) -> Dictionary:
		var selector: Variant = maybe_selector if is_same(selector_or_self, self) else selector_or_self
		if not selector is String:
			return {"error": "QueryDescendants expects a selector string"}
		var grammar := preload("res://addons/roblox_runtime/roblox_instance_selector.gd")
		var compiled := grammar.compile(selector)
		if compiled.has("error"):
			return compiled
		var matches: Array[BobuxInstance] = []
		for descendant in grammar.run(node, compiled.branches, RobloxInstanceTree.children, _matches_descendant_selector):
			matches.append(BobuxInstance.wrap(descendant))
		return {"matches": matches}

	func _matches_descendant_selector(candidate: Node, tests: Array) -> bool:
		for condition in tests:
			match condition[0]:
				"any":
					continue
				"class":
					if not _node_matches_roblox_class(candidate, condition[1], true):
						return false
				"name":
					if RobloxInstanceTree.name_of(candidate) != condition[1]:
						return false
				"tag":
					if not _node_has_roblox_tag(candidate, condition[1]):
						return false
				"attribute", "property":
					var instance := BobuxInstance.wrap(candidate)
					var actual: Variant
					if condition[0] == "attribute":
						actual = instance.GetAttribute(condition[1])
					else:
						# Only side-effect-free, exposed scalar reads in this slice.
						match condition[1]:
							"Name", "ClassName", "Anchored", "CanCollide", "CanQuery", "CanTouch", "Transparency", "Visible", "Enabled", "Value", "Text":
								actual = instance._get(StringName(condition[1]))
							_:
								return false
					if actual == null:
						return false
					if condition[2]:
						var expected: Variant = condition[3]
						if expected is float:
							if not (actual is int or actual is float) or float(actual) != expected:
								return false
						elif typeof(actual) != typeof(expected) or actual != expected:
							return false
		return true

	func GetActor(_self_arg: Variant = null) -> BobuxInstance:
		# Actor ownership is the nearest logical ancestor, not the receiver.
		return FindFirstAncestorOfClass("Actor")

	func GetDescendants(_self_arg: Variant = null) -> Array[BobuxInstance]:
		var native_start := Time.get_ticks_usec()
		var arr: Array[BobuxInstance] = []
		if not is_instance_valid(node):
			return arr
		_collect_descendants(node, arr)
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)
		return arr

	func _collect_descendants(root_node: Node, out: Array[BobuxInstance]) -> void:
		for child in RobloxInstanceTree.children(root_node):
			out.append(BobuxInstance.wrap(child))
			_collect_descendants(child, out)

	static func _is_native_helper(child: Node) -> bool:
		return RobloxInstanceTree.is_native_helper(child)

	func Destroy(_self_arg: Variant = null) -> void:
		if not is_instance_valid(node) or bool(node.get_meta("_bobux_destroyed",false)): return
		node.set_meta("_bobux_destroyed",true)
		Destroying.Fire()
		# A completed Script still owns callbacks and may have no scheduled
		# work to make the runtime notice that it was destroyed. ModuleScript
		# loaders have no Script runtime marker and can finish their require.
		if node.has_meta("bobux_script_runtime_id"):
			var tree := Engine.get_main_loop() as SceneTree
			var engine := tree.root.get_node_or_null("LuaScriptEngine") if tree != null else null
			if engine != null:
				engine.stop_script(int(node.get_meta("bobux_script_runtime_id")))
		# Destruction ends hierarchy membership and connections immediately.
		# Ordinary Lua references still own readable/writable object identity.
		for child in RobloxInstanceTree.children(node): BobuxInstance.wrap(child).Destroy()
		if node.get_parent() != null:
			if node.get_meta("roblox_class", "") == "Sound": RobloxSoundRuntime.play_on_remove(node, false)
			var old_collection_scope := _reparent_preserving_pose(null)
			_collection_scope_changed(old_collection_scope, null)
			# External listeners can start a yielding callback before this
			# Instance disconnects its signals.
			_emit_shared_event("AncestryChanged", [self, null])
		for event in (node.get_meta("_bobux_event_registry",{}) as Dictionary).values():
			if event is BobuxEvent:
				for connection in event.connections.duplicate():
					if connection is BobuxConnection: connection.Disconnect()
				event.connections.clear()
		for bridge in node.get_meta("_bobux_signal_callbacks",[]):
			if node.is_connected(bridge.signal,bridge.callback): node.disconnect(bridge.signal,bridge.callback)
		node.remove_meta("_bobux_signal_callbacks")
		_owns_destroyed_node=true
		_owns_orphan_node=false
		_orphan_parent_proxy=null
		node.set_meta("_bobux_orphan_tree",false)
		node.set_meta("_bobux_instance_wrapper",weakref(self))

	static func _clone_archivable(candidate: Node) -> bool:
		return bool(candidate.get_meta("Archivable",candidate.get_meta("roblox_properties",{}).get("Archivable",true)))

	static func _prune_unarchivable_clone(candidate: Node) -> void:
		for child in candidate.get_children():
			if not _clone_archivable(child):
				candidate.remove_child(child)
				child.free()
			else: _prune_unarchivable_clone(child)

	func Clone(_self_arg: Variant = null) -> Variant:
		if is_instance_valid(node):
			if str(node.get_meta("roblox_class","")) in ["StarterPlayerScripts","StarterCharacterScripts"]:
				return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(preload("res://addons/roblox_runtime/roblox_instance_tree.gd").full_name(node)+" cannot be cloned")
			if not _clone_archivable(node): return null
			var native_start := Time.get_ticks_usec()
			if node.has_meta("_bobux_render_batch") or node.has_meta("_bobux_contains_render_batches"):
				preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)
			var dupe := node.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_USE_INSTANTIATION)
			_store_cloned_viewport_poses(node, dupe)
			_prune_unarchivable_clone(dupe)
			_reset_clone_metadata(dupe)
			if dupe is Node3D and node.get_meta("roblox_class", "") not in ["Attachment", "Bone"]:
				var pose := _spatial_pose(node)
				pose.origin -= _coordinate_origin()
				(dupe as Node3D).transform = pose
				dupe.set_meta("_bobux_detached_stud_scale", _stud_scale())
			if _rekey_clone_tree(dupe, node, true) >= RobloxRenderBatches.MIN_CLONE_NODES:
				dupe.set_meta("_bobux_large_render_clone", true)
			dupe.set_meta("bobux_runtime_generated", true)
			var clone_proxy := BobuxInstance.wrap(dupe)
			preload("res://addons/roblox_runtime/roblox_instance_ownership.gd").configure(clone_proxy, true, BobuxInstance.wrap)
			var engine: Node = Engine.get_main_loop().root.get_node_or_null("LuaScriptEngine")
			if engine != null and engine._profile_runtime_spans_enabled and Time.get_ticks_usec() - native_start >= 100000:
				print("[runtime-clone] name=", RobloxInstanceTree.name_of(node), " elapsed_us=", Time.get_ticks_usec() - native_start)
			if engine != null: engine._exclude_native_work(native_start)
			return clone_proxy
		return null

	func clone(_self_arg: Variant = null) -> Variant:
		return Clone()

	static func _store_cloned_viewport_poses(source: Node, copy: Node) -> void:
		if source.get_meta("roblox_class", "") == "ViewportFrame":
			var props: Dictionary = copy.get_meta("roblox_properties", {}).duplicate(false)
			var assigned: Variant = BobuxInstance.wrap(source)._get(&"CurrentCamera")
			if assigned != null and is_instance_valid(assigned.node) and assigned.node is Camera3D:
				props["BobuxViewportPose"] = preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").camera_pose(assigned.node)
			props.erase("CurrentCamera")
			copy.set_meta("roblox_properties", props)
			copy.remove_meta("_bobux_viewport_camera")
			copy.remove_meta("CurrentCamera")
		var count := mini(source.get_child_count(), copy.get_child_count())
		for index in count:
			_store_cloned_viewport_poses(source.get_child(index), copy.get_child(index))

	static func _reset_clone_metadata(clone_node: Node) -> void:
		if clone_node.has_method("face_property"):
			# Native Clone resets this unsaved, nonreplicated local override.
			if clone_node.has_meta("LocalTransparencyModifier"): clone_node.remove_meta("LocalTransparencyModifier")
			var old_properties: Dictionary = clone_node.get_meta("roblox_properties", {})
			if old_properties.has("LocalTransparencyModifier"):
				var properties := old_properties.duplicate(false)
				properties.erase("LocalTransparencyModifier")
				clone_node.set_meta("roblox_properties", properties)
		# Node.duplicate shares Materials. A material previously made editable by
		# the source still carries its source owner ID; without detaching here,
		# the source's next Color write silently recolors the clone too.
		if clone_node is MeshInstance3D:
			var mesh_node := clone_node as MeshInstance3D
			if mesh_node.material_override is StandardMaterial3D:
				var source := mesh_node.material_override as StandardMaterial3D
				if source.has_meta("bobux_material_owner_id"):
					var copy := source.duplicate(false) as StandardMaterial3D
					copy.set_meta("bobux_material_owner_id", clone_node.get_instance_id())
					mesh_node.material_override = copy
			elif mesh_node.mesh != null:
				for index in mesh_node.mesh.get_surface_count():
					var source := mesh_node.get_active_material(index) as StandardMaterial3D
					if source != null and source.has_meta("bobux_material_owner_id"):
						var copy := source.duplicate(false) as StandardMaterial3D
						copy.set_meta("bobux_material_owner_id", clone_node.get_instance_id())
						mesh_node.set_surface_override_material(index, copy)
		for key in clone_node.get_meta_list():
			var name_ := str(key)
			if name_.begins_with("_bobux_") or name_ in ["bobux_script_runtime_id", "bobux_character_body_instance_id", "bobux_character_instance_id", "bobux_vehicle_motor_id", "bobux_tool_equipped", "bobux_equipped_character_id", "bobux_bound_target_path", "bobux_lua_event_bound"]:
				clone_node.remove_meta(key)
		for child in clone_node.get_children():
			if _is_native_helper(child) and not child is StaticBody3D:
				clone_node.remove_child(child)
				child.free()
			else: _reset_clone_metadata(child)

	static func _clone_source_map(source: Node, copy: Node, result: Dictionary) -> void:
		result[source.get_instance_id()]=copy
		InlineStaticShape.copy_combined(source, copy)
		var immutable: Variant = source.get_meta("roblox_properties", false)
		if immutable is Dictionary and immutable.is_read_only():
			copy.set_meta("roblox_properties", immutable)
		if copy.get_child_count() == 0:
			return
		var children_by_name: Dictionary={}
		for child in source.get_children(): children_by_name[child.name]=child
		for child in copy.get_children():
			if children_by_name.has(child.name): _clone_source_map(children_by_name[child.name],child,result)

	static func _rekey_clone_tree(root_node: Node, source_node: Node = null, copy_drag_state := false) -> int:
		var pending: Array[Node] = [root_node]
		var all: Array[Node] = []
		var replacements := {}
		var refs := {}
		var sources: Dictionary={}
		if source_node!=null: _clone_source_map(source_node,root_node,sources)
		while not pending.is_empty():
			var child: Node = pending.pop_back()
			all.append(child)
			pending.append_array(child.get_children())
			var old_ref := str(child.get_meta("roblox_ref", ""))
			var new_ref := "clone:%d" % child.get_instance_id()
			if not old_ref.is_empty(): replacements[old_ref] = new_ref
			refs[new_ref] = child.get_instance_id()
			child.set_meta("roblox_ref", new_ref)
		for source_id in sources:
			replacements[str(source_id)]=str(sources[source_id].get_meta("roblox_ref"))
		for child in all:
			# An immutable property bag can also be shared by the clone. Only
			# nodes with references to remap need a separate bag immediately.
			var props: Dictionary = child.get_meta("roblox_properties", {})
			if not props.is_read_only():
				props = props.duplicate(false)
			if child.get_meta("roblox_class", "") == "Animation":
				var content := str(props.get("AnimationId", ""))
				if content.begins_with(RobloxAnimationClip.PLACE_CLIP_PREFIX):
					var local_ref := content.trim_prefix(RobloxAnimationClip.PLACE_CLIP_PREFIX)
					if replacements.has(local_ref):
						if props.is_read_only(): props = props.duplicate(false)
						props["AnimationId"] = RobloxAnimationClip.PLACE_CLIP_PREFIX + replacements[local_ref]
			var keys := ["PrimaryPart", "Part0", "Part1", "Attachment0", "Attachment1", "Adornee"]
			if str(child.get_meta("roblox_class", "")) == "ObjectValue": keys.append("Value")
			if str(child.get_meta("roblox_class", "")) == "ViewportFrame": keys.append("CurrentCamera")
			for key in keys:
				var raw: Variant = child.get_meta(key) if child.has_meta(key) else props.get(key)
				var referenced: Node=raw.node if raw is BobuxInstance else (raw if raw is Node else null)
				var old := str(referenced.get_instance_id()) if is_instance_valid(referenced) else (str(int(raw)) if raw is float else str(raw))
				if replacements.has(old):
					if props.is_read_only(): props = props.duplicate(false)
					props[key] = replacements[old]
					child.set_meta(key, replacements[old])
			child.set_meta("roblox_properties", props)
		root_node.set_meta("_bobux_clone_refs", refs)
		if copy_drag_state and source_node != null:
			_copy_drag_detector_clone_state(source_node, sources)
		return all.size()

	static func _copy_drag_detector_clone_state(source: Node, clones: Dictionary) -> void:
		var target: Node = clones.get(source.get_instance_id())
		if target != null and source.has_method("has_drag_property") and target.has_method("inherit_clone_state"):
			target.inherit_clone_state(source, clones)
		for child in source.get_children():
			if clones.has(child.get_instance_id()):
				_copy_drag_detector_clone_state(child, clones)

	func _is_node_under_workspace(candidate: Node) -> bool:
		var cursor := candidate
		while cursor != null:
			var roblox_class := str(cursor.get_meta("roblox_class", ""))
			if roblox_class == "Workspace" or cursor.name in ["Workspace", "Blocks"]:
				return true
			cursor = cursor.get_parent()
		return false

	func _detach_parent(play_remove_audio: bool = true) -> void:
		if node.get_parent() == null: return
		if play_remove_audio: RobloxSoundRuntime.play_on_remove(node)
		var old_collection_scope := _reparent_preserving_pose(null)
		preload("res://addons/roblox_runtime/roblox_instance_ownership.gd").configure(self, true, BobuxInstance.wrap)
		_set_template_tree_visible(node, false)
		_collection_scope_changed(old_collection_scope, null)
		AncestryChanged.Fire(self, null)
		_notify_property_changed("Parent")

	func _set_template_tree_visible(root_node: Node, visible_in_world: bool, preview: bool = false, importer: RefCounted = null) -> void:
		if (visible_in_world or preview) and importer == null:
			var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine") if node.is_inside_tree() else null
			if engine != null: importer = engine.template_importer_for(node)
		if (visible_in_world or preview) and root_node is MeshInstance3D and bool(root_node.get_meta("bobux_deferred_geometry", false)):
			if importer == null:
				importer = preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
				importer.scale_factor = _stud_scale()
			importer.materialize_template_part(root_node)
		var existing_adapter := root_node.get_node_or_null("RobloxPartPhysics") if root_node is MeshInstance3D else null
		if root_node is MeshInstance3D:
			if visible_in_world and not preview:
				if root_node.has_meta(PublishedPartPhysics.SUSPENDED_META):
					root_node.remove_meta(PublishedPartPhysics.SUSPENDED_META)
			elif existing_adapter != null or root_node.has_meta(PublishedPartPhysics.PUBLISHED_STATIC_META):
				root_node.set_meta(PublishedPartPhysics.SUSPENDED_META, true)
		if root_node is MeshInstance3D and (
			root_node.has_meta(PublishedPartPhysics.PUBLISHED_STATIC_META)
			or bool(root_node.get_meta("roblox_properties", {}).get("BobuxTemplateOnly", false))
		):
			PublishedPartPhysics.update_template_collision(root_node, visible_in_world and not preview)
		if root_node is Node3D:
			(root_node as Node3D).visible = visible_in_world and not preview
		if root_node is MeshInstance3D:
			var separated := preview or RobloxInstanceTree.world_model_ancestor(root_node) != null
			# body_for already initializes a newly created adapter. Rebuild only
			# an existing collider whose transform could have changed on reparent.
			if existing_adapter != null and root_node.is_inside_tree():
				existing_adapter.sync_from_part()
			for helper in root_node.get_children():
				if helper is StaticBody3D:
					var original_layer := int(helper.get_meta("_bobux_viewport_original_layer", -1))
					if separated and original_layer < 0:
						helper.set_meta("_bobux_viewport_original_layer", helper.collision_layer)
						helper.collision_layer = 0
					elif not separated and original_layer >= 0:
						if visible_in_world or not helper.has_meta(preload("res://addons/roblox_runtime/roblox_part_physics.gd").TEMPLATE_BOX_META):
							helper.collision_layer = original_layer
						helper.remove_meta("_bobux_viewport_original_layer")
		if visible_in_world:
			root_node.set_meta("BobuxTemplateOnly", false)
			if root_node is GPUParticles3D:
				preload("res://addons/roblox_runtime/roblox_particles.gd").configure(root_node, _stud_scale())
		if root_node.get_meta("roblox_class", "") in RobloxJointRuntime.RIGID_CLASSES:
			if visible_in_world and not preview:
				RobloxJointRuntime.refresh_authored_joint(root_node)
			else:
				var joint_adapter := root_node.get_node_or_null("RobloxJointRuntime")
				if joint_adapter != null: joint_adapter.request_refresh()
		var children_in_preview: bool = preview or (root_node is Control and root_node.get_meta("roblox_class", "") == "ViewportFrame")
		for child in root_node.get_children():
			# Collider masks are synchronized on their authored Part above.
			if root_node is MeshInstance3D and (child is StaticBody3D or child is CollisionShape3D) and _is_native_helper(child):
				continue
			_set_template_tree_visible(child, visible_in_world, children_in_preview, importer)

	func remove(_self_arg: Variant = null) -> void:
		Destroy()

	func WaitForChild(name_or_self: Variant, name_or_timeout: Variant = null, maybe_timeout: Variant = 5.0) -> BobuxInstance:
		var child_name := _child_name_argument(name_or_timeout if (name_or_self is Object and name_or_self == self) else name_or_self)
		if not is_instance_valid(node):
			return null
		var child = RobloxInstanceTree.find_child(node, child_name, false)
		if child:
			return BobuxInstance.wrap(child)
		# The complete DataModel is installed before scripts start, so an absent
		# child is returned immediately instead of blocking the render thread.
		return null

	func IsA(class_or_self: Variant, maybe_class: Variant = null) -> bool:
		var p_class_name := str(maybe_class if (class_or_self is Object and class_or_self == self) else class_or_self)
		if not is_instance_valid(node):
			return false
		return _node_matches_roblox_class(node, p_class_name, true)

	func _node_matches_roblox_class(candidate: Node, requested_class: String, include_inheritance: bool) -> bool:
		if not is_instance_valid(candidate) or requested_class.is_empty():
			return false
		var roblox_class := str(candidate.get_meta("roblox_class", ""))
		if roblox_class.is_empty() and candidate is Camera3D:
			roblox_class = "Camera"
		if roblox_class.is_empty() and RobloxInstanceTree.is_root(candidate):
			roblox_class = "DataModel"
		if roblox_class.is_empty():
			# Legacy script-facing nodes created before Roblox metadata was added.
			if str(candidate.get_meta("shape_type", "")) == requested_class:
				return true
			return candidate.is_class(requested_class) if include_inheritance else candidate.get_class() == requested_class
		if roblox_class == requested_class:
			return true
		if not include_inheritance:
			return false
		# A forward-compatible imported class still participates as an Instance.
		var catalog_class := roblox_class if RobloxClassCatalog.CLASSES.has(roblox_class) else "Instance"
		return RobloxClassCatalog.derives_from(catalog_class, requested_class)

	func IsDescendantOf(parent_or_self: Variant, maybe_parent: Variant = null) -> bool:
		var parent: BobuxInstance = maybe_parent as BobuxInstance if (parent_or_self is Object and parent_or_self == self) else parent_or_self as BobuxInstance
		if not is_instance_valid(node) or parent == null or not is_instance_valid(parent.node):
			return false
		return RobloxInstanceTree.is_ancestor(parent.node, node)

	func IsAncestorOf(child_or_self: Variant, maybe_child: Variant = null) -> bool:
		var child_variant: Variant = maybe_child if (child_or_self is Object and child_or_self == self) else child_or_self
		var child_node := _node_from_instance_variant(child_variant)
		return RobloxInstanceTree.is_ancestor(node, child_node)

	func GetConnectedParts(self_or_recursive: Variant = null, maybe_recursive: Variant = null) -> Array[BobuxInstance]:
		var result: Array[BobuxInstance]=[]
		if not is_instance_valid(node) or not node.is_inside_tree(): return result
		var recursive := bool(maybe_recursive) if (self_or_recursive is Object and self_or_recursive == self) and maybe_recursive != null else bool(self_or_recursive) if self_or_recursive != null and not (self_or_recursive is Object and self_or_recursive == self) else false
		for connected in preload("res://addons/roblox_runtime/roblox_joint_graph.gd").connected(node,recursive,_joint_endpoint):
			result.append(BobuxInstance.wrap(connected))
		return result

	static func _joint_endpoint(joint: Node, value: Variant) -> Node:
		var target:=BobuxInstance.wrap(joint)._resolve_instance_reference(value)
		return target.node if target!=null else null

	func FindPartOnRayResult(ray_or_self: Variant, ray_or_ignore: Variant = null, ignore_or_terrain: Variant = null, _terrain_cells_are_cubes: Variant = false) -> Array:
		var ray: Variant = ray_or_ignore if (ray_or_self is Object and ray_or_self == self) else ray_or_self
		var ignore: Variant = ignore_or_terrain if (ray_or_self is Object and ray_or_self == self) else ray_or_ignore
		return _perform_roblox_raycast(ray, ignore)

	func FindPartOnRayWithIgnoreListResult(ray_or_self: Variant, ray_or_ignore: Variant = null, ignore_or_terrain: Variant = null, _terrain_cells_are_cubes: Variant = false) -> Array:
		return FindPartOnRayResult(ray_or_self, ray_or_ignore, ignore_or_terrain, _terrain_cells_are_cubes)

	func FindPartOnRay(ray_or_self: Variant, ray_or_ignore: Variant = null, ignore_or_terrain: Variant = null, terrain_cells_are_cubes: Variant = false) -> Array:
		return FindPartOnRayResult(ray_or_self, ray_or_ignore, ignore_or_terrain, terrain_cells_are_cubes)

	func FindPartOnRayWithIgnoreList(ray_or_self: Variant, ray_or_ignore: Variant = null, ignore_or_terrain: Variant = null, terrain_cells_are_cubes: Variant = false) -> Array:
		return FindPartOnRayWithIgnoreListResult(ray_or_self, ray_or_ignore, ignore_or_terrain, terrain_cells_are_cubes)

	func Raycast(origin_or_self: Variant, origin_or_direction: Variant = null, direction_or_params: Variant = null, maybe_params: Variant = null) -> Variant:
		var origin: Variant = origin_or_direction if (origin_or_self is Object and origin_or_self == self) else origin_or_self
		var direction: Variant = direction_or_params if (origin_or_self is Object and origin_or_self == self) else origin_or_direction
		var params: Variant = maybe_params if (origin_or_self is Object and origin_or_self == self) else direction_or_params
		if not origin is Vector3 or not origin.is_finite() or not direction is Vector3 or not direction.is_finite():
			return RobloxAttributePolicy.error_value("Raycast expects finite Vector3 origin and direction")
		if not _valid_cast_params(params): return RobloxAttributePolicy.error_value("Raycast expects RaycastParams")
		if not is_instance_valid(node) or not node.is_inside_tree() or direction == Vector3.ZERO:
			return null
		var options := params as BobuxRaycastParams if params != null else BobuxRaycastParams.new()
		var groups := RobloxCollisionGroups.for_queries(node)
		if node.get_meta("roblox_class", "") == "WorldModel":
			return _filtered_raycast(origin, direction, options, groups)
		var result := _perform_roblox_raycast(BobuxRay.new(origin, direction), options.ray_exclusions())
		if not result.is_empty() and result[0] != null:
			if options.query_hit(result[0].node, groups):
				return _ray_result(result[0], result[1], result[2], result[3], (origin as Vector3).distance_to(result[1]))
			return _filtered_raycast(origin, direction, options, groups)
		# Filtered rays can target parts inside a shared collider or parts that
		# have query geometry without a body. Resolve those in the part index.
		if options.has_instance_filter() or options.RespectCanCollide or options.IgnoreWater:
			return _filtered_raycast(origin, direction, options, groups)
		return null

	func _filtered_raycast(origin: Vector3, direction: Vector3, options: BobuxRaycastParams, groups: RefCounted) -> Variant:
		var start := _roblox_point_to_godot(origin)
		var queries := RobloxShapeQueries.for_world(node)
		var hit: Dictionary = queries.ray(node, start, start + _roblox_velocity_to_godot(direction), options.query_hit.bind(groups))
		return _shape_hit(hit, start)

	func Blockcast(frame_or_self: Variant, size_or_frame: Variant, direction_or_size: Variant, params_or_direction: Variant = null, maybe_params: Variant = null) -> Variant:
		var colon: bool = frame_or_self is BobuxInstance and frame_or_self == self
		var frame: Variant = size_or_frame if colon else frame_or_self
		var size_: Variant = direction_or_size if colon else size_or_frame
		var direction: Variant = params_or_direction if colon else direction_or_size
		var params: Variant = maybe_params if colon else params_or_direction
		var error := _cast_argument_error(direction, params)
		if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
		if not frame is BobuxCFrame or not frame.transform.is_finite() or not size_ is Vector3 or not size_.is_finite():
			return RobloxAttributePolicy.error_value("Blockcast expects a finite CFrame and Vector3 size")
		var dimensions: Vector3 = size_.abs()
		if dimensions[dimensions.max_axis_index()] > 512.0: return RobloxAttributePolicy.error_value("Blockcast maximum side length is 512 studs")
		if size_ == Vector3.ZERO and (params == null or params.Margin == 0.0): return Raycast(frame.transform.origin, direction, params)
		var box := BoxShape3D.new()
		box.size = (dimensions * _stud_scale()).max(Vector3.ONE * 0.0001)
		var pose := _roblox_transform_to_godot(frame.transform)
		return _cast_query([box], pose, pose * AABB(-box.size * 0.5, box.size), direction, params)

	func Spherecast(position_or_self: Variant, position_or_radius: Variant, radius_or_direction: Variant, direction_or_params: Variant = null, maybe_params: Variant = null) -> Variant:
		var colon: bool = position_or_self is BobuxInstance and position_or_self == self
		var position_: Variant = position_or_radius if colon else position_or_self
		var radius: Variant = radius_or_direction if colon else position_or_radius
		var direction: Variant = direction_or_params if colon else radius_or_direction
		var params: Variant = maybe_params if colon else direction_or_params
		var error := _cast_argument_error(direction, params)
		if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
		if not position_ is Vector3 or not position_.is_finite() or not (radius is int or radius is float) or not is_finite(float(radius)) or radius < 0.0 or radius > 256.0:
			return RobloxAttributePolicy.error_value("Spherecast expects a finite position and a radius between 0 and 256 studs")
		if radius == 0 and (params == null or params.Margin == 0.0): return Raycast(position_, direction, params)
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(float(radius) * _stud_scale(), 0.00005)
		var pose := Transform3D(Basis.IDENTITY, _roblox_point_to_godot(position_))
		var extent := Vector3.ONE * sphere.radius
		return _cast_query([sphere], pose, AABB(pose.origin - extent, extent * 2.0), direction, params)

	func Shapecast(part_or_self: Variant, part_or_direction: Variant, direction_or_params: Variant = null, params_or_frame: Variant = null, frame_or_size: Variant = null, maybe_size: Variant = null) -> Variant:
		var colon: bool = part_or_self is BobuxInstance and part_or_self == self
		var source := _node_from_instance_variant(part_or_direction if colon else part_or_self) as MeshInstance3D
		var direction: Variant = direction_or_params if colon else part_or_direction
		var params: Variant = params_or_frame if colon else direction_or_params
		var frame: Variant = frame_or_size if colon else params_or_frame
		var size_: Variant = maybe_size if colon else frame_or_size
		var error := _cast_argument_error(direction, params)
		if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
		if not is_instance_valid(source) or not RobloxSpatialQuery.is_part(source): return RobloxAttributePolicy.error_value("Shapecast expects a BasePart")
		if frame != null and (not frame is BobuxCFrame or not frame.transform.is_finite()): return RobloxAttributePolicy.error_value("Shapecast expects a finite CFrame override")
		if size_ != null and (not size_ is Vector3 or not size_.is_finite() or size_[size_.min_axis_index()] < 0.0 or size_[size_.max_axis_index()] > 512.0):
			return RobloxAttributePolicy.error_value("Shapecast expects a size override between 0 and 512 studs")
		var source_pose := _spatial_pose(source)
		var local_bounds := RobloxSpatialQuery.bounds(source)
		var dimensions: Vector3 = local_bounds.size * source_pose.basis.get_scale().abs() if size_ == null else size_ * _stud_scale()
		if not dimensions.is_finite() or dimensions[dimensions.max_axis_index()] > 512.0 * _stud_scale(): return RobloxAttributePolicy.error_value("Shapecast maximum side length is 512 studs")
		var pose := Transform3D(source_pose.basis.orthonormalized(), source_pose * local_bounds.get_center())
		if frame != null: pose = _roblox_transform_to_godot(frame.transform)
		var item := RobloxShapeQueries.geometry(source, pose, dimensions.max(Vector3.ONE * 0.0001))
		return _cast_query(item.shapes, item.frame, item.bounds, direction, params, source)

	func GetPartsInPart(part_or_self: Variant, part_or_params: Variant = null, maybe_params: Variant = null) -> Variant:
		var colon: bool = part_or_self is BobuxInstance and part_or_self == self
		var source := _node_from_instance_variant(part_or_params if colon else part_or_self) as MeshInstance3D
		var params: Variant = maybe_params if colon else part_or_params
		if not is_instance_valid(source) or not RobloxSpatialQuery.is_part(source): return RobloxAttributePolicy.error_value("GetPartsInPart expects a BasePart")
		if params != null and not params is BobuxOverlapParams: return RobloxAttributePolicy.error_value("GetPartsInPart expects OverlapParams")
		if not is_instance_valid(node) or not node.is_inside_tree() or not source.is_inside_tree(): return []
		var options := params as BobuxOverlapParams if params != null else BobuxOverlapParams.new()
		var queries := RobloxShapeQueries.for_world(node)
		var result: Array[BobuxInstance] = []
		for part in queries.overlap(node, source, options.Tolerance * _stud_scale(), options.MaxParts, options.query_hit.bind(RobloxCollisionGroups.for_queries(node))):
			result.append(BobuxInstance.wrap(part))
		return result

	func _cast_argument_error(direction: Variant, params: Variant) -> String:
		if not direction is Vector3 or not direction.is_finite(): return "Shapecast expects a finite Vector3 direction"
		if direction.length() > 1024.0: return "Shapecast maximum distance is 1024 studs"
		if not _valid_cast_params(params): return "Shapecast expects RaycastParams"
		return ""

	func _valid_cast_params(params: Variant) -> bool:
		return params == null or (params is BobuxRaycastParams and not params is BobuxOverlapParams)

	func _cast_query(shapes: Array[Shape3D], pose: Transform3D, bounds: AABB, direction: Vector3, params: Variant, source: Node = null) -> Variant:
		if not is_instance_valid(node) or not node.is_inside_tree() or direction == Vector3.ZERO: return null
		var started := Time.get_ticks_usec()
		var options := params as BobuxRaycastParams if params != null else BobuxRaycastParams.new()
		var queries := RobloxShapeQueries.for_world(node)
		var hit: Dictionary = queries.cast(node, shapes, pose, bounds, _roblox_velocity_to_godot(direction), options.Margin * _stud_scale(), source, options.query_hit.bind(RobloxCollisionGroups.for_queries(node)))
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(started)
		return _shape_hit(hit, pose.origin)

	func _shape_hit(hit: Dictionary, origin: Vector3) -> Variant:
		if hit.is_empty() or not is_instance_valid(hit.get("part", null)): return null
		var part: Node = hit.part
		var position_: Vector3 = hit.get("position", hit.get("point", origin))
		var distance: float = float(hit.get("distance", position_.distance_to(origin))) / _stud_scale()
		var material: Variant = part.get_meta("material_type", part.get_meta("Material", part.get_meta("roblox_properties", {}).get("Material", "Plastic")))
		if hit.has("terrain_material"):
			material = hit.terrain_material
		return _ray_result(BobuxInstance.wrap(part), _godot_point_to_roblox(position_), _godot_direction_to_roblox(hit.normal), material, distance)

	func _ray_result(part: BobuxInstance, position_: Vector3, normal: Vector3, material: Variant, distance: float) -> BobuxRaycastResult:
		if material is String: material = material.get_slice(".", material.count("."))
		var material_value: Variant = RobloxAnimationClip.enum_value("Material", material)
		return BobuxRaycastResult.new({
			"Instance": part, "Position": position_, "Normal": normal, "Distance": distance,
			"Material": int(material_value) if material_value != null else 256,
		})

	func GetPartBoundsInRadius(position_or_self: Variant, position_or_radius: Variant = null, radius_or_params: Variant = null, maybe_params: Variant = null) -> Array[BobuxInstance]:
		var native_start := Time.get_ticks_usec()
		var colon: bool = position_or_self is Object and position_or_self == self
		var position_: Variant = position_or_radius if colon else position_or_self
		var radius_: Variant = radius_or_params if colon else position_or_radius
		var params: Variant = maybe_params if colon else radius_or_params
		var result: Array[BobuxInstance] = []
		if not position_ is Vector3 or not (radius_ is float or radius_ is int): return result
		var max_parts := 0
		var respect := false
		var groups := RobloxCollisionGroups.for_queries(node)
		var instance_filter := _default_query_group_filter(groups)
		var tolerance := 0.0
		if params is BobuxOverlapParams:
			instance_filter = params.query_matches.bind(groups)
			max_parts = params.MaxParts
			respect = params.RespectCanCollide
			tolerance = params.Tolerance
		for part in RobloxSpatialQuery.in_radius(node, _roblox_point_to_godot(position_), (float(radius_) + tolerance) * _stud_scale(), [], false, max_parts, respect, instance_filter):
			result.append(BobuxInstance.wrap(part))
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)
		return result

	func FindPartsInRegion3(region_or_self: Variant, region_or_ignore: Variant = null, ignore_or_max: Variant = null, maybe_max: Variant = 20) -> Array[BobuxInstance]:
		var colon := region_or_self is BobuxInstance
		var region: Variant = region_or_ignore if colon else region_or_self
		var ignored: Variant = ignore_or_max if colon else region_or_ignore
		var limit: Variant = maybe_max if colon else ignore_or_max
		if not (region is BobuxRegion3 or region is Dictionary) or not region.get("CFrame") is BobuxCFrame or not region.get("Size") is Vector3: return []
		var params := BobuxOverlapParams.new()
		if ignored != null: params.FilterDescendantsInstances = [ignored]
		params.MaxParts = int(limit) if limit != null else 20
		return GetPartBoundsInBox(region.CFrame, region.Size, params)

	func GetPartBoundsInBox(frame_or_self: Variant, frame_or_size: Variant = null, size_or_params: Variant = null, maybe_params: Variant = null) -> Array[BobuxInstance]:
		var native_start := Time.get_ticks_usec()
		var colon := frame_or_self is BobuxInstance
		var frame: Variant = frame_or_size if colon else frame_or_self
		var size_: Variant = size_or_params if colon else frame_or_size
		var params: Variant = maybe_params if colon else size_or_params
		var result: Array[BobuxInstance] = []
		if not frame is BobuxCFrame or not size_ is Vector3: return result
		var groups := RobloxCollisionGroups.for_queries(node)
		var instance_filter: Callable = params.query_matches.bind(groups) if params is BobuxOverlapParams else _default_query_group_filter(groups)
		var count: int = params.MaxParts if params is BobuxOverlapParams else 0
		var respect: bool = params.RespectCanCollide if params is BobuxOverlapParams else false
		var tolerance: float = params.Tolerance if params is BobuxOverlapParams else 0.0
		for part in RobloxSpatialQuery.in_box(node, _roblox_transform_to_godot(frame.transform), (size_.abs() + Vector3.ONE * tolerance * 2) * _stud_scale(), [], false, count, respect, instance_filter):
			result.append(BobuxInstance.wrap(part))
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)
		return result

	func _default_query_group_filter(groups: RefCounted) -> Callable:
		if groups == null or not groups.restricted: return Callable()
		return func(part: Node) -> bool: return groups.collidable(RobloxCollisionGroups.DEFAULT, RobloxCollisionGroups.part_group(part, groups))

	func _perform_roblox_raycast(ray_variant: Variant, ignore: Variant) -> Array:
		if not (ray_variant is BobuxRay) or not is_instance_valid(node) or not node.is_inside_tree():
			return [null, Vector3.ZERO, Vector3.ZERO, "Air"]
		var ray := ray_variant as BobuxRay
		var start := _roblox_point_to_godot(ray.Origin)
		var finish := start + _roblox_velocity_to_godot(ray.Direction)
		if start.is_equal_approx(finish):
			return [null, ray.Origin, Vector3.ZERO, "Air"]
		if node.get_meta("roblox_class", "") == "WorldModel":
			var filters: Array[Node] = []
			var params := ignore as BobuxRaycastParams
			var requested: Variant = params.FilterDescendantsInstances if params != null else ignore
			for value in requested if requested is Array else [requested]:
				var filter := _node_from_instance_variant(value)
				if filter != null:
					filters.append(filter)
			var isolated_hit := preload("res://addons/roblox_runtime/roblox_spatial_query.gd").raycast_world_model(node, start, finish, filters, params != null and params.FilterType == 1, params != null and params.RespectCanCollide)
			if isolated_hit.is_empty():
				return [null, ray.Origin + ray.Direction, Vector3.ZERO, "Air"]
			var isolated_part: Node = isolated_hit.part
			return [BobuxInstance.wrap(isolated_part), _godot_point_to_roblox(isolated_hit.position), _godot_direction_to_roblox(isolated_hit.normal), isolated_part.get_meta("material_type", isolated_part.get_meta("Material", "Plastic"))]
		var viewport := node.get_viewport()
		var world := viewport.find_world_3d() if viewport != null else null
		if world == null:
			return [null, ray.Origin + ray.Direction, Vector3.ZERO, "Air"]
		var query := PhysicsRayQueryParameters3D.create(start, finish)
		query.collision_mask = STUDIO_WORLD_COLLISION_MASK
		query.collide_with_bodies = true
		query.collide_with_areas = true
		var exclusions: Array[RID] = []
		if ignore is BobuxRaycastParams:
			var raycast_params := ignore as BobuxRaycastParams
			if raycast_params.FilterType == 1:
				var included: Array[RID] = []
				_collect_raycast_exclusions(raycast_params.FilterDescendantsInstances, included)
				var all_colliders: Array[RID] = []
				_collect_collision_rids(node, all_colliders)
				for collider_rid in all_colliders:
					if not included.has(collider_rid):
						exclusions.append(collider_rid)
			else:
				_collect_raycast_exclusions(raycast_params.FilterDescendantsInstances, exclusions)
		else:
			_collect_raycast_exclusions(ignore, exclusions)
		query.exclude = exclusions
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return [null, ray.Origin + ray.Direction, Vector3.ZERO, "Air"]
		var hit_part := _part_from_raycast_collider(hit.get("collider", null), int(hit.get("shape", -1)))
		var hit_position := _godot_point_to_roblox(hit.get("position", finish) as Vector3)
		var hit_normal := _godot_direction_to_roblox(hit.get("normal", Vector3.ZERO) as Vector3)
		if hit_part == null:
			var terrain_hit := RobloxShapeQueries.terrain_ray_hit(node, hit)
			if not terrain_hit.is_empty():
				return [BobuxInstance.wrap(terrain_hit.part), hit_position, hit_normal, terrain_hit.material]
		var hit_material: Variant = hit_part.get_meta("material_type", hit_part.get_meta("Material", "Plastic")) if hit_part != null else "Plastic"
		return [BobuxInstance.wrap(hit_part) if hit_part != null else null, hit_position, hit_normal, hit_material]

	func _collect_raycast_exclusions(value: Variant, out: Array[RID]) -> void:
		if value is Array:
			for item in value as Array:
				_collect_raycast_exclusions(item, out)
			return
		if value is Dictionary:
			for item in (value as Dictionary).values():
				_collect_raycast_exclusions(item, out)
			return
		var ignored_node := _node_from_instance_variant(value)
		if ignored_node != null:
			_collect_collision_rids(ignored_node, out)

	func _collect_collision_rids(root: Node, out: Array[RID]) -> void:
		if root is CollisionObject3D:
			out.append((root as CollisionObject3D).get_rid())
		for child in root.get_children():
			_collect_collision_rids(child, out)

	func _part_from_raycast_collider(collider: Variant, shape_index: int = -1) -> Node:
		return preload("res://addons/roblox_runtime/roblox_touch_contacts.gd").part_for_collider(collider, shape_index)

	func GetFullName(_self_arg: Variant = null) -> String:
		return RobloxInstanceTree.full_name(node)

	func ClearAllChildren(_self_arg: Variant = null) -> void:
		if not is_instance_valid(node):
			return
		for child in RobloxInstanceTree.children(node):
			BobuxInstance.wrap(child).Destroy()

	func FireServer(arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> void:
		if (arg1 is Object and arg1 == self):
			OnServerEvent.Fire(arg2, arg3)
		else:
			OnServerEvent.Fire(arg1, arg2, arg3)

	# Lua packs the complete vararg list (including interior/trailing nils).
	# RemoteEvent's server sender is supplied by the runtime, never by the payload.
	func DispatchBoxed(method_or_self:Variant,boxes_or_method:Variant=null,count_or_boxes:Variant=null,maybe_count:int=0)->Variant:
		var colon:=method_or_self is BobuxInstance
		var method:=str(boxes_or_method if colon else method_or_self)
		var boxes:Variant=count_or_boxes if colon else boxes_or_method
		var count:=maybe_count if colon else int(count_or_boxes)
		if count<0 or count>4096:return null
		var args:Array=[]
		for index in range(count):
			var box:Variant=boxes[index] if boxes is Array and index<boxes.size() else (boxes.get(index+1,boxes.get(float(index+1))) if boxes is Dictionary else null)
			args.append(box.get("value") if box is Dictionary else null)
		return DispatchPacked(method,args,count)

	func DispatchPacked(method_or_self: Variant, packed_or_method: Variant = null, count_or_packed: Variant = null, maybe_count: int = 0) -> Variant:
		var colon := method_or_self is BobuxInstance
		var method := str(packed_or_method if colon else method_or_self)
		var packed: Variant = count_or_packed if colon else packed_or_method
		var count := maybe_count if colon else int(count_or_packed)
		var args: Array = []
		if packed is Array:
			args = packed.duplicate()
		elif packed is Dictionary:
			for index in range(1, count + 1):
				args.append(packed.get(index, packed.get(float(index), null)))
		args.resize(count)
		if not is_instance_valid(node): return null
		var expected:String={"Fire":"BindableEvent","Invoke":"BindableFunction","FireServer":"RemoteEvent","FireClient":"RemoteEvent","FireAllClients":"RemoteEvent","InvokeServer":"RemoteFunction","InvokeClient":"RemoteFunction"}.get(method,"")
		if not expected.is_empty() and str(node.get_meta("roblox_class",""))!=expected:
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Expected ':' not '.' calling member function "+method)
		var tree:=Engine.get_main_loop() as SceneTree
		var engine := tree.root.get_node_or_null("LuaScriptEngine")
		var replication := tree.root.get_node_or_null("ImportedPlaceNetwork")
		if method in ["FireServer", "FireClient", "FireAllClients", "InvokeServer", "InvokeClient"] and replication != null and not str(replication.role(node)).is_empty():
			return replication.dispatch_remote(node, method, args)
		var state: Dictionary = engine.get_local_inventory_state(node) if engine != null and method not in ["Invoke","Fire"] else {}
		var player: Node = state.get("local_player")
		match method:
			"FireServer", "InvokeServer":
				args.push_front(BobuxInstance.wrap(player) if is_instance_valid(player) else null)
			"FireClient", "InvokeClient":
				if args.is_empty(): return null
				var recipient := _node_from_instance_variant(args.pop_front())
				if recipient != player: return null
		match method:
			"FireServer": OnServerEvent.FireArgs(args)
			"FireClient", "FireAllClients": OnClientEvent.FireArgs(args)
			"Fire": Event.FireArgs(args)
			"InvokeServer", "InvokeClient", "Invoke":
				var callback_name := "OnServerInvoke" if method == "InvokeServer" else ("OnClientInvoke" if method == "InvokeClient" else "OnInvoke")
				var callback: Variant = node.get_meta(callback_name) if node.has_meta(callback_name) else null
				if callback is Callable: return callback.callv(args)
				return preload("res://addons/roblox_runtime/roblox_function_result.gd").waiting(node,callback_name,args)
		return null

	func PollRemote(ticket_or_self: Variant, maybe_ticket: Variant = null) -> Dictionary:
		var ticket := int(maybe_ticket if ticket_or_self is BobuxInstance else ticket_or_self)
		return node.get_tree().root.get_node("ImportedPlaceNetwork").poll_remote(ticket)

	func FireClient(_player: Variant = null, arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> void:
		if (_player is Object and _player == self):
			OnClientEvent.Fire(arg1, arg2, arg3)
		else:
			OnClientEvent.Fire(arg1, arg2, arg3)

	func FireAllClients(arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> void:
		if (arg1 is Object and arg1 == self):
			OnClientEvent.Fire(arg2, arg3)
		else:
			OnClientEvent.Fire(arg1, arg2, arg3)

	func Fire(arg1: Variant = null, arg2: Variant = null, arg3: Variant = null, arg4: Variant = null) -> void:
		if (arg1 is Object and arg1 == self):
			Event.Fire(arg2, arg3, arg4)
		else:
			Event.Fire(arg1, arg2, arg3)

	func InvokeServer(arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> Variant:
		var callback: Variant = node.get_meta("OnServerInvoke") if is_instance_valid(node) and node.has_meta("OnServerInvoke") else null
		return callback.call(arg1, arg2, arg3) if callback is Callable else null

	func InvokeClient(_player: Variant = null, arg1: Variant = null, arg2: Variant = null, arg3: Variant = null) -> Variant:
		var callback: Variant = node.get_meta("OnClientInvoke") if is_instance_valid(node) and node.has_meta("OnClientInvoke") else null
		return callback.call(arg1, arg2, arg3) if callback is Callable else null

	func GetAttribute(attribute_or_self: Variant, maybe_attribute_name: Variant = null) -> Variant:
		var attribute_name := str(maybe_attribute_name if (attribute_or_self is Object and attribute_or_self == self) else attribute_or_self)
		if not is_instance_valid(node) or attribute_name.is_empty():
			return null
		var meta_name := "attribute_" + attribute_name
		if node.has_meta(meta_name): return _attribute_vm_value(node.get_meta(meta_name))
		var properties: Dictionary = node.get_meta("roblox_properties", {})
		var attributes: Dictionary = properties.get("Attributes", {})
		return _attribute_vm_value(attributes.get(attribute_name))

	static func _attribute_vm_value(value: Variant) -> Variant:
		var decoded: Variant = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(value)
		return BobuxCFrame.new(decoded) if decoded is Transform3D else decoded

	func SetAttribute(attribute_or_self: Variant, value_or_name: Variant = null, maybe_value: Variant = null) -> Variant:
		var attribute_name := str(value_or_name if (attribute_or_self is Object and attribute_or_self == self) else attribute_or_self)
		var value: Variant = maybe_value if (attribute_or_self is Object and attribute_or_self == self) else value_or_name
		if value is BobuxInstance:
			value=preload("res://addons/roblox_runtime/roblox_instance_handle.gd").from_node(value.node)
		var name_error: String = preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").name_error(attribute_name)
		if not name_error.is_empty(): return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(name_error)
		# A Luau table is not a datatype, even when it forges a codec record.
		# Check before decoding, mutating metadata, emitting or marking dirty.
		if value is Dictionary or value is Array:
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Array is not a supported attribute type")
		if value is Callable:
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Function is not a supported attribute type")
		if value is RefCounted and value.get_script()==preload("res://addons/roblox_runtime/roblox_typed_attribute.gd") and value._kind.ends_with("SequenceKeypoint"):
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(value._kind+" is not a supported attribute type")
		value = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(value)
		if is_instance_valid(node) and not attribute_name.is_empty():
			var meta_name := "attribute_" + attribute_name
			var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
			var attributes: Dictionary = properties.get("Attributes", {}).duplicate(true)
			var previous: Variant = node.get_meta(meta_name) if node.has_meta(meta_name) else preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(attributes.get(attribute_name))
			if typeof(previous) == typeof(value) and preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(previous) == preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value):
				return null
			if value == null:
				if node.has_meta(meta_name): node.remove_meta(meta_name)
			else:
				preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(node,attribute_name,value)
			if value == null: attributes.erase(attribute_name)
			else: attributes[attribute_name] = preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").encode(value)
			properties["Attributes"] = attributes
			node.set_meta("roblox_properties", properties)
			_shared_event("AttributeChanged").Fire(attribute_name)
			if node.is_inside_tree(): node.get_tree().root.get_node("ImportedPlaceNetwork").mark_changed(node)
			_shared_event("AttributeChanged_" + attribute_name).Fire()
		return null

	func GetAttributes(_self_arg: Variant = null) -> Dictionary:
		var attributes := {}
		if is_instance_valid(node):
			var properties: Dictionary = node.get_meta("roblox_properties", {})
			for key in properties.get("Attributes", {}): attributes[key] = _attribute_vm_value(properties.Attributes[key])
			for key in node.get_meta_list():
				if str(key).begins_with("attribute_"):
					attributes[str(key).trim_prefix("attribute_")] = _attribute_vm_value(node.get_meta(key))
		return attributes

	func GetAttributeChangedSignal(attribute_or_self: Variant, maybe_attribute_name: Variant = null) -> BobuxEvent:
		var attribute_name := str(maybe_attribute_name if (attribute_or_self is Object and attribute_or_self == self) else attribute_or_self)
		return _shared_event("AttributeChanged_" + attribute_name)

	func GetPropertyChangedSignal(property_or_self: Variant, maybe_property_name: Variant = null) -> BobuxEvent:
		var property_name := str(maybe_property_name if property_or_self is BobuxInstance else property_or_self)
		return _shared_event("PropertyChanged_" + property_name)

	func _store_part_color(color: Color) -> void:
		if not node is MeshInstance3D: return
		node.set_meta("bobux_color", color)
		var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
		props["Color"] = [color.r, color.g, color.b]
		node.set_meta("roblox_properties", props)

	func _set_humanoid_rig_type_scalar(value: Variant) -> bool:
		# Typed VM boundary has already checked input and logical no-op. Keep
		# shared storage scalar; this does not rebuild a character's rig/model.
		if not is_instance_valid(node) or str(node.get_meta("roblox_class", "")) != "Humanoid": return false
		if not value is int or value not in [0, 1]: return false
		if node.has_meta("RigType") and node.get_meta("RigType") is int and node.get_meta("RigType") == value: return true
		var raw_properties: Variant = node.get_meta("roblox_properties", {})
		var properties: Dictionary = raw_properties.duplicate(false) if raw_properties is Dictionary else {}
		properties["RigType"] = value
		node.set_meta("RigType", value)
		node.set_meta("roblox_properties", properties)
		_notify_property_changed("RigType", true)
		return true

	func _notify_property_changed(property_name: String, changed_first: bool = false) -> void:
		if property_name == "Scale" and node.get_meta("roblox_class", "") == "UIScale":
			preload("res://addons/roblox_runtime/roblox_live_gui.gd").owner_scale_changed(node.get_parent())
		if property_name == "Parent" and node.has_method("refresh_constraint"):
			node.refresh_constraint()
		if node is MeshInstance3D and property_name in ["Color", "BrickColor", "Material", "MeshId", "TextureID"]:
			RobloxSurfaceAppearance.refresh_mesh(node)
		if node.has_meta("_bobux_live_gui_projection"):
			preload("res://addons/roblox_runtime/roblox_live_gui.gd").source_changed(node, property_name)
		if node.has_method("refresh_face"): node.refresh_face()
		if node.has_method("refresh_selection"): node.refresh_selection()
		if node is MeshInstance3D and property_name in ["Size","Parent"]:
			for child in node.get_children():
				if child.has_method("refresh_face"): child.refresh_face()
		if node is MeshInstance3D and property_name in ["Anchored", "CanTouch", "CanCollide", "Size", "Shape", "Parent"]:
			var registry: Dictionary = node.get_meta("_bobux_event_registry", {})
			if registry.has("Touched") or registry.has("TouchEnded"):
				PublishedPartPhysics.refresh_touch_listeners.call_deferred(node.get_instance_id())
		if node.has_meta(RobloxNoCollision.LINKS) and property_name in ["Anchored", "CanTouch", "CanCollide", "CanQuery", "CollisionGroup", "Size", "Shape", "Parent"]:
			RobloxNoCollision.refresh_part(node)
		if node.is_inside_tree():
			var replication := node.get_tree().root.get_node_or_null("ImportedPlaceNetwork")
			if replication != null: replication.mark_changed(node, property_name)
		if node is GPUParticles3D and property_name in ["Parent", "Heat", "RiseVelocity", "Opacity", "SecondaryColor", "Rate","Lifetime","Speed","Size","Color","Transparency","LockedToPart","EmissionDirection"]:
			preload("res://addons/roblox_runtime/roblox_particles.gd").configure(node, _stud_scale())
		if node.get_meta("roblox_class", "") == "SoundGroup" and property_name in ["Volume", "Parent"]:
			RobloxSoundRuntime.refresh_levels(node)
		if str(node.get_meta("roblox_class", "")) == "Sound" and node.is_inside_tree():
			if property_name in ["Volume", "SoundGroup", "RollOffMinDistance", "RollOffMaxDistance"]:
				RobloxSoundRuntime.refresh_levels(node)
			if property_name in ["SoundId", "Pitch", "PlaybackSpeed", "Looped", "Parent"]:
				preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)
			if property_name == "Playing":
				if bool(node.get_meta("Playing", false)): _play_sound()
				else: _stop_sound()
		if node is MeshInstance3D and property_name.ends_with("Surface"):
			var properties: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
			properties["BobuxStudScale"] = _stud_scale()
			var material := preload("res://addons/rbxl_importer/material_cache.gd").new().get_part_material(properties, str(node.get_meta("roblox_class", "Part")))
			_mutate_mesh_materials(func(existing: StandardMaterial3D): existing.next_pass = material.next_pass)
		if property_name in ["Parent", "CFrame", "Position", "Rotation", "Size", "Shape"]:
			preload("res://addons/roblox_runtime/roblox_spatial_query.gd").invalidate(node)
		if node.is_inside_tree() and str(node.get_meta("roblox_class", "")) in ["Weld", "ManualWeld", "WeldConstraint", "Motor6D", "Motor", "Snap"]:
			RobloxJointRuntime.refresh_authored_joint(node, property_name)
		if node is MeshInstance3D and property_name == "Anchored" and node.has_meta("_bobux_joint_ids"):
			RobloxJointRuntime.refresh_for_part(node)
		if property_name in ["Parent", "Disabled"] and node.is_inside_tree():
			var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
			if engine != null: engine.call_deferred("_refresh_authored_scripts_by_id", node.get_instance_id())
		if property_name == "Parent" and node.is_inside_tree() and str(node.get_meta("roblox_class", "")) == "Explosion" and not node.has_meta("bobux_exploded"):
			node.set_meta("bobux_exploded", true)
			var explosion := preload("res://addons/roblox_runtime/roblox_explosion.gd").new()
			node.add_child(explosion)
		if node is MeshInstance3D and node.is_inside_tree():
			if property_name == "CollisionGroup" and bool(node.get_meta("bobux_character_part_proxy", false)):
				var character := node.get_parent()
				if character != null and character.has_method("refresh_roblox_collision_mask"):
					character.refresh_roblox_collision_mask()
			var assembly_id := int(node.get_meta("_bobux_surface_assembly", 0))
			var assembly: Variant = instance_from_id(assembly_id) if assembly_id else null
			if is_instance_valid(assembly):
				assembly.refresh(node, property_name)
				_emit_shared_event("PropertyChanged_" + property_name, [])
				_emit_shared_event("Changed", [property_name])
				return
			var physics_api := preload("res://addons/roblox_runtime/roblox_part_physics.gd")
			var create_body := property_name == "Anchored" or (property_name == "Parent" and bool(node.get_meta("bobux_lua_created_part", false)))
			if property_name == "Shape":
				create_body = true
			elif property_name == "Size" and node.get_meta("shape_type", "") != "Box":
				var template_collider := node.get_node_or_null("CollisionBody")
				create_body = template_collider != null and template_collider.has_meta(physics_api.TEMPLATE_BOX_META)
			var body := physics_api.body_for(node, create_body)
			if body != null:
				if property_name in ["Position", "CFrame", "Rotation", "Size", "Parent", "Shape"]:
					body.global_transform = Transform3D(node.global_basis.orthonormalized(), node.global_position)
					var adapter := node.get_node_or_null("RobloxPartPhysics")
					# Translation and rotation do not change the collision shape.
					if adapter != null and property_name in ["Size", "Parent", "Shape"]: adapter.sync_from_part()
				if property_name in ["Anchored", "CanCollide", "CanQuery"]:
					body.freeze = bool(_get(&"Anchored"))
					var part_props: Dictionary = node.get_meta("roblox_properties", {})
					var part_collides := bool(node.get_meta("can_collide", part_props.get("CanCollide", true)))
					var part_queries := bool(node.get_meta("CanQuery", part_props.get("CanQuery", true)))
					RobloxCollisionGroups.configure_body(body, node, 1 if part_collides else (16 if part_queries else 0), (1 | 2 | 4 | 64) if part_collides else 0)
					body.sleeping = false
					var adapter := node.get_node_or_null("RobloxPartPhysics")
					if adapter != null: adapter.refresh_properties()
				elif property_name == "CollisionGroup":
					RobloxCollisionGroups.refresh_body(body)
			elif property_name in ["CanCollide", "CanQuery", "CollisionGroup"]:
				if node.has_meta(physics_api.PUBLISHED_STATIC_META) and not node.has_node("CollisionBody"):
					physics_api.update_template_collision(node, _is_node_under_workspace(node))
				# Imported static helpers also need to follow Lua property changes.
				# Keep a query-only shape for raycasts through non-solid Parts.
				for helper in node.get_children():
					if helper is StaticBody3D:
						if property_name == "CollisionGroup":
							RobloxCollisionGroups.refresh_body(helper)
							continue
						var helper_collides := bool(_get(&"CanCollide"))
						var helper_queries := bool(_get(&"CanQuery"))
						if helper.has_meta("bobux_studio_combined_collider"):
							if helper.has_meta(RobloxCollisionGroups.SOLVER_PROFILE):
								RobloxCollisionGroups.configure_body(helper, node, 4 if helper_collides else (16 if helper_queries else 0), 0)
							else:
								helper.collision_layer = 4 if helper_collides else (16 if helper_queries else 0)
						elif helper.has_meta(physics_api.TEMPLATE_BOX_META):
							physics_api.update_template_collision(node, _is_node_under_workspace(node))
						else:
							helper.collision_layer = 1 if helper_collides else (16 if helper_queries else 0)
							helper.collision_mask = (1 | 2 | 4 | 64) if helper_collides else 0
						for collision in helper.get_children():
							if collision is CollisionShape3D: collision.set_deferred("disabled", not (helper_collides or helper_queries))
		if changed_first:
			# Observed Humanoid.RigType order; other properties retain their order.
			_emit_shared_event("Changed", [property_name])
			_emit_shared_event("PropertyChanged_" + property_name, [])
			return
		_emit_shared_event("PropertyChanged_" + property_name, [])
		if property_name == "Value" and str(node.get_meta("roblox_class", "")).ends_with("Value"):
			var value: Variant = _get(&"Value")
			_emit_shared_event("Changed", [value] if value != null else [])
		else:
			_emit_shared_event("Changed", [property_name])

	func GetPlayers(_self_arg: Variant = null) -> Array[BobuxInstance]:
		if str(node.get_meta("roblox_class", "")) == "Players":
			var joined: Array[BobuxInstance] = []
			for child in node.get_children():
				if RobloxPlayerDirectory.joined(child):
					joined.append(BobuxInstance.wrap(child))
			return joined
		if str(node.get_meta("roblox_class", "")) == "Team":
			var result: Array[BobuxInstance] = []
			var teams := node.get_parent()
			var model := teams.get_parent() if teams != null else null
			if not RobloxInstanceTree.is_root(model): return result
			var players := BobuxInstance.wrap(model.get_service("Players"))
			for player in players.GetChildren():
				if player.node.get_meta("roblox_class", "") == "Player" and player._player_team() == self:
					result.append(player)
			return result
		return GetChildren()

	func GetTeams(_self_arg: Variant = null) -> Array[BobuxInstance]:
		var teams: Array[BobuxInstance] = []
		if not is_instance_valid(node) or str(node.get_meta("roblox_class", "")) != "Teams": return teams
		for child in node.get_children():
			if not child.is_queued_for_deletion() and str(child.get_meta("roblox_class", "")) == "Team": teams.append(BobuxInstance.wrap(child))
		return teams

	func GetPlayerFromCharacter(character_or_self: Variant, maybe_character: Variant = null) -> BobuxInstance:
		if not is_instance_valid(node):
			return null
		var first_node := _node_from_instance_variant(character_or_self)
		var character_variant: Variant = maybe_character if first_node == node and maybe_character != null else character_or_self
		var character_node := _node_from_instance_variant(character_variant)
		if not is_instance_valid(character_node):
			return null
		var character_body: Node = character_node
		while character_body != null and not (character_body is CharacterBody3D):
			character_body = character_body.get_parent()
		if character_body == null:
			return null
		for player_node in node.get_children():
			var bound_id := int(player_node.get_meta("bobux_character_instance_id", 0))
			if bound_id == character_body.get_instance_id():
				return BobuxInstance.wrap(player_node)
		return null

	func playerFromCharacter(character_or_self: Variant, maybe_character: Variant = null) -> BobuxInstance:
		return GetPlayerFromCharacter(character_or_self, maybe_character)

	func LoadCharacter(_self_arg: Variant = null) -> Variant:
		var character := _bound_character()
		if character == null or not character.is_inside_tree(): return null
		var network := character.get_node_or_null("/root/ImportedPlaceNetwork")
		var role: String = network.role(character) if network != null else ""
		if role == "client":
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("LoadCharacter must be called on the server")
		if role == "server":
			var scene := character.get_tree().current_scene
			if scene != null and scene.has_method("reload_imported_player_character"):
				scene.reload_imported_player_character(character)
		elif character.has_method("reload_lua_character"):
			character.get_node("/root/LuaScriptEngine").refresh_local_team_spawns(character)
			character.reload_lua_character()
		return null

	func GetMouse(_self_arg: Variant = null) -> BobuxMouse:
		return BobuxMouse.new(node)
	func Activate(_self_arg:Variant=null)->Variant:
		var engine:Node=node.get_tree().root.get_node("LuaScriptEngine")
		if not engine._is_tool_node(node):return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Activate is not a valid member of "+str(node.get_meta("roblox_class",node.get_class())))
		engine.activate_local_tool(node,node)
		return null
	func Deactivate(_self_arg:Variant=null)->Variant:
		var engine:Node=node.get_tree().root.get_node("LuaScriptEngine")
		if not engine._is_tool_node(node):return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Deactivate is not a valid member of "+str(node.get_meta("roblox_class",node.get_class())))
		engine.deactivate_local_tool(node,node)
		return null

	func EquipTool(tool_or_self: Variant, maybe_tool: Variant = null) -> void:
		var tool := _node_from_instance_variant(maybe_tool if tool_or_self is BobuxInstance and tool_or_self.node == node else tool_or_self)
		var character := _character_body()
		if tool == null or character == null: return
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null:
			engine.equip_local_tool(tool, character, character)

	func _seat_sit(humanoid_or_self: Variant, maybe_humanoid: Variant = null) -> void:
		var target: Variant = maybe_humanoid if humanoid_or_self is BobuxInstance and humanoid_or_self.node == node else humanoid_or_self
		if not target is BobuxInstance or not is_instance_valid(node): return
		var body: Node = target._character_body()
		if body != null and body.has_method("_enter_seat"):
			body._enter_seat(node)

	func UnequipTools(_self_arg: Variant = null) -> void:
		var character := _character_body()
		if character == null: return
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null:
			engine.unequip_all_local_tools(character)

	func _text_service_size(receiver: Variant = null, text: Variant = null, size: Variant = null, legacy: Variant = null, frame: Variant = null) -> Variant:
		if not receiver is BobuxInstance or receiver != self: return RobloxAttributePolicy.error_value("Expected TextService receiver")
		return RobloxTextMetrics.get_text_size(text, size, legacy, frame)

	func _text_service_bounds(receiver: Variant = null, params: Variant = null) -> Variant:
		if not receiver is BobuxInstance or receiver != self: return RobloxAttributePolicy.error_value("Expected TextService receiver")
		return RobloxTextMetrics.get_text_bounds(params.node if params is BobuxInstance else null)

	func _capture_textbox_focus(_self_arg: Variant = null) -> void:
		if is_instance_valid(node):
			RobloxTextBoxInput.projected(node).grab_focus()

	func _release_textbox_focus(_self_arg: Variant = null, submitted: bool = false) -> void:
		if is_instance_valid(node):
			RobloxTextBoxInput.release(RobloxTextBoxInput.projected(node), submitted)

	func _is_textbox_focused(_self_arg: Variant = null) -> bool:
		return is_instance_valid(node) and RobloxTextBoxInput.projected(node).has_focus()

	func _play_sound(_self_arg: Variant = null) -> void:
		if is_instance_valid(node):
			preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").play(node)

	func _stop_sound(_self_arg: Variant = null) -> void:
		if is_instance_valid(node):
			preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").stop(node)

	func _queue_assembly_motion(value: Vector3, kind: String) -> bool:
		var id := int(node.get_meta("_bobux_surface_assembly", 0))
		var assembly: Variant = instance_from_id(id) if id else null
		return is_instance_valid(assembly) and assembly.queue_motion(node, value, kind)

	func GetMass(_self_arg: Variant = null) -> float:
		if node is RigidBody3D:
			return (node as RigidBody3D).mass
		if node is Node3D:
			var dimensions := (node as Node3D).scale.abs() / _stud_scale()
			return maxf(dimensions.x * dimensions.y * dimensions.z, 0.001)
		return 1.0

	func ApplyImpulse(impulse_or_self: Variant, maybe_impulse: Variant = null) -> void:
		var impulse: Variant = maybe_impulse if impulse_or_self is BobuxInstance else impulse_or_self
		if not impulse is Vector3 or not is_instance_valid(node): return
		var value := _roblox_velocity_to_godot(impulse)
		if _queue_assembly_motion(value, "impulse"): return
		var character := _character_body()
		if character != null and character.has_method("apply_external_impulse"):
			character.call("apply_external_impulse", value / maxf(GetMass(), 1.0))
			return
		if character != null and character.has_method("set_lua_linear_velocity"):
			character.call("set_lua_linear_velocity", character.velocity + value / maxf(GetMass(), 1.0))
			return
		var body := preload("res://addons/roblox_runtime/roblox_part_physics.gd").body_for(node, true)
		if body != null and not body.freeze:
			body.apply_central_impulse(value)

	func _humanoid_move(direction_or_self: Variant, direction_or_relative: Variant = false, maybe_relative: Variant = false) -> void:
		var colon: bool = direction_or_self is Object and direction_or_self == self
		var direction: Variant = direction_or_relative if colon else direction_or_self
		if not direction is Vector3 or not (direction as Vector3).is_finite(): return
		var relative := bool(maybe_relative if colon else direction_or_relative)
		var world_direction := _roblox_direction_to_godot(direction)
		if relative and node.is_inside_tree():
			var camera := node.get_viewport().get_camera_3d()
			if camera != null:
				# Camera-local -Z is the rendered forward direction in both APIs.
				world_direction = camera.global_basis.orthonormalized() * (direction as Vector3)
		var body := _character_body()
		if body == null: body = preload("res://addons/roblox_runtime/roblox_humanoid_motor.gd").ensure(node)
		if body != null and body.has_method("set_humanoid_move"):
			body.call("set_humanoid_move", world_direction)

	func MoveTo(position_or_self: Variant, position_or_part: Variant = null, maybe_part: Variant = null) -> void:
		var colon: bool = position_or_self is Object and position_or_self == self
		var destination: Variant = position_or_part if colon else position_or_self
		if not (destination is Vector3):
			return
		if not (destination as Vector3).is_finite(): return
		var godot_destination := _roblox_point_to_godot(destination as Vector3)
		var body := _character_body()
		if str(node.get_meta("roblox_class", "")) == "Humanoid":
			var part := _node_from_instance_variant(maybe_part if colon else position_or_part) as Node3D
			node.set_meta("WalkToPoint", destination)
			node.set_meta("WalkToPart", part)
			if body == null:
				body = preload("res://addons/roblox_runtime/roblox_humanoid_motor.gd").ensure(node)
			if body != null and part != null and body.has_method("move_to_part"):
				body.call("move_to_part", godot_destination, part)
			elif body != null and body.has_method("move_to"):
				body.call("move_to", godot_destination)
			return
		if body != null:
			if body.has_method("set_lua_position"):
				body.set_lua_position(godot_destination)
			else:
				body.global_position = godot_destination
				body.velocity = Vector3.ZERO
			return
		if node is Node3D:
			if node.get_meta("roblox_class", "") == "Model":
				PivotTo(BobuxCFrame.new(Transform3D(GetPivot().transform.basis, destination)))
				return
			_detach_render_batches()
			(node as Node3D).global_position = godot_destination
			_sync_descendant_physics()

	func TakeDamage(amount_or_self: Variant, maybe_amount: Variant = null) -> void:
		var amount := float(maybe_amount if (amount_or_self is Object and amount_or_self == self) else amount_or_self)
		if not is_finite(amount) or amount == 0.0: return
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine") if node.is_inside_tree() else null
		if engine != null and engine.humanoid_is_forcefield_protected(node): return
		var body := _character_body()
		if body == null and str(node.get_meta("roblox_class", "")) == "Humanoid":
			body = preload("res://addons/roblox_runtime/roblox_humanoid_motor.gd").ensure(node)
		if body != null and body.has_method("take_damage"):
			body.call("take_damage", amount)

	func ChangeState(state_or_self: Variant, maybe_state: Variant = null) -> void:
		var state_value: Variant = maybe_state if (state_or_self is Object and state_or_self == self) else state_or_self
		if not GetStateEnabled(state_value):
			return
		var body := _character_body()
		if body == null and str(node.get_meta("roblox_class", "")) == "Humanoid":
			body = preload("res://addons/roblox_runtime/roblox_humanoid_motor.gd").ensure(node)
		if body != null and body.has_method("request_humanoid_state"):
			body.call("request_humanoid_state", int(state_value))

	func SetStateEnabled(state_or_self: Variant, state_or_enabled: Variant, maybe_enabled: Variant = null) -> void:
		var state := int(state_or_enabled if (state_or_self is Object and state_or_self == self) else state_or_self)
		var enabled := bool(maybe_enabled if (state_or_self is Object and state_or_self == self) else state_or_enabled)
		# Native Studio 0.744 detached Edit probe: None is a sentinel, not a
		# configurable state. Ignore both writes and StateEnabledChanged.
		if state == 18: return
		if is_instance_valid(node):
			var body := _character_body()
			if body != null and body.has_method("set_humanoid_state_enabled"):
				body.call("set_humanoid_state_enabled", state, enabled)
			if bool(node.get_meta("bobux_state_enabled_%d" % state, true)) != enabled:
				node.set_meta("bobux_state_enabled_%d" % state, enabled)
			# Studio black-box run02: every call fires, even when unchanged.
			_shared_event("StateEnabledChanged").Fire(state, enabled)

	func GetStateEnabled(state_or_self: Variant, maybe_state: Variant = null) -> bool:
		var state := int(maybe_state if state_or_self is BobuxInstance else state_or_self)
		return bool(node.get_meta("bobux_state_enabled_%d" % state, true)) if is_instance_valid(node) else false

	func GetState(_self_arg: Variant = null) -> Variant:
		var body := _character_body()
		if body != null and body.has_method("get_runtime_humanoid_state"):
			return body.call("get_runtime_humanoid_state")
		var state: Variant = node.get_meta("HumanoidState", 8) if is_instance_valid(node) else 8
		return preload("res://scripts/player/humanoid/state_machine.gd").STATES.get(state, 8) if state is String else state

	func IsKeyDown(key_or_self: Variant, maybe_key: Variant = null) -> bool:
		var key := int(maybe_key if (key_or_self is Object and key_or_self == self) else key_or_self)
		return bool((node.get_meta("_bobux_pressed_keys", {}) as Dictionary).get(key, false)) if is_instance_valid(node) else false

	func GetMouseLocation(_self_arg: Variant = null) -> Vector2:
		return node.get_viewport().get_mouse_position() if is_instance_valid(node) and node.is_inside_tree() else Vector2.ZERO

	func ScreenPointToRay(x_or_self: Variant, x_or_y: Variant = 0.0, y_or_depth: Variant = 0.0, maybe_depth: float = 0.0) -> BobuxRay:
		return ViewportPointToRay(x_or_self, x_or_y, y_or_depth, maybe_depth)

	func ViewportPointToRay(x_or_self: Variant, x_or_y: Variant = 0.0, y_or_depth: Variant = 0.0, maybe_depth: float = 0.0) -> BobuxRay:
		var colon := x_or_self is BobuxInstance
		var point := Vector2(float(x_or_y if colon else x_or_self), float(y_or_depth if colon else x_or_y))
		var depth := maybe_depth if colon else float(y_or_depth)
		if not node is Camera3D: return BobuxRay.new(Vector3.ZERO, Vector3.FORWARD)
		var ray := RobloxCameraProjection.viewport_ray(node, point, depth, _stud_scale())
		return BobuxRay.new(_godot_point_to_roblox(ray.origin), _godot_direction_to_roblox(ray.direction).normalized())

	func _camera_render_frame(rendered: bool) -> Transform3D:
		var frame := RobloxCameraProjection.native_pose(node, rendered)
		var orientation := _coordinate_mirror_basis() * frame.basis
		# The built-in Bobux camera uses a right-handed Godot basis. Preserve
		# its forward/up vectors while recovering a Roblox rotation.
		if orientation.determinant() < 0.0:
			orientation.x = -orientation.x
		return Transform3D(orientation, _godot_point_to_roblox(frame.origin))

	func GetRenderCFrame(_self_arg: Variant = null) -> BobuxCFrame:
		return BobuxCFrame.new(_camera_render_frame(true)) if node is Camera3D else BobuxCFrame.new()

	func _camera_project(point: Vector3) -> Dictionary:
		return RobloxCameraProjection.project(node, _roblox_point_to_godot(point), _stud_scale())

	func RegisterKeyframeSequence(sequence_or_self: Variant, sequence_arg: Variant = null) -> Variant:
		if not is_instance_valid(node) or _get(&"ClassName") not in ["KeyframeSequenceProvider", "AnimationClipProvider"]:
			return BobuxAnimationTrack._error("An animation clip provider is required")
		var sequence: Variant = sequence_arg if sequence_or_self == self else sequence_or_self
		if not sequence is BobuxInstance or not is_instance_valid(sequence.node) or sequence._get(&"ClassName") != "KeyframeSequence":
			return BobuxAnimationTrack._error("KeyframeSequence expected")
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node("LuaScriptEngine")
		var workspace: Node = engine._resolve_workspace_node(engine.get_tree().root, node)
		if not is_instance_valid(workspace):
			return BobuxAnimationTrack._error("Animation registration requires a Workspace")
		return RobloxAnimationClip.register(workspace, sequence.node, BobuxInstance.wrap)

	func _animation_clip_hierarchy(receiver: Variant, child: Variant, method: Array) -> Variant:
		if not receiver is BobuxInstance or not is_instance_valid(receiver.node) or receiver._get(&"ClassName") != method[0]:
			return BobuxAnimationTrack._error("%s expected" % method[0])
		if method[2] == "get":
			var result: Array = []
			for item in RobloxInstanceTree.children(receiver.node):
				if item.get_meta("roblox_class", "") == method[1]:
					result.append(BobuxInstance.wrap(item))
			return result
		if not child is BobuxInstance or not is_instance_valid(child.node) or child._get(&"ClassName") != method[1]:
			return BobuxAnimationTrack._error("%s expected" % method[1])
		if method[2] == "remove" and child.node.get_parent() != receiver.node:
			return null
		var parent: Variant = receiver if method[2] == "add" else null
		var invalid: String = child._parent_write_error(parent)
		if not invalid.is_empty():
			return BobuxAnimationTrack._error(invalid)
		child._set(&"Parent", parent)
		return null

	func RegisterAnimationClip(clip_or_self: Variant, clip_arg: Variant = null) -> Variant:
		return RegisterKeyframeSequence(clip_or_self, clip_arg)

	func LoadAnimation(animation_or_self: Variant = null, animation_arg: Variant = null) -> Variant:
		var source: Variant = animation_arg if animation_or_self == self else animation_or_self
		if not source is BobuxInstance or source._get(&"ClassName") != "Animation":
			return BobuxAnimationTrack._error("Animation expected")
		var id := str(source._get(&"AnimationId"))
		if id.is_empty():
			return BobuxAnimationTrack._error("LoadAnimation requires the asset id to not be empty")
		var runtime := _animation_runtime(true)
		if runtime == null:
			return BobuxAnimationTrack._error("LoadAnimation requires an Animator in Workspace")
		var engine: Node = (Engine.get_main_loop() as SceneTree).root.get_node("LuaScriptEngine")
		var workspace: Node = engine._resolve_workspace_node(engine.get_tree().root, runtime)
		var clips: Dictionary = workspace.get_meta(RobloxAnimationClip.REGISTRY, {}) if workspace != null else {}
		var clip: Dictionary = clips.get(id, {})
		if id.begins_with(RobloxAnimationClip.PLACE_CLIP_PREFIX):
			var ref := id.trim_prefix(RobloxAnimationClip.PLACE_CLIP_PREFIX)
			var sequence := source._resolve_instance_reference(ref) as BobuxInstance
			if sequence == null:
				sequence = BobuxInstance.wrap(runtime)._resolve_instance_reference(ref)
			if sequence != null and is_instance_valid(sequence.node) and not sequence.node.is_queued_for_deletion() and sequence._get(&"ClassName") == "KeyframeSequence":
				if not sequence.node.is_inside_tree() or engine._resolve_workspace_node(engine.get_tree().root, sequence.node) == workspace:
					clip = RobloxAnimationClip.capture(sequence.node, BobuxInstance.wrap)
		if clip.is_empty():
			return BobuxAnimationTrack._error("Animation asset %s is unavailable in this place" % id)
		var track := BobuxAnimationTrack.new(source, id, clip, runtime)
		runtime.loaded.append(weakref(track))
		return track

	func GetPlayingAnimationTracks(_receiver: Variant = null) -> Array:
		var runtime := _animation_runtime(false)
		return runtime.active.duplicate() if runtime != null else []

	func GetTrackByAnimationId(id_or_self: Variant, id_arg: Variant = null) -> Variant:
		var id := str(id_arg if id_or_self == self else id_or_self)
		var runtime := _animation_runtime(false)
		if runtime == null:
			return null
		for reference in runtime.loaded.duplicate():
			var track: Variant = reference.get_ref()
			if track == null or track._destroyed:
				runtime.loaded.erase(reference)
			elif track.asset_id == id:
				return track
		return null

	func _animation_runtime(create: bool) -> Node:
		if not is_instance_valid(node) or not node.is_inside_tree() or (not _is_node_under_workspace(node) and _character_body() == null):
			return null
		var animator: Node = node
		match str(node.get_meta("roblox_class", "")):
			"Humanoid", "AnimationController":
				animator = node.get_node_or_null("Animator")
				if animator == null and create:
					animator = RobloxDataModelClass.create_instance("Animator", "Animator")
					node.add_child(animator)
			"Animator":
				pass
			_:
				return null
		if animator == null:
			return null
		var runtime := animator.get_node_or_null("RobloxAnimatorRuntime")
		if runtime == null and create:
			runtime = RobloxAnimatorRuntime.new()
			runtime.name = "RobloxAnimatorRuntime"
			runtime.set_meta("bobux_runtime_generated", true)
			runtime.wrap = BobuxInstance.wrap
			animator.add_child(runtime)
		return runtime

	const ModelScaling := preload("res://addons/roblox_runtime/roblox_model_scale.gd")

	func _primary_part() -> BobuxInstance:
		var primary := _resolve_instance_reference(_stored_reference("PrimaryPart"), true)
		if primary == null or not primary.node is Node3D or primary.node.is_queued_for_deletion():
			return null
		if not RobloxSpatialQuery.is_part(primary.node) or not node.is_ancestor_of(primary.node):
			return null
		return primary

	func GetPrimaryPartCFrame(_self_arg: Variant = null) -> Variant:
		var primary := _primary_part()
		if primary == null:
			return RobloxAttributePolicy.error_value("Model:GetPrimaryPartCFrame requires a PrimaryPart in the model")
		# The legacy method returns PrimaryPart.CFrame, not its offset pivot.
		return BobuxCFrame.new(_godot_transform_to_roblox(_spatial_pose(primary.node)))

	func _explicit_model_pivot() -> BobuxCFrame:
		if node is Node3D and node.has_meta(ModelScaling.PIVOT):
			return BobuxCFrame.new(_godot_transform_to_roblox(_spatial_pose(node) * node.get_meta(ModelScaling.PIVOT)))
		if _stored_reference("WorldPivot") != null:
			return _stored_cframe("WorldPivot")
		return null

	func _model_bounds() -> Dictionary:
		var primary := _primary_part()
		var pivot: BobuxCFrame = primary.GetPivot() if primary != null else _explicit_model_pivot()
		var frame := Transform3D.IDENTITY
		if pivot != null:
			frame = _roblox_transform_to_godot(pivot.transform)
		elif node is Node3D:
			frame = _spatial_pose(node)
			frame.basis = frame.basis.orthonormalized()
		var units := _stud_scale()
		var bounds := preload("res://addons/roblox_runtime/roblox_model_geometry.gd").calculate(node, frame, units, BobuxInstance._spatial_pose)
		frame.origin = frame * bounds.get_center()
		return {"frame": BobuxCFrame.new(_godot_transform_to_roblox(frame)), "size": bounds.size / units}

	func GetBoundingBox(_self_arg: Variant = null) -> Variant:
		var box := _model_bounds()
		return BobuxCFrame._multiple_values([box.frame, box.size])

	func GetExtentsSize(_self_arg: Variant = null) -> Vector3:
		return _model_bounds().size

	func GetModelCFrame(_self_arg: Variant = null) -> BobuxCFrame:
		if node.get_meta("roblox_class", "") == "Model":
			return _model_bounds().frame
		if node is Node3D:
			return BobuxCFrame.new(_godot_transform_to_roblox(_spatial_pose(node)))
		var first_part := _first_descendant_node3d(node)
		return BobuxCFrame.new(_godot_transform_to_roblox(_spatial_pose(first_part))) if first_part != null else BobuxCFrame.new()

	func GetPivot(_self_arg: Variant = null) -> BobuxCFrame:
		if node is MeshInstance3D:
			return BobuxCFrame.new(GetModelCFrame().transform * _stored_cframe("PivotOffset").transform)
		if node.get_meta("roblox_class", "") == "Model":
			var primary := _primary_part()
			if primary != null:
				return primary.GetPivot()
			var explicit := _explicit_model_pivot()
			if explicit != null:
				return explicit
		return GetModelCFrame()

	func GetModelSize(_self_arg: Variant = null) -> Vector3:
		return GetExtentsSize()

	func _model_method(receiver: Variant, method: String, argument: Variant) -> Variant:
		if not receiver is BobuxInstance or receiver != self or not is_instance_valid(node) or node.get_meta("roblox_class", "") != "Model":
			return RobloxAttributePolicy.error_value("Expected Model receiver")
		match method:
			"GetScale":
				return ModelScaling.factor(node)
			"ScaleTo":
				var error := ModelScaling.resize(self, argument, BobuxInstance.wrap, BobuxInstance._spatial_pose, BobuxInstance._write_spatial_pose)
				if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
			"TranslateBy":
				if not argument is Vector3 or not argument.is_finite() or not node is Node3D:
					return RobloxAttributePolicy.error_value("Model:TranslateBy expects a finite Vector3")
				var pose := _spatial_pose(node)
				pose.origin += _roblox_velocity_to_godot(argument)
				if not pose.is_finite(): return RobloxAttributePolicy.error_value("Invalid translation")
				_detach_render_batches()
				_write_spatial_pose(node, pose)
				_sync_descendant_physics()
		return BobuxCFrame._multiple_values([])

	func SetPrimaryPartCFrame(frame_or_self: Variant, maybe_frame: Variant = null) -> Variant:
		var frame_value: Variant = maybe_frame if (frame_or_self is Object and frame_or_self == self) else frame_or_self
		var primary := _primary_part()
		if primary == null or not node is Node3D:
			return RobloxAttributePolicy.error_value("Model:SetPrimaryPartCFrame() failed because no PrimaryPart has been set, or the PrimaryPart no longer exists. Please set Model.PrimaryPart before using this.")
		if not frame_value is BobuxCFrame or not frame_value.transform.is_finite():
			return RobloxAttributePolicy.error_value("Model:SetPrimaryPartCFrame expects a finite CFrame")
		_detach_render_batches()
		var desired := _roblox_transform_to_godot(frame_value.transform)
		var primary_frame := _spatial_pose(primary.node)
		primary_frame.basis = primary_frame.basis.orthonormalized()
		_write_spatial_pose(node, desired * primary_frame.affine_inverse() * _spatial_pose(node))
		_sync_descendant_physics()
		return BobuxCFrame._multiple_values([])

	func PivotTo(frame_or_self: Variant, maybe_frame: Variant = null) -> void:
		var frame: Variant = maybe_frame if frame_or_self is BobuxInstance else frame_or_self
		if node is Node3D and frame is BobuxCFrame:
			_detach_render_batches()
			var desired := _roblox_transform_to_godot(frame.transform)
			var current := _roblox_transform_to_godot(GetPivot().transform)
			_write_spatial_pose(node, desired * current.affine_inverse() * _spatial_pose(node))
			if node.get_meta("roblox_class", "") == "Model" and _primary_part() == null:
				node.set_meta(ModelScaling.PIVOT, _spatial_pose(node).affine_inverse() * desired)
			_sync_descendant_physics()

	func _detach_render_batches() -> void:
		if node.has_meta("_bobux_render_batch") or node.has_meta("_bobux_contains_render_batches"):
			preload("res://addons/roblox_runtime/roblox_render_batches.gd").detach_tree(node)

	func _sync_descendant_physics() -> void:
		if not node.is_inside_tree(): return
		var pending: Array[Node] = [node]
		var moved_bodies := {}
		var replication := node.get_tree().root.get_node_or_null("ImportedPlaceNetwork")
		while not pending.is_empty():
			var child: Node = pending.pop_back()
			pending.append_array(child.get_children())
			if not child is MeshInstance3D: continue
			var assembly := instance_from_id(int(child.get_meta("_bobux_surface_assembly", 0)))
			if is_instance_valid(assembly) and assembly.sync_model_member(child, moved_bodies): continue
			var body := PublishedPartPhysics.body_for(child)
			if body != null: body.global_transform = Transform3D(child.global_basis.orthonormalized(), child.global_position)
			preload("res://addons/roblox_runtime/roblox_spatial_query.gd").invalidate(child)
			if replication != null and child.has_meta("_bobux_replica_workspace_id"):
				replication.mark_changed(child, "CFrame")

	func BulkMoveTo(parts_or_self: Variant, frames_or_parts: Variant = null, mode_or_frames: Variant = null, maybe_mode: Variant = null) -> Variant:
		var colon: bool = parts_or_self is BobuxInstance and parts_or_self == self
		var parts: Variant = frames_or_parts if colon else parts_or_self
		var frames: Variant = mode_or_frames if colon else frames_or_parts
		var requested_mode: Variant = maybe_mode if colon else mode_or_frames
		if parts is Dictionary and parts.is_empty(): parts = []
		if frames is Dictionary and frames.is_empty(): frames = []
		if not parts is Array or not frames is Array or parts.size() != frames.size():
			return RobloxAttributePolicy.error_value("BulkMoveTo expects equal-length arrays of BaseParts and CFrames")
		var mode: Variant = RobloxAnimationClip.enum_value("BulkMoveMode", requested_mode if requested_mode != null else 0)
		if mode == null: return RobloxAttributePolicy.error_value("Invalid BulkMoveMode")
		for index in parts.size():
			var target := _node_from_instance_variant(parts[index])
			if not is_instance_valid(target) or not target is Node3D or not RobloxSpatialQuery.is_part(target):
				return RobloxAttributePolicy.error_value("BulkMoveTo expects BaseParts")
			if not frames[index] is BobuxCFrame or not frames[index].transform.is_finite():
				return RobloxAttributePolicy.error_value("BulkMoveTo expects finite CFrames")
		for index in parts.size():
			var target := BobuxInstance.wrap(_node_from_instance_variant(parts[index]))
			if not target._set(&"CFrame", frames[index]):
				return RobloxAttributePolicy.error_value("Could not move BasePart")
			if mode == 0:
				target._emit_shared_event("PropertyChanged_Position", [])
				target._emit_shared_event("Changed", ["Position"])
				target._emit_shared_event("PropertyChanged_Orientation", [])
				target._emit_shared_event("Changed", ["Orientation"])
		return null

	func _start_gui_tween(goals: Dictionary, direction_value: Variant, style_value: Variant, seconds: Variant, override: bool) -> BobuxEvent:
		if not is_instance_valid(node) or not node is Control or not node.is_inside_tree(): return null
		var dimensions := preload("res://addons/roblox_runtime/roblox_dimensions.gd")
		for goal in goals.values():
			if not dimensions.is_kind(goal, "UDim2"): return null
		var direction: Variant = RobloxAnimationClip.enum_value("EasingDirection", direction_value if direction_value != null else 1)
		var style: Variant = RobloxAnimationClip.enum_value("EasingStyle", style_value if style_value != null else 3)
		if seconds == null: seconds = 1.0
		if direction == null or style == null or not (seconds is int or seconds is float) or not is_finite(float(seconds)): return null
		var active: Dictionary = node.get_meta("_bobux_gui_tweens", {})
		var conflicts := {}
		for key in goals:
			var prior: Variant = active.get(key)
			var tween: Variant = prior.get_ref() if prior is WeakRef else null
			if tween == null or tween.PlaybackState != 2: continue
			if not override: return null
			conflicts[tween] = true
		for tween in conflicts: tween.Cancel()
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		var tween := engine._create_roblox_tween(self, {"Time": seconds, "EasingDirection": direction, "EasingStyle": style}, goals) as BobuxTween
		for key in goals: active[key] = weakref(tween)
		node.set_meta("_bobux_gui_tweens", active)
		tween.Play()
		return tween.Completed

	func BreakJoints(_self_arg: Variant = null) -> void:
		if not is_instance_valid(node):
			return
		var character_body := _character_body()
		if character_body != null:
			if character_body.has_method("take_damage"):
				character_body.call("take_damage", 1000000.0)
			elif character_body.has_method("force_respawn"):
				character_body.call_deferred("force_respawn")
			return
		if not node.is_inside_tree():
			return
		var native_start := Time.get_ticks_usec()
		var pending: Array[Node] = [node]
		while not pending.is_empty():
			var part: Node = pending.pop_back()
			preload("res://addons/roblox_runtime/roblox_surface_joints.gd").break_part(part)
			for child in part.get_children():
				if not _is_native_helper(child): pending.append(child)
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)

	func MakeJoints(_self_arg: Variant = null) -> void:
		if not is_instance_valid(node) or not node.is_inside_tree(): return
		var native_start := Time.get_ticks_usec()
		preload("res://addons/roblox_runtime/roblox_surface_joints.gd").make_joints(node)
		var engine := node.get_tree().root.get_node_or_null("LuaScriptEngine")
		if engine != null: engine._exclude_native_work(native_start)

	func _collect_descendant_roblox_refs(root: Node, result: Dictionary) -> void:
		if root == null:
			return
		var ref := str(root.get_meta("roblox_ref", "")).strip_edges()
		if not ref.is_empty():
			result[ref] = true
		for child in root.get_children():
			_collect_descendant_roblox_refs(child, result)

	func _first_descendant_node3d(root_node: Node) -> Node3D:
		if root_node == null:
			return null
		for child in root_node.get_children():
			if child is Node3D:
				return child as Node3D
			var nested := _first_descendant_node3d(child)
			if nested != null:
				return nested
		return null

	func LoadAsset(asset_or_self: Variant, maybe_asset_id: Variant = null) -> BobuxInstance:
		var asset_id: Variant = maybe_asset_id if (asset_or_self is Object and asset_or_self == self) else asset_or_self
		var model := Node3D.new()
		model.name = "Asset_%s" % str(asset_id)
		model.set_meta("roblox_class", "Model")
		model.set_meta("roblox_asset_id", str(asset_id))
		# InsertService is an online service in Roblox. The compatibility runtime
		# returns a stable model shell when the asset is not bundled with the place,
		# allowing old scripts to parent/configure it without crashing Play.
		var asset_root := Node3D.new()
		asset_root.name = "AssetRoot"
		asset_root.set_meta("roblox_class", "Model")
		model.add_child(asset_root)
		return BobuxInstance.wrap(model)

	func _set_datastore_option_table(_receiver: Variant, value: Variant, field: StringName) -> Variant:
		if value is Array and value.is_empty(): value = {}
		if not value is Dictionary or value.keys().any(func(key: Variant) -> bool: return not key is String):
			return RobloxAttributePolicy.error_value("Expected a dictionary")
		if field == &"_bobux_data_store_features" and value.has("v2") and not value.v2 is bool:
			return RobloxAttributePolicy.error_value("The v2 option must be a boolean")
		node.set_meta(field, value.duplicate(true))
		return null

	func GetDataStore(name_or_self: Variant, maybe_name: Variant = null, _scope: Variant = null) -> BobuxDataStore:
		var requested_name := str(maybe_name if (name_or_self is Object and name_or_self == self) else name_or_self)
		var requested_scope: Variant = _scope if name_or_self is Object and name_or_self == self else maybe_name
		return BobuxDataStore.new(node, requested_name, false, str(requested_scope) if requested_scope != null else "global")

	func GenerateGUID(wrap_or_self: Variant = true, maybe_wrap: Variant = null) -> String:
		var requested: Variant = maybe_wrap if wrap_or_self is Object and wrap_or_self == self else wrap_or_self
		var wrap := bool(requested) if requested != null else true
		var bytes := Crypto.new().generate_random_bytes(16)
		bytes[6] = (bytes[6] & 15) | 64
		bytes[8] = (bytes[8] & 63) | 128
		var hex := bytes.hex_encode()
		var value := "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
		return "{" + value + "}" if wrap else value

	func GetOrderedDataStore(name_or_self: Variant, maybe_name: Variant = null, _scope: Variant = null) -> BobuxDataStore:
		var requested_name := str(maybe_name if (name_or_self is Object and name_or_self == self) else name_or_self)
		var requested_scope: Variant = _scope if name_or_self is Object and name_or_self == self else maybe_name
		return BobuxDataStore.new(node, requested_name, true, str(requested_scope) if requested_scope != null else "global")

	func GetTagged(tag_or_self: Variant, maybe_tag: Variant = null) -> Array[BobuxInstance]:
		var tag := str(maybe_tag if (tag_or_self is Object and tag_or_self == self) else tag_or_self).strip_edges()
		var result: Array[BobuxInstance] = []
		if tag.is_empty() or not is_instance_valid(node) or not node.is_inside_tree():
			return result
		for member in RobloxCollectionIndex.tags_in_scope(node, _read_roblox_tags).get(tag, []):
			if is_instance_valid(member) and not member.is_queued_for_deletion():
				result.append(BobuxInstance.wrap(member))
		return result

	func GetAllTags(_self_arg: Variant = null) -> Array:
		return RobloxCollectionIndex.tags_in_scope(node, _read_roblox_tags).keys()

	func GetTags(instance_or_self: Variant = null, maybe_instance: Variant = null) -> Array:
		var target_variant: Variant = maybe_instance if (instance_or_self is Object and instance_or_self == self) else instance_or_self
		var target := _node_from_instance_variant(target_variant)
		if target == null:
			target = node
		return _read_roblox_tags(target)

	func HasTag(instance_or_self: Variant, instance_or_tag: Variant = null, maybe_tag: Variant = null) -> bool:
		if not is_instance_valid(node):
			return false
		if node.get_meta("roblox_class", "") != "CollectionService":
			return _node_has_roblox_tag(node, str(instance_or_tag if is_same(instance_or_self, self) else instance_or_self))
		var target_variant: Variant = instance_or_tag if (instance_or_self is Object and instance_or_self == self) else instance_or_self
		var tag := str(maybe_tag if (instance_or_self is Object and instance_or_self == self) else instance_or_tag)
		var target := _node_from_instance_variant(target_variant)
		return target != null and _node_has_roblox_tag(target, tag)

	func AddTag(instance_or_self: Variant, instance_or_tag: Variant = null, maybe_tag: Variant = null) -> void:
		_change_tag(instance_or_self, instance_or_tag, maybe_tag, true)

	func RemoveTag(instance_or_self: Variant, instance_or_tag: Variant = null, maybe_tag: Variant = null) -> void:
		_change_tag(instance_or_self, instance_or_tag, maybe_tag, false)

	func _change_tag(first: Variant, second: Variant, third: Variant, adding: bool) -> void:
		if not is_instance_valid(node):
			return
		var colon := is_same(first, self)
		var via_service: bool = node.get_meta("roblox_class", "") == "CollectionService"
		var target: Node = _node_from_instance_variant(second if colon else first) if via_service else node
		var tag := str((third if colon else second) if via_service else (second if colon else first)).strip_edges()
		if target == null or tag.is_empty():
			return
		var tags := _read_roblox_tags(target)
		if (tag in tags) == adding:
			return
		if adding:
			tags.append(tag)
		else:
			tags.erase(tag)
		_write_roblox_tags(target, tags)
		var service := _collection_service(RobloxCollectionIndex.model_for(target))
		if service != null:
			var event_name := ("CollectionTagAdded_" if adding else "CollectionTagRemoved_") + tag
			var event: Variant = service.get_meta("_bobux_event_registry", {}).get(event_name)
			if event is BobuxEvent and not event.connections.is_empty():
				event.FireArgs([BobuxInstance.wrap(target)])

	static func _collection_service(model: Node) -> Node:
		if not is_instance_valid(model) or not model.is_inside_tree() or not model.has_service("CollectionService"):
			return null
		return model.get_service("CollectionService")

	static func _collection_listener_map(service: Node, prefix: String) -> Dictionary:
		var listeners := {}
		if not is_instance_valid(service):
			return listeners
		var registry: Dictionary = service.get_meta("_bobux_event_registry", {})
		for key in registry:
			if not str(key).begins_with(prefix):
				continue
			var event: Variant = registry[key]
			if event is BobuxEvent and not event.connections.is_empty():
				listeners[str(key).substr(prefix.length())] = event
		return listeners

	func _collection_scope_changed(old_model: Node, new_model: Node) -> void:
		if old_model == new_model:
			return
		RobloxCollectionIndex.invalidate()
		var leaving := _collection_listener_map(_collection_service(old_model), "CollectionTagRemoved_")
		var joining := _collection_listener_map(_collection_service(new_model), "CollectionTagAdded_")
		# Do not traverse an imported hierarchy unless either realm subscribed.
		if leaving.is_empty() and joining.is_empty():
			return
		var pending: Array[Node] = [node]
		var remove_events: Array = []
		var add_events: Array = []
		# Snapshot the moved subtree before callbacks can reparent or retag it.
		while not pending.is_empty():
			var member: Node = pending.pop_back()
			for tag in _read_roblox_tags(member):
				if leaving.has(tag):
					remove_events.append([leaving[tag], member])
				if joining.has(tag):
					add_events.append([joining[tag], member])
			pending.append_array(RobloxInstanceTree.children(member))
		for records in [remove_events, add_events]:
			for pair in records:
				if is_instance_valid(pair[1]):
					(pair[0] as BobuxEvent).FireArgs([BobuxInstance.wrap(pair[1])])

	func GetInstanceAddedSignal(tag_or_self: Variant, maybe_tag: Variant = null) -> BobuxEvent:
		var tag := str(maybe_tag if (tag_or_self is Object and tag_or_self == self) else tag_or_self)
		return _shared_event("CollectionTagAdded_" + tag)

	func GetInstanceRemovedSignal(tag_or_self: Variant, maybe_tag: Variant = null) -> BobuxEvent:
		var tag := str(maybe_tag if (tag_or_self is Object and tag_or_self == self) else tag_or_self)
		return _shared_event("CollectionTagRemoved_" + tag)

	func _read_roblox_tags(target: Node) -> Array:
		if target == null:
			return []
		var raw: Variant = target.get_meta("roblox_tags") if target.has_meta("roblox_tags") else null
		if raw == null:
			var properties: Dictionary = target.get_meta("roblox_properties", {}) if target.get_meta("roblox_properties", {}) is Dictionary else {}
			raw = properties.get("Tags", [])
		if raw is Array:
			return (raw as Array).duplicate()
		if raw is PackedStringArray:
			return Array(raw as PackedStringArray)
		if raw is String:
			if raw.begins_with("__bobux_blob__:Tags:0:"): return []
			var parsed: Array = []
			for piece in str(raw).split(",", false):
				var clean := piece.strip_edges()
				if not clean.is_empty():
					parsed.append(clean)
			return parsed
		return []

	func _write_roblox_tags(target: Node, tags: Array) -> void:
		target.set_meta("roblox_tags", tags.duplicate())
		var properties: Dictionary = target.get_meta("roblox_properties", {}) if target.get_meta("roblox_properties", {}) is Dictionary else {}
		properties = properties.duplicate(true)
		properties["Tags"] = tags.duplicate()
		target.set_meta("roblox_properties", properties)
		RobloxCollectionIndex.invalidate()

	func _node_has_roblox_tag(target: Node, tag: String) -> bool:
		return tag in _read_roblox_tags(target)

	func SetCoreGuiEnabled(core_type_or_self: Variant, core_type_or_enabled: Variant = true, maybe_enabled: Variant = null) -> void:
		var core_type: Variant = core_type_or_enabled if (core_type_or_self is Object and core_type_or_self == self) else core_type_or_self
		var enabled := bool(maybe_enabled if (core_type_or_self is Object and core_type_or_self == self) else core_type_or_enabled)
		if not is_instance_valid(node):
			return
		var states: Dictionary = node.get_meta("_bobux_core_gui_enabled", {}) if node.get_meta("_bobux_core_gui_enabled", {}) is Dictionary else {}
		states[str(core_type)] = enabled
		node.set_meta("_bobux_core_gui_enabled", states)

	func GetCoreGuiEnabled(core_type_or_self: Variant, maybe_core_type: Variant = null) -> bool:
		var core_type: Variant = maybe_core_type if (core_type_or_self is Object and core_type_or_self == self) else core_type_or_self
		var states: Dictionary = node.get_meta("_bobux_core_gui_enabled", {}) if is_instance_valid(node) and node.get_meta("_bobux_core_gui_enabled", {}) is Dictionary else {}
		return bool(states.get(str(core_type), true))

	func PromptPurchase(_player_or_self: Variant = null, _player_or_asset: Variant = null, _asset_id: Variant = null) -> bool:
		return true

	func PromptProductPurchase(_player_or_self: Variant = null, _player_or_asset: Variant = null, _asset_id: Variant = null) -> bool:
		return true

	func PromptGamePassPurchase(_player_or_self: Variant = null, _player_or_asset: Variant = null, _asset_id: Variant = null) -> bool:
		return true

	func PromptBundlePurchase(_player_or_self: Variant = null, _player_or_asset: Variant = null, _asset_id: Variant = null) -> bool:
		return true

	func PromptPremiumPurchase(_player_or_self: Variant = null, _maybe_player: Variant = null) -> bool:
		return true

	func UserOwnsGamePassAsync(_player_or_self: Variant = null, _player_or_pass: Variant = null, _pass_id: Variant = null) -> bool:
		return false

	func GetProductInfo(asset_or_self: Variant, maybe_asset_id: Variant = null, _info_type: Variant = null) -> Dictionary:
		var asset_id: Variant = maybe_asset_id if (asset_or_self is Object and asset_or_self == self) else asset_or_self
		return {"AssetId": asset_id, "Name": "Asset %s" % str(asset_id), "PriceInRobux": 0, "IsForSale": false}

	func UserHasBadge(_user_or_self: Variant = null, _user_or_badge: Variant = null, _badge_id: Variant = null) -> bool:
		var user: Variant = _user_or_badge if _user_or_self is BobuxInstance else _user_or_self
		var badge: Variant = _badge_id if _user_or_self is BobuxInstance else _user_or_badge
		return bool(node.get_meta("_bobux_earned_badges", {}).get(str(user) + ":" + str(badge), false))

	func AwardBadge(_user_or_self: Variant = null, _user_or_badge: Variant = null, _badge_id: Variant = null) -> bool:
		var user: Variant = _user_or_badge if _user_or_self is BobuxInstance else _user_or_self
		var badge: Variant = _badge_id if _user_or_self is BobuxInstance else _user_or_badge
		var earned: Dictionary = node.get_meta("_bobux_earned_badges", {})
		earned[str(user) + ":" + str(badge)] = true
		node.set_meta("_bobux_earned_badges", earned)
		return true

	func LoadNumber(key_or_self: Variant, maybe_key: Variant = null) -> float:
		var key := str(maybe_key if key_or_self is BobuxInstance else key_or_self)
		return float(node.get_meta("_bobux_legacy_numbers", {}).get(key, 0.0))

	func SaveNumber(key_or_self: Variant, key_or_value: Variant, maybe_value: Variant = null) -> void:
		var key := str(key_or_value if key_or_self is BobuxInstance else key_or_self)
		var value := float(maybe_value if key_or_self is BobuxInstance else key_or_value)
		if not is_finite(value): return
		var numbers: Dictionary = node.get_meta("_bobux_legacy_numbers", {})
		numbers[key] = value
		node.set_meta("_bobux_legacy_numbers", numbers)

	func PlayerOwnsAsset(_player_or_self: Variant = null, _player_or_asset: Variant = null, _asset_id: Variant = null) -> bool:
		return false

	func PlayerHasPass(_player_or_self: Variant = null, _player_or_pass: Variant = null, _pass_id: Variant = null) -> bool:
		return false

class BobuxInstanceCreator extends RefCounted:
	var workspace_node: Node
	# Only for unparented Instance.new objects. Scene imports and toolbar
	# authoring presets use a different factory with their own dimensions.
	static func _script_part_defaults(part: MeshInstance3D, kind: String, units: float) -> void:
		if kind not in ["Part", "WedgePart", "CornerWedgePart", "TrussPart", "SpawnLocation", "Seat", "VehicleSeat", "MeshPart"]: return
		var size_ := Vector3(2, 2, 2) if kind in ["TrussPart", "CornerWedgePart"] else Vector3(4, 1.2, 2)
		preload("res://addons/roblox_runtime/roblox_part_dimensions.gd").write(part, size_, units)
		part.set_meta("Name", kind)
		part.set_meta("anchored", false)
		part.set_meta("can_collide", true)
		var color := Color8(163, 162, 165)
		part.set_meta("bobux_color", color)
		var material := part.get_active_material(0) as StandardMaterial3D
		if material != null: material.albedo_color = color
	func _init(ws: Node) -> void:
		workspace_node = ws
	func new(p_class_name: String, parent_variant: Variant = null) -> Variant:
		if p_class_name == "Player":
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("The current thread cannot create 'Player' (lacking capability WritePlayer)")
		if not RobloxClassCatalog.declared_creatable(p_class_name):
			return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value('Unable to create an Instance of type "%s"' % p_class_name)
		if p_class_name == "Part":
			var mesh_inst := MeshInstance3D.new()
			mesh_inst.name = "Part"
			mesh_inst.set_meta("roblox_class", "Part")
			mesh_inst.set_meta("bobux_lua_created_part", true)
			var stud_scale := BobuxInstance.wrap(workspace_node)._stud_scale()
			mesh_inst.set_meta("roblox_stud_scale", stud_scale)
			mesh_inst.add_to_group("studio_parts")
			mesh_inst.set_meta("shape_type", "Box")
			mesh_inst.set_meta("block_name", "Part_" + str(randi() % 10000))
			# Default geometry
			var box := BoxMesh.new()
			var mat := StandardMaterial3D.new()
			box.surface_set_material(0, mat)
			mesh_inst.mesh = box
			_script_part_defaults(mesh_inst, p_class_name, stud_scale)
			# Rebuild helpers / collision
			var studio = Engine.get_main_loop().current_scene
			if studio != null and studio.has_method("_rebuild_block_helpers"):
				studio.call("_rebuild_block_helpers", mesh_inst)
				studio.call("_update_block_collision", mesh_inst)
			var part_instance := BobuxInstance.wrap(mesh_inst)
			preload("res://addons/roblox_runtime/roblox_instance_ownership.gd").configure(part_instance,true,BobuxInstance.wrap)
			if parent_variant != null:
				part_instance._set(&"Parent", parent_variant)
			return part_instance
		var node := RobloxDataModelClass.create_instance(p_class_name, p_class_name)
		if node == null:
			node = Node.new()
		if node is MeshInstance3D:
			node.set_meta("bobux_lua_created_part", true)
		if node is Node3D:
			var stud_scale := BobuxInstance.wrap(workspace_node)._stud_scale()
			node.set_meta("roblox_stud_scale", stud_scale)
			if node is MeshInstance3D:
				_script_part_defaults(node, p_class_name, stud_scale)
			if node is Camera3D:
				node.position = Vector3(0.0, 20.0, -20.0) * stud_scale
				if p_class_name == "Camera":
					node.basis = Basis(Vector3.RIGHT, PI / 4.0)
					node.set_meta("bobux_camera_focus", Transform3D(Basis.IDENTITY, Vector3(0, 0, -5)))
		node.name = p_class_name
		node.set_meta("roblox_class", p_class_name)
		match p_class_name:
			"Folder", "Model", "Configuration":
				pass
			"RemoteEvent":
				node.set_meta("roblox_class", "RemoteEvent")
			"BindableEvent":
				node.set_meta("roblox_class", "BindableEvent")
			"ClickDetector":
				node.add_to_group("roblox_click_detectors")
				node.set_meta("max_activation_distance", 32.0)
			"ProximityPrompt":
				node.add_to_group("roblox_proximity_prompts")
				node.set_meta("max_activation_distance", 16.0)
				node.set_meta("action_text", "Interact")
			"BoolValue":
				node.set_meta("value", false)
			"IntValue":
				node.set_meta("value", 0)
			"NumberValue":
				node.set_meta("value", 0.0)
			"StringValue":
				node.set_meta("value", "")
			"Vector3Value":
				node.set_meta("value", Vector3.ZERO)
			"ObjectValue":
				node.set_meta("value", null)
			"ScreenGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton":
				node.set_meta("roblox_class", p_class_name)
			_:
				node.set_meta("roblox_class", p_class_name)
		var instance := BobuxInstance.wrap(node)
		preload("res://addons/roblox_runtime/roblox_instance_ownership.gd").configure(instance,true,BobuxInstance.wrap)
		if parent_variant != null:
			instance._set(&"Parent", parent_variant)
		return instance

func _ready() -> void:
	Input.joy_connection_changed.connect(_controller_changed)
	_profile_native_enabled = OS.get_cmdline_user_args().has("--profile-lua-native")
	_profile_runtime_spans_enabled = OS.get_cmdline_user_args().has("--profile-runtime-spans")
	_perf_aggregate_enabled = OS.get_cmdline_user_args().has("--render-counters")
	_init_lua_engine()
	set_process(true)
	if OS.get_cmdline_user_args().has("--verify-lua-runtime"):
		_verify_exported_runtime.call_deferred()

func _verify_exported_runtime() -> void:
	if not is_active:
		push_error("BOBUX_LUA_SMOKE_FAILED: native LuaAPI is unavailable")
		get_tree().quit(1)
		return
	var context := Node.new()
	context.name = "PackagedLuaProbe"
	get_tree().root.add_child(context)
	var result := start_script("""
local value = Instance.new('IntValue')
value.Value = 40
value.Parent = script
local seen = false
value.Changed:Connect(function(newValue) seen = newValue == 42 end)
task.wait(0.02)
value.Value = value.Value + 2
task.wait(0.05)
assert(seen and value.Value == 42, 'native callback/scheduler failed')
script:SetAttribute('Passed', true)
""", context, {"realm": "server"})
	await get_tree().create_timer(0.8).timeout
	var passed := bool(result.get("ok", false)) and bool(context.get_meta("attribute_Passed", false)) and _runtime_failed_total == 0
	stop_all_scripts(context)
	queue_stopped_state_cleanup(context)
	context.queue_free()
	# LuaCallable destructors owned by the deferred-deleted context must finish
	# before shutdown closes their native Lua state. Await the real cleanup job.
	for frame in 4: await get_tree().process_frame
	print("BOBUX_LUA_SMOKE_OK" if passed else "BOBUX_LUA_SMOKE_FAILED")
	get_tree().quit(0 if passed else 1)

func _exit_tree() -> void:
	_finish_source_preparation()
	stop_all_scripts()
	release_stopped_script_states()
	_service_nodes_cache.clear()
	_lua = null

func _init_lua_engine() -> void:
	if ClassDB.class_exists("LuaAPI"):
		_lua = ClassDB.instantiate("LuaAPI")
		print("[LuaScriptEngine] Runtime: ", _lua.get_runtime_name() if _lua.has_method("get_runtime_name") else "Lua 5.4 (legacy)")
		is_active = true
	else:
		push_warning("[LuaScriptEngine] WeaselGames LuaAPI class not found in current runtime. Using Sandbox Mock fallback.")
		_lua = null
		is_active = false

func run_script(lua_code: String, context_node: Node, options: Dictionary = {}) -> Dictionary:
	var runtime_options := {"realm": "studio", "retain": true}
	runtime_options.merge(options, true)
	return start_script(lua_code, context_node, runtime_options)
	# Legacy synchronous implementation remains below as a compatibility
	# reference; the coroutine scheduler above is now the active path.
	print("[LuaScriptEngine] Executing Lua script on node: ", context_node.name)
	var tree: SceneTree = null
	if is_inside_tree():
		tree = get_tree()
	if tree == null and context_node != null and context_node.is_inside_tree():
		tree = context_node.get_tree()
	var main_scene: Node = tree.current_scene if tree != null else null
	var workspace_node: Node = _resolve_workspace_node(main_scene, context_node)
	var service_nodes := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var ws_instance := BobuxInstance.wrap(workspace_node)
	var service_instances: Dictionary = {}
	for service_name in service_nodes.keys():
		service_instances[service_name] = BobuxInstance.wrap(service_nodes[service_name])
	
	var tween_service := {
		"Create": func(arg1: Variant, arg2: Variant = null, arg3: Variant = null, arg4: Variant = null):
			var part = arg2 if arg4 != null else arg1
			var target_props = arg4 if arg4 != null else arg3
			return {
				"Play": func():
					if part is BobuxInstance and target_props is Dictionary:
						for key in target_props:
							part._set(str(key), target_props[key])
			}
	}
	var run_service := {
		"Heartbeat": BobuxEvent.new(),
		"Stepped": BobuxEvent.new(),
		"RenderStepped": BobuxEvent.new(),
		"IsServer": func(_self_arg: Variant = null): return true,
		"IsClient": func(_self_arg: Variant = null): return false,
		"IsStudio": func(_self_arg: Variant = null): return true,
	}
	var debris_service := {
		"AddItem": func(arg1: Variant, arg2: Variant = null, _arg3: Variant = null):
			var item = arg2 if arg2 is BobuxInstance else arg1
			if item is BobuxInstance:
				(item as BobuxInstance).Destroy()
	}
	var game_proxy := {
		"Workspace": ws_instance,
		"workspace": ws_instance,
		"Players": service_instances.get("Players", BobuxInstance.wrap(null)),
		"Lighting": service_instances.get("Lighting", BobuxInstance.wrap(null)),
		"ReplicatedStorage": service_instances.get("ReplicatedStorage", BobuxInstance.wrap(null)),
		"ServerStorage": service_instances.get("ServerStorage", BobuxInstance.wrap(null)),
		"StarterGui": service_instances.get("StarterGui", BobuxInstance.wrap(null)),
		"StarterPack": service_instances.get("StarterPack", BobuxInstance.wrap(null)),
		"GetService": func(arg1: Variant, arg2: Variant = null):
			var service_name := str(arg2 if arg2 != null else arg1)
			if service_name == "Workspace": return ws_instance
			if service_name == "TweenService": return tween_service
			if service_name == "RunService": return run_service
			if service_name == "Debris": return debris_service
			if service_instances.has(service_name): return service_instances[service_name]
			return BobuxInstance.wrap(_ensure_single_roblox_service(main_scene, service_name, workspace_node)),
		"FindService": func(arg1: Variant, arg2: Variant = null):
			var service_name := str(arg2 if arg2 != null else arg1)
			match service_name:
				"Workspace": return ws_instance
				"TweenService": return tween_service
				"RunService": return run_service
				"Debris": return debris_service
			if service_instances.has(service_name):
				return service_instances[service_name]
			var existing_service := _find_existing_roblox_service(main_scene, service_name, workspace_node)
			return BobuxInstance.wrap(existing_service) if existing_service != null else null,
	}

	var instance_creator := BobuxInstanceCreator.new(workspace_node)
	
	if is_active and _lua != null:
		var prepared_lua_code := _rewrite_lua_property_assignments(lua_code)
		_last_property_setter_calls = 0
		_last_property_setter_target_type = ""
		_last_property_setter_target_class = ""
		_last_property_setter_has_set_property = false
		# Bind proxy variables
		_lua.push_variant("game", game_proxy)
		_lua.push_variant("workspace", ws_instance)
		_lua.push_variant("Instance", instance_creator)
		_lua.push_variant("Vector3", {
			"new": func(x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0): return Vector3(float(x), float(y), float(z))
		})
		_lua.push_variant("Region3", {"new": BobuxRegion3.create})
		_lua.push_variant("Ray", {
			"new": func(origin: Variant = Vector3.ZERO, direction: Variant = Vector3.ZERO): return BobuxRay.new(origin, direction)
		})
		_lua.push_variant("CFrame", _build_cframe_library())
		_lua.push_variant("Color3", _build_color3_library())
		_lua.push_variant("RaycastParams", _build_raycast_params_library())
		_lua.push_variant("BrickColor", _build_brick_color_library())
		var grids: Dictionary = preload("res://addons/roblox_runtime/roblox_int16_values.gd").libraries()
		for grid_kind in grids:
			_lua.push_variant(grid_kind, grids[grid_kind])
		var dimensions: Dictionary = preload("res://addons/roblox_runtime/roblox_dimensions.gd").libraries()
		for dimension_kind in dimensions:
			_lua.push_variant(dimension_kind, dimensions[dimension_kind])
		var sequences:Dictionary=preload("res://addons/roblox_runtime/roblox_sequence_types.gd").libraries()
		for type_name in sequences: _lua.push_variant(type_name,sequences[type_name])
		_lua.push_variant("print", func(msg): print("[LUA PRINT] ", msg))
		_lua.push_variant("wait", func(_t: Variant = 0.03): return Engine.get_process_frames())
		_lua.push_variant("task", {
			"wait": func(_t: Variant = 0.03): return Engine.get_process_frames(),
			"spawn": func(callable: Variant): if callable is Callable: callable.call(),
			"defer": func(callable: Variant): if callable is Callable: callable.call()
		})
		_lua.push_variant("tick", func(): return Time.get_ticks_msec() / 1000.0)
		_lua.push_variant("Enum", _build_enum_proxy())
		_lua.push_variant("script", BobuxInstance.wrap(context_node))
		_lua.push_variant("__bobux_set", func(target: Variant, property_name: Variant, value: Variant):
			_last_property_setter_calls += 1
			_last_property_setter_target_type = type_string(typeof(target))
			if target is Object:
				_last_property_setter_target_class = (target as Object).get_class()
				_last_property_setter_has_set_property = (target as Object).has_method("SetProperty")
			if target is BobuxInstance:
				(target as BobuxInstance)._set(str(property_name), value)
			elif target != null and target is Object and (target as Object).has_method("SetProperty"):
				(target as Object).call("SetProperty", str(property_name), value)
			return value
		)
		
		var result = _lua.do_string(prepared_lua_code)
		if result == null:
			return {"ok": true}
		if result.has_error():
			var err = "[LUA ERROR] " + result.get_error()
			push_error(err)
			return {"ok": false, "error": err}
		return {"ok": true}
	else:
		# Fallback interpreter: Execute simple mockup code or parse basic operations for sandbox compatibility
		# If the script has standard print statements or basic changes, we can mock it
		print("[LuaScriptEngine Mock] Mock running code: \n", lua_code)
		if "print" in lua_code:
			print("[LUA PRINT (MOCK)] Hello, World!")
		return {"ok": true, "mock": true}


func _create_script_vm(memory_limit: int) -> Dictionary:
	var lua: Variant = ClassDB.instantiate("LuaAPI")
	if lua == null:
		return {"error": "Could not create LuaAPI state."}
	if lua.has_method("set_memory_limit"):
		lua.set_memory_limit(memory_limit)
	if lua.has_method("set_use_callables"):
		lua.set_use_callables(true)
	var message := _lua_error_message(lua.bind_libraries(_runtime_libraries(lua, true)))
	return {"lua": lua} if message.is_empty() else {"error": "Lua library binding failed: " + message}


func _get_shared_lua_realm(workspace_node: Node, realm: String, profile: String) -> Dictionary:
	var key := "%d:%s:%s" % [workspace_node.get_instance_id(), realm, profile]
	if _shared_lua_realms.has(key):
		return _shared_lua_realms[key]
	var memory_limit := 0 if workspace_node.has_meta("_bobux_studio_workspace") else SCRIPT_MEMORY_LIMIT_BYTES * 4
	var result := _create_script_vm(memory_limit)
	if result.has("error"):
		return result
	var lua: Variant = result.lua
	if not lua.has_method("stage_context_global") or not ClassDB.class_has_method("LuaCoroutine", "clear_host_context_slot"):
		return {"error": "Shared Luau runtime requires the current native bridge."}
	var message := _lua_error_message(lua.do_string("""
_G = {}
shared = {}
__bobux_realm_modules = {}
__bobux_realm_waits = setmetatable({}, {__mode = 'k'})
__bobux_realm_dispatch = {}
"""))
	if not message.is_empty():
		return {"error": message}
	for binding in SHARED_LUA_BINDINGS:
		if not lua.stage_context_global(binding):
			return {"error": "Could not stage shared Lua binding " + binding}
	lua.seal_context_host()
	lua.set_meta("bobux_shared_lua_vm", true)
	var on_exit := func():
		_cancel_pending_script_starts(workspace_node, workspace_node)
		_close_shared_lua_realm(key)
	workspace_node.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)
	var pool := {"key": key, "lua": lua, "workspace": weakref(workspace_node), "realm": realm,
		"profile": profile, "on_exit": on_exit, "metatables_installed": false}
	_shared_lua_realms[key] = pool
	return pool


func _start_shared_module(pool_key: String, module: Variant, prepared_source: String) -> Dictionary:
	var pool: Dictionary = _shared_lua_realms.get(pool_key, {})
	var workspace_node: Node = pool.workspace.get_ref() if not pool.is_empty() else null
	if workspace_node == null or not module is BobuxInstance or not is_instance_valid(module.node):
		return {"error": "ModuleScript context is unavailable."}
	if _workspace_for_script_context(module.node) != workspace_node:
		return {"error": "ModuleScript belongs to a different DataModel."}
	var result := start_script(prepared_source, module.node, {
		"realm": pool.realm, "enum_profile": pool.profile, "retain": true,
		"_shared_pool_key": pool_key, "_module_entry": true, "_prepared_body": prepared_source,
	})
	if result.get("ok", false) and not result.get("skipped_realm", false):
		return {"runtime_id": result.runtime_id}
	return {"error": str(result.get("error", "ModuleScript is unavailable in this realm."))}


func _workspace_for_script_context(context_node: Node) -> Node:
	var tree := get_tree() if is_inside_tree() else context_node.get_tree() if context_node.is_inside_tree() else null
	var main_scene: Node = null
	if tree != null:
		main_scene = tree.current_scene if tree.current_scene != null else tree.root
	return _resolve_workspace_node(main_scene, context_node)


func start_script(lua_code: String, context_node: Node, options: Dictionary = {}) -> Dictionary:
	if context_node == null or not is_instance_valid(context_node):
		return {"ok": false, "error": "Script context is invalid."}
	var profile: Variant = options.get("enum_profile", RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS)
	if not profile is String or profile not in [RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS, RobloxEnumRegistry.ROBLOX_PARITY_ENUM_ITEM]:
		return {"ok": false, "error": "Unknown enum_profile. Use ExistingNumericEnums or RobloxParity.EnumItem."}
	options = options.duplicate()
	options["enum_profile"] = profile
	var replication := get_node_or_null("/root/ImportedPlaceNetwork")
	var realm := str(options.get("realm", "client" if str(context_node.get_meta("roblox_class", "Script")) == "LocalScript" else "server"))
	if replication != null and not replication.script_allowed(context_node, realm):
		return {"ok": true, "skipped_realm": true}
	var source_bytes := lua_code.to_utf8_buffer().size()
	if source_bytes > MAX_SCRIPT_SOURCE_BYTES:
		return {"ok": false, "error": "Script exceeds the %d byte safety limit." % MAX_SCRIPT_SOURCE_BYTES}
	if _script_runtimes.size() + _pending_script_starts.size() >= MAX_CONCURRENT_SCRIPTS:
		return {"ok": false, "error": "Script runtime limit reached (%d)." % MAX_CONCURRENT_SCRIPTS}
	if not ClassDB.class_exists("LuaAPI"):
		return {"ok": false, "error": "LuaAPI GDExtension is unavailable."}
	# Native Luau measures execution through the VM watchdog. Text patterns
	# cannot tell a bounded traversal with a return from a runaway loop.
	if not ClassDB.class_has_method("LuaAPI", "get_vm_cpu_time_usec"):
		var static_safety_error := _static_script_safety_error(lua_code)
		if not static_safety_error.is_empty():
			return {"ok": false, "error": static_safety_error}
	if bool(options.get("defer_compilation", false)):
		var queued_runtime_id := _next_script_runtime_id
		_next_script_runtime_id += 1
		var queued_options := options.duplicate(true)
		queued_options["defer_compilation"] = false
		queued_options["_reserved_runtime_id"] = queued_runtime_id
		queued_options["_runtime_was_counted"] = true
		var native_runtime: bool = _lua != null and _lua.has_method("get_runtime_name")
		_pending_script_starts.append({
			"id": queued_runtime_id,
			"source": lua_code,
			"source_key": str(native_runtime) + lua_code.sha256_text(),
			"source_bytes": source_bytes,
			"context": context_node,
			"options": queued_options,
		})
		_runtime_started_total += 1
		context_node.set_meta("bobux_script_runtime_id", queued_runtime_id)
		return {
			"ok": true,
			"runtime_id": queued_runtime_id,
			"queued": true,
			"scheduled": true,
			"completed": false,
		}

	var compile_started := Time.get_ticks_usec()
	var workspace_node := _workspace_for_script_context(context_node)
	var pool: Dictionary = {}
	if options.has("_shared_pool_key"):
		pool = _shared_lua_realms.get(options._shared_pool_key, {"error": "Shared Lua realm is closed."})
	elif realm in ["server", "client"] and is_instance_valid(workspace_node):
		if (
			workspace_node.has_meta(IMPORTED_SHARED_VM_META)
			or bool(workspace_node.get_meta("bobux_shared_lua_vm", false))
			or OS.get_cmdline_user_args().has("--shared-lua-vm")
		):
			pool = _get_shared_lua_realm(workspace_node, realm, profile)
	var memory_limit := 0 if is_instance_valid(workspace_node) and workspace_node.has_meta("_bobux_studio_workspace") else SCRIPT_MEMORY_LIMIT_BYTES
	var vm_result := pool if not pool.is_empty() else _create_script_vm(memory_limit)
	if vm_result.has("error"):
		return {"ok": false, "error": vm_result.error}
	var lua: Variant = vm_result.lua
	var runtime_id := int(options.get("_reserved_runtime_id", 0))
	if runtime_id <= 0:
		runtime_id = _next_script_runtime_id
		_next_script_runtime_id += 1
	var runtime_options := options.duplicate()
	runtime_options["_runtime_id"] = runtime_id
	var scheduled_task: Dictionary = {}
	runtime_options["_scheduled_task"] = scheduled_task
	var shared_vm := not pool.is_empty()
	var coroutine: Variant
	var binding_target: Object = lua
	if shared_vm:
		coroutine = lua.new_context_coroutine(runtime_id)
		var creation_error := _lua_error_message(coroutine)
		if not creation_error.is_empty():
			return {"ok": false, "error": creation_error}
		binding_target = coroutine
		runtime_options["realm"] = realm
		runtime_options["_vm_cpu_owner"] = weakref(lua)
		for binding in SHARED_LUA_BINDINGS:
			if not coroutine.copy_host_global(binding):
				return {"ok": false, "error": "Could not copy shared Lua binding " + binding}
		var pool_key: String = pool.key
		_push_lua_binding(binding_target, "__bobux_start_shared_module", func(module: Variant, source: String) -> Dictionary:
			return _start_shared_module(pool_key, module, source))
		_push_lua_binding(binding_target, "__bobux_shared_module_running", func(id: int) -> bool:
			return _script_runtimes.has(id))
	_push_runtime_bindings(binding_target, context_node, runtime_options)
	_trace_script_compile(context_node, "bindings", compile_started)
	var vm_cpu_ref: WeakRef = weakref(lua)
	var budget_callback := func(scheduled: bool = false) -> int:
		if not _runtime_resume_started_usec.has(runtime_id):
			return 0
		var elapsed := Time.get_ticks_usec() - int(_runtime_resume_started_usec[runtime_id])
		# Frame fairness uses wall time, but a runaway script is charged only
		# for its own VM CPU. OS descheduling and native Instance construction
		# must not kill a finite script during a busy build or server load.
		var vm_elapsed := elapsed
		if _runtime_resume_started_vm_cpu_usec.has(runtime_id):
			var cpu_owner: Object = vm_cpu_ref.get_ref()
			if cpu_owner != null:
				vm_elapsed = maxi(0, int(cpu_owner.call("get_vm_cpu_time_usec")) - int(_runtime_resume_started_vm_cpu_usec[runtime_id]))
		var running: Dictionary = _script_runtimes.get(runtime_id, {})
		if scheduled:
			var prior_cpu := int(scheduled_task.get("cpu_usec", running.get("unyielded_usec", 0)))
			if vm_elapsed + prior_cpu > SCRIPT_UNYIELDED_TIME_LIMIT_USEC:
				_runtime_budget_exceeded[runtime_id] = SCRIPT_UNYIELDED_TIME_LIMIT_USEC
				return 2
			var wall_start := int(scheduled_task.get("wall_usec", running.get("resume_wall_usec", Time.get_ticks_usec())))
			if Time.get_ticks_usec() - wall_start >= SCRIPT_RESUME_TIME_BUDGET_USEC:
				return 1
		elif vm_elapsed > SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC:
			_runtime_budget_exceeded[runtime_id] = SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC
			return 2
		return 0
	if shared_vm:
		coroutine.set_budget_callback(budget_callback)
	elif lua.has_method("set_budget_callback"):
		lua.set_budget_callback(budget_callback)
	else:
		_push_lua_binding(lua, "__bobux_budget_expired", func() -> bool: return budget_callback.call(false) == 2)
	# Use native debug only to adapt value metatables, then remove it before
	# authored code runs. Scripts receive the restricted compatibility debug API.
	var type_setup: Variant = binding_target.do_string(_native_lua_type_setup(profile, not bool(pool.get("metatables_installed", false)), shared_vm))
	_trace_script_compile(context_node, "types", compile_started)
	var type_setup_error := _lua_error_message(type_setup)
	if not type_setup_error.is_empty():
		return {"ok": false, "error": type_setup_error}
	if shared_vm:
		pool.metatables_installed = true
	# New coroutines inherit the private Lua hook. Throwing from Lua after the
	# budget callback returns avoids longjmp across native Godot Ref destructors.
	if not shared_vm:
		coroutine = lua.new_coroutine()
	_trace_script_compile(context_node, "coroutine", compile_started)
	if coroutine == null:
		return {"ok": false, "error": "Could not create Lua coroutine."}
	var module_entry := bool(options.get("_module_entry", false))
	var prepared_source: String
	if shared_vm:
		var body := str(options._prepared_body) if options.get("_prepared_body") is String else _prepare_lua_body(lua_code)
		var prelude := _prepare_scheduled_lua_source("", false, "")
		if module_entry:
			_push_lua_binding(binding_target, "__bobux_module_body", body)
			prepared_source = prelude + SHARED_MODULE_ENTRY
		else:
			var prelude_error := _lua_error_message(coroutine.do_string(prelude))
			if not prelude_error.is_empty():
				return {"ok": false, "error": prelude_error}
			prepared_source = body
	else:
		prepared_source = _prepare_scheduled_lua_source(lua_code, true, options.get("_prepared_body"))
	if OS.get_cmdline_user_args().has("--profile-loading"):
		print("[script-load] body_cached=", options.has("_prepared_body"), " body_type=", typeof(options.get("_prepared_body")))
	_trace_script_compile(context_node, "source", compile_started)
	var source_location := LuauSourceDiagnostics.describe(coroutine, prepared_source, str(options.get("source_name", context_node.name)), not shared_vm)
	var load_error: Variant = LuauSourceDiagnostics.load_chunk(coroutine, prepared_source, source_location)
	_trace_script_compile(context_node, "compile", compile_started)
	var load_diagnostic := LuauSourceDiagnostics.diagnostic(_lua_error_message(load_error), source_location)
	var load_message: String = load_diagnostic.message
	if not load_message.is_empty():
		if shared_vm:
			coroutine.clear_host_context_slot("__bobux_realm_dispatch")
			coroutine.stop_context()
		return {"ok": false, "error": "[LUA LOAD ERROR] %s" % load_message, "line": load_diagnostic.line}

	var runtime := {
		"id": runtime_id,
		"lua": lua,
		"coroutine": coroutine,
		"context": context_node,
		"wake_at": 0.0,
		"realm": str(options.get("realm", "runtime")),
		"is_server": bool(options.get("is_server", realm in ["server", "studio"])),
		"source_name": str(options.get("source_name", context_node.name)),
		"source_location": source_location,
		"retain": bool(options.get("retain", true)),
		"last_error": "",
		"enum_profile": profile,
		"shared_pool_key": str(pool.get("key", "")),
		"module_entry": module_entry,
	}
	_script_runtimes[runtime_id] = runtime
	if not bool(options.get("_runtime_was_counted", false)):
		_runtime_started_total += 1
	if not module_entry:
		context_node.set_meta("bobux_script_runtime_id", runtime_id)
	if bool(options.get("defer_initial_resume", false)):
		return {
			"ok": true,
			"runtime_id": runtime_id,
			"scheduled": true,
			"completed": false,
			"deferred": true,
		}
	var resume_result := _resume_script_runtime(runtime_id)
	_trace_script_compile(context_node, "resume", compile_started)
	if not bool(resume_result.get("ok", false)):
		return resume_result
	return {
		"ok": true,
		"runtime_id": runtime_id,
		"scheduled": _script_runtimes.has(runtime_id),
		"completed": not _script_runtimes.has(runtime_id),
	}

func _trace_script_compile(context: Node, stage: String, started: int) -> void:
	if OS.get_cmdline_user_args().has("--profile-loading"):
		print("[script-load] ", context.name, " ", stage, " elapsed_ms=", (Time.get_ticks_usec() - started) / 1000.0)

func validate_script_source(lua_code: String) -> Dictionary:
	if not ClassDB.class_exists("LuaAPI"):
		return {"ok": false, "error": "LuaAPI GDExtension is unavailable."}
	var lua = ClassDB.instantiate("LuaAPI")
	if lua == null:
		return {"ok": false, "error": "Could not create LuaAPI state."}
	if lua.has_method("set_use_callables"):
		lua.set_use_callables(true)
	var bind_error = lua.bind_libraries(_runtime_libraries(lua))
	var bind_message := _lua_error_message(bind_error)
	if not bind_message.is_empty():
		return {"ok": false, "error": bind_message}
	var coroutine = lua.new_coroutine()
	if coroutine == null:
		return {"ok": false, "error": "Could not create Lua coroutine."}
	var prepared_source := _prepare_scheduled_lua_source(lua_code, true)
	var location := LuauSourceDiagnostics.describe(coroutine, prepared_source, "Script", true)
	var load_error: Variant = LuauSourceDiagnostics.load_chunk(coroutine, prepared_source, location)
	var diagnostic := LuauSourceDiagnostics.diagnostic(_lua_error_message(load_error), location)
	return {
		"ok": str(diagnostic.message).is_empty(),
		"error": diagnostic.message,
		"line": diagnostic.line,
		"source_bytes": lua_code.to_utf8_buffer().size(),
	}


func stop_script(context_or_runtime: Variant) -> void:
	var runtime_ids: Array[int] = []
	if context_or_runtime is int:
		runtime_ids.append(int(context_or_runtime))
	elif is_instance_valid(context_or_runtime) and context_or_runtime is Node:
		var context_node := context_or_runtime as Node
		_clear_runtime_event_connections_recursive(context_node)
		for runtime_id_variant in _script_runtimes.keys():
			var runtime: Dictionary = _script_runtimes[runtime_id_variant]
			if runtime.get("context") == context_node:
				runtime_ids.append(int(runtime_id_variant))
		for runtime_id_variant in _retained_lua_states.keys():
			var retained: Dictionary = _retained_lua_states[runtime_id_variant]
			if retained.get("context") == context_node:
				runtime_ids.append(int(runtime_id_variant))
	# A deferred Script already has a reserved runtime ID, but has no VM yet.
	# Stopping it must remove that reservation as well; otherwise compilation
	# can finish next frame and restart a disabled/destroyed Script.
	for index in range(_pending_script_starts.size() - 1, -1, -1):
		var pending: Dictionary = _pending_script_starts[index]
		var pending_id := int(pending.get("id", -1))
		var matches_id: bool = context_or_runtime is int and pending_id == int(context_or_runtime)
		var matches_context: bool = context_or_runtime is Node and pending.get("context") == context_or_runtime
		if matches_id or matches_context:
			_clear_script_runtime_marker(pending.get("context"), pending_id)
			_pending_script_starts.remove_at(index)
	for runtime_id in runtime_ids:
		_dispose_script_runtime(runtime_id)
		_dispose_retained_lua_state(runtime_id)


func _script_scope_matches(context: Variant, root_context: Node, workspace_scope: Node) -> bool:
	if root_context == null or not is_instance_valid(context) or context == root_context or root_context.is_ancestor_of(context):
		return true
	return workspace_scope != null and _workspace_for_script_context(context) == workspace_scope


func _cancel_pending_script_starts(root_context: Node, workspace_scope: Node) -> void:
	for index in range(_pending_script_starts.size() - 1, -1, -1):
		var pending: Dictionary = _pending_script_starts[index]
		var context: Variant = pending.get("context")
		if _script_scope_matches(context, root_context, workspace_scope):
			_clear_script_runtime_marker(context, pending.id)
			_pending_script_starts.remove_at(index)


func stop_all_scripts(root_context: Node = null) -> void:
	var workspace_scope: Node
	if root_context != null:
		if root_context.has_method("get_workspace"):
			workspace_scope = _live_node(root_context.call("get_workspace"))
		elif _service_nodes_cache.has(root_context.get_instance_id()) or str(root_context.get_meta("roblox_class", "")) == "Workspace":
			workspace_scope = root_context
	_cancel_pending_script_starts(root_context, workspace_scope)
	for key in _shared_lua_realms.keys():
		var owner: Node = _shared_lua_realms[key].workspace.get_ref()
		if root_context == null or owner == null or owner == root_context or owner == workspace_scope or root_context.is_ancestor_of(owner):
			_close_shared_lua_realm(key)
	for tween in _runtime_tweens.duplicate():
		if root_context == null or not is_instance_valid(tween.target.node) or tween.target.node == root_context or root_context.is_ancestor_of(tween.target.node):
			tween.dispose()
	if root_context == null:
		_clear_all_runtime_event_connections(get_tree().root if is_inside_tree() else null)
		# Module return values and event callbacks may contain LuaCallable values.
		# The extension stores a raw lua_State pointer in those callables, so every
		# external callable must die before its owning LuaAPI closes the state.
		_module_cache.clear()
		_module_loading.clear()
		_module_cycle_warnings.clear()
		for runtime_id_variant in _script_runtimes.keys().duplicate():
			_dispose_script_runtime(int(runtime_id_variant))
		for runtime_id_variant in _retained_lua_states.keys().duplicate():
			_dispose_retained_lua_state(runtime_id_variant)
		_runtime_resume_started_usec.clear()
		_runtime_resume_started_vm_cpu_usec.clear()
		_runtime_native_spans.clear()
		_runtime_budget_exceeded.clear()
		return
	_clear_all_runtime_event_connections(root_context)
	# Module return values can be Lua callables owned by any runtime below this
	# root. Release them before disposing the corresponding Lua states.
	_module_cache.clear()
	_module_loading.clear()
	_module_cycle_warnings.clear()
	for runtime_id_variant in _script_runtimes.keys().duplicate():
		var runtime: Dictionary = _script_runtimes[runtime_id_variant]
		var context: Variant = runtime.get("context")
		if _script_scope_matches(context, root_context, workspace_scope):
			_dispose_script_runtime(int(runtime_id_variant))
	for runtime_id_variant in _retained_lua_states.keys().duplicate():
		var retained: Dictionary = _retained_lua_states[runtime_id_variant]
		var context: Variant = retained.get("context")
		if _script_scope_matches(context, root_context, workspace_scope):
			_dispose_retained_lua_state(runtime_id_variant)


func _close_shared_lua_realm(key: String) -> void:
	if not _shared_lua_realms.has(key):
		return
	var pool: Dictionary = _shared_lua_realms[key]
	_shared_lua_realms.erase(key)
	var workspace_node: Node = pool.workspace.get_ref()
	if workspace_node != null and workspace_node.tree_exiting.is_connected(pool.on_exit):
		workspace_node.tree_exiting.disconnect(pool.on_exit)
	for runtime_id in _script_runtimes.keys():
		if _script_runtimes[runtime_id].get("shared_pool_key") == key:
			_dispose_script_runtime(runtime_id)
	for runtime_id in _retained_lua_states.keys():
		if _retained_lua_states[runtime_id].get("shared_pool_key") == key:
			_dispose_retained_lua_state(runtime_id)
	_stopped_lua_state_quarantine.append(pool.lua)


func _release_runtime_vm(runtime: Dictionary) -> void:
	var lua: Variant = runtime.get("lua")
	if lua == null:
		return
	if not str(runtime.get("shared_pool_key", "")).is_empty():
		var thread: Variant = runtime.get("coroutine")
		if thread != null:
			var connections: Variant = thread.get_meta("bobux_connections", null)
			if connections != null:
				connections.disconnect_all()
			thread.clear_host_context_slot("__bobux_realm_dispatch")
			thread.stop_context()
		return
	if lua.has_meta(RobloxEnumVmBoundary.OWNER_META):
		lua.get_meta(RobloxEnumVmBoundary.OWNER_META).disconnect_connections()
	if lua.has_meta("bobux_connections"):
		lua.get_meta("bobux_connections").disconnect_all()
	_stopped_lua_state_quarantine.append(lua)


func _dispose_script_runtime(runtime_id: int) -> void:
	_discard_runtime_close_hooks(runtime_id)
	_clear_function_callbacks(runtime_id)
	_task_runtime_ids.erase(runtime_id)
	_runtime_native_spans.erase(runtime_id)
	_runtime_resume_started_usec.erase(runtime_id)
	_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
	_runtime_budget_exceeded.erase(runtime_id)
	if not _script_runtimes.has(runtime_id):
		return
	var runtime: Dictionary = _script_runtimes[runtime_id]
	_script_runtimes.erase(runtime_id)
	_clear_script_runtime_marker(runtime.get("context"), runtime_id)
	# LuaCoroutine owns a Ref<LuaAPI>. Drop our duplicate LuaAPI reference first,
	# then the coroutine. Keep the state quarantined until removed scene nodes
	# have completed their deferred destruction and released every LuaCallable.
	_release_runtime_vm(runtime)
	runtime["lua"] = null
	runtime["coroutine"] = null
	runtime.clear()


func _dispose_retained_lua_state(runtime_id: Variant) -> void:
	_discard_runtime_close_hooks(int(runtime_id))
	_clear_function_callbacks(int(runtime_id))
	_task_runtime_ids.erase(runtime_id)
	_runtime_native_spans.erase(runtime_id)
	_runtime_resume_started_usec.erase(runtime_id)
	_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
	_runtime_budget_exceeded.erase(runtime_id)
	if not _retained_lua_states.has(runtime_id):
		return
	var retained: Dictionary = _retained_lua_states[runtime_id]
	_retained_lua_states.erase(runtime_id)
	_clear_script_runtime_marker(retained.get("context"), runtime_id)
	_release_runtime_vm(retained)
	retained["lua"] = null
	retained.clear()


func _clear_script_runtime_marker(context: Variant, runtime_id: Variant) -> void:
	if is_instance_valid(context) and context.has_meta("bobux_script_runtime_id") and context.get_meta("bobux_script_runtime_id") == runtime_id:
		context.remove_meta("bobux_script_runtime_id")


func release_stopped_script_states() -> void:
	# Call only after the stopped playtest tree has survived at least one
	# process frame. LuaCallable destructors require their lua_State to exist.
	for lua in _stopped_lua_state_quarantine:
		_release_stopped_lua_state(lua)
	_stopped_lua_state_quarantine.clear()
	for job in _stopped_state_cleanup_jobs:
		for lua in job.states: _release_stopped_lua_state(lua)
	_stopped_state_cleanup_jobs.clear()

func queue_stopped_state_cleanup(owner: Node) -> void:
	# Runtime callbacks retain native state pointers until their whole scene
	# and the gradually retired workspace are gone. Keep that lifetime barrier,
	# then reclaim states instead of retaining every visited place until exit.
	if _stopped_lua_state_quarantine.is_empty(): return
	_stopped_state_cleanup_jobs.append({"owner": weakref(owner), "states": _stopped_lua_state_quarantine.duplicate()})
	_stopped_lua_state_quarantine.clear()

func _release_stopped_lua_state(lua: Variant) -> void:
	if lua != null:
		if lua.has_meta("bobux_shared_lua_vm"):
			lua.clear_context_globals()
			lua.configure_gc(2, 0)
			lua.configure_gc(2, 0)
			return
		lua.do_string("local gc, globals = collectgarbage, _G; for key in pairs(globals) do globals[key] = nil end; gc('collect'); gc('collect')")

func _process_stopped_state_cleanup() -> void:
	if _stopped_state_cleanup_jobs.is_empty(): return
	var replication := get_node_or_null("/root/ImportedPlaceNetwork")
	if replication != null and not replication._retired.is_empty(): return
	var started := Time.get_ticks_usec()
	for job in _stopped_state_cleanup_jobs.duplicate():
		if job.owner.get_ref() != null: continue
		while not job.states.is_empty():
			_release_stopped_lua_state(job.states.pop_back())
			if Time.get_ticks_usec() - started >= 2000: return
		_stopped_state_cleanup_jobs.erase(job)


func set_scripts_paused(paused: bool) -> void:
	_scripts_paused = paused


func _runtime_context_alive(runtime: Dictionary) -> bool:
	var context := _live_node(runtime.get("context"))
	if context == null or context.is_queued_for_deletion():
		return false
	# A ModuleScript held by the realm cache can continue after Destroy
	# detaches it. Roblox lets the active require finish in this case.
	return context.is_inside_tree() or bool(runtime.get("module_entry", false))


func _process(delta: float) -> void:
	var perf_begin := Time.get_ticks_usec() if _perf_aggregate_enabled else 0
	_process_stopped_state_cleanup()
	_process_render_clone()
	var profile_start := Time.get_ticks_usec()
	if _perf_aggregate_enabled:
		_perf_latest.cleanup_clone_us = profile_start-perf_begin
		_perf_latest.tasks_us = 0
		_perf_latest.events_us = 0
		_perf_latest.resumes_us = 0
		_perf_latest.resumed = 0
	if _scripts_paused:
		return
	_process_pending_script_starts()
	_process_lua_tasks()
	var profile_tasks := Time.get_ticks_usec()
	RobloxPathfinding.poll()
	_ensure_run_service_events()
	# Each frame signal reaches every connection with this frame's arguments.
	# A shared deadline used to drop later callbacks and starve RenderStepped
	# whenever Heartbeat needed more than 1.5 ms. Scheduling budgets apply to
	# resumable tasks; they must not silently change signal delivery.
	if _profile_runtime_spans_enabled:
		_run_service_stepped.fire_profiled("Stepped", [Time.get_ticks_msec() / 1000.0, delta])
		_run_service_heartbeat.fire_profiled("Heartbeat", [delta])
		_run_bound_render_steps(delta)
		_run_service_render_stepped.fire_profiled("RenderStepped", [delta])
	else:
		_run_service_stepped.Fire(Time.get_ticks_msec() / 1000.0, delta)
		_run_service_heartbeat.Fire(delta)
		_run_bound_render_steps(delta)
		_run_service_render_stepped.Fire(delta)
	var now := Time.get_ticks_msec() / 1000.0
	var profile_events := Time.get_ticks_usec()
	if _perf_aggregate_enabled:
		_perf_latest.tasks_us = profile_tasks-profile_start
		_perf_latest.events_us = profile_events-profile_tasks
	var runtime_ids: Array = _script_runtimes.keys().duplicate()
	if runtime_ids.is_empty():
		_scheduler_cursor = 0
		return
	var frame_started_usec := Time.get_ticks_usec()
	var resumed := 0
	var inspected := 0
	var start_index := _scheduler_cursor % runtime_ids.size()
	while inspected < runtime_ids.size():
		var runtime_id_variant: Variant = runtime_ids[(start_index + inspected) % runtime_ids.size()]
		inspected += 1
		var runtime_id := int(runtime_id_variant)
		if not _script_runtimes.has(runtime_id):
			continue
		var runtime: Dictionary = _script_runtimes[runtime_id]
		if not _runtime_context_alive(runtime):
			_dispose_script_runtime(runtime_id)
			continue
		if _script_runtimes.has(runtime.get("waiting_module", 0)):
			continue
		if now + 0.0001 >= float(runtime.get("wake_at", 0.0)):
			_resume_script_runtime(runtime_id)
			resumed += 1
			var dedicated := DisplayServer.get_name() == "headless" and multiplayer.has_multiplayer_peer() and multiplayer.is_server()
			if resumed >= (16 if dedicated else SCRIPT_RESUME_BUDGET_PER_FRAME) or Time.get_ticks_usec() - frame_started_usec >= (6000 if dedicated else SCRIPT_RESUME_TIME_BUDGET_USEC):
				break
	_scheduler_cursor = (start_index + inspected) % maxi(runtime_ids.size(), 1)
	if _perf_aggregate_enabled:
		_perf_latest.resumes_us = Time.get_ticks_usec()-profile_events
		_perf_latest.resumed = resumed
	if _profile_runtime_spans_enabled and Time.get_ticks_usec() - profile_start > 20000:
		print("[runtime-span] tasks=", profile_tasks-profile_start, " events=", profile_events-profile_tasks, " resumes=",Time.get_ticks_usec()-profile_events)


func _queue_render_clone(branch: Node) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-batch-static"):
		return
	var branch_id := branch.get_instance_id()
	if branch_id not in _pending_render_clones:
		_pending_render_clones.append(branch_id)


func _process_render_clone() -> void:
	if _pending_render_clones.is_empty():
		return
	var branch := _live_node(instance_from_id(_pending_render_clones.pop_front()))
	if branch == null or not branch.is_inside_tree() or branch.is_queued_for_deletion():
		return
	var workspace := _workspace_for_script_context(branch) as Node3D
	if workspace == null or not workspace.is_ancestor_of(branch):
		return
	# Luau often assigns Parent and then pivots the model in the same resume.
	# Wait until the next frame so the batch captures the final world transforms.
	var batches := RobloxRenderBatches.build(workspace, false, branch)
	if _profile_runtime_spans_enabled:
		print("[runtime-render-batch] ", RobloxInstanceTree.name_of(branch), " ", batches)


func _process_lua_tasks() -> void:
	var runtime_ids := _task_runtime_ids.keys()
	if runtime_ids.is_empty():
		return
	var started_usec := Time.get_ticks_usec()
	var now := started_usec / 1000000.0
	var processed := 0
	var inspected := 0
	var start_index := _task_scheduler_cursor % runtime_ids.size()
	while inspected < runtime_ids.size() and processed < SCRIPT_RESUME_BUDGET_PER_FRAME:
		var runtime_id := int(runtime_ids[(start_index + inspected) % runtime_ids.size()])
		inspected += 1
		if float(_task_runtime_ids.get(runtime_id, INF)) > now:
			continue
		var runtime: Dictionary = _script_runtimes.get(runtime_id, _retained_lua_states.get(runtime_id, {}))
		var lua: Variant = runtime.get("lua")
		if lua == null or not _runtime_context_alive(runtime):
			_dispose_script_runtime(runtime_id)
			_dispose_retained_lua_state(runtime_id)
			continue
		processed += 1
		# Each resumed task owns its watchdog. Do not charge the dispatcher
		# for all tasks together: one timeout must not poison its siblings.
		_runtime_resume_started_usec.erase(runtime_id)
		_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
		_runtime_native_spans.erase(runtime_id)
		_runtime_budget_exceeded.erase(runtime_id)
		var task_context: Variant = runtime.get("coroutine") if not str(runtime.get("shared_pool_key", "")).is_empty() else lua
		var result: Variant = task_context.call_function("__bobux_step_tasks", [])
		_runtime_native_spans.erase(runtime_id)
		_runtime_resume_started_usec.erase(runtime_id)
		_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
		var error_message := _lua_error_message(result)
		if not error_message.is_empty():
			_report_task_error(runtime_id, error_message)
			_task_runtime_ids.erase(runtime_id)
		_runtime_budget_exceeded.erase(runtime_id)
		if Time.get_ticks_usec() - started_usec >= SCRIPT_RESUME_TIME_BUDGET_USEC:
			break
	_task_scheduler_cursor = (start_index + inspected) % runtime_ids.size()


func _report_task_error(runtime_id: int, message: String) -> void:
	var runtime: Dictionary = _script_runtimes.get(runtime_id, _retained_lua_states.get(runtime_id, {}))
	_runtime_failed_total += 1
	message = LuauSourceDiagnostics.diagnostic(message, runtime.get("source_location", {})).message
	_runtime_last_errors.append("%s task: %s" % [runtime.get("source_name", "Script"), message])
	_emit_script_message(_live_node(runtime.get("context")), message, MESSAGE_ERROR, runtime.get("is_server", false))
	if _runtime_last_errors.size() > 64:
		_runtime_last_errors.pop_front()
	push_warning("[LuaScriptEngine] Task failed: %s" % message)


var _native_profile: Dictionary = {}
func _profile_native_access(operation: String, property: StringName, started: int) -> void:
	var elapsed := Time.get_ticks_usec() - started
	var key := operation + ":" + str(property)
	var sample: Dictionary = _native_access_profile.get(key, {"calls": 0, "usec": 0, "max": 0})
	sample.calls += 1
	sample.usec += elapsed
	sample.max = maxi(sample.max, elapsed)
	_native_access_profile[key] = sample

func _exclude_native_work(start_usec: int) -> void:
	var end_usec := Time.get_ticks_usec()
	if _profile_native_enabled and end_usec - start_usec > 500:
		var stack := get_stack()
		var caller := str(stack[1].get("function", "?")) if stack.size() > 1 else "?"
		var sample: Dictionary = _native_profile.get(caller, {"calls": 0, "usec": 0, "max": 0})
		sample.calls += 1
		sample.usec += end_usec - start_usec
		sample.max = maxi(sample.max, end_usec - start_usec)
		_native_profile[caller] = sample
	for id in _runtime_resume_started_usec:
		var spans: Array = _runtime_native_spans.get(id, [])
		var added := end_usec - start_usec
		var union_start := start_usec
		while not spans.is_empty() and int(spans.back()[1]) >= start_usec:
			var previous: Array = spans.pop_back()
			added -= int(previous[1]) - maxi(int(previous[0]), start_usec)
			union_start = mini(union_start, int(previous[0]))
		spans.append([union_start, end_usec])
		_runtime_native_spans[id] = spans
		_runtime_resume_started_usec[id] = int(_runtime_resume_started_usec[id]) + maxi(0, added)


func _resume_script_runtime(runtime_id: int) -> Dictionary:
	if not _script_runtimes.has(runtime_id):
		return {"ok": false, "error": "Script runtime no longer exists."}
	var runtime: Dictionary = _script_runtimes[runtime_id]
	var coroutine = runtime.get("coroutine")
	if coroutine == null:
		_dispose_script_runtime(runtime_id)
		return {"ok": false, "error": "Script coroutine is missing."}
	_runtime_resume_started_usec[runtime_id] = Time.get_ticks_usec()
	if runtime.lua.has_method("get_vm_cpu_time_usec"):
		_runtime_resume_started_vm_cpu_usec[runtime_id] = int(runtime.lua.get_vm_cpu_time_usec())
	var wall_started_usec := Time.get_ticks_usec()
	runtime["resume_wall_usec"] = wall_started_usec
	_runtime_native_spans.erase(runtime_id)
	_runtime_budget_exceeded.erase(runtime_id)
	var result: Variant = coroutine.resume([])
	# A native callback can destroy its own script/ancestor; disposal clears
	# the dictionary. Only inspect retained runtime state after the lifetime check.
	if not _script_runtimes.has(runtime_id):
		return {"ok": true, "completed": true, "runtime_id": runtime_id}
	var wall_usec := Time.get_ticks_usec() - wall_started_usec
	var consumed_usec := maxi(0, Time.get_ticks_usec() - int(_runtime_resume_started_usec.get(runtime_id, Time.get_ticks_usec())))
	if _runtime_resume_started_vm_cpu_usec.has(runtime_id):
		consumed_usec = maxi(0, int(runtime.lua.get_vm_cpu_time_usec()) - int(_runtime_resume_started_vm_cpu_usec[runtime_id]))
	var preempted: bool = coroutine.has_method("was_preempted") and coroutine.was_preempted()
	if _profile_runtime_spans_enabled and wall_usec >= 100000:
		print("[runtime-script] realm=", runtime.get("realm", "runtime"), " name=", runtime.get("source_name", "Script"),
			" wall_usec=", wall_usec, " vm_usec=", consumed_usec, " preempted=", preempted)
	_runtime_native_spans.erase(runtime_id)
	_runtime_resume_started_usec.erase(runtime_id)
	_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
	var run_diagnostic := LuauSourceDiagnostics.diagnostic(_lua_error_message(result), runtime.get("source_location", {}))
	var error_message: String = run_diagnostic.message
	if _runtime_budget_exceeded.has(runtime_id):
		var limit := int(_runtime_budget_exceeded[runtime_id])
		if limit <= 1: limit = SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC
		error_message = "Script exceeded the %.1f ms execution budget without yielding.\n%s" % [float(limit) / 1000.0, error_message]
		_runtime_budget_exceeded.erase(runtime_id)
	if not error_message.is_empty():
		# A script can connect callbacks before its first later error. Keep the
		# owning Lua state alive until Stop so those callbacks never point at a
		# closed lua_State.
		var failed_context := _live_node(runtime.get("context"))
		var failed_name := str(runtime.get("source_name", "Script"))
		var failed_on_server := bool(runtime.get("is_server", false))
		_retain_stopped_runtime(runtime_id, runtime)
		_runtime_failed_total += 1
		_runtime_last_errors.append("%s: %s" % [failed_name, error_message])
		_emit_script_message(failed_context, error_message, MESSAGE_ERROR, failed_on_server)
		if _runtime_last_errors.size() > 64:
			_runtime_last_errors.pop_front()
		push_warning("[LuaScriptEngine] %s: %s" % [failed_name, error_message])
		return {"ok": false, "error": "[LUA ERROR] %s" % error_message, "line": run_diagnostic.line, "runtime_id": runtime_id}
	if preempted:
		runtime["unyielded_usec"] = int(runtime.get("unyielded_usec", 0)) + consumed_usec
		runtime["wake_at"] = 0.0
		return {"ok": true, "completed": false, "runtime_id": runtime_id, "preempted": true}
	runtime["unyielded_usec"] = 0
	if bool(coroutine.is_done()):
		_script_runtimes.erase(runtime_id)
		_runtime_completed_total += 1
		if bool(runtime.get("retain", true)):
			_retained_lua_states[runtime_id] = {
				"lua": runtime.get("lua"),
				"coroutine": runtime.get("coroutine"),
				"context": runtime.get("context"),
				"source_name": runtime.get("source_name", "Script"),
				"source_location": runtime.get("source_location", {}),
				"realm": runtime.get("realm", "runtime"),
				"is_server": runtime.get("is_server", false),
				"enum_profile": runtime.get("enum_profile", RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS),
				"shared_pool_key": runtime.get("shared_pool_key", ""),
				"module_entry": runtime.get("module_entry", false),
			}
		return {"ok": true, "completed": true, "runtime_id": runtime_id, "result": result}
	var delay_seconds := 0.03
	runtime.erase("waiting_module")
	if result is Array and not (result as Array).is_empty():
		var yielded: Variant = (result as Array)[0]
		if yielded is float or yielded is int:
			delay_seconds = maxf(float(yielded), 0.0)
		if result.size() == 3 and result[1] is String and result[1] == "bobux_require" and (result[2] is int or result[2] is float):
			var module_id := int(result[2])
			var module: Dictionary = _script_runtimes.get(module_id, {})
			if module_id > 0 and module_id != runtime_id and (module.is_empty() or (
				module.get("module_entry", false) and module.get("shared_pool_key") == runtime.get("shared_pool_key"))):
				runtime["waiting_module"] = module_id
	# A private module CPU slice is not an authored suspension. An ordinary
	# wait (including PlayerAdded:Wait in the module) still releases startup.
	if not runtime.has("waiting_module") and not runtime.get("pending_local_require", false):
		runtime["entry_yielded"] = true
	runtime.erase("pending_local_require")
	runtime["wake_at"] = Time.get_ticks_msec() / 1000.0 + delay_seconds
	_script_runtimes[runtime_id] = runtime
	return {"ok": true, "completed": false, "runtime_id": runtime_id, "delay": delay_seconds}


func _retain_stopped_runtime(runtime_id: int, runtime: Dictionary) -> void:
	_runtime_native_spans.erase(runtime_id)
	_runtime_resume_started_usec.erase(runtime_id)
	_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
	_runtime_budget_exceeded.erase(runtime_id)
	_script_runtimes.erase(runtime_id)
	var lua: Variant = runtime.get("lua")
	if lua != null:
		_retained_lua_states[runtime_id] = {
			"lua": lua,
			"coroutine": runtime.get("coroutine"),
			"context": runtime.get("context"),
			"source_name": runtime.get("source_name", "Script"),
			"source_location": runtime.get("source_location", {}),
			"realm": runtime.get("realm", "runtime"),
			"is_server": runtime.get("is_server", false),
			"enum_profile": runtime.get("enum_profile", RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS),
			"shared_pool_key": runtime.get("shared_pool_key", ""),
			"module_entry": runtime.get("module_entry", false),
		}
	runtime["lua"] = null
	runtime["coroutine"] = null
	runtime.clear()


func _configure_instruction_hook(coroutine: Variant, runtime_id: int) -> void:
	if coroutine != null and coroutine.has_method("set_hook"):
		coroutine.set_hook(
			Callable(self, "_on_script_instruction_hook").bind(runtime_id),
			LUA_HOOK_MASK_COUNT,
			SCRIPT_INSTRUCTION_HOOK_INTERVAL
		)


func _on_script_instruction_hook(_lua_api: Variant, _event: Variant, _line: Variant, runtime_id: int) -> Variant:
	if not _runtime_resume_started_usec.has(runtime_id):
		return null
	var elapsed_usec := Time.get_ticks_usec() - int(_runtime_resume_started_usec[runtime_id])
	if elapsed_usec <= SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC:
		return null
	_runtime_budget_exceeded[runtime_id] = true
	# AABB is intentionally unsupported by this Lua extension. Returning it
	# makes the hook raise a protected Lua error and unwinds the runaway resume.
	return AABB(Vector3.ZERO, Vector3.ONE)


func reset_runtime_diagnostics() -> void:
	_runtime_started_total = 0
	_runtime_completed_total = 0
	_runtime_failed_total = 0
	_runtime_last_errors.clear()
	_script_scope_profile.clear()


func get_perf_aggregate() -> Dictionary:
	return _perf_latest.duplicate() if _perf_aggregate_enabled else {}


func get_runtime_diagnostics() -> Dictionary:
	var diagnostics := {
		"started": _runtime_started_total,
		"completed": _runtime_completed_total,
		"failed": _runtime_failed_total,
		"active": _script_runtimes.size(),
		"pending": _pending_script_starts.size(),
		"retained": _retained_lua_states.size(),
		"quarantined": _stopped_lua_state_quarantine.size(),
		"last_errors": _runtime_last_errors.duplicate(),
	}
	if _profile_runtime_spans_enabled:
		var scopes: Array = _script_scope_profile.values().duplicate(true)
		scopes.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
			return int(first.total_usec) > int(second.total_usec))
		diagnostics["script_scopes"] = scopes
	return diagnostics


func _record_script_scope(label: Variant, seconds: float, source: String) -> void:
	if not label is String:
		return
	var key := [source, label]
	var sample: Dictionary = _script_scope_profile.get(key, {})
	if sample.is_empty():
		if _script_scope_profile.size() >= MAX_SCRIPT_PROFILE_LABELS:
			return
		sample = {"source": source, "label": label, "calls": 0, "total_usec": 0, "max_usec": 0}
		_script_scope_profile[key] = sample
	var elapsed := maxi(0, roundi(seconds * 1000000.0))
	sample.calls += 1
	sample.total_usec += elapsed
	sample.max_usec = maxi(sample.max_usec, elapsed)


func count_pending_script_startup(runtime_ids: Dictionary, include_first_run: bool = true) -> int:
	if runtime_ids.is_empty():
		return 0
	var pending_count := 0
	for pending in _pending_script_starts:
		if runtime_ids.has(pending.id):
			pending_count += 1
	if include_first_run:
		for runtime_id in runtime_ids:
			if _script_runtimes.has(runtime_id) and not _entry_has_yielded(runtime_id):
				pending_count += 1
	return pending_count


func _entry_has_yielded(runtime_id: int) -> bool:
	# A scheduler break and a require blocked on a preempted module are
	# invisible to Luau. Wait for the first authored suspension or completion.
	for ignored in _script_runtimes.size():
		var runtime: Dictionary = _script_runtimes.get(runtime_id, {})
		if runtime.get("entry_yielded", false):
			return true
		runtime_id = int(runtime.get("waiting_module", 0))
		if runtime_id == 0:
			break
	return false


func prioritize_pending_script_starts(runtime_ids: Dictionary) -> void:
	if runtime_ids.is_empty() or _pending_script_starts.is_empty():
		return
	var ready_first: Array[Dictionary] = []
	var background: Array[Dictionary] = []
	for pending in _pending_script_starts:
		if runtime_ids.has(pending.id):
			ready_first.append(pending)
		else:
			background.append(pending)
	ready_first.append_array(background)
	_pending_script_starts = ready_first


func _process_pending_script_starts() -> void:
	_collect_prepared_source()
	var compiled := 0
	var compile_started_usec := Time.get_ticks_usec()
	while not _pending_script_starts.is_empty():
		var pending: Dictionary = _pending_script_starts.front()
		var context := _live_node(pending.get("context"))
		if context == null or context.is_queued_for_deletion() or not context.is_inside_tree():
			_pending_script_starts.pop_front()
			continue
		var source := str(pending.get("source", ""))
		var native_runtime: bool = _lua != null and _lua.has_method("get_runtime_name")
		var source_key := str(pending.source_key)
		if not _prepared_source_cache.has(source_key):
			if _source_preparation_thread == null:
				_start_source_preparation(native_runtime)
			if not _prepared_source_cache.has(source_key): break
		_pending_script_starts.pop_front()
		var prepared_options: Dictionary = (pending.get("options", {}) as Dictionary).duplicate()
		prepared_options["_prepared_body"] = _prepared_source_cache[source_key]
		var result := start_script(
			source,
			context,
			prepared_options
		)
		if not bool(result.get("ok", false)) and not result.has("runtime_id"):
			_runtime_failed_total += 1
			var is_server := bool(prepared_options.get("is_server", prepared_options.get("realm", "") in ["server", "studio"]))
			_emit_script_message(context, str(result.get("error", "Script compilation failed")), MESSAGE_ERROR, is_server)
			_runtime_last_errors.append("%s: %s" % [
				str((pending.get("options", {}) as Dictionary).get("source_name", context.name)),
				str(result.get("error", "Script compilation failed")),
			])
		compiled += 1
		if compiled >= SCRIPT_COMPILE_BUDGET_PER_FRAME or Time.get_ticks_usec() - compile_started_usec >= SCRIPT_COMPILE_TIME_BUDGET_USEC:
			break

func _start_source_preparation(native_runtime: bool) -> void:
	# Prepare several independent bodies per worker. VM creation and initial
	# execution continue in queue order on the main thread.
	var sources := {}
	var batch_bytes := 0
	for index in mini(SCRIPT_SOURCE_LOOKAHEAD, _pending_script_starts.size()):
		var pending := _pending_script_starts[index]
		var key := str(pending.source_key)
		if _prepared_source_cache.has(key) or sources.has(key): continue
		var size := int(pending.source_bytes)
		if not sources.is_empty() and batch_bytes + size > SCRIPT_SOURCE_BATCH_BYTES: break
		sources[key] = pending.source
		batch_bytes += size
	_source_preparation_thread = Thread.new()
	var status := _source_preparation_thread.start(_prepare_lua_source_batch.bind(sources, native_runtime))
	if status != OK:
		_source_preparation_thread = null
		var first: Dictionary = _pending_script_starts.front()
		_cache_prepared_source(first.source_key, _prepare_lua_body_for_runtime(first.source, native_runtime))

func _prepare_lua_source_batch(sources: Dictionary, native_runtime: bool) -> Dictionary:
	var prepared := {}
	for key in sources:
		prepared[key] = _prepare_lua_body_for_runtime(sources[key], native_runtime)
	return prepared

func _cache_prepared_source(key: String, body: String) -> void:
	var size := body.to_utf8_buffer().size()
	if _prepared_source_cache_bytes + size > PREPARED_SOURCE_CACHE_LIMIT_BYTES:
		_prepared_source_cache.clear()
		_prepared_source_cache_bytes = 0
	_prepared_source_cache[key] = body
	_prepared_source_cache_bytes += size

func _collect_prepared_source() -> void:
	if _source_preparation_thread != null and not _source_preparation_thread.is_alive():
		var prepared: Dictionary = _source_preparation_thread.wait_to_finish()
		# If the cache must evict, retain the bodies at the head of the queue.
		var keys := prepared.keys()
		keys.reverse()
		for key in keys:
			_cache_prepared_source(key, prepared[key])
		_source_preparation_thread = null

func _finish_source_preparation() -> void:
	if _source_preparation_thread != null:
		_source_preparation_thread.wait_to_finish()
		_source_preparation_thread = null


func _clear_all_runtime_event_connections(root: Node) -> void:
	if root != null and is_instance_valid(root):
		_clear_runtime_event_connections_recursive(root)
	for event_variant in [_run_service_heartbeat, _run_service_stepped, _run_service_render_stepped]:
		if event_variant is BobuxEvent:
			(event_variant as BobuxEvent).Disconnect()


func _clear_runtime_event_connections_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.has_meta("bobux_script_runtime_id"):
		node.remove_meta("bobux_script_runtime_id")
	if node.has_meta(RobloxUserInputState.LAST) or node.has_meta(RobloxUserInputState.SLOTS) or node.has_meta(RobloxUserInputState.KEYS):
		RobloxUserInputState.clear(node)
	if node.has_meta(RobloxBubbleChat.META):
		node.remove_meta(RobloxBubbleChat.META)
	for bridge in node.get_meta("_bobux_signal_callbacks", []):
		if node.is_connected(bridge.signal, bridge.callback):
			node.disconnect(bridge.signal, bridge.callback)
	if node.has_meta("_bobux_signal_callbacks"):
		node.remove_meta("_bobux_signal_callbacks")
	if node.has_meta("_bobux_event_registry"):
		var registry: Variant = node.get_meta("_bobux_event_registry")
		if registry is Dictionary:
			for event_variant in (registry as Dictionary).values():
				if event_variant is BobuxEvent:
					(event_variant as BobuxEvent).Disconnect()
		node.remove_meta("_bobux_event_registry")
		node.remove_meta("_bobux_signal_bridge")
	_clear_runtime_callable_metadata(node)
	for child in node.get_children():
		_clear_runtime_event_connections_recursive(child)


func _record_function_callback(item:Variant,key:String,runtime_id:int)->void:
	if not item is BobuxInstance or not is_instance_valid(item.node):return
	var owners:Dictionary=item.node.get_meta("_bobux_function_owners",{})
	if owners.get(key)==runtime_id:return
	owners[key]=runtime_id
	item.node.set_meta("_bobux_function_owners",owners)
	if not _function_callback_targets.has(runtime_id):_function_callback_targets[runtime_id]=[]
	_function_callback_targets[runtime_id].append({"target":weakref(item.node),"key":key})

func _clear_function_callbacks(runtime_id:int)->void:
	var actions: RefCounted = _context_action_owners.get(runtime_id)
	if actions != null:
		_context_action_owners.erase(runtime_id)
		actions.remove_owner(runtime_id)
	for index in range(_bound_render_steps.size() - 1, -1, -1):
		if _bound_render_steps[index].owner == runtime_id:
			_bound_render_steps[index].active = false
			_bound_render_steps.remove_at(index)
	for entry in _function_callback_targets.get(runtime_id,[]):
		var target:Variant=entry.target.get_ref()
		if not is_instance_valid(target):continue
		var owners:Dictionary=target.get_meta("_bobux_function_owners",{})
		if owners.get(entry.key)!=runtime_id:continue
		if target.has_meta(entry.key):target.remove_meta(entry.key)
		owners.erase(entry.key)
		if owners.is_empty():target.remove_meta("_bobux_function_owners")
		else:target.set_meta("_bobux_function_owners",owners)
	_function_callback_targets.erase(runtime_id)

func _clear_runtime_callable_metadata(node: Node) -> void:
	# Roblox permits assigning Lua functions to Instance properties such as
	# RemoteFunction.OnServerInvoke. The bridge stores unknown properties in
	# metadata, so those LuaCallable values must be released while their
	# lua_State is still alive.
	for meta_name_variant in node.get_meta_list():
		var meta_name := StringName(meta_name_variant)
		if meta_name in [&"_bobux_event_registry", &"_bobux_signal_bridge"]:
			continue
		var value: Variant = node.get_meta(meta_name)
		if not _variant_contains_runtime_callable(value):
			continue
		if value is Callable:
			node.remove_meta(meta_name)
		else:
			node.set_meta(meta_name, _without_runtime_callables(value))


func _variant_contains_runtime_callable(value: Variant, depth: int = 0) -> bool:
	if depth > 8:
		return false
	if value is Callable:
		return true
	if value is Array:
		for child_value in value as Array:
			if _variant_contains_runtime_callable(child_value, depth + 1):
				return true
	elif value is Dictionary:
		for child_value in (value as Dictionary).values():
			if _variant_contains_runtime_callable(child_value, depth + 1):
				return true
	return false


func _without_runtime_callables(value: Variant, depth: int = 0) -> Variant:
	if depth > 8 or value is Callable:
		return null
	if value is Array:
		var clean_array: Array = []
		for child_value in value as Array:
			if not _variant_contains_runtime_callable(child_value, depth + 1):
				clean_array.append(child_value)
			elif not (child_value is Callable):
				clean_array.append(_without_runtime_callables(child_value, depth + 1))
		return clean_array
	if value is Dictionary:
		var clean_dictionary: Dictionary = {}
		for key_variant in (value as Dictionary).keys():
			var child_value: Variant = (value as Dictionary)[key_variant]
			if child_value is Callable:
				continue
			clean_dictionary[key_variant] = _without_runtime_callables(child_value, depth + 1) if _variant_contains_runtime_callable(child_value, depth + 1) else child_value
		return clean_dictionary
	return value


func _owned_lua_bindings(value: Variant) -> Variant:
	# LuaAPI's mt_Callable lacks a userdata finalizer in the shipped extension.
	# LuaCallableExtra has one and releases captured proxies when a VM closes.
	if value is Callable and ClassDB.class_exists("LuaCallableExtra"):
		var wrapper: Variant = ClassDB.instantiate("LuaCallableExtra")
		wrapper.set_info(value, 0, false, false)
		return wrapper
	if value is Dictionary:
		var result := {}
		for key in value:
			result[key] = _owned_lua_bindings(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_owned_lua_bindings(item))
		return result
	return value

func _push_lua_binding(target: Object, name: String, value: Variant) -> void:
	target.call("push_variant", name, _owned_lua_bindings(value))


func _context_action_operation(operation: String, action: String, payload: Dictionary, scope: WeakRef, runtime_id: int, is_server: bool, registry: RefCounted) -> Variant:
	if is_server:
		return {"error": "ContextActionService is available only on the client"}
	var world: Node = scope.get_ref()
	if not is_instance_valid(world) or world.is_queued_for_deletion():
		return {"error": "The client world has closed"}
	var actions: RefCounted = world.get_meta(RobloxContextActions.META, null) if world.has_meta(RobloxContextActions.META) else null
	if operation == "bind":
		if actions == null:
			actions = RobloxContextActions.new(world, self)
			world.set_meta(RobloxContextActions.META, actions)
		var failure: String = actions.bind(action, payload.callback, payload.touch, int(payload.priority), payload.inputs, runtime_id, registry)
		if not failure.is_empty():
			return {"error": failure}
		_context_action_owners[runtime_id] = actions
		return null
	match operation:
		"GetBoundActionInfo": return actions.action_info(action) if actions != null else {}
		"GetAllBoundActionInfo": return actions.all_action_info() if actions != null else {}
		"GetButton": return actions.get_button(action) if actions != null else null
		"UnbindAction":
			if actions != null: actions.unbind(action)
		"UnbindAllActions":
			if actions != null: actions.unbind_all()
		"SetTitle", "SetImage", "SetPosition":
			if actions != null: actions.set_button_value(action, operation.substr(3), payload.get("value"))
	return null


func _modify_render_step(name_: Variant, binding: Dictionary, workspace_id: int, is_server: bool) -> Variant:
	var policy = preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
	if is_server: return policy.error_value("RunService render bindings are available only on the client")
	if not name_ is String: return policy.error_value("Expected a render binding name")
	if not binding.is_empty():
		var priority: Variant = binding.priority
		if not (priority is int or priority is float) or not is_finite(float(priority)) or not binding.callback is Callable:
			return policy.error_value("BindToRenderStep expects a numeric priority and a callback")
	for index in range(_bound_render_steps.size() - 1, -1, -1):
		var previous: Dictionary = _bound_render_steps[index]
		if previous.workspace == workspace_id and previous.name == name_:
			previous.active = false
			_bound_render_steps.remove_at(index)
			break
	if not binding.is_empty():
		binding.merge({"workspace": workspace_id, "name": name_, "active": true})
		var index := _bound_render_steps.size()
		while index > 0 and _bound_render_steps[index - 1].priority > binding.priority:
			index -= 1
		_bound_render_steps.insert(index, binding)
	return null


func _run_bound_render_steps(delta: float) -> void:
	if _bound_render_steps.is_empty(): return
	for binding in _bound_render_steps.duplicate():
		if not binding.active: continue
		var id: int = binding.owner
		var runtime: Dictionary = _script_runtimes.get(id, _retained_lua_states.get(id, {}))
		if runtime.is_empty() or not _runtime_context_alive(runtime): continue
		var owner: Object = runtime.get("lua")
		_runtime_resume_started_usec[id] = Time.get_ticks_usec()
		if is_instance_valid(owner) and owner.has_method("get_vm_cpu_time_usec"):
			_runtime_resume_started_vm_cpu_usec[id] = owner.get_vm_cpu_time_usec()
		var callback: Callable = binding.callback
		var result: Variant = callback.call(delta)
		var error_message := _lua_error_message(result)
		_runtime_resume_started_usec.erase(id)
		_runtime_resume_started_vm_cpu_usec.erase(id)
		_runtime_native_spans.erase(id)
		_runtime_budget_exceeded.erase(id)
		if not error_message.is_empty(): _report_task_error(id, error_message)


func _create_roblox_tween(arg1: Variant, arg2: Variant = null, arg3: Variant = null, arg4: Variant = null) -> BobuxTween:
	var item: Variant = arg2 if arg4 != null else arg1
	var info: Variant = arg3 if arg4 != null else arg2
	var goals: Variant = arg4 if arg4 != null else arg3
	if not item is BobuxInstance or not goals is Dictionary:
		return null
	var tween := BobuxTween.new()
	tween.engine = self
	tween.target = item
	tween.info = info if info is Dictionary else {}
	tween.goals = goals.duplicate()
	return tween


func _tween_get_value(_receiver: Variant, alpha: Variant = null, style: Variant = null, direction: Variant = null) -> Variant:
	if not (alpha is float or alpha is int):
		return RobloxAttributePolicy.error_value("TweenService:GetValue expects a number for alpha")
	var style_value: Variant = RobloxAnimationClip.enum_value("EasingStyle", style)
	var direction_value: Variant = RobloxAnimationClip.enum_value("EasingDirection", direction)
	if style_value == null or direction_value == null:
		return RobloxAttributePolicy.error_value("TweenService:GetValue expects an EasingStyle and an EasingDirection")
	if int(style_value) > RobloxTweenEasing.Style.CUBIC:
		return RobloxAttributePolicy.error_value("TweenService:GetValue does not support Enum.EasingStyle.Spring or Enum.EasingStyle.Bezier")
	return RobloxTweenEasing.sample(float(alpha), int(style_value), int(direction_value))

func register_persistence_world(workspace: Node, experience_id: String, config: Dictionary = {}) -> void:
	# Trusted host entrypoint; never exported through an Instance wrapper.
	var id := workspace.get_instance_id()
	if _persistence_worlds.has(id):
		var previous: Node = _persistence_worlds[id]
		if is_instance_valid(previous): previous.queue_free()
		_persistence_worlds.erase(id)
	var resolved := config if not config.is_empty() else {
		"url": OS.get_environment("BOBUX_GAME_DATA_URL"),
		"server_id": OS.get_environment("BOBUX_GAME_DATA_SERVER_ID"),
		"credential": OS.get_environment("BOBUX_GAME_DATA_SERVER_CREDENTIAL")
	}
	if str(resolved.get("url", "")).is_empty(): return
	var broker := preload("res://addons/roblox_runtime/persistence/game_data_client.gd").new()
	broker.name = "GamePersistence"
	broker.set_meta("bobux_runtime_generated", true)
	broker.configure(resolved, experience_id)
	add_child(broker)
	_persistence_worlds[id] = broker
	workspace.tree_exiting.connect(func():
		if _persistence_worlds.get(id) == broker:
			_persistence_worlds.erase(id)
		if is_instance_valid(broker): broker.queue_free()
	, CONNECT_ONE_SHOT)

static func _catalog_is_a(_receiver: Variant, requested_class: String, actual_class: String) -> bool:
	return RobloxClassCatalog.derives_from(actual_class, requested_class)

func _runtime_directory_request(requests: Dictionary, ticket: int, operation: String, args: Array, scope: WeakRef, is_server: bool, is_studio: bool) -> void:
	var result: Dictionary
	if operation == "teleport":
		result = await _request_published_teleport(scope, args, is_server, is_studio)
	elif operation == "preview_groups":
		await _prepare_preview_groups(scope, args[0])
		result = {}
	else:
		result = await _request_group_service(operation, args)
	result["done"] = true
	requests[ticket] = result

func _collision_group_call(workspace_ref: WeakRef, is_server: bool, receiver: Variant,
		operation: String, first: Variant, second: Variant, third: Variant) -> Variant:
	if not receiver is BobuxInstance or not is_instance_valid(receiver.node):
		return RobloxAttributePolicy.error_value("Collision group method requires a WorldRoot or PhysicsService")
	var world: Node = receiver.node
	if world.get_meta("roblox_class", "") == "PhysicsService":
		world = workspace_ref.get_ref()
	var groups := RobloxCollisionGroups.for_world(world)
	if groups == null: return RobloxAttributePolicy.error_value("No WorldRoot for collision groups")
	var was_restricted: bool = groups.restricted
	if RobloxCollisionGroups.WRITES.has(operation) and not is_server:
		return RobloxAttributePolicy.error_value("This API can only be used on the server!")
	match operation:
		"GetMaxCollisionGroups": return RobloxCollisionGroups.LIMIT
		"GetRegisteredCollisionGroups", "GetCollisionGroups": return groups.rows(operation == "GetCollisionGroups")
		"GetCollisionGroupName":
			if not (first is int or first is float) or not is_finite(float(first)):
				return RobloxAttributePolicy.error_value("Expected a collision group ID")
			return groups.name_for_id(int(first))
		"SetPartCollisionGroup":
			if not first is BobuxInstance or not first.IsA("BasePart") or not first.SetProperty("CollisionGroup", second):
				return RobloxAttributePolicy.error_value("SetPartCollisionGroup expects a BasePart and group name")
			return null
	if not first is String:
		return RobloxAttributePolicy.error_value("Expected a collision group name")
	var id: int = groups.id_for_name(first)
	match operation:
		"IsCollisionGroupRegistered": return id >= 0
		"GetCollisionGroupId": return id if id >= 0 else RobloxAttributePolicy.error_value("Collision group not found.")
		"CollisionGroupContainsPart":
			if not second is BobuxInstance or not second.IsA("BasePart"):
				return RobloxAttributePolicy.error_value("Expected a BasePart")
			return id >= 0 and id == second.GetProperty("CollisionGroupId")
		"CollisionGroupsAreCollidable":
			if not second is String: return RobloxAttributePolicy.error_value("Expected a collision group name")
			return groups.collidable(first, second)
		"RegisterCollisionGroup", "CreateCollisionGroup":
			var error := RobloxCollisionGroups.name_error(first)
			if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
			if id >= 0:
				if operation == "CreateCollisionGroup": return RobloxAttributePolicy.error_value("Could not register collision group, the name already exists.")
				return null
			id = groups.register_group(first)
			if id < 0: return RobloxAttributePolicy.error_value("Maximum number of collision groups reached")
		"UnregisterCollisionGroup", "RemoveCollisionGroup":
			if id == 0: return RobloxAttributePolicy.error_value("Can not use/change the Default collision group.")
			if id < 0: return null
			groups.remove_group(first)
		"RenameCollisionGroup":
			var error := RobloxCollisionGroups.name_error(first)
			if error.is_empty(): error = RobloxCollisionGroups.name_error(second)
			if not error.is_empty(): return RobloxAttributePolicy.error_value(error)
			if id < 0 or first == second: return null
			if groups.id_for_name(second) >= 0: return RobloxAttributePolicy.error_value("Could not rename collision group, the name already exists.")
			groups.rename_group(first, second)
		"CollisionGroupSetCollidable":
			if not second is String or id < 0 or groups.id_for_name(second) < 0:
				return RobloxAttributePolicy.error_value("Both collision groups must be registered.")
			if not third is bool: return RobloxAttributePolicy.error_value("Expected a boolean collision setting")
			if groups.collidable(first, second) == third: return null
			groups.set_collidable(first, second, third)
		_: return RobloxAttributePolicy.error_value("Unknown collision group method")
	groups.save(world)
	if world.get_meta("roblox_class", "") == "Workspace" and (was_restricted or groups.restricted):
		RobloxCollisionGroups.refresh_world(world.get_instance_id())
	ImportedPlaceNetwork.mark_changed(world, String(RobloxCollisionGroups.DATA))
	return id if operation == "CreateCollisionGroup" else null


func _request_group_service(operation: String, args: Array) -> Dictionary:
	if not CloudAPI.is_configured(): return {"error": "The Bobux group directory is unavailable."}
	var user := str(args[0])
	var endpoint := ""
	match operation:
		"group_info": endpoint = "groups/%d" % int(args[0])
		"user_groups", "group_roles": endpoint = "users/" + user.uri_encode() + "/groups"
		_: return {"error": "Unknown group request."}
	var response := await CloudAPI.fetch_runtime_group(endpoint)
	if not bool(response.get("ok", false)): return {"error": str(response.get("error", "Bobux group lookup failed."))}
	if operation != "group_roles": return {"value": response.get("data")}
	var found: Array = []
	for entry in response.get("data", []):
		if int(entry.Id) == int(args[1]):
			found.append({"Rank": int(entry.Rank), "Name": str(entry.Role)})
			break
	return {"value": {"IsMember": not found.is_empty(), "Roles": found}}

func _preview_group_account(scope: WeakRef, player: Variant) -> String:
	var workspace: Node = scope.get_ref()
	if not is_instance_valid(workspace) or not str(workspace.get_meta("bobux_network_role", "")).is_empty(): return ""
	if not player is BobuxInstance or not is_instance_valid(player.node) or not bool(player.node.get_meta("bobux_runtime_generated", false)): return ""
	var model := _find_roblox_data_model_for_workspace(get_tree().root, workspace)
	if not is_instance_valid(model) or player.node.get_parent() != model.get_service("Players"): return ""
	return CloudAPI.get_current_user_id() if CloudAPI.has_authenticated_session() else ""

func _preview_group_pending(scope: WeakRef, player: Variant) -> bool:
	if not player is BobuxInstance or not is_instance_valid(player.node): return false
	var account := _preview_group_account(scope, player)
	var request: Dictionary = player.node.get_meta(PREVIEW_GROUP_META, {})
	if account.is_empty():
		if not request.is_empty():
			player.node.remove_meta(PREVIEW_GROUP_META)
			player.node.remove_meta(RobloxRoomTicket.MEMBERSHIP_META)
		return false
	return request.get("user") != account or not bool(request.get("done", false))

func _prepare_preview_groups(scope: WeakRef, player: Variant) -> void:
	var account := _preview_group_account(scope, player)
	if account.is_empty(): return
	var request: Dictionary = player.node.get_meta(PREVIEW_GROUP_META, {})
	if request.get("user") == account:
		while not bool(request.get("done", false)) and _preview_group_account(scope, player) == account:
			await get_tree().process_frame
		return
	request = {"user": account, "done": false}
	player.node.set_meta(PREVIEW_GROUP_META, request)
	player.node.set_meta(RobloxRoomTicket.MEMBERSHIP_META, {})
	var result := await CloudAPI.fetch_runtime_group("users/" + account.uri_encode() + "/groups")
	if _preview_group_account(scope, player) == account and is_same(player.node.get_meta(PREVIEW_GROUP_META, {}), request):
		var groups := {}
		if bool(result.get("ok", false)):
			for membership in result.get("data", []):
				groups[int(membership.Id)] = [int(membership.Rank), str(membership.Role)]
		player.node.set_meta(RobloxRoomTicket.MEMBERSHIP_META, groups)
	request.done = true

func _request_published_teleport(scope: WeakRef, args: Array, is_server: bool, is_studio: bool) -> Dictionary:
	var workspace: Node = scope.get_ref()
	if not is_server or is_studio or not is_instance_valid(workspace) or workspace.get_meta("bobux_network_role", "") != "server":
		return {"error": "TeleportAsync requires a server script in a live published Bobux place."}
	var source_room := str(workspace.get_meta("room_id", ""))
	var players_service := _find_existing_roblox_service(get_tree().root, "Players", workspace)
	var peers: Array[int] = []
	var players := {}
	for wrapper in args[1]:
		if not wrapper is BobuxInstance or not is_instance_valid(wrapper.node) or wrapper.node.get_meta("roblox_class", "") != "Player":
			return {"error": "TeleportAsync expects an array of live Player instances."}
		var peer: int = int(wrapper.node.get_meta("bobux_peer_id", 0))
		if int(wrapper.node.get_meta("bobux_workspace_instance_id", 0)) != workspace.get_instance_id() or peer <= 1 or players.has(peer):
			return {"error": "TeleportAsync expects distinct players from this place."}
		if not is_instance_valid(players_service) or players_service.get_node_or_null("Peer_%d" % peer) != wrapper.node:
			return {"error": "TeleportAsync expects players registered by the room server."}
		players[peer] = weakref(wrapper.node)
		peers.append(peer)
	if peers.is_empty() or peers.size() > NetworkManager.MAX_CLIENTS: return {"error": "Invalid number of players to teleport."}
	var raw_options: Variant = args[2] if args.size() > 2 else null
	var settings := {}
	var payload: Variant = null
	if raw_options != null:
		if not raw_options is BobuxInstance or not is_instance_valid(raw_options.node) or raw_options.node.get_meta("roblox_class", "") != "TeleportOptions":
			return {"error": "TeleportAsync expects TeleportOptions as its third argument."}
		for property in ["ServerInstanceId", "ReservedServerAccessCode", "ShouldReserveServer", "ReservedServerId", "VipServerId", "ForcePublicServer"]:
			settings[property] = raw_options._get(property)
		payload = raw_options._get_teleport_data()
	if (bool(settings.get("ShouldReserveServer", false)) or not str(settings.get("ReservedServerAccessCode", "")).is_empty()
			or not str(settings.get("ReservedServerId", "")).is_empty() or not str(settings.get("VipServerId", "")).is_empty()):
		return {"error": "This Bobux server supports public destinations. Reserved and VIP servers are unavailable."}
	if not _valid_teleport_payload(payload, 0, [1024]) or JSON.stringify(payload).to_utf8_buffer().size() > RobloxRoomTicket.MAX_DATA_BYTES:
		return {"error": "TeleportData must be a JSON-compatible value of at most 4096 bytes."}
	var notify := _emit_teleport_failure.bind(scope, players, settings, payload)
	var destination := await NetworkManager.teleport_room_players(source_room, str(args[0]), peers, str(settings.get("ServerInstanceId", "")), payload, notify)
	if destination.has("error"): return {"error": destination.error}
	var result := Node.new()
	result.name = "TeleportAsyncResult"
	result.set_meta("roblox_class", "TeleportAsyncResult")
	result.set_meta("_bobux_orphan_tree", true)
	return {"value": BobuxInstance.wrap(result), "room_id": destination.room_id}

func _emit_teleport_failure(message: String, peer: int, place_id: int, scope: WeakRef, players: Dictionary, settings: Dictionary, payload: Variant) -> void:
	var workspace: Node = scope.get_ref()
	var player: Node = players[peer].get_ref()
	if not is_instance_valid(workspace) or not is_instance_valid(player) or player.is_queued_for_deletion(): return
	var service := _find_existing_roblox_service(get_tree().root, "TeleportService", workspace)
	if not is_instance_valid(service): return
	var options_node := Node.new()
	options_node.name = "TeleportOptions"
	options_node.set_meta("roblox_class", "TeleportOptions")
	options_node.set_meta("_bobux_orphan_tree", true)
	for property in settings: options_node.set_meta(property, settings[property])
	var retry := BobuxInstance.wrap(options_node)
	retry._set_teleport_data(retry, payload)
	BobuxInstance.wrap(service)._emit_shared_event("TeleportInitFailed", [BobuxInstance.wrap(player), 1, message, place_id, retry])

func _valid_teleport_payload(value: Variant, depth: int, budget: Array) -> bool:
	if depth > 32 or budget[0] <= 0: return false
	budget[0] -= 1
	if value == null or value is bool or value is int: return true
	if value is float: return is_finite(value)
	if value is String: return value.length() <= RobloxRoomTicket.MAX_DATA_BYTES
	if value is Array:
		for child in value:
			if not _valid_teleport_payload(child, depth + 1, budget): return false
		return true
	if value is Dictionary:
		for key in value:
			if not key is String or key.length() > RobloxRoomTicket.MAX_DATA_BYTES or not _valid_teleport_payload(value[key], depth + 1, budget): return false
		return true
	return false

func _push_runtime_bindings(target: Object, context_node: Node, options: Dictionary) -> void:
	_push_lua_binding(target, "Region3", {"new": BobuxRegion3.create})
	var tree: SceneTree = null
	if is_inside_tree():
		tree = get_tree()
	elif context_node != null and context_node.is_inside_tree():
		tree = context_node.get_tree()
	var main_scene: Node = tree.current_scene if tree != null else null
	if main_scene == null and tree != null:
		main_scene = tree.root
	var workspace_node := _resolve_workspace_node(main_scene, context_node)
	var service_nodes := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var workspace_instance := BobuxInstance.wrap(workspace_node)
	var service_instances: Dictionary = {}
	for service_name_variant in service_nodes.keys():
		var service_name := str(service_name_variant)
		service_instances[service_name] = BobuxInstance.wrap(service_nodes[service_name])
	_ensure_run_service_events()
	var is_server := bool(options.get("is_server", str(options.get("realm", "")).to_lower() in ["server", "studio"]))
	var is_studio := str(options.get("realm", "")).to_lower() == "studio" or (
		is_instance_valid(workspace_node) and bool(workspace_node.get_meta("_bobux_studio_workspace", false))
	)
	var runtime_id := int(options.get("_runtime_id", 0))
	var workspace_id := workspace_node.get_instance_id() if is_instance_valid(workspace_node) else 0
	var broker: Node = _persistence_worlds.get(workspace_node.get_instance_id()) if workspace_node != null else null
	var owned_data_tickets := {}
	_push_lua_binding(target, "__bobux_data_server", is_server)
	_push_lua_binding(target, "__bobux_data_enabled", is_instance_valid(broker))
	_push_lua_binding(target, "__bobux_data_id", func(): return Crypto.new().generate_random_bytes(20).hex_encode())
	var preview_store: Node = service_nodes.get("DataStoreService")
	_push_lua_binding(target, "__bobux_data_preview", func(operation: String, payload: Dictionary) -> Dictionary:
		if not is_server: return {"error": "DataStoreService is only available to server scripts"}
		return RobloxDataStoreRuntime.preview_request(preview_store, operation, payload))
	_push_lua_binding(target, "__bobux_data_begin", func(operation: String, payload: Dictionary) -> int:
		if not is_server or not is_instance_valid(broker) or not is_instance_valid(workspace_node) or workspace_node.is_queued_for_deletion(): return -1
		var ticket: int = broker.begin(operation, payload)
		if ticket > 0: owned_data_tickets[ticket] = true
		return ticket
	)
	_push_lua_binding(target, "__bobux_data_poll", func(ticket: int) -> Dictionary:
		if not owned_data_tickets.has(ticket) or not is_instance_valid(broker): return {"done": true, "error": "INVALID_PERSISTENCE_REQUEST"}
		var response: Dictionary = broker.poll(ticket)
		if bool(response.get("done", false)): owned_data_tickets.erase(ticket)
		return response
	)
	var service_requests := {}
	var service_sequence := [0]
	var service_workspace: WeakRef = weakref(workspace_node)
	_push_lua_binding(target, "__bobux_collision_group_api", func(receiver: Variant, operation: String, first: Variant = null, second: Variant = null, third: Variant = null) -> Variant:
		return _collision_group_call(service_workspace, is_server, receiver, operation, first, second, third))
	_push_lua_binding(target, "__bobux_runtime_services", {
		"bind_close": func(callback: Variant) -> Variant:
			if not is_server: return "BindToClose can only be called on the server."
			return _register_server_close_hook(service_workspace.get_ref(), runtime_id, callback),
		"finish_close": func(token: int) -> void:
			_finish_server_close_hook(runtime_id, token),
		"is_client_loaded": func() -> bool:
			return not is_server and _is_initial_client_load_complete(service_workspace.get_ref()),
		"loaded_signal": func(model_instance: BobuxInstance) -> BobuxEvent:
			return model_instance._shared_event("_server_loaded" if is_server else "Loaded"),
		"log_signal": func(log_service: BobuxInstance) -> BobuxEvent:
			return log_service._shared_event("_server_MessageOut" if is_server else "MessageOut"),
		"remove_default_loading": func() -> void:
			if not is_server: _remove_default_loading(service_workspace.get_ref()),
		"gui_objects_at": func(gui: BobuxInstance, x: int, y: int) -> Array:
			var workspace: Node = service_workspace.get_ref()
			if is_server or not is_instance_valid(workspace) or not is_instance_valid(gui.node) or gui.node != local_player_gui(workspace): return []
			var result := []
			for source in preload("res://addons/roblox_runtime/roblox_live_gui.gd").objects_at_position(gui.node, Vector2(x, y)):
				result.append(BobuxInstance.wrap(source))
			return result,
		"topbar_transparency": func(gui_instance: BobuxInstance, write: bool, value: float) -> Variant:
			return _player_gui_topbar_transparency(service_workspace.get_ref(), gui_instance, write, value, is_server),
		"get_teleport_data": func() -> Variant:
			var current: Node = service_workspace.get_ref()
			if is_server or not is_instance_valid(current) or current.get_meta("bobux_network_role", "") != "client": return null
			if current.get_meta("room_id", "") != NetworkManager.get_current_room_id(): return null
			return NetworkManager.get_local_teleport_data(),
		"load_preview_groups": func(player: Variant) -> bool:
			return _preview_group_pending(service_workspace, player),
		"begin": func(operation: String, arguments: Array) -> int:
			if service_requests.size() >= 16: return 0
			service_sequence[0] += 1
			var ticket: int = service_sequence[0]
			service_requests[ticket] = {}
			_runtime_directory_request(service_requests, ticket, operation, arguments, service_workspace, is_server, is_studio)
			return ticket,
		"poll": func(ticket: int) -> Dictionary:
			var result: Dictionary = service_requests.get(ticket, {"done": true, "error": "Unknown runtime service request."})
			if bool(result.get("done", false)): service_requests.erase(ticket)
			return result,
	})
	var run_service: Dictionary = _owned_lua_bindings({
		"ClassName": "RunService",
		"IsA": _catalog_is_a.bind("RunService"),
		"Heartbeat": _run_service_heartbeat,
		"Stepped": _run_service_stepped,
		"RenderStepped": _run_service_render_stepped,
		"IsServer": func(_self_arg: Variant = null): return is_server,
		"IsClient": func(_self_arg: Variant = null): return not is_server,
		"IsStudio": func(_self_arg: Variant = null): return is_studio,
		"IsRunning": func(_self_arg: Variant = null):
			if _scripts_paused or get_tree().paused or not is_instance_valid(workspace_node): return false
			if workspace_node.get_meta("_bobux_studio_workspace", false):
				return bool(workspace_node.get_meta("_bobux_studio_playtest_simulating", false))
			return workspace_node.is_inside_tree(),
		"BindToRenderStep": func(_self_arg: Variant, name_: Variant, priority: Variant, callback: Variant):
			return _modify_render_step(name_, {"owner": runtime_id, "priority": priority, "callback": callback}, workspace_id, is_server),
		"UnbindFromRenderStep": func(_self_arg: Variant, name_: Variant):
			return _modify_render_step(name_, {}, workspace_id, is_server),
	})
	var tween_service: Dictionary = _owned_lua_bindings({
		"ClassName": "TweenService",
		"IsA": _catalog_is_a.bind("TweenService"),
		"Create": _create_roblox_tween,
		"GetValue": _tween_get_value,
	})
	var debris_service: Dictionary = _owned_lua_bindings({
		"ClassName": "Debris",
		"IsA": _catalog_is_a.bind("Debris"),
		"AddItem": func(arg1: Variant, arg2: Variant = null, arg3: Variant = null):
			var item: Variant = arg2 if arg2 is BobuxInstance else arg1
			var lifetime := float(arg3 if arg2 is BobuxInstance and arg3 != null else (arg2 if arg2 != null and not (arg2 is BobuxInstance) else 0.0))
			_schedule_debris_item(item, lifetime)
	})
	var location := NetworkManager.get_runtime_location(workspace_node) if is_instance_valid(workspace_node) else {"job_id": "", "place_id": 0}
	var game_proxy := {
		"ClassName": "DataModel",
		"IsA": _catalog_is_a.bind("DataModel"),
		"Workspace": workspace_instance,
		"workspace": workspace_instance,
		"PlaceId": location.place_id,
		"GameId": location.place_id,
		"JobId": location.job_id,
		"GetChildren": func(_self_arg: Variant = null):
			var children: Array[BobuxInstance] = []
			for service_name in service_instances:
				children.append(service_instances[service_name])
			return children,
		"GetService": func(arg1: Variant, arg2: Variant = null):
			var service_name := str(arg2 if arg2 != null else arg1)
			if service_name == "Workspace": return workspace_instance
			if service_name == "RunService": return run_service
			if service_name == "TweenService": return tween_service
			if service_name == "Debris": return debris_service
			if service_instances.has(service_name): return service_instances[service_name]
			return BobuxInstance.wrap(_ensure_single_roblox_service(main_scene, service_name, workspace_node)),
		"FindService": func(arg1: Variant, arg2: Variant = null):
			var service_name := str(arg2 if arg2 != null else arg1)
			match service_name:
				"Workspace": return workspace_instance
				"RunService": return run_service
				"TweenService": return tween_service
				"Debris": return debris_service
			if service_instances.has(service_name):
				return service_instances[service_name]
			var existing_service := _find_existing_roblox_service(main_scene, service_name, workspace_node)
			return BobuxInstance.wrap(existing_service) if existing_service != null else null,
	}
	for service_name_variant in service_instances.keys():
		game_proxy[str(service_name_variant)] = service_instances[service_name_variant]
	game_proxy["service"] = game_proxy["GetService"]
	game_proxy["RunService"] = run_service
	game_proxy["Run Service"] = run_service
	game_proxy["TweenService"] = tween_service
	game_proxy["Debris"] = debris_service

	_push_lua_binding(target, "game", game_proxy)
	var players_service: Node = service_nodes.get("Players")
	var model := players_service.get_parent() if is_instance_valid(players_service) else null
	_push_lua_binding(target, "__bobux_data_model", BobuxInstance.wrap(model) if RobloxInstanceTree.is_root(model) else null)
	_push_lua_binding(target, "workspace", workspace_instance)
	_push_lua_binding(target, "Instance", BobuxInstanceCreator.new(workspace_node))
	var handle_scope:WeakRef=weakref(workspace_node)
	_push_lua_binding(target,"InstanceHandle",{"new":func(value:Variant=null):
		if value!=null and not value is BobuxInstance: return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("InstanceHandle.new expects an Instance or nil")
		return preload("res://addons/roblox_runtime/roblox_instance_handle.gd").from_node(value.node if value!=null else null)
	})
	_push_lua_binding(target,"__bobux_is_handle",func(value:Variant)->bool:return value is RefCounted and value.get_script()==preload("res://addons/roblox_runtime/roblox_instance_handle.gd"))
	_push_lua_binding(target,"__bobux_handle_status",func(value:RefCounted)->Dictionary:return _instance_handle_status(value,handle_scope.get_ref(),is_server))
	_push_lua_binding(target, "Vector3", {"new": func(x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0): return Vector3(float(x), float(y), float(z))})
	_push_lua_binding(target, "Vector2", {"new": func(x: Variant = 0.0, y: Variant = 0.0): return Vector2(float(x), float(y))})
	_push_lua_binding(target, "Ray", {"new": func(origin: Variant = Vector3.ZERO, direction: Variant = Vector3.ZERO): return BobuxRay.new(origin, direction)})
	_push_lua_binding(target, "CFrame", _build_cframe_library())
	_push_lua_binding(target, "Color3", _build_color3_library())
	_push_lua_binding(target, "DateTime", RobloxDateTime.library())
	_push_lua_binding(target, "RaycastParams", _build_raycast_params_library())
	_push_lua_binding(target, "OverlapParams", {"new": func(_self_arg: Variant = null): return BobuxOverlapParams.new()})
	_push_lua_binding(target, "__bobux_spatial_kind", func(value: Variant, include_parts: bool = false) -> String:
		if value is BobuxRaycastParams: return value.__bobux_attribute_kind
		if value is BobuxRaycastResult: return "RaycastResult"
		if include_parts and value is BobuxInstance and is_instance_valid(value.node) and RobloxSpatialQuery.is_part(value.node):
			return "Part" if value.node.get_meta("roblox_class", "") == "Part" else "BasePart"
		return ""
	)
	_push_lua_binding(target, "BrickColor", _build_brick_color_library())
	var grids: Dictionary = preload("res://addons/roblox_runtime/roblox_int16_values.gd").libraries()
	for grid_kind in grids:
		_push_lua_binding(target, grid_kind, grids[grid_kind])
	var dimensions: Dictionary = preload("res://addons/roblox_runtime/roblox_dimensions.gd").libraries()
	for dimension_kind in dimensions:
		_push_lua_binding(target, dimension_kind, dimensions[dimension_kind])
	var sequences:Dictionary=preload("res://addons/roblox_runtime/roblox_sequence_types.gd").libraries()
	for type_name in sequences: _push_lua_binding(target,type_name,sequences[type_name])
	_push_lua_binding(target, "TweenInfo", {"new": func(duration: Variant = 1.0, style: Variant = 3, direction: Variant = 1, repeats: Variant = 0, reverses: Variant = false, delay_time: Variant = 0.0): return {"Time": float(duration), "EasingStyle": style, "EasingDirection": direction, "RepeatCount": repeats, "Reverses": reverses, "DelayTime": delay_time}})
	_push_lua_binding(target, "Random", {
		"new": func(seed_or_self: Variant = null, maybe_seed: Variant = null):
			var seed_value: Variant = maybe_seed if seed_or_self is Dictionary else seed_or_self
			return BobuxRandom.new(seed_value)
	})
	_push_lua_binding(target, "os", {
		"time": func(_value: Variant = null): return int(Time.get_unix_time_from_system()),
		"clock": func(): return Time.get_ticks_usec() / 1000000.0,
		"difftime": func(first: Variant = 0.0, second: Variant = 0.0): return float(first) - float(second),
		"date": func(_format: Variant = "%c", timestamp: Variant = null):
			var unix_time := int(timestamp) if timestamp != null else int(Time.get_unix_time_from_system())
			return Time.get_datetime_string_from_unix_time(unix_time, true),
	})
	if options.get("enum_profile", RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS) == RobloxEnumRegistry.ROBLOX_PARITY_ENUM_ITEM:
		var vm_ref: WeakRef = options.get("_vm_cpu_owner")
		var vm: Object = vm_ref.get_ref() if vm_ref != null else target
		var boundary: RefCounted = vm.get_meta(RobloxEnumVmBoundary.OWNER_META) if vm.has_meta(RobloxEnumVmBoundary.OWNER_META) else null
		if boundary == null:
			boundary = _create_enum_vm_boundary()
			vm.set_meta(RobloxEnumVmBoundary.OWNER_META, boundary)
		var registry: RefCounted = boundary.registry
		registry.attach_to_vm(target)
		_push_lua_binding(target, "Enum", registry.enums())
		_push_lua_binding(target, "__bobux_enum_sample", registry.item("HumanoidStateType", "Running"))
		_push_lua_binding(target, "__bobux_enum_kind", boundary.kind)
		_push_lua_binding(target, "__bobux_enum_humanoid", boundary.is_humanoid)
		_push_lua_binding(target, "__bobux_enum_remote", boundary.is_remote)
		_push_lua_binding(target, "__bobux_enum_camera", boundary.is_camera)
		_push_lua_binding(target, "__bobux_enum_camera_get", boundary.camera_type)
		_push_lua_binding(target, "__bobux_enum_camera_set", boundary.set_camera_type)
		_push_lua_binding(target, "__bobux_enum_rig_get", boundary.rig_type)
		_push_lua_binding(target, "__bobux_enum_rig_set", boundary.set_rig_type)
		_push_lua_binding(target, "__bobux_enum_state", boundary.state_item)
		var invoke: Variant = ClassDB.instantiate("LuaCallableExtra")
		invoke.set_info(Callable(boundary, "call_humanoid"), 2, true, false)
		_push_lua_binding(target, "__bobux_enum_call", invoke)
	else:
		_push_lua_binding(target, "Enum", _build_enum_proxy())
		_push_lua_binding(target,"__bobux_enum_numeric_domain",RobloxNumericEnums.domain)
	var connections := BobuxScriptConnections.new()
	if is_instance_valid(context_node) and str(context_node.get_meta("roblox_class", "")) in ["Script", "LocalScript"]:
		connections.script_owner = weakref(context_node)
	target.set_meta("bobux_connections", connections)
	_push_lua_binding(target, "__bobux_enum_track_connection", connections.track)
	if _profile_runtime_spans_enabled:
		var source_label := "%s (%s)" % [context_node.name, context_node.get_meta("roblox_ref", "-")] if is_instance_valid(context_node) else "-"
		_push_lua_binding(target, "__bobux_profile_connection", func(connection: Variant) -> void:
			if connection is BobuxConnection: connection.profile_label = source_label)
		_push_lua_binding(target, "__bobux_record_script_scope", _record_script_scope.bind(source_label.left(256)))
	_push_lua_binding(target, "__bobux_drag_register", func(item: Variant, priority: Variant, callback: Callable) -> Variant:
		if not item is BobuxInstance or not is_instance_valid(item.node) or not item.node.has_method("register_drag_callback"):
			return null
		var connection := item._shared_event("_UIDragCallbacks").Connect(callback) as BobuxConnection
		item.node.register_drag_callback(priority, connection)
		return connections.track(connection))
	_push_lua_binding(target, "script", BobuxInstance.wrap(context_node))
	_push_lua_binding(target,"__bobux_parent_error",func(value:Variant,parent:Variant)->String:return value._parent_write_error(parent) if value is BobuxInstance else "")
	_push_lua_binding(target,"__bobux_is_instance",func(value:Variant)->bool:return value is BobuxInstance)
	_push_lua_binding(target, "__bobux_is_random", func(value: Variant) -> bool: return value is BobuxRandom)
	_push_lua_binding(target, "__bobux_gui_tween", func(item: Variant, goals: Dictionary, direction: Variant, style: Variant, seconds: Variant, override: bool) -> Variant:
		return item._start_gui_tween(goals, direction, style, seconds, override) if item is BobuxInstance else null)
	_push_lua_binding(target, "__bobux_avatar_request", _request_player_thumbnail)
	_push_lua_binding(target, "__bobux_avatar_status", RobloxAvatarThumbnail.status)
	_push_lua_binding(target, "__bobux_camera_project", func(receiver: Variant, point: Vector3) -> Dictionary:
		if not receiver is BobuxInstance or not receiver.node is Camera3D:
			return {}
		return receiver._camera_project(point))
	var face_registry:RefCounted=target.get_meta(RobloxEnumRegistry.VM_OWNER_META) if target.has_meta(RobloxEnumRegistry.VM_OWNER_META) else null
	_push_lua_binding(target, "PathWaypoint", {
		"new": func(position: Variant = Vector3.ZERO, action: Variant = 0, label: Variant = "") -> Variant:
			return RobloxPathfinding.waypoint(position, action, label, face_registry)
	})
	_push_lua_binding(target, "__bobux_navigation", {
		"methods": RobloxPathfinding.SERVICE_METHODS,
		"create": func(receiver: Variant, method: String, first: Variant = null, second: Variant = null, limit: Variant = null) -> Variant:
			if not receiver is BobuxInstance or not is_instance_valid(receiver.node) or receiver.node.get_meta("roblox_class", "") != "PathfindingService":
				return RobloxAttributePolicy.error_value("Expected PathfindingService receiver")
			return RobloxPathfinding.create(receiver.node, method, first, second, limit, face_registry, BobuxInstance.wrap)
	})
	_push_lua_binding(target, "Font", RobloxFontFace.libraries())
	if face_registry != null:
		_push_lua_binding(target, "__bobux_font_enums", func(font: Variant) -> Variant:
			if font is RefCounted and font.get_script() == RobloxFontFace.Value:
				font.font_enum_registry = weakref(face_registry)
			return font)
	_push_lua_binding(target, "__bobux_inputs", {
		"methods": RobloxUserInputState.METHODS,
		"typed": func(value: Variant) -> Variant:
			if not value is RobloxInputBridge.InputObject: return value
			return RobloxInputBridge.InputObject.new(value.values.duplicate(false), face_registry),
		"query": func(receiver: Variant, method: String, first: Variant = null, second: Variant = null) -> Variant:
			if not receiver is BobuxInstance or not is_instance_valid(receiver.node) or receiver.node.get_meta("roblox_class", "") != "UserInputService":
				return RobloxAttributePolicy.error_value("Expected UserInputService receiver")
			var result: Variant = RobloxUserInputState.query(receiver.node, method, first, second, face_registry)
			return BobuxInstance.wrap(result) if result is Node else result
	})
	_push_lua_binding(target, "__bobux_page_enum", func(key: String, raw: int) -> Variant:
		return face_registry.item_from_value(key, raw) if face_registry != null else raw)
	_push_lua_binding(target, "__bobux_page_write", func(value: Variant, key: String, replacement: Variant) -> bool:
		return value is BobuxInstance and value._set(StringName(key), replacement))
	var detector := preload("res://addons/roblox_runtime/roblox_ui_drag_detector.gd")
	_push_lua_binding(target, "__bobux_gui_members", RobloxGuiValues.MEMBERS)
	_push_lua_binding(target, "__bobux_drag_enums", detector.ENUMS)
	var detector_keys := {}
	for key in detector.DIMENSIONS + detector.REFERENCES + detector.NUMBERS.keys() + ["Enabled", "DragAxis", "CursorIcon", "ActivatedCursorIcon"]:
		detector_keys[key] = true
	_push_lua_binding(target, "__bobux_drag_keys", detector_keys)
	_push_lua_binding(target, "__bobux_clip_enums", RobloxAnimationClip.ENUM_PROPERTIES)
	_push_lua_binding(target,"__bobux_is_face",func(value:Variant)->bool:return value is BobuxInstance and is_instance_valid(value.node) and value.node.has_method("face_property"))
	_push_lua_binding(target,"__bobux_face_has",func(value:Variant,key:String)->bool:return value.node.has_face_property(key))
	_push_lua_binding(target,"__bobux_face_get",func(value:Variant,key:String)->Variant:
		var result:Variant=value._get_impl(StringName(key))
		return face_registry.item_from_value("NormalId",int(result)) if key=="Face" and face_registry!=null else result
	)
	_push_lua_binding(target,"__bobux_face_set",func(value:Variant,key:String,replacement:Variant)->String:
		if value.SetProperty(key,replacement): return ""
		return "Unable to assign property %s. Invalid value for %s"%[key,"enum NormalId" if key=="Face" else key]
	)
	_push_lua_binding(target,"__bobux_native_set_attribute",func(receiver:Variant,name_:Variant,value:Variant=null)->Variant:
		return receiver.SetAttribute(name_,value) if receiver is BobuxInstance else preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Instance expected")
	)
	_push_lua_binding(target, "__bobux_content_provider", {
		"collect": func(items: Variant) -> Array:
			var unwrapped := []
			if items is Array:
				for value in items:
					unwrapped.append(value.node if value is BobuxInstance else value)
			return RobloxContentProvider.collect(unwrapped),
		"begin": func(service: BobuxInstance, request: Dictionary) -> Dictionary:
			return RobloxContentProvider.begin(service.node, request),
		"finish": func(service: BobuxInstance, request: Dictionary) -> int:
			return RobloxContentProvider.finish(service.node, request),
		"get": func(service: BobuxInstance, uri: String) -> int:
			return RobloxContentProvider.get_status(service.node, uri),
	})
	_push_lua_binding(target, "__bobux_log", func(message: String, warning: bool): _emit_script_message(context_node, message, MESSAGE_WARNING if warning else MESSAGE_OUTPUT, is_server))
	_push_lua_binding(target, "tick", func(): return Time.get_ticks_msec() / 1000.0)
	var place_started := int(workspace_node.get_meta("_bobux_place_started_usec", 0))
	if place_started == 0:
		place_started = Time.get_ticks_usec()
		workspace_node.set_meta("_bobux_place_started_usec", place_started)
	_push_lua_binding(target, "time", func(): return (Time.get_ticks_usec() - place_started) / 1000000.0)
	_push_lua_binding(target, "__bobux_module_source", _module_source_for_runtime)
	_push_lua_binding(target, "__bobux_module_asset", _resolve_module_asset.bind(weakref(workspace_node), is_server))
	_push_lua_binding(target, "__bobux_http_serialization", RobloxHttpSerialization.bindings)
	var action_scope: WeakRef = weakref(workspace_node)
	_push_lua_binding(target, "__bobux_action_operation", _context_action_operation.bind(action_scope, runtime_id, is_server, face_registry))
	_push_lua_binding(target,"__bobux_function_assignment",func(item:Variant,key:String):_record_function_callback(item,key,runtime_id))
	_push_lua_binding(target,"__bobux_begin_invocation",func()->RefCounted:return preload("res://addons/roblox_runtime/roblox_function_result.gd").new(self,runtime_id))
	_push_lua_binding(target,"__bobux_finish_invocation",func(request:RefCounted,packed:Variant,count:int):
		if request.get_script()==preload("res://addons/roblox_runtime/roblox_function_result.gd") and request._runtime==runtime_id:request.complete(packed,count)
	)
	var binding_cpu_ref: WeakRef = options.get("_vm_cpu_owner", weakref(target))
	var task_slice_stack: Array[Dictionary] = []
	var begin_task_slice := func() -> int:
		# task.spawn can resume immediately inside its parent or an event.
		# Each coroutine owns its watchdog; a caught child timeout must not
		# leave the parent marked as failed or charge its siblings' CPU to it.
		task_slice_stack.append({
			"has_parent": _runtime_resume_started_usec.has(runtime_id),
			"parent_started": int(_runtime_resume_started_usec.get(runtime_id, 0)),
			"has_cpu": _runtime_resume_started_vm_cpu_usec.has(runtime_id),
			"parent_cpu": int(_runtime_resume_started_vm_cpu_usec.get(runtime_id, 0)),
			"parent_spans": _runtime_native_spans.get(runtime_id, []),
			"has_exceeded": _runtime_budget_exceeded.has(runtime_id),
			"parent_exceeded": _runtime_budget_exceeded.get(runtime_id),
			"wall_started": Time.get_ticks_usec(),
		})
		_runtime_resume_started_usec[runtime_id] = Time.get_ticks_usec()
		var cpu_owner: Object = binding_cpu_ref.get_ref()
		if cpu_owner != null and cpu_owner.has_method("get_vm_cpu_time_usec"):
			_runtime_resume_started_vm_cpu_usec[runtime_id] = int(cpu_owner.call("get_vm_cpu_time_usec"))
		_runtime_native_spans.erase(runtime_id)
		_runtime_budget_exceeded.erase(runtime_id)
		return task_slice_stack.size()
	var end_task_slice := func(depth: int):
		if depth <= 0 or depth != task_slice_stack.size(): return
		var previous: Dictionary = task_slice_stack.pop_back()
		var child_cpu := 0
		var cpu_owner: Object = binding_cpu_ref.get_ref()
		if cpu_owner != null and _runtime_resume_started_vm_cpu_usec.has(runtime_id):
			child_cpu = maxi(0, int(cpu_owner.call("get_vm_cpu_time_usec")) - int(_runtime_resume_started_vm_cpu_usec[runtime_id]))
		_runtime_native_spans.erase(runtime_id)
		_runtime_resume_started_usec.erase(runtime_id)
		_runtime_resume_started_vm_cpu_usec.erase(runtime_id)
		_runtime_budget_exceeded.erase(runtime_id)
		if previous.has_parent:
			_runtime_resume_started_usec[runtime_id] = int(previous.parent_started) + Time.get_ticks_usec() - int(previous.wall_started)
			_runtime_native_spans[runtime_id] = previous.parent_spans
		if previous.has_cpu:
			_runtime_resume_started_vm_cpu_usec[runtime_id] = int(previous.parent_cpu) + child_cpu
		if previous.has_exceeded: _runtime_budget_exceeded[runtime_id] = previous.parent_exceeded
	_push_lua_binding(target, "__bobux_begin_task_slice", begin_task_slice)
	_push_lua_binding(target, "__bobux_end_task_slice", end_task_slice)
	if options.has("_scheduled_task") and ClassDB.class_has_method("LuaCoroutine", "resume_scheduled_task"):
		var scheduled_task: Dictionary = options._scheduled_task
		_push_lua_binding(target, "__bobux_local_require_pending", func():
			if _script_runtimes.has(runtime_id):
				_script_runtimes[runtime_id]["pending_local_require"] = true
		)
		_push_lua_binding(target, "__bobux_resume_scheduled_task", func(thread: Object, prior_cpu: int) -> Dictionary:
			# Nested requires can start immediately inside a loader. Queue deep
			# dependencies for the next slice instead of recursing through the ABI.
			if task_slice_stack.size() >= 4:
				return {"preempted": true, "cpu_usec": 0}
			var previous := scheduled_task.duplicate()
			var wall_start := Time.get_ticks_usec()
			var owned_slice: int = begin_task_slice.call()
			scheduled_task["cpu_usec"] = prior_cpu
			scheduled_task["wall_usec"] = wall_start
			var result: Variant = thread.call("resume_scheduled_task")
			var elapsed := Time.get_ticks_usec() - wall_start
			var cpu_owner: Object = binding_cpu_ref.get_ref()
			if cpu_owner != null and _runtime_resume_started_vm_cpu_usec.has(runtime_id):
				elapsed = maxi(0, int(cpu_owner.call("get_vm_cpu_time_usec")) - int(_runtime_resume_started_vm_cpu_usec[runtime_id]))
			scheduled_task.assign(previous)
			# The next Luau instruction may run an interrupt in the dispatcher.
			# Restore its budget before returning to it from the child thread.
			end_task_slice.call(owned_slice)
			return {"preempted": thread.call("was_preempted"), "done": thread.call("is_done"), "delay": result if result is float else 0.0, "error": _lua_error_message(result), "cpu_usec": elapsed}
		)
	_push_lua_binding(target, "__bobux_task_deadline", func(wake_at: float, only_earlier: bool):
		if wake_at < 0.0:
			_task_runtime_ids.erase(runtime_id)
		elif not only_earlier or wake_at < float(_task_runtime_ids.get(runtime_id, INF)):
			_task_runtime_ids[runtime_id] = wake_at
	)
	_push_lua_binding(target, "__bobux_task_error", func(message: Variant): _report_task_error(runtime_id, str(message)))
	_push_lua_binding(target, "__bobux_set", func(item: Variant, property_name: Variant, value: Variant):
		_last_property_setter_calls += 1
		_last_property_setter_target_type = type_string(typeof(item))
		if item is Object:
			_last_property_setter_target_class = (item as Object).get_class()
			_last_property_setter_has_set_property = (item as Object).has_method("SetProperty")
		if item is BobuxInstance:
			if str(property_name)=="Parent":
				var message:String=item._parent_write_error(value)
				if not message.is_empty(): return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value(message)
			(item as BobuxInstance)._set(str(property_name), value)
		return value
	)


func _runtime_libraries(lua:Variant,with_debug:bool=false)->PackedStringArray:
	var names:=PackedStringArray(["base","table","string","math","coroutine","utf8"])
	if with_debug:names.append("debug")
	if lua.has_method("get_runtime_name") and str(lua.get_runtime_name()).contains("Luau"):
		names.append("bit32")
		names.append("buffer")
	return names

func _emit_script_message(context: Node, message: String, message_type: int, is_server: bool) -> void:
	print("[LUA] ", message)
	if not is_instance_valid(context): return
	detailed_script_message.emit(context, message, message_type, is_server)
	script_message.emit(context, message, message_type >= MESSAGE_WARNING)
	if not context.is_inside_tree(): return
	var model := RobloxInstanceTree.workspace_root(_workspace_for_script_context(context))
	if model == null: return
	var logger: Node = model.get_service("LogService")
	if not is_instance_valid(logger): return
	var event_name := "_server_MessageOut" if is_server else "MessageOut"
	if not has_roblox_instance_event_listeners(logger, event_name): return
	var delivery := logger.get_instance_id() * 2 + int(is_server)
	if _delivering_log_events.has(delivery): return
	_delivering_log_events[delivery] = true
	fire_roblox_instance_event(logger, event_name, [message, message_type, null])
	_delivering_log_events.erase(delivery)

func normalize_script_source(source: String) -> String:
	# Pasted Windows scripts and multiline GDScript constants may carry CRLF.
	# Lua itself normalizes physical line endings; compatibility parsing must too.
	source = source.replace("\r\n", "\n").replace("\r", "\n")
	if not "&#" in source and not "&nbsp;" in source.to_lower(): return source
	# Decode whitespace artifacts only in code, preserving literals and comments.
	var tokens := _lua_tokens(source)
	var entities := {"&#x20;": " ", "&#32;": " ", "&#160;": " ", "&nbsp;": " ", "&#x9;": "\t", "&#9;": "\t"}
	for index in range(tokens.size() - 1, -1, -1):
		var token: Dictionary = tokens[index]
		if str(token.text) != "&":
			continue
		for entity in entities:
			if source.substr(int(token.start), str(entity).length()).to_lower() == entity:
				source = source.left(int(token.start)) + str(entities[entity]) + source.substr(int(token.start) + str(entity).length())
				break
	return source

func _prepare_lua_body(lua_code: String) -> String:
	return _prepare_lua_body_for_runtime(lua_code, _lua != null and _lua.has_method("get_runtime_name"))

func _prepare_lua_body_for_runtime(lua_code: String, native_runtime: bool) -> String:
	# Pure text only: deferred runtime starts can prepare on a worker without
	# touching Lua states, Nodes, resources, or authored scene state.
	var lexer = preload("res://addons/roblox_studio/roblox_lua_lexer.gd")
	if native_runtime:
		# Luau's own parser owns types, compound assignments, continue and
		# interpolation. Only Godot/Roblox API adapters remain source based.
		# The embedded Luau VM misparses multiline backtick templates. Normalize
		# interpolation before protecting literals so single- and multiline
		# templates use the same safe path in native and fallback runtimes.
		var native_source: Dictionary = lexer.protect_strings(_replace_luau_backtick_strings(normalize_script_source(lua_code)))
		return lexer.restore_strings(_rewrite_lua_async_calls(native_source.source), native_source.literals)
	var protected: Dictionary = lexer.protect_strings(_replace_luau_backtick_strings(normalize_script_source(lua_code)))
	var rewritten := _rewrite_luau_compatibility(protected.source)
	rewritten = _rewrite_lua_property_assignments(rewritten)
	# Classic Roblox scripts used lowercase RBXScriptSignal:connect(). On a
	# RefCounted proxy that spelling otherwise resolves to Godot Object.connect
	# and attempts to connect a signal with an empty name.
	return lexer.restore_strings(_rewrite_lua_async_calls(rewritten), protected.literals)

func _create_enum_vm_boundary() -> RefCounted:
	var humanoid_classifier := func(value: Variant) -> bool:
		return value is BobuxInstance and is_instance_valid(value.node) and str(value.node.get_meta("roblox_class", "")) == "Humanoid"
	var transport_classifier := func(value: Variant) -> bool:
		return value is BobuxInstance and is_instance_valid(value.node) and str(value.node.get_meta("roblox_class", "")) in ["RemoteEvent", "RemoteFunction"]
	var camera_classifier := func(value: Variant) -> bool:
		return value is BobuxInstance and is_instance_valid(value.node) and value.node is Camera3D
	return RobloxEnumVmBoundary.new(RobloxEnumRegistry.new(), humanoid_classifier, transport_classifier, camera_classifier)


func _request_player_thumbnail(receiver: Variant, user: Variant, kind: int, size: int, use_legacy_sizes: bool) -> Dictionary:
	if not receiver is BobuxInstance or not is_instance_valid(receiver.node) or not receiver.node.is_inside_tree() or receiver.node.get_meta("roblox_class", "") != "Players":
		return {"error": "Players receiver required"}
	if not (user is int or user is float or user is String):
		return {"error": "UserId required"}
	var sizes := RobloxAvatarThumbnail.LEGACY_THUMBNAIL_SIZES if use_legacy_sizes else RobloxAvatarThumbnail.THUMBNAIL_SIZES
	if kind < 0 or kind >= RobloxAvatarThumbnail.THUMBNAIL_TYPES.size() or size < 0 or size >= sizes.size():
		return {"error": "Invalid thumbnail type or size"}
	return RobloxAvatarThumbnail.request(receiver.node, user, kind, sizes[size])


func _native_lua_type_setup(enum_profile: String = RobloxEnumRegistry.EXISTING_NUMERIC_ENUMS, install_metatables: bool = true, shared_context: bool = false) -> String:
	var configuration := "local install_metatables, shared_context, typed_enums = %s, %s, %s\n" % [str(install_metatables), str(shared_context), str(enum_profile == RobloxEnumRegistry.ROBLOX_PARITY_ENUM_ITEM)]
	return configuration + """
do
    local getmeta = debug.getmetatable
    local type, pcall, tostring, tonumber, error, string = type, pcall, tostring, tonumber, error, string
    local encoding_buffer_len = buffer and buffer.len
    local new_vector3, new_vector2 = Vector3.new, Vector2.new
    Vector3.new = function(x, y, z) return new_vector3(x or 0, y or 0, z or 0) end
    Vector2.new = function(x, y) return new_vector2(x or 0, y or 0) end
    local current_environment = getfenv
    local dispatch, context_id = __bobux_realm_dispatch, __bobux_context_id
    local data_model, game_services = __bobux_data_model, game
    local http_bindings, compile_http_codec = __bobux_http_serialization, load
    local runtime_services = __bobux_runtime_services
    local collision_group_api = __bobux_collision_group_api
    if not shared_context then __bobux_runtime_services, __bobux_collision_group_api = nil, nil end
    __bobux_http_serialization = nil
    local native_get_service, native_find_service = game.GetService, game.FindService
    local service_tables = {RunService=game.RunService, TweenService=game.TweenService, Debris=game.Debris}
    game['Run Service'] = service_tables.RunService
    game.GetService = function(receiver, name)
        local key = name or receiver
        return service_tables[key] or native_get_service(key)
    end
    game.FindService = function(receiver, name)
        local key = name or receiver
        return service_tables[key] or native_find_service(key)
    end
    game.service = game.GetService
    local font_enums = __bobux_font_enums
    __bobux_font_enums = nil
    if font_enums then
        for name, construct in pairs(Font) do
            Font[name] = function(...) return font_enums(construct(...)) end
        end
    end
    local function bindings_for_call()
        if not shared_context then return _G end
        local bindings = dispatch[context_id()]
        if bindings == nil then error('Instance API requires an active script context', 2) end
        return bindings
    end
    local types = {}
    local function vector_type(sample, name)
        local meta = getmeta(sample)
        types[meta] = name
        if not install_metatables then return end
        local index, multiply = meta.__index, meta.__mul
        if index(sample, '__bobux_native_vector') then return end
		local names = {X='x', Y='y', Z='z', Dot='dot', Cross='cross', Lerp='lerp', Angle='angle_to', FuzzyEq='is_equal_approx', Abs='abs', Sign='sign', Floor='floor', Ceil='ceil', Max='max', Min='min'}
        meta.__index = function(value, key)
			if key == 'Magnitude' or key == 'magnitude' then return index(value, 'length')() end
			if key == 'Unit' or key == 'unit' then return index(value, 'normalized')() end
            local member = index(value, names[key] or key)
			if type(member) == 'function' then
				-- Godot's vector methods are already bound. Strip Lua's colon
                -- self argument and retain value while the bound method lives.
                return function(first, ...)
                    if first == value then return member(...) end
                    return member(first, ...)
                end
            end
            return member
        end
        meta.__unm = function(value) return value * -1 end
		meta.__mul = function(a, b) if type(a) == 'number' then return multiply(b, a) end return multiply(a, b) end
    end
	vector_type(Vector3.new(), 'Vector3')
	vector_type(Vector2.new(), 'Vector2')
	local is_handle,handle_status=__bobux_is_handle,__bobux_handle_status
	__bobux_is_handle,__bobux_handle_status=nil,nil
	if is_handle and install_metatables then
		local handle_meta=getmeta(InstanceHandle.new())
		local native_index=handle_meta.__index
		handle_meta.__index=function(value,key)
			if (key=='Get' or key=='Wait') and is_handle(value) then
				if key=='Get' then return function(self)
					if not is_handle(self) then error('InstanceHandle expected',2) end
					return handle_status(self).target
				end end
				return function(self,timeout)
					if not is_handle(self) then error('InstanceHandle expected',2) end
					if timeout~=nil and (type(timeout)~='number' or not(timeout>0)) then error('InstanceHandle.Wait timeout must be greater than zero',2) end
					local started=os.clock()
					while true do
						local status=handle_status(self)
						if status.target~=nil then return status.target end
						if not status.waitable or (timeout~=nil and os.clock()-started>=timeout) then return nil end
						if shared_context then bindings_for_call().wait(0) else task.wait(0) end
					end
				end
			end
			return native_index(value,key)
		end
	end
	local parent_error=__bobux_parent_error
	local camera_project=__bobux_camera_project
	__bobux_camera_project=nil
	local avatar_request,avatar_status=__bobux_avatar_request,__bobux_avatar_status
	__bobux_avatar_request,__bobux_avatar_status=nil,nil
	local function thumbnail_enum(item,domain)
		if typeof(item)=='EnumItem' and item.EnumType==Enum[domain] then return item.Value end
		if type(item)=='number' and item==math.floor(item) and math.abs(item)<256 then return item end
		error('Expected Enum.'..domain,3)
	end
	local callback_assignment=__bobux_function_assignment
	local is_instance=__bobux_is_instance
	local is_random=__bobux_is_random
	__bobux_is_random=nil
	local input_api=__bobux_inputs
	__bobux_inputs=nil
	local navigation=__bobux_navigation
	__bobux_navigation=nil
	local page_enum=__bobux_page_enum
	local spatial_kind=__bobux_spatial_kind
	__bobux_spatial_kind=nil
	local page_write=__bobux_page_write
	local gui_members=__bobux_gui_members
	__bobux_gui_members=nil
	local drag_enums,drag_keys=__bobux_drag_enums,__bobux_drag_keys
	__bobux_drag_enums,__bobux_drag_keys=nil,nil
	local clip_enums=__bobux_clip_enums
	__bobux_clip_enums=nil
	local function clip_enum_member(class,key)
		return (class=='KeyframeSequence' and key=='Priority') or
			(class=='Pose' and (key=='EasingStyle' or key=='EasingDirection'))
	end
	local begin_drag_slice,end_drag_slice,drag_error=__bobux_begin_task_slice,__bobux_end_task_slice,__bobux_task_error
	local function copy_drag_enum(value)
		if type(value)=='number' or typeof(value)=='EnumItem' then return value end
		return nil
	end
	local function drag_wrap(callback,method)
		local function invoke(...)
			local position,rotation,relativity,space=callback(...)
			if position~=nil and typeof(position)~='UDim2' then
				error('Expected UDim2 as the first return value',0)
			end
			if rotation~=nil and (type(rotation)~='number' or rotation~=rotation or math.abs(rotation)==math.huge) then
				error('Expected finite rotation as the second return value',0)
			end
			return {position=position, rotation=rotation, relativity=copy_drag_enum(relativity), space=copy_drag_enum(space)}
		end
		return function(...)
			local slice=begin_drag_slice()
			local ok,result=pcall(invoke,...)
			end_drag_slice(slice)
			if not ok then
				local message=type(result)=='string' and result or 'Callback raised an error'
				drag_error(method..': '..message)
				return nil
			end
			return result
		end
	end
	local drag_api={register=__bobux_drag_register,wrap=drag_wrap}
	__bobux_drag_register=nil
	if shared_context then __bobux_drag_api=drag_api end
	local action_operation=__bobux_action_operation
	__bobux_action_operation=nil
	local action_api={}
	local function action_call(method,name,payload)
		if type(name)~='string' then error('Expected an action name',3) end
		local result=action_operation(method,name,payload)
		if type(result)=='table' and type(result.error)=='string' then error(result.error,3) end
		return result
	end
	local action_states={'Begin','Change','End','Cancel'}
	function action_api.BindActionAtPriority(_,name,callback,touch,priority,...)
		if type(callback)~='function' then error('Expected an action callback',2) end
		if type(touch)~='boolean' then error('Expected a boolean for createTouchButton',2) end
		if type(priority)~='number' or priority~=priority or math.abs(priority)==math.huge then error('Expected a finite priority',2) end
		local function invoke(action,state,input)
			local slice=begin_drag_slice()
			local ok,result=pcall(callback,action,Enum.UserInputState[action_states[state+1]],input)
			end_drag_slice(slice)
			if not ok then
				drag_error('ContextActionService: '..tostring(result))
				return 0
			end
			return result==Enum.ContextActionResult.Pass and 1 or 0
		end
		action_call('bind',name,{callback=invoke,touch=touch,priority=priority,inputs={...}})
	end
	function action_api.BindAction(receiver,name,callback,touch,...)
		return action_api.BindActionAtPriority(receiver,name,callback,touch,2000,...)
	end
	for _,method in ipairs({'UnbindAction','GetBoundActionInfo','GetButton','SetTitle','SetImage','SetPosition'}) do
		action_api[method]=function(_,name,value) return action_call(method,name,{value=value}) end
	end
	for _,method in ipairs({'UnbindAllActions','GetAllBoundActionInfo'}) do
		action_api[method]=function() return action_call(method,'',{}) end
	end
	if shared_context then __bobux_action_api=action_api end
	__bobux_page_enum,__bobux_page_write=nil,nil
	local page_enum_keys={FillDirection=true,SortOrder=true,HorizontalAlignment=true,VerticalAlignment=true,EasingStyle=true,EasingDirection=true}
	local page_other_keys={Animated=true,Circular=true,GamepadInputEnabled=true,ScrollWheelInputEnabled=true,TouchInputEnabled=true,Padding=true,TweenTime=true}
	local is_face,face_has,face_get,face_set=__bobux_is_face,__bobux_face_has,__bobux_face_get,__bobux_face_set
	__bobux_is_face,__bobux_face_has,__bobux_face_get,__bobux_face_set=nil,nil,nil,nil
	local face_keys={Texture=true,Color3=true,Transparency=true,LocalTransparencyModifier=true,Face=true,ZIndex=true,StudsPerTileU=true,StudsPerTileV=true,OffsetStudsU=true,OffsetStudsV=true}
	local function face_read(value,key)
		if not face_has(value,key) then error(key..' is not a valid member of '..value.ClassName..' "'..value.Name..'"',2) end
		return face_get(value,key)
	end
	local function face_write(value,key,replacement)
		if not face_has(value,key) then error(key..' is not a valid member of '..value.ClassName..' "'..value.Name..'"',2) end
		local kind=type(replacement)
		if key=='Texture' then
			if kind=='number' then replacement=tostring(replacement)
			elseif kind~='string' then error('Unable to assign property Texture. ContentId expected, got '..typeof(replacement),2) end
		elseif key=='Face' then
			if kind~='number' and kind~='string' and kind~='userdata' then error('Unable to assign property Face. EnumItem, number, or string expected, got '..kind,2) end
		elseif key=='Color3' then
			if kind~='userdata' then error('Unable to assign property Color3. Color3 expected, got '..kind,2) end
		else
			-- Native scalar setters convert nonnumeric values to zero. Do this
			-- before crossing getVariant, so even a cyclic Lua table is harmless.
			replacement=tonumber(replacement) or 0
		end
		local message=face_set(value,key,replacement)
		if message~='' then error(message,2) end
	end
	local set_attribute=__bobux_native_set_attribute
	__bobux_native_set_attribute=nil
	local content_provider=__bobux_content_provider
	__bobux_content_provider=nil
	local start_gui_tween=__bobux_gui_tween
	__bobux_gui_tween=nil
	local gui_tweens={TweenPosition='Position',TweenSize='Size',TweenSizeAndPosition='Both'}
	__bobux_is_instance=nil
	__bobux_parent_error=nil
	if parent_error and script and install_metatables then
		local instance_meta=getmeta(script)
		local native_instance_index=instance_meta.__index
		-- The following classes share Godot Control but not Roblox properties.
		-- Only reject a known property of a *different* API family. This is
		-- deliberately not a generic nil/error policy: valid nil references,
		-- unknown keys, and unmodelled classes keep their previous behavior.
		-- Source: public Read=None properties of GuiObject, LayerCollector,
		-- ScreenGui and the intersection of TextBox/TextButton/TextLabel.
		local gui_owner={}
		if typed_enums then
			for _,name in ipairs({'Enabled','InputSinkEnabled','ResetOnSpawn','ZIndexBehavior',
				'ClipToDeviceSafeArea','DisplayOrder','IgnoreGuiInset','SafeAreaCompatibility','ScreenInsets'}) do
				gui_owner[name]='screen'
			end
			for _,name in ipairs({'Active','AnchorPoint','AutomaticSize','BackgroundColor','BackgroundColor3',
				'BackgroundTransparency','BorderColor','BorderColor3','BorderMode','BorderSizePixel',
				'ClipsDescendants','Draggable','GuiState','InputSink','Interactable','LayoutOrder',
				'NextSelectionDown','NextSelectionLeft','NextSelectionRight','NextSelectionUp','Position',
				'Rotation','Selectable','SelectionImageObject','SelectionOrder','Size','SizeConstraint',
				'Transparency','Visible','ZIndex'}) do
				gui_owner[name]='widget'
			end
			for _,name in ipairs({'ContentText','Font','FontFace','FontSize','LineHeight','MaxVisibleGraphemes',
				'OpenTypeFeatures','OpenTypeFeaturesError','RichText','Text','TextBounds','TextColor','TextColor3',
				'TextDirection','TextFits','TextScaled','TextSize','TextStrokeColor3','TextStrokeTransparency',
				'TextTransparency','TextTruncate','TextWrap','TextWrapped','TextXAlignment','TextYAlignment'}) do
				gui_owner[name]='text'
			end
		end
		local nontext_widgets={Frame=true,CanvasGroup=true,ScrollingFrame=true,ImageLabel=true,
			ImageButton=true,ViewportFrame=true,VideoFrame=true}
		local function gui_member(value,key)
			if not is_instance(value) then return false end
			local family=gui_members[key]
			if family=='GuiObject' then return value:IsA('GuiObject') end
			local class=native_instance_index(value,'ClassName')
			if family=='Text' then return class=='TextLabel' or class=='TextButton' or class=='TextBox' end
			if family=='Image' then return class=='ImageLabel' or class=='ImageButton' end
			return family=='PlayerGui' and (class=='StarterGui' or class=='PlayerGui')
		end
		local methods={Invoke='__bobux_invoke',InvokeServer='__bobux_invoke_server',InvokeClient='__bobux_invoke_client',Fire='__bobux_fire',FireServer='__bobux_fire_server',FireClient='__bobux_fire_client',FireAllClients='__bobux_fire_all_clients'}
		local service_members = {GetService=true, FindService=true, service=true, workspace=true,
			RunService=true, ['Run Service']=true, Debris=true, TweenService=true, DataStoreService=true}
		local function validate_teleport_data(value, active, depth)
			if type(value) ~= 'table' then return end
			if active[value] then error('tables cannot be cyclic', 3) end
			if depth >= 128 then error('teleport data nesting is too deep', 3) end
			active[value] = true
			for key, child in next, value do
				validate_teleport_data(key, active, depth + 1)
				validate_teleport_data(child, active, depth + 1)
			end
			active[value] = nil
		end
		local http_codec
		local group_requests = {GetGroupInfoAsync='group_info', GetGroupsAsync='user_groups', GetRolesInGroupAsync='group_roles'}
		local player_group_reads = {IsInGroup=true, IsInGroupAsync=true, GetRankInGroup=true, GetRankInGroupAsync=true, GetRoleInGroup=true, GetRoleInGroupAsync=true}
		local function group_id(id)
			if type(id) ~= 'number' or id < 1 or id > 9007199254740991 or id % 1 ~= 0 then
				error('Expected a positive integer group ID', 3)
			end
			return id
		end
		local function runtime_api()
			return shared_context and bindings_for_call().runtime_services or runtime_services
		end
		local function runtime_request(operation, args)
			local api = runtime_api()
			local ticket = api.begin(operation, args)
			if ticket == 0 then error('Too many pending runtime service requests', 3) end
			local result = api.poll(ticket)
			while not result.done do
				if shared_context then bindings_for_call().wait(0) else task.wait(0) end
				result = api.poll(ticket)
			end
			if result.error then error(result.error, 3) end
			return result
		end
		local function validate_query_instances(list)
			if type(list)~='table' then error('Expected an array of Instances',3) end
			for index, item in next, list do
				if type(index)~='number' or index<1 or index>#list or index%1~=0 or not is_instance(item) then
					error('Expected an array of Instances',3)
				end
			end
		end
		local collision_methods = {
			GetMaxCollisionGroups=true, GetRegisteredCollisionGroups=true, IsCollisionGroupRegistered=true,
			RegisterCollisionGroup=true, UnregisterCollisionGroup=true, RenameCollisionGroup=true,
			CollisionGroupsAreCollidable=true, CollisionGroupSetCollidable=true,
		}
		local legacy_collision_methods = {GetCollisionGroups=true, GetCollisionGroupId=true, GetCollisionGroupName=true,
			CreateCollisionGroup=true, RemoveCollisionGroup=true, SetPartCollisionGroup=true, CollisionGroupContainsPart=true}
		-- Shuffle in the VM: crossing the host boundary would copy the table,
		-- losing object identity, holes and aliases to the original array.
		local rawget,rawset,next,isfrozen=rawget,rawset,next,table.isfrozen
		local function shuffle_random(receiver,items)
			if not is_random(receiver) then error('Random receiver expected',2) end
			if type(items)~='table' then error('Random:Shuffle expects a table',2) end
			if isfrozen and isfrozen(items) then error('Cannot shuffle a frozen table',2) end
			local count,last=0,0
			for i in next,items do
				if type(i)=='number' and i>=1 and i%1==0 then
					count=count+1
					if i>last then last=i end
				end
			end
			if last~=count then error('Random:Shuffle cannot shuffle an array with holes',2) end
			local choose=native_instance_index(receiver,'NextInteger')
			for i=count,2,-1 do
				local j=choose(receiver,1,i)
				local item=rawget(items,i)
				rawset(items,i,rawget(items,j))
				rawset(items,j,item)
			end
		end
""" + preload("res://addons/roblox_runtime/roblox_legacy_world_rays.gd").SOURCE + """
		instance_meta.__index=function(value,key)
			local ray_mode=ray_modes[key]
			if ray_mode and is_instance(value) and value:IsA('WorldRoot') then
				return function(receiver,ray,filter,terrain,water)
					return legacy_ray(ray_mode,receiver,ray,filter,terrain,water)
				end
			end
			if navigation and navigation.methods[key] and is_instance(value) and native_instance_index(value,"ClassName")=="PathfindingService" then
				return function(receiver,first,second,limit)
					if receiver~=value then error("Expected PathfindingService receiver",2) end
					if key=="CreatePath" and type(first)=="table" then
						-- Only copy supported scalar options across the native boundary.
						local clean={}
						for _,option in ipairs({"AgentRadius","AgentHeight","AgentCanJump","AgentCanClimb","WaypointSpacing"}) do
							local v=rawget(first,option)
							if v~=nil and type(v)~="boolean" and type(v)~="number" then error("Invalid "..option,2) end
							clean[option]=v
						end
						local costs=rawget(first,"Costs")
						if costs~=nil then
							if type(costs)~="table" then error("Costs must be a dictionary",2) end
							clean.Costs={}
							local count=0
							for name,cost in next,costs do
								count+=1
								if count>256 or type(name)~="string" or type(cost)~="number" then error("Invalid path cost",2) end
								clean.Costs[name]=cost
							end
						end
						first=clean
					end
					return navigation.create(receiver,key,first,second,limit)
				end
			end
			if input_api and input_api.methods[key] and is_instance(value) and native_instance_index(value,'ClassName')=='UserInputService' then
				return function(receiver,first,second)
					if receiver~=value then error('UserInputService receiver expected',2) end
					return input_api.query(receiver,key,first,second)
				end
			end
			if key=='Shuffle' and is_random and is_random(value) then return shuffle_random end
			if key=='BindToClose' and is_instance(value) and native_instance_index(value,'ClassName')=='DataModel' then
				return function(receiver, callback)
					if receiver~=value then error('BindToClose expects a DataModel receiver',2) end
					if type(callback)~='function' then error('BindToClose expects a function',2) end
					local api=runtime_api()
					local spawn=shared_context and bindings_for_call().spawn or task.spawn
					local token
					token=api.bind_close(function(reason)
						spawn(function()
							local ok, result=pcall(callback,typed_enums and page_enum('CloseReason',reason) or reason)
							api.finish_close(token)
							if not ok then error(result,0) end
						end)
					end)
					if type(token)=='string' then error(token,2) end
				end
			end
			if key=='IsLoaded' and is_instance(value) and native_instance_index(value,'ClassName')=='DataModel' then
				return function(receiver)
					if receiver~=value then error('IsLoaded expects a DataModel receiver',2) end
					return runtime_api().is_client_loaded()
				end
			end
			if key=='Loaded' and is_instance(value) and native_instance_index(value,'ClassName')=='DataModel' then
				return runtime_api().loaded_signal(value)
			end
			if key=='MessageOut' and is_instance(value) and native_instance_index(value,'ClassName')=='LogService' then
				return runtime_api().log_signal(value)
			end
			if key=='RemoveDefaultLoadingScreen' and is_instance(value) and native_instance_index(value,'ClassName')=='ReplicatedFirst' then
				return function(receiver)
					if receiver~=value then error('RemoveDefaultLoadingScreen expects a ReplicatedFirst receiver',2) end
					runtime_api().remove_default_loading()
				end
			end
			if key=='GetClosestPointOnSurface' and is_instance(value) and value:IsA('BasePart') then
				local query=native_instance_index(value,key)
				if query~=nil then
					return function(receiver,point)
						if receiver~=value then error('Expected BasePart receiver',2) end
						if type(point)~='userdata' then error('GetClosestPointOnSurface expects a Vector3',2) end
						return query(receiver,point)
					end
				end
			end
			if key=='GetGuiObjectsAtPosition' and is_instance(value) then
				local class=native_instance_index(value,'ClassName')
				if class=='PlayerGui' or class=='StarterGui' or class=='CoreGui' then
					return function(receiver,x,y)
						if receiver~=value then error('Expected a BasePlayerGui receiver',2) end
						if type(x)~='number' or type(y)~='number' or x~=x or y~=y or x < -2147483648 or y < -2147483648 or x >= 2147483648 or y >= 2147483648 then
							error('GetGuiObjectsAtPosition expects finite screen coordinates',2)
						end
						return runtime_api().gui_objects_at(receiver,x,y)
					end
				end
			end
			if (key=='GetTopbarTransparency' or key=='SetTopbarTransparency') and is_instance(value) and native_instance_index(value,'ClassName')=='PlayerGui' then
				return function(receiver, alpha)
					if receiver~=value then error('Expected a PlayerGui receiver',2) end
					local write=key=='SetTopbarTransparency'
					if write and (type(alpha)~='number' or alpha~=alpha) then error('Expected a number for transparency',2) end
					local result=runtime_api().topbar_transparency(receiver,write,write and alpha or 0)
					if type(result)=='string' then error(result,2) end
					return result
				end
			end
			if (collision_methods[key] or legacy_collision_methods[key]) and is_instance(value) then
				local class = native_instance_index(value,'ClassName')
				if class=='PhysicsService' or (collision_methods[key] and (class=='Workspace' or class=='WorldModel')) then
					return function(receiver, first, second, third)
						if not rawequal(receiver, value) then error('Expected a WorldRoot or PhysicsService receiver',2) end
						local api = shared_context and bindings_for_call().collision_groups or collision_group_api
						return api(receiver,key,first,second,third)
					end
				end
			end
			if typed_enums and (key=='Material' or key=='FilterType' or key=='Shape') then
				local kind = spatial_kind(value, true)
				if key=='Material' and (kind=='RaycastResult' or kind=='Part' or kind=='BasePart') then
					return page_enum('Material', native_instance_index(value, key))
				end
				if key=='Shape' and kind=='Part' then return page_enum('PartType', native_instance_index(value, key)) end
				if key=='FilterType' and (kind=='RaycastParams' or kind=='OverlapParams') then
					return page_enum('RaycastFilterType', native_instance_index(value, key))
				end
			end
			if key=='AddToFilter' then
				local kind=spatial_kind(value)
				if kind=='RaycastParams' or kind=='OverlapParams' then
					local member=native_instance_index(value,key)
					return function(receiver, item)
						if not rawequal(receiver,value) then error('AddToFilter expects query parameters as its receiver',2) end
						if not is_instance(item) then validate_query_instances(item) end
						return member(receiver,item)
					end
				end
			end
			if player_group_reads[key] and is_instance(value) and native_instance_index(value, 'ClassName') == 'Player' then
				local member = native_instance_index(value, key)
				return function(receiver, id)
					if receiver ~= value then error('Group membership method requires a Player receiver', 2) end
					group_id(id)
					if runtime_api().load_preview_groups(receiver) then runtime_request('preview_groups', {receiver}) end
					return member(receiver, id)
				end
			end
			if group_requests[key] and is_instance(value) and native_instance_index(value, 'ClassName') == 'GroupService' then
				return function(receiver, first, second)
					if receiver ~= value then error('GroupService method requires a GroupService receiver', 2) end
					if key == 'GetGroupInfoAsync' then
						return runtime_request(group_requests[key], { group_id(first) }).value
					end
					if type(first) ~= 'string' and type(first) ~= 'number' then error('Expected a Bobux user ID', 2) end
					return runtime_request(group_requests[key], { first, key == 'GetRolesInGroupAsync' and group_id(second) or nil }).value
				end
			end
			if (key == 'TeleportAsync' or key == 'Teleport' or key == 'TeleportPartyAsync' or key == 'TeleportToPlaceInstance' or key == 'GetLocalPlayerTeleportData')
					and is_instance(value) and native_instance_index(value, 'ClassName') == 'TeleportService' then
				return function(receiver, place, participants, options, legacy_data)
					if receiver ~= value then error('TeleportService method requires a TeleportService receiver', 2) end
					if key == 'GetLocalPlayerTeleportData' then return runtime_api().get_teleport_data() end
					if type(place) == 'number' then
						if place < 1 or place > 9007199254740991 or place % 1 ~= 0 then error('Expected a positive integer place ID', 2) end
						place = string.format('%.0f', place)
					elseif type(place) ~= 'string' or #place == 0 or #place > 200 then
						error('Expected a valid Bobux place ID', 2)
					end
					if key ~= 'TeleportAsync' then
						local legacy_options = Instance.new('TeleportOptions')
						if key == 'TeleportToPlaceInstance' then
							legacy_options.ServerInstanceId = participants
							participants, options = { options }, legacy_data
						elseif key == 'Teleport' then
							participants = { participants }
						end
						legacy_options:SetTeleportData(options)
						options = legacy_options
					end
					if type(participants) ~= 'table' or #participants == 0 or #participants > 10 then error('Teleport expects an array of players', 2) end
					for index, player in next, participants do
						if type(index) ~= 'number' or index < 1 or index > #participants or index % 1 ~= 0
								or not is_instance(player) or native_instance_index(player, 'ClassName') ~= 'Player' then
							error('Teleport expects an array of players', 2)
						end
					end
					if options ~= nil and (not is_instance(options) or native_instance_index(options, 'ClassName') ~= 'TeleportOptions') then
						error('Expected TeleportOptions', 2)
					end
					local result = runtime_request('teleport', { place, participants, options })
					if key == 'TeleportPartyAsync' then return result.room_id end
					if key == 'TeleportAsync' then return result.value end
				end
			end
			if (key == 'PreloadAsync' or key == 'GetAssetFetchStatus') and is_instance(value) and native_instance_index(value, 'ClassName') == 'ContentProvider' then
				return function(receiver,content,callback)
					if not is_instance(receiver) or native_instance_index(receiver,'ClassName')~='ContentProvider' then error('ContentProvider expected',2) end
					if key == 'GetAssetFetchStatus' then
						if type(content)~='string' then error('ContentId expected',2) end
						return page_enum('AssetFetchStatus',content_provider.get(receiver,content))
					end
					if type(content)~='table' then error('PreloadAsync expects an array of content IDs or Instances',2) end
					if callback~=nil and type(callback)~='function' then error('PreloadAsync callback must be a function',2) end
					for index,item in next,content do
						if type(index)~='number' or index%1~=0 or index<1 or index>#content or (type(item)~='string' and not is_instance(item)) then
							error('PreloadAsync expects an array of content IDs or Instances',2)
						end
					end
					local entries=content_provider.collect(content)
					for first=1,#entries,32 do
						local requests={}
						for i=first,math.min(first+31,#entries) do
							requests[#requests+1]=content_provider.begin(receiver,entries[i])
						end
						for _,request in ipairs(requests) do
							local status=content_provider.finish(receiver,request)
							while status==3 do
								if shared_context then bindings_for_call().wait(0) else task.wait(0) end
								status=content_provider.finish(receiver,request)
							end
							if callback then callback(request.uri,page_enum('AssetFetchStatus',status)) end
						end
					end
				end
			end
			if (key == 'JSONEncode' or key == 'JSONDecode' or key == 'UrlEncode') and is_instance(value) and native_instance_index(value, 'ClassName') == 'HttpService' then
				if not http_codec then
					local bindings = http_bindings()
					local factory = assert(compile_http_codec(bindings.source, '@HttpService', 't'))()
					http_codec = factory(bindings.encode_buffer, bindings.decode_buffer)
				end
				return http_codec[key]
			end
			if key == 'SetTeleportData' and is_instance(value) and native_instance_index(value, 'ClassName') == 'TeleportOptions' then
				local setter = native_instance_index(value, key)
				return function(receiver, data)
					if receiver ~= value then error('SetTeleportData expects a TeleportOptions receiver', 2) end
					validate_teleport_data(data, {}, 0)
					return setter(receiver, data)
				end
			end
			if service_members[key] and value == data_model then
				local services = shared_context and bindings_for_call().game_services or game_services
				return services[key]
			end
			if gui_tweens[key] and is_instance(value) then
				return function(receiver,goal,...)
					local property=gui_tweens[key]
					local goals,direction,style,seconds,override,callback
					if property=='Both' then
						local position
						position,direction,style,seconds,override,callback=...
						goals={Size=goal,Position=position}
					else
						direction,style,seconds,override,callback=...
						goals={[property]=goal}
					end
					if goal==nil or (property=='Both' and goals.Position==nil) then return false end
					local completed=start_gui_tween(receiver,goals,direction,style,seconds,not not override)
					if not completed then return false end
					if type(callback)=='function' then
						completed:Once(function(playback)
							local status=playback==4 and 1 or 0
							callback(typed_enums and page_enum('TweenStatus',status) or status)
						end)
					end
					return true
				end
			end
			if key=='GetGuiInset' and is_instance(value) and native_instance_index(value,'ClassName')=='GuiService' then
				local measure=native_instance_index(value,key)
				return function(receiver)
					local margins=measure(receiver)
					return margins[1],margins[2]
				end
			end
			if typed_enums and (key=='TextXAlignment' or key=='TextYAlignment' or key=='ScreenOrientation') and gui_member(value,key) then
				return page_enum(key,native_instance_index(value,key))
			end
			if typed_enums and (key=='ScreenInsets' or key=='SafeAreaCompatibility') and is_instance(value) and native_instance_index(value,'ClassName')=='ScreenGui' then
				return page_enum(key,native_instance_index(value,key))
			end
			if typed_enums and (key=='SizeConstraint' or key=='ZIndexBehavior') and is_instance(value) then
				local mode=native_instance_index(value,key)
				if type(mode)=='number' then return page_enum(key,mode) end
				if mode~=nil then return mode end
			end
			if typed_enums and (key=='ScrollingDirection' or key=='AutomaticCanvasSize') and is_instance(value) and native_instance_index(value,'ClassName')=='ScrollingFrame' then
				return page_enum(key=='AutomaticCanvasSize' and 'AutomaticSize' or key,native_instance_index(value,key))
			end
			if action_api[key] and is_instance(value) and native_instance_index(value,'ClassName')=='ContextActionService' then
				local api=shared_context and bindings_for_call().action or action_api
				return api[key]
			end
			if typed_enums and key=='Style' and is_instance(value) then
				local raw=native_instance_index(value,key)
				local class=native_instance_index(value,'ClassName')
				if type(raw)=='number' and (class=='TextButton' or class=='ImageButton') then return page_enum('ButtonStyle',raw) end
				return raw
			end
			if typed_enums and (key=='Font' or key=='FontFace') and is_instance(value) then
				local raw=native_instance_index(value,key)
				local class=native_instance_index(value,'ClassName')
				if class=='GetTextBoundsParams' and key=='Font' then return font_enums(raw) end
				if class=='TextLabel' or class=='TextButton' or class=='TextBox' then
					if key=='FontFace' then return font_enums(raw) end
					if type(raw)=='number' then return page_enum('Font',raw) end
				end
				if raw~=nil then return raw end
			end
			if key=='GetUserThumbnailAsync' and native_instance_index(value,'ClassName')=='Players' then
				return function(receiver,user,kind,size)
					local request=avatar_request(receiver,user,thumbnail_enum(kind,'ThumbnailType'),thumbnail_enum(size,'ThumbnailSize'),type(Enum.ThumbnailSize)=='table')
					if request.error then error(request.error,2) end
					local started=os.clock()
					local status=avatar_status(request.key)
					while status==0 and os.clock()-started<5 do
						if shared_context then bindings_for_call().wait(0) else task.wait(0) end
						status=avatar_status(request.key)
					end
					return request.content,status==1
				end
			end
			if (key=='WorldToViewportPoint' or key=='WorldToScreenPoint') and (native_instance_index(value,'ClassName')=='Camera' or native_instance_index(value,'ClassName')=='ViewportCamera') then
				return function(receiver,point)
					if not is_instance(receiver) or type(point)~='userdata' or typeof(point)~='Vector3' then error('Camera and Vector3 expected',2) end
					local result=camera_project(receiver,point)
					if result.point==nil then error('Camera expected',2) end
					return result.point,result.visible
				end
			end
			if page_enum_keys[key] and is_instance(value) and native_instance_index(value,'ClassName')=='UIPageLayout' then
				return page_enum(key,native_instance_index(value,key))
			end
			if drag_enums[key] and is_instance(value) and native_instance_index(value,'ClassName')=='UIDragDetector' then
				return page_enum(drag_enums[key],native_instance_index(value,key))
			end
			if clip_enums[key] and is_instance(value) and clip_enum_member(native_instance_index(value,'ClassName'),key) then
				local raw=native_instance_index(value,key)
				if type(raw)=='number' then return page_enum(clip_enums[key],raw) end
				return raw
			end
			if (key=='SetDragStyleFunction' or key=='AddConstraintFunction') and native_instance_index(value,'ClassName')=='UIDragDetector' then
				return function(receiver,first,second)
					if not is_instance(receiver) or native_instance_index(receiver,'ClassName')~='UIDragDetector' then
						error('UIDragDetector expected',2)
					end
					local style=key=='SetDragStyleFunction'
					local priority,callback
					if style then
						callback=first
					else
						priority,callback=first,second
						if type(priority)~='number' or priority~=priority or math.abs(priority)==math.huge then
							error('A finite priority number is required',2)
						end
					end
					if type(callback)~='function' then error('Callback function expected',2) end
					local api=shared_context and bindings_for_call().drag or drag_api
					local connection=api.register(receiver,priority,api.wrap(callback,key))
					if connection==nil then error('UIDragDetector has been destroyed',2) end
					if not style then return connection end
				end
			end
			if (face_keys[key] or key=='GetProperty' or key=='SetProperty') and type(value)=='userdata' and is_face(value) then
				if face_keys[key] then return face_read(value,key) end
				if key=='GetProperty' or key=='SetProperty' then
					local member=native_instance_index(value,key)
					return function(first,property,replacement)
						local receiver=value
						if first==value then receiver,property,replacement=first,property,replacement else property,replacement=first,property end
						if face_keys[property] then
							if key=='GetProperty' then return face_read(receiver,property) end
							face_write(receiver,property,replacement);return true
						end
						if key=='GetProperty' then return member(receiver,property) end
						return member(receiver,property,replacement)
					end
				end
			end
			if (key=='Base64Encode' or key=='Base64Decode') and is_instance(value)
				and native_instance_index(value,'ClassName')=='EncodingService' then
				return function(receiver,input)
					if receiver~=value then error('Expected EncodingService receiver',2) end
					if type(input)~='buffer' or not encoding_buffer_len then error('EncodingService:'..key..' expects a buffer',2) end
					local cap=16*1024*1024
					if key=='Base64Encode' then cap=(cap/4)*3 end
					if encoding_buffer_len(input)>cap then error('EncodingService Base64 exceeds Bobux 16 MiB input/output limit',2) end
					return native_instance_index(receiver,key)(receiver,input)
				end
			end
			if key=='QueryDescendants' and is_instance(value) then return function(receiver,selector)
				if not is_instance(receiver) or type(selector)~='string' then error('QueryDescendants expects Instance and string',2) end
				local member=native_instance_index(receiver,'QueryDescendants')
				local result=member(receiver,selector)
				if result.error then error('QueryDescendants: '..result.error,2) end
				return result.matches
			end end
			if key=='SetAttribute' and is_instance(value) then return function(receiver,name,replacement)
				if not is_instance(receiver) then error('Instance expected',2) end
				local kind=type(replacement)
				if kind=='table' or kind=='function' or kind=='thread' or kind=='buffer' then
					error((kind=='table' and 'Array' or kind)..' is not a supported attribute type',2)
				end
				local name_kind=type(name)
				if name_kind=='table' or name_kind=='function' or name_kind=='thread' or name_kind=='buffer' then error('Unable to cast attribute name to string',2) end
				return set_attribute(receiver,name,replacement)
			end end
			if methods[key] and is_instance(value) then return function(receiver,...)
				if not is_instance(receiver) then error('Instance expected',2) end
				return bindings_for_call()[methods[key]](receiver,...)
			end end
			local owner=gui_owner[key]
			if not owner then return native_instance_index(value,key) end
			local result=native_instance_index(value,key)
			-- No extra ClassName lookup on hot non-GUI reads, particularly
			-- BasePart.Position and Size. Child lookup remains valid even when
			-- the name collides with one of Godot's internal Control aliases.
			if (result==nil or ((key=='Enabled' or key=='Visible') and type(result)=='boolean')
					or ((key=='Position' or key=='Size') and typeof(result)=='UDim2')) and is_instance(value) then
				local class=native_instance_index(value,'ClassName')
				if (owner=='screen' and value:IsA('GuiObject')) or (owner~='screen' and class=='ScreenGui')
						or (owner=='text' and nontext_widgets[class]) then
					local child=value:FindFirstChild(key)
					if child then return child end
					error(key..' is not a valid member of '..class,2)
				end
			end
			return result
		end
		local native_newindex=instance_meta.__newindex
		local scrolling_properties={CanvasPosition=true,CanvasSize=true,AutomaticCanvasSize=true,ScrollingDirection=true,ScrollingEnabled=true,ScrollBarThickness=true,AbsoluteCanvasSize=true,AbsoluteWindowSize=true}
		local query_fields={FilterType=true, FilterDescendantsInstances=true, IncludeInstances=true, ExcludeInstances=true, Margin=true, Tolerance=true, MaxParts=true, CollisionGroup=true}
		local result_fields={Distance=true, Instance=true, Material=true, Position=true, Normal=true}
		instance_meta.__newindex=function(value,key,newvalue)
			if (key=='UserId' or key=='userId' or key=='HasVerifiedBadge') and is_instance(value) and native_instance_index(value,'ClassName')=='Player' then
				error(key..' is a read only property',2)
			end
			if (key=='AbsolutePosition' or key=='AbsoluteSize' or key=='AbsoluteRotation') and is_instance(value) and value:IsA('GuiBase2d') then
				error(key..' is a read only property',2)
			end
			if key=='TextBounds' or key=='TextFits' or key=='ContentText' then
				local class=native_instance_index(value,'ClassName')
				if class=='TextLabel' or class=='TextButton' or class=='TextBox' then error(key..' is a read only property',2) end
			end
			if key=='Width' or key=='Text' or key=='RichText' or key=='Font' or (key=='Size' and type(newvalue)~='userdata') then
				if is_instance(value) and native_instance_index(value,'ClassName')=='GetTextBoundsParams' then
					if not page_write(value,key,newvalue) then error('Invalid GetTextBoundsParams.'..key,2) end
					return
				end
			end
			if key=='CollisionGroupData' then error('CollisionGroupData is an internal serialization property',2) end
			if query_fields[key] or result_fields[key] then
				local kind = spatial_kind(value)
				if result_fields[key] and kind=='RaycastResult' then error(key..' is a read only property',2) end
				if query_fields[key] and (kind=='RaycastParams' or kind=='OverlapParams') then
					if key=='FilterType' then
						local enum_value=Enum.RaycastFilterType
						if typed_enums and (newvalue==enum_value.Include or newvalue==enum_value.Exclude) then newvalue=newvalue.Value end
						if newvalue~=0 and newvalue~=1 then error('Expected Enum.RaycastFilterType',2) end
					elseif key=='CollisionGroup' then
						if type(newvalue)~='string' then error('Expected a collision group name',2) end
					elseif key=='Margin' or key=='Tolerance' or key=='MaxParts' then
						local limit=key=='Tolerance' and 0.05 or math.huge
						if type(newvalue)~='number' or newvalue~=newvalue or newvalue<0 or newvalue>limit or newvalue==math.huge then
							error('Invalid '..key,2)
						end
					elseif newvalue~=nil then
						validate_query_instances(newvalue)
					end
				end
			end
			if (key=='FallHeightEnabled' or key=='FallenPartsDestroyHeight') and native_instance_index(value,'ClassName')=='Workspace' then
				error(key..' can only be changed in Studio',2)
			end
			if scrolling_properties[key] and native_instance_index(value,'ClassName')=='ScrollingFrame' then
				if key=='AbsoluteCanvasSize' or key=='AbsoluteWindowSize' then error(key..' is a read only property',2) end
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if (key=='ScreenInsets' or key=='IgnoreGuiInset' or key=='ClipToDeviceSafeArea' or key=='SafeAreaCompatibility') and native_instance_index(value,'ClassName')=='ScreenGui' then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if gui_members[key] and gui_member(value,key) then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if key=='ZIndexBehavior' and is_instance(value) and value:IsA('LayerCollector') then
				local kind=type(newvalue)
				if (kind~='string' and kind~='number' and kind~='userdata') or not page_write(value,key,newvalue) then
					error('Expected Enum.ZIndexBehavior',2)
				end
				return
			end
			if key=='SizeConstraint' and native_instance_index(value,key)~=nil then
				if not page_write(value,key,newvalue) then error('Expected Enum.SizeConstraint',2) end
				return
			end
			if (key=='Orientation' or key=='Rotation') and is_instance(value) and value:IsA('BasePart') then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Vector3 expected',2) end
				return
			end
			if (key=='CoordinateFrame' or key=='focus') and is_instance(value) and value:IsA('Camera') then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. CFrame expected',2) end
				return
			end
			if key=='LocaleId' or key=='SystemLocaleId' or key=='RobloxLocaleId' then
				local class=native_instance_index(value,'ClassName')
				if (key=='LocaleId' and (class=='Translator' or class=='Player')) or (key~='LocaleId' and class=='LocalizationService') then
					error(key..' is a read only property',2)
				end
			end
			if key=='RootLocalizationTable' or (key=='SourceLocaleId' and native_instance_index(value,'ClassName')=='LocalizationTable') then
				if not page_write(value,key,newvalue) then error('Invalid '..key,2) end
				return
			end
			if key=='Status' and native_instance_index(value,'ClassName')=='Path' then
				error('Status is a read only property',2)
			end
			if (key=='PassThrough' or key=='Label') and native_instance_index(value,'ClassName')=='PathfindingModifier' then
				if not page_write(value,key,newvalue) then error('Invalid PathfindingModifier.'..key,2) end
				return
			end
			if (key=='TopbarInset' or key=='MenuIsOpen') and native_instance_index(value,'ClassName')=='GuiService' then
				error(key..' is a read only property',2)
			end
			if clip_enums[key] and clip_enum_member(native_instance_index(value,'ClassName'),key) then
				local kind=type(newvalue)
				if (kind~='string' and kind~='number' and kind~='userdata') or not page_write(value,key,newvalue) then
					error('Unable to assign property '..key..'. Invalid value',2)
				end
				return
			end
			if key=='ViewportSize' or key=='NearPlaneZ' then
				local class=native_instance_index(value,'ClassName')
				if class=='Camera' or class=='ViewportCamera' then error(key..' is a read only property',2) end
			end
			if face_keys[key] and type(value)=='userdata' and is_face(value) then face_write(value,key,newvalue);return end
			if (key=='CurrentPage' or key=='AbsoluteContentSize') and value.ClassName=='UIPageLayout' then
				error(key..' is a read only property',2)
			end
			if (page_enum_keys[key] or page_other_keys[key]) and native_instance_index(value,'ClassName')=='UIPageLayout' then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if (drag_enums[key] or drag_keys[key]) and native_instance_index(value,'ClassName')=='UIDragDetector' then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if key=='CurrentCamera' and value.ClassName=='ViewportFrame' and newvalue~=nil and (not is_instance(newvalue) or not newvalue:IsA('Camera')) then
				error('Unable to assign property CurrentCamera. Camera expected',2)
			end
			if (key=='Part0' or key=='Part1' or key=='Enabled') and native_instance_index(value,'ClassName')=='NoCollisionConstraint' then
				if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Invalid value',2) end
				return
			end
			if key=='Force' or key=='force' or key=='Location' or key=='location' then
				local class=native_instance_index(value,'ClassName')
				if class=='BodyThrust' or (class=='BodyForce' and (key=='Force' or key=='force')) then
					if not page_write(value,key,newvalue) then error('Unable to assign property '..key..'. Vector3 expected',2) end
					return
				end
			end
			if key=='CornerRadius' and value.ClassName=='UICorner' and typeof(newvalue)~='UDim' then
				error('Unable to assign property CornerRadius. UDim expected, got '..typeof(newvalue),2)
			end
			if key=='Name' and type(newvalue)=='string' then
				local zero=string.find(newvalue,string.char(0),1,true)
				if zero then newvalue=string.sub(newvalue,1,zero-1) end
			end
			if key=='Parent' then
				local message=parent_error(value,newvalue)
				if message~='' then error(message,2) end
			end
			if key=='OnInvoke' or key=='OnServerInvoke' or key=='OnClientInvoke' then
				local assignment, wrap=callback_assignment, __bobux_wrap_invocation
				if shared_context then
					local bindings=bindings_for_call()
					assignment, wrap=bindings.assignment, bindings.wrap
				end
				assignment(value,key)
				if newvalue~=nil and wrap then newvalue=wrap(newvalue,key~='OnInvoke') end
			end
			return native_newindex(value,key,newvalue)
		end
	end
    Vector3.zero, Vector3.one = Vector3.new(), Vector3.new(1, 1, 1)
    Vector3.xAxis, Vector3.yAxis, Vector3.zAxis = Vector3.new(1,0,0), Vector3.new(0,1,0), Vector3.new(0,0,1)
    Vector2.zero, Vector2.one = Vector2.new(), Vector2.new(1,1)
    Vector2.xAxis, Vector2.yAxis = Vector2.new(1,0), Vector2.new(0,1)
    do
        -- Keep enum conversion in Luau so a wrong typed domain is rejected
        -- before converting an EnumItem to its numeric wire value.
        local x,y,z = Vector3.xAxis,Vector3.yAxis,Vector3.zAxis
        local axes = {[0]=x,y,z}
        local faces = {[0]=x,y,z,-x,-y,-z}
        local function from_direction(item,domain,values)
            local result=values[thumbnail_enum(item,domain)]
            if result==nil then error("Expected Enum."..domain,3) end
            return result
        end
        Vector3.FromAxis=function(axis) return from_direction(axis,"Axis",axes) end
        Vector3.FromNormalId=function(normal) return from_direction(normal,"NormalId",faces) end
    end
    local color_meta = getmeta(Color3.new())
	types[color_meta] = 'Color3'
    if install_metatables and not color_meta.__index(Color3.new(), '__bobux_native_vector') then
    local color_index = color_meta.__index
    color_meta.__index = function(value, key)
		local member = color_index(value, ({R='r', G='g', B='b', Lerp='lerp'})[key] or key)
		if type(member) == 'function' then
            return function(first, ...)
                if first == value then return member(...) end
                return member(first, ...)
            end
        end
        return member
    end
    end
    Color3.toHSV = function(color)
        local method = color.ToHSV
        if method then return method(color) end
        return color.h, color.s, color.v
    end
""" + (RobloxEnumVmBoundary.type_setup() if enum_profile == RobloxEnumRegistry.ROBLOX_PARITY_ENUM_ITEM else preload("res://addons/roblox_runtime/enums/roblox_numeric_enums.gd").type_setup()) + """
    typeof = function(value)
        local kind = type(value)
		if kind ~= 'userdata' then return kind end
        if enum_kind then
            local enum_type = enum_kind(value)
			if enum_type ~= '' then return enum_type end
        end
        local known = types[getmeta(value)]
        if known then return known end
		local attribute_ok, attribute_kind = pcall(function() return value.__bobux_attribute_kind end)
		if attribute_ok and type(attribute_kind) == 'string' then return attribute_kind end
        local ok, class = pcall(function() return value.ClassName end)
		if ok and class ~= nil then return 'Instance' end
        local frame, position = pcall(function() return value.LookVector end)
		if frame and position ~= nil then return 'CFrame' end
        return kind
    end
    local budget_expired, raise = __bobux_budget_expired, error
    if budget_expired then
        local sethook = debug.sethook
        local hook = function()
			if budget_expired() then raise('Script execution budget exceeded', 0) end
        end
		sethook(hook, '', 1000)
		__bobux_install_hook = function() sethook(hook, '', 1000) end
        local create = coroutine.create
        coroutine.create = function(callback)
            local thread = create(callback)
			sethook(thread, hook, '', 1000)
            return thread
        end
    end
    __bobux_budget_expired = nil
    debug = {info = debug.info, traceback = debug.traceback}
    if shared_context then
        local env = current_environment(0)
        env.coroutine, env.table = table.clone(coroutine), table.clone(table)
        env.math, env.string = table.clone(math), table.clone(string)
    end
end
"""


func _prepare_scheduled_lua_source(lua_code: String, include_source_marker: bool = false, prepared_body: Variant = null) -> String:
	var rewritten := str(prepared_body) if prepared_body is String else _prepare_lua_body(lua_code)
	var prelude := """
if __bobux_install_hook then __bobux_install_hook(); __bobux_install_hook = nil end
function __bobux_enum_value(value)
	if type(value) == 'number' then return value end
	return value.Value
end
local __bobux_native_set = __bobux_set
local __bobux_callback_assignment=__bobux_function_assignment
__bobux_function_assignment=nil
local __bobux_camera_write=__bobux_enum_camera_write
local __bobux_rig_write=__bobux_enum_rig_write
__bobux_enum_camera_write=nil
__bobux_enum_rig_write=nil
function __bobux_set(target, key, value)
	if key=='Name' and type(value)=='string' and type(target)=='userdata' and typeof(target)=='Instance' then
		local zero=string.find(value,string.char(0),1,true)
		if zero then value=string.sub(value,1,zero-1) end
	end
	if type(target) == 'table' then target[key] = value
	elseif key=='CornerRadius' and type(target)=='userdata' and typeof(target)=='Instance' and target.ClassName=='UICorner' then
		if typeof(value)~='UDim' then error('Unable to assign property CornerRadius. UDim expected, got '..typeof(value),2) end
		__bobux_native_set(target, key, value)
	elseif (key=='Part0' or key=='Part1' or key=='Enabled') and type(target)=='userdata' and typeof(target)=='Instance' and target.ClassName=='NoCollisionConstraint' then
		target[key] = value
	elseif (key=='Force' or key=='force' or key=='Location' or key=='location') and type(target)=='userdata' and typeof(target)=='Instance' and (target.ClassName=='BodyForce' or target.ClassName=='BodyThrust') then
		target[key] = value
    elseif __bobux_camera_write and __bobux_camera_write(target,key,value) then
        -- Typed CameraType was validated and stored as a scalar in this VM.
    elseif __bobux_rig_write and __bobux_rig_write(target,key,value) then
		-- Typed RigType follows this VM's boundary and the shared scalar backend.
	else
		if key=='OnInvoke' or key=='OnServerInvoke' or key=='OnClientInvoke' then
			__bobux_callback_assignment(target,key)
			if value~=nil then value=__bobux_wrap_invocation(value,key~='OnInvoke') end
		end
		__bobux_native_set(target, key, value)
	end
	return value
end
local function __bobux_print(is_error, ...)
	local values = {}
	for index = 1, select('#', ...) do
		values[index] = tostring(select(index, ...))
	end
	__bobux_log(table.concat(values, '\\t'), is_error)
end
function print(...) __bobux_print(false, ...) end
function warn(...) __bobux_print(true, ...) end
-- Android and older LuaAPI builds may omit the coroutine library. Roblox
-- scripts must still start, even when that optional native library is absent.
coroutine = coroutine or {}
local __bobux_raw_coroutine_yield = type(coroutine.yield) == 'function' and coroutine.yield or nil
local __bobux_unpack = table.unpack or unpack
coroutine.create = coroutine.create or function(callback)
	return {__bobux_callback = callback, __bobux_status = 'suspended'}
end
coroutine.resume = coroutine.resume or function(thread, ...)
	if type(thread) ~= 'table' or type(thread.__bobux_callback) ~= 'function' then
		return false, 'invalid coroutine'
	end
	if thread.__bobux_status == 'dead' then return false, 'cannot resume dead coroutine' end
	thread.__bobux_status = 'running'
	local result = {pcall(thread.__bobux_callback, ...)}
	thread.__bobux_status = 'dead'
	return __bobux_unpack(result)
end
coroutine.status = coroutine.status or function(thread)
	return type(thread) == 'table' and (thread.__bobux_status or 'dead') or 'dead'
end
coroutine.wrap = function(callback)
	local thread = coroutine.create(callback)
	return function(...)
		local result = {coroutine.resume(thread, ...)}
		if not result[1] then error(result[2]) end
		table.remove(result, 1)
		return __bobux_unpack(result)
	end
end
local __bobux_checkpoint_at = os.clock()
local function __bobux_wait(duration)
	local started = os.clock()
	if __bobux_raw_coroutine_yield ~= nil then
		__bobux_raw_coroutine_yield(duration)
		__bobux_checkpoint_at = os.clock()
		return os.clock() - started
	end
	return duration
end
function wait(seconds)
	-- The legacy scheduler waits at least about two 60 Hz frames.
	return __bobux_wait(math.max(tonumber(seconds) or 0, 0.03)), time()
end
task = task or {}
function task.wait(seconds)
	return __bobux_wait(math.max(tonumber(seconds) or 0, 0))
end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
math.pow = math.pow or function(x, y) return x ^ y end
math.log10 = math.log10 or function(x) return math.log(x, 10) end
local __bobux_tasks = {}
local __bobux_task_cursor = 1
local function __bobux_pack(...) return {n = select('#', ...), ...} end
local __bobux_validate_remote=__bobux_enum_validate_remote
__bobux_enum_validate_remote=nil
local function __bobux_remote_copy(value,active,depth,budget)
	if type(value)~='table' then return value end
	if active[value] then error('tables cannot be cyclic',3) end
	if depth>20 then error('Remote table nesting limit exceeded',3) end
	active[value]=true
	local result={}
	local function copy(entry)
		budget.left-=1
		if budget.left<0 then error('Remote table size limit exceeded',3) end
		return __bobux_remote_copy(entry,active,depth+1,budget)
	end
	if rawget(value,1)~=nil then
		-- Native remotes serialize the contiguous array prefix, ignoring
		-- named fields and values after the first hole, including hidden cycles.
		local index=1
		while rawget(value,index)~=nil do
			result[index]=copy(rawget(value,index))
			index+=1
		end
	else
		for key,entry in next,value do
			if type(key)=='number' then
				if key~=key or key<=-2147483649 or key>=2147483648 then error('Remote numeric table key exceeds supported range',3) end
				key=string.format('%d',key)
			elseif type(key)~='string' then error('Invalid table key type used',3) end
			result[key]=copy(entry)
		end
	end
	active[value]=nil
	return result
end
local function __bobux_dispatch(receiver, method, ...)
	if type(receiver) == 'table' then return receiver[method](receiver, ...) end
	local count,boxed=select('#',...),{}
	local remote=method~='Fire' and method~='Invoke'
	for index=1,count do
		local value=select(index,...)
		if remote and __bobux_validate_remote then __bobux_validate_remote(value) end
		if remote then value=__bobux_remote_copy(value,{},0,{left=4096}) end
		boxed[index]={value=value,present=value~=nil}
	end
	local result = receiver:DispatchBoxed(method, boxed, count)
	if type(result) == 'table' and result.__bobux_remote_ticket then
		while true do
			local response = receiver:PollRemote(result.__bobux_remote_ticket)
			if response.done then
				if response.error and response.error ~= '' then error(response.error, 2) end
				return __bobux_unpack(response.values,1,response.count)
			end
			task.wait()
		end
	end
	if type(result)=='userdata' then
		local ok,is_request=pcall(function()return result.__bobux_function_request end)
		if ok and is_request then
			while true do
				local response=result:Poll()
				if response.done then
					if response.error~='' then error(response.error,2) end
					return __bobux_unpack(response.values,1,response.count)
				end
				task.wait()
			end
		end
	end
	return result
end
function __bobux_fire_server(receiver, ...) return __bobux_dispatch(receiver, 'FireServer', ...) end
function __bobux_fire_client(receiver, ...) return __bobux_dispatch(receiver, 'FireClient', ...) end
function __bobux_fire_all_clients(receiver, ...) return __bobux_dispatch(receiver, 'FireAllClients', ...) end
function __bobux_fire(receiver, ...) return __bobux_dispatch(receiver, 'Fire', ...) end
function __bobux_invoke_server(receiver, ...) return __bobux_dispatch(receiver, 'InvokeServer', ...) end
function __bobux_invoke_client(receiver, ...) return __bobux_dispatch(receiver, 'InvokeClient', ...) end
function __bobux_invoke(receiver, ...) return __bobux_dispatch(receiver, 'Invoke', ...) end
local __bobux_begin_slice, __bobux_end_slice = __bobux_begin_task_slice, __bobux_end_task_slice
__bobux_begin_task_slice, __bobux_end_task_slice = nil, nil
local __bobux_native_task_resume = __bobux_resume_scheduled_task
__bobux_resume_scheduled_task = nil
local function __bobux_resume_task(entry, scheduled)
	if entry.cancelled then return end
	local ok, duration, done
	if scheduled and entry.started and __bobux_native_task_resume then
		local result = __bobux_native_task_resume(entry.thread, entry.cpu_usec or 0)
		if entry.module then entry.module.preempted = result.preempted end
		if result.preempted then
			entry.cpu_usec = (entry.cpu_usec or 0) + result.cpu_usec
			return
		end
		entry.cpu_usec = 0
		ok, done = result.error == '', result.done
		duration = ok and result.delay or result.error
	else
		local args = entry.args
		entry.args = {n = 0}
		entry.started = true
		local owned_slice = __bobux_begin_slice()
		ok, duration = coroutine.resume(entry.thread, __bobux_unpack(args, 1, args.n))
		__bobux_end_slice(owned_slice)
		done = coroutine.status(entry.thread) == 'dead'
	end
	if not ok then
		__bobux_task_error(tostring(duration))
		entry.cancelled = true
	elseif done then
		entry.cancelled = true
	else
		entry.wake_at = os.clock() + math.max(tonumber(duration) or 0, 0)
	end
end
local __bobux_task_deadline = __bobux_task_deadline
local function __bobux_schedule_task(callback, duration, immediately, ...)
	assert(type(callback) == 'function' or type(callback) == 'thread', 'task expects a function or thread')
	local entry = {args = __bobux_pack(...), wake_at = os.clock() + duration}
	local thread
	if type(callback) == 'thread' then
		thread = callback
	else
		thread = coroutine.create(function(...)
			local results = __bobux_pack(callback(...))
			-- Native exported callbacks may leave values on their origin
			-- thread's stack. Record completion rather than infer it from that
			-- stack via coroutine.status when deciding whether to resume.
			entry.cancelled = true
			return __bobux_unpack(results, 1, results.n)
		end)
	end
	entry.thread = thread
	table.insert(__bobux_tasks, entry)
	if immediately then __bobux_resume_task(entry) end
	-- A completed immediate task still needs one pass to release its entry.
	__bobux_task_deadline(entry.cancelled and os.clock() or entry.wake_at, true)
	return thread
end
function task.spawn(callback, ...) return __bobux_schedule_task(callback, 0, true, ...) end
function task.defer(callback, ...) return __bobux_schedule_task(callback, 0, false, ...) end
function task.delay(seconds, callback, ...)
	return __bobux_schedule_task(callback, math.max(tonumber(seconds) or 0, 0), false, ...)
end
function task.cancel(thread)
	for _, entry in ipairs(__bobux_tasks) do
		if entry.thread == thread then
			entry.cancelled = true
			__bobux_task_deadline(os.clock(), true)
		end
	end
end
local __bobux_begin_invocation,__bobux_finish_invocation=__bobux_begin_invocation,__bobux_finish_invocation
local __bobux_environment = getfenv and getfenv(0) or _G
__bobux_environment.__bobux_begin_invocation,__bobux_environment.__bobux_finish_invocation=nil,nil
function __bobux_wrap_invocation(callback,remote)
	-- Exported Callable keeps its origin coroutine alive, as signal callbacks do.
	local origin=coroutine.running()
	return function(...)
		local request=__bobux_begin_invocation()
		local args=__bobux_pack(...)
		task.spawn(function()
			if origin then
				local results=__bobux_pack(pcall(function(...)
					local values=__bobux_pack(callback(...))
					if remote then
						for index=1,values.n do
							if __bobux_validate_remote then __bobux_validate_remote(values[index]) end
							values[index]=__bobux_remote_copy(values[index],{},0,{left=4096})
						end
					end
					return __bobux_unpack(values,1,values.n)
				end,__bobux_unpack(args,1,args.n)))
				if not results[1] then results[2]=tostring(results[2]) end
				local boxed={}
				for index=1,results.n do boxed[index]={value=results[index],present=results[index]~=nil} end
				__bobux_finish_invocation(request,boxed,results.n)
			end
		end)
		return request
	end
end
function __bobux_step_tasks()
	local now, count = os.clock(), #__bobux_tasks
	if count == 0 then __bobux_task_deadline(-1, false); return end
	local start, inspected = ((__bobux_task_cursor - 1) % count) + 1, 0
	while inspected < count do
		local index = ((start + inspected - 1) % count) + 1
		local entry = __bobux_tasks[index]
		inspected += 1
		if not entry.cancelled and entry.wake_at <= now then __bobux_resume_task(entry, true) end
		if os.clock() - now > 0.002 then break end
	end
	-- Preserve the next entry through compaction. Starting at task 1 every
	-- frame starved disaster/background tasks behind an expensive early task.
	local next_entry
	for offset = 0, count - 1 do
		local candidate = __bobux_tasks[((start + inspected + offset - 1) % count) + 1]
		if not candidate.cancelled then next_entry = candidate; break end
	end
	__bobux_task_cursor = 1
	local last, next_wake = 0, math.huge
	for index = 1, #__bobux_tasks do
		local entry = __bobux_tasks[index]
		if not entry.cancelled then
			last += 1
			__bobux_tasks[last] = entry
			if entry == next_entry then __bobux_task_cursor = last end
			next_wake = math.min(next_wake, entry.wake_at)
		end
	end
	for index = #__bobux_tasks, last + 1, -1 do __bobux_tasks[index] = nil end
	__bobux_task_deadline(last == 0 and -1 or next_wake, false)
end
spawn = task.spawn
delay = task.delay
function __bobux_checkpoint()
	local now = os.clock()
	if now - __bobux_checkpoint_at >= 0.008 and coroutine.isyieldable() then
		wait(0)
		__bobux_checkpoint_at = os.clock()
	end
end
local __bobux_modules = __bobux_realm_modules or {}
local __bobux_module_waits = __bobux_realm_waits or setmetatable({}, {__mode = 'k'})
local __bobux_start_realm_module = __bobux_start_shared_module
local __bobux_module_running = __bobux_shared_module_running
__bobux_realm_modules, __bobux_realm_waits, __bobux_start_shared_module, __bobux_shared_module_running = nil, nil, nil, nil
local __bobux_module_descriptor = __bobux_module_source
local __bobux_resolve_module_asset = __bobux_module_asset
__bobux_module_asset = nil
local __bobux_start_module, __bobux_wait_for_module = task.spawn, task.wait
local __bobux_module_error = 'Requested module experienced an error while loading'
local function __bobux_fail_module(record, name, problem, caller_error)
	-- A waiter can be preempted after reading 'loading' and resume after the
	-- module has published its result and the scheduler removed its runtime.
	if record.state ~= 'loading' then return end
	record.state, record.owner, record.error = 'failed', nil, caller_error or __bobux_module_error
	warn(name .. ': ' .. tostring(problem))
end
local function __bobux_run_module(record, body, ...)
	local results = __bobux_pack(pcall(body, ...))
	if not results[1] then
		__bobux_fail_module(record, record.name, results[2])
	elseif results.n ~= 2 then
		local message = 'Module code did not return exactly one value'
		__bobux_fail_module(record, record.name, message, message)
	else
		record.value, record.state, record.owner = results[2], 'loaded', nil
	end
end
local __bobux_entry_thread = coroutine.running and coroutine.running()
local __bobux_mark_loader_pending = __bobux_local_require_pending
__bobux_local_require_pending = nil
local function __bobux_load_isolated_module(record, loader)
	if not __bobux_native_task_resume or not __bobux_raw_coroutine_yield then
		__bobux_start_module(loader)
		return
	end
	-- Prime only the trampoline, never user code, with an ordinary resume.
	-- The body still starts synchronously, but its very first instruction
	-- now gets the same preemption and cumulative watchdog as later slices.
	local thread = coroutine.create(function()
		__bobux_raw_coroutine_yield(0)
		loader()
	end)
	local ok, problem = coroutine.resume(thread)
	if not ok then
		__bobux_fail_module(record, record.name, problem)
		return
	end
	record.owner = thread
	local entry = {thread = thread, module = record, started = true, wake_at = os.clock()}
	__bobux_resume_task(entry, true)
	if not entry.cancelled then
		table.insert(__bobux_tasks, entry)
		__bobux_task_deadline(entry.wake_at, true)
	end
end
local function __bobux_module_has_cpu_work(record)
	-- A nested loader still has to publish its result after its inner
	-- dependency finishes. A genuine wait in the leaf releases startup.
	while record do
		if record.preempted or record.state ~= 'loading' then return true end
		record = record.owner and __bobux_module_waits[record.owner]
	end
	return false
end
function require(module)
	if type(module) == 'number' then
		module = __bobux_resolve_module_asset(module)
	end
	-- Instances have stable userdata identity within a VM. Cache hits also
	-- work when a caller retained the reference after the instance was destroyed.
	local record = __bobux_modules[module]
	if record == nil then
		local descriptor = __bobux_module_descriptor(module)
		assert(descriptor.error == nil, descriptor.error)
		record = {state = 'loading', name = descriptor.name}
		__bobux_modules[module] = record
		if __bobux_start_realm_module then
			local started = __bobux_start_realm_module(module, descriptor.source)
			record.runtime_id = started.runtime_id
			if started.error and record.state == 'loading' then
				__bobux_fail_module(record, record.name, started.error)
			end
		else
			-- In an isolated VM, the loader task survives cancellation of
			-- the awaiting task. It still belongs to the Script's VM.
			__bobux_load_isolated_module(record, function()
				record.owner = coroutine.running()
				local factory, load_error = load('return function(script) ' .. descriptor.source .. '\\nend', '@' .. record.name, 't')
				if factory == nil then
					__bobux_fail_module(record, record.name, load_error)
					return
				end
				__bobux_run_module(record, factory(), module)
			end)
		end
	end
	if record.state == 'loading' then
		local thread = coroutine.running()
		local owner = record.owner
		while owner do
			if owner == thread then error(__bobux_module_error, 0) end
			local dependency = __bobux_module_waits[owner]
			owner = dependency and dependency.owner
		end
		assert(thread and coroutine.isyieldable(), 'ModuleScript is still loading in a non-yieldable call')
		__bobux_module_waits[thread] = record
		while record.state == 'loading' do
			-- Context threads can report 'dead' while the native scheduler has
			-- preempted them. For shared realms its runtime record is authoritative.
			local stopped = record.runtime_id and not __bobux_module_running(record.runtime_id)
			if stopped or (not __bobux_module_running and not record.preempted and record.owner and coroutine.status(record.owner) == 'dead') then
				__bobux_fail_module(record, record.name, 'ModuleScript loader stopped before returning a value')
				break
			end
			if record.runtime_id then
				__bobux_raw_coroutine_yield(0, 'bobux_require', record.runtime_id)
			else
				if __bobux_mark_loader_pending and thread == __bobux_entry_thread and __bobux_module_has_cpu_work(record) then
					__bobux_mark_loader_pending()
				end
				__bobux_wait_for_module(0)
			end
		end
		__bobux_module_waits[thread] = nil
	end
	if record.state == 'failed' then error(record.error, 0) end
	return record.value
end
local __bobux_enum_raw_index, __bobux_enum_convert_args, __bobux_enum_track = __bobux_enum_raw_member, __bobux_enum_signal_args, __bobux_enum_track_connection
local __bobux_connection_profiler = __bobux_profile_connection
__bobux_profile_connection = nil
__bobux_enum_raw_member, __bobux_enum_signal_args, __bobux_enum_track_connection = nil, nil, nil
local function __bobux_signal_connection(connection)
	if __bobux_connection_profiler then __bobux_connection_profiler(connection) end
	if __bobux_enum_track then return __bobux_enum_track(connection) end
	return connection
end
local function __bobux_signal_method(signal, method)
	if __bobux_enum_raw_index then return __bobux_enum_raw_index(signal, method) end
	return signal[method]
end
local function __bobux_signal_arguments(signal, ...)
	if not __bobux_enum_convert_args then return ... end
	local packed = __bobux_pack(...)
	packed = __bobux_enum_convert_args(signal, packed)
	return __bobux_unpack(packed, 1, packed.n)
end
local function __bobux_local_connect(signal, callback)
	if type(signal) == 'table' then return signal:Connect(callback) end
	-- LuaAPI stores the exporting coroutine's lua_State pointer in a Callable.
	-- Retain that thread through the registered function's upvalue until the
	-- connection is released; a completed task may otherwise be collected.
	local origin = coroutine.running()
	if not __bobux_enum_raw_index then
		return __bobux_signal_connection(signal:Connect(function(...)
			if origin then task.spawn(callback, ...) end
		end))
	end
	return __bobux_signal_connection(__bobux_signal_method(signal, 'Connect')(signal, function(...)
		if origin then task.spawn(callback, __bobux_signal_arguments(signal, ...)) end
	end))
end
local function __bobux_local_once(signal, callback)
	if type(signal) == 'table' then return signal:Once(callback) end
	local origin = coroutine.running()
	if not __bobux_enum_raw_index then
		return __bobux_signal_connection(signal:Once(function(...)
			if origin then task.spawn(callback, ...) end
		end))
	end
	return __bobux_signal_connection(__bobux_signal_method(signal, 'Once')(signal, function(...)
		if origin then task.spawn(callback, __bobux_signal_arguments(signal, ...)) end
	end))
end
function __bobux_disconnect(connection, ...)
	if type(connection) == 'table' then
		return (connection.disconnect or connection.Disconnect)(connection, ...)
	end
	return connection:Disconnect(...)
end
function __bobux_wait_for_child(parent, name, timeout)
	if type(parent) == 'table' then return parent:WaitForChild(name, timeout) end
	local started = os.clock()
	while true do
		local child = parent:FindFirstChild(name)
		if child ~= nil then return child end
		if timeout ~= nil and os.clock() - started >= timeout then return nil end
		task.wait(0)
	end
end
local function __bobux_local_signal_wait(signal, ...)
	if typeof(signal)=='InstanceHandle' then return signal:Wait(...) end
	if type(signal) == 'table' then return signal:Wait(...) end
	local received
	local origin = coroutine.running()
	local connection = __bobux_signal_connection(__bobux_signal_method(signal, 'Once')(signal, function(...)
		if origin then received = __bobux_pack(__bobux_signal_arguments(signal, ...)) end
	end))
	while received == nil do task.wait(0) end
	return __bobux_unpack(received, 1, received.n)
end
local __bobux_signal_dispatch, __bobux_signal_context = __bobux_realm_dispatch, __bobux_context_id
if __bobux_signal_dispatch then
	local function dispatch_signal(helper, ...)
		local owner = __bobux_signal_dispatch[__bobux_signal_context()]
		if owner == nil then error('Signal API requires an active script context', 2) end
		return owner[helper](...)
	end
	function __bobux_connect(...) return dispatch_signal('__bobux_connect', ...) end
	function __bobux_once(...) return dispatch_signal('__bobux_once', ...) end
	function __bobux_signal_wait(...) return dispatch_signal('__bobux_signal_wait', ...) end
else
	__bobux_connect = __bobux_local_connect
	__bobux_once = __bobux_local_once
	__bobux_signal_wait = __bobux_local_signal_wait
end
typeof = typeof or type
function newproxy(with_metatable)
	local proxy = {}
	if with_metatable then setmetatable(proxy, {}) end
	return proxy
end
debug = debug or {}
debug.traceback = debug.traceback or function(message) return tostring(message or '') end
debug.setmemorycategory = debug.setmemorycategory or function(_category) end
table.clone = table.clone or function(source)
	local result = {}
	if source ~= nil then for key, value in pairs(source) do result[key] = value end end
	return result
end
do
	local report = __bobux_record_script_scope
	__bobux_record_script_scope = nil
	debug = table.clone(debug)
	local running, clock = coroutine.running, os.clock
	local stacks = report and setmetatable({}, {__mode = 'k'})
	local main = {}
	function debug.profilebegin(label)
		if type(label) ~= 'string' then error('debug.profilebegin expects a string', 2) end
		if not stacks then return end
		local thread = running() or main
		local stack = stacks[thread]
		if not stack then
			stack = {ignored = 0}
			stacks[thread] = stack
		end
		if #stack >= 32 then
			stack.ignored = stack.ignored + 1
			return
		end
		stack[#stack + 1] = {#label <= 240 and label or '<long label>', clock()}
	end
	function debug.profileend()
		if not stacks then return end
		local thread = running() or main
		local stack = stacks[thread]
		if not stack then return end
		if stack.ignored > 0 then
			stack.ignored = stack.ignored - 1
			return
		end
		local entry = table.remove(stack)
		if #stack == 0 then stacks[thread] = nil end
		if entry then report(entry[1], clock() - entry[2]) end
	end
end
table.clear = table.clear or function(source)
	if source ~= nil then for key in pairs(source) do source[key] = nil end end
end
table.find = table.find or function(source, needle)
	if source ~= nil then for key, value in pairs(source) do if value == needle then return key end end end
	return nil
end
table.create = table.create or function(count, value)
	local result = {}
	for index = 1, tonumber(count) or 0 do result[index] = value end
	return result
end
table.freeze = table.freeze or function(source) return source end
math.clamp = math.clamp or function(value, minimum, maximum)
	return math.max(tonumber(minimum) or 0, math.min(tonumber(maximum) or 0, tonumber(value) or 0))
end
math.round = math.round or function(value) return math.floor((tonumber(value) or 0) + 0.5) end
string.split = string.split or function(value, separator)
	value = tostring(value or '')
	separator = tostring(separator or ',')
	if separator == '' then return {value} end
	local result, start = {}, 1
	while true do
		local first, last = string.find(value, separator, start, true)
		if first == nil then table.insert(result, string.sub(value, start)); break end
		table.insert(result, string.sub(value, start, first - 1))
		start = last + 1
	end
	return result
end
"""
	var source_marker := LuauSourceDiagnostics.SOURCE_MARKER if include_source_marker else ""
	return prelude + "\n" + RobloxDataStoreRuntime.SOURCE + SHARED_DISPATCH_SETUP + "\ngame = __bobux_data_model or game\nGame, Workspace = game, workspace\n__bobux_data_model = nil\n" + source_marker + rewritten


func _rewrite_luau_compatibility(lua_code: String) -> String:
	var rewritten := lua_code.replace("%*", "%s")
	rewritten = _replace_luau_backtick_strings(rewritten)
	rewritten = _comment_multiline_luau_type_declarations(rewritten)
	var numeric_separator_regex := RegEx.new()
	if numeric_separator_regex.compile("([0-9])_([0-9])") == OK:
		# Repeat because global non-overlapping replacement of `1_000_000` may
		# leave the second separator adjacent to the first replacement.
		while numeric_separator_regex.search(rewritten) != null:
			rewritten = numeric_separator_regex.sub(rewritten, "$1$2", true)
	# Keep this grammar deliberately narrow. A broad "anything until =" pattern
	# can mistake Roblox method calls (`object:Method`) for Luau annotations and
	# silently remove whitespace from otherwise valid classic Lua sources.
	var type_atom := "(?:[A-Za-z_][A-Za-z0-9_.?]*(?:<[^>,)=\\n]+>)?(?:\\[\\])?|\\{[^}\\n]+\\})"
	var type_expression := type_atom + "(?:[\\t ]*\\|[\\t ]*" + type_atom + ")*"
	var local_type_regex := RegEx.new()
	local_type_regex.compile("^([\\t ]*local[\\t ]+[A-Za-z_][A-Za-z0-9_]*)[\\t ]*:[\\t ]*(?:" + type_expression + ")([\\t ]*=)")
	var parameter_type_regex := RegEx.new()
	parameter_type_regex.compile("([,(][\\t ]*[A-Za-z_][A-Za-z0-9_]*)[\\t ]*:[\\t ]*(?:" + type_expression + ")([,)=])")
	var vararg_type_regex := RegEx.new()
	vararg_type_regex.compile("([,(][\\t ]*\\.\\.\\.)[\\t ]*:[\\t ]*(?:" + type_expression + ")([,)=])")
	var return_type_regex := RegEx.new()
	return_type_regex.compile("(\\))[\\t ]*:[\\t ]*(?:" + type_expression + ")([\\t ]*(?:$|do|[;{]))")
	var cast_regex := RegEx.new()
	cast_regex.compile("[\\t ]*::[\\t ]*(?:" + type_expression + ")")
	var generic_function_regex := RegEx.new()
	generic_function_regex.compile("(function[\\t ]+[A-Za-z_][A-Za-z0-9_%.:]*)<[^>]+>([\\t ]*\\()")
	var compound_regex := RegEx.new()
	compound_regex.compile("^([\\t ]*)([A-Za-z_][A-Za-z0-9_.\\[\\]\\\"']*)[\\t ]*([+*/-])=[\\t ]*(.+?)(;?)[\\t ]*$")
	var generalized_for_regex := RegEx.new()
	generalized_for_regex.compile("^([\\t ]*)for[\\t ]+(.+)[\\t ]+in[\\t ]+(.+)[\\t ]+do([\\t ]*(?:--.*)?)$")
	var if_expression_regex := RegEx.new()
	if_expression_regex.compile("^(.*?return[\\t ]+)if[\\t ]+(.+)[\\t ]+then[\\t ]+(.+)[\\t ]+else[\\t ]+(.+?)([,;]?)[\\t ]*$")
	var parenthesized_if_regex := RegEx.new()
	parenthesized_if_regex.compile("\\(if[\\t ]+(.+?)[\\t ]+then[\\t ]+(.+?)[\\t ]+else[\\t ]+([A-Za-z_][A-Za-z0-9_.\\[\\]]*)\\)")
	var embedded_if_regex := RegEx.new()
	embedded_if_regex.compile("([,(=][\\t ]*)if[\\t ]+(.+?)[\\t ]+then[\\t ]+(.+?)[\\t ]+else[\\t ]+(\\\"(?:\\\\.|[^\\\"])*\\\"|'(?:\\\\.|[^'])*'|[A-Za-z_][A-Za-z0-9_.\\[\\]]*|[-+]?[0-9]+(?:\\.[0-9]+)?|true|false|nil)")
	var output: Array[String] = []
	for raw_line in rewritten.split("\n"):
		var line := str(raw_line)
		var stripped := line.strip_edges()
		if stripped.begins_with("--!strict") or stripped.begins_with("--!native") or stripped.begins_with("--!optimize"):
			output.append("-- " + stripped.trim_prefix("--!"))
			continue
		if stripped.begins_with("export type ") or stripped.begins_with("type "):
			output.append("-- Bobux ignored Luau type declaration: " + stripped)
			continue
		line = _strip_luau_function_annotations(line)
		line = _strip_luau_local_annotation(line)
		line = local_type_regex.sub(line, "$1$2", true)
		while parameter_type_regex.search(line) != null:
			line = parameter_type_regex.sub(line, "$1$2", false)
		while vararg_type_regex.search(line) != null:
			line = vararg_type_regex.sub(line, "$1$2", false)
		line = return_type_regex.sub(line, "$1$2", true)
		line = cast_regex.sub(line, "", true)
		line = generic_function_regex.sub(line, "$1$2", true)
		var compound_match := compound_regex.search(line)
		if compound_match != null:
			var lhs := compound_match.get_string(2)
			line = "%s%s = %s %s %s%s" % [
				compound_match.get_string(1), lhs, lhs, compound_match.get_string(3),
				compound_match.get_string(4), compound_match.get_string(5),
			]
		while parenthesized_if_regex.search(line) != null:
			line = parenthesized_if_regex.sub(line, "((function() if $1 then return $2 else return $3 end end)())", false)
		while embedded_if_regex.search(line) != null:
			line = embedded_if_regex.sub(line, "$1(function() if $2 then return $3 else return $4 end end)()", false)
		var if_match := if_expression_regex.search(line)
		if if_match != null:
			line = "%s(function() if %s then return %s else return %s end end)()%s" % [
				if_match.get_string(1), if_match.get_string(2), if_match.get_string(3),
				if_match.get_string(4), if_match.get_string(5),
			]
		var for_match := generalized_for_regex.search(line)
		if for_match != null:
			var iterator_expression := for_match.get_string(3).strip_edges()
			if not (
				iterator_expression.begins_with("pairs(")
				or iterator_expression.begins_with("ipairs(")
				or iterator_expression.begins_with("next,")
				or iterator_expression.begins_with("string.gmatch(")
			):
				line = "%sfor %s in pairs(%s) do%s" % [
					for_match.get_string(1), for_match.get_string(2), iterator_expression,
					for_match.get_string(4),
				]
		output.append(line)
	return preload("res://addons/roblox_studio/roblox_luau_syntax.gd").rewrite_continue("\n".join(output))


func _comment_multiline_luau_type_declarations(source: String) -> String:
	var lines := source.split("\n")
	var output: Array[String] = []
	var in_type_declaration := false
	var delimiter_depth := 0
	for line_index in range(lines.size()):
		var line := str(lines[line_index])
		var stripped := line.strip_edges()
		var starts_type := stripped.begins_with("type ") or stripped.begins_with("export type ")
		if not in_type_declaration and not starts_type:
			output.append(line)
			continue
		if not in_type_declaration:
			in_type_declaration = true
			delimiter_depth = 0
		delimiter_depth += _luau_type_delimiter_delta(line)
		var label := "-- Bobux ignored Luau type declaration: " if starts_type else "-- Bobux ignored Luau type body: "
		output.append(label + stripped)
		var next_starts_continuation := false
		if line_index + 1 < lines.size():
			var next_stripped := str(lines[line_index + 1]).strip_edges()
			next_starts_continuation = next_stripped.begins_with("|") or next_stripped.begins_with("&")
		var keeps_alias_open := stripped.ends_with("=") or stripped.ends_with("|") or stripped.ends_with("&")
		if delimiter_depth <= 0 and not keeps_alias_open and not next_starts_continuation:
			in_type_declaration = false
			delimiter_depth = 0
	return "\n".join(output)


func _luau_type_delimiter_delta(line: String) -> int:
	var depth := 0
	var quote := ""
	var escaped := false
	var index := 0
	while index < line.length():
		var character := line.substr(index, 1)
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
		elif character == "-" and index + 1 < line.length() and line.substr(index + 1, 1) == "-":
			break
		elif character == "{" or character == "(" or character == "[":
			depth += 1
		elif character == "}" or character == ")" or character == "]":
			depth -= 1
		index += 1
	return depth


func _strip_luau_function_annotations(line: String) -> String:
	var function_position := line.find("function")
	if function_position < 0:
		return line
	var open_parenthesis := line.find("(", function_position + 8)
	if open_parenthesis < 0:
		return line
	var depth := 0
	var close_parenthesis := -1
	var quote := ""
	var escaped := false
	for index in range(open_parenthesis, line.length()):
		var character := line.substr(index, 1)
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "(":
			depth += 1
		elif character == ")":
			depth -= 1
			if depth == 0:
				close_parenthesis = index
				break
	if close_parenthesis < 0:
		return line
	var parameters := line.substr(open_parenthesis + 1, close_parenthesis - open_parenthesis - 1)
	var rebuilt := line.left(open_parenthesis + 1) + _strip_luau_parameter_annotations(parameters) + ")"
	var suffix := line.substr(close_parenthesis + 1)
	if not suffix.strip_edges().begins_with(":"):
		return rebuilt + suffix
	var comment_position := suffix.find("--")
	var comment := ""
	if comment_position >= 0:
		comment = " " + suffix.substr(comment_position).strip_edges()
	var inline_body_position := suffix.find(" return ")
	if inline_body_position >= 0 and (comment_position < 0 or inline_body_position < comment_position):
		return rebuilt + suffix.substr(inline_body_position)
	return rebuilt + comment


func _strip_luau_parameter_annotations(parameters: String) -> String:
	var output: Array[String] = []
	var segment_start := 0
	var depth := 0
	var quote := ""
	var escaped := false
	for index in range(parameters.length()):
		var character := parameters.substr(index, 1)
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "(" or character == "{" or character == "[" or character == "<":
			depth += 1
		elif character == ")" or character == "}" or character == "]" or character == ">":
			depth = maxi(depth - 1, 0)
		elif character == "," and depth == 0:
			output.append(_strip_luau_parameter_segment(parameters.substr(segment_start, index - segment_start)))
			segment_start = index + 1
	output.append(_strip_luau_parameter_segment(parameters.substr(segment_start)))
	return ",".join(output)


func _strip_luau_parameter_segment(segment: String) -> String:
	var colon := segment.find(":")
	if colon < 0:
		return segment
	return segment.left(colon).rstrip(" \t")


func _strip_luau_local_annotation(line: String) -> String:
	var stripped := line.strip_edges()
	if not stripped.begins_with("local ") or stripped.begins_with("local function "):
		return line
	var local_position := line.find("local")
	var identifier_start := local_position + 5
	while identifier_start < line.length() and line.substr(identifier_start, 1) in [" ", "\t"]:
		identifier_start += 1
	var identifier_end := identifier_start
	while identifier_end < line.length():
		var character := line.substr(identifier_end, 1)
		if not (character == "_" or character.to_lower() != character.to_upper() or character.is_valid_int()):
			break
		identifier_end += 1
	var colon_position := identifier_end
	while colon_position < line.length() and line.substr(colon_position, 1) in [" ", "\t"]:
		colon_position += 1
	if colon_position >= line.length() or line.substr(colon_position, 1) != ":":
		return line
	var depth := 0
	var quote := ""
	var escaped := false
	var assignment_position := -1
	for index in range(colon_position + 1, line.length()):
		var character := line.substr(index, 1)
		if not quote.is_empty():
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
			continue
		if character == "\"" or character == "'":
			quote = character
		elif character == "(" or character == "{" or character == "[" or character == "<":
			depth += 1
		elif character == ")" or character == "}" or character == "]" or character == ">":
			depth = maxi(depth - 1, 0)
		elif character == "=" and depth == 0:
			assignment_position = index
			break
	var prefix := line.left(identifier_end)
	if assignment_position < 0:
		return prefix
	return prefix + " " + line.substr(assignment_position)


func _replace_luau_backtick_strings(source: String) -> String:
	return preload("res://addons/roblox_studio/roblox_luau_syntax.gd").interpolate(source)


func _static_script_safety_error(lua_code: String) -> String:
	var compact := lua_code.to_lower()
	if compact.contains("while true do"):
		var has_yield := compact.contains("wait(") or compact.contains("task.wait(") or compact.contains(":wait(") or compact.contains("coroutine.yield(")
		if not has_yield:
			return "Script contains an unbounded loop without a cooperative wait/yield."
	return ""


func _lua_error_message(value: Variant) -> String:
	if value == null:
		return ""
	if value is Object and (value as Object).has_method("get_message"):
		var message := str((value as Object).call("get_message")).strip_edges()
		if not message.is_empty():
			return message
		# Some bundled LuaAPI builds return a LuaError object for syntax failures
		# but omit its message. Treat the object itself as failure so Studio never
		# saves source that the runtime rejected as invalid.
		return "Luau parser returned an error without details."
	return ""


func _ensure_run_service_events() -> void:
	if not (_run_service_heartbeat is BobuxEvent):
		_run_service_heartbeat = BobuxEvent.new()
	if not (_run_service_stepped is BobuxEvent):
		_run_service_stepped = BobuxEvent.new()
	if not (_run_service_render_stepped is BobuxEvent):
		_run_service_render_stepped = BobuxEvent.new()


func _schedule_debris_item(item: Variant, lifetime: float) -> void:
	if not (item is BobuxInstance):
		return
	var wrapped := item as BobuxInstance
	if lifetime <= 0.0 or not is_inside_tree():
		wrapped.Destroy()
		return
	get_tree().create_timer(lifetime).timeout.connect(func():
		if wrapped != null:
			wrapped.Destroy()
	)


func _resolve_module_asset(asset_id: float, workspace_ref: WeakRef, is_server: bool) -> Variant:
	if not is_server:
		return RobloxAttributePolicy.error_value("require(assetId) can only be called on the server")
	if not is_finite(asset_id) or asset_id < 1.0 or asset_id > 9007199254740991.0 or floor(asset_id) != asset_id:
		return RobloxAttributePolicy.error_value("require expects a positive integer asset ID")
	var workspace := _live_node(workspace_ref.get_ref())
	var model := RobloxInstanceTree.workspace_root(workspace)
	var storage: Node = model.get_node_or_null("ServerStorage") if model != null else null
	var registry := RobloxInstanceTree.find_child(storage, "AssetModules")
	var asset := RobloxInstanceTree.find_child(registry, str(int(asset_id)))
	if asset != null and asset.get_meta("roblox_class", "") != "ModuleScript":
		asset = RobloxInstanceTree.find_child(asset, "MainModule")
	if asset == null or asset.get_meta("roblox_class", "") != "ModuleScript":
		return RobloxAttributePolicy.error_value("Module asset %d is unavailable in this place" % int(asset_id))
	return BobuxInstance.wrap(asset)


func _module_source_for_runtime(module_variant: Variant) -> Dictionary:
	# Keep functions, metatables, cyclic class tables and dependencies inside the
	# caller's Lua state. Converting module return tables to Godot Variants loses
	# identity and recursively walks class tables until the native bridge crashes.
	if module_variant is int or module_variant is float:
		return {"error": "Asset-ID require is unavailable (%s)." % str(module_variant)}
	if not (module_variant is BobuxInstance) or not is_instance_valid(module_variant.node):
		return {"error": "require expects a ModuleScript instance, got %s." % ("nil" if module_variant == null else type_string(typeof(module_variant)))}
	var module_node: Node = module_variant.node
	if str(module_node.get_meta("roblox_class", "")) != "ModuleScript":
		return {"error": "require expects a ModuleScript instance."}
	var source := str(module_node.get_meta("code", module_node.get_meta("lua_source", "")))
	if source.to_utf8_buffer().size() > MAX_SCRIPT_SOURCE_BYTES:
		return {"error": "ModuleScript exceeds the source size limit."}
	return {
		"name": str(module_node.get_path()) if module_node.is_inside_tree() else str(module_node.name),
		"source": _prepare_lua_body(source),
	}


func _require_module(module_variant: Variant, context_node: Node, options: Dictionary) -> Variant:
	if not (module_variant is BobuxInstance):
		return module_variant
	var module := module_variant as BobuxInstance
	if not is_instance_valid(module.node):
		return null
	var cache_key := str(module.node.get_meta("roblox_ref", module.node.get_instance_id()))
	if _module_cache.has(cache_key):
		return _module_cache[cache_key]
	if _module_loading.has(cache_key):
		if not _module_cycle_warnings.has(cache_key):
			_module_cycle_warnings[cache_key] = true
			push_warning("[LuaScriptEngine] Circular ModuleScript require stopped at '%s'." % module.node.name)
		return null
	if _module_loading.size() >= MAX_MODULE_REQUIRE_DEPTH:
		push_warning("[LuaScriptEngine] ModuleScript require depth exceeded %d at '%s'." % [MAX_MODULE_REQUIRE_DEPTH, module.node.name])
		_module_cache[cache_key] = null
		return null
	var source := str(module.node.get_meta("code", module.node.get_meta("lua_source", ""))).strip_edges()
	if source.is_empty():
		_module_cache[cache_key] = null
		return null
	if _module_source_requires_another_module(source):
		var dependency_warning_key := "dependency:" + cache_key
		if not _module_cycle_warnings.has(dependency_warning_key):
			_module_cycle_warnings[dependency_warning_key] = true
			push_warning("[LuaScriptEngine] ModuleScript '%s' uses nested require and was isolated for runtime stability." % module.node.name)
		_module_cache[cache_key] = null
		return null
	if _module_source_returns_recursive_table(source):
		var recursive_warning_key := "recursive-table:" + cache_key
		if not _module_cycle_warnings.has(recursive_warning_key):
			_module_cycle_warnings[recursive_warning_key] = true
			push_warning("[LuaScriptEngine] ModuleScript '%s' returns a self-referencing table and was isolated for runtime stability." % module.node.name)
		_module_cache[cache_key] = null
		return null
	_module_loading[cache_key] = true
	var lua = ClassDB.instantiate("LuaAPI")
	if lua == null:
		_module_loading.erase(cache_key)
		_module_cache[cache_key] = null
		return null
	if lua.has_method("set_use_callables"):
		lua.set_use_callables(true)
	lua.bind_libraries(_runtime_libraries(lua))
	var coroutine = lua.new_coroutine()
	_push_runtime_bindings(coroutine, module.node, options)
	var module_source := _prepare_scheduled_lua_source(source, true)
	var module_location := LuauSourceDiagnostics.describe(coroutine, module_source, str(module.node.name), true)
	var load_error: Variant = LuauSourceDiagnostics.load_chunk(coroutine, module_source, module_location)
	var load_message: String = LuauSourceDiagnostics.diagnostic(_lua_error_message(load_error), module_location).message
	if not load_message.is_empty():
		_module_loading.erase(cache_key)
		_module_cache[cache_key] = null
		push_warning("[LuaScriptEngine] ModuleScript '%s' failed to load: %s" % [module.node.name, load_message])
		return null
	var module_runtime_id := _next_script_runtime_id
	_next_script_runtime_id += 1
	_configure_instruction_hook(coroutine, module_runtime_id)
	_runtime_resume_started_usec[module_runtime_id] = Time.get_ticks_usec()
	_runtime_budget_exceeded.erase(module_runtime_id)
	var result: Variant = coroutine.resume([])
	_runtime_resume_started_usec.erase(module_runtime_id)
	_runtime_resume_started_vm_cpu_usec.erase(module_runtime_id)
	var error_message: String = LuauSourceDiagnostics.diagnostic(_lua_error_message(result), module_location).message
	if _runtime_budget_exceeded.has(module_runtime_id):
		error_message = "ModuleScript exceeded the %.1f ms execution budget without yielding." % [float(SCRIPT_SINGLE_RESUME_TIME_LIMIT_USEC) / 1000.0]
		_runtime_budget_exceeded.erase(module_runtime_id)
	if not error_message.is_empty():
		_module_loading.erase(cache_key)
		_module_cache[cache_key] = null
		# A failed module may already have connected Lua callbacks. Retain its state
		# until Stop so those callbacks never reference a closed lua_State.
		_retained_lua_states["module:" + cache_key] = {"lua": lua, "context": module.node}
		push_warning("[LuaScriptEngine] ModuleScript '%s': %s" % [module.node.name, error_message])
		return null
	if not bool(coroutine.is_done()):
		_module_loading.erase(cache_key)
		_module_cache[cache_key] = null
		_retained_lua_states["module:" + cache_key] = {"lua": lua, "context": module.node}
		push_warning("[LuaScriptEngine] ModuleScript '%s' yielded during require; asynchronous modules are not supported." % module.node.name)
		return null
	var value: Variant = (result as Array)[0] if result is Array and not (result as Array).is_empty() else null
	_module_loading.erase(cache_key)
	_module_cache[cache_key] = value
	_retained_lua_states["module:" + cache_key] = {"lua": lua, "context": module.node}
	return value


func _module_source_requires_another_module(source: String) -> bool:
	var require_regex := RegEx.new()
	if require_regex.compile("(^|[^A-Za-z0-9_])require[\\t ]*\\(") != OK:
		return source.contains("require(")
	return require_regex.search(source) != null


func _module_source_returns_recursive_table(source: String) -> bool:
	# LuaAPI recursively converts returned tables to Variant. Classic class
	# modules commonly assign `Class.__index = Class`, creating a cycle that the
	# extension cannot currently represent and would otherwise follow forever.
	var recursive_table_regex := RegEx.new()
	if recursive_table_regex.compile("([A-Za-z_][A-Za-z0-9_]*)\\.__index[\\t ]*=[\\t ]*\\1") != OK:
		return false
	return recursive_table_regex.search(source) != null

func _configure_imported_script_realms(workspace: Node, manifest: Dictionary) -> void:
	if not is_instance_valid(workspace):
		return
	var scripts: Variant = manifest.get("scripts", [])
	var can_pool: bool = (
		str(manifest.get("format", "")) in ["binary", "xml"]
		and scripts is Array and scripts.size() >= IMPORTED_SHARED_VM_SCRIPT_COUNT
		and ClassDB.class_has_method("LuaAPI", "stage_context_global")
		and ClassDB.class_has_method("LuaCoroutine", "clear_host_context_slot")
	)
	if can_pool:
		workspace.set_meta(IMPORTED_SHARED_VM_META, true)
	elif workspace.has_meta(IMPORTED_SHARED_VM_META):
		workspace.remove_meta(IMPORTED_SHARED_VM_META)


func install_roblox_manifest(manifest_variant: Variant, context_node: Node) -> Dictionary:
	if not (manifest_variant is Dictionary):
		return {"ok": false, "error": "Manifest is not a dictionary."}
	var manifest: Dictionary = manifest_variant
	var tree: SceneTree = null
	if is_inside_tree():
		tree = get_tree()
	if tree == null and context_node != null and context_node.is_inside_tree():
		tree = context_node.get_tree()
	var main_scene: Node = tree.current_scene if tree != null else null
	if main_scene == null and context_node != null and context_node.is_inside_tree():
		main_scene = context_node.get_tree().root
	var workspace_node := _resolve_workspace_node(main_scene, context_node)
	_configure_imported_script_realms(workspace_node, manifest)
	var service_nodes := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var node_by_ref: Dictionary = {"-1": _find_roblox_data_model_for_workspace(main_scene, workspace_node)}
	_index_nodes_by_roblox_ref(workspace_node, node_by_ref)
	for service_node_variant in service_nodes.values():
		if service_node_variant is Node:
			_index_nodes_by_roblox_ref(service_node_variant as Node, node_by_ref)
	var services: Array = manifest.get("services", []) if manifest.get("services", []) is Array else []
	for service_variant in services:
		if not (service_variant is Dictionary):
			continue
		var service: Dictionary = service_variant
		var ref := str(service.get("ref", "")).strip_edges()
		var service_name := str(service.get("class", service.get("name", ""))).strip_edges()
		if ref.is_empty() or service_name.is_empty():
			continue
		var service_node: Node = service_nodes.get(service_name, null) as Node
		if service_node == null:
			service_node = _ensure_single_roblox_service(main_scene, service_name, workspace_node)
		if service_node != null:
			service_node.set_meta("roblox_ref", ref)
			service_node.set_meta("roblox_class", str(service.get("class", service_name)))
			if service.has("properties"):
				service_node.set_meta("roblox_properties", service.properties)
				_apply_manifest_properties_to_node(service_node, service.properties)
			node_by_ref[ref] = service_node
	var entries: Array[Dictionary] = []
	_append_manifest_entries(entries, manifest.get("gui", []))
	_append_manifest_entries(entries, manifest.get("tools", []))
	_append_manifest_entries(entries, manifest.get("scripts", []))
	_append_manifest_entries(entries, manifest.get("instances", []))
	_append_manifest_entries(entries, manifest.get("storage_libraries", []))
	var unique_entries: Array[Dictionary] = []
	var seen_entry_refs: Dictionary = {}
	for entry in entries:
		var entry_ref := str(entry.get("ref", "")).strip_edges()
		if not entry_ref.is_empty() and seen_entry_refs.has(entry_ref):
			continue
		if not entry_ref.is_empty():
			seen_entry_refs[entry_ref] = true
		unique_entries.append(entry)
	var pending: Array[Dictionary] = unique_entries.duplicate()
	var created := 0
	var pass_count := 0
	while not pending.is_empty() and pass_count < 32:
		var next_pending: Array[Dictionary] = []
		var progressed := false
		for entry in pending:
			var parent_node := _resolve_manifest_parent_node(entry, node_by_ref, service_nodes, main_scene)
			if parent_node == null:
				next_pending.append(entry)
				continue
			var ref := str(entry.get("ref", "")).strip_edges()
			if not ref.is_empty() and node_by_ref.has(ref):
				_restore_preview_name(node_by_ref[ref], entry)
				continue
			var node := _ensure_manifest_entry_node(parent_node, entry)
			if node != null:
				if not ref.is_empty():
					node_by_ref[ref] = node
				created += 1
				progressed = true
		if not progressed:
			break
		pending = next_pending
		pass_count += 1
	var reparented := _restore_manifest_hierarchy(manifest.get("hierarchy", []), node_by_ref)
	if is_instance_valid(workspace_node):
		workspace_node.set_meta("_bobux_manifest_refs", node_by_ref)
		RobloxNoCollision.refresh_world(workspace_node)
		RobloxSoundRuntime.refresh_installed(workspace_node)
	_ensure_local_player_nodes(
		service_nodes.get("Players", null),
		service_nodes.get("StarterGui", null),
		service_nodes.get("StarterPack", null),
		service_nodes.get("StarterPlayer", null)
	)
	return {
		"ok": true,
		"created": created,
		"pending": pending.size(),
		"reparented": reparented,
		"services": service_nodes.size()
	}

var _manifest_install_depth := 0

func install_roblox_manifest_async(manifest_variant: Variant, context_node: Node, batch_size: int = 384) -> Dictionary:
	if not (manifest_variant is Dictionary):
		return {"ok": false, "error": "Manifest is not a dictionary."}
	_manifest_install_depth += 1
	var manifest: Dictionary = manifest_variant
	var tree: SceneTree = null
	if is_inside_tree():
		tree = get_tree()
	if tree == null and context_node != null and context_node.is_inside_tree():
		tree = context_node.get_tree()
	var main_scene: Node = tree.current_scene if tree != null else null
	if main_scene == null and context_node != null and context_node.is_inside_tree():
		main_scene = context_node.get_tree().root
	var workspace_node := _resolve_workspace_node(main_scene, context_node)
	_configure_imported_script_realms(workspace_node, manifest)
	var service_nodes := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var node_by_ref: Dictionary = {"-1": _find_roblox_data_model_for_workspace(main_scene, workspace_node)}
	await _index_nodes_by_roblox_ref_async(workspace_node, node_by_ref, tree, maxi(batch_size, 32))
	for service_node_variant in service_nodes.values():
		if service_node_variant is Node and service_node_variant != workspace_node:
			await _index_nodes_by_roblox_ref_async(service_node_variant as Node, node_by_ref, tree, maxi(batch_size, 32))
	var services: Array = manifest.get("services", []) if manifest.get("services", []) is Array else []
	for service_variant in services:
		if not (service_variant is Dictionary):
			continue
		var service: Dictionary = service_variant
		var ref := str(service.get("ref", "")).strip_edges()
		var service_name := str(service.get("class", service.get("name", ""))).strip_edges()
		if ref.is_empty() or service_name.is_empty():
			continue
		var service_node: Node = service_nodes.get(service_name, null) as Node
		if service_node == null:
			service_node = _ensure_single_roblox_service(main_scene, service_name, workspace_node)
		if service_node != null:
			service_node.set_meta("roblox_ref", ref)
			service_node.set_meta("roblox_class", str(service.get("class", service_name)))
			if service.has("properties"):
				service_node.set_meta("roblox_properties", service.properties)
				_apply_manifest_properties_to_node(service_node, service.properties)
			node_by_ref[ref] = service_node

	var entries: Array[Dictionary] = []
	_append_manifest_entries(entries, manifest.get("gui", []))
	_append_manifest_entries(entries, manifest.get("tools", []))
	_append_manifest_entries(entries, manifest.get("scripts", []))
	_append_manifest_entries(entries, manifest.get("instances", []))
	_append_manifest_entries(entries, manifest.get("storage_libraries", []))
	var unique_entries: Array[Dictionary] = []
	var seen_entry_refs: Dictionary = {}
	for entry in entries:
		var entry_ref := str(entry.get("ref", "")).strip_edges()
		if not entry_ref.is_empty() and seen_entry_refs.has(entry_ref):
			continue
		if not entry_ref.is_empty():
			seen_entry_refs[entry_ref] = true
		unique_entries.append(entry)

	# Build the dependency queue once. The old multi-pass installer scanned every
	# unresolved entry again after each hierarchy level and each creation also
	# scanned every sibling under its parent. Real places with thousands of
	# objects therefore degraded toward O(n^2) and appeared to freeze Studio.
	var entry_by_ref: Dictionary = {}
	var waiting_by_parent_ref: Dictionary = {}
	var ready: Array[Dictionary] = []
	var anonymous_entries: Array[Dictionary] = []
	for entry in unique_entries:
		var entry_ref := str(entry.get("ref", "")).strip_edges()
		if entry_ref.is_empty():
			anonymous_entries.append(entry)
			continue
		entry_by_ref[entry_ref] = entry
	for entry in unique_entries:
		var entry_ref := str(entry.get("ref", "")).strip_edges()
		if node_by_ref.has(entry_ref):
			if str(entry.get("class", "")) in ["Script", "LocalScript", "ModuleScript"]:
				_apply_manifest_entry_metadata(node_by_ref[entry_ref], entry)
			else:
				_restore_preview_name(node_by_ref[entry_ref], entry)
		if entry_ref.is_empty() or node_by_ref.has(entry_ref):
			continue
		var parent_ref := str(entry.get("parent_ref", "")).strip_edges()
		if parent_ref.is_empty() or node_by_ref.has(parent_ref):
			ready.append(entry)
		elif entry_by_ref.has(parent_ref):
			var waiting: Array = waiting_by_parent_ref.get(parent_ref, [])
			waiting.append(entry)
			waiting_by_parent_ref[parent_ref] = waiting
	var created := 0
	var processed_since_yield := 0
	var safe_batch_size := maxi(batch_size, 32)
	var slice_started := Time.get_ticks_usec()
	var ready_index := 0
	while ready_index < ready.size():
		var entry: Dictionary = ready[ready_index]
		ready_index += 1
		var ref := str(entry.get("ref", "")).strip_edges()
		if not node_by_ref.has(ref):
			var parent_node := _resolve_manifest_parent_node(entry, node_by_ref, service_nodes, main_scene)
			if parent_node != null:
				var node := _ensure_manifest_entry_node(parent_node, entry)
				if node != null:
					node_by_ref[ref] = node
					created += 1
					var children: Array = waiting_by_parent_ref.get(ref, [])
					for child_entry in children:
						if child_entry is Dictionary:
							ready.append(child_entry as Dictionary)
					waiting_by_parent_ref.erase(ref)
		processed_since_yield += 1
		if tree != null and processed_since_yield >= safe_batch_size:
			processed_since_yield = 0
			if Time.get_ticks_usec() - slice_started >= 3000:
				await tree.process_frame
				slice_started = Time.get_ticks_usec()
	for entry in anonymous_entries:
		var parent_node := _resolve_manifest_parent_node(entry, node_by_ref, service_nodes, main_scene)
		if parent_node != null and _ensure_manifest_entry_node(parent_node, entry) != null:
			created += 1
		processed_since_yield += 1
		if tree != null and processed_since_yield >= safe_batch_size:
			processed_since_yield = 0
			if Time.get_ticks_usec() - slice_started >= 3000:
				await tree.process_frame
				slice_started = Time.get_ticks_usec()
	var pending_count := 0
	for ref in entry_by_ref:
		if not node_by_ref.has(ref): pending_count += 1
	var hierarchy_result := await _restore_manifest_hierarchy_async(
		manifest.get("hierarchy", []), node_by_ref, tree, safe_batch_size
	)
	if is_instance_valid(workspace_node): workspace_node.set_meta("_bobux_manifest_refs", node_by_ref)
	_manifest_install_depth -= 1
	RobloxNoCollision.refresh_world(workspace_node)
	RobloxSoundRuntime.refresh_installed(workspace_node)
	_ensure_local_player_nodes(service_nodes.get("Players", null), service_nodes.get("StarterGui", null), service_nodes.get("StarterPack", null), service_nodes.get("StarterPlayer", null))
	return {
		"ok": true,
		"created": created,
		"pending": pending_count,
		"reparented": int(hierarchy_result.get("reparented", 0)),
		"services": service_nodes.size(),
		"batched": true,
	}

func _restore_manifest_hierarchy_async(raw_hierarchy: Variant, node_by_ref: Dictionary, tree: SceneTree,
		batch_size: int) -> Dictionary:
	if not (raw_hierarchy is Array):
		return {"reparented": 0}
	var reparented := 0
	var processed := 0
	var slice_started := Time.get_ticks_usec()
	for edge_variant in raw_hierarchy:
		if edge_variant is Dictionary:
			var edge := edge_variant as Dictionary
			var child_ref := str(edge.get("child", "")).strip_edges()
			var parent_ref := str(edge.get("parent", "")).strip_edges()
			if node_by_ref.has(child_ref) and node_by_ref.has(parent_ref):
				var child := _live_node(node_by_ref[child_ref])
				var parent := _live_node(node_by_ref[parent_ref])
				if child != null and parent != null and child != parent and child.get_parent() != parent and not child.is_ancestor_of(parent) and not bool(child.get_meta("bobux_workspace_alias", false)):
					child.reparent(parent, true)
					reparented += 1
		processed += 1
		if tree != null and processed >= batch_size:
			processed = 0
			if Time.get_ticks_usec() - slice_started >= 3000:
				await tree.process_frame
				slice_started = Time.get_ticks_usec()
	return {"reparented": reparented}

func _restore_manifest_hierarchy(raw_hierarchy: Variant, node_by_ref: Dictionary) -> int:
	if not (raw_hierarchy is Array):
		return 0
	var reparented := 0
	for edge_variant in raw_hierarchy:
		if not (edge_variant is Dictionary):
			continue
		var edge := edge_variant as Dictionary
		var child_ref := str(edge.get("child", "")).strip_edges()
		var parent_ref := str(edge.get("parent", "")).strip_edges()
		if child_ref.is_empty() or parent_ref.is_empty():
			continue
		if not node_by_ref.has(child_ref) or not node_by_ref.has(parent_ref):
			continue
		var child := node_by_ref[child_ref] as Node
		var parent := node_by_ref[parent_ref] as Node
		if child == null or parent == null or child == parent or child.get_parent() == parent:
			continue
		# Workspace aliases belong to the native scene; only their Lua parent is game.
		if child.is_ancestor_of(parent) or bool(child.get_meta("bobux_workspace_alias", false)):
			continue
		child.reparent(parent, true)
		reparented += 1
	return reparented

func _append_manifest_entries(out: Array[Dictionary], raw_entries: Variant) -> void:
	if not (raw_entries is Array):
		return
	for entry_variant in raw_entries:
		if entry_variant is Dictionary:
			# Manifest entries are immutable during installation. Keeping references
			# avoids cloning thousands of nested property dictionaries twice.
			out.append(entry_variant as Dictionary)

func _restore_preview_name(node: Node, entry: Dictionary) -> void:
	# A V2 light preview already holds the physical pose, not a second Roblox
	# object. Hydrate only matching typed records, never an authored namesake.
	if node is Light3D and _v2_light_preview_ref(node) == str(entry.get("ref", "")) and \
			not str(entry.get("ref", "")).is_empty() and entry.get("class") == node.get_meta("roblox_class", ""):
		var pose := (node as Light3D).transform
		_apply_manifest_entry_metadata(node, {"ref": entry.ref, "class": entry["class"],
			"name": entry.get("name", node.name), "properties": entry.get("properties", {})})
		(node as Light3D).transform = pose
		return
	# Flat preview imports can have duplicate Godot names before their Roblox
	# parents are installed. Recover the authored name from older previews.
	if node.has_meta("runtime_object_data") and not node.has_meta("Name") and entry.has("name"):
		node.set_meta("Name", str(entry.name))
	if node is MeshInstance3D:
		var props: Variant = entry.get("properties", {})
		if props is Dictionary and props.has(ManifestBxms.MANIFEST_KEY):
			_apply_verified_manifest_mesh(node, props, node)


func _resolve_manifest_parent_node(entry: Dictionary, node_by_ref: Dictionary, service_nodes: Dictionary, main_scene: Node) -> Node:
	var parent_ref := str(entry.get("parent_ref", "")).strip_edges()
	if not parent_ref.is_empty():
		if node_by_ref.has(parent_ref):
			return node_by_ref[parent_ref] as Node
		# Do not flatten children into a fallback service while their exact parent
		# is still waiting later in the manifest. The multi-pass installer will
		# retry after Model/Folder/Script/Tool dependencies are created.
		return null
	var service_name := str(entry.get("service_name", "")).strip_edges()
	if service_name.is_empty():
		service_name = str(entry.get("root_name", "")).strip_edges()
	if service_name.is_empty():
		service_name = str(entry.get("root_class", "")).strip_edges()
	if service_name.is_empty():
		service_name = _default_service_for_manifest_class(str(entry.get("class", "")))
	if service_nodes.has(service_name):
		return service_nodes[service_name] as Node
	if not service_name.is_empty():
		return _ensure_single_roblox_service(main_scene, service_name, service_nodes.get("Workspace", null))
	return null

func _default_service_for_manifest_class(roblox_class: String) -> String:
	if roblox_class in ["ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame"]:
		return "StarterGui"
	if roblox_class == "Tool":
		return "StarterPack"
	if roblox_class in ["Script", "ModuleScript"]:
		return "ServerScriptService"
	if roblox_class == "LocalScript":
		return "StarterGui"
	return "ReplicatedStorage"

func _ensure_manifest_entry_node(parent_node: Node, entry: Dictionary) -> Node:
	if parent_node == null:
		return null
	var ref := str(entry.get("ref", "")).strip_edges()
	# Ref-bearing entries are already globally indexed by the caller. Anonymous
	# authored nodes are reconciled by their safe name below.
	var clean_name := _safe_manifest_node_name(str(entry.get("name", entry.get("class", "Instance"))))
	var existing := parent_node.get_node_or_null(clean_name)
	if existing != null and (ref.is_empty() or str(existing.get_meta("roblox_ref", "")).is_empty()):
		_apply_manifest_entry_metadata(existing, entry, _trusted_local_manifest_mesh_folder(parent_node), parent_node)
		return existing
	var node := _create_manifest_entry_node(entry)
	node.name = clean_name
	_apply_manifest_entry_metadata(node, entry, _trusted_local_manifest_mesh_folder(parent_node), parent_node)
	parent_node.add_child(node)
	if node is MeshInstance3D:
		preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").hide_logical_geometry(node)
	return node

func _create_manifest_entry_node(entry: Dictionary) -> Node:
	var roblox_class := str(entry.get("class", "Instance")).strip_edges()
	if bool(entry.get("properties", {}).get("BobuxDeferredGeometry", false)):
		var part := MeshInstance3D.new()
		part.add_to_group("studio_parts")
		return part
	return RobloxDataModelClass.create_instance(roblox_class, str(entry.get("name", roblox_class)))

func _trusted_local_manifest_mesh_folder(parent: Node) -> String:
	# Only an actual selected map runtime root sets this metadata. Native
	# metadata received by ImportedPlaceNetwork has no local-folder authority.
	var current := parent
	while current != null:
		if current.has_meta("bobux_map_asset_folder"):
			return str(current.get_meta("bobux_map_asset_folder", ""))
		current = current.get_parent()
	return ""

func _verified_manifest_mesh_scope(origin: Node) -> Node:
	# Workspace and its sibling DataModel service tree share the same verified
	# map cache through their native scoped alias, never a global map ID.
	var current := origin
	while current != null:
		if current.has_meta(ManifestBxms.CACHE_META): return current
		if current is RobloxDataModelClass:
			var workspace: Node = current.get_workspace()
			if is_instance_valid(workspace) and workspace.has_meta(ManifestBxms.CACHE_META): return workspace
		current = current.get_parent()
	return null

func _apply_verified_manifest_mesh(node: MeshInstance3D, props: Dictionary, origin: Node) -> bool:
	var id: Variant = props.get(ManifestBxms.MANIFEST_KEY)
	var scope := _verified_manifest_mesh_scope(origin)
	var cache: Dictionary = scope.get_meta(ManifestBxms.CACHE_META, {}) if is_instance_valid(scope) else {}
	var mesh: Variant = cache.get(id) if id is String else null
	if not mesh is ArrayMesh or not str(props.get("BobuxMeshResource", "")).is_empty():
		node.set_meta("bobux_bxms_rejected", true)
		node.set_meta("can_collide", false)
		node.set_meta("CanQuery", false)
		node.visible = false
		node.mesh = null
		var adapter := node.get_node_or_null("RobloxPartPhysics")
		if adapter != null and adapter.has_method("refresh_properties"): adapter.refresh_properties()
		return false
	node.material_override = null
	for i in node.get_surface_override_material_count(): node.set_surface_override_material(i, null)
	node.mesh = mesh
	node.set_meta(ManifestBxms.KEY, id)
	node.set_meta("roblox_mesh_applied", true)
	if node.has_meta("bobux_bxms_rejected"):
		node.remove_meta("bobux_bxms_rejected")
		node.visible = not bool(props.get("BobuxTemplateOnly", false))
	return true

func _apply_manifest_entry_metadata(node: Node, entry: Dictionary, trusted_local_folder: String = "", resource_scope: Node = null) -> void:
	if entry.has("source"):
		preload("res://addons/roblox_runtime/roblox_archive_compatibility.gd").upgrade(entry)
	var roblox_class := str(entry.get("class", "Instance")).strip_edges()
	node.set_meta("roblox_ref", str(entry.get("ref", "")).strip_edges())
	node.set_meta("roblox_class", roblox_class)
	node.set_meta("Name", str(entry.get("name", node.name)))
	DeferredPartProperties.bind_record(node, entry)
	if entry.has("properties") and entry["properties"] is Dictionary:
		var properties: Dictionary = entry["properties"]
		if node is MeshInstance3D and bool(properties.get("BobuxDeferredGeometry", false)):
			# Storage holds tens of thousands of unmaterialized parts in some
			# imported maps. The manifest and their snapshots share the record
			# until a property setter replaces it.
			properties.make_read_only()
		else:
			properties = properties.duplicate(false)
		if roblox_class == "Model" and node is Node3D and not node is MeshInstance3D:
			preload("res://addons/roblox_runtime/roblox_model_pivot_wire.gd").hydrate(node, properties)
		node.set_meta("roblox_properties", properties)
		if properties.has("Value"):
			node.set_meta("Value", properties.get("Value"))
		_apply_manifest_properties_to_node(node, properties, trusted_local_folder, resource_scope)
		if node.has_meta("_bobux_live_gui_projection"):
			preload("res://addons/roblox_runtime/roblox_live_gui.gd").source_changed(node)
	if entry.has("source"):
		node.add_to_group("bobux_scripts")
		node.add_to_group("imported_roblox_scripts")
		node.set_meta("script_type", roblox_class)
		node.set_meta("lua_source", str(entry.get("source", "")))
		node.set_meta("code", str(entry.get("source", "")))
		var script_props:Dictionary=node.get_meta("roblox_properties",{})
		node.set_meta("disabled", bool(entry.get("disabled", script_props.get("Disabled",not bool(script_props.get("Enabled",true))))))
	for key in ["original_source", "compatibility_upgrade", "compatibility_source_sha256"]:
		if entry.has(key): node.set_meta(key, entry[key])
	if entry.has("source_length"):
		node.set_meta("source_length", int(entry.get("source_length", 0)))
	if roblox_class in ["Tool", "HopperBin"]:
		node.add_to_group("roblox_tools")
		node.set_meta("inventory_source", true)
	if roblox_class in ["ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame"]:
		node.add_to_group("roblox_gui_objects")
	if roblox_class in ["RemoteEvent", "BindableEvent", "RemoteFunction", "BindableFunction"]:
		node.add_to_group("roblox_remotes")
	if roblox_class == "ClickDetector":
		node.add_to_group("roblox_click_detectors")
	if roblox_class == "ProximityPrompt":
		node.add_to_group("roblox_proximity_prompts")
	if roblox_class.ends_with("Value"):
		node.add_to_group("roblox_value_objects")


func _apply_manifest_properties_to_node(node: Node, properties: Dictionary, trusted_local_folder: String = "", resource_scope: Node = null) -> void:
	for attribute in properties.get("Attributes", {}):
		preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").mirror_value(node,str(attribute),preload("res://addons/roblox_runtime/roblox_attribute_codec.gd").decode(properties.Attributes[attribute]))
	if node.has_method("refresh_selection"):
		if node.has_meta("Adornee"): node.remove_meta("Adornee")
		node.refresh_selection()
		return
	if node.get_meta("roblox_class", "") in RobloxVelocityMover.CLASSES:
		# Older imports can already have a preview node with the matching ref.
		if node.get_script() == null: node.set_script(RobloxVelocityMover)
		if node.get_script() == RobloxVelocityMover: node.refresh_mover()
		return
	if node.get_meta("roblox_class", "") == "HingeConstraint":
		if node.get_script() == null: node.set_script(RobloxHingeConstraint)
		if node.get_script() == RobloxHingeConstraint: node.refresh_hinge()
		return
	if node.get_meta("roblox_class", "") == "NoCollisionConstraint":
		if node.get_script() == null: node.set_script(RobloxNoCollision)
		if node.get_script() == RobloxNoCollision:
			node.add_to_group(RobloxNoCollision.GROUP)
			node.refresh_constraint()
		return
	if node.get_meta("roblox_class", "") == "SurfaceAppearance":
		RobloxSurfaceAppearance.configure(node)
		return
	if node.has_method("refresh_face"):
		# A new manifest/snapshot is authoritative. Old proxy metadata must not
		# shadow its newly installed properties after replication or hydration.
		for key in preload("res://addons/roblox_runtime/roblox_face_texture.gd").KEYS:
			if key=="LocalTransparencyModifier": continue
			if node.has_meta(key): node.remove_meta(key)
		node.refresh_face()
		return
	if node is Node3D and not bool(node.get_meta("bobux_workspace_alias", false)):
		var node_3d := node as Node3D
		# Set one complete basis. Setting rotation while an imported template has
		# zero scale normalizes zero vectors and can poison the next physics pose.
		var position_ := _vector3_from_manifest_value(properties.get("BobuxPosition", properties.get("Position", [0.0, 0.0, 0.0])), node_3d.position)
		var rotation_ := _vector3_from_manifest_value(properties.get("BobuxRotation", properties.get("Rotation", [0.0, 0.0, 0.0])), Vector3.ZERO) * PI / 180.0
		var scale_ := _vector3_from_manifest_value(properties.get("BobuxSize", properties.get("Size", [1.0, 1.0, 1.0])), Vector3.ONE)
		if position_.is_finite() and rotation_.is_finite() and scale_.is_finite():
			node_3d.transform = Transform3D(Basis.from_euler(rotation_).scaled_local(scale_), position_)
		if bool(properties.get("BobuxTemplateOnly", false)):
			node_3d.visible = false
	if node is Camera3D:
		node.fov = clampf(float(properties.get("FieldOfView", 70.0)), 1.0, 120.0)
	if node is MeshInstance3D:
		node.set_meta("anchored", bool(properties.get("Anchored", true)))
		node.set_meta("can_collide", bool(properties.get("CanCollide", true)))
		node.set_meta("transparency", float(properties.get("Transparency", 0.0)))
		node.set_meta("bobux_deferred_geometry", bool(properties.get("BobuxDeferredGeometry", false)) or bool(properties.get("BobuxTemplateOnly", false)))
		var typed_mesh := properties.has(ManifestBxms.MANIFEST_KEY)
		if typed_mesh:
			_apply_verified_manifest_mesh(node as MeshInstance3D, properties, resource_scope if resource_scope != null else node)
		elif not bool(properties.get("BobuxDeferredGeometry", false)):
			_apply_manifest_part_appearance(node as MeshInstance3D, properties)
		var mesh_path := str(properties.get("BobuxMeshResource", ""))
		var native_allowed := not typed_mesh and preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").native_mesh_allowed(mesh_path, trusted_local_folder)
		if not mesh_path.is_empty() and not native_allowed:
			# Do not interpret native cloud resources or arbitrary paths. A
			# verified inert mesh already attached to this node stays intact.
			node.set_meta("bobux_native_mesh_rejected", true)
		if native_allowed and FileAccess.file_exists(mesh_path):
			var mesh: Variant = ResourceLoader.load(mesh_path)
			if mesh is Mesh:
				preload("res://addons/roblox_runtime/roblox_shader_cache.gd").share_mesh_programs(mesh)
				# Published geometry, textures and shaders are immutable assets.
				# Instance appearance is isolated by material/surface overrides.
				# Deep-copying here undid the loader's resource sharing on every
				# network snapshot and compiled one shader per repeated prop.
				preload("res://addons/roblox_runtime/roblox_bundled_mesh.gd").apply(node, mesh)
				node.set_meta("bobux_mesh_resource_asset", mesh_path)
				node.set_meta("roblox_mesh_applied", true)
	if node is GPUParticles3D:
		preload("res://addons/roblox_runtime/roblox_particles.gd").configure(node)
	if node is Light3D:
		(node as Light3D).light_color = _color_from_manifest_value(properties.get("Color"), (node as Light3D).light_color)
		(node as Light3D).light_energy = maxf(0.0, float(properties.get("Brightness", (node as Light3D).light_energy)))
		(node as Light3D).visible = bool(properties.get("Enabled", true))
		var scale_factor: float = BobuxInstance.wrap(node)._stud_scale()
		if node is OmniLight3D: (node as OmniLight3D).omni_range = maxf(0.0, float(properties.get("Range", 8.0))) * scale_factor
		elif node is SpotLight3D:
			(node as SpotLight3D).spot_range = maxf(0.0, float(properties.get("Range", 8.0))) * scale_factor
			var cone: Variant = properties.get("Angle")
			if (cone is float or cone is int) and is_finite(float(cone)):
				(node as SpotLight3D).spot_angle = clampf(float(cone), 0.0, 180.0) * 0.5
	if node is AudioStreamPlayer3D or node.get_meta("roblox_class", "") == "Sound":
		preload("res://addons/roblox_runtime/roblox_sound_runtime.gd").configure(node)

	if node is Control:
		var control := node as Control
		var roblox_class := str(node.get_meta("roblox_class", ""))
		if roblox_class not in ["ScreenGui", "SurfaceGui", "BillboardGui", "CanvasGroup"]:
			control.position = _udim2_offset_from_manifest(properties.get("Position", {}), control.position)
			control.size = _udim2_offset_from_manifest(properties.get("Size", {}), control.size)
		control.visible = bool(properties.get("Visible", properties.get("Enabled", true)))
		control.z_index = clampi(int(properties.get("ZIndex", 0)), -4096, 4096)
		control.rotation_degrees = float(properties.get("Rotation", 0.0))
	if node is Label:
		(node as Label).text = str(properties.get("Text", ""))
	elif node is Button:
		(node as Button).text = str(properties.get("Text", node.name))
	elif node is LineEdit:
		(node as LineEdit).text = str(properties.get("Text", ""))


var _manifest_material_cache := preload("res://addons/rbxl_importer/material_cache.gd").new()


func release_client_manifest_material_cache() -> void:
	# Main has retired its scene. Drop only the lookup references: extant
	# MeshInstance3D overrides and shared material resources remain owned by
	# their live nodes. No RID is explicitly freed or mutated.
	_manifest_material_cache.clear()


func _apply_manifest_part_appearance(mesh_instance: MeshInstance3D, properties: Dictionary) -> void:
	var material := mesh_instance.material_override as StandardMaterial3D
	var raw_color: Variant = properties.get(
		"Color",
		properties.get("Color3", properties.get("Color3uint8", null))
	)
	if raw_color == null and properties.has("BrickColor"):
		raw_color = _brick_color_from_variant(properties.get("BrickColor"))
	var color := _color_from_manifest_value(raw_color, material.albedo_color if material else Color(0.639, 0.635, 0.647))
	mesh_instance.set_meta("bobux_color", color)
	var surface_props := properties.duplicate(false)
	surface_props["BobuxStudScale"] = BobuxInstance.stud_scale_for(mesh_instance)
	var imported := _manifest_material_cache.get_part_material_with_color(surface_props, color, str(mesh_instance.get_meta("roblox_class", "Part")))
	# MeshPart textures are usually stored on the Mesh's individual surfaces,
	# not on MeshInstance3D.material_override. Assigning the Part material as a
	# global override hides those surface materials (the network replica then
	# looks white/untextured). Keep each authored surface and apply the Roblox
	# part tint/transparency to a per-surface copy instead.
	var has_authored_surface_material := false
	var authored_override: Material = null
	if mesh_instance.has_meta("bobux_manifest_original_override"):
		authored_override = mesh_instance.get_meta("bobux_manifest_original_override") as Material
	elif mesh_instance.material_override != null and not mesh_instance.has_meta("bobux_manifest_part_override"):
		authored_override = mesh_instance.material_override
		mesh_instance.set_meta("bobux_manifest_original_override", authored_override)
	if authored_override != null:
		# An explicit per-instance material override is authored content too. Keep
		# its maps, and retain the source so repeated metadata refreshes do not
		# multiply the color tint more than once.
		has_authored_surface_material = true
		var target_override := authored_override.duplicate(false) as Material
		if target_override is StandardMaterial3D:
			var standard := target_override as StandardMaterial3D
			var source_color := standard.albedo_color if standard.albedo_texture != null else Color.WHITE
			standard.albedo_color = Color(
				source_color.r * imported.albedo_color.r,
				source_color.g * imported.albedo_color.g,
				source_color.b * imported.albedo_color.b,
				imported.albedo_color.a
			)
			standard.transparency = imported.transparency
			if standard.next_pass == null:
				standard.next_pass = imported.next_pass
			standard.set_meta("bobux_manifest_part_material", true)
		mesh_instance.material_override = target_override
		mesh_instance.set_meta("bobux_manifest_part_override", true)
	else:
		var surface_count := mesh_instance.mesh.get_surface_count() if mesh_instance.mesh != null else 0
		for surface_index in range(surface_count):
			var source: Material = mesh_instance.get_surface_override_material(surface_index)
			if source == null or bool(source.get_meta("bobux_manifest_part_material", false)):
				source = mesh_instance.mesh.surface_get_material(surface_index)
			if source == null or bool(source.get_meta("bobux_manifest_part_material", false)):
				continue
			has_authored_surface_material = true
			# Shallow duplication preserves shared texture resources and avoids
			# copying large map images once for every instance.
			var target := source.duplicate(false) as Material
			if target is StandardMaterial3D:
				var standard := target as StandardMaterial3D
				var source_color := standard.albedo_color if standard.albedo_texture != null else Color.WHITE
				standard.albedo_color = Color(
					source_color.r * imported.albedo_color.r,
					source_color.g * imported.albedo_color.g,
					source_color.b * imported.albedo_color.b,
					imported.albedo_color.a
				)
				standard.transparency = imported.transparency
				if standard.next_pass == null:
					standard.next_pass = imported.next_pass
				standard.set_meta("bobux_manifest_part_material", true)
			mesh_instance.set_surface_override_material(surface_index, target)
	if has_authored_surface_material and authored_override == null:
		# Remove only an override generated by this method. Preserve explicit
		# texture overrides supplied by the importer or author.
		if mesh_instance.has_meta("bobux_manifest_part_override"):
			mesh_instance.material_override = null
			mesh_instance.remove_meta("bobux_manifest_part_override")
	elif not has_authored_surface_material:
		# Plain Parts have no per-surface materials, so they still use the mapped
		# Roblox material override (including studs/texture scale).
		if material == null or mesh_instance.has_meta("bobux_manifest_part_override"):
			mesh_instance.material_override = imported
			mesh_instance.material_override.set_meta("bobux_manifest_part_material", true)
			mesh_instance.set_meta("bobux_manifest_part_override", true)
	_manifest_material_cache.sync_texture_scale(mesh_instance, BobuxInstance.stud_scale_for(mesh_instance))
	mesh_instance.set_meta("anchored", bool(properties.get("Anchored", true)))
	mesh_instance.set_meta("can_collide", bool(properties.get("CanCollide", true)))
	mesh_instance.set_meta("transparency", float(properties.get("Transparency", 0.0)))


func _color_from_manifest_value(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value
	if value is Array and (value as Array).size() >= 3:
		var array := value as Array
		var divisor := 255.0 if maxf(float(array[0]), maxf(float(array[1]), float(array[2]))) > 1.0 else 1.0
		return Color(float(array[0]) / divisor, float(array[1]) / divisor, float(array[2]) / divisor, fallback.a)
	if value is Dictionary:
		var data := value as Dictionary
		var red := float(data.get("r", data.get("R", fallback.r)))
		var green := float(data.get("g", data.get("G", fallback.g)))
		var blue := float(data.get("b", data.get("B", fallback.b)))
		var divisor := 255.0 if maxf(red, maxf(green, blue)) > 1.0 else 1.0
		return Color(red / divisor, green / divisor, blue / divisor, fallback.a)
	return fallback


func _vector3_from_manifest_value(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		var array := value as Array
		if _is_manifest_number(array[0]) and _is_manifest_number(array[1]) and _is_manifest_number(array[2]):
			return Vector3(_manifest_float(array[0], fallback.x), _manifest_float(array[1], fallback.y), _manifest_float(array[2], fallback.z))
		return fallback
	if value is Dictionary:
		var data := value as Dictionary
		var x_value: Variant = data.get("x", data.get("X", fallback.x))
		var y_value: Variant = data.get("y", data.get("Y", fallback.y))
		var z_value: Variant = data.get("z", data.get("Z", fallback.z))
		if _is_manifest_number(x_value) and _is_manifest_number(y_value) and _is_manifest_number(z_value):
			return Vector3(_manifest_float(x_value, fallback.x), _manifest_float(y_value, fallback.y), _manifest_float(z_value, fallback.z))
	return fallback


func _is_manifest_number(value: Variant) -> bool:
	if value is int or value is float:
		return true
	return value is String and str(value).strip_edges().is_valid_float()


func _manifest_float(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and str(value).strip_edges().is_valid_float():
		return str(value).to_float()
	return fallback


func _udim2_offset_from_manifest(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if not (value is Dictionary):
		return fallback
	var data := value as Dictionary
	var x_value: Variant = data.get("x", data.get("X", {}))
	var y_value: Variant = data.get("y", data.get("Y", {}))
	return Vector2(_udim_offset_component(x_value, fallback.x), _udim_offset_component(y_value, fallback.y))


func _udim_offset_component(value: Variant, fallback: float) -> float:
	if value is Dictionary:
		return float((value as Dictionary).get("offset", (value as Dictionary).get("Offset", fallback)))
	if value is Array and (value as Array).size() >= 2:
		return float(value[1])
	if value is float or value is int:
		return float(value)
	return fallback


func _v2_light_preview_ref(node: Light3D) -> String:
	var record: Variant = node.get_meta("runtime_object_data", {})
	if not record is Dictionary or record.get("origin") != "bobux.rbxl.v2.light":
		return ""
	var kind := str(record.get("class", ""))
	if kind != node.get_meta("roblox_class", ""):
		return ""
	if not ((node is OmniLight3D and kind in ["PointLight", "SurfaceLight"]) or (node is SpotLight3D and kind == "SpotLight")):
		return ""
	return str(record.get("roblox_ref", "")).strip_edges()


func _index_nodes_by_roblox_ref(root_node: Node, out: Dictionary) -> void:
	if root_node == null:
		return
	var ref := str(root_node.get_meta("roblox_ref", "")).strip_edges()
	if not ref.is_empty():
		out[ref] = root_node
	elif root_node is Light3D:
		ref = _v2_light_preview_ref(root_node)
		if not ref.is_empty() and not out.has(ref):
			out[ref] = root_node
	for child in root_node.get_children():
		_index_nodes_by_roblox_ref(child, out)


func _index_nodes_by_roblox_ref_async(root_node: Node, out: Dictionary, tree: SceneTree, batch_size: int) -> void:
	if root_node == null:
		return
	var pending: Array[Node] = [root_node]
	var processed := 0
	var safe_batch_size := maxi(batch_size, 32)
	var slice_started := Time.get_ticks_usec()
	while not pending.is_empty():
		var candidate: Variant = pending.pop_back()
		if not is_instance_valid(candidate): continue
		var current := candidate as Node
		if current == null or current.is_queued_for_deletion(): continue
		var ref := str(current.get_meta("roblox_ref", "")).strip_edges()
		if not ref.is_empty():
			out[ref] = current
		elif current is Light3D:
			ref = _v2_light_preview_ref(current)
			if not ref.is_empty() and not out.has(ref):
				out[ref] = current
		for child in current.get_children():
			if child is Node:
				pending.append(child as Node)
		processed += 1
		if tree != null and processed >= safe_batch_size:
			processed = 0
			if Time.get_ticks_usec() - slice_started >= 3000:
				await tree.process_frame
				slice_started = Time.get_ticks_usec()


func _instance_handle_status(handle:RefCounted,scope:Node,is_server:bool)->Dictionary:
	if not is_instance_valid(scope): return {"waitable":false}
	if handle._network_denied:return {"waitable":false}
	var candidate:Node=handle.target_node()
	if candidate==null and not handle._ref.is_empty():
		if handle._network_scope!=null:
			var network_scope:Variant=handle._network_scope.get_ref()
			candidate=get_node("/root/ImportedPlaceNetwork").resolve_remote_handle(network_scope,handle._lookup_ref) if is_instance_valid(network_scope) else null
		else:candidate=find_instance_by_ref(scope,handle._lookup_ref)
		if candidate!=null: handle._target=weakref(candidate)
	if candidate!=null and not is_server:
		var cursor:=candidate
		while cursor!=null:
			if str(cursor.get_meta("roblox_class","")) in ["ServerStorage","ServerScriptService"]: return {"waitable":false}
			cursor=cursor.get_parent()
	return {"target":BobuxInstance.wrap(candidate),"waitable":not handle._ref.is_empty()}

func find_instance_by_ref(context_node: Node, roblox_ref: String) -> Node:
	var clean_ref := roblox_ref.strip_edges()
	if clean_ref.is_empty():
		return null
	var indexed: Dictionary = {}
	if context_node != null:
		var tree := context_node.get_tree() if context_node.is_inside_tree() else null
		if tree != null:
			var workspace_node := _resolve_workspace_node(tree.root, context_node)
			var replication := tree.root.get_node_or_null("ImportedPlaceNetwork")
			if replication != null and is_instance_valid(workspace_node):
				var replica: Node = replication.resolve_remote_handle(workspace_node, clean_ref)
				if is_instance_valid(replica):
					return replica
			if is_instance_valid(workspace_node):
				var manifest_index: Dictionary = workspace_node.get_meta("_bobux_manifest_refs", {})
				var found: Variant = manifest_index.get(clean_ref)
				if is_instance_valid(found) and found.is_inside_tree() and not found.is_queued_for_deletion() \
						and _resolve_workspace_node(tree.root, found) == workspace_node:
					return found
			_index_nodes_by_roblox_ref(context_node, indexed)
			if workspace_node != context_node: _index_nodes_by_roblox_ref(workspace_node, indexed)
			var data_model_root := _find_roblox_data_model_for_workspace(tree.root, workspace_node)
			if data_model_root == null:
				data_model_root = _find_roblox_data_model_root(tree.root)
			if data_model_root != null:
				_index_nodes_by_roblox_ref(data_model_root, indexed)
		else:
			_index_nodes_by_roblox_ref(context_node, indexed)
	return indexed.get(clean_ref, null) as Node


func bind_gui_controls(gui_root: Node, context_node: Node) -> Dictionary:
	if gui_root == null:
		return {"ok": false, "bound": 0}
	var indexed: Dictionary = {}
	if context_node != null:
		_index_nodes_by_roblox_ref(context_node, indexed)
	var tree := gui_root.get_tree() if gui_root.is_inside_tree() else null
	if tree != null:
		var workspace_node := _resolve_workspace_node(tree.root, context_node)
		var data_model_root := _find_roblox_data_model_for_workspace(tree.root, workspace_node)
		if data_model_root == null:
			data_model_root = _find_roblox_data_model_root(tree.root)
		if data_model_root != null:
			_index_nodes_by_roblox_ref(data_model_root, indexed)
			# Runtime LocalScripts execute against the PlayerGui clones, not the
			# StarterGui templates. Index the live tree last so duplicate Roblox refs
			# resolve to the same object that `script.Parent` sees.
			var players_service := data_model_root.get_node_or_null("Players")
			if players_service != null:
				var local_player := players_service.get_node_or_null("LocalPlayer")
				if local_player != null:
					var player_gui := local_player.get_node_or_null("PlayerGui")
					if player_gui != null:
						_index_nodes_by_roblox_ref(player_gui, indexed)
	var bound := _bind_gui_controls_recursive(gui_root, indexed)
	_register_live_gui(gui_root, context_node)
	return {"ok": true, "bound": bound, "indexed": indexed.size(), "refs": indexed.keys()}


func bind_gui_controls_async(gui_root: Node, context_node: Node, batch_size: int = 96, live_player_gui: Node = null) -> Dictionary:
	if gui_root == null:
		return {"ok": false, "bound": 0}
	var tree := gui_root.get_tree() if gui_root.is_inside_tree() else null
	var indexed: Dictionary = {}
	var bind_to_player_gui := is_instance_valid(live_player_gui)
	if bind_to_player_gui:
		await _index_nodes_by_roblox_ref_async(live_player_gui, indexed, tree, batch_size)
	elif context_node != null:
		await _index_nodes_by_roblox_ref_async(context_node, indexed, tree, batch_size)
	if tree != null and not bind_to_player_gui:
		var workspace_node := _resolve_workspace_node(tree.root, context_node)
		var data_model_root := _find_roblox_data_model_for_workspace(tree.root, workspace_node)
		if data_model_root == null:
			data_model_root = _find_roblox_data_model_root(tree.root)
		if data_model_root != null:
			await _index_nodes_by_roblox_ref_async(data_model_root, indexed, tree, batch_size)
			var players_service := data_model_root.get_node_or_null("Players")
			if players_service != null:
				var local_player := players_service.get_node_or_null("LocalPlayer")
				if local_player != null:
					var player_gui := local_player.get_node_or_null("PlayerGui")
					if player_gui != null:
						await _index_nodes_by_roblox_ref_async(player_gui, indexed, tree, batch_size)
	var bound := 0
	var processed := 0
	if not is_instance_valid(gui_root):
		return {"ok": false, "bound": 0}
	var pending: Array[Node] = [gui_root]
	var safe_batch_size := maxi(batch_size, 24)
	var slice_started := Time.get_ticks_usec()
	while not pending.is_empty():
		var candidate: Variant = pending.pop_back()
		if not is_instance_valid(candidate): continue
		var node := candidate as Node
		if node == null or node.is_queued_for_deletion(): continue
		if node is BaseButton and not bool(node.get_meta("bobux_lua_event_bound", false)):
			node.focus_mode = Control.FOCUS_NONE
			var ref := str(node.get_meta("roblox_ref", "")).strip_edges()
			var target_variant: Variant = indexed.get(ref)
			var target: Node = target_variant as Node if is_instance_valid(target_variant) else null
			if target != null:
				var target_instance := BobuxInstance.wrap(target)
				var roblox_class := str(node.get_meta("roblox_class", target.get_meta("roblox_class", "")))
				node.set_meta("bobux_bound_target_path", str(target.get_path()))
				var control_instance_id: int = node.get_instance_id()
				var target_instance_id: int = target.get_instance_id()
				target_instance.Changed.Connect(target_instance.Changed, func(_property_name: Variant = null) -> void:
					call_deferred("_sync_bound_gui_control_by_id", control_instance_id, target_instance_id)
				)
				(node as BaseButton).pressed.connect(func():
					target_instance.Activated.Fire()
					if roblox_class in ["TextButton", "ImageButton"]:
						target_instance.MouseButton1Click.Fire()
						get_node("/root/ImportedPlaceNetwork").forward_gui_click(target_instance.node)
					if roblox_class in ["Tool", "HopperBin"]:
						target_instance.Equipped.Fire()
				)
				node.set_meta("bobux_lua_event_bound", true)
				bound += 1
		for child in node.get_children():
			if child is Node:
				pending.append(child as Node)
		processed += 1
		if tree != null and processed >= safe_batch_size and Time.get_ticks_usec() - slice_started >= 3000:
			processed = 0
			await tree.process_frame
			slice_started = Time.get_ticks_usec()
	if not is_instance_valid(gui_root) or gui_root.is_queued_for_deletion():
		return {"ok": false, "bound": 0}
	_register_live_gui(gui_root, context_node)
	return {"ok": true, "bound": bound, "indexed": indexed.size(), "refs": indexed.keys(), "batched": true}


func has_roblox_instance_event_listeners(target: Node, event_name: String) -> bool:
	if not is_instance_valid(target): return false
	var registry: Dictionary = target.get_meta("_bobux_event_registry", {})
	var event: Variant = registry.get(event_name)
	return event is BobuxEvent and not event.connections.is_empty()


func fire_roblox_instance_event(target: Node, event_name: String, args: Array = []) -> bool:
	if target == null or not is_instance_valid(target) or event_name.strip_edges().is_empty():
		return false
	# Unobserved contacts are common during destruction. Do not allocate an
	# Instance wrapper, its signal bridges, or argument wrappers for each hit.
	var registry: Dictionary = target.get_meta("_bobux_event_registry", {})
	var event: Variant = registry.get(event_name.strip_edges())
	var service_event: String = ""
	var prompt_service: Node = null
	if str(target.get_meta("roblox_class", "")) == "ProximityPrompt":
		service_event = {"Triggered": "PromptTriggered", "TriggerEnded": "PromptTriggerEnded", "PromptShown": "PromptShown", "PromptHidden": "PromptHidden", "PromptButtonHoldBegan": "PromptButtonHoldBegan", "PromptButtonHoldEnded": "PromptButtonHoldEnded"}.get(event_name, "")
		if not service_event.is_empty():
			prompt_service = _find_existing_roblox_service(get_tree().root, "ProximityPromptService", _resolve_workspace_node(get_tree().root, target))
	if (not event is BobuxEvent or event.connections.is_empty()) and prompt_service == null: return true
	var normalized: Array = []
	for arg in args.slice(0, 3):
		normalized.append(BobuxInstance.wrap(arg as Node) if arg is Node and is_instance_valid(arg) else arg)
	# Keep explicit nil arguments, e.g. Humanoid.Seated(false, nil).
	if event is BobuxEvent and not event.connections.is_empty(): event.FireArgs(normalized)
	if prompt_service != null and is_instance_valid(target): fire_roblox_instance_event(prompt_service, service_event, [target] + normalized)
	return true


func _register_live_gui(gui_root: Node, context: Node) -> void:
	if not gui_root is Control:
		return
	attach_live_player_gui(gui_root, local_player_gui(context))


func local_player_gui(context: Node) -> Node:
	var workspace_node := _resolve_workspace_node(get_tree().root, context)
	var players_service := _find_existing_roblox_service(get_tree().root, "Players", workspace_node)
	return players_service.get_node_or_null("LocalPlayer/PlayerGui") if players_service != null else null


func _register_server_close_hook(workspace: Node, runtime_id: int, callback: Variant) -> Variant:
	if not is_instance_valid(workspace) or not workspace.is_inside_tree():
		return "BindToClose requires a running server DataModel"
	if workspace.get_meta(SERVER_CLOSING_META, false):
		return "The server is already closing"
	var workspace_id := workspace.get_instance_id()
	if not _server_close_hooks.has(workspace_id):
		_server_close_hooks[workspace_id] = {}
		var release := _release_server_close_hooks.bind(workspace_id)
		if not workspace.tree_exiting.is_connected(release):
			workspace.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	_next_close_hook += 1
	_server_close_hooks[workspace_id][_next_close_hook] = {"runtime": runtime_id, "launch": callback}
	_close_runtime_worlds[runtime_id] = workspace_id
	return _next_close_hook


func _finish_server_close_hook(runtime_id: int, token: int) -> void:
	var hooks: Dictionary = _server_close_hooks.get(_close_runtime_worlds.get(runtime_id), {})
	if int(hooks.get(token, {}).get("runtime", -1)) == runtime_id:
		hooks.erase(token)


func _discard_runtime_close_hooks(runtime_id: int) -> void:
	if not _close_runtime_worlds.has(runtime_id): return
	var hooks: Dictionary = _server_close_hooks.get(_close_runtime_worlds[runtime_id], {})
	_close_runtime_worlds.erase(runtime_id)
	for token in hooks.keys():
		if hooks[token].runtime == runtime_id:
			hooks.erase(token)


func _release_server_close_hooks(workspace_id: int) -> void:
	var hooks: Dictionary = _server_close_hooks.get(workspace_id, {})
	hooks.clear()
	_server_close_hooks.erase(workspace_id)
	for runtime_id in _close_runtime_worlds.keys():
		if _close_runtime_worlds[runtime_id] == workspace_id:
			_close_runtime_worlds.erase(runtime_id)


func close_registered_servers(reason: int) -> void:
	var workspaces: Array[Node] = []
	for id in _server_close_hooks.keys():
		var workspace := _live_node(instance_from_id(id))
		if workspace != null: workspaces.append(workspace)
	await close_server_workspaces(workspaces, reason)


func close_server_workspaces(workspaces: Array, reason: int) -> void:
	var waiting: Dictionary = {}
	var deadline := Time.get_ticks_msec() + SERVER_CLOSE_TIMEOUT_MSEC
	for workspace: Node in workspaces:
		if not is_instance_valid(workspace): continue
		var id := workspace.get_instance_id()
		var hooks: Dictionary = _server_close_hooks.get(id, {})
		if hooks.is_empty(): continue
		waiting[id] = hooks
		if workspace.get_meta(SERVER_CLOSING_META, false): continue
		workspace.set_meta(SERVER_CLOSING_META, true)
		for token in hooks.keys():
			var callback: Variant = hooks.get(token, {}).get("launch")
			if callback == null: continue
			var result: Variant = callback.callv([reason]) if callback is Callable else callback.call("call", [reason])
			var message := _lua_error_message(result)
			if not message.is_empty():
				hooks.erase(token)
				push_warning("BindToClose callback could not start: " + message)
	while waiting.values().any(func(hooks: Dictionary) -> bool: return not hooks.is_empty()):
		if Time.get_ticks_msec() >= deadline:
			push_warning("BindToClose timed out while waiting for server callbacks.")
			break
		await get_tree().process_frame
	for id in waiting:
		_release_server_close_hooks(id)


func begin_initial_client_load(workspace: Node) -> void:
	workspace.set_meta(CLIENT_LOAD_META, "loading")
	workspace.remove_meta(DEFAULT_LOADING_REMOVED_META)


func clear_initial_client_load(workspace: Node) -> void:
	workspace.remove_meta(CLIENT_LOAD_META)
	workspace.remove_meta(DEFAULT_LOADING_REMOVED_META)


func _is_initial_client_load_complete(workspace: Node) -> bool:
	if not is_instance_valid(workspace) or not workspace.is_inside_tree():
		return false
	if workspace.has_meta(CLIENT_LOAD_META):
		return workspace.get_meta(CLIENT_LOAD_META) == "loaded"
	if workspace.get_meta("_bobux_studio_workspace", false):
		return bool(workspace.get_meta("_bobux_studio_playtest_simulating", false))
	return true


func finish_initial_client_load(workspace: Node) -> void:
	if not is_instance_valid(workspace) or workspace.get_meta(CLIENT_LOAD_META, "") != "loading":
		return
	workspace.set_meta(CLIENT_LOAD_META, "loaded")
	var model := RobloxInstanceTree.workspace_root(workspace)
	if model == null:
		return
	if workspace.get_meta("bobux_network_role", "") == "client" and workspace.get_meta("room_id", "") == NetworkManager.get_current_room_id() and NetworkManager.did_arrive_by_teleport():
		fire_roblox_instance_event(model.get_service("TeleportService"), "LocalPlayerArrivedFromTeleport", [null, NetworkManager.get_local_teleport_data()])
	fire_roblox_instance_event(model, "Loaded")


func _remove_default_loading(workspace: Node) -> void:
	if not is_instance_valid(workspace) or workspace.get_meta(DEFAULT_LOADING_REMOVED_META, false):
		return
	workspace.set_meta(DEFAULT_LOADING_REMOVED_META, true)
	default_loading_screen_removed.emit(workspace)


func _player_gui_topbar_transparency(workspace: Node, target: BobuxInstance, write: bool, value: float, is_server: bool) -> Variant:
	if target == null or not is_instance_valid(target.node):
		return "PlayerGui no longer exists"
	var gui := target.node
	var previous := float(gui.get_meta(TOPBAR_TRANSPARENCY_META, 0.5))
	if not write:
		return previous
	if is_server or not is_instance_valid(workspace) or gui != local_player_gui(workspace):
		return "PlayerGui:SetTopbarTransparency can only be set on the local PlayerGui from a LocalScript"
	var transparency := clampf(value, 0.0, 1.0)
	if gui.has_meta(TOPBAR_TRANSPARENCY_META) and is_equal_approx(previous, transparency):
		return null
	gui.set_meta(TOPBAR_TRANSPARENCY_META, transparency)
	player_gui_topbar_changed.emit(workspace)
	if not is_equal_approx(previous, transparency):
		target._emit_shared_event("TopbarTransparencyChangedSignal", [transparency])
	return null


func attach_live_player_gui(gui_root: Control, player_gui: Node) -> void:
	if not is_instance_valid(player_gui) or gui_root.has_node("LivePlayerGui"):
		return
	var sync: Node = preload("res://addons/roblox_runtime/roblox_live_gui.gd").new()
	sync.name = "LivePlayerGui"
	sync.engine = self
	sync.host = gui_root
	sync.player_gui = player_gui
	gui_root.add_child(sync)

func runtime_hud_changed(context: Node) -> void:
	var gui := local_player_gui(context)
	if is_instance_valid(gui):
		preload("res://addons/roblox_runtime/roblox_live_gui.gd").request_layout(gui)

func set_runtime_menu_open(context: Node, opened: bool) -> void:
	var workspace_node := _resolve_workspace_node(get_tree().root, context)
	var service := _find_existing_roblox_service(get_tree().root, "GuiService", workspace_node)
	if service == null or bool(service.get_meta("_bobux_gui_menu_open", false)) == opened: return
	service.set_meta("_bobux_gui_menu_open", opened)
	fire_roblox_instance_event(service, "MenuOpened" if opened else "MenuClosed")
	fire_roblox_instance_event(service, "Changed", ["MenuIsOpen"])
	fire_roblox_instance_event(service, "PropertyChanged_MenuIsOpen")

func _bind_gui_controls_recursive(node: Node, indexed: Dictionary) -> int:
	var bound := 0
	if node is LineEdit and not bool(node.get_meta("bobux_lua_event_bound", false)):
		var ref := str(node.get_meta("roblox_ref", "")).strip_edges()
		var source: Variant = indexed.get(ref)
		if is_instance_valid(source) and source is LineEdit:
			RobloxTextBoxInput.bind(node, source, self)
			node.set_meta("bobux_lua_event_bound", true)
			bound += 1
	if node is Control and node.get_meta("roblox_class", "") == "ViewportFrame":
		var source: Variant = indexed.get(str(node.get_meta("roblox_ref", "")))
		if is_instance_valid(source) and source is Control:
			preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").attach(node, source, self)
	if node is BaseButton and not bool(node.get_meta("bobux_lua_event_bound", false)):
		# Space belongs to Humanoid jump; clicking a legacy GUI must not leave
		# a focused native Button that fires again on every jump.
		node.focus_mode = Control.FOCUS_NONE
		var ref := str(node.get_meta("roblox_ref", "")).strip_edges()
		var target_variant: Variant = indexed.get(ref)
		var target: Node = target_variant as Node if is_instance_valid(target_variant) else null
		if target != null:
			if node is Button and target is Button and str(target.get_meta("attribute_PrefabId", "")) in ["daily_boblox", "gamepass_coin"]:
				var commerce: Node = preload("res://addons/roblox_runtime/place_commerce_button.gd").new()
				commerce.target = target
				commerce.view = node
				node.add_child(commerce)
			var target_instance := BobuxInstance.wrap(target)
			var roblox_class := str(node.get_meta("roblox_class", target.get_meta("roblox_class", "")))
			node.set_meta("bobux_bound_target_path", str(target.get_path()))
			var control_instance_id := node.get_instance_id()
			var target_instance_id := target.get_instance_id()
			target_instance.Changed.Connect(target_instance.Changed, func(_property_name: Variant = null) -> void:
				call_deferred("_sync_bound_gui_control_by_id", control_instance_id, target_instance_id)
			)
			if roblox_class in ["TextButton", "ImageButton"]:
				(node as Control).mouse_entered.connect(_fire_bound_pointer_event.bind(control_instance_id, target_instance_id, "MouseEnter"))
				(node as Control).mouse_exited.connect(_fire_bound_pointer_event.bind(control_instance_id, target_instance_id, "MouseLeave"))
				(node as BaseButton).button_down.connect(_fire_bound_pointer_event.bind(control_instance_id, target_instance_id, "MouseButton1Down"))
				(node as BaseButton).button_up.connect(_fire_bound_pointer_event.bind(control_instance_id, target_instance_id, "MouseButton1Up"))
			(node as BaseButton).pressed.connect(func():
				if not is_instance_valid(target_instance.node) or target_instance.node.is_queued_for_deletion(): return
				target_instance.Activated.Fire()
				if roblox_class in ["TextButton", "ImageButton"]:
					target_instance.MouseButton1Click.Fire()
					get_node("/root/ImportedPlaceNetwork").forward_gui_click(target_instance.node)
				if roblox_class in ["Tool", "HopperBin"]:
					target_instance.Equipped.Fire()
			)
			node.set_meta("bobux_lua_event_bound", true)
			bound += 1
	for child in node.get_children():
		bound += _bind_gui_controls_recursive(child, indexed)
	return bound


func _fire_bound_pointer_event(control_id: int, target_id: int, event_name: String) -> void:
	var control := instance_from_id(control_id) as Control
	var target := instance_from_id(target_id) as Node
	if control == null or target == null or target.is_queued_for_deletion(): return
	var point := control.get_global_mouse_position()
	_fire_existing_runtime_event(target, event_name, [point.x, point.y])


func _sync_bound_gui_control_by_id(control_instance_id: int, target_instance_id: int) -> void:
	var control_object := instance_from_id(control_instance_id)
	var target_object := instance_from_id(target_instance_id)
	if control_object is Control and target_object is Node:
		_sync_bound_gui_control(control_object as Control, target_object as Node)


func _sync_bound_gui_control(control: Control, target: Node) -> void:
	if control == null or target == null or not is_instance_valid(control) or not is_instance_valid(target):
		return
	if control is Button:
		if target is Button:
			(control as Button).text = (target as Button).text
		elif target.has_meta("Text"):
			(control as Button).text = str(target.get_meta("Text"))
	elif control is Label:
		var text := (control as Label).text
		if target is Label:
			text = (target as Label).text
		elif target.has_meta("Text"):
			text = str(target.get_meta("Text"))
		preload("res://addons/rbxl_importer/roblox_gui_runtime.gd").sync_label_text(control, text, bool(target.get_meta("roblox_properties", {}).get("TextWrapped", false)))
	elif control is LineEdit and target is LineEdit:
		(control as LineEdit).text = (target as LineEdit).text
	if target is Control:
		control.visible = (target as Control).visible
	if control is BaseButton and target is BaseButton:
		(control as BaseButton).disabled = (target as BaseButton).disabled or not bool(target.get_meta("roblox_properties", {}).get("Interactable", true))

func _safe_manifest_node_name(raw_name: String) -> String:
	var clean := raw_name.strip_edges()
	if clean.is_empty():
		clean = "Instance"
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", "."]:
		clean = clean.replace(ch, "_")
	return clean

func _rewrite_lua_property_assignments(lua_code: String) -> String:
	# A semicolon ends a statement, not the property's value expression.
	# Token offsets exclude quoted text/comments; keep table field separators.
	var separators := _lua_tokens(lua_code)
	separators.reverse()
	for token in separators:
		if token.text == ";": lua_code = lua_code.left(token.end) + "\n" + lua_code.substr(token.end)
	var regex := RegEx.new()
	var compile_error := regex.compile("^([\\t ]*)([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)*)\\.(Name|Parent|Value|Position|Rotation|CFrame|Velocity|AssemblyLinearVelocity|Size|Anchored|CanCollide|Transparency|BrickColor|Color|Reflectance|Enabled|Visible|TimeOfDay|ClockTime|CornerRadius)\\s*=\\s*(?!=)(.+)$")
	if compile_error != OK:
		return lua_code
	var rewritten: Array[String] = []
	var pending_assignment_balance := 0
	var pending_assignment_suffix := ""
	for line in lua_code.split("\n"):
		if pending_assignment_balance > 0:
			var continuation := str(line)
			var continuation_comment := ""
			var continuation_comment_index := _find_lua_inline_comment(continuation)
			if continuation_comment_index >= 0:
				continuation_comment = continuation.substr(continuation_comment_index)
				continuation = continuation.substr(0, continuation_comment_index)
			pending_assignment_balance += _lua_delimiter_balance(continuation)
			if pending_assignment_balance <= 0:
				var continuation_body := continuation.rstrip(" \t")
				if continuation_body.ends_with(";"):
					continuation_body = continuation_body.left(-1)
					pending_assignment_suffix = ";"
				rewritten.append("%s)%s%s%s" % [
					continuation_body, pending_assignment_suffix,
					" " if not continuation_comment.is_empty() else "", continuation_comment
				])
				pending_assignment_balance = 0
				pending_assignment_suffix = ""
			else:
				rewritten.append(str(line))
			continue
		var stripped := line.strip_edges()
		if stripped.begins_with("--") or stripped.begins_with("local ") or stripped.begins_with("function "):
			rewritten.append(line)
			continue
		var match_result := regex.search(line)
		if match_result == null:
			rewritten.append(line)
			continue
		var indent := match_result.get_string(1)
		var target := match_result.get_string(2)
		var property_name := match_result.get_string(3)
		var value_expr := match_result.get_string(4)
		var comment := ""
		var comment_index := _find_lua_inline_comment(value_expr)
		if comment_index >= 0:
			comment = value_expr.substr(comment_index)
			value_expr = value_expr.substr(0, comment_index).strip_edges()
		var statement_suffix := ""
		value_expr = value_expr.rstrip(" \t")
		if value_expr.ends_with(";"):
			value_expr = value_expr.left(-1).rstrip(" \t")
			statement_suffix = ";"
		var balance := _lua_delimiter_balance(value_expr)
		if balance > 0:
			rewritten.append('%s__bobux_set(%s, "%s", %s%s%s' % [
				indent, target, property_name, value_expr,
				" " if not comment.is_empty() else "", comment
			])
			pending_assignment_balance = balance
			pending_assignment_suffix = statement_suffix
		else:
			rewritten.append('%s__bobux_set(%s, "%s", %s)%s%s%s' % [
				indent, target, property_name, value_expr, statement_suffix,
				" " if not comment.is_empty() else "", comment
			])
	if pending_assignment_balance > 0 and not rewritten.is_empty():
		rewritten[rewritten.size() - 1] += ")"
	return "\n".join(rewritten)

func _lua_tokens(source: String) -> Array[Dictionary]:
	return preload("res://addons/roblox_studio/roblox_lua_lexer.gd").tokens(source)


func _lua_receiver_start(tokens: Array[Dictionary], end_index: int) -> int:
	var cursor := end_index
	while cursor >= 0:
		var token := str(tokens[cursor].text)
		if token in [")", "]"]:
			var opening := "(" if token == ")" else "["
			var depth := 1
			cursor -= 1
			while cursor >= 0 and depth > 0:
				if tokens[cursor].text == token:
					depth += 1
				elif tokens[cursor].text == opening:
					depth -= 1
				cursor -= 1
			if depth != 0:
				return -1
			if cursor >= 0 and (bool(tokens[cursor].identifier) or tokens[cursor].text in [")", "]"]):
				continue
			return cursor + 1
		if not bool(tokens[cursor].identifier):
			return -1
		if cursor >= 2 and tokens[cursor - 1].text in [".", ":"]:
			cursor -= 2
			continue
		return cursor
	return -1


func _enum_value_is_target(tokens: Array[Dictionary], index: int) -> bool:
	# The lexer splits punctuation. Match assignment, not ==, >= or ~=.
	# In particular, replacing "Enum.KeyCode.Space.Value = 9" with a call
	# expression on the left would prevent even a protected pcall from loading.
	var cursor := index + 1
	if cursor >= tokens.size(): return false
	var op := str(tokens[cursor].text)
	if op in ["+", "-", "*", "/", "%", "^", "."]:
		cursor += 1
		if cursor < tokens.size() and op in ["/", "."] and tokens[cursor].text == op: cursor += 1
	elif op == ",":
		# A non-final member of a multi-assignment can precede more lvalues.
		while cursor < tokens.size() and tokens[cursor].text == ",":
			cursor += 1
			if cursor >= tokens.size() or not tokens[cursor].identifier: return false
			cursor += 1
			while cursor < tokens.size() and tokens[cursor].text in [".", "["]:
				if tokens[cursor].text == ".":
					cursor += 1
					if cursor >= tokens.size() or not tokens[cursor].identifier: return false
					cursor += 1
				else:
					cursor += 1
					var depth := 1
					while cursor < tokens.size() and depth > 0:
						if tokens[cursor].text == "[": depth += 1
						elif tokens[cursor].text == "]": depth -= 1
						cursor += 1
	return cursor < tokens.size() and tokens[cursor].text == "=" and (cursor + 1 >= tokens.size() or tokens[cursor + 1].text != "=")


func _rewrite_lua_async_calls(source: String) -> String:
	var helpers := {"Connect": "__bobux_connect", "connect": "__bobux_connect", "Once": "__bobux_once", "disconnect": "__bobux_disconnect", "WaitForChild": "__bobux_wait_for_child", "Wait": "__bobux_signal_wait", "wait": "__bobux_signal_wait"}
	helpers.merge({"FireServer": "__bobux_fire_server", "FireClient": "__bobux_fire_client", "FireAllClients": "__bobux_fire_all_clients", "Fire": "__bobux_fire", "InvokeServer": "__bobux_invoke_server", "InvokeClient": "__bobux_invoke_client", "Invoke": "__bobux_invoke"})
	var tokens := _lua_tokens(source)
	var replacements: Array[Dictionary] = []
	for index in range(1, tokens.size()):
		if index >= 6 and tokens[index].text == "Value" and tokens[index - 1].text == "." \
		and tokens[index - 3].text == "." and tokens[index - 5].text == "." and tokens[index - 6].text == "Enum" \
		and (index == 6 or tokens[index - 7].text != ".") and not _enum_value_is_target(tokens, index):
			# EnumItem.Value is also used by imported scripts running under the
			# numeric compatibility profile. Leave other numeric members alone.
			replacements.append({"start": int(tokens[index - 6].start), "end": int(tokens[index - 6].start), "text": "__bobux_enum_value("})
			replacements.append({"start": int(tokens[index - 1].start), "end": int(tokens[index].end), "text": ")"})
		if index + 2 >= tokens.size() or tokens[index].text != ":" or not helpers.has(tokens[index + 1].text) or tokens[index + 2].text != "(":
			continue
		var receiver_start := _lua_receiver_start(tokens, index - 1)
		if receiver_start < 0 or (receiver_start > 0 and tokens[receiver_start - 1].text == "function"):
			continue
		# Insert helper before the receiver, then replace :Method( separately.
		# Nested/chained calls therefore never overlap another replacement span.
		replacements.append({"start": int(tokens[receiver_start].start), "end": int(tokens[receiver_start].start), "text": str(helpers[tokens[index + 1].text]) + "("})
		var has_arguments: bool = index + 3 < tokens.size() and tokens[index + 3].text != ")"
		replacements.append({"start": int(tokens[index].start), "end": int(tokens[index + 2].end), "text": ", " if has_arguments else ""})
	return preload("res://addons/roblox_studio/roblox_lua_lexer.gd").apply_edits(source, replacements)


func _find_lua_inline_comment(text: String) -> int:
	var quote := ""
	var escaped := false
	var index := 0
	while index < text.length():
		var character := text.substr(index, 1)
		if escaped:
			escaped = false
		elif character == "\\" and not quote.is_empty():
			escaped = true
		elif not quote.is_empty():
			if character == quote:
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
		elif character == "-" and index + 1 < text.length() and text.substr(index + 1, 1) == "-":
			return index
		index += 1
	return -1

func _lua_delimiter_balance(text: String) -> int:
	var balance := 0
	var quote := ""
	var escaped := false
	var index := 0
	while index < text.length():
		var character := text.substr(index, 1)
		if escaped:
			escaped = false
		elif character == "\\" and not quote.is_empty():
			escaped = true
		elif not quote.is_empty():
			if character == quote:
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
		elif character in ["(", "[", "{"]:
			balance += 1
		elif character in [")", "]", "}"]:
			balance -= 1
		elif character == "-" and index + 1 < text.length() and text.substr(index + 1, 1) == "-":
			break
		index += 1
	return balance

func _resolve_workspace_node(main_scene: Node, context_node: Node) -> Node:
	var context_cursor := context_node
	while context_cursor != null:
		var bound_workspace: Variant = instance_from_id(int(context_cursor.get_meta("bobux_workspace_instance_id", 0)))
		if is_instance_valid(bound_workspace) and bound_workspace is Node:
			return bound_workspace
		var cursor_class := str(context_cursor.get_meta("roblox_class", ""))
		if cursor_class == "Workspace" or str(context_cursor.name) in ["Blocks", "Workspace"]:
			return context_cursor
		if context_cursor.has_method("get_workspace"):
			var ancestor_workspace: Variant = context_cursor.call("get_workspace")
			if is_instance_valid(ancestor_workspace) and ancestor_workspace is Node:
				return ancestor_workspace as Node
		context_cursor = context_cursor.get_parent()
	# Runtime scripts under ServerScriptService/StarterGui are siblings of the
	# Workspace alias. Resolve that alias from the DataModel before trying scene
	# paths or the script's immediate parent.
	var data_model := _find_roblox_data_model_root(main_scene)
	if data_model != null and data_model.has_method("get_workspace"):
		var model_workspace: Variant = data_model.call("get_workspace")
		if is_instance_valid(model_workspace) and model_workspace is Node:
			return model_workspace as Node
	var candidates: Array[String] = [
		"SubViewportContainer/SubViewport/World3D/Blocks",
		"SubViewportContainer/SubViewport/World3D",
		"World",
		"Blocks"
	]
	if main_scene != null:
		for path in candidates:
			var node := main_scene.get_node_or_null(path)
			if node != null:
				return node
	if context_node != null and context_node.get_parent() != null:
		return context_node.get_parent()
	return main_scene

func _ensure_roblox_service_nodes(main_scene: Node, workspace_node: Node) -> Dictionary:
	var cache_key := workspace_node.get_instance_id() if workspace_node != null and is_instance_valid(workspace_node) else 0
	if cache_key != 0 and _service_nodes_cache.has(cache_key):
		var cached: Dictionary = _service_nodes_cache[cache_key]
		var cached_services: Dictionary = cached.get("services", {}) if cached.get("services", {}) is Dictionary else {}
		if _service_cache_is_valid(cached, workspace_node, cached_services):
			_ensure_local_player_nodes(cached_services.get("Players", null), cached_services.get("StarterGui", null), cached_services.get("StarterPack", null), cached_services.get("StarterPlayer", null))
			return cached_services
		_service_nodes_cache.erase(cache_key)

	var service_nodes: Dictionary = {}
	if workspace_node != null:
		service_nodes["Workspace"] = workspace_node
	var parent := main_scene if main_scene != null else self
	var root := _find_roblox_data_model_for_workspace(parent, workspace_node)
	if root == null and workspace_node == null:
		root = _find_roblox_data_model_root(parent)
	if root == null:
		root = RobloxDataModelClass.new()
		root.name = "RobloxDataModel"
		# A SceneTree-root lookup must not give a map's services application
		# lifetime. Keep them with the scene/room that owns its Workspace so
		# leaving that map also stops PlayerScripts and releases their GUI.
		if is_instance_valid(workspace_node) and workspace_node.get_parent() != null and (parent == get_tree().root or parent == self or not parent.is_ancestor_of(workspace_node)):
			parent = workspace_node.get_parent()
		parent.add_child(root)
		if workspace_node is Node3D and root.has_method("register_workspace_alias"):
			root.call("register_workspace_alias", workspace_node)
	for service_name in RobloxDataModelClass.DEFAULT_SERVICES:
		if service_name == "Workspace":
			continue
		service_nodes[service_name] = _ensure_service_on_data_model(root, service_name)
	_ensure_local_player_nodes(service_nodes.get("Players", null), service_nodes.get("StarterGui", null), service_nodes.get("StarterPack", null), service_nodes.get("StarterPlayer", null))
	if cache_key != 0:
		_service_nodes_cache[cache_key] = {
			"workspace": workspace_node,
			"root": root,
			"services": service_nodes,
		}
	return service_nodes


func _service_cache_is_valid(cached: Dictionary, workspace_node: Node, services: Dictionary) -> bool:
	var cached_workspace := _live_node(cached.get("workspace"))
	var cached_root := _live_node(cached.get("root"))
	if cached_workspace != workspace_node or cached_root == null or not is_instance_valid(cached_root):
		return false
	for service_variant in services.values():
		if not is_instance_valid(service_variant) or not (service_variant is Node):
			return false
	return true

func _live_node(value: Variant) -> Node:
	# `as Node` itself throws for a freed Object; check the Variant first.
	return value as Node if is_instance_valid(value) and value is Node else null

func _live_service_caches() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key in _service_nodes_cache.keys():
		var cached: Dictionary = _service_nodes_cache[key]
		var workspace_node := _live_node(cached.get("workspace"))
		if workspace_node == null or not _service_cache_is_valid(cached, workspace_node, cached.get("services", {})):
			_service_nodes_cache.erase(key)
			continue
		result.append(cached)
	return result


func _ensure_service_on_data_model(root: Node, service_name: String) -> Node:
	if root == null:
		return null
	if root.has_method("ensure_service"):
		var ensured: Variant = root.call("ensure_service", service_name)
		if ensured is Node:
			return ensured as Node
	var service := root.get_node_or_null(service_name)
	if service == null:
		service = Node.new()
		service.name = service_name
		service.set_meta("roblox_class", service_name)
		root.add_child(service)
	return service

func _ensure_single_roblox_service(main_scene: Node, service_name: String, workspace_node: Node = null) -> Node:
	if workspace_node != null and is_instance_valid(workspace_node):
		var cache_key := workspace_node.get_instance_id()
		if _service_nodes_cache.has(cache_key):
			var cached: Dictionary = _service_nodes_cache[cache_key]
			var cached_services: Dictionary = cached.get("services", {}) if cached.get("services", {}) is Dictionary else {}
			if _service_cache_is_valid(cached, workspace_node, cached_services) and cached_services.has(service_name):
				return cached_services[service_name] as Node
	var parent := main_scene
	if parent == null:
		parent = self
	var root := _find_roblox_data_model_for_workspace(parent, workspace_node)
	if root == null and workspace_node == null:
		root = _find_roblox_data_model_root(parent)
	if root == null:
		root = RobloxDataModelClass.new()
		root.name = "RobloxDataModel"
		if is_instance_valid(workspace_node) and workspace_node.get_parent() != null and (parent == get_tree().root or parent == self or not parent.is_ancestor_of(workspace_node)):
			parent = workspace_node.get_parent()
		parent.add_child(root)
		if workspace_node is Node3D and root.has_method("register_workspace_alias"):
			root.call("register_workspace_alias", workspace_node)
	var ensured_service := _ensure_service_on_data_model(root, service_name)
	if workspace_node != null and is_instance_valid(workspace_node) and _service_nodes_cache.has(workspace_node.get_instance_id()):
		var service_cache: Dictionary = _service_nodes_cache[workspace_node.get_instance_id()]
		if service_cache.get("root") == root: service_cache.services[service_name] = ensured_service
	return ensured_service


func _find_existing_roblox_service(main_scene: Node, service_name: String, workspace_node: Node = null) -> Node:
	if service_name.is_empty():
		return null
	if service_name == "Workspace" and workspace_node != null and is_instance_valid(workspace_node):
		return workspace_node
	if workspace_node != null and is_instance_valid(workspace_node):
		var cache_key := workspace_node.get_instance_id()
		if _service_nodes_cache.has(cache_key):
			var cached: Dictionary = _service_nodes_cache[cache_key]
			var cached_services: Dictionary = cached.get("services", {}) if cached.get("services", {}) is Dictionary else {}
			if _service_cache_is_valid(cached, workspace_node, cached_services) and cached_services.has(service_name):
				return cached_services[service_name] as Node
	var parent := main_scene if main_scene != null else self
	var root := _find_roblox_data_model_for_workspace(parent, workspace_node) if workspace_node != null else _find_roblox_data_model_root(parent)
	if root == null:
		return null
	var direct := root.get_node_or_null(NodePath(service_name))
	if direct != null and (str(direct.get_meta("roblox_class", direct.name)) == service_name or direct.name == service_name):
		return direct
	for child in root.get_children():
		if child is Node and str(child.get_meta("roblox_class", child.name)) == service_name:
			return child as Node
	return null

func _find_roblox_data_model_for_workspace(search_root: Node, workspace_node: Node) -> Node:
	if search_root == null or workspace_node == null:
		return null
	var model := RobloxInstanceTree.workspace_root(workspace_node)
	if model != null and (model == search_root or search_root.is_ancestor_of(model)):
		return model
	return _scan_for_data_model(search_root, workspace_node)


func _scan_for_data_model(search_root: Node, workspace_node: Node) -> Node:
	if search_root.has_method("get_workspace") and search_root.call("get_workspace") == workspace_node:
		return search_root
	for child in search_root.get_children():
		var matching := _scan_for_data_model(child, workspace_node)
		if matching != null:
			return matching
	return null

func _find_roblox_data_model_root(parent: Node) -> Node:
	if parent == null:
		return null
	var direct := parent.get_node_or_null("RobloxDataModel")
	if direct != null:
		return direct
	return _find_descendant_named(parent, "RobloxDataModel")

func _find_descendant_named(node: Node, target_name: String) -> Node:
	for child in node.get_children():
		if str(child.name) == target_name:
			return child
		var nested := _find_descendant_named(child, target_name)
		if nested != null:
			return nested
	return null

func _ensure_local_player_nodes(players_service: Node, starter_gui: Node, starter_pack: Node, starter_player: Node = null, spawning: bool = false) -> void:
	if _manifest_install_depth > 0: return
	if players_service == null:
		return
	var replication := get_node_or_null("/root/ImportedPlaceNetwork")
	if replication != null and not str(replication.role(players_service)).is_empty():
		# Network Players/Backpack/PlayerGui are authored by the room authority.
		# Creating a client-local copy races the snapshot and duplicates scripts.
		return
	var local_player := players_service.get_node_or_null("LocalPlayer")
	if local_player == null:
		var model := players_service.get_parent()
		var workspace: Node = model.get_workspace() if RobloxInstanceTree.is_root(model) else null
		if not spawning and is_instance_valid(workspace) and workspace.has_meta(DEFER_LOCAL_PLAYER_META):
			# Editor inspection and server binding do not require an extra copy
			# of the imported StarterGui, tools, and player script hierarchy.
			return
		local_player = Node.new()
		local_player.name = "LocalPlayer"
		local_player.set_meta("roblox_class", "Player")
		# A signed-out Studio playtest still needs a key for local profiles.
		local_player.set_meta("UserId", -1 if UserSession.user_id.is_empty() else UserSession.user_id)
		local_player.set_meta("Name", UserSession.username if not UserSession.username.strip_edges().is_empty() else "Player")
		players_service.add_child(local_player)
		local_player.set_meta("bobux_runtime_generated", true)
	for child_name in ["Backpack", "StarterGear", "PlayerGui", "PlayerScripts"]:
		if local_player.get_node_or_null(child_name) == null:
			var child := Node.new()
			child.name = child_name
			child.set_meta("roblox_class", child_name)
			child.set_meta("bobux_runtime_generated", true)
			local_player.add_child(child)
	# Starter containers seed the player at join. A script start must not
	# repopulate a screen or LocalScript deliberately removed during gameplay.
	if bool(local_player.get_meta("bobux_player_joined", false)):
		return
	if starter_gui != null:
		_clone_missing_children(starter_gui, local_player.get_node_or_null("PlayerGui"))
	if starter_pack != null:
		_clone_missing_inventory_children(
			starter_pack,
			local_player.get_node_or_null("Backpack"),
			_bound_character_for_player(local_player)
		)
	if starter_player != null:
		var starter_player_scripts := starter_player.get_node_or_null("StarterPlayerScripts")
		if starter_player_scripts != null:
			_clone_missing_children(starter_player_scripts, local_player.get_node_or_null("PlayerScripts"))

func bind_local_player_character(character_node: Node, preserve_studio_origin: bool = false) -> void:
	if character_node == null or not is_instance_valid(character_node):
		return
	var main_scene: Node = get_tree().current_scene if is_inside_tree() else null
	if main_scene == null and character_node.is_inside_tree():
		main_scene = character_node.get_tree().root
	var workspace_node := _resolve_workspace_node(main_scene, character_node)
	var replication := get_node_or_null("/root/ImportedPlaceNetwork")
	if replication != null and replication.role(character_node) == "client":
		# The authority owns StarterPack and character scripts on every spawn.
		# Filling perceived gaps from the local templates creates tools that the
		# server can neither equip nor destroy later in the round.
		replication.track_character(character_node, workspace_node)
		return
	var services := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var players_service: Node = services.get("Players", null)
	if players_service == null:
		return
	_ensure_local_player_nodes(players_service, services.get("StarterGui", null), services.get("StarterPack", null), services.get("StarterPlayer", null), true)
	var local_player := players_service.get_node_or_null("LocalPlayer")
	if local_player == null:
		return
	# Rebinding inventory/GUI to an existing character is not a respawn.
	# Otherwise late UI setup teleports an active survivor back to the lobby.
	var binding := [local_player.get_instance_id(), workspace_node.get_instance_id()]
	if character_node.get_meta("bobux_character_binding", []) == binding:
		return
	character_node.set_meta("bobux_character_binding", binding)
	_clone_missing_inventory_children(services.get("StarterPack"), local_player.get_node_or_null("Backpack"), character_node)
	if not bool(local_player.get_meta("bobux_player_joined", false)):
		local_player.set_meta("bobux_player_joined", true)
		_assign_initial_team(local_player, players_service.get_parent().get_service("Teams"))
		BobuxInstance.wrap(players_service).PlayerAdded.Fire(BobuxInstance.wrap(local_player))
	local_player.set_meta("bobux_character_instance_id", character_node.get_instance_id())
	character_node.set_meta("bobux_player_instance_id", local_player.get_instance_id())
	character_node.set_meta("bobux_workspace_instance_id", workspace_node.get_instance_id())
	character_node.add_to_group("roblox_live_characters")
	character_node.set_meta("roblox_class", "Model")
	character_node.set_meta("Name", RobloxInstanceTree.name_of(local_player))
	RobloxInstanceTree.bind_character(character_node, workspace_node)
	var starter_player: Node = services.get("StarterPlayer", null)
	if starter_player != null:
		var starter_character_scripts := starter_player.get_node_or_null("StarterCharacterScripts")
		if starter_character_scripts != null:
			_clone_missing_children(starter_character_scripts, character_node)
	# Test Here already placed the local Studio avatar. Configure its real
	# respawn points without teleporting it again before CharacterAdded.
	var test_here := preserve_studio_origin and bool(character_node.get_meta("bobux_studio_playtest", false))
	refresh_local_team_spawns(character_node, not test_here)
	BobuxInstance.wrap(local_player)._shared_event("CharacterAdded").Fire(BobuxInstance.wrap(character_node))
	BobuxInstance.wrap(local_player).Changed.Fire("Character")


func bind_network_player_character(character: Node, workspace: Node, peer: int, username: String, user_id: String) -> void:
	if not is_instance_valid(character) or not is_instance_valid(workspace): return
	var services := _ensure_roblox_service_nodes(get_tree().root, workspace)
	var players_service: Node = services.Players
	var player := players_service.get_node_or_null("Peer_%d" % peer)
	var joined := player == null
	if joined:
		player = Node.new()
		player.name = "Peer_%d" % peer
		player.set_meta("roblox_class", "Player")
		player.set_meta("roblox_ref", "player:%d" % peer)
		player.set_meta("bobux_peer_id", peer)
		player.set_meta("bobux_player_joined", true)
		player.set_meta("bobux_workspace_instance_id", workspace.get_instance_id())
		player.set_meta("Name", username)
		player.set_meta("UserId", user_id)
		var account := NetworkManager.get_runtime_player(peer)
		if account.has("groups"): player.set_meta(RobloxRoomTicket.MEMBERSHIP_META, account.groups)
		if account.has("join_data"): player.set_meta(RobloxRoomTicket.JOIN_META, account.join_data)
		players_service.add_child(player)
		for child_name in ["Backpack", "StarterGear", "PlayerGui", "PlayerScripts"]:
			var child := Node.new()
			child.name = child_name
			child.set_meta("roblox_class", child_name)
			child.set_meta("roblox_ref", "player:%d:%s" % [peer, child_name])
			player.add_child(child)
		_clone_missing_children(services.StarterGui, player.get_node("PlayerGui"))
		_clone_missing_inventory_children(services.StarterPack, player.get_node("Backpack"), character)
		var scripts: Node = services.StarterPlayer.get_node_or_null("StarterPlayerScripts")
		if scripts != null: _clone_missing_children(scripts, player.get_node("PlayerScripts"))
		_assign_initial_team(player, players_service.get_parent().get_service("Teams"))
	if _bound_character_for_player(player) == character: return
	player.set_meta("bobux_character_instance_id", character.get_instance_id())
	character.set_meta("bobux_player_instance_id", player.get_instance_id())
	character.set_meta("bobux_workspace_instance_id", workspace.get_instance_id())
	character.add_to_group("roblox_live_characters")
	character.set_meta("roblox_class", "Model")
	character.set_meta("Name", username)
	character.set_meta("roblox_ref", "character:%d" % peer)
	RobloxInstanceTree.bind_character(character, workspace)
	var character_scripts: Node = services.StarterPlayer.get_node_or_null("StarterCharacterScripts")
	if character_scripts != null: _clone_missing_children(character_scripts, character)
	if joined: BobuxInstance.wrap(players_service).PlayerAdded.Fire(BobuxInstance.wrap(player))
	refresh_local_team_spawns(character, true, true)
	BobuxInstance.wrap(player)._shared_event("CharacterAdded").Fire(BobuxInstance.wrap(character))
	BobuxInstance.wrap(player).Changed.Fire("Character")
	_refresh_authored_scripts_by_id(player.get_instance_id())
	_refresh_authored_scripts_by_id(character.get_instance_id())

func unbind_network_player(character: Node) -> void:
	var player := _live_node(instance_from_id(int(character.get_meta("bobux_player_instance_id", 0))))
	if player != null:
		BobuxInstance.wrap(player.get_parent()).PlayerRemoving.Fire(BobuxInstance.wrap(player))
		player.queue_free()
	RobloxInstanceTree.unbind_character(character)

func _assign_initial_team(player: Node, teams: Node) -> void:
	if teams == null or not bool(player.get_meta("Neutral", true)): return
	var best: Node = null
	var count := 2147483647
	for team in teams.get_children():
		if team.is_queued_for_deletion() or str(team.get_meta("roblox_class", "")) != "Team": continue
		if not bool(team.get_meta("AutoAssignable", team.get_meta("roblox_properties", {}).get("AutoAssignable", true))): continue
		var members := BobuxInstance.wrap(team).GetPlayers().size()
		if members < count:
			best = team
			count = members
	if best != null: BobuxInstance.wrap(player)._set(&"Team", BobuxInstance.wrap(best))


func refresh_local_team_spawns(character: Node, place_initial: bool = false, keep_assigned_slot: bool = false) -> void:
	var points := team_spawn_positions(character, keep_assigned_slot)
	if points.is_empty(): return
	var initial_index := randi_range(0, points.size() - 1) if place_initial else -1
	if character.has_method("configure_spawn_points"): character.configure_spawn_points(points, initial_index)
	if place_initial and character.has_method("set_lua_position"):
		character.set_lua_position(points[initial_index])
		character.set_initial_spawn_position(points[initial_index])


func team_spawn_positions(character: Node, keep_assigned_slot: bool = false) -> Array[Vector3]:
	if not is_instance_valid(character) or not character.is_inside_tree(): return []
	var player := _live_node(instance_from_id(int(character.get_meta("bobux_player_instance_id", 0))))
	if player == null: return []
	var workspace := _resolve_workspace_node(character.get_tree().root, character)
	if workspace == null: return []
	var wrapper := BobuxInstance.wrap(player)
	var color: Variant = player.get_meta("TeamColor", 194)
	var brick_color := preload("res://addons/roblox_runtime/roblox_brick_color.gd")
	var team_color := brick_color.number(color)
	var neutral := bool(player.get_meta("Neutral", true))
	var preferred: Variant = wrapper._get(&"RespawnLocation")
	var assigned := Vector3.INF
	if keep_assigned_slot and neutral and character.has_method("get_respawn_position"):
		assigned = character.get_respawn_position()
	var assigned_is_eligible := false
	var points: Array[Vector3] = []
	var has_spawns := false
	var pending: Array[Node] = [workspace]
	while not pending.is_empty():
		var candidate: Node = pending.pop_back()
		if candidate.is_queued_for_deletion() or RobloxInstanceTree.is_root(candidate): continue
		pending.append_array(candidate.get_children())
		if str(candidate.get_meta("roblox_class", "")) != "SpawnLocation" or not candidate is Node3D: continue
		has_spawns = true
		var props := DeferredPartProperties.read_on_node(candidate)
		if not bool(candidate.get_meta("Enabled", props.get("Enabled", true))): continue
		var spawn_neutral := bool(candidate.get_meta("Neutral", props.get("Neutral", true)))
		var spawn_color: Variant = candidate.get_meta("TeamColor", props.get("TeamColor", 194))
		if not spawn_neutral and (neutral or brick_color.number(spawn_color) != team_color): continue
		var center: Vector3 = candidate.global_position
		if candidate is MeshInstance3D:
			var bounds: AABB = candidate.global_transform * candidate.get_aabb()
			center = Vector3(bounds.get_center().x, bounds.end.y + 0.12, bounds.get_center().z)
			if spawn_neutral and assigned.is_finite() and assigned.y >= bounds.end.y and assigned.y < bounds.end.y + 3.0:
				var footprint_point := Vector3(assigned.x, bounds.get_center().y, assigned.z)
				assigned_is_eligible = assigned_is_eligible or bounds.grow(0.01).has_point(footprint_point)
		if preferred is BobuxInstance and preferred.node == candidate:
			points.assign([center])
			return points
		points.append(center)
	# The multiplayer spawner already reserved a safe offset on this neutral
	# pad. Reapplying its center would stack every player in the same collider.
	if assigned_is_eligible: return []
	# A foreign or disabled spawn must never become the legacy fallback.
	# Roblox starts near the workspace origin if no SpawnLocation qualifies.
	if has_spawns and points.is_empty():
		points.append(workspace.global_position + Vector3(0, 2.5, 0))
	return points


func collect_live_player_scripts(context_node: Node, character: Node = null, inventory_state: Dictionary = {}) -> Array[Node]:
	var state := inventory_state if not inventory_state.is_empty() else get_local_inventory_state(context_node, character)
	var pending: Array[Node] = []
	for key in ["local_player", "character"]:
		var node := _live_node(state.get(key))
		if node != null:
			pending.append(node)
	var result: Array[Node] = []
	var seen := {}
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if seen.has(node.get_instance_id()):
			continue
		seen[node.get_instance_id()] = true
		if str(node.get_meta("roblox_class", "")) in ["Script", "LocalScript"] and not bool(node.get_meta("disabled", false)):
			result.append(node)
		pending.append_array(node.get_children())
	return result

func start_new_player_scripts(context_node: Node, character: Node = null, inventory_state: Dictionary = {}) -> void:
	if not is_instance_valid(context_node) or not context_node.is_inside_tree(): return
	for script_node in collect_live_player_scripts(context_node, character, inventory_state):
		if script_node.has_meta("bobux_script_runtime_id"): continue
		var realm:=authored_script_realm(script_node)
		if realm.is_empty():continue
		var source := str(script_node.get_meta("code", script_node.get_meta("lua_source", "")))
		if source.is_empty(): continue
		start_script(source, script_node, {"realm": realm, "retain": true, "defer_compilation": true})

func _start_new_player_scripts_by_id(id: int) -> void:
	var context: Variant = instance_from_id(id)
	if is_instance_valid(context): start_new_player_scripts(context)


func authored_script_realm(script_node:Node)->String:
	var local_peer:=0
	var bridge:=get_node_or_null("/root/ImportedPlaceNetwork")
	if bridge!=null and bridge.networked():local_peer=multiplayer.get_unique_id()
	return preload("res://addons/roblox_runtime/roblox_script_execution.gd").realm(script_node,local_peer,RobloxInstanceTree.parent)

func _refresh_authored_scripts_by_id(id: int, startup_ids: Variant = null) -> void:
	var context := _live_node(instance_from_id(id))
	if context == null or context.is_queued_for_deletion() or not context.is_inside_tree(): return
	var pending: Array[Node] = [context]
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		if item.is_queued_for_deletion(): continue
		var class_name_ := str(item.get_meta("roblox_class", ""))
		if class_name_ in ["Script", "LocalScript"]:
			var realm:=authored_script_realm(item)
			var enabled:=not realm.is_empty()
			if not enabled and item.has_meta("bobux_script_runtime_id"):
				stop_script(int(item.get_meta("bobux_script_runtime_id")))
				item.remove_meta("bobux_script_runtime_id")
			elif enabled and not item.has_meta("bobux_script_runtime_id"):
				var source := str(item.get_meta("code", item.get_meta("lua_source", "")))
				if not source.is_empty():
					var result := start_script(source, item, {"realm": realm, "retain": true, "defer_compilation": true})
					if startup_ids != null and result.get("queued", false):
						startup_ids[int(result.runtime_id)] = true
			elif enabled and startup_ids != null:
				startup_ids[int(item.get_meta("bobux_script_runtime_id"))] = true
		for child in item.get_children():
			if not BobuxInstance._is_native_helper(child): pending.append(child)


func get_local_inventory_state(context_node: Node = null, character_override: Node = null) -> Dictionary:
	if _manifest_install_depth > 0: return {}
	var main_scene: Node = get_tree().current_scene if is_inside_tree() else null
	if main_scene == null and context_node != null and is_instance_valid(context_node) and context_node.is_inside_tree():
		# Embedded Studio viewports and headless playtests may not own
		# SceneTree.current_scene. Search from the real tree root so we reuse the
		# Studio DataModel instead of silently creating a second empty one.
		main_scene = context_node.get_tree().root
	var workspace_node := _resolve_workspace_node(main_scene, context_node)
	var services := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var players_service: Node = services.get("Players", null)
	if players_service == null:
		return {}
	var local_player := players_service.get_node_or_null("LocalPlayer")
	if local_player == null:
		return {}
	return _inventory_state_for_player(local_player,character_override)

func _inventory_state_for_player(local_player:Node,character_override:Node=null)->Dictionary:
	if not is_instance_valid(local_player):return {}
	if character_override != null and is_instance_valid(character_override):
		local_player.set_meta("bobux_character_instance_id", character_override.get_instance_id())
		character_override.set_meta("bobux_player_instance_id", local_player.get_instance_id())
	var backpack := local_player.get_node_or_null("Backpack")
	var character := _bound_character_for_player(local_player)
	var backpack_tools: Array[Node] = _direct_tool_children(backpack)
	var equipped_tools: Array[Node] = _direct_tool_children(character)
	var tools: Array[Node] = []
	tools.append_array(equipped_tools)
	tools.append_array(backpack_tools)
	tools.sort_custom(func(a: Node, b: Node) -> bool:
		var a_order := int(a.get_meta("bobux_inventory_order", 1000000))
		var b_order := int(b.get_meta("bobux_inventory_order", 1000000))
		if a_order == b_order:
			return str(a.name).naturalnocasecmp_to(str(b.name)) < 0
		return a_order < b_order
	)
	return {
		"local_player": local_player,
		"backpack": backpack,
		"character": character,
		"tools": tools,
		"backpack_tools": backpack_tools,
		"equipped_tools": equipped_tools,
		"equipped_tool": equipped_tools[0] if not equipped_tools.is_empty() else null,
	}


func _tool_inventory_state(tool:Node,context:Node=null,character:Node=null)->Dictionary:
	var replication:=get_node_or_null("/root/ImportedPlaceNetwork")
	if replication==null or replication.role(tool)!="server":return get_local_inventory_state(context,character)
	var player:Node
	if is_instance_valid(character):player=_live_node(instance_from_id(int(character.get_meta("bobux_player_instance_id",0))))
	var cursor:=tool
	while player==null and cursor!=null:
		if str(cursor.get_meta("roblox_class",""))=="Player":player=cursor;break
		var owner_id:=int(cursor.get_meta("bobux_player_instance_id",0))
		if owner_id>0:player=_live_node(instance_from_id(owner_id))
		cursor=cursor.get_parent()
	return _inventory_state_for_player(player)

func _send_tool_input(tool:Node,action:String)->void:
	preload("res://addons/roblox_runtime/roblox_tool_network.gd").send(get_node("/root/ImportedPlaceNetwork"),tool,action)

func equip_local_tool(tool_node: Node, context_node: Node = null, character_override: Node = null) -> bool:
	if not _is_tool_node(tool_node):
		return false
	var state := _tool_inventory_state(tool_node,context_node,character_override)
	var backpack: Node = state.get("backpack", null)
	var character: Node = state.get("character", null)
	if backpack == null or character == null or not is_instance_valid(backpack) or not is_instance_valid(character):
		return false
	if tool_node.get_parent() == character:
		return true
	var equipped_tools: Array = state.get("equipped_tools", []) if state.get("equipped_tools", []) is Array else []
	for equipped_variant in equipped_tools:
		if equipped_variant is Node and equipped_variant != tool_node:
			unequip_local_tool(equipped_variant as Node, context_node)
	_reparent_inventory_node(tool_node, character)
	tool_node.set_meta("bobux_tool_equipped", true)
	tool_node.set_meta("bobux_equipped_character_id", character.get_instance_id())
	_set_inventory_tool_tree_visible(tool_node, true)
	_position_equipped_tool(tool_node)
	start_new_player_scripts(character, character)
	_send_tool_input(tool_node,"equip")
	BobuxInstance.wrap(tool_node).Equipped.Fire(BobuxMouse.new(state.get("local_player")))
	return true


func unequip_local_tool(tool_node: Node, context_node: Node = null) -> bool:
	if not _is_tool_node(tool_node):
		return false
	var state := _tool_inventory_state(tool_node,context_node)
	var backpack: Node = state.get("backpack", null)
	if backpack == null or not is_instance_valid(backpack):
		return false
	if tool_node.get_parent() == backpack:
		_set_inventory_tool_tree_visible(tool_node, false)
		return true
	_reparent_inventory_node(tool_node, backpack)
	tool_node.set_meta("bobux_tool_equipped", false)
	tool_node.remove_meta("bobux_equipped_character_id")
	_set_inventory_tool_tree_visible(tool_node, false)
	_send_tool_input(tool_node,"unequip")
	BobuxInstance.wrap(tool_node).Unequipped.Fire()
	return true


func unequip_all_local_tools(context_node: Node = null) -> int:
	var state := _tool_inventory_state(context_node,context_node) if is_instance_valid(context_node) else get_local_inventory_state(context_node)
	var equipped_tools: Array = state.get("equipped_tools", []) if state.get("equipped_tools", []) is Array else []
	var changed := 0
	for tool_variant in equipped_tools.duplicate():
		if tool_variant is Node and unequip_local_tool(tool_variant as Node, context_node):
			changed += 1
	return changed


func activate_local_tool(tool_node: Node, context_node: Node = null) -> bool:
	if not _is_tool_node(tool_node):
		return false
	var state := _tool_inventory_state(tool_node,context_node)
	var character: Node = state.get("character", null)
	if character == null or tool_node.get_parent() != character:
		return false
	if not bool(tool_node.get_meta("Enabled",tool_node.get_meta("roblox_properties",{}).get("Enabled",true))):return false
	var now_msec := Time.get_ticks_msec()
	var cooldown_seconds := clampf(float(tool_node.get_meta("bobux_tool_cooldown", 0.0)), 0.0, 10.0)
	var last_activation_msec := int(tool_node.get_meta("bobux_tool_last_activation_msec", 0))
	if cooldown_seconds > 0.0 and now_msec - last_activation_msec < roundi(cooldown_seconds * 1000.0):
		return false
	tool_node.set_meta("bobux_tool_last_activation_msec", now_msec)
	tool_node.set_meta("bobux_tool_active",true)
	_send_tool_input(tool_node,"activate")
	BobuxInstance.wrap(tool_node).Activated.Fire()
	var damage := clampf(float(tool_node.get_meta("bobux_tool_damage", 0.0)), 0.0, 200.0)
	if damage > 0.0 and character is Node3D and get_node("/root/ImportedPlaceNetwork").role(tool_node)!="client":
		_apply_local_tool_damage(tool_node, character as Node3D, damage)
	return true

func deactivate_local_tool(tool:Node,context:Node=null)->bool:
	if not _is_tool_node(tool) or not bool(tool.get_meta("bobux_tool_active",false)):return false
	var state:=_tool_inventory_state(tool,context)
	if tool.get_parent()!=state.get("character"):return false
	tool.set_meta("bobux_tool_active",false)
	_send_tool_input(tool,"deactivate")
	BobuxInstance.wrap(tool).Deactivated.Fire()
	return true


func _apply_local_tool_damage(tool_node: Node, character: Node3D, damage: float) -> bool:
	if tool_node == null or character == null or not character.is_inside_tree():
		return false
	var stud_scale := maxf(float(character.get_meta("roblox_stud_scale", 1.0)), 0.25)
	var attack_range := clampf(float(tool_node.get_meta("bobux_tool_range", 5.0)), 1.0, 24.0) * stud_scale
	var attack_origin := character.global_position + Vector3.UP * 2.2 * stud_scale
	var attack_forward := -character.global_transform.basis.z
	var visuals := character.get_node_or_null("Visuals") as Node3D
	if visuals != null:
		# The block avatar mesh faces its local +Z direction.
		attack_forward = visuals.global_transform.basis.z
	attack_forward.y = 0.0
	if attack_forward.length_squared() <= 0.001:
		attack_forward = Vector3.FORWARD
	else:
		attack_forward = attack_forward.normalized()

	var scene := get_tree().current_scene
	if scene == null:
		return false
	var target: CharacterBody3D = null
	var target_distance := INF
	for candidate_variant in scene.find_children("*", "CharacterBody3D", true, false):
		if not candidate_variant is CharacterBody3D:
			continue
		var candidate := candidate_variant as CharacterBody3D
		if candidate == character or not candidate.has_method("take_damage"):
			continue
		var offset := candidate.global_position + Vector3.UP * stud_scale * 1.8 - attack_origin
		var distance := offset.length()
		if distance > attack_range or distance >= target_distance:
			continue
		var direction := offset.normalized() if distance > 0.001 else attack_forward
		# Very close contacts count even when the camera is turning. Longer hits
		# must remain in the forward hemisphere like a Roblox melee Tool.
		if distance > 1.45 * stud_scale and direction.dot(attack_forward) < 0.05:
			continue
		target = candidate
		target_distance = distance
	if target == null:
		return false

	var handle := _find_tool_handle(tool_node)
	var hit_part: Node = target.get_node_or_null("HumanoidRootPart")
	if hit_part == null:
		hit_part = target
	if handle != null:
		notify_part_touched(handle, hit_part)
	var root_scene := get_tree().current_scene
	if root_scene != null and root_scene.has_method("request_lua_tool_damage"):
		return bool(root_scene.call("request_lua_tool_damage", target, damage, character))
	target.call("take_damage", damage)
	return true

func unbind_local_player_character(character_node: Node = null) -> void:
	var main_scene: Node = get_tree().current_scene if is_inside_tree() else null
	if main_scene == null and character_node != null and is_instance_valid(character_node) and character_node.is_inside_tree():
		main_scene = character_node.get_tree().root
	var workspace_node := _resolve_workspace_node(main_scene, character_node)
	var services := _ensure_roblox_service_nodes(main_scene, workspace_node)
	var players_service: Node = services.get("Players", null)
	if players_service == null:
		return
	var local_player := players_service.get_node_or_null("LocalPlayer")
	if local_player == null:
		return
	var bound_id := int(local_player.get_meta("bobux_character_instance_id", 0))
	if character_node == null or not is_instance_valid(character_node) or bound_id == character_node.get_instance_id():
		if bool(local_player.get_meta("bobux_player_joined", false)):
			BobuxInstance.wrap(players_service).PlayerRemoving.Fire(BobuxInstance.wrap(local_player))
		var bound_character := _bound_character_for_player(local_player)
		if bound_character != null: RobloxInstanceTree.unbind_character(bound_character)
		local_player.remove_meta("bobux_player_joined")
		local_player.remove_meta("bobux_character_instance_id")

func begin_part_contact(touched_part: Node,hit_part: Node,source: String) -> bool:
	return preload("res://addons/roblox_runtime/roblox_touch_contacts.gd").begin(self,touched_part,hit_part,source)

func end_part_contact(touched_part: Node,hit_part: Node,source: String) -> void:
	preload("res://addons/roblox_runtime/roblox_touch_contacts.gd").end(self,touched_part,hit_part,source)

func end_part_contact_by_id(touched_id: int, hit_id: int, source: String) -> void:
	end_part_contact(instance_from_id(touched_id) as Node, instance_from_id(hit_id) as Node, source)

func notify_part_touched(touched_part: Node, hit_part: Node) -> void:
	# A sweep result is delivered after physics. Either part can have left
	# Workspace between the query and the callback.
	if not preload("res://addons/roblox_runtime/roblox_touch_contacts.gd").eligible(self, touched_part, hit_part):
		return
	BobuxInstance.wrap(touched_part).Touched.Fire(BobuxInstance.wrap(hit_part))

func notify_jump_request(character: Node) -> void:
	# Dispatch only to the DataModel bound to this local character, including
	# Studio's isolated play viewport. Do not create services on every input.
	for cached in _live_service_caches():
		var services: Dictionary = cached.get("services", {})
		var players: Node = services.get("Players") as Node
		if not is_instance_valid(players):
			continue
		var local_player := players.get_node_or_null("LocalPlayer")
		if local_player == null or int(local_player.get_meta("bobux_character_instance_id", 0)) != character.get_instance_id():
			continue
		_fire_existing_runtime_event(services.get("UserInputService") as Node, "JumpRequest", [])

func _notification(what: int) -> void:
	if what not in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] or _service_nodes_cache.is_empty(): return
	var lost := what == NOTIFICATION_APPLICATION_FOCUS_OUT
	for cached in _live_service_caches():
		var service := _live_node(cached.get("services", {}).get("UserInputService"))
		if service == null: continue
		# The OS may deliver a key-up to another app after alt-tab, but
		# connected controllers must not lose their slot in the process.
		if lost: RobloxUserInputState.clear(service, false)
		_fire_existing_runtime_event(service, "WindowFocusReleased" if lost else "WindowFocused", [])

func _controller_changed(_device: int, _connected: bool) -> void:
	if _service_nodes_cache.is_empty(): return
	var devices := Input.get_connected_joypads()
	for cached in _live_service_caches():
		var service := _live_node(cached.get("services", {}).get("UserInputService"))
		if service != null: _sync_controller_slots(service, devices)

func _sync_controller_slots(service: Node, devices: Array) -> void:
	var before: Dictionary = service.get_meta(RobloxUserInputState.SLOTS, {}).duplicate()
	var after := RobloxUserInputState.controller_slots(service, devices).duplicate()
	for slot in before:
		if before[slot] != after.get(slot):
			_fire_existing_runtime_event(service, "GamepadDisconnected", [slot])
	for slot in after:
		if after[slot] != before.get(slot):
			_fire_existing_runtime_event(service, "GamepadConnected", [slot])
	if before.is_empty() != after.is_empty():
		_fire_existing_runtime_event(service, "PropertyChanged_GamepadEnabled", [])
		_fire_existing_runtime_event(service, "Changed", ["GamepadEnabled"])

func notify_textbox_focus(source: Node, focused: bool) -> void:
	if not is_instance_valid(source) or source.is_queued_for_deletion(): return
	var model := RobloxInstanceTree.parent(source)
	while model != null and not RobloxInstanceTree.is_root(model): model = RobloxInstanceTree.parent(model)
	if model == null: return
	var service: Node = model.get_service("UserInputService")
	if service != null:
		_fire_existing_runtime_event(service, "TextBoxFocused" if focused else "TextBoxFocusReleased", [BobuxInstance.wrap(source)])

func _input(event: InputEvent) -> void:
	if _scripts_paused or _service_nodes_cache.is_empty():
		return
	var controller := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var data := RobloxInputBridge.event_data(event)
	if data.is_empty() and not controller:
		return
	for cached in _live_service_caches():
		var services: Dictionary = cached.get("services", {})
		var players := _live_node(services.get("Players"))
		var input_service := _live_node(services.get("UserInputService"))
		if not is_instance_valid(players) or not is_instance_valid(input_service):
			continue
		var local_player := players.get_node_or_null("LocalPlayer")
		var character_id := int(local_player.get_meta("bobux_character_instance_id", 0)) if local_player != null else 0
		var character := instance_from_id(character_id) as Node if character_id != 0 else null
		if not is_instance_valid(character) or not character.is_inside_tree() or character.is_queued_for_deletion():
			continue
		if controller:
			data = RobloxUserInputState.controller_event(input_service, event, Input)
			if data.is_empty(): continue
		if RobloxUserInputState.record(input_service, data):
			_fire_existing_runtime_event(input_service, "LastInputTypeChanged", [data.UserInputType])
		if event is InputEventMouse and character.get_viewport() == get_viewport():
			character.get_viewport().set_meta("bobux_pointer_position", event.position)
		var focus := get_viewport().gui_get_focus_owner()
		var character_focus := character.get_viewport().gui_get_focus_owner()
		RobloxTextBoxInput.track_focus_input(focus, data)
		if character_focus != focus:
			RobloxTextBoxInput.track_focus_input(character_focus, data)
		var processed := bool(character.get_meta("bobux_system_menu_open", false)) or (is_instance_valid(focus) and focus.is_visible_in_tree() and (focus is LineEdit or focus is TextEdit)) or (is_instance_valid(character_focus) and character_focus.is_visible_in_tree() and (character_focus is LineEdit or character_focus is TextEdit))
		var world: Node = cached.workspace
		if not processed and world.has_meta(RobloxContextActions.META):
			var actions: RefCounted = world.get_meta(RobloxContextActions.META)
			if actions.dispatch(data):
				get_viewport().set_input_as_handled()
				processed = true
		var event_name: String = {0: "InputBegan", 1: "InputChanged", 2: "InputEnded"}[int(data.UserInputState)]
		_fire_existing_runtime_event(input_service, event_name, [RobloxInputBridge.InputObject.new(data), processed])
		if data.UserInputType == 0 and data.UserInputState in [0, 2]:
			_fire_existing_runtime_event(local_player, "Mouse_Button1Down" if data.UserInputState == 0 else "Mouse_Button1Up", [])
		elif data.UserInputType == 8 and data.UserInputState in [0, 2] and not processed:
			_fire_existing_runtime_event(local_player, "Mouse_KeyDown" if data.UserInputState == 0 else "Mouse_KeyUp", [String.chr(int(data.KeyCode)).to_lower()])

func notify_humanoid_state_changed(humanoid: Node, previous: int, next_state: int) -> void:
	if previous == next_state: return
	_fire_existing_runtime_event(humanoid, "StateChanged", [previous, next_state])
	var boolean_events := {0: "FallingDown", 1: "Ragdoll", 2: "GettingUp", 3: "Jumping", 5: "FreeFalling", 11: "Strafing", 14: "PlatformStanding"}
	if boolean_events.has(previous):
		_fire_existing_runtime_event(humanoid, boolean_events[previous], [false])
	if previous == 13:
		_fire_existing_runtime_event(humanoid, "Seated", [false, null])
	if boolean_events.has(next_state):
		_fire_existing_runtime_event(humanoid, boolean_events[next_state], [true])
	if next_state == 13:
		var seat: Variant = BobuxInstance.wrap(humanoid)._get(&"SeatPart")
		_fire_existing_runtime_event(humanoid, "Seated", [true, seat])

func humanoid_is_forcefield_protected(humanoid: Node) -> bool:
	# Source: public Humanoid:TakeDamage; protection follows class/hierarchy,
	# including renamed ForceFields and ones parented to HumanoidRootPart.
	if not is_instance_valid(humanoid): return false
	var parent := humanoid.get_parent()
	if parent != null:
		var root_part := parent.get_node_or_null("HumanoidRootPart")
		if root_part != null:
			for child in root_part.get_children():
				if str(child.get_meta("roblox_class", child.name)) == "ForceField": return true
	var workspace: Node = _resolve_workspace_node(get_tree().root, humanoid) if humanoid.is_inside_tree() else null
	var ancestor := parent
	while ancestor != null and ancestor != workspace and str(ancestor.get_meta("roblox_class", "")) != "Workspace":
		for child in ancestor.get_children():
			if str(child.get_meta("roblox_class", child.name)) == "ForceField": return true
		ancestor = ancestor.get_parent()
	return false

func _fire_existing_runtime_event(target: Node, event_name: String, args: Array) -> void:
	if not is_instance_valid(target):
		return
	var registry: Dictionary = target.get_meta("_bobux_event_registry", {})
	var event: Variant = registry.get(event_name)
	if event != null:
		if event_name == "Seated":
			# Seated(false, nil) still has two public arguments. The legacy Fire
			# overload drops nils; preserve this Humanoid signature explicitly.
			event.call("FireArgs", args)
		else:
			event.callv("Fire", args)

func _clone_missing_children(source: Node, target: Node) -> void:
	if source == null or target == null:
		return
	var player_gui := str(target.get_meta("roblox_class", "")) == "PlayerGui"
	var new_gui_sources: Array[Node] = []
	var next_order := target.get_child_count()
	for child in source.get_children():
		if _is_tool_node(child):
			_set_inventory_tool_tree_visible(child, false)
		if player_gui and not BobuxInstance._clone_archivable(child):
			continue
		var existing := target.get_node_or_null(str(child.name))
		if existing != null:
			if _runtime_clone_matches_source(existing, child):
				continue
			# Starter containers are editable templates. A runtime clone with the
			# same name but another stable ref belongs to an older template
			# revision and must not shadow the current GUI/script tree.
			target.remove_child(existing)
			existing.free()
		var clone := child.duplicate()
		_copy_runtime_template_metadata_tree(child, clone)
		if player_gui:
			BobuxInstance._store_cloned_viewport_poses(child, clone)
			BobuxInstance._prune_unarchivable_clone(clone)
			new_gui_sources.append(child)
		BobuxInstance._reset_clone_metadata(clone)
		if not str(get_node("/root/ImportedPlaceNetwork").role(target)).is_empty():
			clone.set_meta("bobux_template_source_ref", str(child.get_meta("roblox_ref", "")))
			BobuxInstance._rekey_clone_tree(clone,child)
		clone.set_meta("bobux_runtime_generated", true)
		clone.set_meta("bobux_inventory_order", next_order)
		target.add_child(clone)
		if _is_tool_node(clone):
			_set_inventory_tool_tree_visible(clone, false)
		next_order += 1
	if not new_gui_sources.is_empty():
		var clones := {}
		BobuxInstance._clone_source_map(source, target, clones)
		for template in new_gui_sources:
			BobuxInstance._copy_drag_detector_clone_state(template, clones)


func _runtime_clone_matches_source(runtime_clone: Node, source: Node) -> bool:
	if runtime_clone == null or source == null:
		return false
	var source_ref := str(source.get_meta("roblox_ref", "")).strip_edges()
	var runtime_ref := str(runtime_clone.get_meta("bobux_template_source_ref", runtime_clone.get_meta("roblox_ref", ""))).strip_edges()
	if not source_ref.is_empty() or not runtime_ref.is_empty():
		return source_ref == runtime_ref
	var source_class := str(source.get_meta("roblox_class", source.get_class())).strip_edges()
	var runtime_class := str(runtime_clone.get_meta("roblox_class", runtime_clone.get_class())).strip_edges()
	return str(runtime_clone.name) == str(source.name) and runtime_class == source_class


func _copy_runtime_template_metadata_tree(source: Node, runtime_clone: Node) -> void:
	if source == null or runtime_clone == null:
		return
	for key_variant in source.get_meta_list():
		var key := str(key_variant)
		var value: Variant = source.get_meta(key_variant)
		if value is Dictionary:
			value = (value as Dictionary).duplicate(true)
		elif value is Array:
			value = (value as Array).duplicate(true)
		runtime_clone.set_meta(key, value)
	var child_count := mini(source.get_child_count(), runtime_clone.get_child_count())
	for child_index in range(child_count):
		_copy_runtime_template_metadata_tree(source.get_child(child_index), runtime_clone.get_child(child_index))


func _clone_missing_inventory_children(source: Node, backpack: Node, character: Node) -> void:
	if source == null or backpack == null:
		return
	var next_order := backpack.get_child_count()
	for child in source.get_children():
		if not _is_tool_node(child):
			continue
		_set_inventory_tool_tree_visible(child, false)
		if _find_matching_inventory_child(backpack, child) != null or _find_matching_inventory_child(character, child) != null:
			continue
		var clone := child.duplicate()
		_copy_runtime_template_metadata_tree(child, clone)
		BobuxInstance._reset_clone_metadata(clone)
		clone.set_meta("bobux_runtime_generated", true)
		clone.set_meta("bobux_inventory_order", next_order)
		backpack.add_child(clone)
		if not str(get_node("/root/ImportedPlaceNetwork").role(backpack)).is_empty():
			clone.set_meta("bobux_template_source_ref", str(child.get_meta("roblox_ref", "")))
			BobuxInstance._rekey_clone_tree(clone,child)
		_set_inventory_tool_tree_visible(clone, false)
		next_order += 1


func _find_matching_inventory_child(parent_node: Node, source_tool: Node) -> Node:
	if parent_node == null or source_tool == null:
		return null
	var source_ref := str(source_tool.get_meta("roblox_ref", "")).strip_edges()
	for child in parent_node.get_children():
		if not _is_tool_node(child):
			continue
		var child_ref := str(child.get_meta("bobux_template_source_ref", child.get_meta("roblox_ref", ""))).strip_edges()
		if not source_ref.is_empty() and child_ref == source_ref:
			return child
		if source_ref.is_empty() and str(child.name) == str(source_tool.name):
			return child
	return null


func _bound_character_for_player(local_player: Node) -> Node:
	if local_player == null or not is_instance_valid(local_player):
		return null
	var character_id := int(local_player.get_meta("bobux_character_instance_id", 0))
	if character_id > 0:
		var character_variant := instance_from_id(character_id)
		if character_variant is Node and is_instance_valid(character_variant):
			return character_variant as Node
	return local_player.get_node_or_null("Character")


func _direct_tool_children(parent_node: Node) -> Array[Node]:
	var result: Array[Node] = []
	if parent_node == null or not is_instance_valid(parent_node):
		return result
	for child in parent_node.get_children():
		if _is_tool_node(child):
			result.append(child)
	return result


func _is_tool_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	return str(node.get_meta("roblox_class", "")) in ["Tool", "HopperBin"] or node.is_in_group("roblox_tools")


func _reparent_inventory_node(node: Node, new_parent: Node) -> void:
	if node == null or new_parent == null or node.get_parent() == new_parent:
		return
	if node.is_inside_tree() and new_parent.is_inside_tree():
		node.reparent(new_parent, false)
	else:
		var previous_parent := node.get_parent()
		if previous_parent != null:
			previous_parent.remove_child(node)
		new_parent.add_child(node)


func template_importer_for(context: Node) -> RefCounted:
	var workspace := _resolve_workspace_node(get_tree().current_scene, context)
	if workspace == null: workspace = context
	var importer: RefCounted = workspace.get_meta("_bobux_template_importer") if workspace.has_meta("_bobux_template_importer") else null
	if importer == null:
		importer = preload("res://addons/rbxl_importer/rbxl_runtime_importer.gd").new()
		importer.scale_factor = BobuxInstance.wrap(workspace)._stud_scale()
		workspace.set_meta("_bobux_template_importer", importer)
	return importer

func _set_inventory_tool_tree_visible(root_node: Node, visible_in_world: bool, importer: RefCounted = null) -> void:
	if root_node == null or not is_instance_valid(root_node):
		return
	if visible_in_world and root_node is MeshInstance3D and bool(root_node.get_meta("bobux_deferred_geometry", false)):
		if importer == null: importer = template_importer_for(root_node)
		importer.materialize_template_part(root_node)
	if root_node is Node3D:
		(root_node as Node3D).visible = visible_in_world
	root_node.set_meta("BobuxTemplateOnly", not visible_in_world)
	for child in root_node.get_children():
		_set_inventory_tool_tree_visible(child, visible_in_world, importer)


func _position_equipped_tool(tool_node: Node) -> void:
	if not (tool_node is Node3D):
		return
	var tool_root := tool_node as Node3D
	var character := tool_node.get_parent()
	var hand_frame := Transform3D(Basis.IDENTITY, Vector3(1.55, 2.72, -0.62))
	if is_instance_valid(character) and character.has_method("get_tool_hand_transform"):
		hand_frame = character.call("get_tool_hand_transform")
	var properties: Dictionary = tool_node.get_meta("roblox_properties", {}) if tool_node.get_meta("roblox_properties", {}) is Dictionary else {}
	var grip_position := _vector3_from_manifest_value(properties.get("GripPos", properties.get("GripPosition", Vector3.ZERO)), Vector3.ZERO)
	var grip := Transform3D(Basis.IDENTITY, grip_position)
	var grip_value: Variant = properties.get("Grip")
	if grip_value is BobuxCFrame:
		grip = grip_value.transform
	else:
		var forward := _vector3_from_manifest_value(properties.get("GripForward", Vector3.FORWARD), Vector3.FORWARD)
		var up := _vector3_from_manifest_value(properties.get("GripUp", Vector3.UP), Vector3.UP)
		if forward.length_squared() > 0.001 and forward.cross(up).length_squared() > 0.001:
			grip.basis = Basis.looking_at(forward, up)
	var desired := hand_frame * grip.affine_inverse()
	var handle := _find_tool_handle(tool_node)
	if handle != null and handle != tool_root:
		var frame := handle.transform
		var axes := frame.basis
		var x_axis := axes.x.normalized()
		var y_axis := axes.y.normalized()
		var z_axis := axes.z.normalized()
		# Only a direct Handle with a positive, unsheared local frame has a
		# well-defined rotation here. Strip dimensions before solving the grip.
		if (handle.get_parent() == tool_root and frame.is_finite()
				and absf(x_axis.dot(y_axis)) < 0.0001 and absf(x_axis.dot(z_axis)) < 0.0001
				and absf(y_axis.dot(z_axis)) < 0.0001 and x_axis.cross(y_axis).dot(z_axis) > 0.999):
			var handle_frame := Transform3D(Basis(x_axis, y_axis, z_axis), frame.origin)
			desired = desired * handle_frame.affine_inverse()
		else:
			# Preserve the legacy path for nested, mirrored or invalid handles.
			desired.origin -= desired.basis * handle.position
	tool_root.transform = desired


func _find_tool_handle(root_node: Node) -> Node3D:
	if root_node == null:
		return null
	for child in root_node.get_children():
		if child is Node3D and (str(child.name).nocasecmp_to("Handle") == 0 or str(child.get_meta("Name", "")).nocasecmp_to("Handle") == 0):
			return child as Node3D
		var nested := _find_tool_handle(child)
		if nested != null:
			return nested
	return null


func _build_cframe_library() -> Dictionary:
	return {
		"new": Callable(self, "_create_cframe"),
		"identity": BobuxCFrame.new(),
		"Angles": Callable(self, "_create_cframe_angles"),
		"fromEulerAnglesXYZ": Callable(self, "_create_cframe_angles"),
		"fromEulerAnglesYXZ": Callable(self, "_create_cframe_angles_yxz"),
		"fromOrientation": Callable(self, "_create_cframe_angles_yxz"),
		"fromEulerAngles": Callable(self, "_create_cframe_euler_order"),
		"fromAxisAngle": Callable(self, "_create_cframe_axis_angle"),
		"fromRotationBetweenVectors": Callable(self, "_create_cframe_rotation_arc"),
		"fromMatrix": Callable(self, "_create_cframe_from_matrix"),
		"lookAt": Callable(self, "_create_cframe_look_at"),
		"lookAlong": Callable(self, "_create_cframe_look_along"),
	}


func _create_cframe(
	x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0,
	r00: Variant = null, r01: Variant = null, r02: Variant = null,
	r10: Variant = null, r11: Variant = null, r12: Variant = null,
	r20: Variant = null, r21: Variant = null, r22: Variant = null
) -> BobuxCFrame:
	if x is Vector3:
		if y is Vector3: return _create_cframe_look_at(x, y)
		return BobuxCFrame.new(Transform3D(Basis.IDENTITY, x))
	var basis := Basis.IDENTITY
	if r00 != null and r01 != null and r02 != null and r10 != null and r11 != null and r12 != null and r20 != null and r21 != null and r22 != null:
		# Roblox provides a row-major rotation matrix; Godot Basis stores columns.
		basis = Basis(
			Vector3(float(r00), float(r10), float(r20)),
			Vector3(float(r01), float(r11), float(r21)),
			Vector3(float(r02), float(r12), float(r22))
		)
	return BobuxCFrame.new(Transform3D(basis, Vector3(float(x), float(y), float(z))))


func _create_cframe_angles(x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0) -> BobuxCFrame:
	return BobuxCFrame.new(Transform3D(Basis.from_euler(Vector3(float(x), float(y), float(z)), EULER_ORDER_XYZ), Vector3.ZERO))


func _create_cframe_angles_yxz(x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0) -> BobuxCFrame:
	return BobuxCFrame.new(Transform3D(Basis.from_euler(Vector3(float(x), float(y), float(z)), EULER_ORDER_YXZ), Vector3.ZERO))


func _create_cframe_euler_order(x: Variant = 0.0, y: Variant = 0.0, z: Variant = 0.0, order: Variant = 0) -> Variant:
	var index := int(order.value()) if order is Object and order.has_method("value") else int(order)
	var orders := [EULER_ORDER_XYZ, EULER_ORDER_XZY, EULER_ORDER_YZX, EULER_ORDER_YXZ, EULER_ORDER_ZXY, EULER_ORDER_ZYX]
	if index < 0 or index >= orders.size():
		return RobloxAttributePolicy.error_value("CFrame.fromEulerAngles expects a RotationOrder")
	return BobuxCFrame.new(Transform3D(Basis.from_euler(Vector3(float(x), float(y), float(z)), orders[index]), Vector3.ZERO))


func _create_cframe_rotation_arc(from: Variant = null, to: Variant = null) -> Variant:
	if not (from is Vector3 and to is Vector3) or not from.is_finite() or not to.is_finite():
		return RobloxAttributePolicy.error_value("CFrame.fromRotationBetweenVectors expects two finite Vector3 directions")
	# Scale by the largest component first, so normalizing finite very large
	# or tiny directions cannot overflow/underflow their squared length.
	var a := _cframe_arc_unit(from)
	var b := _cframe_arc_unit(to)
	if a == Vector3.ZERO or b == Vector3.ZERO:
		# Bobux defines a zero direction as no rotation.
		return BobuxCFrame.new()
	var cross := a.cross(b)
	var dot := a.dot(b)
	var scale := maxf(absf(cross.x), maxf(absf(cross.y), absf(cross.z)))
	if scale == 0.0:
		if dot >= 0.0:
			return BobuxCFrame.new()
		# Exactly opposite: every perpendicular axis gives the same arc length.
		var seed := Vector3.RIGHT
		if absf(a.y) <= absf(a.x) and absf(a.y) <= absf(a.z):
			seed = Vector3.UP
		elif absf(a.z) <= absf(a.x):
			seed = Vector3.BACK
		return BobuxCFrame.new(Transform3D(Basis(a.cross(seed).normalized(), PI), Vector3.ZERO))
	var scaled := Vector3(cross.x / scale, cross.y / scale, cross.z / scale)
	var length := scaled.length()
	return BobuxCFrame.new(Transform3D(Basis(scaled / length, atan2(scale * length, dot)), Vector3.ZERO))


func _cframe_arc_unit(v: Vector3) -> Vector3:
	var scale := maxf(absf(v.x), maxf(absf(v.y), absf(v.z)))
	if scale == 0.0:
		return Vector3.ZERO
	return Vector3(v.x / scale, v.y / scale, v.z / scale).normalized()


func _create_cframe_axis_angle(axis: Vector3, angle: float) -> BobuxCFrame:
	if axis.is_zero_approx():
		return BobuxCFrame.new()
	return BobuxCFrame.new(Transform3D(Basis(axis.normalized(), angle), Vector3.ZERO))


func _create_cframe_from_matrix(
	position: Variant = Vector3.ZERO,
	right: Variant = Vector3.RIGHT,
	up: Variant = Vector3.UP,
	back: Variant = null
) -> BobuxCFrame:
	var origin := position as Vector3 if position is Vector3 else Vector3.ZERO
	var right_vector := right as Vector3 if right is Vector3 else Vector3.RIGHT
	var up_vector := up as Vector3 if up is Vector3 else Vector3.UP
	var back_vector := back as Vector3 if back is Vector3 else right_vector.cross(up_vector).normalized()
	var basis := Basis(right_vector, up_vector, back_vector)
	return BobuxCFrame.new(Transform3D(basis, origin))


func _create_cframe_look_at(
	position: Variant = Vector3.ZERO,
	target: Variant = Vector3.FORWARD,
	up: Variant = Vector3.UP
) -> BobuxCFrame:
	var origin := position as Vector3 if position is Vector3 else Vector3.ZERO
	var target_position := target as Vector3 if target is Vector3 else Vector3.FORWARD
	var up_vector := up as Vector3 if up is Vector3 else Vector3.UP
	return _create_cframe_look_along(origin, target_position - origin, up_vector)


func _create_cframe_look_along(origin: Vector3, direction: Vector3, up: Vector3 = Vector3.UP) -> BobuxCFrame:
	if direction.is_zero_approx():
		return BobuxCFrame.new(Transform3D(Basis.IDENTITY, origin))
	var back := -direction.normalized()
	var right := up.cross(back).normalized()
	if right.is_zero_approx():
		var fallback := Vector3.UP if absf(back.y) < 0.9 else Vector3.BACK
		right = fallback.cross(back).normalized()
	return BobuxCFrame.new(Transform3D(Basis(right, back.cross(right), back), origin))


func _brick_color_from_variant(value: Variant) -> Color:
	return preload("res://addons/roblox_runtime/brick_color_palette.gd").resolve(value)


func _build_brick_color_library() -> Dictionary:
	return preload("res://addons/roblox_runtime/roblox_brick_color.gd").libraries()

func _build_color3_library() -> Dictionary:
	return {
		"new": func(r: Variant = 0.0, g: Variant = 0.0, b: Variant = 0.0): return Color(float(r), float(g), float(b)),
		"fromRGB": func(r: Variant = 0.0, g: Variant = 0.0, b: Variant = 0.0): return Color(float(r) / 255.0, float(g) / 255.0, float(b) / 255.0),
		"fromHSV": func(h: Variant = 0.0, s: Variant = 0.0, v: Variant = 0.0): return Color.from_hsv(float(h), float(s), float(v)),
		"fromHex": func(value: Variant = null):
			var digits := str(value).trim_prefix("#")
			if not value is String or digits.length() not in [3, 6] or not digits.is_valid_hex_number(false):
				return RobloxAttributePolicy.error_value("Color3.fromHex expects RGB or RRGGBB")
			return Color.html(digits),
	}

func _build_raycast_params_library() -> Dictionary:
	return {
		"new": func(): return BobuxRaycastParams.new(),
	}

func _build_enum_proxy() -> Dictionary:
	var enums := {
		"FillDirection": {"Horizontal": 0, "Vertical": 1},
		"SortOrder": {"Name": 0, "Custom": 1, "LayoutOrder": 2},
		"HorizontalAlignment": {"Center": 0, "Left": 1, "Right": 2},
		"VerticalAlignment": {"Center": 0, "Top": 1, "Bottom": 2},
		"CameraType": {"Fixed": 0, "Attach": 1, "Watch": 2, "Track": 3, "Follow": 4, "Custom": 5, "Scriptable": 6},
		"Material": preload("res://addons/rbxl_importer/material_cache.gd").NAMED_MATERIAL_ENUMS.duplicate(),
		"PartType": {
			"Ball": 0,
			"Block": 1,
			"Cylinder": 2
		},
		"NormalId": {
			"Right": 0,
			"Top": 1,
			"Back": 2,
			"Left": 3,
			"Bottom": 4,
			"Front": 5
		},
		"EasingStyle": {
			"Linear": 0, "Sine": 1, "Back": 2, "Quad": 3, "Quart": 4,
			"Quint": 5, "Bounce": 6, "Elastic": 7, "Exponential": 8,
			"Circular": 9, "Cubic": 10
		},
		"EasingDirection": {"In": 0, "Out": 1, "InOut": 2},
		"BulkMoveMode": {
			"FireAllEvents": 0,
			"FireCFrameChanged": 1,
		},
		"RaycastFilterType": {
			"Exclude": 0,
			"Blacklist": 0,
			"Include": 1,
			"Whitelist": 1,
		},
		"CoreGuiType": {
			"PlayerList": 0, "Health": 1, "Backpack": 2, "Chat": 3,
			"EmotesMenu": 4, "SelfView": 5, "Captures": 6, "All": 7
		},
		"UserInputType": RobloxNumericEnums.domain("UserInputType"),
		"UserInputState": RobloxNumericEnums.domain("UserInputState"),
		"KeyCode": RobloxInputBridge.key_codes(),
		"HumanoidStateType": preload("res://scripts/player/humanoid/state_machine.gd").STATES.duplicate(),
		"HumanoidRigType": {"R6": 0, "R15": 1},
		"ThumbnailType": {"HeadShot": 0, "AvatarBust": 1, "AvatarThumbnail": 2},
		"ThumbnailSize": {"Size48x48": 0, "Size100x100": 1, "Size180x180": 2, "Size352x352": 3, "Size420x420": 4, "Size720x720": 5, "Size60x60": 6, "Size150x150": 7}
	}


	var detector := preload("res://addons/roblox_runtime/roblox_ui_drag_detector.gd")
	for domain in detector.ENUMS.values() + RobloxAnimationClip.ENUM_PROPERTIES.values():
		var items := {}
		for entry in detector.ENUM_NAMESPACE.DEFINITIONS[domain]:
			items[entry[0]] = entry[1]
		enums[domain] = items
	return enums


func notify_character_respawned(character: Node) -> void:
	var player := _live_node(instance_from_id(int(character.get_meta("bobux_player_instance_id", 0))))
	if player == null: return
	var workspace := _resolve_workspace_node(get_tree().root, character)
	var bridge := get_node("/root/ImportedPlaceNetwork")
	if bridge.role(character) != "client":
		var services := _ensure_roblox_service_nodes(get_tree().root, workspace)
		var old_backpack := player.get_node_or_null("Backpack")
		if old_backpack != null: BobuxInstance.wrap(old_backpack).Destroy()
		for tool in _direct_tool_children(character): BobuxInstance.wrap(tool).Destroy()
		var backpack := RobloxDataModelClass.create_instance("Backpack", "Backpack")
		backpack.set_meta("roblox_ref", "spawn-backpack:%d" % backpack.get_instance_id())
		player.add_child(backpack)
		_clone_missing_inventory_children(services.StarterPack, backpack, character)
		_clone_missing_inventory_children(player.get_node_or_null("StarterGear"), backpack, character)
		var gui := player.get_node_or_null("PlayerGui")
		if gui != null:
			var starter_gui_props: Dictionary = services.StarterGui.get_meta("roblox_properties", {})
			if bool(starter_gui_props.get("ResetPlayerGuiOnSpawn", true)):
				for screen in gui.get_children():
					var cls := str(screen.get_meta("roblox_class", ""))
					var props: Dictionary = screen.get_meta("roblox_properties", {})
					if RobloxClassCatalog.derives_from(cls, "LayerCollector") and not bool(screen.get_meta("ResetOnSpawn", props.get("ResetOnSpawn", true))):
						continue
					BobuxInstance.wrap(screen).Destroy()
				_clone_missing_children(services.StarterGui, gui)
				_refresh_authored_scripts_by_id(gui.get_instance_id())
		_refresh_authored_scripts_by_id(backpack.get_instance_id())
	BobuxInstance.wrap(player)._shared_event("CharacterAdded").Fire(BobuxInstance.wrap(character))
	BobuxInstance.wrap(player).Changed.Fire("Character")
