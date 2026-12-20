shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform sampler2D wave_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 shallow_col : source_color = vec3(0.16, 0.26, 0.20);
uniform vec3 deep_col : source_color = vec3(0.03, 0.08, 0.08);
uniform float clarity = 2.2;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = wpos.xz * 0.045 + TIME * vec2(0.012, 0.008);
	vec2 uv2 = wpos.xz * 0.13 - TIME * vec2(0.010, 0.017);
	vec3 n1 = texture(wave_n, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(wave_n, uv2).xyz * 2.0 - 1.0;
	vec3 wn = normalize(vec3((n1.x + n2.x) * 0.16, 1.0, (n1.y + n2.y) * 0.16));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float thickness = max(VERTEX.z - view.z, 0.0);
	float fade = clamp(thickness / clarity, 0.0, 1.0);

	ALBEDO = mix(shallow_col, deep_col, fade);
	ALPHA = mix(0.18, 0.93, pow(fade, 0.6));
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.65;
}
