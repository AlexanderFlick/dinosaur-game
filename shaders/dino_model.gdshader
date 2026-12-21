shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Skin of a bought dinosaur model (see DinoModels): the model's own textures, plus what
// the game gives every animal: a tint from the customiser, wounds as health drops, the
// flash when hit, and eyes that shine at night. The per-animal values are instance
// uniforms, so every animal of a species shares one material.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
// Occlusion, roughness and metal in red, green and blue.
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
// Where the eyeball sits on the texture sheet: left, top, right, bottom.
uniform vec4 eye_rect = vec4(0.0);
// For markings and scars (dino_marks.gdshaderinc), from the rest pose that DinoModels
// bakes into CUSTOM0: where the snout tip is along the body, one over the body's length
// (negative: the models face +Z), one over its height, and how far along the hips are.
uniform vec4 mark_box = vec4(0.0, 1.0, 1.0, 0.45);

global uniform float eye_glow;

instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform vec3 eye_color : source_color = vec3(0.95, 0.62, 0.08);
instance uniform float damage = 0.0;
instance uniform float flash = 0.0;
// One animal's own marking (kind, how strong, size, seed), its colour, and its scars
// (where, and on which side). All zero for an animal with none.
instance uniform vec4 mark = vec4(0.0);
instance uniform vec3 mark_color : source_color = vec3(0.05, 0.04, 0.03);
instance uniform vec2 scars = vec2(0.0);

#include "res://shaders/dino_marks.gdshaderinc"

varying vec4 rest;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 7.3) * 0.3 + vnoise(p * 4.3 + 1.9) * 0.15;
}

void vertex() {
	rest = CUSTOM0;
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float in_eye = step(eye_rect.x, UV.x) * step(UV.x, eye_rect.z) * step(eye_rect.y, UV.y) * step(UV.y, eye_rect.w);

	// The eye keeps the texture's light and dark (so the pupil stays a slit) and takes
	// its colour from the customiser.
	vec3 eye = eye_color * dot(tex, vec3(0.3, 0.6, 0.1)) * 1.5;
	vec3 skin = tex * tint;
	float rough = orm.g;
	if (mark.x > 0.5 || scars.x > 0.5) {
		float len = abs(mark_box.y);
		float u = (rest.x == 0.0 && rest.y == 0.0 && rest.z == 0.0) ? -1.0 : dino_along((rest.z - mark_box.x) * mark_box.y, mark_box.w);
		float v = rest.y * mark_box.z;
		vec3 q = rest.xyz * len;
		// The marking keeps the hide's own light and dark, so scales still show through.
		float m = dino_mark(int(mark.x + 0.5), u, rest.w, abs(rest.x) * len, q, mark.z, mark.w) * mark.y;
		float shade = dot(tex, vec3(0.3, 0.6, 0.1));
		skin = mix(skin, mark_color * (0.45 + shade * 1.6), m);
		float sc = dino_scars(u, v, rest.w, rest.x, scars.x, scars.y);
		skin = mix(skin, skin * 1.9 + vec3(0.07, 0.035, 0.03), sc * 0.85);
		rough = mix(rough, 0.36, sc);
	}
	vec3 col = mix(skin, eye, in_eye);
	rough = mix(rough, 0.08, in_eye);

	// Wounds appear as health drops.
	float w = fbm(UV * 26.0 + vec2(3.0));
	float cut = 1.0 - damage * 0.52;
	float wound = smoothstep(cut, cut + 0.06, w) * step(0.001, damage) * (1.0 - in_eye);
	col = mix(col, vec3(0.24, 0.006, 0.006), wound * 0.92);
	rough = mix(rough, 0.22, wound);

	col = mix(col, vec3(1.0, 0.22, 0.16), flash * 0.55);
	ALBEDO = col;
	AO = orm.r;
	ROUGHNESS = rough;
	METALLIC = orm.b;
	SPECULAR = 0.45;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	EMISSION = eye * in_eye * eye_glow * 1.8;
}
