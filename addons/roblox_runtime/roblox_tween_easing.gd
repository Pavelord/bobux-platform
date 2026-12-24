extends RefCounted

enum Style { LINEAR, SINE, BACK, QUAD, QUART, QUINT, BOUNCE, ELASTIC, EXPONENTIAL, CIRCULAR, CUBIC }
enum Direction { IN, OUT, IN_OUT }


static func sample(alpha: float, style: int, direction: int) -> float:
	var u := clampf(alpha, 0.0, 1.0)
	if u == 0.0 or u == 1.0 or style == Style.LINEAR:
		return u
	match direction:
		Direction.OUT:
			return 1.0 - _ease_in(1.0 - u, style)
		Direction.IN_OUT:
			if u < 0.5: return _ease_in(2.0 * u, style) * 0.5
			return 1.0 - _ease_in(2.0 - 2.0 * u, style) * 0.5
		_:
			return _ease_in(u, style)


static func _ease_in(u: float, style: int) -> float:
	match style:
		Style.SINE: return 1.0 - cos(u * PI * 0.5)
		Style.BACK: return u * u * (2.70158 * u - 1.70158)
		Style.QUAD: return u * u
		Style.QUART: return pow(u, 4.0)
		Style.QUINT: return pow(u, 5.0)
		Style.BOUNCE: return 1.0 - _bounce_out(1.0 - u)
		Style.ELASTIC: return sin(13.0 * PI * 0.5 * u) * pow(2.0, 10.0 * (u - 1.0))
		Style.EXPONENTIAL: return pow(2.0, 10.0 * (u - 1.0))
		Style.CIRCULAR: return 1.0 - sqrt(1.0 - u * u)
		Style.CUBIC: return u * u * u
	return u


static func _bounce_out(u: float) -> float:
	if u < 1.0 / 2.75:
		return 7.5625 * u * u
	if u < 2.0 / 2.75:
		u -= 1.5 / 2.75
		return 7.5625 * u * u + 0.75
	if u < 2.5 / 2.75:
		u -= 2.25 / 2.75
		return 7.5625 * u * u + 0.9375
	u -= 2.625 / 2.75
	return 7.5625 * u * u + 0.984375
