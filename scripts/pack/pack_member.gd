class_name PackMember
extends DinoAgent
## One raptor of the player's pack.
##
## Following is flocking: every member holds a drifting slot in a loose formation around
## the player, matches the player's velocity, keeps clear of its neighbours and copies
## the player's leaps a beat later. The result reads like a shoal moving as one.
## Hunting: small prey is run down and cut off; big game is circled out of reach of the
## head, with a couple of members at a time leaping on to bite and dropping off again.

enum Mode { FOLLOW, HUNT, LATCH, FEED, SCATTER }

var manager: PackManager
var index := 0
var mode := Mode.FOLLOW
var target: DinoAgent
var has_token := false

var _seed := 0.0
var _leap_in := -1.0
var _leap_up := 0.0
var _leap_speed := 0.0
var _leap_pounce := false
var _pounce_pose := 0.0
var _latch_time := 0.0
var _latch_local := Vector3.ZERO
var _latch_bite := 0.0
var _orbit := 0.0
var _orbit_dir := 1.0
var _dart_cd := 0.0
var _bite_anim := 0.0
var _crouch := 0.0
var _head_down := 0.0
var _call_in := 6.0
var _feed_time := 0.0
var _scatter_time := 0.0
var _scatter_from := Vector3.ZERO
var _glance := Vector3.ZERO
var _glance_in := 0.0
var _regen_wait := 0.0


func init_member(p_manager: PackManager, p_index: int) -> void:
	manager = p_manager
	index = p_index
	is_pack = true
	_seed = float(p_index) * 2.399 + randf() * 3.0
	_orbit = randf() * TAU
	_orbit_dir = 1.0 if p_index % 2 == 0 else -1.0
	_call_in = randf_range(4.0, 16.0)


func run_speed() -> float:
	var s := Game.sprint_speed() * 1.12 + 1.0
	if manager != null and manager.frenzy > 0.0:
		s *= 1.15
	return s


func set_target(t: DinoAgent) -> void:
	if mode == Mode.LATCH:
		_end_latch(false)
	target = t
	mode = Mode.HUNT if t != null else Mode.FOLLOW
	_dart_cd = randf_range(0.0, 1.2)
	_drop_token()


func feed_on(carcass: DinoAgent) -> void:
	if mode == Mode.LATCH:
		_end_latch(false)
	target = carcass
	mode = Mode.FEED
	_feed_time = randf_range(8.0, 14.0)
	_drop_token()


func scatter(from: Vector3, seconds: float) -> void:
	if not alive or mode == Mode.LATCH:
		return
	_scatter_from = from
	_scatter_time = seconds
	mode = Mode.SCATTER
	_drop_token()


func queue_leap(delay: float, up: float, flat_speed: float, pounce: bool) -> void:
	if not alive or mode == Mode.LATCH or mode == Mode.FEED:
		return
	_leap_in = delay
	_leap_up = up
	_leap_speed = flat_speed
	_leap_pounce = pounce


func _drop_token() -> void:
	if has_token:
		has_token = false
		if manager != null:
			manager.release_token(self)


# --------------------------------------------------------------------------- tick

func _physics_process(delta: float) -> void:
	tick_common(delta)
	if not alive:
		return
	var player := Game.player
	if player == null or manager == null:
		return
	_dart_cd = maxf(_dart_cd - delta, 0.0)
	_regen_wait = maxf(_regen_wait - delta, 0.0)
	if _regen_wait <= 0.0 and health < max_health:
		health = minf(health + 3.0 * delta, max_health)
		body.set_damage(1.0 - health / max_health)
	if mode == Mode.LATCH:
		_latch_tick(delta)
		return

	if _leap_in >= 0.0:
		_leap_in -= delta
		if _leap_in < 0.0 and grounded:
			speed = maxf(speed, _leap_speed)
			jump(_leap_up)
			_pounce_pose = 1.0 if _leap_pounce else 0.0
	if grounded:
		_pounce_pose = 0.0

	var top := run_speed()
	var desired := Vector3.ZERO
	var want_crouch := 0.0
	var want_head_down := 0.0
	match mode:
		Mode.FOLLOW:
			desired = _follow(player, top)
			if player.stalking:
				want_crouch = 1.0
		Mode.HUNT:
			if target == null or not is_instance_valid(target) or not target.alive:
				mode = Mode.FOLLOW
				target = null
				_drop_token()
			else:
				desired = _hunt(top)
		Mode.FEED:
			if target == null or not is_instance_valid(target) or not target.is_carcass():
				mode = Mode.FOLLOW
				target = null
			else:
				_feed_time -= delta
				var away := player.global_position.distance_to(global_position)
				if _feed_time <= 0.0 or away > 30.0 or player.horizontal_speed() > Game.trot_speed() * 1.5:
					mode = Mode.FOLLOW
					target = null
				else:
					var gap := target.gap_to(global_position)
					if gap > 0.9:
						var to := target.global_position - global_position
						to.y = 0.0
						desired = to.normalized() * minf(top * 0.5, 2.0 + gap * 2.0)
					else:
						want_head_down = 1.0
						var got := target.eat(2.5 * delta)
						health = minf(health + got * 3.0, max_health)
		Mode.SCATTER:
			_scatter_time -= delta
			var flee := global_position - _scatter_from
			flee.y = 0.0
			desired = flee.normalized() * top
			if _scatter_time <= 0.0:
				mode = Mode.HUNT if target != null else Mode.FOLLOW

	desired += _separation() * 5.0
	desired += veg.avoid(global_position, vel, radius) * 7.0
	desired += bounds_push(global_position) * 10.0
	desired.y = 0.0
	if want_crouch > 0.5:
		top = minf(top, 4.5)
	desired = desired.limit_length(top)
	if not grounded:
		# Keep the arc of a leap; do not steer or brake in mid-air.
		desired = forward() * speed
	_crouch = move_toward(_crouch, want_crouch, delta * 4.0)
	_head_down = move_toward(_head_down, want_head_down, delta * 3.0)
	move_step(desired, delta, float(spec["turn"]), float(spec["accel"]))

	_call_in -= delta
	if _call_in <= 0.0:
		_call_in = randf_range(7.0, 20.0)
		if Game.audio != null:
			Game.audio.play("chirp", global_position, -10.0, randf_range(0.9, 1.3))


func _follow(player: RaptorPlayer, top: float) -> Vector3:
	var pv := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var ps := pv.length()
	var head := player.heading()
	var right := Vector3(-head.z, 0.0, head.x)
	var t := manager.time
	var n := maxi(manager.members.size(), 1)
	var side := 1.0 if index % 2 == 0 else -1.0
	var rank := float(index / 2)
	var ranks := maxf(ceilf(n / 2.0) - 1.0, 1.0)
	var moving := smoothstep(1.0, 6.0, ps)

	# Running formation: the first pair run level with the player's shoulders so they
	# stay in view, later pairs fan out and trail. Slots drift so the pack weaves.
	var ahead := lerpf(3.2, -4.0, rank / ranks)
	var lateral := 2.4 + rank * 1.8
	ahead += sin(t * 0.7 + _seed) * 1.7
	lateral += sin(t * 0.53 + _seed * 1.7) * 0.8
	ahead *= 1.0 + moving * 0.5
	if player.stalking:
		lateral *= 0.75
		ahead = minf(ahead, 0.5)
	var slot := head * ahead + right * (lateral * side)

	# Standing still: a loose ring around the player.
	var ring_angle := TAU * float(index) / float(n) + _seed * 0.15 + t * 0.04
	var ring := Vector3(cos(ring_angle), 0.0, sin(ring_angle)) * (3.2 + float(index % 3) * 1.3)
	slot = ring.lerp(slot, moving)

	var goal := player.global_position + pv * 0.45 + slot
	var to := goal - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > 130.0:
		_teleport_behind(player)
		return Vector3.ZERO
	if moving < 0.15 and dist < 1.2:
		return Vector3.ZERO
	var desired := pv * moving + to * 1.7
	if dist > 25.0:
		desired = to.normalized() * top * 1.2
	return desired


func _teleport_behind(player: RaptorPlayer) -> void:
	var back := -player.heading()
	var p := player.global_position + back * randf_range(14.0, 22.0) + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))
	global_position = terrain.snap(p)
	speed = 0.0
	reset_physics_interpolation()


func _hunt(top: float) -> Vector3:
	var tgt := target
	var to := tgt.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var gap := tgt.gap_to(global_position)
	if int(tgt.spec["size_class"]) == 0:
		# Run it down. Alternate members swing wide to cut it off.
		var lead := clampf(dist / maxf(top, 1.0), 0.0, 1.5)
		var aim := tgt.global_position + Vector3(tgt.vel.x, 0.0, tgt.vel.z) * lead
		if dist > 7.0:
			var tf := tgt.forward()
			var cut := Vector3(-tf.z, 0.0, tf.x) * ((1.0 if index % 2 == 0 else -1.0) * minf(dist * 0.3, 6.0))
			aim += cut + tf * minf(dist * 0.25, 5.0)
		var d := aim - global_position
		d.y = 0.0
		if gap < float(spec["attack_range"]) and attack_cd <= 0.0:
			_bite(tgt)
		elif gap < 3.5 and gap > 1.5 and grounded and attack_cd <= 0.0 and randf() < 0.04:
			jump(5.0, 2.0)
			_pounce_pose = 1.0
		return d.normalized() * top
	# Big game.
	var dodge: bool = tgt.has_method("is_threatening") and tgt.call("is_threatening", self)
	if dodge:
		var side_step := Vector3(-to.z, 0.0, to.x).normalized() * _orbit_dir
		return (side_step * 0.8 - to.normalized() * 0.6) * top * 1.15
	if has_token:
		var tf2 := tgt.forward()
		var seg: Array = tgt.spec["seg"]
		var flank := tgt.global_position + tf2 * (float(seg[0]) * tgt.size * 0.5)
		var d2 := flank - global_position
		d2.y = 0.0
		if gap < 1.7 and grounded:
			jump(6.0, 1.0)
			_start_latch(tgt)
			return Vector3.ZERO
		return d2.normalized() * top
	_orbit += _orbit_dir * 0.6 * get_physics_process_delta_time()
	var seg2: Array = tgt.spec["seg"]
	var ring_r := tgt.radius + (float(seg2[1]) - float(seg2[0])) * tgt.size * 0.5 + 4.5
	var point := tgt.global_position + Vector3(cos(_orbit), 0.0, sin(_orbit)) * ring_r
	if tgt.frontness(point) > 0.5:
		# Hurry through the arc in front of the horns or jaws.
		_orbit += _orbit_dir * 1.8 * get_physics_process_delta_time()
	if _dart_cd <= 0.0 and manager.request_token(self):
		has_token = true
	var d3 := point - global_position
	d3.y = 0.0
	return d3.limit_length(1.0) * top * 0.85 if d3.length() < 4.0 else d3.normalized() * top


func _bite(tgt: DinoAgent) -> void:
	attack_cd = float(spec["attack_cd"])
	_bite_anim = 1.0
	body.act("attack")
	tgt.take_damage(float(spec["damage"]) * size * manager.damage_mult(), self, "bite")
	if Game.fx != null:
		Game.fx.blood(tgt.closest_on_spine(global_position), Vector3.UP, 0.6)
	if Game.audio != null:
		Game.audio.play("bite", global_position, -9.0, randf_range(1.0, 1.25))


func _start_latch(tgt: DinoAgent) -> void:
	mode = Mode.LATCH
	_latch_time = randf_range(1.6, 2.6)
	_latch_bite = 0.3
	tgt.add_latcher(self)
	var c := tgt.closest_on_spine(global_position)
	var out := global_position - c
	out.y = 0.0
	out = out.normalized() if out.length_squared() > 0.001 else tgt.forward().cross(Vector3.UP)
	var anchor := c + out * (tgt.radius * 0.9) - Vector3.UP * (float(spec["height"]) * size * 0.35)
	_latch_local = tgt.global_transform.affine_inverse() * anchor
	grounded = false
	vel = Vector3.ZERO
	speed = 0.0


func _latch_tick(delta: float) -> void:
	var tgt := target
	if tgt == null or not is_instance_valid(tgt) or not tgt.alive:
		_end_latch(false)
		return
	var anchor := tgt.global_transform * _latch_local
	global_position = global_position.lerp(anchor, 1.0 - exp(-18.0 * delta))
	var c := tgt.closest_on_spine(global_position)
	var inward := c - global_position
	yaw = atan2(-inward.x, -inward.z)
	rotation.y = yaw
	_pounce_pose = 0.7
	_latch_bite -= delta
	if _latch_bite <= 0.0:
		_latch_bite = 0.6
		_bite_anim = 1.0
		tgt.take_damage(float(spec["damage"]) * 0.7 * size * manager.damage_mult(), self, "bite")
		if Game.fx != null:
			Game.fx.blood(c.lerp(global_position, 0.6), (global_position - c).normalized(), 0.5)
	_latch_time -= delta
	if _latch_time <= 0.0:
		_end_latch(true)


func _end_latch(hop_off: bool) -> void:
	var tgt := target
	if tgt != null and is_instance_valid(tgt):
		tgt.remove_latcher(self)
		if hop_off:
			var out := global_position - tgt.global_position
			out.y = 0.0
			knockback(out.normalized() * 7.0)
	mode = Mode.HUNT if (tgt != null and is_instance_valid(tgt) and tgt.alive) else Mode.FOLLOW
	_dart_cd = randf_range(1.8, 3.4)
	_drop_token()
	grounded = false
	vel.y = 2.5
	_pounce_pose = 0.0


## Called by a large dinosaur when it bucks.
func on_thrown_off(agent: DinoAgent) -> void:
	if mode != Mode.LATCH:
		return
	var out := global_position - agent.global_position
	out.y = 0.0
	_end_latch(false)
	knockback(out.normalized() * 10.0 + Vector3.UP * 6.0)
	take_damage(9.0, agent, "throw")


func _separation() -> Vector3:
	var push := Vector3.ZERO
	var p := global_position
	for other in manager.members:
		if other == self or not other.alive:
			continue
		var d := p - other.global_position
		d.y = 0.0
		var l2 := d.length_squared()
		if l2 < 6.25 and l2 > 0.0001:
			var l := sqrt(l2)
			push += d / l * (1.0 - l / 2.5)
	var player := Game.player
	if player != null:
		var dp := p - player.global_position
		dp.y = 0.0
		var l3 := dp.length()
		if l3 < 2.2 and l3 > 0.001:
			push += dp / l3 * (1.0 - l3 / 2.2) * 2.0
	return push


func _on_hurt(_amount: float, attacker: Node3D, kind: String) -> void:
	_regen_wait = 8.0
	if kind != "bleed" and manager != null:
		manager.on_member_hurt(self, attacker)
	if Game.audio != null and kind != "bleed":
		Game.audio.play("chirp", global_position, -6.0, 0.7)


func _on_death(_killer: Node3D) -> void:
	meat = 0.0
	_drop_token()
	if manager != null:
		manager.on_member_died(self)


func _on_land() -> void:
	if Game.fx != null and speed > 6.0:
		Game.fx.dust(global_position, 0.6)


func _animate_extra(delta: float) -> void:
	_bite_anim = maxf(_bite_anim - delta * 3.5, 0.0)
	body.anim_bite = _bite_anim
	body.anim_lunge = _bite_anim * 0.6
	body.anim_crouch = _crouch
	body.anim_head_down = _head_down
	body.anim_pounce = move_toward(body.anim_pounce, _pounce_pose, delta * 7.0)
	body.run_speed = run_speed()
	if not alive:
		return
	if mode == Mode.HUNT and target != null and is_instance_valid(target):
		look_at_point(target.centre())
	elif speed > 6.0:
		look_ahead()
	else:
		# At rest: watch the player, with the odd glance elsewhere.
		_glance_in -= delta
		if _glance_in <= 0.0:
			_glance_in = randf_range(1.5, 4.5)
			if randf() < 0.5 and Game.player != null:
				_glance = Game.player.global_position + Vector3.UP * 1.2
			else:
				_glance = global_position + Vector3(randf_range(-10.0, 10.0), randf_range(0.5, 2.5), randf_range(-10.0, 10.0))
		look_at_point(_glance)
