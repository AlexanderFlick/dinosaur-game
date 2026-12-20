shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/foliage_common.gdshaderinc"

// Long grass. The vertex stage (in the include) lays blades over as gusts pass; here
// the gusts are picked out as moving bands of lighter grass.
uniform vec3 color_dry : source_color = vec3(0.40, 0.33, 0.12);
uniform float dry_amount = 0.55;
uniform vec3 sheen_color : source_color = vec3(0.75, 0.85, 0.50);

void fragment() {
	float hgt = clamp(v_height, 0.0, 1.0);
	// Patches of the field run drier and more golden than the rest.
	vec3 tip = mix(color_tip, color_dry, smoothstep(0.5, 0.78, v_patch) * dry_amount);
	vec3 col = mix(color_root, tip, pow(hgt, 0.75));
	col *= 0.82 + 0.36 * v_rand;
	col *= 1.0 + v_gust * hgt * 0.32;
	col += sheen_color * (v_gust * hgt * hgt * 0.07);
	// A slightly darker midrib.
	col *= 1.0 - (1.0 - smoothstep(0.0, 0.2, abs(UV.x - 0.5))) * 0.12;
	ALBEDO = col;
	ROUGHNESS = mix(0.78, 0.42, hgt);
	SPECULAR = 0.45;
	BACKLIGHT = col * 0.65;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
