// What makes one animal of a species different from the next: a marking and old scars.
// Shared by the generated animals (dino_skin.gdshader) and the bought models
// (dino_model.gdshader). Everything is worked out from the rest pose, so it stays fixed
// to the animal while it moves.
//
//   u     0 at the tip of the snout, 0.5 at the hips, 1 at the tip of the tail (see
//         dino_along: a raptor's tail is more than half of it, and the two kinds of
//         body carry their hips at different places)
//   v     0 at the ground to 1 at the top of the animal
//   up    0 on the underside, about 0.5 on the flanks, 1 along the top of the back
//   wide  how far out from the midline, in body lengths
//   q     the rest position in body lengths (for noise)
//
// PackIdentity (scripts/pack/pack_identity.gd) chooses the numbers for each raptor.

// Where a point is along the animal: `along` is 0 at the snout tip to 1 at the tail tip
// by plain distance, `hip` is where the hips are on that scale.
float dino_along(float along, float hip) {
	return along < hip ? 0.5 * along / max(hip, 0.01) : 0.5 + 0.5 * (along - hip) / max(1.0 - hip, 0.01);
}

float mk_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float mk_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(mk_hash(i), mk_hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(mk_hash(i + vec3(0.0, 1.0, 0.0)), mk_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(mk_hash(i + vec3(0.0, 0.0, 1.0)), mk_hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(mk_hash(i + vec3(0.0, 1.0, 1.0)), mk_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}

// How much of the marking's colour shows here, 0 to 1.
// kind: 0 none, 1 a stripe down the spine, 2 bands across the back and tail, 3 a hood
// over the head and nape, 4 a dappled rump, 5 a ringed tail, 6 a blaze across the
// shoulders. `size` stretches it; `seed` makes two animals with the same marking differ.
float dino_mark(int kind, float u, float up, float wide, vec3 q, float size, float seed) {
	if (kind <= 0) {
		return 0.0;
	}
	float n = mk_noise(q * 9.0 + vec3(seed * 7.0));
	float fine = mk_noise(q * 40.0 + vec3(seed * 3.0));
	float back = smoothstep(0.38, 0.66, up + (n - 0.5) * 0.2);
	if (kind == 1) {
		float edge = 0.028 * size * (0.75 + 0.5 * n);
		return (1.0 - smoothstep(edge * 0.6, edge, wide)) * smoothstep(0.55, 0.8, up) * smoothstep(0.1, 0.17, u);
	}
	if (kind == 2) {
		// Saddles over the back that sweep rearwards as they come down the sides and
		// fade out before the belly: wider apart towards the tail, each a little ragged.
		float s = sin(pow(u, 0.85) * 70.0 / size + (n - 0.5) * 2.8 + seed * 6.0 + (1.0 - up) * 2.4);
		float top = smoothstep(0.5, 0.8, up + (n - 0.5) * 0.3);
		return smoothstep(0.45, 0.8, s) * top * smoothstep(0.26, 0.34, u);
	}
	if (kind == 3) {
		return (1.0 - smoothstep(0.2 * size, 0.27 * size, u + (n - 0.5) * 0.05)) * smoothstep(0.3, 0.55, up + (n - 0.5) * 0.2);
	}
	if (kind == 4) {
		float spots = smoothstep(0.52, 0.62, mk_noise(q * 34.0 / size + vec3(seed * 11.0)) * 0.75 + fine * 0.25);
		return spots * smoothstep(0.36, 0.46, u) * (1.0 - smoothstep(0.66, 0.82, u)) * smoothstep(0.25, 0.5, up);
	}
	if (kind == 5) {
		float rings = smoothstep(0.0, 0.5, sin(u * 105.0 / size + seed * 6.0));
		return max(rings * smoothstep(0.66, 0.73, u), smoothstep(0.92, 0.95, u));
	}
	return smoothstep(0.25, 0.3, u + (n - 0.5) * 0.04) * (1.0 - smoothstep(0.36, 0.43, u + (n - 0.5) * 0.04)) * back;
}

// One slash: a thin line down the animal's side, leaning by `lean`.
float mk_slash(float u, float v, float at, float lean) {
	return 1.0 - smoothstep(0.0012, 0.0034, abs(u - at - lean * (v - 0.7)));
}

// Old scars, 0 to 1. `sites` is a set of five bits saying where: 1 the snout, 2 the neck,
// 4 the flank (three claw marks), 8 the hip and thigh, 16 the tail. `sides` has the same
// bits: set for the animal's left side, clear for its right. `side` is which side this
// point is on (above or below zero).
float dino_scars(float u, float v, float up, float side, float sites, float sides) {
	int where = int(sites + 0.5);
	if (where == 0) {
		return 0.0;
	}
	int which = int(sides + 0.5);
	float left = step(0.0, side);
	// Down the middle of the animal's side: a slash is a hand or two long, not a stripe
	// from spine to belly.
	float flank = smoothstep(0.34, 0.44, up) * (1.0 - smoothstep(0.62, 0.72, up));
	float longer = smoothstep(0.26, 0.38, up) * (1.0 - smoothstep(0.68, 0.8, up));
	float s = 0.0;
	if ((where & 1) != 0) {
		float on = ((which & 1) != 0) ? left : 1.0 - left;
		s = max(s, on * mk_slash(u, v, 0.075, 0.07) * smoothstep(0.025, 0.04, u) * (1.0 - smoothstep(0.11, 0.13, u)) * smoothstep(0.25, 0.4, up));
	}
	if ((where & 2) != 0) {
		float on = ((which & 2) != 0) ? left : 1.0 - left;
		s = max(s, on * max(mk_slash(u, v, 0.215, -0.05), mk_slash(u, v, 0.232, -0.05)) * flank);
	}
	if ((where & 4) != 0) {
		float on = ((which & 4) != 0) ? left : 1.0 - left;
		float three = max(mk_slash(u, v, 0.365, 0.07), max(mk_slash(u, v, 0.385, 0.07), mk_slash(u, v, 0.405, 0.07)));
		s = max(s, on * three * longer);
	}
	if ((where & 8) != 0) {
		float on = ((which & 8) != 0) ? left : 1.0 - left;
		s = max(s, on * mk_slash(u, v, 0.5, 0.09) * longer);
	}
	if ((where & 16) != 0) {
		float on = ((which & 16) != 0) ? left : 1.0 - left;
		s = max(s, on * max(mk_slash(u, v, 0.64, -0.06), mk_slash(u, v, 0.654, -0.06)) * flank);
	}
	return s;
}
