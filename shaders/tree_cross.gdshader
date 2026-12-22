shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

// A sapling: two crossed cards, each showing a picture of the real plant from one side
// (baked by the gallery's --bake-saplings). custom.r is which sapling, custom.g its tint.
// UV2.x says which of the two cards a vertex belongs to, and so which view it shows.

#include "res://shaders/wind_field.gdshaderinc"

uniform sampler2D card_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 grid = vec2(6.0, 2.0);
// Beyond this distance a sapling is not drawn; it shrinks into the ground just before.
uniform float reach = 100.0;

varying float v_tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.61 + origin.z * 0.43;
	vec3 local_wind = normalize(vec3(wind_dir.x, 0.0, wind_dir.y) * mat3(MODEL_MATRIX));
	// A sapling is a small tree, not a grass stalk: its stem is woody. Its top nods a
	// little, more in a gust, and its needles shiver.
	float h = max(VERTEX.y, 0.0);
	float force = min(wind_force(), 1.8);
	float gust = wind_at(origin.xz);
	float nod = sin(TIME * 2.1 + phase) * 0.6 + sin(TIME * 3.3 + phase * 1.7) * 0.4;
	VERTEX += local_wind * (h * h * 0.045 * force * (0.3 * gust + nod * (0.35 + 0.65 * gust)));
	VERTEX.xz += vec2(sin(TIME * 5.6 + phase), cos(TIME * 4.9 + phase)) * (0.014 * h * force * (0.4 + 0.6 * gust));
	// Shade as one rounded little tree rather than two flat cards.
	NORMAL = normalize(vec3(VERTEX.x * 1.4, 0.55, VERTEX.z * 1.4));
	UV = vec2((floor(INSTANCE_CUSTOM.r + 0.5) + UV.x) / grid.x, (UV2.x + UV.y) / grid.y);
	v_tint = INSTANCE_CUSTOM.g;
	VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, distance(origin, CAMERA_POSITION_WORLD));
}

void fragment() {
	// The engine turns normals round on the back of a two-sided surface; turn them back.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 t = texture(card_tex, UV);
	vec3 col = t.rgb * mix(0.84, 1.12, v_tint);
	col *= mix(vec3(1.05, 1.0, 0.9), vec3(0.94, 1.0, 1.06), fract(v_tint * 7.31));
	ALBEDO = col;
	float lod = textureQueryLod(card_tex, UV).x;
	ALPHA = t.a * (1.0 + max(lod, 0.0) * 0.4);
	// A flat picture does not hold up with the camera right inside it: thin it out
	// over the last metre and a bit, so that running through one does not fill the view.
	ALPHA *= smoothstep(0.35, 1.3, length(VERTEX));
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.65;
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.45;
}
