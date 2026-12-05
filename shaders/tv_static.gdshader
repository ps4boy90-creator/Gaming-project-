shader_type spatial;
render_mode unshaded;
// CRT screen: a soft, wandering "picture" glow mixed with snow. `snow` rises as the
// Mothman nears (driven by the same proximity value as the handheld radio).

uniform float on : hint_range(0.0, 1.0) = 1.0;
uniform float snow : hint_range(0.0, 1.0) = 0.25;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	float t = floor(TIME * 24.0);
	float n = hash(floor(uv * vec2(160.0, 120.0)) + t * 17.0);
	float pic = 0.45 + 0.25 * sin(uv.y * 9.0 + TIME * 0.7) * sin(uv.x * 5.0 - TIME * 0.4)
		+ 0.18 * sin(TIME * 2.3) * sin(TIME * 0.61);
	float v = mix(pic, n, snow);
	float roll = smoothstep(0.06, 0.0, abs(uv.y - fract(TIME * 0.13))) * 0.25;
	float scan = 0.85 + 0.15 * sin(uv.y * 240.0 * 3.14159);
	float vig = smoothstep(0.78, 0.25, length(uv - 0.5));
	vec3 col = vec3(0.55, 0.68, 1.0) * (v + roll) * scan * (0.35 + 0.65 * vig);
	ALBEDO = col * on * 1.5;
}
