shader_type sky;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	vec3 direction = EYEDIR;
	float azimuth = atan(direction.x, -direction.z);
	float elevation = direction.y;
	float twilight = pow(max(0.0, dot(normalize(vec2(direction.x, -direction.z) + vec2(0.00001)), vec2(-0.72, 0.69))), 3.0);
	vec3 horizon = mix(vec3(0.26, 0.36, 0.51), vec3(0.59, 0.40, 0.48), twilight);
	vec3 zenith = vec3(0.055, 0.085, 0.19);
	vec3 color = mix(horizon, zenith, smoothstep(-0.1, 0.66, elevation));
	color = mix(color, vec3(0.15, 0.22, 0.35), smoothstep(0.015, 0.38, -elevation));

	vec3 moon = normalize(vec3(0.31, 0.33, -0.88));
	float lunar_distance = length(direction - moon);
	color += vec3(0.26, 0.45, 0.68) * 0.21 * exp(-lunar_distance * 13.0);
	float moon_edge = max(0.0017, fwidth(lunar_distance));
	float disk = 1.0 - smoothstep(0.031 - moon_edge, 0.031 + moon_edge, lunar_distance);
	color += disk * mix(vec3(0.59, 0.73, 0.86), vec3(0.89, 0.91, 0.88), smoothstep(-0.02, 0.01, direction.y - moon.y));

	vec2 stars = vec2(azimuth * 111.0, elevation * 153.0);
	vec2 cell = floor(stars);
	float star_footprint = clamp(max(fwidth(stars.x), fwidth(stars.y)), 0.04, 0.32);
	float star = (1.0 - smoothstep(0.04, 0.19 + 0.48 * star_footprint, length(fract(stars) - vec2(0.45, 0.55)))) * smoothstep(0.944, 0.999, hash(cell));
	color += vec3(0.49, 0.65, 0.86) * star * smoothstep(0.06, 0.35, elevation);

	float wave = 0.34 + 0.11 * sin(azimuth * 1.9) + 0.032 * cos(azimuth * 4.1);
	float fold = (elevation - wave) * 18.0;
	float curtain = exp(-fold * fold);
	float rays = 0.48 + 0.21 * sin(azimuth * 67.0 + sin(azimuth * 21.0) * 3.2) + 0.14 * cos(azimuth * 37.0);
	float arc = pow(max(0.0, dot(direction, normalize(vec3(-0.46, 0.20, -0.86)))) , 4.0);
	color += vec3(0.075, 0.34, 0.30) * curtain * rays * arc;
	float upper_fold = fold - 1.116;
	color += vec3(0.16, 0.14, 0.32) * exp(-upper_fold * upper_fold) * 0.43 * arc;
	COLOR = color;
}
