class_name Fx
extends Node3D
## Pooled one-shot particle bursts: blood, dust and water splashes.

var _blood: Array[GPUParticles3D] = []
var _dust: Array[GPUParticles3D] = []
var _splash: Array[GPUParticles3D] = []
var _bi := 0
var _di := 0
var _si := 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_build_blood()
	_build_dust()
	_build_splash()


func _pool(into: Array[GPUParticles3D], count: int, amount: int, lifetime: float, process: ParticleProcessMaterial, mesh: Mesh) -> void:
	for i in count:
		var p := GPUParticles3D.new()
		p.amount = amount
		p.lifetime = lifetime
		p.one_shot = true
		p.explosiveness = 0.92
		p.emitting = false
		p.local_coords = false
		p.process_material = process
		p.draw_pass_1 = mesh
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
		add_child(p)
		into.append(p)


func _build_blood() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 38.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0, -13.0, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	var drop := SphereMesh.new()
	drop.radius = 0.028
	drop.height = 0.056
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.008, 0.008)
	mat.roughness = 0.18
	mat.metallic_specular = 0.7
	drop.material = mat
	_pool(_blood, 10, 26, 0.75, pm, drop)


func _soft_quad(size: float, tint: Color) -> QuadMesh:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = tint
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	return quad


func _build_dust() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 75.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0, -0.6, 0)
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.6))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	_pool(_dust, 12, 9, 0.9, pm, _soft_quad(0.7, Color(0.52, 0.45, 0.34)))


func _build_splash() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 40.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 5.5
	pm.gravity = Vector3(0, -12.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var drop := SphereMesh.new()
	drop.radius = 0.03
	drop.height = 0.06
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.84, 0.86, 0.8)
	mat.roughness = 0.08
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = mat
	_pool(_splash, 6, 30, 0.7, pm, drop)


func _fire(p: GPUParticles3D, pos: Vector3, dir: Vector3, strength: float) -> void:
	p.global_position = pos
	if dir.length_squared() > 0.001:
		var d := dir.normalized()
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
		p.global_transform = Transform3D(Basis.looking_at(d, up), pos)
	p.amount_ratio = clampf(strength, 0.15, 1.0)
	p.restart()
	p.emitting = true


func blood(pos: Vector3, dir: Vector3, strength: float = 1.0) -> void:
	_bi = (_bi + 1) % _blood.size()
	_fire(_blood[_bi], pos, dir, strength / 2.5)


func dust(pos: Vector3, strength: float = 1.0) -> void:
	_di = (_di + 1) % _dust.size()
	_fire(_dust[_di], pos + Vector3.UP * 0.1, Vector3.ZERO, strength / 2.0)


func splash(pos: Vector3, strength: float = 1.0) -> void:
	_si = (_si + 1) % _splash.size()
	var p := Vector3(pos.x, Terrain.WATER_LEVEL + 0.05, pos.z)
	_fire(_splash[_si], p, Vector3.ZERO, strength)
