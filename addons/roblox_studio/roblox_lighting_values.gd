@tool
extends RefCounted

## Shared by the inspector and the preview. Unknown imported keys are retained,
## never interpreted as engine resource names or arbitrary property setters.
const NUMBER_LIMITS := {
	"Brightness": [0.0, 10.0, 0.01],
	"ExposureCompensation": [-5.0, 5.0, 0.01],
	"GeographicLatitude": [-90.0, 90.0, 0.1],
	"ClockTime": [0.0, 24.0, 0.0001],
	"FogStart": [0.0, 1000000.0, 0.1],
	"FogEnd": [0.0, 1000000.0, 0.1],
}
const COLORS := ["Ambient", "OutdoorAmbient", "ColorShift_Top", "FogColor"]


static func clock_text(hours: float) -> String:
	var total := roundi(fposmod(hours, 24.0) * 3600.0) % 86400
	return "%02d:%02d:%02d" % [floori(total / 3600.0), floori(total / 60.0) % 60, total % 60]


## Reject incomplete or malformed edits rather than silently resetting to noon.
static func parse_clock(value: String) -> float:
	var fields := value.strip_edges().split(":")
	if fields.size() != 2 and fields.size() != 3:
		return -1.0
	for field in fields:
		if field.is_empty() or field.length() > 2:
			return -1.0
		for i in field.length():
			if field.unicode_at(i) < 48 or field.unicode_at(i) > 57:
				return -1.0
	var hh := int(fields[0])
	var mm := int(fields[1])
	var ss := int(fields[2]) if fields.size() == 3 else 0
	if hh > 24 or mm > 59 or ss > 59 or (hh == 24 and (mm != 0 or ss != 0)):
		return -1.0
	return (hh % 24) + mm / 60.0 + ss / 3600.0


static func number(value: Variant, fallback: float) -> float:
	if value is float or value is int or (value is String and value.is_valid_float()):
		var scalar := float(value)
		if is_finite(scalar):
			return scalar
	return fallback


static func color(value: Variant, fallback: Color) -> Color:
	if value is Color:
		if is_finite(value.r) and is_finite(value.g) and is_finite(value.b):
			return Color(clampf(value.r, 0, 1), clampf(value.g, 0, 1), clampf(value.b, 0, 1))
		return fallback
	if value is Dictionary:
		value = [value.get("R", value.get("r")), value.get("G", value.get("g")), value.get("B", value.get("b"))]
	if value is Array and value.size() >= 3:
		var r := number(value[0], NAN)
		var g := number(value[1], NAN)
		var b := number(value[2], NAN)
		if is_finite(r) and is_finite(g) and is_finite(b):
			var scale := 255.0 if maxf(maxf(r, g), b) > 1.0 else 1.0
			return Color(clampf(r / scale, 0, 1), clampf(g / scale, 0, 1), clampf(b / scale, 0, 1))
	return fallback


static func rgb(value: Color) -> Array:
	return [value.r, value.g, value.b]



static func clock_hours(props: Dictionary, fallback: float = 14.0) -> float:
	var clock := number(props.get("ClockTime"), NAN)
	if is_finite(clock):
		return fposmod(clock, 24.0)
	var parsed := parse_clock(str(props.get("TimeOfDay", "")))
	return parsed if parsed >= 0.0 else fallback


## A successful edit updates only its owned values. Caller decides whether to
## commit an undo point by comparing the result to the original dictionary.
static func edit(props: Dictionary, key: String, value: Variant) -> Dictionary:
	var next := props.duplicate(true)
	if key == "ClockTime" or key == "TimeOfDay":
		var hour := parse_clock(str(value)) if key == "TimeOfDay" else number(value, NAN)
		if not is_finite(hour) or (key == "TimeOfDay" and hour < 0.0):
			return next
		next["ClockTime"] = fposmod(hour, 24.0)
		next["TimeOfDay"] = clock_text(next["ClockTime"])
	elif NUMBER_LIMITS.has(key):
		var num := number(value, NAN)
		if is_finite(num):
			var limits: Array = NUMBER_LIMITS[key]
			next[key] = clampf(num, limits[0], limits[1])
	elif key in COLORS and value is Color:
		var parsed := color(value, Color.TRANSPARENT)
		if parsed.a > 0.0:
			next[key] = rgb(parsed)
	elif key == "GlobalShadows" and value is bool:
		next[key] = value
	return next
