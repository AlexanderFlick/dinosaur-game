shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Ground shader. Everything is procedural: the layers are blended from the baked
// biome map, the slope and the height above the water, and broken up with noise.

uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float world_size = 768.0;
uniform float grid_n = 385.0;
uniform float water_level = 0.0;

uniform vec3 grass_lush : source_color = vec3(0.12, 0.20, 0.05);
uniform vec3 grass_dry : source_color = vec3(0.25, 0.26, 0.09);
uniform vec3 soil_col : source_color = vec3(0.24, 0.17, 0.10);
uniform vec3 litter_col : source_color = vec3(0.17, 0.12, 0.07);
uniform vec3 rock_col : source_color = vec3(0.36, 0.33, 0.29);
uniform vec3 rock_dark : source_color = vec3(0.17, 0.15, 0.14);
uniform vec3 sand_col : source_color = vec3(0.46, 0.39, 0.27);
uniform vec3 mud_col : source_color = vec3(0.14, 0.11, 0.08);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float tri_noise(vec3 p, vec3 n, float scale) {
	vec3 w = abs(n);
	w = w * w * w;
	w /= (w.x + w.y + w.z);
	float x = texture(noise_a, p.zy * scale).r;
	float y = texture(noise_a, p.xz * scale).r;
	float z = texture(noise_a, p.xy * scale).r;
	return x * w.x + y * w.y + z * w.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 suv = (wpos.xz / world_size + 0.5) * ((grid_n - 1.0) / grid_n) + 0.5 / grid_n;
	vec4 splat = texture(splat_tex, suv);
	float dist = length(VERTEX);

	float n_lo = texture(noise_a, wpos.xz * 0.0045).r;
	float n_mid = texture(noise_a, wpos.xz * 0.031 + vec2(0.37, 0.11)).r;
	float n_hi = texture(noise_a, wpos.xz * 0.23).r;
	float n_micro = texture(noise_a, wpos.xz * 1.3).r;
	float micro_fade = 1.0 - smoothstep(12.0, 45.0, dist);

	float slope = 1.0 - n.y;
	float forest = splat.r;

	// Ground cover colour.
	vec3 grass = mix(grass_dry, grass_lush, smoothstep(0.3, 0.72, n_lo * 0.6 + n_mid * 0.5));
	grass *= 0.72 + 0.56 * n_hi;
	// Close by, where blades stand on it, the ground is the dark thatch at their feet,
	// so that what shows between them reads as more grass in shade and not as soil. Far
	// off, beyond where blades are drawn, it keeps the colour of the field seen from above.
	float under = 1.0 - smoothstep(34.0, 54.0, dist);
	grass = mix(grass, grass * vec3(0.42, 0.52, 0.42), under);
	vec3 litter = litter_col * (0.6 + 0.8 * n_hi);
	vec3 soil = soil_col * (0.65 + 0.7 * n_mid);
	vec3 col = mix(grass, litter, smoothstep(0.25, 0.85, forest + (n_mid - 0.5) * 0.5));
	// Bare patches where the cover map is thin.
	float bare = (1.0 - splat.g) * (1.0 - forest) * smoothstep(0.35, 0.65, n_mid + n_hi * 0.3);
	col = mix(col, soil * mix(1.0, 0.75, under), bare * 0.8);

	// Shoreline: wet sand, then dark mud under the water.
	float h = wpos.y - water_level + (n_mid - 0.5) * 0.7;
	float shore = 1.0 - smoothstep(0.15, 1.5, h);
	vec3 sand = sand_col * (0.75 + 0.5 * n_hi);
	col = mix(col, sand, shore);
	float wet = 1.0 - smoothstep(-0.05, 0.45, wpos.y - water_level);
	col = mix(col, mud_col * (0.7 + 0.6 * n_hi), wet * 0.75);

	// Rock on steep ground.
	float rn = tri_noise(wpos, n, 0.11);
	float rn2 = tri_noise(wpos, n, 0.55);
	float rock_w = smoothstep(0.14, 0.30, slope + (n_mid - 0.5) * 0.12);
	vec3 rock = mix(rock_dark, rock_col, smoothstep(0.25, 0.75, rn * 0.65 + rn2 * 0.35));
	// Horizontal strata on cliffs.
	rock *= 1.0 - 0.15 * (0.5 + 0.5 * sin(wpos.y * 2.2 + rn * 9.0)) * (1.0 - smoothstep(60.0, 160.0, dist));
	col = mix(col, rock, rock_w);

	// Snow on the high crests of the mountain ring.
	float snow = smoothstep(58.0, 80.0, wpos.y + (n_mid - 0.5) * 34.0) * (1.0 - smoothstep(0.34, 0.62, slope));
	col = mix(col, vec3(0.86, 0.89, 0.94), snow);

	col *= mix(1.0, 0.8 + 0.4 * n_micro, micro_fade);
	ALBEDO = col;
	ROUGHNESS = mix(mix(mix(0.93, 0.82, rock_w), 0.35, wet * 0.8), 0.6, snow);
	SPECULAR = 0.35;

	// World-space detail normal from two scales of the cellular normal map.
	vec3 d1 = texture(noise_n, wpos.xz * 0.19).xyz * 2.0 - 1.0;
	vec3 d2 = texture(noise_n, wpos.xz * 0.9 + vec2(0.5, 0.2)).xyz * 2.0 - 1.0;
	vec2 dn = d1.xy * (0.45 + 0.5 * rock_w) + d2.xy * 0.4 * micro_fade;
	dn *= 1.0 - wet * 0.6;
	vec3 wn = normalize(n + vec3(dn.x, 0.0, dn.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	AO = mix(1.0, 0.72, forest * 0.8);
}
