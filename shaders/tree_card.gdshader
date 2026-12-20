shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_burley, specular_schlick_ggx;

// A distant tree as one flat card that turns to face the camera. The card shows a
// picture of the real tree (baked by the gallery's --bake-cards), with a second picture
// of its surface directions so that the scene's light still falls on it properly.
// Each instance: custom.r is which tree in the sheet (counted along the rows),
// custom.g its tint.

global uniform float wind_gust;
uniform sampler2D card_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D card_normals : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(6.0, 2.0);
uniform vec2 wind_dir = vec2(0.82, 0.57);

varying float v_tint;
varying vec3 v_right;
varying vec3 v_up;
varying vec3 v_out;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float scale = length(MODEL_MATRIX[1].xyz);
	// Sideways for whoever is looking: the camera, or the sun when shadows are drawn.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 wp = origin + right * (VERTEX.x * scale) + vec3(0.0, VERTEX.y * scale, 0.0);
	// The same sway as the full tree.
	float phase = origin.x * 0.37 + origin.z * 0.23;
	float h = clamp(VERTEX.y / 20.0, 0.0, 1.2);
	float pulse = 0.55 + 0.45 * sin(TIME * 0.6 + phase) * sin(TIME * 0.23 + phase * 1.7);
	wp += vec3(wind_dir.x, 0.0, wind_dir.y) * (h * h * 0.34 * wind_gust * pulse * scale);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	vec3 towards = cross(right, vec3(0.0, 1.0, 0.0));
	v_right = (VIEW_MATRIX * vec4(right, 0.0)).xyz;
	v_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	v_out = (VIEW_MATRIX * vec4(towards, 0.0)).xyz;
	// Make sure "out" points at the viewer rather than away.
	v_out *= sign(v_out.z + 0.0001);
	NORMAL = v_out;
	float slot = floor(INSTANCE_CUSTOM.r + 0.5);
	UV = vec2((mod(slot, grid.x) + UV.x) / grid.x, (floor(slot / grid.x) + UV.y) / grid.y);
	v_tint = INSTANCE_CUSTOM.g;
}

void fragment() {
	vec4 t = texture(card_tex, UV);
	vec3 col = t.rgb * mix(0.84, 1.12, v_tint);
	col *= mix(vec3(1.05, 1.0, 0.9), vec3(0.94, 1.0, 1.06), fract(v_tint * 7.31));
	ALBEDO = col;
	float lod = textureQueryLod(card_tex, UV).x;
	ALPHA = t.a * (1.0 + max(lod, 0.0) * 0.3);
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	vec3 n = texture(card_normals, UV).rgb * 2.0 - 1.0;
	NORMAL = normalize(v_right * n.x + v_up * n.y + v_out * max(n.z, 0.15));
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	BACKLIGHT = col * 0.3;
}
