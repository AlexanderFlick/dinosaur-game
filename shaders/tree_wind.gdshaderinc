// Shared by the scanned trees' shaders: the sway of the whole tree, the ride of its
// boughs and the flutter of its foliage, driven by the same wind the grass uses.

#include "res://shaders/wind_field.gdshaderinc"

// 1 writes the surface normal as colour, for baking the distant cards (see gallery.gd).
uniform float bake_normals = 0.0;

varying float v_tint;

// `v` is a vertex in the tree's own space; `model` is the tree's transform. Trunk and
// foliage both come through here with the same numbers, so they stay joined; `flutter`
// adds the shiver that only foliage has.
//
// Where the wind shows in a tree is its boughs and its foliage, not its trunk: the
// trunk hardly moves (trunk_bend), while each bough bobs and swings in its own time,
// more towards its tip and more while a gust is on the tree, and the foliage shimmers.
vec3 tree_sway(vec3 v, mat4 model, float flutter) {
	vec3 origin = model[3].xyz;
	float phase = origin.x * 0.37 + origin.z * 0.23;
	// The wind's direction, and the direction across it, as seen from inside the
	// (rotated, scaled) tree.
	vec3 local_wind = normalize(vec3(wind_dir.x, 0.0, wind_dir.y) * mat3(model));
	vec3 local_cross = normalize(vec3(-wind_dir.y, 0.0, wind_dir.x) * mat3(model));
	float force = min(wind_force(), 1.8);
	float gust = wind_at(origin.xz);
	vec2 bend = trunk_bend(origin, v.y);
	vec3 moved = v + local_wind * bend.x + local_cross * bend.y;
	// How far out along a bough this is: nothing at the trunk, everything at the tip.
	float out_r = length(v.xz);
	float bough = pow(clamp((out_r - 0.25) / 3.5, 0.0, 1.0), 1.5);
	// Each bough keeps its own time, by which way it points and how high it grows.
	float own = phase + atan(v.z, v.x) * 2.0 + v.y * 0.45;
	// It bobs up and down,
	float bob = sin(TIME * 2.4 + own) * 0.6 + sin(TIME * 3.9 + own * 1.3) * 0.4;
	moved.y += bob * bough * (0.07 + 0.15 * gust) * force;
	// swings from side to side about the trunk,
	vec3 round_trunk = vec3(-v.z, 0.0, v.x) / max(out_r, 0.01);
	moved += round_trunk * (sin(TIME * 1.9 + own * 0.7) * bough * (0.04 + 0.1 * gust) * force);
	// and gives a little before a gust.
	moved += local_wind * (bough * 0.08 * gust * force);
	if (flutter > 0.0) {
		// Twigs sway and needles shimmer, most at the ends of the boughs.
		float reach = (0.3 + 0.7 * bough) * flutter * force * (0.4 + 0.6 * gust);
		moved.y += sin(TIME * 5.6 + phase + v.x * 2.3 + v.z * 2.1) * 0.025 * reach;
		moved.xz += vec2(sin(TIME * 6.7 + v.y * 3.1 + phase), cos(TIME * 5.9 + v.y * 2.7 + phase)) * 0.018 * reach;
		moved += vec3(sin(TIME * 12.3 + v.x * 7.1 + v.y * 5.3), sin(TIME * 13.7 + v.z * 6.7 + v.x * 4.9), cos(TIME * 11.1 + v.y * 6.1 + v.z * 5.7)) * (0.008 * reach);
	}
	return moved;
}

vec3 tree_tint(vec3 col, float t) {
	// Each tree is a little lighter or darker, and a little yellower or bluer.
	col *= mix(0.84, 1.12, t);
	return col * mix(vec3(1.05, 1.0, 0.9), vec3(0.94, 1.0, 1.06), fract(t * 7.31));
}
