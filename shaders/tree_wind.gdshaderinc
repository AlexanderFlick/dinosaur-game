// Shared by the scanned trees' shaders: the sway of the whole tree and the flutter of
// its foliage, driven by the same wind the grass uses.

global uniform float wind_gust;
uniform vec2 wind_dir = vec2(0.82, 0.57);
// 1 writes the surface normal as colour, for baking the distant cards (see gallery.gd).
uniform float bake_normals = 0.0;

varying float v_tint;

// `v` is a vertex in the tree's own space; `model` is the tree's transform.
vec3 tree_sway(vec3 v, mat4 model, float flutter) {
	vec3 origin = model[3].xyz;
	float phase = origin.x * 0.37 + origin.z * 0.23;
	// The wind direction as seen from inside the (rotated, scaled) tree.
	vec3 local_wind = normalize(vec3(wind_dir.x, 0.0, wind_dir.y) * mat3(model));
	float h = clamp(v.y / 20.0, 0.0, 1.2);
	float pulse = 0.55 + 0.45 * sin(TIME * 0.6 + phase) * sin(TIME * 0.23 + phase * 1.7);
	v += local_wind * (h * h * 0.34 * wind_gust * pulse);
	if (flutter > 0.0) {
		float reach = smoothstep(0.3, 3.0, length(v.xz)) * flutter * wind_gust;
		v.y += sin(TIME * 1.7 + phase + v.x * 1.3 + v.z * 1.1) * 0.05 * reach;
		v.xz += vec2(sin(TIME * 2.3 + v.y * 2.1 + phase), cos(TIME * 1.9 + v.y * 1.7 + phase)) * 0.022 * reach;
	}
	return v;
}

vec3 tree_tint(vec3 col, float t) {
	// Each tree is a little lighter or darker, and a little yellower or bluer.
	col *= mix(0.84, 1.12, t);
	return col * mix(vec3(1.05, 1.0, 0.9), vec3(0.94, 1.0, 1.06), fract(t * 7.31));
}
