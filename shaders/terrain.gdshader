shader_type spatial;
render_mode cull_back, diffuse_burley;
// Ground: four world-projected layers blended by vertex colour
// (r = worn yard, g = gravel, b = bare dirt, a = field soil, remainder = pasture grass).

uniform sampler2D grass_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D yard_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D yard_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_tint : source_color = vec3(0.46, 0.43, 0.29);
uniform vec3 yard_tint : source_color = vec3(0.50, 0.49, 0.39);
uniform vec3 gravel_tint : source_color = vec3(0.62, 0.60, 0.56);
uniform vec3 dirt_tint : source_color = vec3(0.50, 0.44, 0.36);
uniform vec3 soil_tint : source_color = vec3(0.34, 0.28, 0.22);
uniform float row_spacing = 0.8;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

float sharpen(float w, float n) {
	return smoothstep(0.32, 0.68, w + (n - 0.5) * 0.55);
}

void fragment() {
	vec2 uv = wpos.xz;
	float n1 = texture(noise_tex, uv * 0.11).r;
	float n2 = texture(noise_tex, uv * 0.013 + vec2(0.37, 0.11)).r;
	float w_yard = sharpen(COLOR.r, n1);
	float w_gravel = sharpen(COLOR.g, n1);
	float w_dirt = sharpen(COLOR.b, n1);
	float w_soil = sharpen(COLOR.a, n1);

	// grass at two scales so the tiling never reads
	vec3 g1 = texture(grass_c, uv * 0.42).rgb;
	vec3 g2 = texture(grass_c, uv * 0.093 + vec2(0.5)).rgb;
	vec3 col = mix(g1, g2, 0.45) * grass_tint * 2.0;
	vec3 nrm = texture(grass_n, uv * 0.42).rgb;
	float rough = 0.96;

	vec3 yc = texture(yard_c, uv * 0.36).rgb * yard_tint * 2.0;
	col = mix(col, yc, w_yard);
	nrm = mix(nrm, texture(yard_n, uv * 0.36).rgb, w_yard);

	vec3 dc = texture(dirt_c, uv * 0.4).rgb;
	vec3 dn = texture(dirt_n, uv * 0.4).rgb;
	// ploughed rows run north-south
	float row = 0.5 + 0.5 * cos(wpos.x * 6.2832 / row_spacing);
	col = mix(col, dc * soil_tint * 2.0 * mix(0.72, 1.08, row), w_soil);
	nrm = mix(nrm, dn, w_soil);
	col = mix(col, dc * dirt_tint * 2.0, w_dirt);
	nrm = mix(nrm, dn, w_dirt);
	rough = mix(rough, 0.9, max(w_dirt, w_soil));

	vec3 gc = texture(gravel_c, uv * 0.5).rgb * gravel_tint * 2.0;
	col = mix(col, gc, w_gravel);
	nrm = mix(nrm, texture(gravel_n, uv * 0.5).rgb, w_gravel);
	rough = mix(rough, 0.88, w_gravel);

	// broad patchiness: dry and damp areas
	col *= mix(0.68, 1.12, n2);
	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = rough;
	SPECULAR = 0.18;
}
