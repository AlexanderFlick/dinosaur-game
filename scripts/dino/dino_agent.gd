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

# Hopping: a running pack raptor clears low things in its path instead of swerving round
# them. Trees and tree ferns are never jumped; rocks, cycads and carcasses can be.
## Tallest obstacle (metres above the take-off ground) a raptor will hop.
const HOP_MAX_HEIGHT := 1.6
## Slowest a raptor can be running (m/s) and still hop; slower, it steers round.
const HOP_MIN_SPEED := 10.0
## How far the feet clear the obstacle's top (m).
const HOP_CLEARANCE := 0.35
## Fastest take-off (m/s upwards). 11 m/s is a leap of about 2.5 m, near a raptor's best.
const HOP_MAX_UP := 11.0
## How far ahead, in seconds of running, a raptor sees something to hop and commits to it.
const HOP_LOOKAHEAD := 0.45
## Rest after landing before the next hop can be planned (seconds).
const HOP_COOLDOWN := 0.35
## Each raptor's chance of hopping a given obstacle (rather than going round) is picked
## once, between these two.
const HOP_KEEN_MIN := 0.55
const HOP_KEEN_MAX := 0.95
## Take-off comes up to this many times earlier than the least needed (higher, longer
## hops), picked per hop, so the pack does not hop in step.
const HOP_EARLY_MAX := 1.3
## Largest drop (m) from take-off to landing ground; a longer fall is not planned.
const HOP_MAX_DROP := 3.0
## A carcass lying on its side is counted as this share of the animal's standing height.
const HOP_CARCASS_HEIGHT := 0.45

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

## Set by setup() for the raptor; only pack members (is_pack) actually hop.
var hops := false
## Hops made and the smallest gap (m) between feet and an obstacle's top while over it,
## by every animal since the game started. The smoke test prints them.
static var hop_count := 0
static var hop_worst_clear := INF
var _hop_keen := 0.8
## 0 = not hopping, 1 = running in, committed to a hop, 2 = in the air over it.
var _hop_state := 0
var _hop_c := Vector2.ZERO
var _hop_dir := Vector3.FORWARD
## Half the obstacle's length along the run, bare and padded by the body.
var _hop_core := 0.0
var _hop_half := 0.0
var _hop_top := 0.0
var _hop_early := 1.0
var _hop_cd := 0.0
var _hop_tick := 0
var _hop_skip := Vector2(INF, INF)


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
	hops = String(spec.get("id", "")) == "raptor"
	_hop_keen = randf_range(HOP_KEEN_MIN, HOP_KEEN_MAX)
	_hop_tick = randi() % 3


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


## Where a bullet's ray (from `o` along the unit vector `d`, out to `max_t` metres) first
## meets this animal: Vector2(distance, part), or Vector2(-1, 0) for a miss. Parts are 0
## body, 1 head, 2 limb (legs and tail), the order of the gun's own HitPart.
##
## The melee capsule above is too coarse to shoot at, so this tests the body plan itself:
## a chain of capsules down the spine, the legs, and the head where the skeleton has it
## this frame (so a lowered or turned head is where it looks). The spine and legs are in
## their standing pose: a stride or a crouch moves the real legs a little off these.
func shot_test(o: Vector3, d: Vector3, max_t: float) -> Vector2:
	var miss := Vector2(-1.0, 0.0)
	if body == null:
		return miss
	# Cheap reject: a ball round the whole animal.
	var seg: Array = spec["seg"]
	var reach := maxf(absf(float(seg[0])), absf(float(seg[1]))) * size * 1.5 + float(spec["height"]) * size
	var to_c := centre() - o
	var along := to_c.dot(d)
	if along < -reach or along > max_t + reach or to_c.length_squared() - along * along > reach * reach:
		return miss
	var xf := body.global_transform
	var best := max_t
	var part := -1
	# The spine, tail tip to the back of the skull.
	var keys: Array = spec["spine"]
	var hips := 0
	for i in keys.size():
		if String(keys[i][5]) == "hips":
			hips = i
	for i in keys.size() - 1:
		var k0: Array = keys[i]
		var k1: Array = keys[i + 1]
		var r0 := maxf(float(k0[2]), (float(k0[3]) + float(k0[4])) * 0.5)
		var r1 := maxf(float(k1[2]), (float(k1[3]) + float(k1[4])) * 0.5)
		var t := _ray_capsule(o, d, xf * Vector3(0.0, float(k0[1]), -float(k0[0])), xf * Vector3(0.0, float(k1[1]), -float(k1[0])), maxf((r0 + r1) * 0.5, 0.03) * size, best)
		if t >= 0.0:
			best = t
			part = 2 if i + 1 < hips else 0
	# The legs (and a quadruped's front legs).
	for limb_name: String in ["leg", "arm"]:
		if not spec.has(limb_name):
			continue
		var limb: Dictionary = spec[limb_name]
		if limb_name == "arm" and not bool(limb.get("is_leg", false)):
			continue
		var joints: Array = [limb["hip"], limb["knee"], limb["ankle"], limb["toe"]] if limb_name == "leg" else [limb["shoulder"], limb["elbow"], limb["wrist"], limb["hand"]]
		var radii: Array = limb["r"]
		for side: float in [-1.0, 1.0]:
			for j in 3:
				var t2 := _ray_capsule(o, d, xf * Species.pos(joints[j], side), xf * Species.pos(joints[j + 1], side), maxf(float(radii[j]), 0.03) * size, best)
				if t2 >= 0.0:
					best = t2
					part = 2
	# The head, from the joint at the back of the skull forward along the snout.
	var head: Dictionary = spec["head"]
	var last: Array = keys[keys.size() - 1]
	var joint := xf * Vector3(0.0, float(last[1]), -float(last[0]))
	if body.skeleton != null and body.bone.has("head") and int(body.bone["head"]) >= 0:
		joint = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(int(body.bone["head"])).origin
	var snout := joint + forward() * (float(head["len"]) * size * 0.85)
	var head_r := maxf(float(head["w"]), float(head["h"]) + float(head["jaw"]) * 0.5) * size * 1.15
	var t3 := _ray_capsule(o, d, joint, snout, head_r, best)
	if t3 >= 0.0:
		best = t3
		part = 1
	return Vector2(best, float(part)) if part >= 0 else miss


## Distance along a ray (unit `d`) to a capsule from `a` to `b` of radius `r`, or -1 when
## it misses or the hit is beyond `max_t`. It finds where the ray passes closest to the
## capsule's axis and steps back to the surface, which is exact enough at these sizes.
static func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float, max_t: float) -> float:
	var ab := b - a
	var ao := o - a
	var ab_len2 := ab.length_squared()
	var t := 0.0
	var s := 0.0
	if ab_len2 < 0.000001:
		t = maxf(-ao.dot(d), 0.0)
	else:
		var dab := d.dot(ab)
		var denom := ab_len2 - dab * dab
		if denom > 0.000001:
			s = clampf((ao.dot(ab) - ao.dot(d) * dab) / denom, 0.0, 1.0)
		else:
			s = clampf(ao.dot(ab) / ab_len2, 0.0, 1.0)
		t = maxf((a + ab * s - o).dot(d), 0.0)
		s = clampf((o + d * t - a).dot(ab) / ab_len2, 0.0, 1.0)
		t = maxf((a + ab * s - o).dot(d), 0.0)
	var gap2 := (o + d * t).distance_squared_to(a + ab * s)
	if gap2 > r * r:
		return -1.0
	var hit := maxf(t - sqrt(r * r - gap2), 0.0)
	return hit if hit <= max_t else -1.0


## The animal's core for judging how close a shot passed: [one end, the other end, radius]
## of a capsule along the spine at chest height (the same one closest_on_spine uses).
func shot_core() -> Array:
	var seg: Array = spec["seg"]
	var f := forward()
	var chest := global_position + Vector3.UP * (float(spec["height"]) * size * 0.6)
	return [chest + f * (float(seg[0]) * size), chest + f * (float(seg[1]) * size), radius]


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
	if hops and is_pack:
		desired = _hop_think(desired, delta)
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
	speed = move_toward(speed, want * speed_mult * wet * Game.animal_pace, accel * delta)
	var f := forward()
	vel.x = f.x * speed + knock.x
	vel.z = f.z * speed + knock.z
	knock = knock.move_toward(Vector3.ZERO, 30.0 * delta)
	var p := global_position
	p.x += vel.x * delta
	p.z += vel.z * delta
	# In a hop, low obstacles under the feet do not push the animal sideways.
	p = veg.resolve(p, radius * 0.55, global_position.y if _hop_state == 2 else -INF)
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
			if _hop_state == 2:
				_hop_state = 0
				_hop_cd = HOP_COOLDOWN
			_on_land()
	if _hop_state == 2:
		_hop_track(p)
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


# --------------------------------------------------------------------------- hopping

## Decide about hops before a movement tick. Returns the velocity to steer by: unchanged,
## or held straight on while running in to a hop it has committed to.
func _hop_think(desired: Vector3, delta: float) -> Vector3:
	_hop_cd = maxf(_hop_cd - delta, 0.0)
	if _hop_state == 2:
		if not grounded:
			return desired
		_hop_state = 0
	if not grounded or stun > 0.0 or not alive or in_water:
		_hop_state = 0
		return desired
	var v := speed
	var p := global_position
	if _hop_state == 1:
		var along := Vector2(_hop_dir.x, _hop_dir.z).dot(_hop_c - Vector2(p.x, p.z))
		var need := _hop_need(v, _hop_top - p.y)
		var keep := Vector2(desired.x, desired.z).length()
		# Called off if it slows (the pack stopping), the obstacle now looks too tall, or it
		# is no longer just ahead (a catch-up teleport, a shove).
		if v < HOP_MIN_SPEED * 0.85 or keep < HOP_MIN_SPEED * 0.85 or need < 0.0 or along > need * _hop_early + v * HOP_LOOKAHEAD + 2.0:
			return _hop_cancel(desired)
		if along <= need * _hop_early:
			if along < need * 0.97:
				return _hop_cancel(desired)
			var up := GRAVITY * along / v
			if up > HOP_MAX_UP:
				return _hop_cancel(desired)
			yaw = atan2(-_hop_dir.x, -_hop_dir.z)
			jump(up)
			_hop_state = 2
			hop_count += 1
			return _hop_dir * v
		# Run straight in: no swerving round the thing about to be jumped.
		return _hop_dir * keep
	# Look for something to hop every third tick; a hop is planned half a second ahead.
	_hop_tick += 1
	if _hop_cd > 0.0 or v < HOP_MIN_SPEED or _hop_tick % 3 != 0:
		return desired
	_hop_plan(p, v)
	if _hop_state == 1:
		return _hop_dir * Vector2(desired.x, desired.z).length()
	return desired


## Least take-off distance before the obstacle's centre for the feet to clear its padded
## span at height `rise` above the take-off ground, or -1 if it is too tall.
func _hop_need(v: float, rise: float) -> float:
	if rise > HOP_MAX_HEIGHT:
		return -1.0
	var h := maxf(rise, 0.0) + HOP_CLEARANCE
	return sqrt(_hop_half * _hop_half + 2.0 * v * v * h / GRAVITY)


func _hop_cancel(desired: Vector3) -> Vector3:
	_hop_state = 0
	_hop_skip = _hop_c
	return desired


## Find the first obstacle on the line of running. Commit to hopping it if it is low,
## the raptor is at the right distance, this raptor feels like it, the whole arc is clear
## and there is somewhere to land.
func _hop_plan(p: Vector3, v: float) -> void:
	var f := forward()
	var reach := v * HOP_LOOKAHEAD + 26.0
	var found := _hop_corridor(p, f, reach)
	# Nearest obstacle actually in the way: (along, half, top, miss).
	var best := -1
	for i in found.size():
		var o: Vector4 = found[i][0]
		if o.w < radius * 0.5 and o.x - o.y > 0.0 and (best < 0 or o.x - o.y < (found[best][0] as Vector4).x - (found[best][0] as Vector4).y):
			best = i
	if best < 0:
		_hop_skip = Vector2(INF, INF)
		return
	var o: Vector4 = found[best][0]
	var c: Vector2 = found[best][1]
	if c.is_equal_approx(_hop_skip) or o.z == INF:
		return
	_hop_core = o.y
	_hop_half = o.y + radius * 0.6
	var need := _hop_need(v, o.z - p.y)
	# Too tall from here (it may not be from nearer, on a slope): look again later.
	if need < 0.0:
		return
	var early := randf_range(1.0, HOP_EARLY_MAX)
	# Never so early that the take-off would be beyond a raptor's spring.
	early = minf(early, HOP_MAX_UP * v / (GRAVITY * need))
	if early < 1.0:
		return
	var take := need * early
	if o.x > take + v * HOP_LOOKAHEAD:
		return  # Not yet: look again as it comes nearer.
	if o.x < take or randf() > _hop_keen:
		_hop_skip = c
		return
	# The arc, measured from the take-off point: height y(s) = up*s/v - g*s*s/(2*v*v).
	var start := o.x - take
	var up := GRAVITY * take / v
	# Where it comes down: level ground lands as far past the obstacle as it took off
	# before it; downhill carries it further, uphill brings it down sooner.
	var span := take * 2.0
	var land := p + f * (start + span)
	var ground := terrain.height_at(land.x, land.z)
	for k in 2:
		var drop := minf(ground - p.y, 0.0)
		span = v * (up + sqrt(up * up - 2.0 * GRAVITY * drop)) / GRAVITY
		land = p + f * (start + span)
		ground = terrain.height_at(land.x, land.z)
	# Not deep water, not a steep bank up, not a long drop; and uphill, the ground just
	# past the obstacle must still be under the arc.
	var past := take + _hop_half
	var past_at := p + f * (start + past)
	var past_y := up * past / v - GRAVITY * past * past / (2.0 * v * v)
	if ground > p.y + 1.2 or ground < p.y - HOP_MAX_DROP or ground < Terrain.WATER_LEVEL - 0.6 or terrain.height_at(past_at.x, past_at.z) > p.y + past_y - 0.2:
		_hop_skip = c
		return
	for i in found.size():
		if i == best:
			continue
		var q: Vector4 = found[i][0]
		var s0 := q.x - q.y - radius * 0.6 - start
		var s1 := q.x + q.y + radius * 0.6 - start
		if s1 < 0.0 or s0 > span + radius + 0.5:
			continue
		# Anything else under the arc must be low and cleared too, and none of it where it lands.
		if q.z == INF or s1 > span:
			_hop_skip = c
			return
		for s: float in [maxf(s0, 0.0), s1]:
			var y := up * s / v - GRAVITY * s * s / (2.0 * v * v)
			if p.y + y < q.z + HOP_CLEARANCE * 0.6:
				_hop_skip = c
				return
	_hop_state = 1
	_hop_c = c
	_hop_dir = f
	_hop_top = o.z
	_hop_early = early


## Everything near the line from p along f, out to `reach`: a list of
## [Vector4(along, half length along the line, top height, sideways miss), Vector2 centre].
## `miss` below zero means the line runs through it.
func _hop_corridor(p: Vector3, f: Vector3, reach: float) -> Array:
	var out: Array = []
	var f2 := Vector2(f.x, f.z)
	var p2 := Vector2(p.x, p.z)
	var e := p2 + f2 * reach
	var pad := 5.0
	var c0 := Vector2i(floori((minf(p2.x, e.x) - pad) / Vegetation.HASH_CELL), floori((minf(p2.y, e.y) - pad) / Vegetation.HASH_CELL))
	var c1 := Vector2i(floori((maxf(p2.x, e.x) + pad) / Vegetation.HASH_CELL), floori((maxf(p2.y, e.y) + pad) / Vegetation.HASH_CELL))
	var side := radius + 0.3
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var cell := Vector2i(cx, cz)
			var list := veg.obstacles_at(cell)
			if list.is_empty():
				continue
			var tops := veg.obstacle_tops_at(cell)
			for i in list.size():
				var o := list[i]
				var d := Vector2(o.x, o.y) - p2
				var along := d.dot(f2)
				if along + o.z < 0.0 or along - o.z > reach:
					continue
				var miss := absf(d.cross(f2)) - o.z
				if miss < side:
					out.append([Vector4(along, o.z, tops[i] if i < tops.size() else INF, miss), Vector2(o.x, o.y)])
	# Carcasses lying in the way, as their spine from hips to chest plus the body's girth.
	var wl := Game.wildlife
	if wl == null:
		return out
	var mine: Variant = get("target")
	for a: DinoAgent in wl.agents:
		if a.alive or a == mine or not a.is_carcass():
			continue
		var seg: Array = a.spec["seg"]
		var af := Vector2(a.forward().x, a.forward().z)
		var ap := Vector2(a.global_position.x, a.global_position.z)
		var pa := ap + af * (float(seg[0]) * a.size) - p2
		var pb := ap + af * (float(seg[1]) * a.size) - p2
		var ta := pa.dot(f2)
		var tb := pb.dot(f2)
		if maxf(ta, tb) + a.radius < 0.0 or minf(ta, tb) - a.radius > reach:
			continue
		var la := pa.cross(f2)
		var lb := pb.cross(f2)
		var miss := -a.radius if la * lb <= 0.0 else minf(absf(la), absf(lb)) - a.radius
		if miss < side:
			var top := a.global_position.y + float(a.spec["height"]) * a.size * HOP_CARCASS_HEIGHT
			out.append([Vector4((ta + tb) * 0.5, absf(ta - tb) * 0.5 + a.radius, top, miss), p2 + (pa + pb) * 0.5])
	return out


## In the air over a hop: note how far the feet are above the obstacle while over it.
func _hop_track(p: Vector3) -> void:
	var along := Vector2(_hop_dir.x, _hop_dir.z).dot(Vector2(p.x, p.z) - _hop_c)
	if absf(along) <= _hop_core:
		hop_worst_clear = minf(hop_worst_clear, p.y - _hop_top)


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
