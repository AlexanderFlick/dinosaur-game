shader_type sky;

// The whole sky, painted procedurally: an atmosphere gradient that glows towards the
// sun or moon, two cloud layers lit from the light's direction, far mountain ranges with
// a smoking volcano, stars, and lightning. Atmosphere.gd drives every uniform from the
// current mood. LIGHT0 is the scene's directional light (the sun, or the moon at night).

uniform vec3 zenith_color : source_color = vec3(0.09, 0.20, 0.42);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.60, 0.32);
uniform vec3 ground_color : source_color = vec3(0.08, 0.07, 0.06);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.55, 0.22);
uniform float halo = 1.0;
uniform float disc = 28.0;
uniform float disc_size = 0.032;
uniform float cover = 0.46;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.74, 0.52);
uniform vec3 cloud_dark : source_color = vec3(0.34, 0.26, 0.36);
uniform float cloud_drift = 0.004;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float stars = 0.0;
uniform float flash = 0.0;
uniform vec3 range_color : source_color = vec3(0.36, 0.26, 0.36);
uniform float range_haze = 0.55;
uniform float ember = 0.35;
uniform float volcano_azimuth = 2.79;

const float CRATER = 0.36;

float fbm(vec2 p) {
	float n = texture(noise_tex, p).r * 0.55;
	n += texture(noise_tex, p * 2.13 + vec2(0.31, 0.17)).r * 0.30;
	n += texture(noise_tex, p * 4.70 + vec2(0.73, 0.52)).r * 0.15;
	return n;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float up = clamp(h, 0.0, 1.0);
	vec3 sun_dir = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : vec3(0.0, 1.0, 0.0);
	float sd = max(dot(dir, sun_dir), 0.0);

	// Atmosphere: horizon to zenith, with a band of scattered light near the horizon
	// that is strongest in the direction of the sun.
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.36));
	float band = exp(-up * 7.0);
	col += sun_tint * band * (0.12 + 0.88 * pow(sd, 2.5)) * 0.5 * halo;
	col += sun_tint * (pow(sd, 10.0) * 0.28 + pow(sd, 90.0) * 0.85) * halo;
	if (h < 0.0) {
		col = mix(col, ground_color, smoothstep(0.0, -0.25, h));
	}

	if (AT_CUBEMAP_PASS) {
		// Ambient light and reflections only need the broad colours.
		vec3 overcast = mix(cloud_dark, cloud_lit, 0.45);
		col = mix(col, overcast, cover * 0.55 * smoothstep(0.0, 0.3, up));
		col += vec3(0.75, 0.85, 1.0) * flash * 0.6;
		COLOR = col;
	} else {
		// Stars.
		if (stars > 0.001 && h > 0.0) {
			vec3 cell = dir * 170.0;
			vec3 id = floor(cell);
			float rnd = fract(sin(dot(id, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float point = 1.0 - smoothstep(0.0, 0.34, length(fract(cell) - 0.5));
			float twinkle = 0.7 + 0.3 * sin(TIME * 2.3 + rnd * 40.0);
			col += vec3(0.85, 0.92, 1.0) * step(0.985, rnd) * point * twinkle * stars * smoothstep(0.02, 0.3, h) * 2.2;
		}

		// Sun or moon.
		float ang = acos(clamp(dot(dir, sun_dir), -1.0, 1.0));
		float body = 1.0 - smoothstep(disc_size * 0.9, disc_size * 1.08, ang);
		float mottled = 0.82 + 0.18 * texture(noise_tex, dir.xy * 5.0 + dir.zx * 3.0).r;
		col += LIGHT0_COLOR * body * disc * mottled;

		// Clouds. Drawn before the mountains so that the ranges and the volcano stand in
		// front of them.
		if (h > -0.01) {
			float fade = smoothstep(0.0, 0.2, h);
			// High, thin streaks.
			vec2 uv_hi = dir.xz / (h + 0.4);
			float streak = texture(noise_tex, vec2(uv_hi.x * 0.05 + TIME * cloud_drift * 0.25, uv_hi.y * 0.21)).r;
			float wisps = smoothstep(0.52, 0.92, streak) * (0.18 + 0.3 * cover) * fade;
			vec3 wisp_col = mix(cloud_lit, cloud_lit + sun_tint * 0.6, pow(sd, 4.0));
			col = mix(col, wisp_col, wisps);

			// Heavier, lower layer with a cheap light march towards the sun.
			vec2 uv = dir.xz / (h + 0.16);
			vec2 wind = vec2(TIME * cloud_drift, TIME * cloud_drift * 0.4);
			float n = fbm(uv * 0.16 + wind) * 0.84 + texture(noise_tex, uv * 0.9 + wind * 3.0).r * 0.16;
			float threshold = mix(0.80, 0.20, cover);
			float dens = smoothstep(threshold, threshold + 0.24, n);
			vec2 to_sun = sun_dir.xz / max(length(sun_dir.xz), 0.001);
			float n_sun = fbm((uv + to_sun * 0.9) * 0.16 + wind);
			float light = clamp(1.0 - dens * 0.72 + (n - n_sun) * 2.4, 0.0, 1.0);
			vec3 cloud = mix(cloud_dark, cloud_lit, light);
			// Bright rims where thin cloud sits in front of the sun.
			cloud += sun_tint * pow(sd, 5.0) * (1.0 - dens) * 1.6 * halo;
			cloud = mix(horizon_color, cloud, smoothstep(0.02, 0.32, h));
			cloud += vec3(0.75, 0.86, 1.0) * flash * (0.35 + dens * 1.6);
			col = mix(col, cloud, dens * fade);
		}
		// Far ranges, read from the noise texture around the compass so they wrap cleanly.
		float az = atan(dir.x, dir.z);
		float a01 = az / 6.2831853 + 0.5;
		float rel = atan(sin(az - volcano_azimuth), cos(az - volcano_azimuth));
		float cone = 0.44 * pow(max(1.0 - abs(rel) / 0.5, 0.0), 1.25);
		cone *= 0.93 + 0.14 * texture(noise_tex, vec2(rel * 1.7, 0.9)).r;
		cone = min(cone, CRATER + 0.012 * texture(noise_tex, vec2(rel * 3.0, 0.4)).r);
		float back = 0.07 + 0.17 * texture(noise_tex, vec2(a01 * 3.0, 0.21)).r + 0.04 * texture(noise_tex, vec2(a01 * 13.0, 0.63)).r;
		back = max(back, cone);
		float front = 0.035 + 0.10 * texture(noise_tex, vec2(a01 * 5.0, 0.77)).r + 0.025 * texture(noise_tex, vec2(a01 * 21.0, 0.35)).r;
		if (h < back + 0.004 && h > -0.06) {
			float m = 1.0 - smoothstep(back - 0.002, back + 0.003, h);
			vec3 far_col = mix(range_color, horizon_color, range_haze);
			// Light catches the flank that faces the sun, and haze swallows the foot.
			float flank = texture(noise_tex, vec2(a01 * 9.0, h * 4.0)).r;
			far_col += sun_tint * flank * pow(sd, 1.5) * 0.22 * halo;
			float snow = smoothstep(0.185, 0.235, h + flank * 0.03) * (1.0 - step(0.001, cone - h + 0.02) * step(abs(rel), 0.5));
			far_col = mix(far_col, mix(cloud_dark, cloud_lit, 0.75), snow * 0.7);
			far_col = mix(far_col, horizon_color, (1.0 - smoothstep(0.0, back, h)) * 0.45);
			// The volcano stands nearer than the ranges, so it stays a darker shape with
			// only its foot lost in the haze.
			float on_cone = (1.0 - smoothstep(cone - 0.004, cone + 0.002, h)) * mix(0.35, 0.8, smoothstep(0.02, 0.22, h));
			far_col = mix(far_col, range_color * 0.7 + sun_tint * flank * pow(sd, 1.5) * 0.1, on_cone);
			// Lava runs down from the crater in streams that fan out from the summit.
			float fan = rel / max(CRATER + 0.05 - h, 0.02);
			float streams = smoothstep(0.64, 0.78, texture(noise_tex, vec2(fan * 0.33 + 0.37, 0.52)).r);
			float broken = 0.45 + 0.55 * texture(noise_tex, vec2(rel * 9.0, h * 7.0 - TIME * 0.006)).r;
			float lava = on_cone * streams * broken * smoothstep(0.17, CRATER, h) * step(abs(rel), 0.3);
			far_col += vec3(1.0, 0.28, 0.05) * lava * ember * 2.2;
			col = mix(col, far_col, m);
		}
		if (h < front + 0.003 && h > -0.06) {
			float m2 = 1.0 - smoothstep(front - 0.002, front + 0.003, h);
			vec3 near_col = mix(range_color * 0.55, horizon_color, range_haze * 0.45);
			near_col = mix(near_col, horizon_color, (1.0 - smoothstep(0.0, front, h)) * 0.3);
			col = mix(col, near_col, m2);
		}

		// Volcano: glow in the crater and a plume that leans downwind.
		float ph = h - CRATER;
		if (abs(rel) < 0.9 && ph > -0.02 && ph < 0.55) {
			float width = 0.03 + ph * 0.30;
			float x = (rel - ph * 0.85) / width;
			float column = exp(-x * x * 1.5) * smoothstep(-0.015, 0.03, ph) * (1.0 - smoothstep(0.28, 0.55, ph));
			float churn = texture(noise_tex, vec2(rel * 1.6 - TIME * 0.004, ph * 2.4 - TIME * 0.016)).r;
			float smoke = clamp(column * smoothstep(0.2, 0.62, churn + column * 0.4), 0.0, 1.0);
			vec3 smoke_col = mix(cloud_dark * 0.5, cloud_lit * 0.6, clamp(churn * 1.3 - 0.35 + pow(sd, 2.0) * 0.35, 0.0, 1.0));
			smoke_col += vec3(1.0, 0.30, 0.06) * ember * exp(-max(ph, 0.0) * 20.0) * 2.2;
			col = mix(col, smoke_col, smoke * 0.94);
			col += vec3(1.0, 0.33, 0.07) * ember * exp(-rel * rel * 700.0) * exp(-abs(ph) * 55.0) * 3.0;
		}

		col += vec3(0.6, 0.7, 0.9) * flash * 0.25;
		COLOR = col;
	}
}
