class_name FirstPersonBody
extends Node3D
## What the player sees of their own raptor: the snout and jaws along the bottom of the
## view, and the clawed arms when they strike or pounce. Lives under the camera.

const HINGE := Vector3(0.0, -0.24, 0.06)

var upper: MeshInstance3D
var jaw: MeshInstance3D
var arms: Array[Node3D] = []
var skin_mat: ShaderMaterial
var feather_mat: ShaderMaterial

var _bite_t := 1.0
var _roar_t := 1.0
var _claw_t := 1.0
var _claw_side := 1.0
var _time := 0.0
var _jaw := 0.0
var _scale := 1.0
var _reach := 0.0
## True when the player's own model is in view (RaptorPlayer.fp_model). Then the real
## snout and jaws are drawn by the model, and these generated arms only come into view
## to claw or to reach in a pounce.
var with_model := false


func build(profile: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	arms.clear()
	skin_mat = ShaderMaterial.new()
	skin_mat.shader = load("res://shaders/dino_skin.gdshader")
	feather_mat = ShaderMaterial.new()
	feather_mat.shader = load("res://shaders/feather.gdshader")
	apply_look(profile)
	var level := int(profile["feathers"])

	upper = _part(_build_upper())
	jaw = _part(_build_jaw())
	upper.position = HINGE
	jaw.position = HINGE
	upper.visible = not with_model
	jaw.visible = not with_model
	for side: float in [-1.0, 1.0]:
		var holder := Node3D.new()
		add_child(holder)
		var mi := _part(_build_arm(side, level >= 2), holder)
		mi.position = Vector3.ZERO
		holder.set_meta("side", side)
		arms.append(holder)


## Update colours and pattern without rebuilding the meshes.
func apply_look(profile: Dictionary) -> void:
	_scale = float(profile.get("size", 1.0))
	scale = Vector3(_scale, _scale, _scale)
	skin_mat.set_shader_parameter("base_color", profile["base_color"])
	skin_mat.set_shader_parameter("belly_color", profile["belly_color"])
	skin_mat.set_shader_parameter("pattern_color", profile["pattern_color"])
	skin_mat.set_shader_parameter("eye_color", profile["eye_color"])
	skin_mat.set_shader_parameter("pattern_type", int(profile["pattern"]))
	skin_mat.set_shader_parameter("pattern_scale", float(profile["pattern_scale"]))
	skin_mat.set_shader_parameter("scale_size", 85.0)
	skin_mat.set_shader_parameter("feathered", [0.0, 0.0, 0.3, 1.0][clampi(int(profile["feathers"]), 0, 3)])
	if with_model:
		# The arms have to pass for the model's own: its plain brown hide, shifted by
		# the customiser's hide colour the same way the model's skin is.
		var usual: Color = Species.RAPTOR["base_color"]
		var want: Color = profile["base_color"]
		var tint := Color(clampf(want.r / maxf(usual.r, 0.02), 0.3, 2.4), clampf(want.g / maxf(usual.g, 0.02), 0.3, 2.4), clampf(want.b / maxf(usual.b, 0.02), 0.3, 2.4))
		skin_mat.set_shader_parameter("base_color", Color(0.2, 0.15, 0.11) * tint)
		skin_mat.set_shader_parameter("belly_color", Color(0.36, 0.3, 0.23) * tint)
		skin_mat.set_shader_parameter("pattern_type", 0)
		skin_mat.set_shader_parameter("feathered", 0.0)
	var fc: Color = profile["feather_color"]
	feather_mat.set_shader_parameter("feather_color", fc)
	feather_mat.set_shader_parameter("tip_color", fc.lightened(0.25))


func _part(mesh: Mesh, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 2.0
	(parent if parent != null else self).add_child(mi)
	return mi


func _build_upper() -> ArrayMesh:
	var m := DinoMesh.new()
	# [z, y, half width, height] in camera space.
	var rows := [[0.12, -0.225, 0.115, 0.07], [-0.06, -0.245, 0.125, 0.07], [-0.24, -0.28, 0.108, 0.058],
		[-0.42, -0.315, 0.082, 0.044], [-0.56, -0.34, 0.064, 0.034], [-0.63, -0.352, 0.05, 0.026], [-0.66, -0.36, 0.03, 0.014]]
	var rings: Array = []
	for row: Array in rows:
		var c := Vector3(0.0, row[1], row[0]) - HINGE
		rings.append(DinoMesh.ring(c, row[2], row[3], 0.012, 0, 0, 0.0, -float(row[0])))
	# A fixed shade for the whole snout: seen from behind the eyes it is all upper side.
	m.add_loft(rings, 12, DinoMesh.MASK_SKIN, true, true, 0.74, -1)
	for i in 9:
		var t := float(i) / 8.0
		var z := lerpf(-0.22, -0.62, t)
		var y := lerpf(-0.278, -0.35, t) - 0.008
		var rx := lerpf(0.108, 0.05, t) * 0.9
		var size := 0.03 * (0.7 + 0.3 * absf(sin(float(i) * 2.3)))
		for side: float in [-1.0, 1.0]:
			var base := Vector3(rx * side, y, z) - HINGE
			m.add_spike(base, base + Vector3(0.0, -size, size * 0.25), size * 0.28, 0, DinoMesh.MASK_TOOTH, Vector3.ZERO, 4)
	return m.commit(skin_mat, null, false)


func _build_jaw() -> ArrayMesh:
	var m := DinoMesh.new()
	var rows := [[0.08, -0.245, 0.095, 0.05], [-0.14, -0.275, 0.10, 0.046], [-0.34, -0.308, 0.076, 0.034],
		[-0.50, -0.335, 0.058, 0.022], [-0.61, -0.352, 0.036, 0.012]]
	var rings: Array = []
	for row: Array in rows:
		var c := Vector3(0.0, float(row[1]) - 0.012, row[0]) - HINGE
		rings.append(DinoMesh.ring(c, row[2], 0.008, row[3], 0, 0, 0.0, -float(row[0])))
	m.add_loft(rings, 12, DinoMesh.MASK_SKIN, true, true, 0.25, 1)
	for i in 8:
		var t := float(i) / 7.0
		var z := lerpf(-0.2, -0.58, t)
		var y := lerpf(-0.285, -0.345, t) - 0.006
		var rx := lerpf(0.092, 0.04, t) * 0.88
		var size := 0.02
		for side: float in [-1.0, 1.0]:
			var base := Vector3(rx * side, y, z) - HINGE
			m.add_spike(base, base + Vector3(0.0, size, 0.0), size * 0.3, 0, DinoMesh.MASK_TOOTH, Vector3.ZERO, 4)
	return m.commit(skin_mat, null, false)


func _build_arm(side: float, feathered: bool) -> ArrayMesh:
	var m := DinoMesh.new()
	var elbow := Vector3(0.0, 0.0, 0.14)
	var wrist := Vector3(0.0, 0.02, -0.2)
	var rings := [
		DinoMesh.ring(elbow, 0.03, 0.034, 0.034, 0),
		DinoMesh.ring(elbow.lerp(wrist, 0.4), 0.028, 0.032, 0.032, 0),
		DinoMesh.ring(wrist, 0.022, 0.024, 0.024, 0),
		DinoMesh.ring(wrist + Vector3(0.0, 0.0, -0.05), 0.026, 0.02, 0.02, 0),
	]
	m.add_loft(rings, 8, DinoMesh.MASK_SKIN, true, true, 0.7)
	for f in 3:
		var spread := (float(f) - 1.0) * 0.55
		var dir := Vector3(sin(spread) * 0.9, -0.1 * absf(float(f) - 1.0), -1.0).normalized()
		var knuckle := wrist + Vector3(sin(spread) * 0.02, 0.0, -0.05)
		var finger := [
			DinoMesh.ring(knuckle, 0.014, 0.014, 0.014, 0),
			DinoMesh.ring(knuckle + dir * 0.08, 0.012, 0.012, 0.012, 0),
		]
		m.add_loft(finger, 6, DinoMesh.MASK_SKIN, false, true, 0.6)
		var tip := knuckle + dir * 0.08
		m.add_spike(tip, tip + dir * 0.15, 0.015, 0, DinoMesh.MASK_CLAW, Vector3(0.0, -0.09, 0.0), 5)
	var mesh := m.commit(skin_mat, null, false)
	if feathered:
		var fm := DinoMesh.new()
		for i in 6:
			var t := float(i) / 5.0
			var p := elbow.lerp(wrist, t) + Vector3(side * 0.03, 0.0, 0.0)
			var dir := Vector3(side * 0.55, -0.25, 0.8).normalized()
			var start := fm.vertex_count()
			var across := Vector3(0.0, 1.0, 0.0)
			for s in 3:
				var k := float(s) / 2.0
				var c := p + dir * (lerpf(0.10, 0.18, t) * k)
				fm.add_vertex(c - across * 0.04, Vector2(0.0, k), Color(1, 1, 0, 1), 0, 0, 0.0)
				fm.add_vertex(c + across * 0.04, Vector2(1.0, k), Color(1, 1, 0, 1), 0, 0, 0.0)
			for s in 2:
				var a := start + s * 2
				fm.indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
		fm.commit(feather_mat, mesh, false)
	return mesh


func play_bite() -> void:
	_bite_t = 0.0


func play_roar() -> void:
	_roar_t = 0.0


func play_claw() -> void:
	_claw_t = 0.0
	_claw_side = -_claw_side


func jaw_open() -> float:
	return _jaw


## `stride` counts strides (one whole number per pair of steps) and `rush` is the sense
## of speed, 0 at a trot to 1 at a full sprint; they move the snout and arms at a run.
func tick(delta: float, s01: float, crouch: float, air: float, pouncing: bool, coil: float, stride: float = 0.0, rush: float = 0.0) -> void:
	if upper == null:
		return
	_time += delta
	_bite_t = minf(_bite_t + delta / 0.3, 1.0)
	_roar_t = minf(_roar_t + delta / 1.3, 1.0)
	_claw_t = minf(_claw_t + delta / 0.3, 1.0)

	var open := 0.0
	if _bite_t < 1.0:
		open = _bite_t / 0.3 if _bite_t < 0.3 else maxf(1.0 - (_bite_t - 0.3) / 0.14, 0.0)
	if _roar_t < 1.0:
		var env := sin(_roar_t * PI)
		open = maxf(open, env * (0.85 + 0.15 * sin(_time * 50.0)))
	open = maxf(open, coil * 0.14)
	# Panting at a full sprint.
	open = maxf(open, maxf(sin(_time * 7.0), 0.0) * 0.06 * smoothstep(0.7, 1.0, s01))
	_jaw = open
	upper.rotation.x = open * 0.2
	jaw.rotation.x = -open * 0.62

	# The head rides a little lower when stalking and tips up in the air.
	var breath := sin(_time * 1.7) * 0.003
	# At a sprint the snout reaches forward and down, and nods with every step.
	var nod := sin(stride * TAU * 2.0) * 0.006 * rush
	position = Vector3(0.0, breath - crouch * 0.01 + air * 0.012 - rush * 0.022 + nod, -rush * 0.05)
	rotation.x = air * 0.05 - crouch * 0.02 - rush * 0.035

	_reach = lerpf(_reach, 1.0 if pouncing else 0.0, 1.0 - exp(-14.0 * delta))
	for holder in arms:
		var side: float = holder.get_meta("side")
		var rest_pos := Vector3(side * 0.27, -0.62, -0.12)
		var rest_rot := Vector3(-0.5, 0.0, 0.0)
		var pos := rest_pos
		var rot := rest_rot
		# Sprinting: the arms come up into the bottom corners of the view and pump in
		# turn with the stride.
		var pump := sin(stride * TAU + (0.0 if side > 0.0 else PI))
		var run := 0.0 if with_model else minf(rush, 1.0) * 0.85 * (1.0 - air)
		pos = pos.lerp(Vector3(side * 0.33, -0.47 + 0.03 * pump, -0.42 - 0.10 * pump), run)
		rot = rot.lerp(Vector3(-0.15 + 0.3 * pump, 0.0, side * 0.15), run)
		# Pounce: both arms thrown forward, claws spread.
		var reach_pos := Vector3(side * 0.3, -0.33, -0.5)
		var reach_rot := Vector3(0.45, -side * 0.2, side * 0.6)
		pos = pos.lerp(reach_pos, _reach)
		rot = rot.lerp(reach_rot, _reach)
		if _claw_t < 1.0 and side == _claw_side:
			var t := _claw_t
			var rise := smoothstep(0.0, 0.3, t)
			var sweep := smoothstep(0.22, 0.7, t)
			var out := 1.0 - smoothstep(0.72, 1.0, t)
			var from := Vector3(side * 0.34, -0.2, -0.34)
			var to := Vector3(-side * 0.1, -0.33, -0.55)
			var swipe_pos := from.lerp(to, sweep) + Vector3(0.0, sin(sweep * PI) * 0.06, 0.0)
			var swipe_rot := Vector3(0.5 - sweep * 0.9, side * (0.5 - sweep * 1.1), side * (0.9 - sweep * 0.7))
			var w := rise * out
			pos = pos.lerp(swipe_pos, w)
			rot = rot.lerp(swipe_rot, w)
		holder.position = pos
		holder.rotation = rot
		# With the real head in view the generated arms only show while they are doing
		# something; at rest they would be a second, mismatched pair under the snout.
		holder.visible = not with_model or _reach > 0.02 or (_claw_t < 1.0 and side == _claw_side)
