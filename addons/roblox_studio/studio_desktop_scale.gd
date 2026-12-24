extends Node
## A desktop editor gains working space on larger windows, unlike the game HUD.
## Only the editor scene owns this change. Preserve explicit project scaling,
## let narrow windows fit all controls, and return the original size on exit.
const MIN_LAYOUT := Vector2i(992, 610)

var window: Window
var original := Vector2i.ZERO
var applied := Vector2i.ZERO
var queued := false

func configure(studio: Control) -> void:
	var target := studio.get_window()
	if target == null or studio.get_parent() != target or target != studio.get_tree().root: return
	if target.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS: return
	if target.content_scale_size == Vector2i.ZERO: return
	window = target
	original = target.content_scale_size
	applied = original
	window.size_changed.connect(_schedule)
	window.dpi_changed.connect(_schedule)
	_fit()

static func logical_size(pixels: Vector2i, scale: float) -> Vector2i:
	var unit := clampf(scale, 1.0, 3.0)
	return Vector2i(maxi(roundi(pixels.x / unit), MIN_LAYOUT.x), maxi(roundi(pixels.y / unit), MIN_LAYOUT.y))

func _schedule() -> void:
	if queued: return
	queued = true
	_fit.call_deferred()

func _fit() -> void:
	queued = false
	if not is_inside_tree() or not is_instance_valid(window): return
	if window.size.x < 128 or window.size.y < 128 or window.content_scale_size != applied: return
	var scale := 1.0
	if DisplayServer.get_name() != "headless":
		var screen := window.current_screen
		if OS.has_feature("windows"):
			scale = DisplayServer.screen_get_dpi(screen) / 96.0
		else:
			scale = DisplayServer.screen_get_scale(screen)
	var next := logical_size(window.size, scale)
	if next == applied: return
	applied = next
	window.content_scale_size = next

func _exit_tree() -> void:
	if not is_instance_valid(window): return
	window.size_changed.disconnect(_schedule)
	window.dpi_changed.disconnect(_schedule)
	if window.content_scale_size == applied and applied != original:
		window.content_scale_size = original
	window = null
