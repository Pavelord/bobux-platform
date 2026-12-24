extends RefCounted

## Path and PathWaypoint for Bobux Studio Play. No cloud requests and no
## cross-room lookup: the workspace comes only from the receiving DataModel.
const Grid := preload("res://addons/roblox_runtime/roblox_walk_grid.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const InstanceTree := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const STATE := &"_bobux_navigation_state"
const SERVICE_METHODS := {"CreatePath":true, "FindPathAsync":true, "ComputeRawPathAsync":true, "ComputeSmoothPathAsync":true}
const METHODS := ["ComputeAsync", "GetWaypoints", "GetPointCoordinates", "CheckOcclusionAsync"]
const DEFAULTS := {"AgentRadius":2.0, "AgentHeight":5.0, "AgentCanJump":true, "AgentCanClimb":false, "WaypointSpacing":4.0, "Costs":{}}
const SUCCESS := 0
const NO_PATH := 5
const MAX_WATCHES_PER_FRAME := 2

class Waypoint extends RefCounted:
	var lua_metatable: Variant
	var _position: Vector3
	var _action: Variant
	var _label: String

	func _init(position: Vector3, action: Variant, label: String) -> void:
		_position = position
		_action = action
		_label = label

	func __index(_vm: Variant, key: Variant) -> Variant:
		match str(key):
			"__bobux_attribute_kind": return "PathWaypoint"
			"Position": return _position
			"Label": return _label
			"Action": return _action
		return Policy.error_value(str(key) + " is not a valid member of PathWaypoint")

	func __newindex(_vm: Variant, _key: Variant, _value: Variant) -> Variant:
		return Policy.error_value("PathWaypoint values are immutable")

	func __eq(_vm: Variant, other: Variant) -> bool:
		return other is Waypoint and _position == other._position and _action == other._action and _label == other._label

var _world: WeakRef
var _path: WeakRef
var _registry: WeakRef
var _options: Dictionary
var _grid: Grid
var _blocked := -1
var _last_check := 0
var _queued := false
static var _watches: Array[WeakRef] = []
static var _cursor := 0

static func _number(x: Variant) -> bool:
	return (x is float or x is int) and not is_nan(float(x))

static func _parameters(arg: Variant) -> Variant:
	var options := DEFAULTS.duplicate(true)
	if arg == null or (arg is Array and arg.is_empty()): return options
	if not arg is Dictionary: return Policy.error_value("CreatePath expects a dictionary of agent parameters")
	for key in ["AgentRadius","AgentHeight","WaypointSpacing"]:
		if not arg.has(key): continue
		var value: Variant = arg[key]
		if not _number(value) or value < 0.125 or (key != "WaypointSpacing" and value > 128.0):
			return Policy.error_value("Invalid agent parameter: " + key)
		options[key] = float(value)
	for key in ["AgentCanJump","AgentCanClimb"]:
		if not arg.has(key): continue
		if not arg[key] is bool: return Policy.error_value(key + " must be a boolean")
		options[key] = arg[key]
	if arg.has("Costs"):
		var costs: Variant = arg.Costs
		if costs is Array and costs.is_empty(): return options
		if not costs is Dictionary or costs.size() > 256: return Policy.error_value("Costs expects a material or label dictionary")
		for key in costs:
			if not key is String or key.is_empty() or key.length() > 256 or not _number(costs[key]) or costs[key] <= 0.0:
				return Policy.error_value("Costs expects positive numbers indexed by material or label name")
			options.Costs[key] = float(costs[key])
	return options

static func waypoint(position: Variant, action: Variant, label: Variant, registry: RefCounted) -> Variant:
	if not position is Vector3 or not position.is_finite() or not label is String:
		return Policy.error_value("PathWaypoint.new expects a Vector3, PathWaypointAction and string label")
	if registry != null and action is Object:
		action = registry.coerce(action, "PathWaypointAction")
	if not _number(action) or action < 0 or action > 2 or int(action) != action:
		return Policy.error_value("Expected Enum.PathWaypointAction")
	return Waypoint.new(position, registry.item_from_value("PathWaypointAction", action) if registry else int(action), label)

static func create(service: Node, method: String, first: Variant, second: Variant, limit: Variant, registry: RefCounted, wrap: Callable) -> Variant:
	var parent := service.get_parent()
	if not InstanceTree.is_root(parent) or not is_instance_valid(parent.get_workspace()):
		return Policy.error_value("PathfindingService is not attached to a workspace")
	if method not in SERVICE_METHODS: return Policy.error_value("Unknown pathfinding method")
	var options: Variant = _parameters(first if method == "CreatePath" else null)
	if not options is Dictionary: return options
	if method in ["ComputeRawPathAsync", "ComputeSmoothPathAsync"] and (not _number(limit) or limit < 0):
		return Policy.error_value("Expected a non-negative maxDistance")
	var state: RefCounted = preload("res://addons/roblox_runtime/roblox_pathfinding.gd").new()
	var holder := Node.new()
	holder.name = "Path"
	holder.set_meta("roblox_class", "Path")
	holder.set_meta("Archivable", false)
	holder.set_meta("_bobux_orphan_tree", true)
	holder.set_meta(STATE, state)
	var path: RefCounted = wrap.call(holder)
	state._world = weakref(wrap.call(parent.get_workspace()))
	state._path = weakref(path)
	state._registry = weakref(registry) if registry else null
	state._options = options
	if method != "CreatePath":
		var failed: Variant = state._compute(first, second, limit if method != "FindPathAsync" else INF, method == "ComputeRawPathAsync")
		if failed != null: return failed
	return path

func status() -> Variant:
	var code := SUCCESS if _grid != null else NO_PATH
	var registry: RefCounted = _registry.get_ref() if _registry != null else null
	return registry.item_from_value("PathStatus", code) if registry else code

func _compute(a: Variant, b: Variant, limit: float, raw: bool) -> Variant:
	if not a is Vector3 or not b is Vector3 or not a.is_finite() or not b.is_finite():
		return Policy.error_value("Path endpoints must be finite Vector3 values")
	var old_success := _grid != null
	_grid = null
	_blocked = -1
	var world: RefCounted = _world.get_ref()
	if world and a.distance_to(b) <= limit:
		var candidate := Grid.new()
		if candidate.configure(a,b,_options) and candidate.build(world, _options.WaypointSpacing, raw):
			_grid = candidate
	var path: RefCounted = _path.get_ref()
	if path and old_success != (_grid != null): path._notify_property_changed("Status")
	_sync_watch()
	return null

func invoke(receiver: Variant, first: Variant, second: Variant, method: String) -> Variant:
	var path: RefCounted = _path.get_ref()
	if not receiver is RefCounted or receiver != path or not path or not is_instance_valid(path.node) or path.node.get_meta("_bobux_destroyed",false):
		return Policy.error_value("Expected a live Path receiver")
	match method:
		"ComputeAsync": return _compute(first, second, INF, false)
		"GetWaypoints", "GetPointCoordinates":
			var result := []
			var registry: RefCounted = _registry.get_ref() if _registry != null else null
			if _grid:
				for row in _grid.samples:
					result.append(row[0] if method == "GetPointCoordinates" else waypoint(row[0], row[1], row[2], registry))
			return result
		"CheckOcclusionAsync":
			if not _number(first) or first < 0 or first > (_grid.samples.size() if _grid else 0) or int(first) != first:
				return Policy.error_value("Occlusion start index is outside the path")
			return _grid.occlusion(_world.get_ref(), maxi(0, int(first)-1)) if _grid else -1
	return Policy.error_value("Unknown Path method")

func event(path: RefCounted, name: String) -> RefCounted:
	var signal_: RefCounted = path._shared_event(name)
	signal_._on_listener_change = _sync_watch
	return signal_

func _watching() -> bool:
	var path: RefCounted = _path.get_ref()
	var world: RefCounted = _world.get_ref()
	if not _grid or not path or not world or not is_instance_valid(world.node) or not is_instance_valid(path.node) or path.node.get_meta("_bobux_destroyed", false): return false
	var events: Dictionary = path.node.get_meta("_bobux_event_registry", {})
	for key in ["Blocked","Unblocked"]:
		if events.has(key) and not events[key].connections.is_empty(): return true
	return false

func _sync_watch() -> void:
	if not _queued and _watching():
		_queued = true
		_watches.append(weakref(self))

static func poll() -> void:
	# Round-robin and weak ownership. No per-frame work for unused paths.
	var now := Time.get_ticks_msec()
	for _i in mini(_watches.size(), MAX_WATCHES_PER_FRAME):
		if _cursor >= _watches.size(): _cursor = 0
		var state: RefCounted = _watches[_cursor].get_ref()
		if not state or not state._watching():
			if state: state._queued = false
			_watches.remove_at(_cursor)
			continue
		_cursor += 1
		if now - state._last_check < 200: continue
		state._last_check = now
		state._signal_changes()

func _signal_changes() -> void:
	var index := _grid.occlusion(_world.get_ref(), 0)
	if index == _blocked: return
	var old := _blocked
	var current := _grid
	_blocked = index
	var path: RefCounted = _path.get_ref()
	if old != -1: path._emit_shared_event("Unblocked", [old])
	# The callback can recompute or destroy the path synchronously.
	if index != -1 and current == _grid and _watching():
		path._emit_shared_event("Blocked", [index])
