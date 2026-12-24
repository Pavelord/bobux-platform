shader_type spatial;
render_mode cull_disabled, depth_draw_never;

uniform vec4 water_color : source_color = vec4(0.125, 0.545, 0.596, 1.0);
uniform float transparency : hint_range(0.0, 1.0) = 0.38;
uniform float reflectance : hint_range(0.0, 1.0) = 0.4;
uniform float wave_height : hint_range(0.0, 0.5) = 0.075;
uniform float wave_speed : hint_range(0.0, 10.0) = 1.0;

varying vec2 pond;
varying float upper;
varying float eye_above;

void vertex() {
	pond = VERTEX.xz;
	upper = max(0.0, NORMAL.y);
	float t = TIME * wave_speed * step(0.00001,wave_height);
	float ripple = sin(dot(pond, vec2(0.51, 0.78)) + t * 1.36)
		+ 0.64 * sin(dot(pond, vec2(-0.72, 0.27)) + t * 0.91);
	// Shore vertices have zero weight. Adjacent chunks share the same wave.
	VERTEX.y += wave_height * 0.56 * COLOR.a * ripple;
	eye_above = CAMERA_POSITION_WORLD.y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

// Continuous, tile-free directions. Current, wind and smaller cross-ripples
// travel independently; no screen textures or extra ping-pong render targets.
vec2 wind_seed(vec2 cell) {
	vec3 v = fract(cell.xyx * vec3(0.1071,0.1239,0.0913));
	v += dot(v, v.yzx + 25.41);
	return 2.0 * fract((v.xx + v.yz) * v.zy) - 1.0;
}

vec2 swell(vec2 p) {
	vec2 cell = floor(p);
	vec2 w = fract(p);
	w = w*w*(3.0 - 2.0*w);
	return mix(mix(wind_seed(cell), wind_seed(cell + vec2(1,0)), w.x),
		mix(wind_seed(cell + vec2(0,1)), wind_seed(cell + vec2(1,1)), w.x), w.y);
}

void fragment() {
	float t = TIME * wave_speed * step(0.00001,wave_height);
	float depth = COLOR.r;
	float shore = COLOR.g;
	float dist = length(fwidth(pond));
	vec2 uv = vec2(dot(pond,vec2(0.86,0.51)),dot(pond,vec2(-0.51,0.86)));
	vec2 drift = swell(uv * vec2(0.115,0.197) + vec2(0.087,-0.11)*t);
	vec2 wind = swell(uv * vec2(0.69,1.23) + 0.87*drift + vec2(0.19,-0.53)*t);
	vec2 across = vec2(0.798*uv.x - 0.603*uv.y,0.603*uv.x + 0.798*uv.y);
	vec2 small = swell(across * vec2(1.85,3.75) + wind*0.39 + vec2(0.76,0.52)*t);
	float detail = 1.0 - smoothstep(0.045,0.18,dist);
	vec2 r = 0.48*drift + 0.9*wind + small*0.93*detail;
	r *= upper * (1.0 - smoothstep(0.20,0.78,dist)) * min(wave_height * 1.16, 0.20);
	// A reflected Studio camera flips raster winding. With cull_disabled,
	// the renderer also flips the normal on those apparent back faces.
	// Undo both together without changing a right-handed Play view.
	bool mirrored = determinant(mat3(VIEW_MATRIX)) < 0.0;
	vec3 outward = mirrored ? -NORMAL : NORMAL;
	vec3 n = normalize(outward + mat3(VIEW_MATRIX) * vec3(r.x, 0.0, r.y));
	NORMAL = n;
	float grazing = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), 3.0);
	vec3 sky = OUTPUT_IS_SRGB ? vec3(0.56,0.72,0.84) : vec3(0.27,0.48,0.68);
	vec3 tint = water_color.rgb * mix(0.75,0.41,depth);
	tint += vec3(0.080,0.064,0.016) * (1.0 - depth);
	float foam_pattern = shore + 0.24*wind.x + 0.15*small.y*detail;
	float foam = shore * smoothstep(0.32,0.99,foam_pattern) * upper;
	vec3 light = mix(tint, sky, min(0.92,grazing * reflectance * 1.7 + foam * 0.31));
	ALBEDO = light * (0.76 + 0.24 * upper);
	ROUGHNESS = 0.22 + 0.13 * (1.0 - reflectance) + 0.15 * (1.0 - detail);
	SPECULAR = 0.82 * reflectance;
	// A translucent pool has no opaque floor at its outer cut faces. From
	// above, never composite its far wall or underside over its top. Keep
	// the underside visible for cameras swimming below the surface.
	float alpha = 1.0 - transparency;
	if (FRONT_FACING == mirrored && eye_above > 0.0) discard;
	ALPHA = clamp(alpha + alpha * transparency * (1.28 * depth - 0.67 + grazing * reflectance), 0.0, 1.0);
}
