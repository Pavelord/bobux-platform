shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float phase = 0.0;

void fragment() {
	float y = 1.0 - UV.y;
	float time = TIME * 4.1 + phase;
	float reach = 0.87 + 0.05 * sin(time) + 0.03 * sin(time * 1.91);
	float height = clamp(y / reach, 0.0, 1.0);
	float sway = (sin(time + y * 8.0) * 0.15 + sin(time * 0.71) * 0.13) * height;
	float width = 0.82 * pow(1.0 - height, 0.71) * smoothstep(-0.09, 0.14, y);
	float x = abs(UV.x * 2.0 - 1.0 - sway);
	float outer = 1.0 - smoothstep(width * 0.67, width + 0.027, x);
	float core = (1.0 - smoothstep(0.06, 0.52, x + height * 0.30)) * (1.0 - height);
	ALBEDO = mix(vec3(1.0, 0.32, 0.10), vec3(1.0, 0.89, 0.51), core);
	ALPHA = outer * smoothstep(0.015, 0.12, y) * (1.0 - smoothstep(reach - 0.09, reach + 0.015, y));
}
