shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled;

// The one surface shader for the whole game.
// - Vertices snap to a coarse screen grid, which gives the slight wobble of early 3D.
// - Textures are sampled nearest-neighbour. Kit boxes use triplanar mapping in
//   local space so a wall piece of any length tiles at the same texel size.
// - Light is cut into bands so lamp pools have hard edges.

global uniform vec2 snap_resolution;
global uniform float wobble_amount;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_scale = 1.0;
uniform bool triplanar = true;
uniform bool flat_shade = false;
uniform float emission = 0.0;
uniform vec4 emission_color : source_color = vec4(1.0);
uniform float light_bands = 5.0;
uniform float wobble_scale = 1.0;
uniform bool cutout = false;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = VERTEX;
	v_nrm = NORMAL;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (clip.w > 0.05) {
		vec2 grid = snap_resolution * 0.5;
		vec2 ndc = clip.xy / clip.w;
		vec2 snapped = floor(ndc * grid + 0.5) / grid;
		clip.xy = mix(ndc, snapped, clamp(wobble_amount * wobble_scale, 0.0, 1.0)) * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	if (triplanar) {
		vec3 n = abs(v_nrm);
		if (n.y >= n.x && n.y >= n.z) {
			uv = v_pos.xz;
		} else if (n.x >= n.z) {
			uv = vec2(v_pos.z, -v_pos.y);
		} else {
			uv = vec2(v_pos.x, -v_pos.y);
		}
		uv *= uv_scale;
	}
	vec4 t = texture(albedo_tex, uv);
	if (cutout && t.a < 0.5) {
		discard;
	}
	ALBEDO = t.rgb * tint.rgb;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	if (flat_shade) {
		NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	}
	EMISSION = t.rgb * emission_color.rgb * emission;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float a = ndl * ATTENUATION;
	// Bands: light falls off in steps, not a gradient.
	a = floor(a * light_bands * 4.0 + 0.35) / (light_bands * 4.0);
	DIFFUSE_LIGHT += a * LIGHT_COLOR;
}
