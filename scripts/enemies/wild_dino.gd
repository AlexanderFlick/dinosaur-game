class_name WildDino
extends DinoAgent
## Wildlife AI. Three temperaments, chosen per species by Wildlife:
##   prey     grazes in a herd, spots the pack (later if you stalk) and bolts
##   charger  stands its ground, threatens, then charges; armoured from the front
##   apex     roams the map and hunts the pack; telegraphed bite and tail sweep

enum State { GRAZE, ALERT, FLEE, THREAT, CHARGE, RECOVER, ROAM, HUNT, WINDUP }
## What the animal is doing about being shot at (the hunter's rifle). The lab's rules
## decide it (gun/data/animals.json, gun/src/Enemies/Animals.cs, whose Doing this mirrors)
## and call react_set; the code under "reactions to gunfire" below carries it out.
enum React { NONE, FLINCH, DUCK, COVER, SCATTER, FLEE, STAGGER }

var manager: Wildlife
var kind := "prey"
var state := State.GRAZE
var home := Vector3.ZERO
var herd_id := 0
var victim: Node3D

var _t := 0.0
var _seed := 0.0
var _wander := Vector3.ZERO
var _wander_in := 0.0
var _windup := 0.0
var _attack := ""
var _charge_dir := Vector3.FORWARD
var _charge_hit: Array[Node3D] = []
var _shake_in := 2.5
var _tired := 0.0
var _calm := 0.0
var _provoked := 0.0
var _tail_cd := 0.0
var _hunt_time := 0.0
var _retarget := 0.0
var _threat_dist := INF
var _bite_anim := 0.0
var _head_down := 0.0
var _lunge := 0.0
var _crouch := 0.0
var _last_phase := 0.0
var _hinted := false
var _skip := 0
var _noticed := false
var react := React.NONE
var _react_dir := Vector3.ZERO
var _react_speed := 0.0


func init_wild(p_manager: Wildlife, p_kind: String, p_home: Vector3, p_herd: int) -> void:
	manager = p_manager
	kind = p_kind
	home = p_home
	herd_id = p_herd
	_seed = randf() * 100.0
	_wander_in = randf_range(0.0, 4.0)
	state = State.ROAM if kind == "apex" else State.GRAZE
	yaw = randf() * TAU
	rotation.y = yaw


func _enter(s: State) -> void:
	state = s
	_t = 0.0


## True while this animal is about to hit `who`; pack members use it to dodge.
func is_threatening(who: Node3D) -> bool:
	if not alive:
		return false
	var to := who.global_position - global_position
	to.y = 0.0
	var d := to.length()
	if state == State.WINDUP:
		if _attack == "tail":
			return frontness(who.global_position) < -0.1 and d < 7.0 * size
		return frontness(who.global_position) > 0.35 and d < (float(spec["seg"][1]) + 4.0) * size
	if state == State.CHARGE:
		return frontness(who.global_position) > 0.8 and d < 14.0
	return false


# --------------------------------------------------------------------------- tick

func _physics_process(delta: float) -> void:
	# Far from the player, think at a quarter of the rate.
	var player := Game.player
	if player != null and alive:
		var far := global_position.distance_squared_to(player.global_position) > 220.0 * 220.0
		if far:
			_skip = (_skip + 1) % 4
			if _skip != 0:
				return
			delta *= 4.0
	tick_common(delta)
	if not alive:
		return
	_t += delta
	_provoked = maxf(_provoked - delta, 0.0)
	_tail_cd = maxf(_tail_cd - delta, 0.0)
	var desired := Vector3.ZERO
	var turn := float(spec["turn"])
	var accel := float(spec["accel"])
	var want_head_down := 0.0
	if _react_holds():
		desired = _react_move()
	else:
		match kind:
			"prey":
				desired = _prey(delta)
			"charger":
				desired = _charger(delta)
			_:
				desired = _apex(delta)
	if react == React.SCATTER:
		# The leap aside: carried sideways without turning, as a shove is.
		knock = _react_dir * _react_speed
	if state == State.GRAZE and speed < 0.3 and sin(_t * 0.4 + _seed) > 0.2:
		want_head_down = 1.0
	_head_down = move_toward(_head_down, want_head_down, delta * 1.5)
	if state == State.CHARGE:
		turn *= 0.35
	elif state == State.WINDUP:
		turn *= 0.5

	desired += veg.avoid(global_position, vel, radius) * (5.0 + speed * 0.5)
	desired += bounds_push(global_position) * float(spec["run"])
	desired += _water_push() * float(spec["run"])
	desired.y = 0.0
	move_step(desired, delta, turn, accel)

	if not latchers.is_empty() and int(spec["size_class"]) >= 1:
		_shake_in -= delta
		if _shake_in <= 0.0:
			_shake()


func _water_push() -> Vector3:
	var f := forward()
	var p := global_position + f * (radius + 3.0)
	if terrain.height_at(p.x, p.z) < Terrain.WATER_LEVEL + 0.15:
		# Turn away from the bank towards higher ground.
		var n := terrain.normal_at(p.x, p.z)
		var up := Vector3(n.x, 0.0, n.z)
		return (-f * 0.8 + up.normalized()) if up.length() > 0.01 else -f
	return Vector3.ZERO


func _nearest_threat() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for th in manager.threats:
		var d := global_position.distance_to(th.global_position)
		if d < best_d:
			best_d = d
			best = th
	_threat_dist = best_d
	return best


func _wander_dir(delta: float, walk: float, leash: float) -> Vector3:
	_wander_in -= delta
	if _wander_in <= 0.0:
		_wander_in = randf_range(3.0, 9.0)
		if randf() < 0.35:
			_wander = Vector3.ZERO
		else:
			var a := randf() * TAU
			_wander = Vector3(cos(a), 0.0, sin(a)) * walk
	var back := home - global_position
	back.y = 0.0
	if back.length() > leash:
		return back.normalized() * walk
	return _wander


# --------------------------------------------------------------------------- prey

func _prey(delta: float) -> Vector3:
	var threat := _nearest_threat()
	var d := _threat_dist
	var walk := float(spec["walk"])
	var run := float(spec["run"])
	match state:
		State.GRAZE:
			var notice := 36.0
			if Game.player != null and Game.player.stalking:
				notice = 15.0
			elif threat is RaptorPlayer and (threat as RaptorPlayer).horizontal_speed() < 3.5:
				notice = 26.0
			if threat != null and d < notice:
				_enter(State.ALERT)
			elif manager.herd_alarmed(herd_id):
				_enter(State.FLEE)
			return _wander_dir(delta, walk, 22.0) + _herd_pull() * 0.4
		State.ALERT:
			if threat != null:
				victim = threat
			if d > 55.0:
				_enter(State.GRAZE)
			elif _t > 0.9 or d < 17.0 or manager.herd_alarmed(herd_id):
				manager.alarm(herd_id)
				_enter(State.FLEE)
				if Game.audio != null:
					Game.audio.play("squeal", global_position, -6.0, randf_range(0.9, 1.2))
			return Vector3.ZERO
		State.FLEE:
			_tired += delta
			if threat == null or d > 85.0:
				_calm += delta
				if _calm > 3.0:
					_calm = 0.0
					_tired = 0.0
					home = global_position
					_enter(State.GRAZE)
			else:
				_calm = 0.0
			var away := Vector3.ZERO
			for th in manager.threats:
				var off := global_position - th.global_position
				off.y = 0.0
				var l := maxf(off.length(), 0.5)
				if l < 60.0:
					away += off / (l * l)
			if away.length_squared() < 0.000001:
				away = forward()
			away = away.normalized()
			var zig := Vector3(-away.z, 0.0, away.x) * sin(_t * 2.1 + _seed) * 0.4
			var pace := run * (0.84 if _tired > 14.0 else 1.0)
			return (away + zig + _herd_pull() * 0.25).normalized() * pace
	return Vector3.ZERO


func _herd_pull() -> Vector3:
	var centre := Vector3.ZERO
	var n := 0
	var push := Vector3.ZERO
	for a in manager.agents:
		if a == self or not a.alive or not (a is WildDino):
			continue
		var w := a as WildDino
		if w.herd_id != herd_id:
			continue
		centre += w.global_position
		n += 1
		var off := global_position - w.global_position
		off.y = 0.0
		var l := off.length()
		if l < 3.0 and l > 0.01:
			push += off / l * (1.0 - l / 3.0) * 3.0
	if n == 0:
		return push
	var to := centre / float(n) - global_position
	to.y = 0.0
	return to.limit_length(1.0) * smoothstep(6.0, 18.0, to.length()) + push


# --------------------------------------------------------------------------- charger

func _charger(delta: float) -> Vector3:
	var threat := _nearest_threat()
	var d := _threat_dist
	var walk := float(spec["walk"])
	var run := float(spec["run"])
	match state:
		State.GRAZE:
			if threat != null and (d < 26.0 or _provoked > 0.0):
				victim = threat
				_enter(State.THREAT)
				if Game.audio != null:
					Game.audio.play("bellow", global_position, 0.0, randf_range(0.9, 1.05))
			return _wander_dir(delta, walk, 30.0)
		State.THREAT:
			if threat == null or (d > 42.0 and _provoked <= 0.0):
				_calm += delta
				if _calm > 4.0:
					_calm = 0.0
					_enter(State.GRAZE)
				return Vector3.ZERO
			_calm = 0.0
			victim = threat
			var to := victim.global_position - global_position
			to.y = 0.0
			var facing := frontness(victim.global_position)
			var gap := gap_to(victim.global_position)
			if gap < 3.4 * size and facing > 0.55 and attack_cd <= 0.0:
				_start_windup("gore", 0.45)
			elif (d < 15.0 or _provoked > 0.0) and _t > 0.9 and facing > 0.93 and attack_cd <= 0.5 and d > 5.0:
				_charge_dir = to.normalized()
				_charge_hit.clear()
				_enter(State.CHARGE)
				if Game.audio != null:
					Game.audio.play("bellow", global_position, 2.0, randf_range(1.05, 1.2))
			# Turn on the spot to keep the horns pointed at the threat.
			return to.normalized() * 0.6
		State.CHARGE:
			if victim != null and is_instance_valid(victim):
				var to2 := victim.global_position - global_position
				to2.y = 0.0
				var ang := _charge_dir.signed_angle_to(to2.normalized(), Vector3.UP)
				_charge_dir = _charge_dir.rotated(Vector3.UP, clampf(ang, -0.45 * delta, 0.45 * delta))
				if _t > 3.4 or (to2.dot(forward()) < -4.0 and _t > 0.6):
					_enter(State.RECOVER)
			else:
				_enter(State.RECOVER)
			_charge_hits()
			return _charge_dir * run
		State.RECOVER:
			if _t > 1.5:
				_enter(State.THREAT)
			return Vector3.ZERO
		State.WINDUP:
			return _windup_tick(delta)
	return Vector3.ZERO


func _charge_hits() -> void:
	if speed < float(spec["run"]) * 0.45:
		return
	var seg: Array = spec["seg"]
	var horn := global_position + forward() * (float(seg[1]) * size + 0.4)
	for th in manager.threats:
		if _charge_hit.has(th):
			continue
		var off := th.global_position - horn
		if absf(off.y) > 2.6 * size:
			continue
		off.y = 0.0
		if off.length() < 1.9 * size:
			_charge_hit.append(th)
			_hit(th, float(spec["damage"]), forward() * 13.0 + Vector3.UP * 6.5)


# --------------------------------------------------------------------------- apex

func _apex(delta: float) -> Vector3:
	var threat := _nearest_threat()
	var d := _threat_dist
	var walk := float(spec["walk"])
	var run := float(spec["run"])
	match state:
		State.ROAM, State.GRAZE:
			if threat != null and (d < 62.0 or _provoked > 0.0):
				victim = threat
				_hunt_time = 0.0
				_enter(State.HUNT)
				_roar()
				return Vector3.ZERO
			var to_home := home - global_position
			to_home.y = 0.0
			if to_home.length() < 12.0:
				home = manager.random_spot(60.0)
			return to_home.normalized() * walk
		State.HUNT:
			_hunt_time += delta
			_retarget -= delta
			if _retarget <= 0.0 or victim == null or not is_instance_valid(victim) or not _victim_alive():
				_retarget = 1.2
				victim = threat
				var player := Game.player
				if player != null and player.alive and global_position.distance_to(player.global_position) < 14.0:
					victim = player
			if victim == null or (d > 90.0 and _provoked <= 0.0) or _hunt_time > 55.0:
				home = manager.random_spot(80.0)
				_enter(State.ROAM)
				return Vector3.ZERO
			var to := victim.global_position - global_position
			to.y = 0.0
			var seg: Array = spec["seg"]
			var head := global_position + forward() * (float(seg[1]) * size)
			var head_gap := Vector2(victim.global_position.x - head.x, victim.global_position.z - head.z).length()
			if head_gap < 3.6 * size and frontness(victim.global_position) > 0.6 and attack_cd <= 0.0:
				_start_windup("bite", 0.6)
				return Vector3.ZERO
			if _tail_cd <= 0.0 and _count_behind(6.0 * size) > 0:
				_start_windup("tail", 0.42)
				return Vector3.ZERO
			return to.normalized() * run
		State.WINDUP:
			return _windup_tick(delta)
	return Vector3.ZERO


func _victim_alive() -> bool:
	if victim is RaptorPlayer:
		return (victim as RaptorPlayer).alive
	if victim is DinoAgent:
		return (victim as DinoAgent).alive
	return false


func _count_behind(reach: float) -> int:
	var n := 0
	for th in manager.threats:
		var off := th.global_position - global_position
		off.y = 0.0
		if off.length() < reach and frontness(th.global_position) < -0.25:
			n += 1
	return n


func _roar() -> void:
	_bite_anim = 1.6
	body.act("roar")
	if Game.audio != null:
		Game.audio.play("rex_roar", global_position, 6.0, randf_range(0.92, 1.04))
	var player := Game.player
	if player != null:
		var d := global_position.distance_to(player.global_position)
		player.add_trauma(clampf(0.75 * (1.0 - d / 90.0), 0.0, 0.75))
		if not _noticed and d < 90.0 and Game.hud != null:
			_noticed = true
			Game.hud.toast("A Tyrannosaurus has your scent")
	if Game.pack != null and _threat_dist < 45.0:
		Game.pack.scatter(global_position, 1.6)


# --------------------------------------------------------------------------- reactions to gunfire

## A reaction begins, or (NONE) the last one is over. `dir` is which way to leap for a
## scatter, `speed` how fast (for a flee, a share of its running speed), and `seconds`
## how long a flinch or a stagger lasts. Called by the gun (Animals.cs) when the lab's
## rules have decided; nothing calls it when you are a raptor.
func react_set(mode: int, dir: Vector3, _goal: Vector3, speed: float, seconds: float) -> void:
	if not alive:
		return
	var was := react
	react = mode as React
	_react_dir = dir
	_react_speed = speed
	match react:
		React.NONE:
			if was == React.SCATTER:
				knock *= 0.4
			if kind == "prey":
				# Prey that has leapt or cowered does not go back to grazing: the herd runs.
				if was == React.SCATTER or was == React.DUCK or was == React.COVER:
					manager.alarm(herd_id)
					_enter(State.FLEE)
			elif was == React.FLEE:
				# It ran until its nerve came back. It settles where it stopped.
				_provoked = 0.0
				home = global_position
				_enter(State.ROAM if kind == "apex" else State.GRAZE)
		React.FLINCH:
			body.anim_flinch = 1.0
			body.act("hit")
			_notice_shooter()
		React.DUCK, React.COVER:
			_cancel_attack()
			_notice_shooter()
		React.SCATTER:
			_cancel_attack()
			if int(spec["size_class"]) == 0:
				jump(3.0)
			if kind == "prey":
				manager.alarm(herd_id)
		React.FLEE:
			_cancel_attack()
			if kind == "prey":
				manager.alarm(herd_id)
				if state != State.FLEE:
					_enter(State.FLEE)
		React.STAGGER:
			_cancel_attack()
			stun = maxf(stun, seconds)
			body.anim_flinch = 1.0
			body.act("hit")


## True while it is winding up an attack (a hit now may cancel it: animals.json painChance).
func react_winding() -> bool:
	return alive and state == State.WINDUP


## A hit broke its windup: the attack does not land.
func react_interrupt() -> void:
	_cancel_attack()
	body.anim_flinch = 1.0
	body.act("hit")


## Whether the reaction, not the animal's own AI, decides where it goes this tick. A leap
## aside is a shove on top of whatever it was doing, and fleeing prey flee as prey do.
func _react_holds() -> bool:
	match react:
		React.NONE, React.SCATTER:
			return false
		React.FLEE:
			return kind != "prey"
	return true


func _react_move() -> Vector3:
	if react != React.FLEE:
		return Vector3.ZERO  # a flinch, a cower, a stagger: it stops dead
	var shooter := Game.player
	var away := forward()
	if shooter != null:
		away = global_position - shooter.global_position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.01 else forward()
	return away * float(spec["run"]) * _react_speed


## A shot made it start: it knows where you are now.
func _notice_shooter() -> void:
	var shooter: Node3D = Game.player
	if shooter == null:
		return
	match kind:
		"prey":
			if state == State.GRAZE:
				victim = shooter
				_enter(State.ALERT)
		"charger":
			_provoked = 12.0
			if state == State.GRAZE:
				victim = shooter
				_enter(State.THREAT)
		_:
			_provoked = 12.0


## Stops an attack that has not landed: a windup is dropped, a charge pulls up.
func _cancel_attack() -> void:
	if state == State.WINDUP:
		_windup = 0.0
		attack_cd = maxf(attack_cd, float(spec["attack_cd"]) * 0.5)
		_enter(State.HUNT if kind == "apex" else State.THREAT)
	elif state == State.CHARGE:
		_enter(State.RECOVER)


# --------------------------------------------------------------------------- attacks

func _start_windup(attack: String, seconds: float) -> void:
	_attack = attack
	_windup = seconds
	_enter(State.WINDUP)
	body.act("attack", seconds)
	if attack == "bite" and Game.audio != null:
		Game.audio.play("rex_growl", global_position, 2.0, randf_range(0.9, 1.1))


func _windup_tick(delta: float) -> Vector3:
	_windup -= delta
	var face := Vector3.ZERO
	if victim != null and is_instance_valid(victim) and _attack != "tail":
		face = victim.global_position - global_position
		face.y = 0.0
		face = face.normalized() * 0.5
	if _windup <= 0.0:
		_resolve_attack()
		_enter(State.HUNT if kind == "apex" else State.THREAT)
	return face


func _resolve_attack() -> void:
	var seg: Array = spec["seg"]
	var f := forward()
	var dmg := float(spec["damage"])
	match _attack:
		"gore":
			attack_cd = float(spec["attack_cd"])
			_lunge = 1.0
			var horn := global_position + f * (float(seg[1]) * size)
			for th in manager.threats:
				var off := th.global_position - horn
				off.y = 0.0
				if off.length() < 2.6 * size and frontness(th.global_position) > 0.3:
					_hit(th, dmg * 0.6, f * 9.0 + Vector3.UP * 5.0)
		"bite":
			attack_cd = float(spec["attack_cd"])
			_bite_anim = 1.0
			_lunge = 1.0
			var head := global_position + f * (float(seg[1]) * size + 1.2)
			var best: Node3D = null
			var best_d := 3.4 * size
			for th in manager.threats:
				var off := th.global_position - head
				off.y = 0.0
				var l := off.length()
				if l < best_d and frontness(th.global_position) > 0.4:
					best_d = l
					best = th
			if best != null:
				_hit(best, dmg, f * 9.0 + Vector3.UP * 7.5)
				_hunt_time = 0.0
			if Game.audio != null:
				Game.audio.play("bite", global_position, 4.0, 0.55)
		"tail":
			_tail_cd = 5.0
			for th in manager.threats:
				var off := th.global_position - global_position
				off.y = 0.0
				if off.length() < 6.5 * size and frontness(th.global_position) < -0.15:
					var side := Vector3(-f.z, 0.0, f.x) * (1.0 if off.dot(Vector3(-f.z, 0.0, f.x)) > 0.0 else -1.0)
					_hit(th, dmg * 0.45, side * 10.0 + Vector3.UP * 5.5)
			body.anim_turn = 6.0


func _hit(who: Node3D, dmg: float, knock: Vector3) -> void:
	if who is RaptorPlayer:
		(who as RaptorPlayer).take_damage(dmg, self, knock)
		if Game.pack != null:
			Game.pack.defend_against(self)
	elif who is DinoAgent:
		var a := who as DinoAgent
		a.take_damage(dmg, self, "bite")
		a.knockback(knock)
	if Game.fx != null:
		Game.fx.blood(who.global_position + Vector3.UP, Vector3.UP, 1.2)
	if Game.audio != null:
		Game.audio.play("hit", who.global_position, 0.0, 0.8)


func _shake() -> void:
	_shake_in = randf_range(2.2, 3.4) if kind == "apex" else randf_range(2.8, 4.2)
	body.anim_flinch = 1.6
	_yaw_rate = 5.0
	var list := latchers.duplicate()
	for n in list:
		if not is_instance_valid(n):
			latchers.erase(n)
			continue
		if n is RaptorPlayer:
			(n as RaptorPlayer).on_shaken(0.38)
		elif randf() < 0.6:
			latchers.erase(n)
			n.call("on_thrown_off", self)
	if Game.audio != null:
		Game.audio.play("bellow" if kind == "charger" else "rex_growl", global_position, 0.0, 1.15)


# --------------------------------------------------------------------------- reactions

func _modify_damage(amount: float, attacker: Node3D, kind_of: String) -> float:
	if kind_of == "bleed" or attacker == null or not spec.has("front_armor"):
		return amount
	if latchers.has(attacker):
		return amount
	if frontness(attacker.global_position) > 0.55:
		if attacker is RaptorPlayer and not _hinted and Game.hud != null:
			_hinted = true
			Game.hud.toast("The frill shrugs off %s from the front. Get behind it." % ("rounds" if kind_of == "shot" else "bites"))
		return amount * float(spec["front_armor"])
	return amount


func _on_hurt(_amount: float, attacker: Node3D, kind_of: String) -> void:
	if kind_of == "bleed":
		return
	_provoked = 12.0
	match kind:
		"prey":
			manager.alarm(herd_id)
			if state != State.FLEE:
				_enter(State.FLEE)
			if Game.audio != null and randf() < 0.5:
				Game.audio.play("squeal", global_position, -3.0, randf_range(1.0, 1.3))
		"charger":
			if state == State.GRAZE:
				victim = attacker
				_enter(State.THREAT)
		_:
			if state == State.ROAM or state == State.GRAZE:
				victim = attacker
				_hunt_time = 0.0
				_enter(State.HUNT)
				_roar()


func _on_death(_killer: Node3D) -> void:
	if Game.audio != null:
		var snd := "squeal" if kind == "prey" else ("bellow" if kind == "charger" else "rex_roar")
		Game.audio.play(snd, global_position, 2.0, 0.75)
	manager.on_death(self)


func _animate_extra(delta: float) -> void:
	_bite_anim = maxf(_bite_anim - delta * 2.2, 0.0)
	_lunge = maxf(_lunge - delta * 3.0, 0.0)
	var winding := state == State.WINDUP and alive
	body.anim_bite = clampf(_bite_anim, 0.0, 1.0)
	if winding and _attack == "bite":
		# Telegraph: the head rears back with the jaws open before the lunge.
		body.anim_bite = 0.9
		body.look_pitch = 0.5
	body.anim_lunge = _lunge
	body.anim_head_down = _head_down if state == State.GRAZE else (0.45 if (state == State.CHARGE or state == State.THREAT) else 0.0)
	var cower := react == React.DUCK or react == React.COVER
	body.anim_crouch = move_toward(body.anim_crouch, 0.9 if cower else (0.35 if winding else 0.0), delta * (7.0 if cower else 4.0))
	if not alive:
		return
	if victim != null and is_instance_valid(victim) and state != State.GRAZE and state != State.ROAM and state != State.FLEE:
		if not (winding and _attack == "bite"):
			look_at_point(victim.global_position + Vector3.UP)
	else:
		look_ahead()
	# Heavy footfalls shake the ground near the player.
	if int(spec["size_class"]) >= 2 and speed > 0.6:
		var ph := body.phase
		if floori(ph * 2.0) != floori(_last_phase * 2.0):
			var player := Game.player
			if player != null:
				var d := global_position.distance_to(player.global_position)
				var reach := 46.0 if kind == "apex" else 26.0
				if d < reach:
					var k := 1.0 - d / reach
					player.add_trauma((0.34 if kind == "apex" else 0.2) * k * k)
					if Game.audio != null:
						Game.audio.play("stomp", global_position, lerpf(-10.0, 4.0, k), 0.8 if kind == "apex" else 1.1)
		_last_phase = ph
