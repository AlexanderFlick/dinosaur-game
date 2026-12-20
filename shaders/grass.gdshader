shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/foliage_common.gdshaderinc"

void fragment() {
	float hgt = clamp(v_height, 0.0, 1.0);
	vec3 col = mix(color_root, color_tip, hgt);
	col *= 0.75 + 0.5 * v_rand;
	// Dry tips on some tufts.
	col = mix(col, col * vec3(1.45, 1.2, 0.7), smoothstep(0.7, 1.0, v_rand) * hgt * 0.5);
	ALBEDO = col;
	ROUGHNESS = 0.6;
	SPECULAR = 0.25;
	BACKLIGHT = col * 0.3;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
