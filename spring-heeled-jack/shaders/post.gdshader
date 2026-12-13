shader_type canvas_item;

// Full-screen pass over the 480x270 game image, drawn nearest-neighbour.
// Order: tape wobble and colour bleed, grade, grain, ordered dither, scanlines, vignette.

uniform vec2 game_res = vec2(480.0, 270.0);
uniform float color_levels = 20.0;
uniform float dither_strength = 1.0;
uniform float grain = 0.07;
uniform float chroma_bleed = 0.9;
uniform float tape_wobble = 0.35;
uniform float tape_noise = 0.5;
uniform float scanlines = 0.10;
uniform float vignette = 0.42;
uniform float desaturate = 0.18;
uniform float black_crush = 0.02;
uniform float fade = 1.0;
uniform float tunnel = 0.0;
uniform vec3 grade_shadow : source_color = vec3(0.060, 0.045, 0.035);
uniform vec3 grade_light : source_color = vec3(1.0, 0.94, 0.84);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

vec2 tap_uv(vec2 px) {
	return clamp((floor(px) + 0.5) / game_res, vec2(0.0), vec2(1.0));
}

void fragment() {
	vec2 px = floor(UV * game_res);
	float frame = floor(TIME * 18.0);

	// Tape: each scanline shifts a little, and a tracking band drifts down the picture.
	float line_n = hash(vec2(px.y, frame));
	float shift = (line_n - 0.5) * tape_wobble;
	float band_y = fract(TIME * 0.045) * (game_res.y + 60.0) - 30.0;
	float band = smoothstep(9.0, 0.0, abs(px.y - band_y));
	shift += band * (hash(vec2(px.y * 3.1, frame)) - 0.5) * 6.0 * tape_noise;

	vec2 p = px + vec2(shift, 0.0);
	vec3 c;
	c.r = texture(TEXTURE, tap_uv(p + vec2(chroma_bleed, 0.0))).r;
	c.g = (texture(TEXTURE, tap_uv(p)).g * 2.0 + texture(TEXTURE, tap_uv(p - vec2(1.0, 0.0))).g) / 3.0;
	c.b = texture(TEXTURE, tap_uv(p - vec2(chroma_bleed, 0.0))).b;

	// Grade: pull toward soot, keep the lamp warm.
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), desaturate);
	c = c * grade_light + grade_shadow * (1.0 - l);
	c = max(c - black_crush, 0.0);

	// Grain and tape speckle.
	float g = hash(px + vec2(frame * 1.7, frame * 0.3)) - 0.5;
	c += g * grain * (0.35 + l);
	c += band * (hash(px * 0.7 + frame) - 0.5) * 0.12 * tape_noise;

	// Ordered dither down to a few levels per channel.
	float d = (bayer4(px) - 0.5) * dither_strength;
	c = floor(c * color_levels + 0.5 + d) / color_levels;

	c *= 1.0 - scanlines * mod(px.y, 2.0);

	vec2 q = UV - 0.5;
	float r2 = dot(q, q);
	c *= 1.0 - vignette * smoothstep(0.08, 0.55, r2);
	c *= 1.0 - tunnel * smoothstep(0.02, 0.30, r2);

	COLOR = vec4(c * fade, 1.0);
}
