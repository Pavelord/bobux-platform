extends RefCounted
## Opt-in, device-local visual scaling only. Never changes authored shadow
## enablement, gameplay physics, meshes, materials or camera/UI resolution.
const PROFILES: Array[String] = ["Original", "Auto", "Performance"]
const AUTO_WINDOW := 2.0
const AUTO_SLOW_MS := 37.0
const AUTO_FAST_MS := 24.0
const AUTO_FAST_WINDOWS := 3
const FACTORS := [1.0, 0.75, 0.50]
var _sun: DirectionalLight3D
var _base := 0.0
var _last := -1.0
var _mode := "Original"
var _tier := 0
var _time := 0.0
var _frames := 0
var _fast_windows := 0

static func normalize(value: Variant) -> String:
	return str(value) if value is String and str(value) in PROFILES else "Original"

func reset() -> void:
	if is_instance_valid(_sun) and _last >= 0.0 and is_equal_approx(_sun.directional_shadow_max_distance, _last):
		_sun.directional_shadow_max_distance = _base
	_sun = null
	_last = -1.0
	_tier = 0
	_clear_samples()

func _clear_samples() -> void:
	_time = 0.0
	_frames = 0
	_fast_windows = 0

func update(light: DirectionalLight3D, mode: Variant, delta: float, sample: bool) -> void:
	var requested := normalize(mode)
	if requested == "Original" or not is_instance_valid(light):
		reset()
		_mode = requested
		return
	if not is_instance_valid(_sun) or _sun != light:
		reset()
		_sun = light
		_base = light.directional_shadow_max_distance
	elif _last >= 0.0 and not is_equal_approx(light.directional_shadow_max_distance, _last):
		# Authored runtime lighting changed while budget active. Respect that
		# new baseline; never restore the stale value when leaving the world.
		_base = light.directional_shadow_max_distance
		_last = -1.0
	if requested != _mode:
		_mode = requested
		_tier = 0
		_clear_samples()
	if requested == "Performance":
		_tier = 2
	elif not sample or not light.shadow_enabled or delta <= 0.0 or delta > 0.5:
		_clear_samples()
	else:
		_time += delta
		_frames += 1
		if _time >= AUTO_WINDOW and _frames > 0:
			var ms := _time * 1000.0 / float(_frames)
			if ms >= AUTO_SLOW_MS:
				_tier = mini(2, _tier + 1)
				_fast_windows = 0
			elif ms <= AUTO_FAST_MS:
				_fast_windows += 1
				if _fast_windows >= AUTO_FAST_WINDOWS:
					_tier = maxi(0, _tier - 1)
					_fast_windows = 0
			else: _fast_windows = 0
			_time = 0.0
			_frames = 0
	# Never increase explicitly short authored intervals or touch shadow_enabled.
	var desired := minf(_base, maxf(minf(_base, 16.0), _base * float(FACTORS[_tier])))
	if not is_equal_approx(light.directional_shadow_max_distance, desired):
		light.directional_shadow_max_distance = desired
	_last = desired