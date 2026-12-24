shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform vec4 water_color : source_color = vec4(0.73, 0.90, 0.98, 0.32);
uniform float flow_phase = 0.0;
uniform float flow_front = 0.0;
uniform float enabled_amount = 1.0;
uniform float channel_radius = 0.002;
uniform float water_roughness = 0.08;

void vertex() {
	// A travelling bulge changes the actual tube volume, not just a white decal.
	float ripple = 0.045 * sin(UV.y * 28.0 - flow_phase * 6.283185);
	float bead = pow(max(0.0, cos((UV.y - fract(flow_phase)) * 6.283185)), 12.0);
	VERTEX += NORMAL * channel_radius * (ripple + bead * 0.13);
}

void fragment() {
	float visible_front = 1.0 - smoothstep(flow_front - 0.025, flow_front + 0.025, UV.y);
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 3.0);
	float glint = pow(max(0.0, sin(UV.y * 39.0 - flow_phase * 6.283185)), 18.0) * fresnel;
	ALBEDO = mix(water_color.rgb, vec3(0.92, 0.98, 1.0), fresnel * 0.38);
	METALLIC = 0.0;
	ROUGHNESS = water_roughness;
	SPECULAR = 0.88;
	// Narrow moving edge glints keep two clear streams readable on pale skin.
	// The transparent middle stays blue-clear instead of becoming a white stripe.
	EMISSION = vec3(0.80, 0.94, 1.0) * glint * 0.06;
	ALPHA = (water_color.a * (0.72 + fresnel * 0.28) + 0.25 * fresnel + glint * 0.10) * visible_front * enabled_amount;
}
