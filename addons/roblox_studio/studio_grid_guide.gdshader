shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float spacing = 0.5;
uniform vec3 minor_color : source_color = vec3(0.38, 0.44, 0.53);
uniform vec3 major_color : source_color = vec3(0.25, 0.31, 0.40);
varying vec2 plane_coords;

void vertex() {
	plane_coords = VERTEX.xz;
}

float line_coverage(vec2 cells, vec2 pixel) {
	vec2 distance_px = abs(fract(cells + 0.5) - 0.5) / pixel;
	float coverage = 1.0 - smoothstep(0.0, 1.1, min(distance_px.x, distance_px.y));
	// Fade before several lines compete for the same pixel at the horizon.
	return coverage * (1.0 - smoothstep(0.10, 0.32, max(pixel.x, pixel.y)));
}

void fragment() {
	vec2 cells = plane_coords / spacing;
	vec2 pixel = max(fwidth(cells), vec2(0.000001));
	float minor = line_coverage(cells, pixel);
	float major = line_coverage(cells / 5.0, pixel / 5.0);
	vec2 edge = abs(UV - 0.5);
	float fade = 1.0 - smoothstep(0.46, 0.5, max(edge.x, edge.y));
	ALBEDO = mix(minor_color, major_color, major);
	ALPHA = max(0.42 * minor, 0.72 * major) * fade;
}
