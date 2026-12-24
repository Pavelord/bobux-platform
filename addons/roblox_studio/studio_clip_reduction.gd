extends RefCounted
## Conservative reduction for Bobux full-pose keys. No format or runtime
## changes. The plan stores original indices; every retained dictionary,
## including per-joint easing and weight, is copied without reconstruction.
const TOLERANCE := 0.001
# Reserve half the tolerance for float interpolation. We compare the SUM
# of translation errors over all joints, not just the active track.
const ACCEPT := TOLERANCE * .5
var count := 0
var minimum := 0
var _keys: Array[Dictionary] = []
var _lock := {}
var _joints: Array[String] = []
var _linear: Array[bool] = []
var _levels := {}
var _scores := {}


func build(clip: RefCounted) -> void:
	_keys = clip.keys.duplicate(true)
	count = _keys.size()
	minimum = count
	_lock.clear()
	_levels.clear()
	_scores.clear()
	_joints.clear()
	_linear.clear()
	for joint in clip.joints: _joints.append(joint[2])
	var kept: Array[int] = []
	for i in count:
		kept.append(i)
		if _keys[i].has("name"): _lock[i] = true
		_linear.append(_safe_key(_keys[i]))
	_levels[count] = kept.duplicate()
	# Pin both sides of each cue, even when no pose occurs at that instant.
	for event in clip.events:
		for i in range(1, count):
			if event.time >= _keys[i-1].time and event.time <= _keys[i].time:
				_lock[i-1] = true
				_lock[i] = true
	while kept.size() > 2:
		var best := INF
		var drop := -1
		for i in range(1, kept.size() - 1):
			if _lock.has(kept[i]): continue
			var span := Vector2i(kept[i-1], kept[i+1])
			if not _scores.has(span): _scores[span] = _score(span.x, span.y)
			var score: float = _scores[span]
			if score < best:
				best = score
				drop = i
		if drop < 0: break
		kept.remove_at(drop)
		minimum = kept.size()
		_levels[minimum] = kept.duplicate()


func _safe_key(key: Dictionary) -> bool:
	for prop in key:
		if prop not in ["time", "pose", "curves", "name"]: return false
	for part in key.pose:
		if part not in _joints: return false
		var value: Transform3D = key.pose[part]
		if not value.is_finite(): return false
		if absf(value.origin.x) > 32 or absf(value.origin.y) > 32 or absf(value.origin.z) > 32: return false
		if not value.basis.is_conformal() or not is_equal_approx(value.basis.determinant(), 1.0): return false
	for part in key.curves:
		if part not in _joints: return false
		var curve: Dictionary = key.curves[part]
		for prop in curve:
			if prop not in ["style", "direction", "weight"]: return false
		if curve.get("style", 0) != 0 or curve.get("direction", 0) != 0 or curve.get("weight", 1.0) != 1.0:
			return false
	return true


func _score(left: int, right: int) -> float:
	# Reject any span touching nonlinear, weighted or unknown data. With
	# constant rotations, old and new local translations are piecewise
	# linear. Their maximum aggregate norm is bounded by the largest value
	# at an ORIGINAL knot. Always revisit previously removed knots too.
	for i in range(left, right + 1):
		if not _linear[i]: return INF
	var start := _keys[left]
	var end := _keys[right]
	if end.time <= start.time: return INF
	var worst := 0.0
	for i in range(left + 1, right):
		var middle := _keys[i]
		var alpha := inverse_lerp(start.time, end.time, middle.time)
		var error := 0.0
		for part in _joints:
			var a: Transform3D = start.pose.get(part, Transform3D.IDENTITY)
			var b: Transform3D = end.pose.get(part, Transform3D.IDENTITY)
			var authored: Transform3D = middle.pose.get(part, Transform3D.IDENTITY)
			if a.basis != b.basis or a.basis != authored.basis: return INF
			error += authored.origin.distance_to(a.origin.lerp(b.origin, alpha))
			if error > ACCEPT: return INF
		worst = maxf(worst, error)
	return worst


func frames(requested: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i: int in _levels[clampi(requested, minimum, count)]:
		result.append(_keys[i].duplicate(true))
	return result
