shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

#include "res://shaders/foliage_common.gdshaderinc"

// Cut-out frond: a central rachis with rows of leaflets, drawn procedurally so ferns,
// cycads and conifer boughs need no texture assets.
void fragment() {
	float u = abs(UV.x - 0.5) * 2.0;
	float v = UV.y;
	float env = pow(max(sin(clamp(v * 0.93 + 0.07, 0.0, 1.0) * 3.14159), 0.0), 0.55) * (1.0 - 0.22 * v);
	float s = fract(v * leaflets - u * 1.25);
	// Far away the leaflet gaps would only alias, so fronds fill in with distance.
	float fill = smoothstep(45.0, 110.0, length(VERTEX));
	float leaf = max(step(s, 0.6), fill) * step(u, env * mix(1.0, 0.8, fill));
	float rachis = step(u, 0.06) * step(v, 0.985);
	float a = max(leaf, rachis);
	vec3 col = mix(color_root, color_tip, clamp(v * 0.7 + u * 0.45, 0.0, 1.0));
	col *= 0.78 + 0.44 * v_rand;
	col *= 0.82 + 0.18 * s;
	ALBEDO = col;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.55;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
