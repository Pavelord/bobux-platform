extends RefCounted
## Per-checkpoint cooperative scheduling, diagnostics only for tests. Never put this object into map data,
## pass it to the writer thread or reuse it for another save.
const SETTING := "bobux/rbxl/recovery_test_mode"
const SLICE_US := 4000

var recording: bool
var metrics: Dictionary
var _start: int
var _previous: int
var _budget: int
var _loop_start: int
var _slice_start: int
var _paused: int
var _wait: int
var _max_slice: int
var _yields: int
var _count: int


static func test_mode() -> String:
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless":
		return ""
	var mode := str(ProjectSettings.get_setting(SETTING, ""))
	return mode if mode in ["baseline", "budget"] else ""


func _init(mode: String) -> void:
	_budget = SLICE_US if mode in ["budget", "interactive"] else 0
	recording = mode in ["baseline", "budget"]
	if not recording:
		return
	metrics = {"mode": mode, "budget_us": _budget, "observer_us": 0}
	_start = Time.get_ticks_usec()
	_previous = _start


func mark(stage: String) -> void:
	if not recording:
		return
	var now := Time.get_ticks_usec()
	metrics[stage] = now - _previous
	_previous = now


func begin_loop(count: int) -> void:
	if not recording:
		_slice_start = Time.get_ticks_usec()
		return
	_count = count
	_wait = 0
	_max_slice = 0
	_yields = 0
	_loop_start = Time.get_ticks_usec()
	_slice_start = _loop_start


func should_pause(index: int, step: int) -> bool:
	if _budget == 0 and (index == 0 or index % step != 0):
		return false
	var now := Time.get_ticks_usec()
	if _budget > 0 and now - _slice_start < _budget:
		return false
	if not recording:
		return true
	_max_slice = maxi(_max_slice, now - _slice_start)
	_paused = now
	return true


func resumed() -> void:
	_slice_start = Time.get_ticks_usec()
	if not recording:
		return
	_wait += _slice_start - _paused
	_yields += 1


func end_loop(stage: String) -> void:
	if not recording:
		return
	var now := Time.get_ticks_usec()
	var wall := now - _loop_start
	metrics[stage] = {"count": _count, "yields": _yields, "wall_us": wall,
		"await_us": _wait, "active_us": wall - _wait,
		"max_active_slice_us": maxi(_max_slice, now - _slice_start)}
	_previous = now


func finish() -> Dictionary:
	mark("metadata_us")
	metrics["total_capture_us"] = _previous - _start
	return metrics
