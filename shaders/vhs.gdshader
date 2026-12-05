shader_type canvas_item;
// Camcorder / VHS post-process. One full-screen pass over the finished frame.
// `intensity` scales every tape artefact; `tension` (0..1, driven by the tension director)
// spikes noise and tracking errors. Brightness/gamma is applied even at intensity 0.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.7;
uniform float tension : hint_range(0.0, 1.0) = 0.0;
uniform float glitch : hint_range(0.0, 1.0) = 0.0;   // one-shot tracking burst
uniform float brightness : hint_range(0.5, 2.0) = 1.0;
uniform float flash_scale : hint_range(0.0, 1.0) = 1.0; // accessibility: reduce flashing
uniform float blackout : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(float x) {
	float i = floor(x);
	float f = fract(x);
	float a = hash(vec2(i, 1.7));
	float b = hash(vec2(i + 1.0, 1.7));
	return mix(a, b, f * f * (3.0 - 2.0 * f));
}

vec3 sample_soft(vec2 uv, vec2 px, float k) {
	// horizontal luma softening + wider chroma smear, like a consumer tape deck
	vec3 c = texture(screen_tex, uv).rgb;
	vec3 l = texture(screen_tex, uv - vec2(px.x * 1.5, 0.0)).rgb;
	vec3 r = texture(screen_tex, uv + vec2(px.x * 1.5, 0.0)).rgb;
	vec3 l2 = texture(screen_tex, uv - vec2(px.x * 4.0, 0.0)).rgb;
	vec3 r2 = texture(screen_tex, uv + vec2(px.x * 4.0, 0.0)).rgb;
	vec3 soft = c * 0.5 + (l + r) * 0.25;
	float y = dot(soft, vec3(0.299, 0.587, 0.114));
	vec3 wide = (c + l + r + l2 + r2) * 0.2;
	float yw = dot(wide, vec3(0.299, 0.587, 0.114));
	vec3 chroma = wide - vec3(yw);
	vec3 vhs = vec3(y) + chroma;
	return mix(c, vhs, clamp(k * 0.9, 0.0, 1.0));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float k = intensity;
	float t = TIME;
	float tens = clamp(tension, 0.0, 1.0);
	float fl = flash_scale;

	// --- geometry errors -------------------------------------------------
	float line = floor(uv.y / px.y);
	// per-scanline jitter (always tiny, grows with tension)
	float jit = (hash(vec2(line, floor(t * 50.0))) - 0.5) * px.x * (0.6 + 5.0 * tens) * k;
	// slow horizontal wobble
	float wob = (vnoise(uv.y * 6.0 + t * 0.8) - 0.5) * px.x * 2.0 * k;
	// tracking band that rolls up the frame now and then (more often when tense)
	float roll_rate = mix(0.045, 0.35, tens);
	float band_pos = fract(t * roll_rate + 0.3);
	float band_on = step(vnoise(floor(t * roll_rate) * 3.1), mix(0.22, 0.9, tens)) ;
	band_on = max(band_on * k, glitch);
	float d = abs(uv.y - (1.0 - band_pos));
	float band = smoothstep(0.045, 0.0, d) * band_on;
	float tear = band * (hash(vec2(line, floor(t * 30.0))) - 0.35) * 0.035 * fl;
	// one-shot glitch: whole-frame horizontal tearing in blocks
	float blk = floor(uv.y * 18.0);
	float gl = glitch * step(0.55, hash(vec2(blk, floor(t * 24.0)))) * (hash(vec2(blk, 9.0)) - 0.5) * 0.08 * fl;
	// head-switching noise at the very bottom of the frame
	float hs = smoothstep(0.972, 1.0, uv.y) * k;
	float hs_off = hs * (0.012 + 0.02 * hash(vec2(line, floor(t * 60.0))));
	uv.x += jit + wob + tear + gl + hs_off;

	// --- colour sampling with edge chromatic aberration -------------------
	vec2 cc = uv - 0.5;
	float r2 = dot(cc, cc);
	vec2 ca = cc * r2 * 0.012 * k + vec2(px.x * (0.8 + 2.5 * tens + 6.0 * glitch) * k, 0.0);
	vec3 col;
	col.r = sample_soft(uv + ca, px, k).r;
	col.g = sample_soft(uv, px, k).g;
	col.b = sample_soft(uv - ca, px, k).b;

	// --- tape noise --------------------------------------------------------
	float grain = hash(uv * vec2(1920.0, 1080.0) + fract(t) * 91.7) - 0.5;
	col += grain * (0.045 + 0.09 * tens) * k;
	// bright dropout streaks inside the tracking band / during glitches
	float streak = step(0.985 - 0.06 * tens, hash(vec2(floor(uv.x * 90.0 + t * 40.0), line)));
	col += vec3(streak) * (band + glitch * 0.6) * 0.5 * fl;
	col = mix(col, vec3(dot(col, vec3(0.33))), band * 0.6);
	// sparse white speckle lines (dropouts)
	float drop = step(0.9997 - 0.002 * tens, hash(vec2(line, floor(t * 24.0)))) * step(0.5, hash(vec2(floor(uv.x * 30.0), line)));
	col += vec3(drop) * 0.25 * k * fl;
	col = mix(col, vec3(hash(vec2(uv.x * 400.0, line + t))), hs * 0.5);

	// --- interlacing -------------------------------------------------------
	float field = mod(line + floor(t * 30.0) * step(0.5, fl), 2.0);
	col *= 1.0 - 0.07 * k * field;

	// --- grade: desaturate, crush blacks, cold shadows / warm highlights ---
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma), 0.28 * k);
	col = max(col - vec3(0.018 * k), vec3(0.0)) / (1.0 - 0.018 * k);
	vec3 shadow_tint = vec3(0.92, 1.03, 1.05);
	vec3 high_tint = vec3(1.05, 1.0, 0.93);
	col *= mix(vec3(1.0), mix(shadow_tint, high_tint, smoothstep(0.0, 0.6, luma)), 0.6 * k);
	// gentle S-curve
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.25 * k);

	// --- vignette ----------------------------------------------------------
	float vig = smoothstep(0.25, 0.95, r2 * 2.2);
	col *= 1.0 - vig * 0.55 * k;

	// --- brightness / gamma (always on) ------------------------------------
	col = pow(max(col, vec3(0.0)), vec3(1.0 / brightness));
	col *= 1.0 - blackout;
	COLOR = vec4(col, 1.0);
}
