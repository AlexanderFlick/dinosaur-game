shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Trunk and branches of a scanned tree.
#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bump = 1.0;

void vertex() {
	VERTEX = tree_sway(VERTEX, MODEL_MATRIX, 0.0);
	v_tint = INSTANCE_CUSTOM.g;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	ALBEDO = mix(col * mix(0.9, 1.08, v_tint), NORMAL * 0.5 + 0.5, bake_normals);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
