// Shared ground-cover / frond code. Included by grass.gdshader and frond.gdshader.
//
// "Wrapped" instancing: when wrap_size > 0 the MultiMesh is a fixed tile of instances
// that the vertex shader re-tiles around focus_pos (the player) and drops onto the
// baked height map, so the whole map gets ground cover from one small buffer.

uniform float wrap_size = 0.0;
uniform vec3 focus_pos = vec3(0.0);
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D splat_tex : filter_linear, repeat_disable;
uniform float world_size = 768.0;
uniform float grid_n = 385.0;
uniform float density_channel = 1.0;
uniform float fade_start = 28.0;
uniform float fade_end = 36.0;
uniform vec3 color_root : source_color = vec3(0.05, 0.09, 0.02);
uniform vec3 color_tip : source_color = vec3(0.30, 0.42, 0.12);
uniform float wind_strength = 0.12;
uniform float sway_height = 0.6;
uniform float bend_radius = 0.0;
uniform float up_normal = 0.0;
uniform float leaflets = 16.0;
// Set by the atmosphere: 1 is a normal breeze, higher is a storm.
global uniform float wind_gust;

varying float v_rand;
varying float v_height;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	mat3 basis = mat3(MODEL_MATRIX);
	float keep = 1.0;
	if (wrap_size > 0.0) {
		vec2 rel = origin.xz - focus_pos.xz;
		origin.xz -= wrap_size * floor(rel / wrap_size + 0.5);
		vec2 luv = (origin.xz / world_size + 0.5) * ((grid_n - 1.0) / grid_n) + 0.5 / grid_n;
		origin.y = textureLod(height_tex, luv, 0.0).r;
		vec4 splat = textureLod(splat_tex, luv, 0.0);
		float density = mix(splat.g, splat.b, step(1.5, density_channel));
		float d = distance(origin.xz, focus_pos.xz);
		float fade = 1.0 - smoothstep(fade_start, fade_end, d);
		float inside = step(max(abs(origin.x), abs(origin.z)), world_size * 0.5 - 2.0);
		keep = step(INSTANCE_CUSTOM.r, density) * fade * inside;
	}
	vec3 wp = origin + basis * VERTEX * keep;
	float hfac = clamp(VERTEX.y / sway_height, 0.0, 1.6);
	hfac *= hfac;
	float gust = sin(TIME * 0.6 + wp.x * 0.045 + wp.z * 0.037) * 0.5 + 0.5;
	vec2 wind = vec2(sin(TIME * 1.9 + wp.x * 0.43 + wp.z * 0.31), cos(TIME * 1.45 + wp.x * 0.27 - wp.z * 0.39));
	wp.xz += wind * wind_strength * wind_gust * (0.35 + gust) * hfac;
	if (bend_radius > 0.0) {
		vec2 away = origin.xz - focus_pos.xz;
		float ad = length(away) + 0.0001;
		float push = (1.0 - smoothstep(bend_radius * 0.3, bend_radius, ad)) * step(abs(origin.y - focus_pos.y), 1.5);
		wp.xz += (away / ad) * push * hfac * 0.55;
		wp.y -= push * hfac * 0.22;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	vec3 wn = normalize(basis * NORMAL);
	wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), up_normal));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	v_rand = INSTANCE_CUSTOM.g;
	v_height = UV.y;
}
