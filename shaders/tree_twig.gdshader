shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// Foliage of a scanned tree: cut-out cards. Their normals lean outwards from the trunk
// (set when the model was reduced), so both faces shade the same way.
#include "res://shaders/tree_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
// Multiplies the scanned colour (TreeModels.SHADES).
uniform vec3 shade : source_color = vec3(1.0);

void vertex() {
	VERTEX = tree_sway(VERTEX, MODEL_MATRIX, 1.0);
	v_tint = INSTANCE_CUSTOM.g;
}

void fragment() {
	// The engine turns normals round on the back of a two-sided surface. Turn them
	// back: these normals describe the crown as a whole, not the card.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 t = texture(albedo_tex, UV);
	vec3 col = tree_tint(t.rgb * shade, v_tint);
	ALBEDO = mix(col, NORMAL * 0.5 + 0.5, bake_normals);
	// Needles get thinner in the smaller copies of the texture used far away; make up for it.
	float lod = textureQueryLod(albedo_tex, UV).x;
	ALPHA = t.a * (1.0 + max(lod, 0.0) * 0.4);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.5;
	ROUGHNESS = 0.62;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.45;
}
