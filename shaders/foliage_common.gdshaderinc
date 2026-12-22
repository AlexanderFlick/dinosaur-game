// Shared ground-cover / frond code. Included by grass.gdshader and frond.gdshader.
// The wind itself (where the gusts are, how hard the mood blows) is wind_field.gdshaderinc.

#include "res://shaders/wind_field.gdshaderinc"
//
// Ground cover (cover = 1): Vegetation lays the plants out in cells around focus_pos (the
// player). Here each plant is dropped onto the baked height map, thinned by the kind of
// ground it stands on, and shrunk away towards the edge of the covered area.

uniform float cover = 0.0;
uniform vec3 focus_pos = vec3(0.0);
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D splat_tex : filter_linear, repeat_disable;
uniform float world_size = 768.0;
uniform float grid_n = 385.0;
uniform float density_channel = 1.0;
uniform float fade_start = 28.0;
uniform float fade_end = 36.0;
// Between these distances every other plant is dropped and the rest are widened to
// make up for it. Vegetation draws half the instances beyond thin_end to match.
uniform float thin_start = 100000.0;
uniform float thin_end = 100001.0;
uniform vec3 color_root : source_color = vec3(0.05, 0.09, 0.02);
uniform vec3 color_tip : source_color = vec3(0.30, 0.42, 0.12);
uniform float wind_strength = 0.12;
uniform float sway_height = 0.6;
uniform float bend_radius = 0.0;
uniform float up_normal = 0.0;
uniform float leaflets = 16.0;
// Grass only: how far blades lie over when a gust passes (radians at the tip, roughly).
uniform float flow = 0.0;
// Grass only: how much taller or shorter whole patches grow.
uniform float patch_height = 0.0;
// How hard the player is running: 0 at a trot, 1 at a full sprint (RaptorPlayer sets it).
global uniform float rush;

varying float v_rand;
varying float v_height;
varying float v_gust;
varying float v_patch;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	mat3 basis = mat3(MODEL_MATRIX);
	float keep = 1.0;
	float widen = 0.0;
	if (cover > 0.5) {
		vec2 luv = (origin.xz / world_size + 0.5) * ((grid_n - 1.0) / grid_n) + 0.5 / grid_n;
		origin.y = textureLod(height_tex, luv, 0.0).r;
		vec4 splat = textureLod(splat_tex, luv, 0.0);
		float density = mix(splat.g, splat.b, step(1.5, density_channel));
		float d = distance(origin.xz, focus_pos.xz);
		float fade = 1.0 - smoothstep(fade_start, fade_end, d);
		float inside = step(max(abs(origin.x), abs(origin.z)), world_size * 0.5 - 2.0);
		float thin = smoothstep(thin_start, thin_end, d);
		float kept = step(INSTANCE_CUSTOM.b, 1.0 - 0.5 * thin);
		widen = thin * 0.9;
		keep = step(INSTANCE_CUSTOM.r, density) * fade * inside * kept;
	}
	// UV2 (grass only) is each vertex's offset from the blade's midrib.
	vec3 local = basis * (VERTEX + vec3(UV2.x, 0.0, UV2.y) * widen) * keep;

	v_gust = 0.0;
	v_patch = 0.5;
	float lean = 0.0;
	vec3 wind3 = vec3(wind_dir.x, 0.0, wind_dir.y);
	// Every plant moves in its own time (INSTANCE_CUSTOM.a is a random number per plant),
	// and in grass every blade of a clump too (COLOR.r is a random number per blade;
	// COLOR.g is how freely it bends: 1 for a tall blade, less for the short ones under it).
	float own = INSTANCE_CUSTOM.a * 6.2832;
	// Even a still day moves things; a storm lays the grass flat.
	float force = wind_force();
	// Gusts: two layers of noise drifting downwind, broad fronts with ripples on them.
	vec2 layers = wind_layers(origin.xz);
	float ripple = layers.y;
	float field = smoothstep(0.36, 0.68, layers.x * 0.7 + ripple * 0.3);
	if (flow > 0.0) {
		float blade = COLOR.r;
		own += blade * 6.2832;
		float gust = field;
		// Waves rolling downwind through the field a few metres apart, as over water.
		// Noise bends their fronts so no two are alike, and they run in sets. Each blade
		// is a beat ahead of the wave or behind it.
		float along = dot(origin.xz, wind_dir);
		float warp = textureLod(wind_tex, origin.xz * 0.011 + vec2(0.11, 0.57), 0.0).r;
		float beat = (INSTANCE_CUSTOM.a - 0.5) * 1.1 + (blade - 0.5) * 1.5;
		float roll = sin(along * 0.52 - TIME * 3.3 + warp * 10.0 + beat) * 0.6
			+ sin(along * 1.25 - TIME * 5.4 + warp * 17.0 + 1.7 + beat) * 0.4;
		roll *= 0.35 + 0.65 * smoothstep(0.3, 0.65, ripple);
		// And it quivers while the wind has hold of it.
		float quiver = sin(TIME * (6.0 + 5.0 * blade) + own) * (0.035 + 0.1 * gust);
		// How far over this blade is right now: the gust, the wave riding on it, the quiver.
		float laid = 0.22 + 0.78 * gust + roll * 0.42 * (0.4 + 0.6 * gust) + quiver;
		v_gust = clamp(laid, 0.0, 1.25);
		v_patch = textureLod(wind_tex, origin.xz * 0.021 + vec2(0.63, 0.29), 0.0).r;
		local.y *= mix(1.0 - patch_height, 1.0 + patch_height * 0.6, smoothstep(0.3, 0.7, v_patch));
		// Lay the blade over, more towards the tip, keeping its length. A blade springing
		// back goes a little past upright. It swings across the wind as well.
		float h01 = clamp(VERTEX.y / sway_height, 0.0, 1.2) * COLOR.g;
		lean = clamp(flow * force * laid * h01, -0.3, 1.35);
		float swing = sin(TIME * (1.1 + 0.9 * blade) + own * 1.7) * 0.15 * force * h01;
		float y = local.y;
		local += wind3 * (sin(lean) * y) + vec3(-wind_dir.y, 0.0, wind_dir.x) * (sin(swing) * y);
		local.y = y * cos(lean) * cos(swing);
	}

	vec3 wp = origin + local;
	float hfac = clamp(VERTEX.y / sway_height, 0.0, 1.6);
	hfac *= hfac;
	vec2 wind = vec2(sin(TIME * 1.9 + wp.x * 0.43 + wp.z * 0.31 + own), cos(TIME * 1.45 + wp.x * 0.27 - wp.z * 0.39 + own * 1.3));
	if (flow > 0.0) {
		wp.xz += wind * wind_strength * force * (0.35 + field) * hfac * keep;
	} else {
		// A frond is held at its foot and free at its tip (UV.y runs along it), so the
		// crown of a tree fern stays on its trunk. It tosses, is pressed downwind and
		// dips a little when a gust is on it, each frond in its own time.
		float tip = UV.y * UV.y * 1.4;
		float mine = own + origin.x * 0.71 + origin.z * 0.93 + atan(VERTEX.z, VERTEX.x) * 2.0;
		vec2 toss = vec2(sin(TIME * 2.3 + mine), cos(TIME * 1.7 + mine * 1.3));
		float press = wind_strength * force * tip * keep;
		wp.xz += (wind * 0.5 + toss * 0.5) * press * (0.4 + 1.1 * field) + wind_dir * press * (0.15 + 0.7 * field);
		wp.y -= press * (0.05 + 0.3 * field) + sin(TIME * 2.9 + mine) * press * (0.2 + 0.3 * field);
	}
	if (bend_radius > 0.0) {
		// The plants part around the player. Running hard pushes a wider, flatter hollow.
		float reach = bend_radius * (1.0 + 1.4 * rush);
		vec2 away = origin.xz - focus_pos.xz;
		float ad = length(away) + 0.0001;
		float push = (1.0 - smoothstep(reach * 0.3, reach, ad)) * step(abs(origin.y - focus_pos.y), 1.5);
		wp.xz += (away / ad) * push * hfac * 0.55 * (1.0 + 0.5 * rush) * keep;
		wp.y -= push * hfac * 0.22 * (1.0 + 0.8 * rush) * keep;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	vec3 wn = normalize(basis * NORMAL);
	// Blades that are lying over face the sky, which is what makes a gust show.
	wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), clamp(up_normal + sin(lean) * 0.45, 0.0, 1.0)));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	v_rand = INSTANCE_CUSTOM.g;
	v_height = UV.y;
}
