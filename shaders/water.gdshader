shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;
// Still, dark night water: two scrolling ripple layers, strong fresnel, soft shore.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 deep : source_color = vec3(0.004, 0.010, 0.012);
uniform vec3 shallow : source_color = vec3(0.020, 0.030, 0.026);
uniform vec2 flow = vec2(0.0, 0.0);
uniform float ripple = 0.35;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz;
	vec2 a = uv * 0.21 + flow * TIME + vec2(TIME * 0.011, TIME * 0.007);
	vec2 b = uv * 0.47 + flow * TIME * 1.6 - vec2(TIME * 0.013, -TIME * 0.009);
	float e = 0.004;
	float h0 = texture(noise_tex, a).r + 0.5 * texture(noise_tex, b).r;
	float hx = texture(noise_tex, a + vec2(e, 0.0)).r + 0.5 * texture(noise_tex, b + vec2(e, 0.0)).r;
	float hz = texture(noise_tex, a + vec2(0.0, e)).r + 0.5 * texture(noise_tex, b + vec2(0.0, e)).r;
	vec3 n = normalize(vec3((h0 - hx) * ripple * 30.0, 1.0, (h0 - hz) * ripple * 30.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// depth under the surface, for a soft shoreline
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -up.z / up.w;
	float water_z = -VERTEX.z;
	float depth = clamp((scene_z - water_z) / 0.9, 0.0, 1.0);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(shallow, deep, depth);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	EMISSION = vec3(0.012, 0.02, 0.026) * fres;   // sky sheen at grazing angles
	ALPHA = mix(0.55, 0.96, depth);
}
