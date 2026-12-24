shader_type sky;
uniform sampler2D front : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D back : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D left : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D right : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D up : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D down : source_color, filter_linear_mipmap, repeat_disable;
// The world bridge reflects Roblox Z. Sample the source cube in Roblox axes.
uniform vec3 axis_sign = vec3(1.0, 1.0, -1.0);
void sky() {
	vec3 d = normalize(EYEDIR) * axis_sign;
	vec3 a = abs(d);
	vec2 uv;
	if (a.x >= a.y && a.x >= a.z) {
		uv = vec2(0.5 + (d.x > 0.0 ? d.z : -d.z)/(2.0*a.x), 0.5-d.y/(2.0*a.x));
		COLOR = d.x > 0.0 ? texture(left,uv).rgb : texture(right,uv).rgb;
	} else if (a.y >= a.z) {
		uv = vec2(0.5-d.z/(2.0*a.y),0.5+(d.y > 0.0 ? -d.x : d.x)/(2.0*a.y));
		COLOR = d.y > 0.0 ? texture(up,uv).rgb : texture(down,uv).rgb;
	} else {
		uv = vec2(0.5+(d.z > 0.0 ? -d.x : d.x)/(2.0*a.z),0.5-d.y/(2.0*a.z));
		COLOR = d.z > 0.0 ? texture(back,uv).rgb : texture(front,uv).rgb;
	}
}
