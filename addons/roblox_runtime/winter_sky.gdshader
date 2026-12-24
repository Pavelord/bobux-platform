shader_type sky;

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	float azimuth = atan(d.x, -d.z);
	float sunset = pow(max(0.0, cos(azimuth + 0.92)), 4.0);
	vec3 horizon = mix(vec3(0.13, 0.21, 0.43), vec3(0.58, 0.26, 0.47), sunset);
	vec3 color = mix(horizon, vec3(0.015, 0.028, 0.114), smoothstep(-0.10, 0.73, y));
	color = mix(color, vec3(0.14, 0.21, 0.33), smoothstep(0.0, 0.43, -y));
	color += vec3(0.19, 0.075, 0.031) * exp(-abs(y - 0.025) * 19.0) * sunset;
	float veil_height = y + 0.032 * sin(4.0 * azimuth + 0.7) + 0.011 * cos(9.0 * azimuth);
	vec2 strands = (vec2(veil_height) - vec2(0.126, 0.162)) * vec2(81.0, 115.0);
	float cirrus = exp(-strands.x * strands.x) + 0.46 * exp(-strands.y * strands.y);
	color += vec3(0.072, 0.039, 0.063) * cirrus * (0.28 + 0.72 * sunset);

	vec3 moon = normalize(vec3(0.31, 0.33, -0.88));
	float distance_to_moon = length(d - moon);
	float edge_width = max(0.0015, fwidth(distance_to_moon));
	float moon_disk = 1.0 - smoothstep(0.043 - edge_width, 0.043 + edge_width, distance_to_moon);
	color += vec3(0.32, 0.48, 0.67) * exp(-distance_to_moon * 18.0) * 0.23;
	color += moon_disk * mix(vec3(0.59, 0.75, 0.92), vec3(0.94, 0.92, 0.83), smoothstep(-0.024, 0.02, y - moon.y));

	vec2 stars = vec2(azimuth * 129.0, y * 161.0);
	float footprint = clamp(max(fwidth(stars.x), fwidth(stars.y)), 0.05, 0.34);
	float star = 1.0 - smoothstep(0.04, 0.16 + footprint * 0.42, length(fract(stars) - vec2(0.44, 0.55)));
	float brightness = smoothstep(0.943, 0.997, hash(floor(stars)));
	color += star * brightness * smoothstep(0.08, 0.43, y) * vec3(0.55, 0.68, 0.87);

	float wave = 0.20 + 0.09 * sin(azimuth * 2.0) + 0.029 * cos(azimuth * 4.8);
	float margin = (y - wave) * 22.0;
	float arc = pow(max(0.0, cos(azimuth + 0.48)), 4.0);
	float threads = 0.47 + 0.19 * sin(azimuth * 91.0 + sin(azimuth * 20.0) * 3.1) + 0.14 * cos(azimuth * 46.0);
	color += vec3(0.095, 0.49, 0.37) * exp(-margin * margin) * threads * arc;
	float upper = margin - 1.28;
	color += vec3(0.13, 0.075, 0.22) * exp(-upper * upper) * arc * 0.53;
	// Folded curtains around the whole horizon. Integer harmonics join at ±pi.
	for (int layer = 0; layer < 2; layer++) {
		float offset = float(layer);
		float a = azimuth + offset * 1.8 + TIME * 0.018;
		float arc_y = 0.31 + 0.13 * sin(3.0*a) + 0.048 * cos(7.0*a - TIME * 0.12) + 0.018 * sin(15.0*a);
		float h = y - arc_y - offset * 0.09;
		float u = a + 0.085*sin(6.0*a + TIME*0.15) + 0.014*sin(23.0*a);
		float threads2 = 0.58 + 0.16*cos(u*84.0) + 0.11*cos(u*176.0 + TIME*0.46) + 0.06*sin(u*350.0);
		float curtain = smoothstep(-0.027,0.024,h) * exp(-max(h,0.0)*9.0) + 0.16*exp(-abs(h)*53.0);
		vec3 hue = mix(vec3(0.03,0.92,0.69),vec3(0.49,0.23,0.92),smoothstep(0.01,0.24,h+offset*0.10));
		color += hue * curtain * threads2 * (0.57+0.27*cos(2.0*a)) * (1.0-offset*0.43);
	}
	COLOR = color;
}
