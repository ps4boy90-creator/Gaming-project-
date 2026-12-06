shader_type sky;
// Night sky: gradient, stars, a moon that follows the first directional light, slow cloud.
// `clock` is fed from the world a few times a second (TIME is avoided on purpose so the
// sky's radiance is not rebuilt every frame). `dawn` lifts the east to first gray light.

uniform vec3 zenith : source_color = vec3(0.004, 0.008, 0.017);
uniform vec3 horizon : source_color = vec3(0.014, 0.026, 0.036);
uniform vec3 moon_color : source_color = vec3(0.92, 0.94, 0.86);
uniform float moon_radius = 0.03;       // radians (larger than life: it has to read on tape)
uniform float moon_energy = 1.9;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.5;
uniform float star_amount : hint_range(0.0, 1.0) = 1.0;
uniform float dawn : hint_range(0.0, 1.0) = 0.0;
uniform float clock = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

float hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float stars(vec3 d) {
	vec3 p = d * 190.0;
	vec3 cell = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash3(cell);
	if (h < 0.986) {
		return 0.0;
	}
	vec3 off = (vec3(hash3(cell + 3.1), hash3(cell + 7.7), hash3(cell + 11.3)) - 0.5) * 0.6;
	float r = length(f - off);
	float bright = (h - 0.986) / 0.014;
	return smoothstep(0.11, 0.0, r) * (0.25 + 0.75 * bright * bright);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;
	// a band of haze right at the horizon, the same colour the world fades to
	vec3 col = mix(horizon, zenith, smoothstep(0.03, 0.5, up));

	// first gray light: a pale band low in the east (+X)
	float east = clamp(d.x * 0.5 + 0.5, 0.0, 1.0);
	vec3 dawn_low = vec3(0.30, 0.31, 0.30);
	vec3 dawn_high = vec3(0.07, 0.085, 0.11);
	vec3 dcol = mix(dawn_high, dawn_low, exp(-max(up, 0.0) * 5.0) * (0.45 + 0.55 * east));
	col = mix(col, dcol, dawn);

	// clouds on a flat layer
	vec2 cuv = d.xz / (max(up, 0.0) + 0.22);
	float n = texture(noise_tex, cuv * 0.06 + vec2(clock * 0.0016, clock * 0.0006)).r * 0.65
		+ texture(noise_tex, cuv * 0.17 - vec2(clock * 0.0011, 0.0)).r * 0.35;
	float cloud = smoothstep(1.0 - cloud_cover - 0.1, 1.0 - cloud_cover + 0.22, n) * smoothstep(0.04, 0.22, up);

	float st = stars(d) * star_amount * (1.0 - cloud) * smoothstep(0.02, 0.25, up) * (1.0 - dawn * 0.9);
	col += vec3(0.75, 0.8, 0.9) * st * 0.6;

	// moon
	float ang = 3.0;
	if (LIGHT0_ENABLED) {
		ang = acos(clamp(dot(d, LIGHT0_DIRECTION), -1.0, 1.0));
		float disc = smoothstep(moon_radius, moon_radius * 0.9, ang);
		// maria: darker blotches in moon-local coordinates
		vec3 mx = normalize(cross(LIGHT0_DIRECTION, vec3(0.0, 1.0, 0.0)));
		vec3 my = cross(mx, LIGHT0_DIRECTION);
		vec2 mp = vec2(dot(d, mx), dot(d, my)) / moon_radius;
		float mare = texture(noise_tex, mp * 0.11 + vec2(0.21, 0.63)).r;
		float limb = sqrt(max(1.0 - dot(mp, mp), 0.0));
		vec3 mcol = moon_color * mix(0.62, 1.0, smoothstep(0.35, 0.6, mare)) * (0.75 + 0.25 * limb);
		float thin = 1.0 - cloud * 0.82;
		col = mix(col, mcol * moon_energy * thin, disc * (1.0 - dawn * 0.6));
		float halo = exp(-ang * 22.0) * 0.22 + exp(-ang * 5.0) * 0.035;
		col += moon_color * halo * (0.5 + 0.5 * thin) * (1.0 - dawn);
	}
	// cloud body: dark, silvered where the moon is behind it
	vec3 ccol = vec3(0.010, 0.014, 0.019) + moon_color * exp(-ang * 3.2) * 0.10 * (1.0 - dawn);
	ccol = mix(ccol, vec3(0.16, 0.17, 0.18), dawn);
	float disc_mask = LIGHT0_ENABLED ? smoothstep(moon_radius, moon_radius * 0.9, ang) : 0.0;
	col = mix(col, ccol, cloud * 0.85 * (1.0 - disc_mask));
	COLOR = col;
}
