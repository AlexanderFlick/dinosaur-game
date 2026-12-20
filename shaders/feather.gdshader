shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// Feather card: a central shaft with barbs, cut out procedurally.
uniform vec3 feather_color : source_color = vec3(0.16, 0.12, 0.09);
uniform vec3 tip_color : source_color = vec3(0.4, 0.3, 0.2);

void fragment() {
	float u = abs(UV.x - 0.5) * 2.0;
	float v = UV.y;
	float vane = pow(max(sin(clamp(v * 0.88 + 0.12, 0.0, 1.0) * 3.14159), 0.0), 0.5);
	float barb = fract(v * 30.0 - u * 2.2);
	float a = step(u, vane) * step(barb, 0.86);
	a = max(a, step(u, 0.09) * step(v, 0.97));
	vec3 col = mix(feather_color, tip_color, smoothstep(0.55, 1.0, v));
	col *= 0.8 + 0.25 * barb;
	ALBEDO = col;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.42;
	SPECULAR = 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
