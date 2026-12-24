extends RefCounted
## Source Lighting mapping shared by both importers and snapshot fallback.
## This is a measured-work-in-progress renderer bridge, not full light parity.
static func sun_energy(brightness: float) -> float:
	# Measured on classic Plastic/Studs at Brightness0/1.5/3.133/6.
	# Brightness controls direct light; zero must not retain an invented sun.
	return clampf(brightness*0.45,0.0,8.0)
static func hour_from_time_of_day(value: String) -> float:
	var pieces:=value.split(":")
	if pieces.is_empty() or not pieces[0].is_valid_float(): return 14.0
	var hour:=float(pieces[0])
	if pieces.size()>1: hour+=float(pieces[1])/60.0
	if pieces.size()>2: hour+=float(pieces[2])/3600.0
	return clampf(hour,0.0,24.0)
static func apply_environment(env: Environment, props: Dictionary) -> void:
	# Ambient Color is independent of direct solar Brightness.
	env.ambient_light_energy=1.0
	env.ambient_light_sky_contribution=clampf(float(props.get("EnvironmentDiffuseScale",0.0)),0.0,1.0)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED if float(props.get("EnvironmentSpecularScale",0.0))<=0.0 else Environment.REFLECTION_SOURCE_SKY
static func sun_color() -> Color:
	# Do not inject a yellow cast absent from the source Lighting.
	return Color.WHITE
static func sun_direction(hour: float, latitude: float) -> Vector3:
	# Native 0.746 GetSunDirection: the day rotates in XY, while latitude
	# changes the solar circle's constant Z offset (23.5 degree obliquity).
	var phase:=deg_to_rad(fposmod(hour,24.0)*15.0-90.0)
	var tilt:=deg_to_rad(latitude-23.5)
	return Vector3(cos(phase)*cos(tilt),sin(phase)*cos(tilt),sin(tilt))
static func apply_sun_direction(sun: DirectionalLight3D, hour: float, latitude: float) -> void:
	var source:=sun_direction(hour,latitude)
	var godot_source:=Vector3(source.x,source.y,-source.z)
	var up:=Vector3.FORWARD if absf(godot_source.dot(Vector3.UP))>.999 else Vector3.UP
	sun.basis=Basis.looking_at(-godot_source,up)
static func ambient_color(ambient: Color, outdoor: Color) -> Color:
	# Preserve neutral source greys. The previous extra blue tint changed every
	# imported object's hue even when both source ambient colors were neutral.
	return ambient.lerp(outdoor,0.42)
