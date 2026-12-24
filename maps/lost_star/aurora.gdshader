shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.33;

void fragment() {
	float x = UV.x;
	float y = 1.0 - UV.y;
	float fold = 0.30 + 0.18 * sin(x * 8.7 + TIME * 0.22) + 0.062 * sin(x * 19.1 - TIME * 0.38);
	float above = y - fold;
	float edge = exp(-abs(above) * 15.5);
	float veil = exp(-max(0.0, above) * 5.1) * smoothstep(-0.027, 0.21, above);
	float strands = 0.43 + 0.29 * sin(x * 212.0 + TIME * 1.3) + 0.15 * sin(x * 349.0 - TIME);
	float ends = smoothstep(0.02, 0.22, x) * (1.0 - smoothstep(0.75, 0.99, x));
	ALBEDO = mix(vec3(0.20, 0.90, 0.78), vec3(0.58, 0.30, 0.85), smoothstep(0.1, 0.6, above));
	ALPHA = strength * strands * (0.41 * veil + 0.35 * edge) * ends * (1.0 - smoothstep(0.72, 1.0, y));
}
