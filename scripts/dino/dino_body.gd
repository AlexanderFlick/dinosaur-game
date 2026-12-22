class_name DinoBody
extends Node3D
## The visible dinosaur: a skinned mesh and skeleton generated from a Species entry,
## plus procedural animation (gait, tail, neck, jaw). No gameplay lives here; owners
## drive it through the anim_* fields and call animate() once per frame.
##
## When DinoModels has a bought model for the species, the body wears that instead:
## the model's own animations are chosen from the same anim_* fields, and act() adds
## the things only a model has a clip for (an attack, a roar, a flinch). That half of
## the file starts at "bought models", near the end.
##
## Every bone has an identity rest orientation, so pose rotations are plain rotations
## about the model axes: +X pitches forward-pointing parts up and swings hanging limbs
## forward, +Y yaws left, +Z rolls to the left.

const SUB := 3
const SIDES := 10

var spec: Dictionary
var look: Dictionary
var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
var skin_mat: ShaderMaterial
var feather_mat: ShaderMaterial
var bone: Dictionary = {}
var bone_global: Dictionary = {}
var bone_local: Dictionary = {}
var run_speed := 16.0

# Animation inputs.
var anim_speed := 0.0
var anim_turn := 0.0
var anim_pitch := 0.0
var anim_air := 0.0
var anim_pounce := 0.0
var anim_crouch := 0.0
var anim_bite := 0.0
var anim_lunge := 0.0
var anim_claw := 0.0
var anim_dead := 0.0
var anim_flinch := 0.0
var anim_head_down := 0.0
var look_yaw := 0.0
var look_pitch := 0.0
var phase := 0.0
var hide_head := false
## Resting: 0 standing, 1 sitting, 2 lying down. The owner sets it while the animal is
## standing still; the body gets down and back up by itself (see rest_busy()).
var anim_rest := 0

## How long (s) a sniff and a call last on a generated body (a model uses its clips).
const SNIFF_TIME := 1.7
const CALL_TIME := 1.1
## How fast (per second) a generated body sinks into a rest and rises out of it.
const REST_RATE := 1.2

# ---------------------------------------------------------------- the sprint
# How a raptor model runs flat out (see "A raptor at a sprint" in _pose_model). The
# clip on its own was made for a third of the game's speed, so played to keep up it
# was a blur of little steps. These turn it into the run of the films: long strides,
# the hips rocking and the tail swinging behind, the body level and the head held still.

## Which species run this way.
const SPRINTERS := ["raptor"]
## Of the speed above the run clip's own pace, how much is met by faster legs. The rest
## has to come from longer strides (and what they cannot cover, the grass hides).
const STRIDE_EASE := 0.4
## How much further the legs swing, at most (0.4 = 40% more than the clip's own swing).
const STRIDE_REACH := 0.4
## How much further the trailing foot is folded up behind (radians at the shin).
const KICK_UP := 0.34
## How much further the hips rise than in the clip (0 = as animated, 2 = three times
## as far), and how much of that they also sink at the bottom of a stride: less, because
## that is when a foot is on the ground and would go through it.
const BOUND := 2.0
const BOUND_SINK := 0.35
## How far the hips twist and rock with the legs (radians per radian the thighs are apart).
const HIP_TWIST := 0.1
const HIP_ROCK := 0.085
## How far the body tips forward over the hips at a sprint (radians). A little: the
## body is carried like a running bird's, close to level, with the hips its high point
## and the tail carrying the line of the back on behind them. TAIL_CARRY is how much of
## that tip the tail's root is raised by.
const SPRINT_TIP := 0.12
const TAIL_CARRY := 0.5
## How far the neck is raised out of the run clip's low reach (radians, shared between
## its two joints), so that it rises in a curve to a head held above the back, and where
## the snout points whatever the body does under it (radians above level): a running
## bird's head stays put while its body works.
const NECK_UP := 0.8
const SNOUT_LEVEL := -0.03
## The head's hold. On the move the head keeps its place and stays level while the body
## bounces, rocks and twists under it, as a bird's does: the neck gives, the head does
## not. HEAD_FOLLOW is how fast the held place follows where the body would carry the
## head (per second: lower is steadier, and slower to go with a real change such as a
## turn or a rise in the ground). HEAD_HOLD_EASE is how fast the hold comes on and lets
## go (it lets go for a leap, a bite, a roar and when the animal stops), and HEAD_REACH
## the most each joint of the neck may turn to keep the head there (radians).
const HEAD_FOLLOW := 2.0
const HEAD_HOLD_EASE := 6.0
const HEAD_REACH := 0.45
## The neck is too short to take up the body's whole bounce, so the trunk helps: it
## seesaws over the hips, which rise and fall while the shoulders stay where they were.
## The most it may tip either way (radians).
const SEESAW_MOST := 0.25
## How much straighter the legs are than in the run clip, which runs in a crouch: this
## is what puts the hips up high (0 = as the clip has them).
const SPRINT_TALL := 0.7
## The tail, root to tip. At a sprint it curls up a little towards the tip
## (TAIL_LIFT, radians at each joint), swings from side to side with the hips
## (TAIL_SWING, radians each way at each joint) and flicks up and down with their rise
## and fall (TAIL_FLICK). Each joint does what the hips did a little earlier (TAIL_LAG,
## as a share of one stride), so the swing travels down the tail and the tip whips: the
## bigger the last lag, the more of a wave it is.
const TAIL_LIFT := [0.0, 0.0, 0.0, 0.0, 0.01, 0.01, 0.01]
const TAIL_SWING := [0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08]
const TAIL_FLICK := [0.015, 0.02, 0.025, 0.03, 0.035, 0.04, 0.045]
const TAIL_LAG := [0.0, 0.05, 0.11, 0.18, 0.26, 0.34, 0.42]
## In a turn the tail curls to the inside: radians at each joint per radian a second,
## and how fast each joint follows the one before (per second).
const TAIL_TURN := 0.03
const TAIL_FOLLOW := [26.0, 20.0, 15.0, 11.5, 9.0, 7.5, 6.5]
## How fast the line of the body eases into and out of the sprint (per second). A leap
## or a bite ends the sprint at once, and the body should not snap upright.
const SPRINT_EASE := 9.0
## How hard it leans into a turn at a sprint (radians per radian a second), and the most.
const SPRINT_BANK := 0.17
const SPRINT_BANK_MOST := 0.55

var _time := 0.0
var _turn_s := 0.0
var _look_yaw_s := 0.0
var _look_pitch_s := 0.0
var _tail_yaw := PackedFloat32Array([0, 0, 0, 0, 0])
# The sprint: is this species a sprinter, how much longer than the clip's each stride
# has to be right now, the tail joints' swing, and the model's tail bones.
var _sprinter := false
var _wants_sprint := false
var _own_eyes := false
var _sprint_pose := 0.0
var _stride := 1.0
var _tail_swing := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
var _tail_bones := PackedInt32Array()
var _quad := false
var _head_base := Vector3.ZERO
var _head_axis := Vector3.FORWARD
var _head_up := Vector3.UP
var _head_len := 0.5

# A bought model, when the species has one (see DinoModels). Empty for a generated body.
var model: Dictionary = {}
var _model_root: Node3D
var _model_scale := 1.0
var _player: AnimationPlayer
var _levels: Array[MeshInstance3D] = []
var _mb: Dictionary = {}
var _clip := ""
var _shot := ""
var _shot_left := 0.0
var _shot_rate := 1.0
var _hit_wait := 0.0
var _was_dead := false
var _last_y := 0.0
var _vy := 0.0
var _idle_clip := "idle"
var _idle_left := 0.0
# How fast this animal's clips run next to another's (a few per cent either way), so
# that two animals at the same speed do not stay in step.
var _cadence := 1.0
var _jaw_open: Array = []
var _fp_align := Basis.IDENTITY
var _snout_local := Vector3.BACK
var _left_local := Vector3.RIGHT
# The head's hold: how much it is on, and the place and attitude held (in the
# skeleton's space, so they travel with the animal).
var _hold := 0.0
var _hold_set := false
var _hold_pos := Vector3.ZERO
var _hold_rot := Quaternion.IDENTITY
var _shoulder_y := 0.0
var _fp_anchor := Vector3.ZERO
# Resting on a model: the pose it is in (as anim_rest), and the clip taking it there.
var _rest_pose := 0
var _rest_move := ""
var _rest_left := 0.0
# Resting, sniffing and calling on a generated body.
var _gen_rest := 0.0
var _gen_sniff := 0.0
var _gen_call := 0.0


func build(p_spec: Dictionary, p_look: Dictionary, shadow_only: bool = false) -> void:
	spec = p_spec
	_quad = bool(spec["quadruped"])
	run_speed = float(spec["run"])
	_time = randf() * 10.0
	phase = randf()
	_cadence = randf_range(0.95, 1.05)
	for c in get_children():
		c.queue_free()
	bone.clear()
	bone_global.clear()
	bone_local.clear()
	model = {}
	if DinoModels.available(String(spec["id"])):
		_build_model(shadow_only)
		apply_look(p_look)
		return
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	add_child(skeleton)
	_build_skeleton()

	skin_mat = ShaderMaterial.new()
	skin_mat.shader = load("res://shaders/dino_skin.gdshader")
	feather_mat = ShaderMaterial.new()
	feather_mat.shader = load("res://shaders/feather.gdshader")

	var feather_level := int(p_look.get("feathers", 0)) if bool(spec["feathers"]) else 0
	var mesh := _build_mesh(feather_level)
	# For markings and scars: where the snout tip is (the generated animals face -Z),
	# and one over the body's length and height.
	var bb := mesh.get_aabb()
	var hip_z := -float((spec["leg"]["hip"] as Array)[0])
	skin_mat.set_shader_parameter("mark_box", Vector4(bb.position.z, 1.0 / maxf(bb.size.z, 0.01), 1.0 / maxf(bb.end.y, 0.01),
		clampf((hip_z - bb.position.z) / maxf(bb.size.z, 0.01), 0.2, 0.8)))
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	skeleton.add_child(mesh_instance)
	mesh_instance.skin = skeleton.create_skin_from_rest_transforms()
	mesh_instance.skeleton = NodePath("..")
	mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	mesh_instance.extra_cull_margin = 1.5
	if shadow_only:
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	apply_look(p_look)


## Colours and pattern can change without rebuilding; feathers and species cannot.
func apply_look(p_look: Dictionary) -> void:
	look = p_look
	if uses_model():
		_apply_model_look()
		return
	skin_mat.set_shader_parameter("base_color", look.get("base_color", spec["base_color"]))
	skin_mat.set_shader_parameter("belly_color", look.get("belly_color", spec["belly_color"]))
	skin_mat.set_shader_parameter("pattern_color", look.get("pattern_color", spec["pattern_color"]))
	skin_mat.set_shader_parameter("eye_color", look.get("eye_color", spec["eye_color"]))
	skin_mat.set_shader_parameter("pattern_type", int(look.get("pattern", spec["pattern"])))
	skin_mat.set_shader_parameter("pattern_scale", float(look.get("pattern_scale", spec["pattern_scale"])))
	skin_mat.set_shader_parameter("scale_size", float(spec["scale_size"]))
	skin_mat.set_shader_parameter("mark", _mark_of(look))
	skin_mat.set_shader_parameter("mark_color", look.get("mark_color", Color(0.05, 0.04, 0.03)))
	skin_mat.set_shader_parameter("scars", Vector2(float(look.get("scars", 0)), float(look.get("scar_sides", 0))))
	var level := int(look.get("feathers", 0)) if bool(spec["feathers"]) else 0
	skin_mat.set_shader_parameter("feathered", [0.0, 0.0, 0.3, 1.0][clampi(level, 0, 3)])
	var fc: Color = look.get("feather_color", Color(0.16, 0.12, 0.09))
	feather_mat.set_shader_parameter("feather_color", fc)
	feather_mat.set_shader_parameter("tip_color", fc.lightened(0.25))
	var s := float(look.get("size", 1.0))
	scale = Vector3(s, s, s)


## A look's marking as the shaders take it: kind, how strong, size, seed.
static func _mark_of(p_look: Dictionary) -> Vector4:
	return Vector4(float(p_look.get("mark", 0)), float(p_look.get("mark_strength", 0.8)),
		float(p_look.get("mark_size", 1.0)), float(p_look.get("mark_seed", 0.0)))


func set_damage(frac: float) -> void:
	if uses_model():
		_set_model_value("damage", clampf(frac, 0.0, 1.0))
		return
	skin_mat.set_shader_parameter("damage", clampf(frac, 0.0, 1.0))


func set_flash(v: float) -> void:
	if uses_model():
		_set_model_value("flash", v)
		return
	skin_mat.set_shader_parameter("flash", v)


func bone_transform(bone_name: String) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(int(bone[bone_name]))


## World position of the snout tip, for bite effects.
func mouth_position() -> Vector3:
	if uses_model():
		return bone_transform("jaw").origin
	var xf := bone_transform("head")
	var local: Vector3 = (_head_base + _head_axis * _head_len * 0.8) - (bone_global["head"] as Vector3)
	return xf * local


# --------------------------------------------------------------------------- skeleton

func _key_pos(k: Array) -> Vector3:
	return Vector3(0.0, float(k[1]), -float(k[0]))


func _add_bone(bone_name: String, global_origin: Vector3, parent_name: String) -> int:
	skeleton.add_bone(bone_name)
	var idx := skeleton.get_bone_count() - 1
	var local := global_origin
	if parent_name != "":
		skeleton.set_bone_parent(idx, int(bone[parent_name]))
		local = global_origin - (bone_global[parent_name] as Vector3)
	skeleton.set_bone_rest(idx, Transform3D(Basis.IDENTITY, local))
	skeleton.set_bone_pose_position(idx, local)
	bone[bone_name] = idx
	bone_global[bone_name] = global_origin
	bone_local[bone_name] = local
	return idx


func _build_skeleton() -> void:
	var keys: Array = spec["spine"]
	var first: Dictionary = {}
	var last: Dictionary = {}
	for i in keys.size():
		var n: String = keys[i][5]
		if not first.has(n):
			first[n] = i
		last[n] = i
	_add_bone("hips", _key_pos(keys[int(first["hips"])]), "")
	var parent := "hips"
	for n: String in ["spine1", "spine2", "neck1", "neck2", "head"]:
		var i: int = first[n]
		_add_bone(n, _key_pos(keys[i - 1]).lerp(_key_pos(keys[i]), 0.5), parent)
		parent = n
	parent = "hips"
	for n: String in ["tail1", "tail2", "tail3", "tail4", "tail5"]:
		var i: int = last[n]
		_add_bone(n, _key_pos(keys[i]).lerp(_key_pos(keys[i + 1]), 0.5), parent)
		parent = n

	# Head frame.
	var head: Dictionary = spec["head"]
	var pitch := deg_to_rad(float(head["pitch"]))
	_head_axis = Vector3(0.0, sin(pitch), -cos(pitch))
	_head_up = Vector3(0.0, cos(pitch), sin(pitch))
	_head_len = float(head["len"])
	var head_key := _key_pos(keys[int(first["head"])])
	_head_base = head_key - _head_up * (float(head["h"]) * 0.5) - _head_axis * (_head_len * 0.04)
	_add_bone("jaw", _head_base + _head_axis * (_head_len * 0.06) - _head_up * 0.004, "head")

	var leg: Dictionary = spec["leg"]
	var arm: Dictionary = spec["arm"]
	for side_name: String in ["L", "R"]:
		var side := -1.0 if side_name == "L" else 1.0
		_add_bone("thigh_" + side_name, Species.pos(leg["hip"], side), "hips")
		_add_bone("shin_" + side_name, Species.pos(leg["knee"], side), "thigh_" + side_name)
		_add_bone("meta_" + side_name, Species.pos(leg["ankle"], side), "shin_" + side_name)
		_add_bone("foot_" + side_name, Species.pos(leg["toe"], side), "meta_" + side_name)
		_add_bone("arm_" + side_name, Species.pos(arm["shoulder"], side), "spine2")
		_add_bone("forearm_" + side_name, Species.pos(arm["elbow"], side), "arm_" + side_name)
		_add_bone("hand_" + side_name, Species.pos(arm["wrist"], side), "forearm_" + side_name)


# --------------------------------------------------------------------------- mesh

static func _cr(a: float, b: float, c: float, d: float, t: float) -> float:
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (-a + 3.0 * b - 3.0 * c + d) * t * t * t)


func _build_mesh(feather_level: int) -> ArrayMesh:
	var m := DinoMesh.new()
	_build_spine(m)
	_build_head(m)
	_build_limbs(m)
	var mesh := m.commit(skin_mat)
	if feather_level > 0:
		var fm := DinoMesh.new()
		_build_feathers(fm, feather_level)
		fm.commit(feather_mat, mesh)
	return mesh


func _build_spine(m: DinoMesh) -> void:
	var keys: Array = spec["spine"]
	var n := keys.size()
	var rings: Array = []
	var dist := 0.0
	var prev_c := _key_pos(keys[0])
	for i in n:
		var steps := SUB if i < n - 1 else 1
		for j in steps:
			var t := float(j) / SUB
			var k0: Array = keys[maxi(i - 1, 0)]
			var k1: Array = keys[i]
			var k2: Array = keys[mini(i + 1, n - 1)]
			var k3: Array = keys[mini(i + 2, n - 1)]
			var f := _cr(k0[0], k1[0], k2[0], k3[0], t)
			var y := _cr(k0[1], k1[1], k2[1], k3[1], t)
			var rx := maxf(_cr(k0[2], k1[2], k2[2], k3[2], t), 0.004)
			var top := maxf(_cr(k0[3], k1[3], k2[3], k3[3], t), 0.004)
			var bot := maxf(_cr(k0[4], k1[4], k2[4], k3[4], t), 0.004)
			var c := Vector3(0.0, y, -f)
			dist += c.distance_to(prev_c)
			prev_c = c
			var b0: int = bone[k1[5]]
			var b1: int = bone[k2[5]]
			rings.append(DinoMesh.ring(c, rx, top, bot, b0, b1, smoothstep(0.0, 1.0, t), dist))
	m.add_loft(rings, SIDES, DinoMesh.MASK_SKIN, true, true)


## Width/height multipliers along the skull, as [t, width, height] rows.
func _skull_profile() -> Array:
	var head: Dictionary = spec["head"]
	if bool(head["beak"]):
		return [[-0.06, 0.55, 0.60], [0.08, 0.95, 0.95], [0.25, 1.0, 1.0], [0.48, 0.80, 0.82], [0.70, 0.52, 0.62], [0.88, 0.30, 0.44], [1.0, 0.10, 0.16]]
	return [[-0.06, 0.55, 0.60], [0.08, 0.95, 0.95], [0.25, 1.0, 1.0], [0.46, 0.80, 0.80], [0.70, 0.58, 0.62], [0.90, 0.46, 0.50], [1.0, 0.30, 0.30]]


func _skull_width_at(t: float) -> float:
	var prof := _skull_profile()
	for i in prof.size() - 1:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		if t <= float(b[0]):
			return lerpf(a[1], b[1], clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0))
	return float(prof[prof.size() - 1][1])


func _build_head(m: DinoMesh) -> void:
	var head: Dictionary = spec["head"]
	var hb: int = bone["head"]
	var jb: int = bone["jaw"]
	var w := float(head["w"])
	var h := float(head["h"])
	var jaw_d := float(head["jaw"])
	var right := Vector3.RIGHT
	var beak := bool(head["beak"])

	var rings: Array = []
	for row: Array in _skull_profile():
		var t: float = row[0]
		var hook := (-h * 0.35 * smoothstep(0.75, 1.0, t)) if beak else 0.0
		var c := _head_base + _head_axis * (t * _head_len) + _head_up * hook
		rings.append(DinoMesh.ring(c, w * float(row[1]), h * float(row[2]) * 1.5, h * 0.14, hb, hb, 0.0, t))
	m.add_loft(rings, SIDES, DinoMesh.MASK_SKIN, true, true, -1.0, -1)

	var jaw_rows := [[0.04, 0.80, 1.0], [0.30, 0.86, 0.92], [0.60, 0.58, 0.66], [0.84, 0.42, 0.46], [0.96, 0.24, 0.24]]
	var jrings: Array = []
	for row: Array in jaw_rows:
		var t: float = row[0]
		var c := _head_base + _head_axis * (t * _head_len) - _head_up * 0.004
		jrings.append(DinoMesh.ring(c, w * _skull_width_at(t) * 0.88, h * 0.08, jaw_d * float(row[2]), jb, jb, 0.0, t))
	m.add_loft(jrings, SIDES, DinoMesh.MASK_SKIN, true, true, 0.25, 1)

	# Teeth.
	var teeth := int(head["teeth"])
	var tooth := float(head["tooth"])
	if teeth > 0:
		for k in teeth:
			var t := lerpf(0.34, 0.96, float(k) / float(teeth - 1))
			var size := tooth * (0.65 + 0.35 * sin(float(k) * 2.4 + 1.0) * sin(float(k) * 2.4 + 1.0))
			var rx := w * _skull_width_at(t)
			for side: float in [-1.0, 1.0]:
				var base := _head_base + _head_axis * (t * _head_len) + right * (rx * 0.9 * side) - _head_up * (h * 0.06)
				m.add_spike(base, base - _head_up * size - _head_axis * (size * 0.25), size * 0.28, hb, DinoMesh.MASK_TOOTH, Vector3.ZERO, 4)
				var t2 := t + 0.5 * 0.62 / float(teeth)
				if t2 < 0.95:
					var rx2 := w * _skull_width_at(t2) * 0.80
					var base2 := _head_base + _head_axis * (t2 * _head_len) + right * (rx2 * side) + _head_up * (h * 0.02)
					m.add_spike(base2, base2 + _head_up * (size * 0.7), size * 0.24, jb, DinoMesh.MASK_TOOTH, Vector3.ZERO, 4)

	# Eyes with a brow ridge.
	var eye := float(head["eye"])
	for side: float in [-1.0, 1.0]:
		var ep := _head_base + _head_axis * (0.24 * _head_len) + right * (w * 0.88 * side) + _head_up * (h * 0.78)
		var out := Vector3(side, 0.0, 0.0)
		var eb := Basis(out, _head_up, out.cross(_head_up))
		m.add_ellipsoid(ep, Vector3(eye * 0.55, eye, eye), eb, hb, DinoMesh.MASK_EYE)
		m.add_ellipsoid(ep + _head_up * (eye * 1.05) + _head_axis * (eye * 0.2), Vector3(eye * 0.9, eye * 0.55, eye * 1.9), eb, hb, DinoMesh.MASK_SKIN, 0.95)

	# Ceratopsian frill and horns.
	if head.has("frill"):
		var fr: Array = head["frill"]
		var tilt := deg_to_rad(38.0)
		var fy := (_head_up * cos(tilt) - _head_axis * sin(tilt)).normalized()
		var fz := (_head_axis * cos(tilt) + _head_up * sin(tilt)).normalized()
		var centre := _head_base + _head_axis * (0.02 * _head_len) + fy * (float(fr[1]) * 0.62)
		m.add_ellipsoid(centre, Vector3(float(fr[0]), float(fr[1]), 0.09), Basis(right, fy, fz), hb, DinoMesh.MASK_SKIN, 0.9, 8, 14)
	if head.has("horns"):
		var hn: Array = head["horns"]
		for side: float in [-1.0, 1.0]:
			var base := _head_base + _head_axis * (0.26 * _head_len) + right * (w * 0.55 * side) + _head_up * (h * 1.25)
			var dir := (_head_axis * 0.78 + _head_up * 0.62 + right * (0.12 * side)).normalized()
			m.add_spike(base, base + dir * float(hn[0]), 0.1, hb, DinoMesh.MASK_TOOTH, _head_axis * 0.12, 7)
		var nbase := _head_base + _head_axis * (0.74 * _head_len) + _head_up * (h * 0.7)
		m.add_spike(nbase, nbase + (_head_up * 0.9 + _head_axis * 0.3).normalized() * float(hn[1]), 0.08, hb, DinoMesh.MASK_TOOTH, Vector3.ZERO, 6)


func _limb(m: DinoMesh, joints: Array, radii: Array, bones_idx: Array, flat: float) -> void:
	var rings: Array = []
	var segs := joints.size() - 1
	var v := 0.0
	for s in segs:
		var a: Vector3 = joints[s]
		var b: Vector3 = joints[s + 1]
		var ra: float = radii[s]
		var rb: float = radii[s + 1]
		var b_this: int = bones_idx[s]
		var steps := [0.0, 0.3, 0.65] if s == 0 else [0.3, 0.65]
		for t: float in steps:
			var c := a.lerp(b, t)
			if s == 0 and t == 0.0:
				c = a + (a - b) * 0.15
			var r := lerpf(ra, rb, t) * (1.0 + 0.16 * sin(t * PI))
			var squash := lerpf(flat, 1.0, float(s) / float(segs))
			rings.append(DinoMesh.ring(c, r * squash, r / squash, r / squash, b_this, b_this, 0.0, v + t))
		# Joint ring shared between this bone and the next.
		var b_next: int = bones_idx[mini(s + 1, bones_idx.size() - 1)]
		var w := 0.5 if b_next != b_this else 0.0
		rings.append(DinoMesh.ring(b, rb, rb, rb, b_this, b_next, w, v + 1.0))
		v += 1.0
	m.add_loft(rings, 8, DinoMesh.MASK_SKIN, true, true, 0.72)


func _build_limbs(m: DinoMesh) -> void:
	var leg: Dictionary = spec["leg"]
	var arm: Dictionary = spec["arm"]
	for side_name: String in ["L", "R"]:
		var side := -1.0 if side_name == "L" else 1.0
		var hip := Species.pos(leg["hip"], side)
		var knee := Species.pos(leg["knee"], side)
		var ankle := Species.pos(leg["ankle"], side)
		var toe := Species.pos(leg["toe"], side)
		var lb := [int(bone["thigh_" + side_name]), int(bone["shin_" + side_name]), int(bone["meta_" + side_name]), int(bone["foot_" + side_name])]
		_limb(m, [hip, knee, ankle, toe], leg["r"], lb, 0.8)
		_build_toes(m, toe, side, lb[3], float(leg["toe_len"]), float(leg["toe_r"]), float(leg["claw"]), bool(leg["sickle"]), 3)

		var shoulder := Species.pos(arm["shoulder"], side)
		var elbow := Species.pos(arm["elbow"], side)
		var wrist := Species.pos(arm["wrist"], side)
		var hand := Species.pos(arm["hand"], side)
		var ab := [int(bone["arm_" + side_name]), int(bone["forearm_" + side_name]), int(bone["hand_" + side_name]), int(bone["hand_" + side_name])]
		_limb(m, [shoulder, elbow, wrist, hand], arm["r"], ab, 0.85)
		if bool(arm["is_leg"]):
			_build_toes(m, hand, side, ab[2], float(leg["toe_len"]), float(leg["toe_r"]), float(arm["claw"]), false, 3)
		else:
			var claws := int(arm["claws"])
			var cl := float(arm["claw"])
			var fwd := (hand - wrist).normalized()
			for c in claws:
				var spread := (float(c) - float(claws - 1) * 0.5) * 0.5
				var dir := (fwd + Vector3(spread * 0.5, -0.25, 0.0)).normalized()
				m.add_spike(hand - fwd * 0.01, hand + dir * cl, cl * 0.2, ab[2], DinoMesh.MASK_CLAW, Vector3(0.0, -cl * 0.45, 0.0), 5)


func _build_toes(m: DinoMesh, toe_base: Vector3, side: float, foot_bone: int, toe_len: float, toe_r: float, claw: float, sickle: bool, count: int) -> void:
	for t in count:
		var splay := (float(t) - float(count - 1) * 0.5) * 0.42
		# Toe 0 is the innermost one (towards the body's centre line).
		var dir := Vector3(sin(splay) * side, 0.0, -cos(splay))
		var length := toe_len * (1.0 if t == 1 else 0.82)
		var end_y := toe_r * 0.9
		var is_sickle := sickle and t == 0
		if is_sickle:
			length *= 0.62
			end_y = toe_base.y + toe_r * 1.2
		var end := Vector3(toe_base.x, 0.0, toe_base.z) + dir * length + Vector3.UP * end_y
		var mid := toe_base.lerp(end, 0.55) + Vector3.UP * (toe_r * 0.5)
		var rings := [
			DinoMesh.ring(toe_base, toe_r * 1.2, toe_r * 1.2, toe_r * 1.2, foot_bone),
			DinoMesh.ring(mid, toe_r, toe_r, toe_r, foot_bone),
			DinoMesh.ring(end, toe_r * 0.75, toe_r * 0.75, toe_r * 0.75, foot_bone),
		]
		m.add_loft(rings, 6, DinoMesh.MASK_SKIN, false, true, 0.6)
		if is_sickle:
			var tip := end + dir * (claw * 1.3) + Vector3.UP * (claw * 1.5)
			m.add_spike(end, tip, toe_r * 0.95, foot_bone, DinoMesh.MASK_CLAW, Vector3.DOWN * (claw * 2.0) + dir * (claw * 0.6), 6)
		else:
			m.add_spike(end, end + dir * claw + Vector3.DOWN * (end_y * 0.5), toe_r * 0.7, foot_bone, DinoMesh.MASK_CLAW, Vector3.DOWN * (claw * 0.3), 5)


func _card(m: DinoMesh, base: Vector3, dir: Vector3, side: Vector3, length: float, width: float, b: int, droop: Vector3 = Vector3.ZERO) -> void:
	var start := m.vertex_count()
	for s in 3:
		var t := float(s) / 2.0
		var c := base + dir * (length * t) + droop * (t * t)
		m.add_vertex(c - side * (width * 0.5), Vector2(0.0, t), Color(1, 1, 0, 1), b, b, 0.0)
		m.add_vertex(c + side * (width * 0.5), Vector2(1.0, t), Color(1, 1, 0, 1), b, b, 0.0)
	for s in 2:
		var a := start + s * 2
		m.indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])


func _build_feathers(m: DinoMesh, level: int) -> void:
	var keys: Array = spec["spine"]
	var head: Dictionary = spec["head"]
	var h := float(head["h"])
	# Quill crest down the back of the head and neck.
	var crest: Array = []
	for i in 7:
		var t := lerpf(0.46, -0.04, float(i) / 6.0)
		crest.append([_head_base + _head_axis * (t * _head_len) + _head_up * (h * 1.45), "head"])
	for i in keys.size():
		var n: String = keys[i][5]
		if n == "neck1" or n == "neck2":
			var c := _key_pos(keys[i])
			crest.append([c + Vector3.UP * (float(keys[i][3]) * 0.9), n])
			if i + 1 < keys.size():
				var c2 := c.lerp(_key_pos(keys[i + 1]), 0.5)
				crest.append([c2 + Vector3.UP * (float(keys[i][3]) * 0.85), n])
	var q := 0
	for entry: Array in crest:
		var p: Vector3 = entry[0]
		var tilt := (0.35 if q % 2 == 0 else -0.35)
		var dir := (Vector3.UP * 0.75 + Vector3.BACK * 0.65 + Vector3.RIGHT * tilt * 0.4).normalized()
		_card(m, p - dir * 0.02, dir, Vector3.RIGHT, 0.19 + 0.05 * sin(float(q) * 1.7), 0.05, int(bone[entry[1]]), Vector3.BACK * 0.04)
		q += 1
	if level < 2:
		return
	# Arm fans.
	var arm: Dictionary = spec["arm"]
	for side_name: String in ["L", "R"]:
		var side := -1.0 if side_name == "L" else 1.0
		var elbow := Species.pos(arm["elbow"], side)
		var wrist := Species.pos(arm["wrist"], side)
		var hand := Species.pos(arm["hand"], side)
		var out := Vector3(side, 0.0, 0.0)
		for i in 8:
			var t := float(i) / 7.0
			var p := elbow.lerp(wrist, t * 1.25) if t < 0.8 else wrist.lerp(hand, (t - 0.8) * 5.0)
			var dir := (Vector3.BACK * 0.8 + Vector3.DOWN * 0.55 + out * 0.12).normalized()
			var b_name := ("forearm_" if t < 0.8 else "hand_") + side_name
			_card(m, p + out * 0.02, dir, (out * 0.3 + Vector3.UP * 0.95).normalized(), lerpf(0.16, 0.30, t), 0.085, int(bone[b_name]), Vector3.DOWN * 0.06)
	# Tail fan.
	for i in keys.size():
		var n: String = keys[i][5]
		if n == "tail5" or n == "tail4":
			var c := _key_pos(keys[i])
			var next_c := _key_pos(keys[i + 1]) if i + 1 < keys.size() else c
			for j in 3:
				var p := c.lerp(next_c, float(j) / 3.0)
				for side: float in [-1.0, 1.0]:
					var dir := (Vector3.BACK * 0.84 + Vector3.RIGHT * (0.52 * side) + Vector3.UP * 0.1).normalized()
					_card(m, p, dir, Vector3.UP.cross(dir).normalized(), 0.30, 0.10, int(bone[n]))
	if level < 3:
		return
	# Full plumage: mane along the back and trailing feathers on the thighs.
	for i in keys.size():
		var n: String = keys[i][5]
		if n == "spine1" or n == "spine2" or n == "hips" or n == "tail1":
			var c := _key_pos(keys[i])
			for j in 3:
				var p := c + Vector3.BACK * (0.12 * (float(j) - 1.0)) + Vector3.UP * (float(keys[i][3]) * 0.9)
				var tilt := 0.3 if j % 2 == 0 else -0.3
				var dir := (Vector3.UP * 0.5 + Vector3.BACK * 0.85 + Vector3.RIGHT * tilt * 0.3).normalized()
				_card(m, p, dir, Vector3.RIGHT, 0.16, 0.07, int(bone[n]), Vector3.DOWN * 0.03)
	var leg: Dictionary = spec["leg"]
	for side_name: String in ["L", "R"]:
		var side := -1.0 if side_name == "L" else 1.0
		var hip := Species.pos(leg["hip"], side)
		var knee := Species.pos(leg["knee"], side)
		var out := Vector3(side, 0.0, 0.0)
		for i in 5:
			var p := hip.lerp(knee, 0.15 + 0.17 * float(i)) + Vector3.BACK * 0.07 + out * 0.06
			_card(m, p, (Vector3.BACK * 0.8 + Vector3.DOWN * 0.6).normalized(), out, 0.24, 0.09, int(bone["thigh_" + side_name]), Vector3.DOWN * 0.04)


# --------------------------------------------------------------------------- animation

func _rot(bone_name: String, x: float, y: float = 0.0, z: float = 0.0) -> void:
	skeleton.set_bone_pose_rotation(int(bone[bone_name]), Quaternion.from_euler(Vector3(x, y, z)))


func animate(delta: float) -> void:
	if skeleton == null:
		return
	if uses_model():
		_animate_model(delta)
		return
	_time += delta
	var live := 1.0 - anim_dead
	var sfrac := clampf(absf(anim_speed) / run_speed, 0.0, 1.25)
	var s01 := minf(sfrac, 1.0)
	var moving := smoothstep(0.01, 0.1, sfrac) * live
	var stride := lerpf(float(spec["stride_walk"]), float(spec["stride_run"]), s01) * scale.x
	phase = fposmod(phase + anim_speed * delta / maxf(stride, 0.1), 1.0)
	var ph := phase * TAU
	var swing := float(spec["leg_swing"]) * lerpf(0.4, 1.0, s01) * moving
	_turn_s = lerpf(_turn_s, anim_turn, 1.0 - exp(-7.0 * delta))
	_look_yaw_s = lerpf(_look_yaw_s, clampf(look_yaw, -1.3, 1.3), 1.0 - exp(-6.0 * delta))
	_look_pitch_s = lerpf(_look_pitch_s, clampf(look_pitch, -0.7, 0.7), 1.0 - exp(-6.0 * delta))
	var breath := sin(_time * 1.6)
	var idle := (1.0 - moving) * live

	# Resting, sniffing, calling. A rest is a deeper fold of the stalking crouch (lying
	# also lowers the head); anim_crouch is borrowed for this frame and put back below.
	var rest_goal := float(anim_rest) if (absf(anim_speed) < 0.3 and anim_air < 0.5 and live > 0.5) else 0.0
	_gen_rest = move_toward(_gen_rest, rest_goal, delta * (REST_RATE if rest_goal > 0.0 or absf(anim_speed) < 0.3 else 4.0))
	var sit := clampf(_gen_rest, 0.0, 1.0)
	var lie := clampf(_gen_rest - 1.0, 0.0, 1.0)
	_gen_sniff = maxf(_gen_sniff - delta, 0.0)
	_gen_call = maxf(_gen_call - delta, 0.0)
	var sniff := clampf(minf((SNIFF_TIME - _gen_sniff) * 3.0, _gen_sniff * 3.0), 0.0, 1.0) if _gen_sniff > 0.0 else 0.0
	var calling := clampf(minf((CALL_TIME - _gen_call) * 4.0, _gen_call * 3.0), 0.0, 1.0) if _gen_call > 0.0 else 0.0
	var crouch_given := anim_crouch
	var head_down_given := anim_head_down
	anim_crouch = minf(maxf(anim_crouch, sit * 1.2) + lie * 0.25, 1.45)
	anim_head_down = maxf(anim_head_down, maxf(sniff, lie * 0.45)) - calling * 0.4

	# Root: bob with the stride, sink into a crouch, bank into turns.
	var hip_rest: Vector3 = bone_local["hips"]
	var bob := -cos(ph * 2.0) * float(spec["bob"]) * moving
	var crouch_drop := anim_crouch * hip_rest.y * 0.30
	var dead_drop := anim_dead * hip_rest.y * 0.12
	skeleton.set_bone_pose_position(int(bone["hips"]), hip_rest + Vector3(0.0, bob - crouch_drop - dead_drop + breath * 0.004 * idle, 0.0))
	var bank := clampf(_turn_s * 0.11 * (0.35 + s01), -0.4, 0.4) * live
	var sway_yaw := sin(ph) * 0.07 * moving
	var flinch := anim_flinch * sin(_time * 38.0) * 0.07
	var root_pitch := anim_pitch + anim_crouch * 0.10 - anim_lunge * 0.10 + anim_pounce * 0.35 + flinch - s01 * 0.05 * moving
	_rot("hips", root_pitch, sway_yaw, bank + sin(ph) * 0.045 * moving + flinch)
	_rot("spine1", -anim_crouch * 0.08 + breath * 0.006 * idle, -sway_yaw * 0.55 - _turn_s * 0.02, -bank * 0.25)
	_rot("spine2", -anim_crouch * 0.06 - anim_lunge * 0.12, -sway_yaw * 0.45 - _turn_s * 0.02, -bank * 0.25)

	# Neck and head: stretch forward at speed, drop when stalking or feeding, follow the look target.
	var stretch := s01 * 0.32 * moving + anim_crouch * 0.42 + anim_lunge * 0.5
	var down := anim_head_down
	var ly := _look_yaw_s * live
	var lp := _look_pitch_s * live
	var sag := anim_dead * 0.5
	_rot("neck1", -stretch - down * 0.95 + lp * 0.3 - sag - root_pitch * 0.3, ly * 0.3, 0.0)
	_rot("neck2", -stretch * 0.55 - down * 0.55 + lp * 0.3 - sag * 0.5, ly * 0.3, 0.0)
	_rot("head", stretch * 1.45 + down * 0.35 + lp * 0.4 + anim_bite * 0.2 - root_pitch * 0.4 + sin(ph * 2.0) * 0.02 * moving, ly * 0.4, -bank * 0.4)
	_rot("jaw", -(maxf(anim_bite, calling * 0.75) * 0.8 + anim_dead * 0.25 + maxf(breath, 0.0) * 0.03 * s01), 0.0, 0.0)
	if hide_head:
		skeleton.set_bone_pose_scale(int(bone["neck1"]), Vector3(0.001, 0.001, 0.001))

	# Tail: lags behind turns, snakes with the stride, hangs when dead.
	for i in 5:
		var k := float(i + 1)
		var target := -_turn_s * 0.075 * (0.6 + 0.2 * k) * live
		var rate := 9.0 / (1.0 + 0.6 * k)
		_tail_yaw[i] = lerpf(_tail_yaw[i], target, 1.0 - exp(-rate * delta))
		var yaw := _tail_yaw[i] + sin(ph - k * 0.55) * 0.055 * moving + sin(_time * 0.8 + k * 0.5) * 0.035 * idle
		var pitch := -0.03 * s01 * moving + sin(ph * 2.0 - k * 0.6) * 0.02 * moving + anim_dead * 0.16 - anim_pounce * 0.06 + anim_crouch * 0.02 - root_pitch * 0.2
		_rot("tail%d" % (i + 1), pitch, yaw, 0.0)

	# Legs.
	_leg("L", ph, swing, s01)
	_leg("R", ph + PI, swing, s01)
	if _quad:
		_front_leg("L", ph + PI, swing)
		_front_leg("R", ph, swing)
	else:
		_arm("L", ph + PI, s01 * moving, 1.0)
		_arm("R", ph, s01 * moving, -1.0)
	anim_crouch = crouch_given
	anim_head_down = head_down_given


func _leg(side_name: String, p: float, swing: float, s01: float) -> void:
	var s := sin(p)
	var c := cos(p)
	var flex := maxf(c, 0.0)
	var push := maxf(-s, 0.0) * (1.0 if c < 0.0 else 0.0)
	var k := swing / maxf(float(spec["leg_swing"]), 0.001)
	var reach := 0.75 + 0.25 * s01
	var thigh := swing * s * reach + anim_crouch * 0.5 + anim_air * 0.3 + anim_pounce * 0.75 + anim_dead * 0.35
	var shin := -(0.10 + 0.95 * flex) * k - anim_crouch * 0.8 - anim_air * 0.55 + anim_pounce * 0.45 - anim_dead * 0.3
	var meta := (0.75 * flex - 0.45 * push) * k + anim_crouch * 0.42 + anim_air * 0.35 - anim_pounce * 0.2
	if _quad:
		shin *= 0.45
		meta *= 0.4
	var stance := smoothstep(-0.25, 0.25, -c)
	var total := thigh + shin + meta
	var foot := lerpf(-total * 0.45 - 0.25 * k, -total, stance) * (1.0 - anim_pounce) - anim_pounce * 0.7
	_rot("thigh_" + side_name, thigh)
	_rot("shin_" + side_name, shin)
	_rot("meta_" + side_name, meta)
	_rot("foot_" + side_name, foot)


func _front_leg(side_name: String, p: float, swing: float) -> void:
	var s := sin(p)
	var flex := maxf(cos(p), 0.0)
	var k := swing / maxf(float(spec["leg_swing"]), 0.001)
	var upper := swing * s * 0.8 - anim_dead * 0.3
	var fore := -(0.05 + 0.6 * flex) * k
	_rot("arm_" + side_name, upper)
	_rot("forearm_" + side_name, fore)
	_rot("hand_" + side_name, -(upper + fore) * 0.8 + 0.3 * flex * k)


func _arm(side_name: String, p: float, run: float, mirror: float) -> void:
	var s := sin(p)
	var claw := anim_claw
	var pounce := anim_pounce
	_rot("arm_" + side_name, s * 0.12 * run + claw * 1.0 + pounce * 0.9 - anim_crouch * 0.1, 0.0, mirror * (claw * 0.35 + pounce * 0.25))
	_rot("forearm_" + side_name, -claw * 0.7 + pounce * 0.3 + anim_dead * 0.2, 0.0, 0.0)
	_rot("hand_" + side_name, claw * 0.5 - pounce * 0.3, 0.0, 0.0)


# --------------------------------------------------------------------------- bought models

## Where the player's eyes are on a model seen in first person, in metres from the joint
## at the back of the skull: x to the animal's left, y up, z forward along the snout.
const FP_EYE := Vector3(0.0, 0.27, 0.2)
## Tips the snout down from where the model's rest pose puts it (which is well below
## the line of sight), in radians. Negative lifts it into view.
const FP_SNOUT_DROP := -0.6

func uses_model() -> bool:
	return not model.is_empty()


## True while the animal is sitting or lying, or still getting down or back up. An owner
## that wants to move off sets anim_rest to 0 and waits for this to clear (it stays set
## while the body is not being animated, so owners should not wait for ever).
func rest_busy() -> bool:
	if uses_model():
		return _rest_pose != 0 or _rest_move != ""
	return _gen_rest > 0.08


## Tells the body that something happened which a bought model has a clip for.
## `kind` is "attack", "roar" or "hit"; for an attack, `lead` is how many seconds from
## now the blow lands (0 for right away). Also "sniff" (head down to the ground for a
## moment) and "call" (a short call with the head up), for an animal standing still.
## Generated bodies ignore attack, roar and hit (their poses come from the anim_*
## fields alone) and play sniff and call as a short pose of their own.
func act(kind: String, lead: float = 0.0) -> void:
	if not uses_model():
		if kind == "sniff":
			_gen_sniff = SNIFF_TIME
		elif kind == "call":
			_gen_call = CALL_TIME
		return
	if _was_dead:
		return
	var clips: Dictionary = model["meta"]["clips"]
	match kind:
		"sniff":
			if _shot == "" and not rest_busy():
				_start_shot("eat_start", 1.0, 0.0, 0.3)
		"call":
			if _shot == "" and not rest_busy():
				_start_shot("roar_2" if _player.has_animation("roar_2") else "roar", 1.2, 0.0, 0.25)
		"attack":
			# At a run there are attacks made in stride; otherwise one from a standstill.
			var running := absf(anim_speed) > _band(clips, "trot", "run")
			var options: Array = ["run_attack_1", "run_attack_2"] if running else ["attack_1", "attack_2", "attack_3", "attack_4", "attack_6"]
			var pick: String = options[randi() % options.size()]
			if not clips.has(pick):
				return
			var strike := float(clips[pick].get("strike", 0.4))
			if lead > 0.05:
				# Wound up in advance: time the clip so its blow lands when the game's does.
				_start_shot(pick, clampf(strike / lead, 0.6, 2.4), 0.0, 0.12)
			else:
				# No warning: join the clip a moment before the blow.
				_start_shot(pick, 1.1, maxf(strike - 0.2, 0.0), 0.08)
		"roar":
			if not _shot.contains("attack"):
				_start_shot("roar" if randf() < 0.6 else "roar_2", 1.0, 0.0, 0.25)
		"hit":
			# Not on every bite, and never over an attack: an animal mobbed by the pack
			# would otherwise do nothing but flinch.
			if _hit_wait <= 0.0 and _shot == "":
				_start_shot(["hit_front", "hit_back", "hit_side"][randi() % 3], 1.5, 0.0, 0.08)
				_hit_wait = randf_range(2.0, 3.5)


func _build_model(shadow_only: bool) -> void:
	model = DinoModels.load_model(String(spec["id"]))
	var meta: Dictionary = model["meta"]
	_model_root = (model["scene"] as PackedScene).instantiate()
	_model_root.name = "Model"
	add_child(_model_root)
	# The model faces +Z at its own size; the game's animals face -Z, with their hips
	# where the species says.
	_model_scale = float((spec["leg"]["hip"] as Array)[1]) / float(meta["hip_height"]) * float(model["fit"])
	_model_root.rotation.y = PI
	_model_root.scale = Vector3.ONE * _model_scale
	skeleton = _model_root.find_children("*", "Skeleton3D", true, false)[0]
	_player = _model_root.find_children("*", "AnimationPlayer", true, false)[0]
	# The owner decides when (and how often) the animal animates, by calling animate().
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip: String in _player.get_animation_list():
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if DinoModels.LOOPS.has(clip) else Animation.LOOP_NONE

	_levels.clear()
	var found := _model_root.find_children("Level*", "MeshInstance3D", true, false)
	found.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var tall := float(spec["height"])
	var near := tall * 11.0
	var far := tall * 28.0
	for i in found.size():
		var mi: MeshInstance3D = found[i]
		mi.material_override = model["material"]
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		mi.extra_cull_margin = 2.0
		_levels.append(mi)
		if shadow_only:
			# The player's own shadow: the lightest level, never seen itself.
			mi.visible = i == found.size() - 1
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		# Full detail close up, lighter with distance. The margins stop a level
		# flickering when the camera sits on a boundary.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i > 0:
			mi.visibility_range_begin = near if i == 1 else far
			mi.visibility_range_begin_margin = tall * (1.0 if i == 1 else 2.0)
		if i < found.size() - 1:
			mi.visibility_range_end = near if i == 0 else far
			mi.visibility_range_end_margin = tall * (1.0 if i == 0 else 2.0)
	if not shadow_only and not found.is_empty():
		# The lightest level casts the shadow for all of them.
		var caster: MeshInstance3D = (found[found.size() - 1] as MeshInstance3D).duplicate()
		caster.name = "Shadow"
		caster.visibility_range_begin = 0.0
		caster.visibility_range_begin_margin = 0.0
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		found[0].get_parent().add_child(caster)
		_levels.append(caster)
	mesh_instance = _levels[0] if not _levels.is_empty() else null

	# The model's bones, under the names this file uses for the generated skeleton.
	_mb = {
		"base": skeleton.find_bone("Base"), "neck1": skeleton.find_bone("Neck_1"), "neck2": skeleton.find_bone("Neck_2"),
		"head": skeleton.find_bone("Head"), "jaw": skeleton.find_bone("Mouth"),
	}
	for side: String in ["L", "R"]:
		_mb["thigh_" + side] = skeleton.find_bone("Leg_1." + side)
		_mb["shin_" + side] = skeleton.find_bone("Leg_2." + side)
		_mb["meta_" + side] = skeleton.find_bone("Leg_3." + side)
		_mb["foot_" + side] = skeleton.find_bone("Leg_Base." + side)
	bone = {"hips": _mb["base"], "head": _mb["head"], "jaw": _mb["jaw"], "neck1": _mb["neck1"], "neck2": _mb["neck2"]}

	_jaw_open = _find_jaw_open()
	_wants_sprint = SPRINTERS.has(String(spec["id"]))
	_sprinter = false
	_own_eyes = false
	_stride = 1.0
	if _wants_sprint:
		_mb["pelvis"] = skeleton.find_bone("Spine")
		_mb["waist"] = skeleton.find_bone("Spine_1")
		_tail_bones = PackedInt32Array()
		for bone_name: String in ["Tail", "Tail_1", "Tail_2", "Tail_3", "Tail_4", "Tail_5", "Tail_6"]:
			_tail_bones.append(skeleton.find_bone(bone_name))
		if not model.has("gait") and is_inside_tree():
			model["gait"] = _measure_gait("run")
		_sprinter = model.has("gait")
	# For first person (see lock_head_to): how the head sits when the animal looks dead
	# ahead, and where on the head its eyes are.
	var head_rest := skeleton.get_bone_global_rest(_mb["head"])
	_fp_align = Basis(Vector3.UP, PI).inverse() * head_rest.basis.orthonormalized()
	# (Which way the snout points, as the head bone sees it: the models face +Z.)
	_snout_local = head_rest.basis.orthonormalized().inverse() * Vector3(0.0, 0.0, 1.0)
	_left_local = head_rest.basis.orthonormalized().inverse() * Vector3(1.0, 0.0, 0.0)
	_hold = 0.0
	_hold_set = false
	_fp_anchor = head_rest.affine_inverse() * (head_rest.origin + FP_EYE / _model_scale)
	_clip = ""
	_shot = ""
	_was_dead = false
	_idle_left = randf_range(4.0, 12.0)
	_player.play("idle")
	_player.seek(randf() * 3.0, true)
	_clip = "idle"


## Makes this the player's own body as seen from its own eyes: full detail at any
## distance, no shadow (the player's shadow comes from a separate body), nothing else.
func set_first_person() -> void:
	if not uses_model():
		return
	# (Seen from its own eyes it keeps the plain run: the sprint's pose is for those
	# looking on, and the snout in view should not shift about.)
	_own_eyes = true
	for i in _levels.size():
		var mi := _levels[i]
		mi.visible = i == 0
		mi.visibility_range_begin = 0.0
		mi.visibility_range_end = 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## First person: turns the head to look exactly where `cam` looks, then moves the whole
## body so that its eyes sit on the camera. Call after animate(). The clips still move
## the jaw, neck and body; the snout itself stays put in the view. `lift` tips the snout
## up (radians), which is how a bite shows from behind the eyes.
func lock_head_to(cam: Camera3D, lift: float = 0.0) -> void:
	if not uses_model():
		return
	var head: int = _mb["head"]
	var body_turn := skeleton.global_transform.basis.orthonormalized()
	var want := body_turn.inverse() * cam.global_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, lift - FP_SNOUT_DROP) * _fp_align
	var parent := skeleton.get_bone_parent(head)
	if parent >= 0:
		want = skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * want
	skeleton.set_bone_pose_rotation(head, want.get_rotation_quaternion())
	var eyes := skeleton.global_transform * (skeleton.get_bone_global_pose(head) * _fp_anchor)
	global_position += cam.global_transform.origin - eyes


func _apply_model_look() -> void:
	# The model has its own skin. The customiser's hide colour shifts it: the species'
	# usual colour leaves the texture as it is, and other choices tint it from there.
	var usual: Color = spec["base_color"]
	var want: Color = look.get("base_color", usual)
	var tint := Color(
		clampf(want.r / maxf(usual.r, 0.02), 0.3, 2.4),
		clampf(want.g / maxf(usual.g, 0.02), 0.3, 2.4),
		clampf(want.b / maxf(usual.b, 0.02), 0.3, 2.4))
	_set_model_value("tint", tint)
	_set_model_value("eye_color", look.get("eye_color", spec["eye_color"]))
	# (On a model the marking keeps the light and dark of the skin under it: the shader
	# sees to that.)
	_set_model_value("mark", _mark_of(look))
	_set_model_value("mark_color", look.get("mark_color", Color(0.05, 0.04, 0.03)))
	_set_model_value("scars", Vector2(float(look.get("scars", 0)), float(look.get("scar_sides", 0))))
	var s := float(look.get("size", 1.0))
	scale = Vector3(s, s, s)


func _set_model_value(key: String, value: Variant) -> void:
	for mi in _levels:
		mi.set_instance_shader_parameter(key, value)


## The speed at which the animal changes from one gait's clip to the next.
func _band(clips: Dictionary, slow: String, fast: String) -> float:
	var k := _model_scale * scale.x
	return sqrt(float(clips[slow]["speed"]) * float(clips[fast]["speed"])) * k


func _start_shot(clip: String, rate: float, from: float, blend: float) -> void:
	if not _player.has_animation(clip):
		return
	_player.play(clip, blend)
	if from > 0.0:
		_player.seek(from, false)
	_shot = clip
	_shot_rate = rate
	_shot_left = (_player.get_animation(clip).length - from) / rate
	_clip = ""


func _animate_model(delta: float) -> void:
	_time += delta
	var clips: Dictionary = model["meta"]["clips"]
	if _wants_sprint and not _sprinter:
		# Built before it was in the scene, where a clip cannot be stepped through:
		# measure the stride now (once per species), and start its clip again after.
		if not model.has("gait") and is_inside_tree() and _shot == "":
			model["gait"] = _measure_gait("run")
			_clip = ""
		_sprinter = model.has("gait")
	var speed := absf(anim_speed)
	var y := global_position.y
	if delta > 0.0:
		_vy = lerpf(_vy, (y - _last_y) / delta, 0.5)
	_last_y = y
	_hit_wait = maxf(_hit_wait - delta, 0.0)

	if anim_dead > 0.0:
		# One of the falls, played once; the player then holds its last frame.
		if not _was_dead:
			_was_dead = true
			_start_shot(["die_front", "die_back", "die_side"][randi() % 3], 1.0, 0.0, 0.15)
		_player.speed_scale = 1.0
		_player.advance(delta)
		_pose_model(delta, false)
		return
	if _was_dead:
		_was_dead = false
		_shot = ""
		_clip = ""
	_update_rest(delta, speed)

	var rate := 1.0
	if _shot != "":
		_shot_left -= delta
		rate = _shot_rate
		# A roar or a flinch gives way once the animal is on the move; an attack plays out.
		if not _shot.contains("attack") and speed > _band(clips, "walk", "trot"):
			_shot_left = minf(_shot_left, 0.0)
		if _shot_left <= 0.15:
			_shot = ""
	if _shot == "":
		var want := "idle"
		rate = 1.0
		if anim_air > 0.5 or anim_pounce > 0.5:
			want = "air_up" if _vy > 2.0 else ("air_down" if _vy < -2.5 else "air_flat")
		elif speed < 0.3:
			if _rest_pose != 0:
				# Sitting or lying, or on the way down or up.
				want = _rest_clip()
			elif anim_head_down > 0.6:
				# Feeding: down for a mouthful, then up to swallow, over and over.
				_idle_left -= delta
				if _idle_left <= 0.0 or (_clip != "eat" and _clip != "eat_start"):
					var bend := _clip != "eat_start"
					_idle_clip = "eat_start" if bend else "eat"
					_idle_left = float(clips[_idle_clip]["length"]) * (1.0 if bend else randf_range(0.6, 1.0))
				want = _idle_clip if _idle_clip.begins_with("eat") else "eat_start"
			else:
				# Mostly the plain idle, with one of the others now and then.
				_idle_left -= delta
				if _idle_clip.begins_with("eat"):
					_idle_clip = "idle"
					_idle_left = randf_range(6.0, 14.0)
				if _idle_left <= 0.0:
					_idle_clip = "idle" if _idle_clip != "idle" else ("idle_2" if randf() < 0.5 else "idle_3")
					_idle_left = randf_range(6.0, 14.0) if _idle_clip == "idle" else float(clips[_idle_clip]["length"])
				want = _idle_clip
		else:
			# The gait whose own pace is nearest, played faster or slower so that the
			# feet keep up with the ground. A little slack stops it hunting between two.
			var k := _model_scale * scale.x
			var low := _band(clips, "walk", "trot")
			var high := _band(clips, "trot", "run")
			if _clip == "walk":
				low *= 1.08
			elif _clip == "trot":
				low *= 0.93
				high *= 1.08
			elif _clip == "run":
				high *= 0.93
			want = "walk" if speed < low else ("trot" if speed < high else "run")
			rate = clampf(speed / (float(clips[want]["speed"]) * k), 0.45, 3.4)
			var stride := 1.0
			if _sprinter and want == "run" and rate > 1.0:
				# Long strides, not fast legs: only part of the extra speed goes into
				# the legs' pace (see STRIDE_EASE).
				var eased := 1.0 + (rate - 1.0) * STRIDE_EASE
				stride = rate / eased
				rate = eased
			_stride = lerpf(_stride, stride, 1.0 - exp(-5.0 * delta))
		if not _player.has_animation(want):
			want = "idle"
		if want != _clip:
			var travelling := ["walk", "trot", "run"]
			_player.play(want, 0.22)
			if travelling.has(want):
				# Each animal has its own place in the stride. Changing gait, it carries
				# on from the same point; setting off, it starts from a point of its own.
				# (Starting every clip from its first frame put a whole pack that set off
				# together in step, foot for foot.)
				if not travelling.has(_clip):
					phase = randf()
				_player.seek(phase * float(clips[want]["length"]), false)
			elif want == "idle" or want == "swim" or want == "swim_idle":
				# The same for standing: not every chest rising and falling together.
				_player.seek(randf() * float(clips[want]["length"]), false)
			_clip = want
		if _clip == "walk" or _clip == "trot" or _clip == "run":
			phase = fposmod(_player.current_animation_position / float(clips[_clip]["length"]), 1.0)
	_player.speed_scale = rate * (_cadence if _shot == "" else 1.0)
	_player.advance(delta)
	_pose_model(delta, true)


## Sitting and lying on a model: down with the "_down" clip, then the resting loop, and
## up with the "_up" clip before anything else. Moving off, leaving the ground or any
## other clip (a flinch, an attack) ends a rest at once.
func _update_rest(delta: float, speed: float) -> void:
	if _shot != "" or speed >= 0.3 or anim_air > 0.5 or anim_pounce > 0.5:
		_rest_pose = 0
		_rest_move = ""
		return
	if _rest_move != "":
		_rest_left -= delta
		if _rest_left <= 0.15:
			if _rest_move == "up":
				_rest_pose = 0
			_rest_move = ""
		return
	if anim_rest == _rest_pose:
		return
	if _rest_pose == 0:
		_rest_pose = clampi(anim_rest, 1, 2)
		_rest_move = "down"
	else:
		_rest_move = "up"
	var clips: Dictionary = model["meta"]["clips"]
	var c := _rest_clip()
	_rest_left = float(clips[c]["length"]) if (clips.has(c) and _player.has_animation(c)) else 0.0


## The clip for the rest the model is in: "sit", "sit_down", "lie_up" and so on.
func _rest_clip() -> String:
	var base := "sit" if _rest_pose == 1 else "lie"
	if _rest_move == "":
		return base
	return base + "_" + _rest_move


## Turns one bone about the model's own axes (through the bone's joint), on top of
## whatever the clip put there. Only the bone's rotation is written: its place and size
## stay exactly as the clip (or the model's rest pose) has them.
func _turn_bone(idx: int, pitch_up: float, yaw_left: float = 0.0, roll_left: float = 0.0) -> void:
	if idx < 0:
		return
	var turned := Basis(Vector3.UP, yaw_left) * Basis(Vector3.RIGHT, -pitch_up) * Basis(Vector3.BACK, -roll_left) * skeleton.get_bone_global_pose(idx).basis.orthonormalized()
	var parent := skeleton.get_bone_parent(idx)
	if parent >= 0:
		turned = skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * turned
	skeleton.set_bone_pose_rotation(idx, turned.get_rotation_quaternion())


## How the model itself opens its jaw: the jaw bone's place and rotation at the widest
## moment of its roar. (The jaw bone does not sit on the jaw's hinge, so simply turning
## it swings the whole jaw off the skull. The roar moves it the way the artist meant.)
func _find_jaw_open() -> Array:
	var jaw: int = _mb["jaw"]
	if jaw < 0 or not _player.has_animation("roar"):
		return []
	var anim := _player.get_animation("roar")
	var rot_track := -1
	var pos_track := -1
	for t in anim.get_track_count():
		if String(anim.track_get_path(t)).ends_with(":" + skeleton.get_bone_name(jaw)):
			if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				rot_track = t
			elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
				pos_track = t
	if rot_track < 0:
		return []
	var shut := skeleton.get_bone_rest(jaw).basis.get_rotation_quaternion()
	var widest := 0.0
	var at := 0.0
	for k in anim.track_get_key_count(rot_track):
		var angle := shut.angle_to(anim.track_get_key_value(rot_track, k))
		if angle > widest:
			widest = angle
			at = anim.track_get_key_time(rot_track, k)
	var place := skeleton.get_bone_rest(jaw).origin if pos_track < 0 else anim.position_track_interpolate(pos_track, at)
	return [place, anim.rotation_track_interpolate(rot_track, at)]


## What the clips do not know: the slope underfoot, the lean into a turn, where the
## animal is looking, a stalking crouch, and a jaw the owner is holding open.
func _pose_model(delta: float, alive: bool) -> void:
	var live := 1.0 if alive else 0.0
	var s01 := clampf(absf(anim_speed) / run_speed, 0.0, 1.0)
	_turn_s = lerpf(_turn_s, anim_turn, 1.0 - exp(-7.0 * delta))
	_look_yaw_s = lerpf(_look_yaw_s, clampf(look_yaw, -1.3, 1.3), 1.0 - exp(-6.0 * delta))
	_look_pitch_s = lerpf(_look_pitch_s, clampf(look_pitch, -0.7, 0.7), 1.0 - exp(-6.0 * delta))
	var bank := clampf(_turn_s * 0.11 * (0.35 + s01), -0.4, 0.4) * live
	# A raptor at a sprint (0 below a canter, 1 flat out): see the block further down.
	var sprint := 0.0
	if _sprinter and not _own_eyes and _clip == "run" and _shot == "" and anim_air < 0.5:
		sprint = smoothstep(0.25, 0.75, s01) * live
		bank = lerpf(bank, clampf(_turn_s * SPRINT_BANK, -SPRINT_BANK_MOST, SPRINT_BANK_MOST), sprint)
	# (The line of the body, as against what keeps time with the run clip, eases in.)
	_sprint_pose = lerpf(_sprint_pose, sprint, 1.0 - exp(-SPRINT_EASE * delta))
	var pose := _sprint_pose
	# (No stalking crouch on top of a sit or a lie: the clips fold the legs themselves.)
	var crouch := anim_crouch * live * (0.0 if _rest_pose != 0 else 1.0)

	# Stalking: fold the legs, then lower the body by however much that lifted the feet.
	if crouch > 0.01:
		var before := _feet_height()
		for side: String in ["L", "R"]:
			_turn_bone(_mb["thigh_" + side], crouch * 0.5)
			_turn_bone(_mb["shin_" + side], -crouch * 0.8)
			_turn_bone(_mb["meta_" + side], crouch * 0.42)
			_turn_bone(_mb["foot_" + side], -crouch * 0.12)
		# (The hips are the one bone whose place is moved by hand. Every clip sets it
		# afresh each frame, so nothing builds up.)
		var base := skeleton.get_bone_global_pose(_mb["base"])
		base.origin.y -= _feet_height() - before
		skeleton.set_bone_global_pose(_mb["base"], base)
	_turn_bone(_mb["base"], anim_pitch, 0.0, bank)

	# A raptor at a sprint. Everything here is read off the legs as the clip has them
	# this frame (how far each thigh is ahead of or behind its middle place), so it
	# keeps time with the feet whatever the clip is doing.
	var apart := 0.0
	var tip := SPRINT_TIP * pose
	if sprint > 0.01:
		var gait: Dictionary = model["gait"]
		var left := _thigh_pitch("L") - float(gait["thigh_L"])
		var right := _thigh_pitch("R") - float(gait["thigh_R"])
		apart = clampf(left - right, -1.4, 1.4) * sprint
		# Longer strides: each thigh swings further the way it is already going, and the
		# foot that is off the ground is folded up higher behind.
		var reach := clampf(_stride - 1.0, 0.0, STRIDE_REACH) * sprint
		for side: String in ["L", "R"]:
			var swing := left if side == "L" else right
			var foot_up := clampf((skeleton.get_bone_global_pose(_mb["foot_" + side]).origin.y - float(gait["foot_low"])) / maxf(float(gait["foot_lift"]), 0.001), 0.0, 1.0)
			var kick := foot_up * clampf(0.3 - swing, 0.0, 1.0) * KICK_UP * sprint
			_turn_bone(_mb["thigh_" + side], swing * reach)
			_turn_bone(_mb["shin_" + side], -kick)
			_turn_bone(_mb["meta_" + side], kick * 0.7)
		# The bound: the hips rise and fall further than the clip has them.
		var base := skeleton.get_bone_global_pose(_mb["base"])
		var up := (base.origin.y - float(gait["hip_y"])) * sprint
		base.origin.y += up * BOUND * (1.0 if up > 0.0 else BOUND_SINK)
		skeleton.set_bone_global_pose(_mb["base"], base)
	if pose > 0.01:
		# The line of the body. The legs are straighter than the clip has them, so the
		# hips ride high, and the body tips forward over the hips, which also twist
		# towards the leading leg and rock over the standing one. The thighs are turned
		# back by as much as the hips were tipped, and the body is then set down (or up)
		# by whatever all that did to the lower foot, so the foot on the ground stays on
		# it. (The tail hangs from the hips' parent, not from the hips, so it is raised
		# into the same line further down.)
		var stood := _low_foot()
		_turn_bone(_mb["pelvis"], -tip, -apart * HIP_TWIST, -apart * HIP_ROCK)
		var tall := SPRINT_TALL * pose
		for side: String in ["L", "R"]:
			_turn_bone(_mb["thigh_" + side], tip - tall * 0.5)
			_turn_bone(_mb["shin_" + side], tall * 0.8)
			_turn_bone(_mb["meta_" + side], -tall * 0.42)
			_turn_bone(_mb["foot_" + side], tall * 0.12)
		var base := skeleton.get_bone_global_pose(_mb["base"])
		base.origin.y -= _low_foot() - stood
		skeleton.set_bone_global_pose(_mb["base"], base)
		# The waist turns back against the hips' twist and rock, so it is the rump that
		# sways and the chest and shoulders stay square on. (Turned back further forward,
		# along the chest, the whole trunk swung with the hips and carried the head 20 cm
		# from side to side.)
		_turn_bone(_mb["waist"], 0.0, apart * HIP_TWIST, apart * HIP_ROCK * 0.85)
	if _sprinter and not _tail_bones.is_empty():
		# The tail. Its curl into a turn passes down it joint by joint, each a little
		# late. At a sprint its root is raised so that it lies along the line of the
		# back, it curls up towards the tip, and it repeats what the hips are doing (read
		# from the run clip, measured once), later and later towards the tip.
		var gait: Dictionary = model["gait"]
		# (Only asked for while the run clip is playing: a player with no clip complains.)
		var at := fposmod(_player.current_animation_position / float(gait["length"]), 1.0) if sprint > 0.01 else 0.0
		var lead := -_turn_s * sprint
		for i in _tail_bones.size():
			_tail_swing[i] = lerpf(_tail_swing[i], lead, 1.0 - exp(-float(TAIL_FOLLOW[i]) * delta))
			lead = _tail_swing[i]
			var yaw := _tail_swing[i] * TAIL_TURN
			var lift := float(TAIL_LIFT[i]) * pose + (tip * TAIL_CARRY if i == 0 else 0.0)
			if sprint > 0.01:
				var then := at - float(TAIL_LAG[i])
				yaw -= _gait_at(gait["swing"], then) * float(TAIL_SWING[i]) * sprint
				lift -= _gait_at(gait["bob"], then) * float(TAIL_FLICK[i]) * sprint
			if absf(yaw) + absf(lift) > 0.0005:
				# (The tail points backwards, so tipping the bone "down" raises it.)
				_turn_bone(_tail_bones[i], -lift, yaw)

	var ly := _look_yaw_s * live
	var lp := _look_pitch_s * live
	var down := anim_head_down * live * (0.0 if _clip.begins_with("eat") else 1.0)
	# At a sprint the neck is raised in a curve. On the move the head is then held where
	# it is, level, while the body works under it (see _hold_head); at a sprint the
	# snout is also brought to the level. The head's own share of a look goes on after
	# all that, so a glance is as quick as ever. It looks a little into a turn.
	var stretch := crouch * 0.3
	var raised := NECK_UP * pose
	ly += clampf(_turn_s * 0.09, -0.3, 0.3) * sprint
	_hold_shoulders(delta)
	_turn_bone(_mb["neck1"], lp * 0.3 - down * 0.6 - stretch + raised * 0.6, ly * 0.3)
	_turn_bone(_mb["neck2"], lp * 0.3 - down * 0.4 - stretch * 0.5 + raised * 0.4, ly * 0.3)
	_turn_bone(_mb["head"], down * 0.3 + stretch * 1.1, 0.0, -bank * (0.4 + 0.3 * sprint))
	_hold_head(delta, alive)
	if pose > 0.01:
		_turn_bone(_mb["head"], (SNOUT_LEVEL - snout_pitch()) * pose)
	_turn_bone(_mb["head"], lp * 0.4, ly * 0.4)
	if _shot == "" and anim_bite > 0.02 and alive and not _jaw_open.is_empty():
		# A jaw the owner is holding open, between clips: part of the way to the roar's.
		var jaw: int = _mb["jaw"]
		var k := minf(anim_bite, 1.0) * 0.7
		skeleton.set_bone_pose_position(jaw, skeleton.get_bone_pose_position(jaw).lerp(_jaw_open[0], k))
		skeleton.set_bone_pose_rotation(jaw, skeleton.get_bone_pose_rotation(jaw).slerp(_jaw_open[1], k))
	if hide_head and int(_mb["neck1"]) >= 0:
		skeleton.set_bone_pose_scale(_mb["neck1"], Vector3(0.001, 0.001, 0.001))


## How far forward a thigh is pointing, in radians from straight down (the models face +Z).
func _thigh_pitch(side: String) -> float:
	var d := skeleton.get_bone_global_pose(_mb["shin_" + side]).origin - skeleton.get_bone_global_pose(_mb["thigh_" + side]).origin
	return atan2(d.z, -d.y)


## What a travelling clip does with the legs and hips, measured by stepping through it
## once: the middle of each thigh's swing, the hips' middle height, and how low and how
## high a foot goes. The sprint (see _pose_model) is built on these. Shared by every
## animal of the species.
func _measure_gait(clip: String) -> Dictionary:
	var anim := _player.get_animation(clip)
	var steps := 24
	var thighs := {"L": PackedFloat32Array(), "R": PackedFloat32Array()}
	var hips := PackedFloat32Array()
	var foot_low := INF
	var foot_high := -INF
	_player.play(clip)
	for i in steps:
		_player.seek(anim.length * float(i) / steps, true)
		_player.advance(0.0)
		for side: String in ["L", "R"]:
			thighs[side].append(_thigh_pitch(side))
			var y := skeleton.get_bone_global_pose(_mb["foot_" + side]).origin.y
			foot_low = minf(foot_low, y)
			foot_high = maxf(foot_high, y)
		hips.append(skeleton.get_bone_global_pose(_mb["base"]).origin.y)
	_player.stop()
	var mid := {"L": 0.0, "R": 0.0}
	var hip := 0.0
	for i in steps:
		mid["L"] = float(mid["L"]) + thighs["L"][i] / steps
		mid["R"] = float(mid["R"]) + thighs["R"][i] / steps
		hip += hips[i] / steps
	# The stride as two waves, each from -1 to 1 round the clip: how far the left thigh
	# is ahead of the right, and how high the hips are. The tail plays these back.
	var swing := PackedFloat32Array()
	var bob := PackedFloat32Array()
	var most := 0.001
	var tall := 0.0001
	for i in steps:
		swing.append((thighs["L"][i] - float(mid["L"])) - (thighs["R"][i] - float(mid["R"])))
		bob.append(hips[i] - hip)
		most = maxf(most, absf(swing[i]))
		tall = maxf(tall, absf(bob[i]))
	for i in steps:
		swing[i] /= most
		bob[i] /= tall
	return {"thigh_L": float(mid["L"]), "thigh_R": float(mid["R"]), "hip_y": hip, "foot_low": foot_low,
		"foot_lift": foot_high - foot_low, "length": anim.length, "swing": swing, "bob": bob}


## One of the stride's waves (see _measure_gait) at a point in the stride, 0 to 1 and
## round again.
func _gait_at(wave: PackedFloat32Array, at: float) -> float:
	var x := fposmod(at, 1.0) * wave.size()
	var i := int(x) % wave.size()
	return lerpf(wave[i], wave[(i + 1) % wave.size()], x - floorf(x))


## The head's hold, for the species that sprint (see HEAD_FOLLOW): while the animal is
## travelling the head stays at a place that only slowly follows where the body carries
## it, and keeps its attitude the same way, with no roll at all. The neck's two joints
## are turned to put it there, one after the other, twice over.
func _hold_head(delta: float, alive: bool) -> void:
	var head: int = _mb["head"]
	var travelling := _clip == "walk" or _clip == "trot" or _clip == "run"
	var on := _wants_sprint and not _own_eyes and alive and travelling and _shot == "" and anim_air < 0.5 and anim_pounce < 0.5
	_hold = lerpf(_hold, 1.0 if on else 0.0, 1.0 - exp(-HEAD_HOLD_EASE * delta))
	if not _wants_sprint or _own_eyes:
		return
	var now := skeleton.get_bone_global_pose(head)
	var attitude := now.basis.get_rotation_quaternion()
	if _hold < 0.02 or not _hold_set:
		# Let go: the held place goes with the head, ready to take hold from where it is.
		_hold_pos = now.origin
		_hold_rot = attitude
		_hold_set = true
		return
	var k := 1.0 - exp(-HEAD_FOLLOW * delta)
	_hold_pos = _hold_pos.lerp(now.origin, k)
	_hold_rot = _hold_rot.slerp(attitude, k)
	var place := now.origin.lerp(_hold_pos, _hold)
	for again in 2:
		for joint: int in [int(_mb["neck2"]), int(_mb["neck1"])]:
			if joint < 0:
				continue
			var at := skeleton.get_bone_global_pose(joint)
			var have := skeleton.get_bone_global_pose(head).origin - at.origin
			var want := place - at.origin
			if have.length_squared() < 0.0000001 or want.length_squared() < 0.0000001:
				continue
			var turn := Quaternion(have.normalized(), want.normalized())
			var angle := turn.get_angle()
			if angle < 0.0005:
				continue
			if angle > HEAD_REACH:
				turn = Quaternion(turn.get_axis().normalized(), HEAD_REACH)
			_set_bone_turn(joint, Basis(turn) * at.basis.orthonormalized())
	# The attitude it had, held the same way, and then no roll: level across the eyes
	# however the body is banked or rocked.
	_set_bone_turn(head, Basis(attitude.slerp(_hold_rot, _hold)))
	var left := skeleton.get_bone_global_pose(head).basis.orthonormalized() * _left_local
	_turn_bone(head, 0.0, 0.0, asin(clampf(left.y, -1.0, 1.0)) * _hold)


## The first half of the head's hold: the trunk tips over the hips by however much
## keeps the shoulders at the height they have been at, so the hips bounce and the
## shoulders do not. (The legs hang from the hips and are turned back by as much.)
func _hold_shoulders(delta: float) -> void:
	if not _wants_sprint or _own_eyes:
		return
	var shoulder := skeleton.get_bone_global_pose(_mb["neck1"]).origin
	if _hold < 0.02 or not _hold_set:
		_shoulder_y = shoulder.y
		return
	_shoulder_y = lerpf(_shoulder_y, shoulder.y, 1.0 - exp(-HEAD_FOLLOW * delta))
	var hip := skeleton.get_bone_global_pose(_mb["pelvis"]).origin
	var span := maxf(Vector2(shoulder.z - hip.z, shoulder.y - hip.y).length(), 0.01)
	var see := clampf((shoulder.y - _shoulder_y) / span, -SEESAW_MOST, SEESAW_MOST) * _hold
	if absf(see) < 0.0005:
		return
	_turn_bone(_mb["pelvis"], -see)
	for side: String in ["L", "R"]:
		_turn_bone(_mb["thigh_" + side], see)


## Gives a bone a rotation stated in the skeleton's own space.
func _set_bone_turn(idx: int, turned: Basis) -> void:
	var parent := skeleton.get_bone_parent(idx)
	if parent >= 0:
		turned = skeleton.get_bone_global_pose(parent).basis.orthonormalized().inverse() * turned
	skeleton.set_bone_pose_rotation(idx, turned.get_rotation_quaternion())


## How far above level a model's snout is pointing right now (radians; 0 without a
## model). Level is how the head sits in the model's rest pose.
func snout_pitch() -> float:
	if not uses_model():
		return 0.0
	var snout := skeleton.get_bone_global_pose(_mb["head"]).basis.orthonormalized() * _snout_local
	return asin(clampf(snout.y, -1.0, 1.0))


## The height of whichever foot is lower (the one on the ground, if either is).
func _low_foot() -> float:
	return minf(skeleton.get_bone_global_pose(_mb["foot_L"]).origin.y, skeleton.get_bone_global_pose(_mb["foot_R"]).origin.y)


func _feet_height() -> float:
	return (skeleton.get_bone_global_pose(_mb["foot_L"]).origin.y + skeleton.get_bone_global_pose(_mb["foot_R"]).origin.y) * 0.5
