extends RefCounted
## Relative timing of a set of complete pose diamonds. This helper owns no
## history or serialized state. Preview and release use the same pure bounds.
const Clip = preload("res://addons/roblox_studio/studio_r6_clip.gd")
const FPS := 30
var members := {}
var _source := 0
var _keys: Array = []
var _ticks := PackedInt32Array()
var _canonical := true


func clear() -> void:
	members.clear()
	_keys.clear()
	_ticks.clear()
	_source = 0
	_canonical = true


func single(clip: Clip, index: int) -> void:
	clear()
	if index <= 0 or index >= clip.keys.size(): return
	members[index] = true
	_source = clip.get_instance_id()
	for item in clip.keys:
		_keys.append(item)
		var ms := roundi(item.time * 1000.0)
		if absf(item.time * 1000.0 - ms) > .00001: _canonical = false
		_ticks.append(ms)


func current(clip: Clip) -> bool:
	if _source != clip.get_instance_id() or _keys.size() != clip.keys.size(): return false
	for i in _keys.size():
		if not is_same(_keys[i], clip.keys[i]): return false
		if _canonical and absf(clip.keys[i].time * 1000.0 - _ticks[i]) > .00001: return false
	return true


func toggle(clip: Clip, index: int) -> int:
	if not current(clip):
		single(clip, index)
	elif members.has(index):
		members.erase(index)
		if not members.is_empty(): return members.keys().back()
	elif index > 0 and index < _keys.size():
		members[index] = true
	return index


func contains(clip: Clip, index: int) -> bool:
	return members.size() > 1 and members.has(index) and current(clip)


func _frame_ms(frame: int) -> int:
	return roundi(float(frame) * 1000.0 / FPS)


# Intersect the legal shift of every selected run before snapping just
# the dragged anchor. Interior neighbors travel together, not in sequence.
func delta_ms(clip: Clip, anchor: int, point: float, end: float, fine: bool) -> int:
	if not _canonical or not contains(clip, anchor) or not is_finite(point) or not is_finite(end): return 0
	var limit := roundi(minf(Clip.MAX_SECONDS, end) * 1000.0)
	var lower := -limit
	var upper := limit
	for index: int in members:
		var tick := _ticks[index]
		if not members.has(index - 1): lower = maxi(lower, _ticks[index - 1] + 1 - tick)
		if index + 1 == _ticks.size():
			if not clip.events.is_empty():
				lower = maxi(lower, ceili(clip.events.back().time * 1000.0 - .00001) - tick)
		elif not members.has(index + 1):
			upper = mini(upper, _ticks[index + 1] - 1 - tick)
		upper = mini(upper, limit - tick)
	if lower > 0 or upper < 0: return 0
	var origin := _ticks[anchor]
	var requested := roundi(point * 1000.0)
	lower += origin
	upper += origin
	var at := clampi(requested, lower, upper)
	if not fine:
		var frame := roundi(float(at) * FPS / 1000.0)
		at = _frame_ms(frame)
		if at < lower: at = _frame_ms(frame + 1)
		elif at > upper: at = _frame_ms(frame - 1)
	if at < lower or at > upper or signi(at - origin) != signi(requested - origin): return 0
	return at - origin


func commit(clip: Clip, anchor: int, point: float, end: float, fine: bool) -> bool:
	var shift := delta_ms(clip, anchor, point, end, fine)
	if shift == 0: return false
	# Validate the whole row before changing one timestamp. Never rewrite
	# curve metadata, clip markers or a non-millisecond imported sequence.
	var next := _ticks.duplicate()
	for index: int in members: next[index] += shift
	for i in range(1, next.size()):
		if next[i] <= next[i - 1]: return false
	var before: Dictionary = clip.checkpoint(clip.keys[anchor].time)
	for index: int in members: clip.keys[index].time = float(next[index]) / 1000.0
	_ticks = next
	clip.record(before, "Move %d pose keys" % members.size())
	return true