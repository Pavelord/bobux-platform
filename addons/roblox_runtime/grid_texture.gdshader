shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float face_roughness = 1.0;

void fragment() {
	vec2 tile = UV * uv1_scale.xy + uv1_offset.xy;
	// Measure the continuous coordinates before wrapping. At grazing angles a
	// pixel may span several of the eight fine lines inside a single repeat.
	vec2 pixel = fwidth(tile);
	float footprint = max(pixel.x, pixel.y);
	float size_px = float(textureSize(albedo_texture, 0).x);
	float lod = log2(max(1.0, footprint * size_px));
	vec4 sample_color = textureLod(albedo_texture, tile, lod);
	// The checker itself is undersampled below ~4 px/repeat. Converge smoothly
	// to the actual last mip instead of losing the plate's average shade.
	vec4 mean_color = textureLod(albedo_texture, vec2(0.5), log2(size_px));
	sample_color = mix(sample_color, mean_color, smoothstep(0.125, 0.30, footprint));
	ALBEDO = sample_color.rgb * albedo_color.rgb;
	ALPHA = sample_color.a * albedo_color.a;
	ROUGHNESS = face_roughness;

	// At long range the face and its parent can quantize to adjacent reversed-Z
	// samples in GL. Bias just the checker test, never the Part or depth buffer.
	DEPTH = min(1.0, FRAGCOORD.z + (-CLIP_SPACE_FAR) * (4.0 / 16777216.0));
}
