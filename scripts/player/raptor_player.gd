class_name RaptorPlayer
extends CharacterBody3D
## The player's velociraptor: first-person movement, leaps, pounces and attacks.
##
## Movement is momentum based. The raptor accelerates hard off the mark, builds to a
## sprint, cannot turn on the spot at full speed (it skids instead), keeps its speed
## through jumps and gains a little downhill. All the feel numbers are the constants
## below; the stat-dependent ones come from Game (sprint_speed(), leap_power(), ...).

signal leaped(kind: String, direction: Vector3, power: float)
signal struck(target: DinoAgent, kind: String, damage: float)
signal hurt(amount: float)
## Something hurt the player (the pack closes up round him and goes for it).
signal attacked(attacker: Node3D, amount: float)
signal died
signal respawned

const GRAVITY := 26.0
const FALL_MULT := 1.35
const EYE := 1.26
const COYOTE := 0.12
const JUMP_BUFFER := 0.13
const STALK_SPEED := 2.6
const BURST_ACCEL := 34.0
const SPRINT_ACCEL_LOW := 13.0
const SPRINT_ACCEL_HIGH := 6.0
const COAST_DECEL := 9.0
const BRAKE := 24.0
const TURN_SLOW := 14.0
const TURN_FAST := 3.1
const SKID_DECEL := 16.0
const AIR_WISH := 5.0
const AIR_ACCEL := 30.0
const AIR_STEER := 1.1
const BITE_CD := 0.42
const CLAW_CD := 0.3
const SWIM_DEPTH := 0.95
# The sense of speed. Each of these is multiplied by the "Sense of speed" setting.
## Degrees the view widens at a full sprint, on top of the 13 it always did.
const RUSH_FOV := 9.0
## Extra degrees for a moment when breaking into a sprint.
const SPRINT_PUNCH := 5.0
## Metres the eye drops at a full sprint (the raptor runs with its head low).
const RUSH_DROP := 0.24
## How hard each footfall jolts the view at a full sprint.
const STEP_JOLT := 0.2
## The fine shake at top speed (the same units as the hit shake, where 1 is violent).
const RUSH_TREMBLE := 0.05

var terrain: Terrain
var alive := true
var health := 100.0
var max_health := 100.0
var stalking := false
var coil := 0.0
var pouncing := false
var latched_to: DinoAgent
var grip := 1.0
var look_yaw := 0.0
var look_pitch := 0.0
var input_locked := false
var roar_cd := 0.0
var in_water := false
var last_target: DinoAgent

var rig: Node3D
var pivot: Node3D
var camera: Camera3D
var fp: FirstPersonBody
var shadow_body: DinoBody
## The player's own body seen from its own eyes, when the raptor has a bought model.
## Null otherwise, and the generated snout and jaws (fp) are shown instead.
var fp_model: DinoBody

var _coyote := 0.0
var _jump_buffer := 0.0
var _air_jumps := 0
var _was_on_floor := true
var _fall_speed := 0.0
var _turn_rate := 0.0
var _skid := 0.0
var _bite_cd := 0.0
var _claw_cd := 0.0
var _strike_kind := ""
var _strike_in := 0.0
var _hitstop := 0.0
var _regen_delay := 0.0
var _speed_buff := 1.0
var _buff_time := 0.0
var _latch_local := Vector3.ZERO
var _dead_time := 0.0
var _invuln := 0.0
var _swim := false

# Camera feel state.
var _stride := 0.0
var _bob := 0.0
var _crouch_s := 0.0
var _dip := 0.0
var _dip_v := 0.0
var _lean := 0.0
var _trauma := 0.0
var _rush := 0.0
var _fov_punch := 0.0
var _blur: ColorRect
var _punch := 0.0
var _thrust := 0.0
var _body_yaw := 0.0
var _air_s := 0.0
var _dust_t := 0.0
var _noise := FastNoiseLite.new()
var _scale := 1.0
var _built_feathers := -1
var _stuck_t := 0.0
var _wall_n := Vector3.ZERO
var _wall_side := 1.0
var _hit_wall := false


func setup(p_terrain: Terrain) -> void:
	terrain = p_terrain
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	safe_margin = 0.02
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.3
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position = Vector3(0.0, 0.65, 0.0)
	add_child(cs)

	rig = Node3D.new()
	rig.name = "CameraRig"
	rig.top_level = true
	rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(rig)
	pivot = Node3D.new()
	rig.add_child(pivot)
	camera = Camera3D.new()
	camera.near = 0.04
	camera.far = 1600.0
	camera.fov = float(Game.settings["fov"])
	pivot.add_child(camera)
	_build_speed_fx()
	camera.make_current()
	fp = FirstPersonBody.new()
	camera.add_child(fp)

	shadow_body = DinoBody.new()
	shadow_body.name = "ShadowBody"
	shadow_body.top_level = true
	shadow_body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(shadow_body)

	_noise.seed = 9
	_noise.frequency = 1.0
	apply_profile()
	Game.profile_changed.connect(apply_profile)
	Game.settings_changed.connect(_apply_settings)


func apply_profile() -> void:
	_scale = Game.body_scale()
	var old_max := max_health
	max_health = Game.max_health()
	health = clampf(health + (max_health - old_max), 1.0, max_health) if alive else health
	var feathers := int(Game.profile["feathers"])
	var rebuild := shadow_body.skeleton == null or feathers != _built_feathers
	if DinoModels.available("raptor"):
		if fp_model == null:
			fp_model = DinoBody.new()
			fp_model.name = "OwnBody"
			fp_model.top_level = true
			fp_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(fp_model)
			rebuild = true
		if rebuild:
			fp_model.build(Species.RAPTOR, Game.profile)
			fp_model.set_first_person()
		else:
			fp_model.apply_look(Game.profile)
	fp.with_model = fp_model != null
	if rebuild:
		_built_feathers = feathers
		fp.build(Game.profile)
		shadow_body.build(Species.RAPTOR, Game.profile, true)
	else:
		fp.apply_look(Game.profile)
		shadow_body.apply_look(Game.profile)
	shadow_body.run_speed = Game.sprint_speed()


func _apply_settings() -> void:
	pass


func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	look_yaw = yaw
	look_pitch = 0.0
	_body_yaw = yaw
	reset_physics_interpolation()


# --------------------------------------------------------------------------- helpers

func look_dir() -> Vector3:
	return -(Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)).z


func flat_look() -> Vector3:
	return Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Direction of travel, or where the raptor is looking when it is standing still.
func heading() -> Vector3:
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if hv.length() > 1.0:
		return hv.normalized()
	return flat_look()


func chest() -> Vector3:
	return global_position + Vector3.UP * (0.8 * _scale)


func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func speed_burst(mult: float, seconds: float) -> void:
	_speed_buff = maxf(_speed_buff, mult)
	_buff_time = maxf(_buff_time, seconds)


# --------------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if input_locked or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := 0.0021 * float(Game.settings["mouse_sensitivity"])
		var motion := event as InputEventMouseMotion
		look_yaw = wrapf(look_yaw - motion.relative.x * sens, -PI, PI)
		var dy := motion.relative.y * sens
		if bool(Game.settings["invert_y"]):
			dy = -dy
		look_pitch = clampf(look_pitch - dy, -1.45, 1.45)


func _gamepad_look(delta: float) -> void:
	if input_locked:
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length_squared() < 0.0001:
		return
	var sens := 2.6 * float(Game.settings["mouse_sensitivity"])
	look_yaw = wrapf(look_yaw - look.x * sens * delta, -PI, PI)
	var dy := look.y * sens * 0.7 * delta
	if bool(Game.settings["invert_y"]):
		dy = -dy
	look_pitch = clampf(look_pitch - dy, -1.45, 1.45)


# --------------------------------------------------------------------------- physics

func _physics_process(delta: float) -> void:
	_bite_cd = maxf(_bite_cd - delta, 0.0)
	_claw_cd = maxf(_claw_cd - delta, 0.0)
	roar_cd = maxf(roar_cd - delta, 0.0)
	_invuln = maxf(_invuln - delta, 0.0)
	if _buff_time > 0.0:
		_buff_time -= delta
		if _buff_time <= 0.0:
			_speed_buff = 1.0
	if not alive:
		_dead_tick(delta)
		return
	_regen_delay = maxf(_regen_delay - delta, 0.0)
	if _regen_delay <= 0.0 and health < max_health:
		health = minf(health + 5.0 * delta, max_health)
	_attack_input(delta)
	if latched_to != null:
		_latched_tick(delta)
		return
	if _hitstop > 0.0:
		# A few frames of frozen momentum sell the impact of a hit.
		_hitstop -= delta
		return
	_move(delta)


func _move(delta: float) -> void:
	var input := Vector2.ZERO
	if not input_locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Basis(Vector3.UP, look_yaw) * Vector3(input.x, 0.0, input.y)
	var wish_mag := minf(wish.length(), 1.0)
	var wish_dir := wish.normalized() if wish_mag > 0.01 else Vector3.ZERO
	var on_floor := is_on_floor()
	var sprint_top := Game.sprint_speed() * _speed_buff
	var trot_top := Game.trot_speed()

	# Water: wade in the shallows, swim once it is deep.
	var depth := Terrain.WATER_LEVEL - global_position.y
	in_water = depth > 0.12
	_swim = depth > SWIM_DEPTH * _scale - 0.02
	var water_slow := lerpf(1.0, 0.5, clampf(depth / 0.9, 0.0, 1.0))

	var grounded := on_floor or _swim
	stalking = grounded and not input_locked and Input.is_action_pressed("stalk") and not _swim
	if stalking:
		coil = minf(coil + delta / 0.45, 1.0)
	else:
		coil = maxf(coil - delta * 2.5, 0.0)
	var want_sprint := not input_locked and Input.is_action_pressed("sprint") and wish_mag > 0.1 and input.y < 0.25 and not stalking

	# Glance off trunks and rock faces instead of stopping dead against them.
	if _wall_n != Vector3.ZERO and wish_mag > 0.01:
		var into := wish_dir.dot(_wall_n)
		if into < 0.0:
			var slide := wish_dir - _wall_n * into
			if slide.length() < 0.4:
				slide = _wall_n.cross(Vector3.UP) * _wall_side
			wish_dir = slide.normalized()

	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var spd := hv.length()
	var dir := hv / spd if spd > 0.3 else (wish_dir if wish_mag > 0.01 else flat_look())

	if grounded:
		_coyote = COYOTE
		_air_jumps = 1
		var top := trot_top
		if stalking:
			top = STALK_SPEED
		elif want_sprint:
			top = sprint_top
		top *= water_slow
		if wish_mag > 0.01:
			if spd > 0.6:
				var ang := dir.signed_angle_to(wish_dir, Vector3.UP)
				var agility := smoothstep(trot_top, sprint_top, spd)
				var max_step := lerpf(TURN_SLOW, TURN_FAST, agility) * delta
				var step := clampf(ang, -max_step, max_step)
				dir = dir.rotated(Vector3.UP, step)
				_turn_rate = step / delta
				var excess := absf(ang) - max_step
				if excess > 0.0 and agility > 0.05:
					_skid = minf(excess, 1.0) * agility
					spd = maxf(spd - _skid * SKID_DECEL * delta, 0.0)
				else:
					_skid = 0.0
			else:
				dir = wish_dir
				_turn_rate = 0.0
				_skid = 0.0
			var target := top * wish_mag
			if on_floor:
				var n := get_floor_normal()
				target *= clampf(1.0 + dir.dot(Vector3(n.x, 0.0, n.z)) * 0.9, 0.72, 1.3)
			if spd < target:
				var accel := BURST_ACCEL if spd < trot_top else lerpf(SPRINT_ACCEL_LOW, SPRINT_ACCEL_HIGH, smoothstep(trot_top, sprint_top, spd))
				spd = minf(spd + accel * water_slow * delta, target)
			else:
				spd = maxf(spd - (BRAKE if stalking else COAST_DECEL) * delta, target)
		else:
			spd = move_toward(spd, 0.0, (BRAKE + spd * 1.2) * delta)
			_turn_rate = 0.0
			_skid = 0.0
		hv = dir * spd
	else:
		_coyote -= delta
		_skid = 0.0
		_turn_rate = lerpf(_turn_rate, 0.0, 1.0 - exp(-6.0 * delta))
		if wish_mag > 0.01:
			var along := hv.dot(wish_dir)
			hv += wish_dir * clampf(AIR_WISH - along, 0.0, AIR_ACCEL * delta)
			if spd > 1.0:
				var ang2 := hv.normalized().signed_angle_to(wish_dir, Vector3.UP)
				hv = hv.rotated(Vector3.UP, clampf(ang2, -AIR_STEER * delta, AIR_STEER * delta))
		var cap := sprint_top * 1.4
		if hv.length() > cap:
			hv = hv.normalized() * cap

	velocity.x = hv.x
	velocity.z = hv.z

	# Vertical.
	if _swim:
		var surface := Terrain.WATER_LEVEL - SWIM_DEPTH * _scale
		velocity.y = clampf((surface - global_position.y) * 8.0, -3.0, 5.0)
		pouncing = false
	elif not on_floor:
		var g := GRAVITY * (FALL_MULT if velocity.y < 0.0 else 1.0)
		if velocity.y > 0.0 and not pouncing and not Input.is_action_pressed("jump"):
			g += GRAVITY * 0.9
		velocity.y -= g * delta
		_fall_speed = minf(_fall_speed, velocity.y)

	# Jumping.
	if not input_locked and Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	if _jump_buffer > 0.0:
		_jump_buffer -= delta
		if _coyote > 0.0:
			_jump(hv, spd, dir, sprint_top)
		elif _air_jumps > 0 and Game.has_ability("air_twist"):
			_air_twist(hv, wish_dir)

	var pre_speed := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	_wall_n = Vector3.ZERO
	if is_on_wall():
		var wn := get_wall_normal()
		if absf(wn.y) < 0.3:
			wn.y = 0.0
			wn = wn.normalized()
			if _wall_side == 0.0 or not _hit_wall:
				# Pick the side we were already drifting towards and stick with it.
				var tangent := wn.cross(Vector3.UP)
				_wall_side = 1.0 if tangent.dot(Vector3(velocity.x, 0.0, velocity.z) + wish * 0.01) >= 0.0 else -1.0
			_wall_n = wn
			# Keep most of the momentum, redirected along the obstacle.
			var along := wn.cross(Vector3.UP) * _wall_side
			var kept := maxf(pre_speed * 0.82, Vector2(velocity.x, velocity.z).length())
			if pre_speed > 3.0 and wish_mag > 0.1:
				velocity.x = along.x * kept
				velocity.z = along.z * kept
		_hit_wall = true
	else:
		_hit_wall = false
	_keep_in_bounds(delta)
	if Game.wildlife != null:
		Game.wildlife.push_out(self)

	var now_on_floor := is_on_floor()
	if now_on_floor and not _was_on_floor:
		_land()
	if not now_on_floor and not _swim:
		_fall_speed = minf(_fall_speed, velocity.y)
	_was_on_floor = now_on_floor
	if pouncing:
		_pounce_check()

	# Scramble: blocked by a steep bank or a boulder while pushing forward, hop up it.
	if now_on_floor and is_on_wall() and wish_mag > 0.3 and horizontal_speed() < 2.0 and get_wall_normal().y > 0.12:
		_stuck_t += delta
		if _stuck_t > 0.1:
			_stuck_t = 0.0
			velocity.y = 7.5
			velocity += wish_dir * 3.5
			_was_on_floor = false
			_fall_speed = 0.0
	else:
		_stuck_t = 0.0

	# Kick up dust while skidding.
	if _skid > 0.25 and now_on_floor:
		_dust_t -= delta
		if _dust_t <= 0.0:
			_dust_t = 0.05
			if Game.fx != null:
				Game.fx.dust(global_position, 0.5 + _skid)


func _jump(hv: Vector3, spd: float, dir: Vector3, sprint_top: float) -> void:
	_jump_buffer = 0.0
	_coyote = 0.0
	var power := Game.leap_power()
	if coil > 0.3:
		# Pounce: an aimed leap along the view direction.
		var aim := look_dir()
		aim.y = maxf(aim.y, 0.22)
		aim = aim.normalized()
		var launch := lerpf(14.0, 21.0, coil) * power
		velocity = aim * launch + hv * 0.35
		pouncing = true
		leaped.emit("pounce", aim, coil)
		add_trauma(0.18)
	else:
		var run := clampf(spd / maxf(sprint_top, 0.1), 0.0, 1.2)
		velocity.y = (9.4 + 3.8 * run) * sqrt(power)
		var kick := dir * (1.5 + 2.0 * run)
		velocity.x += kick.x
		velocity.z += kick.z
		leaped.emit("jump", dir, run)
	coil = 0.0
	stalking = false
	_fall_speed = 0.0
	_was_on_floor = false
	_dip_v += 1.2
	if Game.fx != null:
		Game.fx.dust(global_position, 1.0)
	if Game.audio != null:
		Game.audio.play("jump", null, -6.0, randf_range(0.95, 1.1))


func _air_twist(hv: Vector3, wish_dir: Vector3) -> void:
	_jump_buffer = 0.0
	_air_jumps -= 1
	var spd := maxf(hv.length(), Game.trot_speed() * 1.4)
	var dir := wish_dir if wish_dir != Vector3.ZERO else hv.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = 9.5 * sqrt(Game.leap_power())
	_fall_speed = 0.0
	leaped.emit("twist", dir, 0.6)
	add_trauma(0.12)
	if Game.audio != null:
		Game.audio.play("jump", null, -8.0, 1.3)


func _land() -> void:
	var impact := -_fall_speed
	_fall_speed = 0.0
	pouncing = false
	if impact < 3.0:
		return
	_dip_v -= clampf(impact * 0.16, 0.4, 3.6)
	add_trauma(clampf((impact - 8.0) * 0.03, 0.0, 0.45))
	if Game.fx != null:
		Game.fx.dust(global_position, clampf(impact * 0.12, 0.6, 2.5))
		if in_water:
			Game.fx.splash(global_position)
	if Game.audio != null:
		Game.audio.play("land", null, clampf(-14.0 + impact * 0.7, -14.0, 0.0), randf_range(0.9, 1.05))


func _keep_in_bounds(delta: float) -> void:
	var p := global_position
	var r := Vector2(p.x, p.z).length()
	var limit := Terrain.PLAY_RADIUS
	if r > limit:
		var inward := -Vector3(p.x, 0.0, p.z) / r
		var over := r - limit
		velocity += inward * (over * 14.0 + 6.0) * delta
		var outward_speed := -velocity.dot(inward)
		if outward_speed > 0.0 and over > 6.0:
			velocity += inward * outward_speed


# --------------------------------------------------------------------------- pounce and latch

func _pounce_check() -> void:
	if Game.wildlife == null:
		return
	var c := chest()
	for agent: DinoAgent in Game.wildlife.agents:
		if not agent.alive:
			continue
		if c.y < agent.global_position.y - 0.6 or c.y > agent.top_y() + 0.9:
			continue
		if agent.gap_to(c) > 0.55:
			continue
		pouncing = false
		var ambush := 2.0 if Game.has_ability("ambush") else 1.0
		if int(agent.spec["size_class"]) == 0:
			var dmg := Game.bite_damage() * 2.4 * ambush
			var flat := Vector3(velocity.x, 0.0, velocity.z)
			agent.stun = 1.5
			agent.knockback(flat * 0.45)
			_deal(agent, dmg, "pounce")
			velocity *= 0.45
			velocity.y = maxf(velocity.y, 3.0)
		else:
			_latch(agent)
			_deal(agent, Game.claw_damage() * 1.6 * ambush, "pounce")
		return


func _latch(agent: DinoAgent) -> void:
	latched_to = agent
	grip = 1.0
	agent.add_latcher(self)
	var c := agent.closest_on_spine(global_position)
	var side := global_position - c
	side.y = 0.0
	side = side.normalized() if side.length_squared() > 0.001 else agent.forward().cross(Vector3.UP)
	var anchor := c + side * (agent.radius * 0.8) + Vector3.UP * (agent.radius * 0.2)
	_latch_local = agent.global_transform.affine_inverse() * anchor
	velocity = Vector3.ZERO
	_fall_speed = 0.0
	add_trauma(0.5)
	_hitstop = 0.05


func _latched_tick(delta: float) -> void:
	var agent := latched_to
	if agent == null or not is_instance_valid(agent) or not agent.alive:
		_release(Vector3.UP * 4.0)
		return
	var anchor := agent.global_transform * _latch_local
	global_position = anchor - Vector3.UP * (EYE * _scale * 0.8)
	velocity = Vector3.ZERO
	grip -= delta * 0.14
	_trauma = maxf(_trauma, 0.16)
	if not input_locked and Input.is_action_just_pressed("jump"):
		var away := (look_dir() * 0.7 + Vector3.UP * 0.75).normalized()
		_release(away * 13.5 * sqrt(Game.leap_power()))
		leaped.emit("jump", flat_look(), 0.8)
	elif grip <= 0.0:
		var out := global_position - agent.global_position
		out.y = 0.0
		_release(out.normalized() * 7.0 + Vector3.UP * 8.0)


func _release(launch: Vector3) -> void:
	if latched_to != null and is_instance_valid(latched_to):
		latched_to.remove_latcher(self)
	latched_to = null
	velocity = launch
	_was_on_floor = false
	_fall_speed = 0.0
	_air_jumps = 1
	_invuln = 0.4
	reset_physics_interpolation()


## Called by a large dinosaur when it bucks.
func on_thrown_off(agent: DinoAgent) -> void:
	if latched_to != agent:
		return
	add_trauma(0.7)
	var out := global_position - agent.global_position
	out.y = 0.0
	_release(out.normalized() * 8.0 + Vector3.UP * 8.5)
	take_damage(6.0, agent)


## Called when the animal we are riding shakes but does not manage to throw us.
func on_shaken(amount: float) -> void:
	grip -= amount
	add_trauma(0.55)


# --------------------------------------------------------------------------- attacks

func _attack_input(delta: float) -> void:
	if _strike_in > 0.0:
		_strike_in -= delta
		if _strike_in <= 0.0:
			_strike(_strike_kind)
	if input_locked:
		return
	if Input.is_action_pressed("bite") and _bite_cd <= 0.0:
		_bite_cd = BITE_CD if latched_to == null else BITE_CD * 0.85
		_claw_cd = maxf(_claw_cd, 0.3)
		_strike_kind = "bite"
		_strike_in = 0.09
		fp.play_bite()
		_thrust = 1.0
		if latched_to == null and is_on_floor():
			var push := flat_look() * 3.0
			velocity.x += push.x
			velocity.z += push.z
		if Game.audio != null:
			Game.audio.play("bite", null, -5.0, randf_range(0.92, 1.1))
	elif Input.is_action_pressed("claw") and _claw_cd <= 0.0:
		_claw_cd = CLAW_CD
		_bite_cd = maxf(_bite_cd, 0.25)
		_strike_kind = "claw"
		_strike_in = 0.07
		fp.play_claw()
		if Game.audio != null:
			Game.audio.play("claw", null, -8.0, randf_range(0.95, 1.15))
	if Input.is_action_just_pressed("roar") and roar_cd <= 0.0:
		_roar()
	if _pack_orders(90.0):
		if Game.audio != null:
			Game.audio.play("call", null, -4.0, randf_range(0.95, 1.1))
		fp.play_bite()


## The pack's orders, for the raptor and the hunter alike. Go (F): take down what you are
## looking at, or with nothing in view, come back. Flank (G): get round the far side of it
## and wait. Hold (X): stay here; again, or Q, to follow. True when an order was given.
func _pack_orders(reach: float) -> bool:
	if Game.pack == null or Game.wildlife == null:
		return false
	var said := ""
	if Input.is_action_just_pressed("pack_attack"):
		var t: DinoAgent = Game.wildlife.pick_target(camera.global_position, look_dir(), reach, 0.965, false)
		if t != null:
			Game.pack.order_attack(t)
			Game.pack.acknowledge("go")
			said = "Pack: take down the %s" % String(t.spec["name"])
		else:
			Game.pack.recall()
			Game.pack.acknowledge("come")
			said = "Pack: to me"
	elif Input.is_action_just_pressed("pack_flank"):
		var t2: DinoAgent = Game.wildlife.pick_target(camera.global_position, look_dir(), reach, 0.965, false)
		if t2 != null:
			Game.pack.order_flank(t2)
			Game.pack.acknowledge("flank")
			said = "Pack: flank the %s" % String(t2.spec["name"])
		else:
			said = "Flank what? Look at an animal first"
	elif Input.is_action_just_pressed("pack_hold"):
		if Game.pack.holding:
			Game.pack.recall()
			Game.pack.acknowledge("come")
			said = "Pack: to me"
		else:
			Game.pack.order_hold(global_position, heading())
			Game.pack.acknowledge("hold")
			said = "Pack: hold here"
	if said == "":
		return false
	if Game.hud != null:
		Game.hud.toast(said)
	return true


func _roar() -> void:
	var rally := Game.has_ability("rally_roar")
	roar_cd = 22.0 if rally else 5.0
	add_trauma(0.4 if rally else 0.2)
	fp.play_roar()
	if Game.audio != null:
		Game.audio.play("roar" if rally else "call", null, 0.0, randf_range(0.95, 1.05))
	if Game.pack != null:
		if rally:
			Game.pack.rally(8.0)
		else:
			Game.pack.recall()
			Game.pack.acknowledge("come")
	if rally and Game.wildlife != null:
		Game.wildlife.scare(global_position, 42.0)
	if Game.hud != null:
		Game.hud.toast("Rally Roar: the pack is in a frenzy" if rally else "Pack: to me")


func _strike(kind: String) -> void:
	if Game.wildlife == null:
		return
	var origin := camera.global_position
	var aim := look_dir()
	var reach := (2.3 if kind == "bite" else 2.0) * _scale
	var min_dot := 0.55 if kind == "bite" else 0.3
	var target: DinoAgent = latched_to
	if target == null:
		target = Game.wildlife.pick_target(origin, aim, reach, min_dot, true)
	if target == null:
		return
	if not target.alive:
		_feed(target)
		return
	var dmg := Game.bite_damage() if kind == "bite" else Game.claw_damage()
	var airborne := not is_on_floor() and latched_to == null
	if latched_to != null:
		dmg *= 1.7
	if Game.has_ability("ambush") and (airborne or coil > 0.6):
		dmg *= 2.0
	if kind == "claw":
		target.add_bleed(2.0, 5.0)
		if airborne:
			# Sickle-claw kick: extra damage and a bounce to keep the combo going.
			dmg *= 1.5
			velocity.y = maxf(velocity.y, 7.5)
			_air_jumps = 1
	_deal(target, dmg, kind)


func _deal(target: DinoAgent, dmg: float, kind: String) -> void:
	var dealt := target.take_damage(dmg, self, kind)
	last_target = target
	_hitstop = 0.05 if kind != "claw" else 0.03
	add_trauma(0.32 if kind != "claw" else 0.2)
	_punch = 0.05
	var hit := target.closest_on_spine(camera.global_position)
	if Game.fx != null:
		Game.fx.blood(hit.lerp(camera.global_position, 0.25), -look_dir(), clampf(dealt / 20.0, 0.5, 2.5))
	if Game.audio != null:
		Game.audio.play("hit", null, -3.0, randf_range(0.9, 1.1))
	struck.emit(target, kind, dealt)
	if not target.alive:
		_on_kill(target)


func _on_kill(target: DinoAgent) -> void:
	add_trauma(0.3)
	if Game.has_ability("blood_rush"):
		speed_burst(1.22, 6.0)
	if Game.hud != null:
		Game.hud.toast("%s down" % String(target.spec["name"]))


func _feed(carcass: DinoAgent) -> void:
	var got := carcass.eat(14.0)
	if got <= 0.0:
		return
	health = minf(health + got * 1.1, max_health)
	_punch = 0.03
	if Game.fx != null:
		Game.fx.blood(carcass.closest_on_spine(camera.global_position), Vector3.UP, 0.6)
	if Game.audio != null:
		Game.audio.play("eat", null, -5.0, randf_range(0.9, 1.1))


# --------------------------------------------------------------------------- health

func take_damage(amount: float, attacker: Node3D, knock: Vector3 = Vector3.ZERO) -> void:
	if not alive or _invuln > 0.0:
		return
	health -= amount
	_regen_delay = 7.0
	add_trauma(clampf(amount / 45.0, 0.25, 0.9))
	if latched_to != null and knock != Vector3.ZERO:
		_release(knock)
	else:
		velocity += knock
	if knock.y > 0.0:
		_was_on_floor = false
	hurt.emit(amount)
	attacked.emit(attacker, amount)
	if Game.audio != null:
		Game.audio.play("hurt", null, -3.0, randf_range(0.9, 1.1))
	if health <= 0.0:
		_die()


func _die() -> void:
	alive = false
	health = 0.0
	_dead_time = 0.0
	pouncing = false
	if latched_to != null:
		_release(Vector3.ZERO)
	died.emit()


func _dead_tick(delta: float) -> void:
	_dead_time += delta
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
	move_and_slide()
	if _dead_time > 4.0:
		respawn()


func respawn() -> void:
	alive = true
	health = max_health
	_invuln = 3.0
	place(terrain.spawn_point + Vector3.UP * 0.2, look_yaw)
	respawned.emit()


# --------------------------------------------------------------------------- camera

func _process(delta: float) -> void:
	_gamepad_look(delta)
	var xf := get_global_transform_interpolated()
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var spd := hv.length()
	var on_floor := is_on_floor() and latched_to == null
	var sprint_top := Game.sprint_speed()
	var s01 := clampf(spd / sprint_top, 0.0, 1.25)

	# Stride drives the head bob and the footstep sounds, so they always agree.
	if on_floor and spd > 0.4 and alive:
		var stride_len := lerpf(1.5, 4.4, minf(s01, 1.0)) * _scale
		var before := _stride
		_stride += spd * delta / stride_len
		if floori(_stride * 2.0) != floori(before * 2.0):
			_footstep(s01)
			# Each footfall knocks the view down a touch; the landing spring brings it back.
			_dip_v -= STEP_JOLT * _rush * float(Game.settings.get("speed_feel", 1.0)) * float(Game.settings["camera_bob"])
	var bob_target := lerpf(0.012, 0.042, minf(s01, 1.0)) * float(Game.settings["camera_bob"]) if (on_floor and spd > 0.4) else 0.0
	_bob = lerpf(_bob, bob_target, 1.0 - exp(-10.0 * delta))
	var bob_y := cos(_stride * TAU * 2.0) * _bob
	var bob_x := sin(_stride * TAU) * _bob * 0.55

	_crouch_s = lerpf(_crouch_s, 1.0 if (stalking and alive) else 0.0, 1.0 - exp(-12.0 * delta))
	_air_s = lerpf(_air_s, 0.0 if (on_floor or _swim) else 1.0, 1.0 - exp(-8.0 * delta))
	# Landing spring, integrated in small steps so it stays stable at low frame rates.
	var remaining := minf(delta, 0.25)
	while remaining > 0.0:
		var h := minf(remaining, 0.012)
		_dip_v += (-_dip * 150.0 - _dip_v * 17.0) * h
		_dip += _dip_v * h
		remaining -= h
	_dip = clampf(_dip, -0.5, 0.25)

	var input_x := 0.0 if input_locked else Input.get_axis("move_left", "move_right")
	var lean_target := clampf(_turn_rate * spd * 0.0032, -0.14, 0.14) - input_x * 0.018 * minf(s01 * 2.0, 1.0)
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-7.0 * delta))

	# The sense of speed: 0 at a trot, 1 at a full sprint, times the player's setting.
	var feel := float(Game.settings.get("speed_feel", 1.0))
	var rush_target := smoothstep(Game.trot_speed(), sprint_top, spd) if alive else 0.0
	# Breaking into a sprint kicks the view outwards for a moment.
	if rush_target > 0.55 and _rush <= 0.55:
		_fov_punch = SPRINT_PUNCH
	_fov_punch = lerpf(_fov_punch, 0.0, 1.0 - exp(-3.5 * delta))
	_rush = lerpf(_rush, rush_target, 1.0 - exp(-4.0 * delta))
	var rush := _rush * feel
	_update_speed_fx(rush)

	var base_fov := float(Game.settings["fov"])
	var fov_target := base_fov + (13.0 + RUSH_FOV * feel) * smoothstep(Game.trot_speed(), sprint_top * 1.15, spd) + _fov_punch * feel + (5.0 if pouncing else 0.0) - _crouch_s * 3.0
	camera.fov = lerpf(camera.fov, minf(fov_target, 130.0), 1.0 - exp(-5.0 * delta))

	_trauma = maxf(_trauma - 1.5 * delta, 0.0)
	# A fine tremble at top speed, under whatever is shaking the view already.
	var sh := _trauma * _trauma + RUSH_TREMBLE * rush * smoothstep(0.8, 1.05, s01) * (1.0 if on_floor else 0.3)
	var t := Time.get_ticks_msec() * 0.001
	var shake := Vector3(_noise.get_noise_1d(t * 31.0), _noise.get_noise_1d(t * 37.0 + 50.0), _noise.get_noise_1d(t * 41.0 + 90.0)) * sh
	_punch = lerpf(_punch, 0.0, 1.0 - exp(-14.0 * delta))
	_thrust = lerpf(_thrust, 0.0, 1.0 - exp(-11.0 * delta))

	var eye := (EYE - _crouch_s * 0.44 - RUSH_DROP * rush * (1.0 - _crouch_s)) * _scale
	var death_drop := 0.0
	var death_roll := 0.0
	if not alive:
		var k := clampf(_dead_time * 1.4, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		death_drop = k * (eye - 0.22)
		death_roll = k * 1.2
	var right := Basis(Vector3.UP, look_yaw).x
	rig.global_position = xf.origin + Vector3.UP * (eye + bob_y + _dip - death_drop) + right * bob_x
	rig.rotation = Vector3(0.0, look_yaw, 0.0)
	pivot.rotation = Vector3(look_pitch + _punch + shake.x * 0.07, shake.y * 0.06, _lean + shake.z * 0.09 + death_roll)
	camera.position = Vector3(shake.y * 0.03, shake.x * 0.03, -_thrust * 0.13)

	fp.tick(delta, s01, _crouch_s, _air_s, pouncing, coil, _stride, rush)

	# Shadow-casting body under the camera.
	var want_yaw := look_yaw
	if spd > 1.5:
		want_yaw = atan2(-hv.x, -hv.z)
	_body_yaw = lerp_angle(_body_yaw, want_yaw, 1.0 - exp(-10.0 * delta))
	var body_fwd := Vector3(-sin(_body_yaw), 0.0, -cos(_body_yaw))
	shadow_body.global_position = xf.origin - body_fwd * (1.0 * _scale)
	shadow_body.rotation = Vector3(0.0, _body_yaw, 0.0)
	shadow_body.anim_speed = spd if on_floor else 0.0
	shadow_body.anim_turn = _turn_rate
	shadow_body.anim_crouch = _crouch_s
	shadow_body.anim_air = _air_s
	shadow_body.anim_pounce = 1.0 if pouncing else 0.0
	shadow_body.anim_bite = fp.jaw_open()
	shadow_body.anim_dead = 0.0 if alive else 1.0
	shadow_body.animate(delta)

	# The player's own body, hung from the camera by its eyes. It faces where the
	# player looks; the legs run and the body leaps as the shadow's does.
	if fp_model != null:
		fp_model.rotation = Vector3(0.0, look_yaw, 0.0)
		fp_model.run_speed = shadow_body.run_speed
		fp_model.anim_speed = shadow_body.anim_speed
		fp_model.anim_turn = _turn_rate
		fp_model.anim_crouch = _crouch_s
		fp_model.anim_air = _air_s
		fp_model.anim_pounce = shadow_body.anim_pounce
		fp_model.anim_bite = fp.jaw_open()
		fp_model.anim_dead = shadow_body.anim_dead
		fp_model.look_pitch = look_pitch
		fp_model.animate(delta)
		fp_model.lock_head_to(camera, fp.jaw_open() * 0.2)

	if Game.veg != null:
		Game.veg.set_focus(xf.origin)


## What makes a sprint feel fast beyond the camera itself: the edges of the screen
## smearing outwards. (Flecks streaking past were tried here too, as particles carried
## along with the camera. Alex saw them as vertical white lines and they were removed.
## If they come back, make them still in the world and stretch them in a shader by the
## camera's own motion.)
func _build_speed_fx() -> void:
	# The smear at the edges of the screen, drawn under the HUD.
	var layer := CanvasLayer.new()
	layer.name = "SpeedBlur"
	layer.layer = 0
	add_child(layer)
	_blur = ColorRect.new()
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_mat := ShaderMaterial.new()
	blur_mat.shader = load("res://shaders/speed_blur.gdshader")
	_blur.material = blur_mat
	_blur.visible = false
	layer.add_child(_blur)


func _update_speed_fx(rush: float) -> void:
	# The grass reads this to part more widely around a sprinting player.
	RenderingServer.global_shader_parameter_set("rush", rush)
	var on := rush > 0.04
	_blur.visible = on
	if on:
		(_blur.material as ShaderMaterial).set_shader_parameter("amount", minf(rush, 1.5))


func _footstep(s01: float) -> void:
	if Game.audio != null:
		var snd := "splash_step" if in_water else "step"
		Game.audio.play(snd, null, lerpf(-22.0, -9.0, minf(s01, 1.0)), randf_range(0.88, 1.12))
	if in_water and Game.fx != null:
		Game.fx.splash(global_position, 0.5)
	elif s01 > 0.75 and Game.fx != null and randf() < 0.5:
		Game.fx.dust(global_position, 0.35)
