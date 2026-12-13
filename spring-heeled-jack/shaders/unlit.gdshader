shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

// Flat colour or texture that ignores light: flames, lit glass, soot letters, silhouettes.
// fog_disabled is not set, so fog still swallows it at distance.

global uniform vec2 snap_resolution;
global uniform float wobble_amount;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform float flicker = 0.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 0.05) {
		vec2 grid = snap_resolution * 0.5;
		vec2 ndc = clip.xy / clip.w;
		clip.xy = mix(ndc, floor(ndc * grid + 0.5) / grid, clamp(wobble_amount, 0.0, 1.0)) * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	float f = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 17.0 + sin(TIME * 5.3) * 4.0)) * 0.5;
	ALBEDO = t.rgb * tint.rgb * energy * f;
	ALPHA = t.a * tint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
