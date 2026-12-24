extends RefCounted
## Absolute R6 body bounds in studs, not a world-scale or animation multiplier.
## No key = Player Choice. Local limits bound collision sizes on untrusted maps.
const KEY := "avatar_height_studs"
const MIN_HEIGHT := 3.0
const MAX_HEIGHT := 8.0
const PROFILE = preload("res://scripts/player/humanoid/humanoid_config.tres")


static func limits(settings: Dictionary) -> Vector2:
	var raw: Variant = settings.get(KEY)
	if not raw is Dictionary:
		return Vector2.ZERO
	var low: Variant = raw.get("min")
	var high: Variant = raw.get("max")
	if not (low is float or low is int) or not (high is float or high is int):
		return Vector2.ZERO
	if not is_finite(float(low)) or not is_finite(float(high)):
		return Vector2.ZERO
	if low < MIN_HEIGHT or high > MAX_HEIGHT or low > high:
		return Vector2.ZERO
	return Vector2(float(low), float(high))


static func rest_height() -> float:
	# Use the standing part contract instead of including hats, shoes,
	# animated limbs or the camera in the player's physical height.
	var head: Vector3 = PROFILE.value("R6.Head.RelativePosition")
	var head_size: Vector3 = PROFILE.value("R6.Head.Size")
	var foot: Vector3 = PROFILE.value("R6.Left Leg.RelativePosition")
	var foot_size: Vector3 = PROFILE.value("R6.Left Leg.Size")
	return (head.y + head_size.y * 0.5) - (foot.y - foot_size.y * 0.5)


static func target_height(bounds: Vector2) -> float:
	var natural := rest_height()
	return natural if bounds == Vector2.ZERO else clampf(natural, bounds.x, bounds.y)


static func factor(settings: Dictionary) -> float:
	var bounds := limits(settings)
	return 1.0 if bounds == Vector2.ZERO else target_height(bounds) / rest_height()
