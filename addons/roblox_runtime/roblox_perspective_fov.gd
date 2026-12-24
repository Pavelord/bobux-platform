extends RefCounted
## STAGED draft: not imported into Bobux's production runtime.
const STATE := &"_bobux_perspective_fov"
const WATCH := &"_bobux_perspective_watch"
const VERTICAL := 0
const DIAGONAL := 1
const MAX_AXIS := 2

static func _valid_mode(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= 2 and float(value) == floorf(float(value))

static func _valid_angle(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 1.0 and value <= 120.0

static func mode(camera: Camera3D) -> int:
	return int(snapshot(camera).get("mode", VERTICAL))

static func snapshot(camera: Camera3D) -> Dictionary:
	var raw: Variant = camera.get_meta(STATE, null) if camera.has_meta(STATE) else null
	if raw is Dictionary and raw.size() == 2 and _valid_mode(raw.get("mode")) and _valid_angle(raw.get("pin")):
		return {"mode": int(raw.mode), "pin": float(raw.pin)}
	return {}

static func _active(camera: Camera3D) -> bool:
	return camera.is_inside_tree() and camera.is_current() and camera.projection == Camera3D.PROJECTION_PERSPECTIVE

static func _aspect(camera: Camera3D) -> float:
	if not _active(camera): return 1.0
	var size := camera.get_viewport().get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0: return 1.0
	return size.x / size.y

static func _factor(mode_: int, aspect: float) -> float:
	match mode_:
		DIAGONAL: return sqrt(1.0 + aspect * aspect)
		MAX_AXIS: return maxf(1.0, aspect)
		_: return 1.0

static func _from_vertical(angle: float, mode_: int, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(angle * 0.5)) * _factor(mode_, aspect)))

static func _to_vertical(angle: float, mode_: int, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(angle * 0.5)) / _factor(mode_, aspect)))

static func angle(camera: Camera3D, axis_: int) -> float:
	var state := snapshot(camera)
	if not state.is_empty() and state.mode == axis_: return state.pin
	var aspect := _aspect(camera)
	var base := camera.fov if camera.keep_aspect == Camera3D.KEEP_HEIGHT else rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov * 0.5)) / aspect))
	return _from_vertical(base, axis_, aspect)

static func set_mode(camera: Camera3D, value: Variant) -> bool:
	if not _valid_mode(value): return false
	var new_mode := int(value)
	if mode(camera) == new_mode: return true
	var pinned := angle(camera, new_mode)
	# Behavior at native clamp extremes needs physical comparison.
	return restore(camera, {"mode":new_mode,"pin":clampf(pinned,1.0,120.0)})

static func set_angle(camera: Camera3D, axis_: int, value: Variant) -> bool:
	if not _valid_mode(axis_) or not _valid_angle(value): return false
	var selected := mode(camera)
	var aspect := _aspect(camera)
	var vertical := _to_vertical(float(value), axis_, aspect)
	var pinned := _from_vertical(vertical, selected, aspect)
	return restore(camera, {"mode":selected,"pin":clampf(pinned,1.0,120.0)})

static func restore(camera: Camera3D, state: Dictionary) -> bool:
	if not is_instance_valid(camera) or camera.is_queued_for_deletion() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE: return false
	if state.size() != 2 or not _valid_mode(state.get("mode")) or not _valid_angle(state.get("pin")): return false
	camera.set_meta(STATE, {"mode":int(state.mode),"pin":float(state.pin)})
	if _active(camera):
		activate(camera)
	return true

static func activate(camera: Camera3D) -> void:
	if not _active(camera) or snapshot(camera).is_empty(): return
	var viewport := camera.get_viewport()
	var callback := _resized.bind(weakref(camera))
	if not camera.has_meta(WATCH):
		viewport.size_changed.connect(callback)
		camera.tree_exiting.connect(_unwatch.bind(weakref(viewport),callback,weakref(camera)), CONNECT_ONE_SHOT)
		camera.set_meta(WATCH, true)
	_resized(weakref(camera))

static func _resized(reference: WeakRef) -> void:
	var camera := reference.get_ref() as Camera3D
	if not is_instance_valid(camera) or not _active(camera): return
	var state := snapshot(camera)
	if state.is_empty(): return
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = _to_vertical(state.pin, state.mode, _aspect(camera))

static func _unwatch(viewport_ref: WeakRef, callback: Callable, camera_ref: WeakRef) -> void:
	var viewport := viewport_ref.get_ref() as Viewport
	if is_instance_valid(viewport) and viewport.size_changed.is_connected(callback):
		viewport.size_changed.disconnect(callback)
	var camera := camera_ref.get_ref() as Camera3D
	if is_instance_valid(camera) and camera.has_meta(WATCH):
		camera.remove_meta(WATCH)
