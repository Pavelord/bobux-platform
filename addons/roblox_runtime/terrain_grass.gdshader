shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform float grass_length : hint_range(0.1, 1.0) = 0.7;
uniform float reach = 45.0;
uniform vec3 blade_tint = vec3(-1.0);
varying float variation;

// One position for each clump; neighbouring clumps respond to the same
// travelling gust. No per-frame scripts, readbacks or per-blade nodes.
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 flow = vec2(0.89, 0.456);
	float phase = dot(root.xz,flow);
	float gust = sin(TIME * 1.39 + phase * 0.58) + 0.43*sin(TIME * 2.53 + root.z * 1.28 - root.x * 0.74);
	float fade = 1.0 - smoothstep(reach * 0.62, reach, distance(root, CAMERA_POSITION_WORLD));
	float bend = UV.y * UV.y * (0.08 + 0.13 * gust) * grass_length;
	vec3 gust_local = vec3(dot(MODEL_MATRIX[0].xz, flow), 0.0, dot(MODEL_MATRIX[2].xz,flow));
	VERTEX.xz += normalize(gust_local + vec3(0.00001)).xz * bend;
	VERTEX.y *= grass_length;
	VERTEX *= fade;
	variation = 0.88 + 0.10*sin(phase * 0.49) + 0.09*sin(root.x * 2.4 - root.z * 1.68);
}

void fragment() {
	vec3 shade = mix(vec3(0.16,0.29,0.088),vec3(0.57,0.73,0.32),UV.y);
	if (blade_tint.r >= 0.0) shade = mix(blade_tint * 0.48, blade_tint * 1.06 + vec3(0.06), UV.y);
	shade = shade * variation * (0.87 + 0.25*UV.x);
	ALBEDO = OUTPUT_IS_SRGB ? shade : pow(shade,vec3(2.2));
	// Same soft upper lighting on both sides of a thin grass blade.
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0,1.0,0.0);
	NORMAL = normalize(mix(NORMAL,up,0.78));
	ROUGHNESS = 0.97;
}
