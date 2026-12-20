class_name Atmosphere
extends Node3D
## Sky, sun, fog, post-processing and the water surface. Quality presets live here.

var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var water: MeshInstance3D


func build(terrain: Terrain) -> void:
	_build_sky()
	_build_sun()
	_build_water(terrain)
	apply_quality(int(Game.settings["quality"]))


func _build_sky() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.36, 0.62)
	sky_mat.sky_horizon_color = Color(0.72, 0.74, 0.72)
	sky_mat.sky_curve = 0.11
	sky_mat.ground_horizon_color = Color(0.62, 0.62, 0.56)
	sky_mat.ground_bottom_color = Color(0.16, 0.15, 0.12)
	sky_mat.sun_angle_max = 28.0
	sky_mat.sun_curve = 0.12
	# Soft cloud cover from a noise texture.
	var cn := FastNoiseLite.new()
	cn.seed = 77
	cn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cn.fractal_type = FastNoiseLite.FRACTAL_FBM
	cn.fractal_octaves = 5
	cn.frequency = 0.006
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 1))
	grad.set_color(1, Color(1, 1, 1, 1))
	grad.set_offset(0, 0.46)
	grad.set_offset(1, 0.86)
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	clouds.noise = cn
	clouds.color_ramp = grad
	sky_mat.sky_cover = clouds
	sky_mat.sky_cover_modulate = Color(1.0, 0.97, 0.92, 0.85)

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 6.0

	# Distance haze that takes its colour from the sky.
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.68, 0.72)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0016
	env.fog_aerial_perspective = 0.75
	env.fog_sky_affect = 0.15
	env.fog_height = -6.0
	env.fog_height_density = 0.006

	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.04

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-34.0, -128.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.light_energy = 1.55
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.92
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)


func _build_water(terrain: Terrain) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(Terrain.SIZE * 1.6, Terrain.SIZE * 1.6)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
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


## 0 = Low, 1 = Medium, 2 = High, 3 = Ultra.
func apply_quality(q: int) -> void:
	q = clampi(q, 0, 3)
	env.ssao_enabled = q >= 1
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssil_enabled = q >= 3
	env.sdfgi_enabled = q >= 3
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 1.0
	env.volumetric_fog_enabled = q >= 2
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.86, 0.90, 0.92)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 140.0
	env.volumetric_fog_detail_spread = 2.5
	env.volumetric_fog_gi_inject = 0.4
	env.volumetric_fog_ambient_inject = 0.3
	env.glow_enabled = q >= 1
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [90.0, 150.0, 220.0, 280.0][q]
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		vp.scaling_3d_scale = [0.75, 1.0, 1.0, 1.0][q]
