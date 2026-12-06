shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;
// Alpha-cut card foliage (corn, stubble, grass, trees). Bends in the wind from the base.
// INSTANCE_CUSTOM.r = per-instance phase, .g = brightness variation.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 0.06;          // metres of tip travel
uniform float sway_speed = 1.2;
uniform float height = 2.4;         // mesh height, to weight the bend
uniform float gust = 0.0;           // 0..1 pushed by the world when something moves through
uniform float cutoff = 0.42;
uniform float backlight = 0.25;

varying float shade;

void vertex() {
	float k = clamp(VERTEX.y / max(height, 0.01), 0.0, 1.0);
	k *= k;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = INSTANCE_CUSTOM.r * 6.2832 + wp.x * 0.21 + wp.z * 0.17;
	float s = sin(TIME * sway_speed + ph) + 0.4 * sin(TIME * sway_speed * 2.7 + ph * 1.7);
	float amt = sway * (1.0 + gust * 3.0);
	// world-space push so every card leans the same way in a gust
	vec3 push = vec3(0.8, 0.0, 0.6) * s * amt * k;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	shade = 0.8 + 0.4 * INSTANCE_CUSTOM.g;
	// light the cards as if they faced up: no black backsides at night
	NORMAL = normalize(mix(NORMAL, (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.75));
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * tint * shade;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	BACKLIGHT = vec3(backlight);
}
