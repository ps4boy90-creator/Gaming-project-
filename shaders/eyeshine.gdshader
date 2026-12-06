shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Eyeshine: a small camera-facing glow that never shrinks below a couple of pixels, so two
// red points still read at the far end of a field. `shine` is driven from script (how
// directly the eyes face the camera, and whether a torch is on them).

uniform vec3 color : source_color = vec3(1.0, 0.07, 0.03);
uniform float shine = 1.0;
uniform float size = 0.062;          // metres, at close range
uniform float min_angle = 0.0026;    // radians: lower bound on apparent size
uniform float core = 0.35;

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = length(centre);
	float half_size = max(size, dist * min_angle);
	vec3 p = centre + vec3(VERTEX.xy * 2.0 * half_size, 0.0);
	// nudge toward the camera so the socket does not swallow it
	p += normalize(-centre) * 0.03;
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 2.0;
	float disc = smoothstep(1.0, core, r);
	float hot = smoothstep(core, 0.0, r);
	vec3 c = color * disc + vec3(1.0, 0.45, 0.25) * hot * 0.6;
	ALBEDO = c * shine;
	ALPHA = 1.0;
}
