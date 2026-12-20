class_name Atmosphere
extends Node3D
## Sky, light, fog and weather.
##
## Everything about the air is described by a "mood": a flat set of numbers and colours
## (see MOODS). The game is always showing a blend of two moods. By default it drifts
## through them on a slow cycle; a fixed mood can be chosen in the settings, and the
## "next_mood" action (M) jumps to the next one.
##
## To add a mood, copy an entry in MOODS and change the values. Every key must be present
## in every mood, because moods are blended key by key.

signal mood_changed(mood_name: String)

const BLEND_SECONDS := 26.0
const HOLD_SECONDS := 150.0
## Compass bearing of the volcano, in radians (0 is +Z, a quarter turn is +X).
const VOLCANO_AZIMUTH := 2.79

const MOODS: Array[Dictionary] = [
	{
		"name": "Golden hour",
		"sun_elev": 13.0, "sun_azim": 215.0, "sun_color": Color(1.0, 0.66, 0.38), "sun_energy": 2.3,
		"disc": 26.0, "disc_size": 0.032, "halo": 0.6,
		"zenith": Color(0.08, 0.17, 0.40), "horizon": Color(0.98, 0.60, 0.32), "sun_tint": Color(1.0, 0.55, 0.22),
		"cover": 0.46, "cloud_lit": Color(1.0, 0.74, 0.52), "cloud_dark": Color(0.34, 0.26, 0.36), "cloud_drift": 0.004,
		"stars": 0.0, "ember": 0.35, "range_color": Color(0.36, 0.26, 0.36), "range_haze": 0.55,
		"ambient": 1.7, "fog_color": Color(0.95, 0.62, 0.40), "fog_density": 0.0013, "fog_low": 0.008, "sun_scatter": 0.25,
		"vol_density": 0.0030, "vol_albedo": Color(1.0, 0.82, 0.62), "vol_aniso": 0.75,
		"exposure": 1.0, "contrast": 1.08, "saturation": 1.12, "glow": 0.6,
		"grade_shadow": Color(0.0, 0.012, 0.045), "grade_high": Color(1.0, 0.96, 0.88),
		"lightning": 0.0, "wind": 1.0, "eye_glow": 0.0,
		"mote_color": Color(1.0, 0.80, 0.50), "mote_amount": 0.6,
		"fill": Color(0.42, 0.46, 0.66),
	},
	{
		"name": "Ember dusk",
		"sun_elev": 6.0, "sun_azim": 232.0, "sun_color": Color(1.0, 0.50, 0.28), "sun_energy": 1.9,
		"disc": 20.0, "disc_size": 0.042, "halo": 0.55,
		"zenith": Color(0.045, 0.05, 0.22), "horizon": Color(0.80, 0.36, 0.20), "sun_tint": Color(1.0, 0.36, 0.14),
		"cover": 0.55, "cloud_lit": Color(1.0, 0.56, 0.40), "cloud_dark": Color(0.17, 0.11, 0.26), "cloud_drift": 0.005,
		"stars": 0.3, "ember": 1.2, "range_color": Color(0.12, 0.08, 0.18), "range_haze": 0.35,
		"ambient": 1.9, "fog_color": Color(0.36, 0.22, 0.34), "fog_density": 0.0015, "fog_low": 0.010, "sun_scatter": 0.22,
		"vol_density": 0.0028, "vol_albedo": Color(0.80, 0.62, 0.70), "vol_aniso": 0.8,
		"exposure": 1.15, "contrast": 1.12, "saturation": 0.98, "glow": 0.8,
		"grade_shadow": Color(0.01, 0.0, 0.07), "grade_high": Color(1.0, 0.93, 0.86),
		"lightning": 0.0, "wind": 0.8, "eye_glow": 0.4,
		"mote_color": Color(1.0, 0.45, 0.20), "mote_amount": 0.6,
		"fill": Color(0.30, 0.24, 0.56),
	},
	{
		"name": "Moonlit",
		"sun_elev": 40.0, "sun_azim": 60.0, "sun_color": Color(0.56, 0.68, 1.0), "sun_energy": 0.85,
		"disc": 2.4, "disc_size": 0.05, "halo": 0.25,
		"zenith": Color(0.006, 0.012, 0.045), "horizon": Color(0.04, 0.075, 0.14), "sun_tint": Color(0.45, 0.60, 1.0),
		"cover": 0.4, "cloud_lit": Color(0.30, 0.38, 0.55), "cloud_dark": Color(0.02, 0.03, 0.06), "cloud_drift": 0.003,
		"stars": 1.0, "ember": 1.6, "range_color": Color(0.045, 0.06, 0.12), "range_haze": 0.4,
		"ambient": 4.2, "fog_color": Color(0.05, 0.09, 0.18), "fog_density": 0.0020, "fog_low": 0.012, "sun_scatter": 0.2,
		"vol_density": 0.0032, "vol_albedo": Color(0.50, 0.65, 1.0), "vol_aniso": 0.6,
		"exposure": 1.6, "contrast": 1.10, "saturation": 0.85, "glow": 0.9,
		"grade_shadow": Color(0.0, 0.01, 0.04), "grade_high": Color(0.88, 0.95, 1.0),
		"lightning": 0.0, "wind": 0.7, "eye_glow": 1.0,
		"mote_color": Color(0.70, 1.0, 0.40), "mote_amount": 0.5,
		"fill": Color(0.16, 0.26, 0.56),
	},
	{
		"name": "Misty dawn",
		"sun_elev": 7.0, "sun_azim": 35.0, "sun_color": Color(1.0, 0.80, 0.68), "sun_energy": 1.5,
		"disc": 12.0, "disc_size": 0.034, "halo": 0.7,
		"zenith": Color(0.30, 0.42, 0.58), "horizon": Color(0.88, 0.74, 0.68), "sun_tint": Color(1.0, 0.72, 0.55),
		"cover": 0.3, "cloud_lit": Color(1.0, 0.86, 0.80), "cloud_dark": Color(0.50, 0.50, 0.60), "cloud_drift": 0.003,
		"stars": 0.05, "ember": 0.2, "range_color": Color(0.50, 0.50, 0.60), "range_haze": 0.8,
		"ambient": 1.4, "fog_color": Color(0.80, 0.76, 0.76), "fog_density": 0.0048, "fog_low": 0.05, "sun_scatter": 0.3,
		"vol_density": 0.011, "vol_albedo": Color(0.95, 0.92, 0.92), "vol_aniso": 0.7,
		"exposure": 0.95, "contrast": 0.98, "saturation": 0.92, "glow": 0.7,
		"grade_shadow": Color(0.03, 0.03, 0.045), "grade_high": Color(1.0, 0.97, 0.95),
		"lightning": 0.0, "wind": 0.5, "eye_glow": 0.0,
		"mote_color": Color(1.0, 0.95, 0.85), "mote_amount": 0.35,
		"fill": Color(0.62, 0.64, 0.74),
	},
	{
		"name": "Storm light",
		"sun_elev": 14.0, "sun_azim": 300.0, "sun_color": Color(1.0, 0.92, 0.76), "sun_energy": 1.05,
		"disc": 9.0, "disc_size": 0.03, "halo": 0.5,
		"zenith": Color(0.06, 0.075, 0.105), "horizon": Color(0.34, 0.36, 0.38), "sun_tint": Color(1.0, 0.90, 0.66),
		"cover": 0.9, "cloud_lit": Color(0.58, 0.58, 0.60), "cloud_dark": Color(0.06, 0.07, 0.10), "cloud_drift": 0.012,
		"stars": 0.0, "ember": 0.6, "range_color": Color(0.10, 0.12, 0.14), "range_haze": 0.5,
		"ambient": 1.5, "fog_color": Color(0.22, 0.26, 0.31), "fog_density": 0.0020, "fog_low": 0.015, "sun_scatter": 0.15,
		"vol_density": 0.003, "vol_albedo": Color(0.50, 0.55, 0.62), "vol_aniso": 0.35,
		"exposure": 0.98, "contrast": 1.15, "saturation": 0.85, "glow": 0.5,
		"grade_shadow": Color(0.0, 0.012, 0.035), "grade_high": Color(0.97, 0.98, 1.0),
		"lightning": 1.0, "wind": 2.4, "eye_glow": 0.15,
		"mote_color": Color(0.70, 0.75, 0.70), "mote_amount": 0.3,
		"fill": Color(0.34, 0.40, 0.50),
	},
]

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var water: MeshInstance3D
var sky_mat: ShaderMaterial
var motes: GPUParticles3D
var mood_index := 0

var _from: Dictionary = {}
var _to: Dictionary = {}
var _now: Dictionary = {}
var _blend := 1.0
var _blend_rate := 1.0 / BLEND_SECONDS
var _hold := 0.0
var _quality := 2
var _strike_in := 6.0
var _strike_t := 10.0
var _flash := 0.0
var _grade := Gradient.new()
var _mote_mat: StandardMaterial3D


static func mood_names() -> PackedStringArray:
	var out := PackedStringArray()
	for m in MOODS:
		out.append(String(m["name"]))
	return out


func build(terrain: Terrain) -> void:
	_build_sky()
	_build_sun()
	_build_water(terrain)
	_build_motes()
	_quality = int(Game.settings["quality"])
	var fixed := int(Game.settings.get("mood", -1))
	mood_index = clampi(fixed, 0, MOODS.size() - 1) if fixed >= 0 else 0
	_from = MOODS[mood_index]
	_to = MOODS[mood_index]
	_now = MOODS[mood_index].duplicate()
	_blend = 1.0
	apply_quality(_quality)
	_apply()


# --------------------------------------------------------------------------- moods

func current_name() -> String:
	return String(MOODS[mood_index]["name"])


## Start blending towards a mood. `seconds` <= 0 switches at once.
func set_mood(index: int, seconds: float = BLEND_SECONDS) -> void:
	index = posmod(index, MOODS.size())
	_from = _now.duplicate()
	_to = MOODS[index]
	mood_index = index
	_hold = 0.0
	if seconds <= 0.0:
		_blend = 1.0
		_now = _to.duplicate()
		_apply()
	else:
		_blend = 0.0
		_blend_rate = 1.0 / seconds
	mood_changed.emit(current_name())


func next_mood(seconds: float = 6.0) -> void:
	set_mood(mood_index + 1, seconds)


## Follow the setting: -1 cycles, anything else holds that mood.
func follow_setting() -> void:
	var fixed := int(Game.settings.get("mood", -1))
	if fixed >= 0 and fixed != mood_index:
		set_mood(fixed, 6.0)


func _process(delta: float) -> void:
	var cycling := int(Game.settings.get("mood", -1)) < 0
	if _blend < 1.0:
		_blend = minf(_blend + delta * _blend_rate, 1.0)
		var k := _blend * _blend * (3.0 - 2.0 * _blend)
		for key: String in _to.keys():
			var a: Variant = _from[key]
			var b: Variant = _to[key]
			if a is Color:
				_now[key] = (a as Color).lerp(b, k)
			elif a is float:
				if key == "sun_azim":
					_now[key] = rad_to_deg(lerp_angle(deg_to_rad(a), deg_to_rad(b), k))
				else:
					_now[key] = lerpf(a, b, k)
			else:
				_now[key] = b
		_apply()
	elif cycling:
		_hold += delta
		if _hold >= HOLD_SECONDS:
			set_mood(mood_index + 1)

	_lightning(delta)
	var cam := get_viewport().get_camera_3d()
	if cam != null and motes.visible:
		motes.global_position = cam.global_position + Vector3.UP * 1.5


func _lightning(delta: float) -> void:
	var storm := float(_now["lightning"])
	_strike_t += delta
	if storm > 0.5:
		_strike_in -= delta
		if _strike_in <= 0.0:
			_strike_in = randf_range(4.0, 12.0)
			_strike_t = 0.0
	# A strike is three quick pulses, like a real flash.
	var f := 0.0
	for pulse: Array in [[0.0, 1.0], [0.11, 0.55], [0.19, 0.9]]:
		var since := _strike_t - float(pulse[0])
		if since >= 0.0:
			f = maxf(f, float(pulse[1]) * exp(-since * 17.0))
	if f < 0.003 and _flash < 0.003:
		return
	_flash = f
	sky_mat.set_shader_parameter("flash", _flash)
	env.ambient_light_energy = float(_now["ambient"]) + _flash * 4.0
	sun.light_energy = float(_now["sun_energy"]) + _flash * 1.5


func _apply() -> void:
	var m := _now
	var elev := deg_to_rad(float(m["sun_elev"]))
	var azim := deg_to_rad(float(m["sun_azim"]))
	sun.rotation = Vector3(-elev, azim, 0.0)
	sun.light_color = m["sun_color"]
	sun.light_energy = float(m["sun_energy"])

	sky_mat.set_shader_parameter("zenith_color", m["zenith"])
	sky_mat.set_shader_parameter("horizon_color", m["horizon"])
	sky_mat.set_shader_parameter("sun_tint", m["sun_tint"])
	sky_mat.set_shader_parameter("halo", m["halo"])
	sky_mat.set_shader_parameter("disc", m["disc"])
	sky_mat.set_shader_parameter("disc_size", m["disc_size"])
	sky_mat.set_shader_parameter("cover", m["cover"])
	sky_mat.set_shader_parameter("cloud_lit", m["cloud_lit"])
	sky_mat.set_shader_parameter("cloud_dark", m["cloud_dark"])
	sky_mat.set_shader_parameter("cloud_drift", m["cloud_drift"])
	sky_mat.set_shader_parameter("stars", m["stars"])
	sky_mat.set_shader_parameter("ember", m["ember"])
	sky_mat.set_shader_parameter("range_color", m["range_color"])
	sky_mat.set_shader_parameter("range_haze", m["range_haze"])

	env.ambient_light_energy = float(m["ambient"])
	env.ambient_light_color = m["fill"]
	env.fog_light_color = m["fog_color"]
	env.fog_density = float(m["fog_density"])
	env.fog_height_density = float(m["fog_low"])
	env.fog_sun_scatter = float(m["sun_scatter"])
	env.volumetric_fog_density = float(m["vol_density"])
	env.volumetric_fog_albedo = m["vol_albedo"]
	env.volumetric_fog_anisotropy = float(m["vol_aniso"])
	env.tonemap_exposure = float(m["exposure"])
	env.adjustment_contrast = float(m["contrast"])
	env.adjustment_saturation = float(m["saturation"])
	env.glow_intensity = float(m["glow"])
	_grade.set_color(0, m["grade_shadow"])
	_grade.set_color(1, m["grade_high"])

	RenderingServer.global_shader_parameter_set("eye_glow", float(m["eye_glow"]))
	RenderingServer.global_shader_parameter_set("wind_gust", float(m["wind"]))

	var mc: Color = m["mote_color"]
	_mote_mat.albedo_color = Color(mc.r, mc.g, mc.b, clampf(float(m["mote_amount"]), 0.0, 1.0))
	# Fireflies and embers glow; daytime dust only catches the light.
	_mote_mat.emission = mc
	_mote_mat.emission_energy_multiplier = 0.6 + float(m["eye_glow"]) * 3.0


# --------------------------------------------------------------------------- construction

func _build_sky() -> void:
	var n := FastNoiseLite.new()
	n.seed = 77
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.frequency = 0.008
	var noise_tex := NoiseTexture2D.new()
	noise_tex.width = 512
	noise_tex.height = 512
	noise_tex.seamless = true
	noise_tex.generate_mipmaps = true
	noise_tex.noise = n

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("noise_tex", noise_tex)
	sky_mat.set_shader_parameter("volcano_azimuth", VOLCANO_AZIMUTH)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Shadows are filled partly by the sky and partly by each mood's own fill colour,
	# which is what sets a warm key light against cool shade.
	env.ambient_light_sky_contribution = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0

	env.fog_enabled = true
	env.fog_light_energy = 1.0
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.08
	env.fog_height = -4.0

	env.glow_enabled = true
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Colour grade: a ramp that tints the shadows one way and the highlights another.
	_grade.set_offset(0, 0.0)
	_grade.set_offset(1, 1.0)
	var grade_tex := GradientTexture1D.new()
	grade_tex.gradient = _grade
	grade_tex.width = 64
	env.adjustment_enabled = true
	env.adjustment_color_correction = grade_tex

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_angular_distance = 0.8
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.3
	sun.shadow_opacity = 0.94
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)


func _build_water(terrain: Terrain) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(Terrain.SIZE * 1.6, Terrain.SIZE * 1.6)
	var wn := FastNoiseLite.new()
	wn.seed = 5
	wn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wn.fractal_type = FastNoiseLite.FRACTAL_FBM
	wn.fractal_octaves = 4
	wn.frequency = 0.02
	var wave := NoiseTexture2D.new()
	wave.width = 512
	wave.height = 512
	wave.seamless = true
	wave.as_normal_map = true
	wave.bump_strength = 5.0
	wave.generate_mipmaps = true
	wave.noise = wn
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mat.set_shader_parameter("wave_n", wave)
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = mat
	water.position = Vector3(0.0, Terrain.WATER_LEVEL, 0.0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(water)
	terrain.set_meta("water", water)


## Drifting specks around the camera: dust in the sun, embers at dusk, fireflies at night.
func _build_motes() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20.0, 4.5, 20.0)
	pm.direction = Vector3(1.0, 0.2, 0.3)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3(0.0, 0.03, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.turbulence_noise_scale = 3.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp

	var dot := Gradient.new()
	dot.set_color(0, Color(1, 1, 1, 1))
	dot.set_color(1, Color(1, 1, 1, 0))
	var dot_tex := GradientTexture2D.new()
	dot_tex.gradient = dot
	dot_tex.fill = GradientTexture2D.FILL_RADIAL
	dot_tex.fill_from = Vector2(0.5, 0.5)
	dot_tex.fill_to = Vector2(0.5, 0.0)
	dot_tex.width = 32
	dot_tex.height = 32
	_mote_mat = StandardMaterial3D.new()
	_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mote_mat.albedo_texture = dot_tex
	_mote_mat.vertex_color_use_as_albedo = true
	_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_mote_mat.billboard_keep_scale = true
	_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_mote_mat.emission_enabled = true
	_mote_mat.disable_receive_shadows = true
	_mote_mat.disable_fog = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.045)
	quad.material = _mote_mat

	motes = GPUParticles3D.new()
	motes.name = "Motes"
	motes.amount = 320
	motes.lifetime = 9.0
	motes.preprocess = 9.0
	motes.local_coords = false
	motes.process_material = pm
	motes.draw_pass_1 = quad
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	motes.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(motes)


## 0 = Low, 1 = Medium, 2 = High, 3 = Ultra.
func apply_quality(q: int) -> void:
	q = clampi(q, 0, 3)
	_quality = q
	env.ssao_enabled = q >= 1
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssil_enabled = q >= 3
	env.sdfgi_enabled = q >= 3
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_use_occlusion = true
	env.volumetric_fog_enabled = q >= 2
	env.volumetric_fog_length = 140.0
	# Let the sky show through the fog: the skyline is the point of it.
	env.volumetric_fog_sky_affect = 0.7
	env.volumetric_fog_detail_spread = 2.5
	env.volumetric_fog_gi_inject = 0.4
	env.volumetric_fog_ambient_inject = 0.3
	env.glow_enabled = q >= 1
	motes.visible = q >= 1
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [90.0, 150.0, 220.0, 280.0][q]
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		vp.scaling_3d_scale = [0.75, 1.0, 1.0, 1.0][q]
