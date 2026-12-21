shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Procedural dinosaur skin. Patterns and scales are computed from the rest-pose
// position (CUSTOM0), so they stay fixed to the animal while it moves.
// Vertex colour: r = back(1)/belly(0), g = occlusion, b = part mask
// (0 skin, 0.25 mouth, 0.5 tooth/horn, 0.75 claw, 1 eye).

uniform vec3 base_color : source_color = vec3(0.34, 0.27, 0.17);
uniform vec3 belly_color : source_color = vec3(0.74, 0.66, 0.50);
uniform vec3 pattern_color : source_color = vec3(0.09, 0.07, 0.05);
uniform vec3 eye_color : source_color = vec3(0.95, 0.62, 0.08);
uniform int pattern_type = 1;
uniform float pattern_scale = 1.0;
uniform float scale_size = 85.0;
uniform float feathered = 0.0;
uniform float damage = 0.0;
uniform float flash = 0.0;
// One animal's own marking and scars (dino_marks.gdshaderinc): where the snout tip is
// along the body, one over the body's length, one over its height, and how far along
// the hips are; then the marking (kind, how strong, size, seed), its colour, and the
// scars (where, which side).
uniform vec4 mark_box = vec4(0.0, 1.0, 1.0, 0.45);
uniform vec4 mark = vec4(0.0);
uniform vec3 mark_color : source_color = vec3(0.05, 0.04, 0.03);
uniform vec2 scars = vec2(0.0);
// Set by the atmosphere: how strongly eyes shine back in low light.
global uniform float eye_glow;

varying vec3 rest_pos;
varying vec3 v_data;

#include "res://shaders/dino_marks.gdshaderinc"

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash3(i).x;
	float b = hash3(i + vec3(1.0, 0.0, 0.0)).x;
	float c = hash3(i + vec3(0.0, 1.0, 0.0)).x;
	float d = hash3(i + vec3(1.0, 1.0, 0.0)).x;
	float e = hash3(i + vec3(0.0, 0.0, 1.0)).x;
	float g = hash3(i + vec3(1.0, 0.0, 1.0)).x;
	float h = hash3(i + vec3(0.0, 1.0, 1.0)).x;
	float k = hash3(i + vec3(1.0, 1.0, 1.0)).x;
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(17.0);
		a *= 0.5;
	}
	return v;
}

// x = distance to the nearest cell centre, y = distance to the cell border.
vec2 voronoi(vec3 p) {
	vec3 ip = floor(p);
	vec3 fp = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = hash3(ip + g);
				vec3 r = g + o - fp;
				float d = dot(r, r);
				if (d < f1) {
					f2 = f1;
					f1 = d;
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	return vec2(sqrt(f1), sqrt(f2) - sqrt(f1));
}

void vertex() {
	rest_pos = CUSTOM0.xyz;
	v_data = COLOR.rgb;
}

void fragment() {
	float dorsal = v_data.r;
	float ao = v_data.g;
	float mask = v_data.b;
	vec3 p = rest_pos;
	vec3 col = base_color;
	float rough = 0.6;
	float height = 0.0;
	float bump = 0.0;
	float dist = length(VERTEX);
	vec3 shine = vec3(0.0);

	if (mask < 0.12) {
		float n1 = fbm(p * 3.0);
		float d = smoothstep(0.20, 0.58, dorsal + (n1 - 0.5) * 0.28);
		col = mix(belly_color, base_color, d);

		float ps = max(pattern_scale, 0.05);
		float pm = 0.0;
		if (pattern_type == 1) {
			float s = sin(p.z * 9.0 / ps + (n1 - 0.5) * 6.0 + sin(p.y * 5.0) * 0.9);
			pm = smoothstep(0.30, 0.72, s);
		} else if (pattern_type == 2) {
			float s = sin(p.z * 3.2 / ps + (n1 - 0.5) * 2.6);
			pm = smoothstep(0.05, 0.45, s);
		} else if (pattern_type == 3) {
			vec2 v = voronoi(p * 6.5 / ps);
			pm = 1.0 - smoothstep(0.20, 0.30, v.x);
		} else if (pattern_type == 4) {
			float m = fbm(p * 4.5 / ps + vec3(11.0));
			pm = smoothstep(0.48, 0.62, m);
		}
		pm *= smoothstep(0.30, 0.72, dorsal);
		col = mix(col, pattern_color, pm * 0.86);
		// This animal's own marking, over the species' pattern.
		float len = abs(mark_box.y);
		float mu = dino_along((p.z - mark_box.x) * mark_box.y, mark_box.w);
		float mark_m = 0.0;
		float scar_m = 0.0;
		if (mark.x > 0.5 || scars.x > 0.5) {
			mark_m = dino_mark(int(mark.x + 0.5), mu, dorsal, abs(p.x) * len, p * len, mark.z, mark.w) * mark.y;
			scar_m = dino_scars(mu, p.y * mark_box.z, dorsal, -p.x, scars.x, scars.y);
			col = mix(col, mark_color, mark_m);
		}
		// Darker ridge along the spine.
		col *= mix(1.0, 0.74, smoothstep(0.84, 1.0, dorsal));

		// Scales: a dome per voronoi cell, with darker creases between them.
		vec2 sc = voronoi(p * scale_size);
		float crease = smoothstep(0.0, 0.14, sc.y);
		float scaly = 1.0 - feathered;
		col *= mix(1.0, mix(0.78, 1.03, crease), scaly);
		col *= 0.9 + 0.2 * hash3(floor(p * scale_size * 0.5)).x * scaly;
		height = (1.0 - sc.x) * crease;
		bump = 0.008 * scaly;
		rough = mix(0.74, 0.50, crease * scaly);

		// Plumage: fine streaks that follow the body.
		float streak = vnoise(vec3(p.x * 70.0, p.y * 70.0, p.z * 10.0));
		col *= mix(1.0, 0.72 + 0.5 * streak, feathered);
		rough = mix(rough, 0.82, feathered);
		height = mix(height, streak, feathered);
		bump = mix(bump, 0.006, feathered);

		// Old scars: pale, smooth, and bare of feathers.
		col = mix(col, col * 1.9 + vec3(0.07, 0.035, 0.03), scar_m * 0.85);
		rough = mix(rough, 0.36, scar_m);
		height = mix(height, 0.0, scar_m);

		// Wounds appear as health drops.
		float w = fbm(p * 5.5 + vec3(3.0));
		float cut = 1.0 - damage * 0.52;
		float wound = smoothstep(cut, cut + 0.06, w) * step(0.001, damage);
		col = mix(col, vec3(0.24, 0.006, 0.006), wound * 0.92);
		rough = mix(rough, 0.22, wound);
	} else if (mask < 0.37) {
		col = vec3(0.30, 0.07, 0.07) * (0.65 + 0.5 * fbm(p * 24.0));
		rough = 0.22;
	} else if (mask < 0.62) {
		col = vec3(0.80, 0.74, 0.60) * (0.8 + 0.3 * fbm(p * 30.0));
		rough = 0.32;
	} else if (mask < 0.87) {
		col = vec3(0.06, 0.05, 0.045);
		rough = 0.3;
	} else {
		// Eye: iris with a vertical slit pupil facing outwards.
		float du = min(UV.x, 1.0 - UV.x);
		float slit = step(du, 0.045) * step(abs(UV.y - 0.5), 0.32);
		float iris = 1.0 - smoothstep(0.10, 0.30, length(vec2(du * 1.4, UV.y - 0.5)));
		col = mix(eye_color * 0.25, eye_color, iris);
		col = mix(col, vec3(0.005), slit);
		rough = 0.06;
		shine = eye_color * (1.0 - slit) * eye_glow * 1.8;
	}

	col = mix(col, vec3(1.0, 0.22, 0.16), flash * 0.55);
	ALBEDO = col * mix(0.7, 1.0, ao);
	ROUGHNESS = rough;
	SPECULAR = 0.45;
	EMISSION = shine;

	// Bump from the procedural height (no tangents needed).
	float fade = bump / (1.0 + dist * 0.12);
	if (fade > 0.0005) {
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(height);
		float dhdy = dFdy(height);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
		// Limit the tilt. Far away a scale is smaller than a pixel and the slope is noise,
		// which under a low hard light showed up as bright grit on the shaded side.
		vec3 tilt = fade * grad;
		float tilt_len = length(tilt);
		float tilt_max = 0.4 * abs(det);
		if (tilt_len > tilt_max) {
			tilt *= tilt_max / tilt_len;
		}
		vec3 bumped = abs(det) * NORMAL - tilt;
		if (dot(bumped, bumped) > 1e-12) {
			NORMAL = normalize(bumped);
		}
	}
}
