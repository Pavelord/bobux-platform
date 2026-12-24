@tool
extends RefCounted
## ColorGradingEffect is a tone curve, not another Brightness slider.
## Default leaves the current document's original profile alone. Retro is
## a Bobux approximation: non-linear highlight rolloff with gentler contrast
## and chroma. Never multiply the effect again when the tree is rebuilt.
## https://create.roblox.com/docs/environment/post-processing-effects#color-grading

const SOURCE := "bobux_grade_source_v1"


static func preset(raw: Variant) -> int:
	if raw is float or raw is int: return 1 if raw == 1 else 0
	if raw is String or raw is StringName: return 1 if str(raw) in ["Retro", "Enum.TonemapperPreset.Retro"] else 0
	return 0


static func active(service: Node) -> bool:
	# There is a single world curve. Multiple enabled Retro layers coalesce.
	for child in service.get_children():
		if child.is_queued_for_deletion() or child.get_meta("roblox_class", "") != "ColorGradingEffect": continue
		var props: Variant = child.get_meta("roblox_properties", {})
		if props is Dictionary and props.get("Enabled", true) and preset(props.get("TonemapperPreset")) == 1: return true
	return false


static func _valid(source: Variant) -> bool:
	if not source is Dictionary or not source.get("enabled") is bool: return false
	for key in ["mode", "white", "contrast", "sat"]:
		var n: Variant = source.get(key)
		if not (n is int or n is float) or not is_finite(float(n)) or n < 0.0: return false
	return source.mode == floorf(source.mode) and source.mode <= Environment.TONE_MAPPER_AGX \
		and source.white > 0.0 and source.white <= 65536.0 and source.contrast <= 8.0 and source.sat <= 8.0


static func restore(env: Environment, settings: Dictionary) -> void:
	if env == null or not _valid(settings.get(SOURCE)): return
	var source: Dictionary = settings[SOURCE]
	env.set("tonemap_mode", int(source.mode))
	env.tonemap_white = source.white
	env.adjustment_enabled = source.enabled
	env.adjustment_contrast = source.contrast
	env.adjustment_saturation = source.sat
	settings.erase(SOURCE)


static func refresh(service: Node, env: Environment, settings: Dictionary) -> void:
	if env == null: return
	if not active(service):
		restore(env, settings)
		return
	if not settings.has(SOURCE):
		settings[SOURCE] = {"mode": int(env.tonemap_mode), "white": env.tonemap_white,
				"enabled": env.adjustment_enabled, "contrast": env.adjustment_contrast, "sat": env.adjustment_saturation}
	if not _valid(settings[SOURCE]): return
	var source: Dictionary = settings[SOURCE]
	env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	# With white = 1.0 this mapper collapses to the linear curve.
	env.tonemap_white = 2.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 0.88 * (float(source.contrast) if source.enabled else 1.0)
	env.adjustment_saturation = 0.8 * (float(source.sat) if source.enabled else 1.0)
