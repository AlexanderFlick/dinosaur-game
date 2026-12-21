// Shared by the scanned trees' shaders: the sway of the whole tree, the ride of its
// boughs and the flutter of its foliage, driven by the same wind the grass uses.

#include "res://shaders/wind_field.gdshaderinc"

// 1 writes the surface normal as colour, for baking the distant cards (see gallery.gd).
uniform float bake_normals = 0.0;

varying float v_tint;

// `v` is a vertex in the tree's own space; `model` is the tree's transform. Trunk and
// foliage both come through here with the same numbers, so they stay joined; `flutter`
// adds the shiver that only foliage has.
vec3 tree_sway(vec3 v, mat4 model, float flutter) {
	vec3 origin = model[3].xyz;
	float phase = origin.x * 0.37 + origin.z * 0.23;
	// The wind's direction, and the direction across it, as seen from inside the
	// (rotated, scaled) tree.
	vec3 local_wind = normalize(vec3(wind_dir.x, 0.0, wind_dir.y) * mat3(model));
	vec3 local_cross = normalize(vec3(-wind_dir.y, 0.0, wind_dir.x) * mat3(model));
	float force = min(wind_force(), 1.8);
	float push = 0.3 + 0.7 * wind_at(origin.xz);
	// The whole tree bends.
	vec2 bend = trunk_bend(origin, v.y);
	vec3 moved = v + local_wind * bend.x + local_cross * bend.y;
	// Its boughs ride up and down and are pressed downwind, more the further out from
	// the trunk, each in its own time (by which way it points and how high it grows).
	float bough = smoothstep(0.3, 3.2, length(v.xz));
	float own = phase + atan(v.z, v.x) * 2.0 + v.y * 0.45;
	float ride = sin(TIME * 1.7 + own) * 0.6 + sin(TIME * 2.9 + own * 1.3) * 0.4;
	moved.y += ride * bough * 0.3 * force * push;
	moved += local_wind * (bough * 0.26 * force * push * (0.6 + 0.4 * sin(TIME * 2.2 + own * 0.7)));
	if (flutter > 0.0) {
		float reach = bough * flutter * force * push;
		moved.y += sin(TIME * 4.1 + phase + v.x * 2.3 + v.z * 2.1) * 0.07 * reach;
		moved.xz += vec2(sin(TIME * 5.3 + v.y * 3.1 + phase), cos(TIME * 4.6 + v.y * 2.7 + phase)) * 0.045 * reach;
	}
	return moved;
}

vec3 tree_tint(vec3 col, float t) {
	// Each tree is a little lighter or darker, and a little yellower or bluer.
	col *= mix(0.84, 1.12, t);
	return col * mix(vec3(1.05, 1.0, 0.9), vec3(0.94, 1.0, 1.06), fract(t * 7.31));
}
