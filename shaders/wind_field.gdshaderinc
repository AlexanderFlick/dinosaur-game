// The wind, for everything that grows: grass and ferns (foliage_common.gdshaderinc), the
// scanned trees (tree_wind.gdshaderinc), their distant cards and the saplings. They all
// read the same drifting noise here, so a gust that crosses the field as a band of
// flattened grass is in the trees when it reaches them.

// Set by the atmosphere: 1 is a normal breeze, higher is a storm. (0 while the trees'
// distant cards are being baked, which stills everything.)
global uniform float wind_gust;
uniform vec2 wind_dir = vec2(0.82, 0.57);
// TreeModels.wind_texture(). Every material that includes this file must be given it:
// left unset it reads as a gust that never lets up.
uniform sampler2D wind_tex : filter_linear, repeat_enable;

// The two layers the gusts are made of, at a place on the ground: broad fronts (x) with
// ripples riding on them (y), both drifting downwind.
vec2 wind_layers(vec2 xz) {
	vec2 wuv = xz * 0.006 - wind_dir * TIME * 0.06;
	float broad = textureLod(wind_tex, wuv, 0.0).r;
	float ripple = textureLod(wind_tex, wuv * 3.7 + vec2(0.37, 0.11) - wind_dir * TIME * 0.05, 0.0).r;
	return vec2(broad, ripple);
}

// How hard it is blowing there right now: 0 in a lull, 1 in a gust.
float wind_at(vec2 xz) {
	vec2 layers = wind_layers(xz);
	return smoothstep(0.36, 0.68, layers.x * 0.7 + layers.y * 0.3);
}

// What the mood's wind amounts to. Even a still day moves things; a storm is about twice
// a breeze.
float wind_force() {
	return min(0.3 + 0.8 * wind_gust, 2.4) * step(0.001, wind_gust);
}

// How far the trunk of a tree standing at `origin` gives at `y` metres up it, in metres:
// x along the wind, y across it. A trunk is stiff. It does not lean over with a gust as
// a grass blade does: only its upper part moves, by a hand's breadth or two at the top
// of a tall tree, swaying slowly about upright, a little more when a gust is on it. The
// full tree and its distant card both use this, so a tree does not jump when one is
// swapped for the other.
vec2 trunk_bend(vec3 origin, float y) {
	float phase = origin.x * 0.37 + origin.z * 0.23;
	float gust = wind_at(origin.xz);
	float h = clamp(y / 20.0, 0.0, 1.3);
	float rock = sin(TIME * 0.9 + phase) * 0.6 + sin(TIME * 0.57 + phase * 1.7) * 0.4;
	float along = 0.25 * gust + rock * (0.35 + 0.65 * gust);
	float across = sin(TIME * 0.73 + phase * 2.3) * (0.25 + 0.35 * gust);
	// (A storm is not allowed to throw a tree about as it flattens grass.)
	return vec2(along, across) * (h * h * h * 0.14 * min(wind_force(), 1.8));
}
