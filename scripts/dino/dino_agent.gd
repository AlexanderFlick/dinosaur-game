class_name DinoAgent
extends Node3D
## Base for every AI dinosaur (pack members and wildlife).
##
## Agents do not use physics bodies. They run on the terrain height field, steer around
## trunks and rocks with the vegetation obstacle hash, and are hit-tested as a capsule
## lying along their spine. That keeps dozens of animals cheap and stable.

signal died(agent: DinoAgent, killer: Node3D)
## Emitted just before the node is freed, so managers can drop their reference first.
signal removed(agent: DinoAgent)

const GRAVITY := 24.0
const CARCASS_TIME := 150.0

var spec: Dictionary
var body: DinoBody
var terrain: Terrain
var veg: Vegetation
var is_pack := false
var alive := true
var health := 100.0
var max_health := 100.0
var vel := Vector3.ZERO
var speed := 0.0
var yaw := 0.0
var grounded := true
var radius := 0.5
var size := 1.0
var meat := 0.0
var speed_mult := 1.0
var stun := 0.0
var attack_cd := 0.0
var last_attacker: Node3D
var latchers: Array[Node3D] = []
var knock := Vector3.ZERO
var in_water := false

var _yaw_rate := 0.0
var _flash := 0.0
var _bleed_dps := 0.0
var _bleed_time := 0.0
var _dead_time := 0.0
var _fall_side := 1.0
var _pitch_s := 0.0
var _frame := 0
var _sunk := 0.0
var _removed := false


func setup(p_spec: Dictionary, look: Dictionary, p_terrain: Terrain, p_veg: Vegetation) -> void:
	spec = p_spec
	terrain = p_terrain
	veg = p_veg
	size = float(look.get("size", 1.0))
	radius = float(spec["radius"]) * size
	max_health = float(spec["health"]) * size
	health = max_health
	body = DinoBody.new()
	body.name = "Body"
	add_child(body)
	body.build(spec, look)
	_frame = randi() % 4
	_fall_side = 1.0 if randf() < 0.5 else -1.0


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func centre() -> Vector3:
	return global_position + Vector3.UP * (float(spec["height"]) * size * 0.55)


func top_y() -> float:
	return global_position.y + float(spec["height"]) * size


## Closest point on the spine segment (at chest height) to a world position.
func closest_on_spine(p: Vector3) -> Vector3:
	var seg: Array = spec["seg"]
	var f := forward()
	var a := global_position + f * (float(seg[0]) * size)
	var b := global_position + f * (float(seg[1]) * size)
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	var c := a + ab * t
	c.y = global_position.y + float(spec["height"]) * size * 0.6
	return c


## Horizontal gap between a point and this animal's body surface (negative = inside).
func gap_to(p: Vector3) -> float:
	var c := closest_on_spine(p)
	return Vector2(p.x - c.x, p.z - c.z).length() - radius


## -1 = directly behind the head, +1 = straight in front of the snout.
func frontness(p: Vector3) -> float:
	var d := p - global_position
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return 0.0
	return forward().dot(d.normalized())


# --------------------------------------------------------------------------- movement

## Run one movement tick towards a desired horizontal velocity.
func move_step(desired: Vector3, delta: float, turn_rate: float, accel: float) -> void:
	var want := Vector2(desired.x, desired.z).length()
	if stun > 0.0:
		want = 0.0
	if want > 0.05:
		var want_yaw := atan2(-desired.x, -desired.z)
		var diff := angle_difference(yaw, want_yaw)
		var step := clampf(diff, -turn_rate * delta, turn_rate * delta)
		yaw = wrapf(yaw + step, -PI, PI)
		_yaw_rate = step / delta
		# Animals slow down to turn; they do not strafe.
		want *= lerpf(0.3, 1.0, maxf(cos(diff), 0.0))
	else:
		_yaw_rate = 0.0
	# Wading and swimming are slower than running.
	var wet := 0.62 if in_water else 1.0
	speed = move_toward(speed, want * speed_mult * wet, accel * delta)
	var f := forward()
	vel.x = f.x * speed + knock.x
	vel.z = f.z * speed + knock.z
	knock = knock.move_toward(Vector3.ZERO, 30.0 * delta)
	var p := global_position
	p.x += vel.x * delta
	p.z += vel.z * delta
	p = veg.resolve(p, radius * 0.55)
	# Small animals float once the water is deeper than their legs; big ones wade.
	var bed := terrain.height_at(p.x, p.z)
	var ground := maxf(bed, Terrain.WATER_LEVEL - float(spec["height"]) * size * 0.42)
	in_water = bed < Terrain.WATER_LEVEL - 0.15
	if grounded:
		p.y = ground
		vel.y = 0.0
	else:
		vel.y -= GRAVITY * delta
		p.y += vel.y * delta
		if p.y <= ground:
			p.y = ground
			grounded = true
			vel.y = 0.0
			_on_land()
	global_position = p
	rotation.y = yaw


func jump(up_speed: float, boost: float = 0.0) -> void:
	if not grounded or not alive:
		return
	grounded = false
	vel.y = up_speed
	speed += boost


func _on_land() -> void:
	pass


## Steering term that keeps an animal on the playable part of the map and out of deep water.
func bounds_push(p: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var r := Vector2(p.x, p.z).length()
	if r > Terrain.PLAY_RADIUS - 25.0:
		push -= Vector3(p.x, 0.0, p.z) / r * ((r - (Terrain.PLAY_RADIUS - 25.0)) / 12.0)
	return push


# --------------------------------------------------------------------------- damage

func take_damage(amount: float, attacker: Node3D, kind: String = "bite") -> float:
	if not alive or amount <= 0.0:
		return 0.0
	amount = _modify_damage(amount, attacker, kind)
	health -= amount
	if attacker != null:
		last_attacker = attacker
	if kind != "bleed":
		_flash = 1.0
		body.anim_flinch = 1.0
		body.act("hit")
	body.set_damage(1.0 - health / max_health)
	_on_hurt(amount, attacker, kind)
	if health <= 0.0:
		die(attacker)
	return amount


func _modify_damage(amount: float, _attacker: Node3D, _kind: String) -> float:
	return amount


func _on_hurt(_amount: float, _attacker: Node3D, _kind: String) -> void:
	pass


func add_bleed(dps: float, seconds: float) -> void:
	_bleed_dps = minf(_bleed_dps + dps, dps * 3.0)
	_bleed_time = maxf(_bleed_time, seconds)


func knockback(impulse: Vector3) -> void:
	knock += Vector3(impulse.x, 0.0, impulse.z)
	if impulse.y > 0.0 and grounded:
		grounded = false
		vel.y = impulse.y


func die(killer: Node3D) -> void:
	if not alive:
		return
	alive = false
	health = 0.0
	meat = float(spec["meat"]) * size
	release_latchers()
	died.emit(self, killer)
	_on_death(killer)


func _on_death(_killer: Node3D) -> void:
	pass


## Take a mouthful from a carcass. Returns how much was actually eaten.
func eat(amount: float) -> float:
	if alive or meat <= 0.0:
		return 0.0
	var got := minf(amount, meat)
	meat -= got
	return got


func is_carcass() -> bool:
	return not alive and meat > 0.0 and not _removed


# --------------------------------------------------------------------------- latching

func add_latcher(n: Node3D) -> void:
	if not latchers.has(n):
		latchers.append(n)


func remove_latcher(n: Node3D) -> void:
	latchers.erase(n)


## Throw off everything clinging to this animal.
func release_latchers() -> void:
	var list := latchers.duplicate()
	latchers.clear()
	for n in list:
		if is_instance_valid(n) and n.has_method("on_thrown_off"):
			n.call("on_thrown_off", self)


# --------------------------------------------------------------------------- per-frame

## Shared timers. Subclasses call this at the top of their physics tick.
func tick_common(delta: float) -> void:
	attack_cd = maxf(attack_cd - delta, 0.0)
	stun = maxf(stun - delta, 0.0)
	if _bleed_time > 0.0 and alive:
		_bleed_time -= delta
		take_damage(_bleed_dps * delta, last_attacker, "bleed")
		if _bleed_time <= 0.0:
			_bleed_dps = 0.0
	if not alive:
		_dead_time += delta
		# Settle onto the ground, then sink away once the carcass is finished.
		if not grounded:
			move_step(Vector3.ZERO, delta, 0.0, 30.0)
		else:
			speed = move_toward(speed, 0.0, 20.0 * delta)
			var p := global_position
			var f := forward()
			p += f * speed * delta
			p.y = maxf(terrain.height_at(p.x, p.z), Terrain.WATER_LEVEL - float(spec["height"]) * size * 0.42) - _sunk
			global_position = p
		if (_dead_time > CARCASS_TIME or meat <= 0.0) and _dead_time > 6.0:
			_sunk += delta * 0.45
			if _sunk > float(spec["height"]) * size * 0.8 + 1.0:
				_removed = true
				removed.emit(self)
				queue_free()


func _process(delta: float) -> void:
	if body == null:
		return
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var far := false
	if cam != null:
		var d2 := cam.global_position.distance_squared_to(global_position)
		if d2 > 260.0 * 260.0:
			return
		# Behind the camera and not close: nobody can see the pose, so leave it.
		if d2 > 45.0 * 45.0 and cam.is_position_behind(global_position):
			return
		far = d2 > 70.0 * 70.0
	var step := delta
	if far:
		if _frame % 2 == 0:
			return
		step = delta * 2.0
	_flash = maxf(_flash - delta * 5.0, 0.0)
	body.set_flash(_flash)
	body.anim_flinch = maxf(body.anim_flinch - delta * 4.0, 0.0)
	body.anim_speed = speed
	body.anim_turn = _yaw_rate
	body.anim_air = move_toward(body.anim_air, 0.0 if grounded else 1.0, delta * 6.0)
	body.anim_dead = move_toward(body.anim_dead, 0.0 if alive else 1.0, delta * 2.2)
	# Pitch with the slope on the ground, with the arc in the air.
	var f := forward()
	var target_pitch := 0.0
	if not grounded:
		target_pitch = clampf(vel.y * 0.035, -0.5, 0.5)
	elif alive:
		var reach := maxf(radius * 1.5, 0.6)
		var p := global_position
		var dh := terrain.height_at(p.x + f.x * reach, p.z + f.z * reach) - terrain.height_at(p.x - f.x * reach, p.z - f.z * reach)
		target_pitch = clampf(atan2(dh, reach * 2.0), -0.5, 0.5)
	_pitch_s = lerpf(_pitch_s, target_pitch, 1.0 - exp(-8.0 * step))
	body.anim_pitch = _pitch_s
	if not alive and not body.uses_model():
		# Topple onto one side. (A bought model has its own fall.)
		var t := clampf(_dead_time * 1.8, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)
		body.rotation.z = _fall_side * t * 1.45
		body.position.y = t * radius * 0.55
	_animate_extra(step)
	body.animate(step)


## Hook for subclasses to set attack poses and look targets before the body animates.
func _animate_extra(_delta: float) -> void:
	pass


## Point the head at a world position (within what the neck allows).
func look_at_point(target: Vector3) -> void:
	var d := target - (global_position + Vector3.UP * (float(spec["height"]) * size * 0.8))
	var want_yaw := atan2(-d.x, -d.z)
	body.look_yaw = clampf(angle_difference(yaw, want_yaw), -1.2, 1.2)
	body.look_pitch = clampf(atan2(d.y, maxf(Vector2(d.x, d.z).length(), 0.1)), -0.6, 0.6)


func look_ahead() -> void:
	body.look_yaw = 0.0
	body.look_pitch = 0.0
