class_name PackManager
extends Node3D
## Owns the player's pack: spawning, the shared hunt target, attack turns, the Rally Roar
## frenzy and bringing in replacements for raptors that were killed.

## How often (s) the pack looks round for prey and danger.
const SCAN_EVERY := 0.4
## How far (m) from the player the pack keeps an eye on prey.
const PREY_RANGE := 100.0
## Within this distance (m) of the player a Tyrannosaurus puts the pack on edge.
const REX_RANGE := 90.0

var members: Array[PackMember] = []
var focus: DinoAgent
var frenzy := 0.0
var time := 0.0
var terrain: Terrain
var veg: Vegetation
## How long (s) the player has been standing still (below PackMember.IDLE_SPEED).
var still_time := 0.0
## The nearest prey animal the pack has noticed by itself, or null.
var seen_prey: DinoAgent
## A Tyrannosaurus close to the player, or null.
var rex: DinoAgent
## The raptor that creeps towards seen_prey and points at it while the player stands.
var pointer: PackMember

var _scan_in := 0.0

var _tokens: Array[PackMember] = []
var _recruit_in := 0.0
var _calm_time := 0.0


func setup(p_terrain: Terrain, p_veg: Vegetation, player: RaptorPlayer) -> void:
	terrain = p_terrain
	veg = p_veg
	player.leaped.connect(_on_player_leaped)
	player.struck.connect(_on_player_struck)
	player.respawned.connect(_on_player_respawned)
	Game.profile_changed.connect(refresh)


func spawn_all() -> void:
	var player := Game.player
	var want := int(Game.profile["pack_size"])
	for i in want:
		var ang := TAU * float(i) / float(want)
		var p := player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * (3.5 + float(i % 3))
		_spawn(i, p)


func _spawn(i: int, pos: Vector3) -> PackMember:
	var m := PackMember.new()
	m.name = "Pack%d" % i
	add_child(m)
	m.setup(Species.RAPTOR, Game.pack_look(i), terrain, veg)
	m.init_member(self, i)
	m.global_position = terrain.snap(pos)
	m.yaw = randf() * TAU
	m.rotation.y = m.yaw
	m.reset_physics_interpolation()
	members.append(m)
	return m


## Re-apply the customization to the whole pack (called when the profile changes).
func refresh() -> void:
	var want := int(Game.profile["pack_size"])
	var player := Game.player
	while members.size() > want:
		var m: PackMember = members.pop_back()
		release_token(m)
		m.queue_free()
	for i in members.size():
		members[i].index = i
		var look := Game.pack_look(i)
		var m2 := members[i]
		m2.size = float(look.get("size", 1.0))
		m2.radius = float(Species.RAPTOR["radius"]) * m2.size
		# Feathers change the mesh; everything else is just shader parameters.
		if int(m2.body.look.get("feathers", 0)) != int(look["feathers"]):
			m2.body.build(Species.RAPTOR, look)
		else:
			m2.body.apply_look(look)
	if player != null:
		while members.size() < want:
			var back := -player.heading()
			_spawn(members.size(), player.global_position + back * randf_range(5.0, 9.0) + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)))


func alive_count() -> int:
	var n := 0
	for m in members:
		if m.alive:
			n += 1
	return n


func damage_mult() -> float:
	return 1.6 if frenzy > 0.0 else 1.0


func max_attackers() -> int:
	var n := 2
	if frenzy > 0.0:
		n += 1
	if members.size() >= 8:
		n += 1
	return n


func request_token(m: PackMember) -> bool:
	if _tokens.has(m):
		return true
	if _tokens.size() >= max_attackers():
		return false
	_tokens.append(m)
	return true


func release_token(m: PackMember) -> void:
	_tokens.erase(m)


func order_attack(t: DinoAgent) -> void:
	if t == null or not t.alive:
		return
	focus = t
	_calm_time = 0.0
	for m in members:
		if m.alive:
			m.set_target(t)


func recall() -> void:
	focus = null
	_tokens.clear()
	for m in members:
		if m.alive:
			m.has_token = false
			m.set_target(null)


func rally(seconds: float) -> void:
	frenzy = seconds
	for m in members:
		if m.alive and m.mode == PackMember.Mode.SCATTER:
			m.mode = PackMember.Mode.FOLLOW
		if m.alive and randf() < 0.6:
			m.body.act("call")
			if Game.audio != null:
				Game.audio.play("chirp", m.global_position, -4.0, randf_range(0.8, 1.1))


func scatter(from: Vector3, seconds: float) -> void:
	if frenzy > 0.0:
		return
	for m in members:
		m.scatter(from, seconds * randf_range(0.7, 1.2))


## Something attacked the player: the pack turns on it unless already busy.
func defend_against(attacker: DinoAgent) -> void:
	if focus == null and attacker != null and attacker.alive:
		order_attack(attacker)


func on_member_hurt(_m: PackMember, attacker: Node3D) -> void:
	if focus == null and attacker is DinoAgent and (attacker as DinoAgent).alive:
		order_attack(attacker as DinoAgent)


func on_member_died(m: PackMember) -> void:
	members.erase(m)
	release_token(m)
	for i in members.size():
		members[i].index = i
	_recruit_in = 30.0
	if Game.hud != null:
		Game.hud.toast("A packmate has fallen")


func _on_player_leaped(kind: String, direction: Vector3, power: float) -> void:
	# Not everyone leaps with the player: each raptor has its own odds and its own lag
	# (PackMember.LEAP_CHANCE, LEAP_LAG), and the nearest one always goes so the leap is
	# answered. Heights differ a little from raptor to raptor.
	var player := Game.player
	var nearest: PackMember = null
	var nearest_d := INF
	var any := false
	for m in members:
		if not m.alive:
			continue
		var d := m.global_position.distance_to(player.global_position)
		if d > 32.0:
			continue
		if d < nearest_d:
			nearest_d = d
			nearest = m
		var chance := float(PackMember.LEAP_CHANCE[m.role]) + (0.15 if kind == "pounce" else 0.0)
		if randf() < chance:
			any = true
			_leap_member(m, d, kind, direction, power)
	if not any and nearest != null:
		_leap_member(nearest, nearest_d, kind, direction, power)


func _leap_member(m: PackMember, d: float, kind: String, direction: Vector3, power: float) -> void:
	var delay := 0.04 + d * 0.016 + randf() * (0.12 + float(PackMember.LEAP_LAG[m.role]))
	var lift := randf_range(0.88, 1.08)
	if kind == "pounce":
		var launch := lerpf(13.0, 19.0, power)
		var flat := Vector2(direction.x, direction.z).length()
		m.queue_leap(delay, maxf(direction.y, 0.25) * launch * 0.95 * lift, launch * flat, true)
	else:
		m.queue_leap(delay, (7.6 + 2.6 * minf(power, 1.0)) * lift, m.speed + 1.5, false)


func _on_player_struck(t: DinoAgent, _kind: String, _damage: float) -> void:
	if t == null:
		return
	if t.alive:
		if focus == null or not is_instance_valid(focus) or not focus.alive:
			order_attack(t)
	else:
		_feast(t)


func _on_player_respawned() -> void:
	recall()
	var player := Game.player
	for i in members.size():
		var ang := TAU * float(i) / float(maxi(members.size(), 1))
		members[i].global_position = terrain.snap(player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * 4.0)
		members[i].speed = 0.0
		members[i].reset_physics_interpolation()


func _feast(carcass: DinoAgent) -> void:
	focus = null
	_tokens.clear()
	for m in members:
		if m.alive:
			m.has_token = false
			m.feed_on(carcass)


func _physics_process(delta: float) -> void:
	time += delta
	frenzy = maxf(frenzy - delta, 0.0)
	var player := Game.player
	if player == null:
		return
	if player.horizontal_speed() < PackMember.IDLE_SPEED and player.alive:
		still_time += delta
	else:
		still_time = 0.0
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = SCAN_EVERY
		_scan(player)
	if focus != null:
		if not is_instance_valid(focus):
			recall()
		elif not focus.alive:
			_feast(focus)
		elif focus.global_position.distance_to(player.global_position) > 95.0:
			recall()
	# Replacements trot in once things are quiet.
	if focus == null:
		_calm_time += delta
	var want := int(Game.profile["pack_size"])
	if members.size() < want and _calm_time > 8.0 and player.alive:
		_recruit_in -= delta
		if _recruit_in <= 0.0:
			_recruit_in = 20.0
			var back := -player.heading()
			var p := player.global_position + back * 40.0 + Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
			_spawn(members.size(), p)
			if Game.hud != null:
				Game.hud.toast("A new raptor joins the pack")


## Looks round for prey and for a Tyrannosaurus, for the pack's own awareness (heads
## turning, the pointer, bunching up). Cheap: a few times a second, one pass over the
## wildlife list.
func _scan(player: RaptorPlayer) -> void:
	var prey: DinoAgent = null
	var prey_d := PREY_RANGE
	var big: DinoAgent = null
	var big_d := REX_RANGE
	if Game.wildlife != null:
		var pp := player.global_position
		for a in Game.wildlife.agents:
			if not is_instance_valid(a) or not a.alive or not (a is WildDino):
				continue
			var w := a as WildDino
			var d := w.global_position.distance_to(pp)
			if w.kind == "apex":
				if d < big_d:
					big_d = d
					big = w
			elif w.kind == "prey" and d < prey_d:
				prey_d = d
				prey = w
	if big != null and rex == null:
		# Somebody spots it first and calls the alarm; the rest turn to look.
		var caller := _closest_member(big.global_position)
		if caller != null:
			caller.alarm_call()
	rex = big
	seen_prey = prey
	if seen_prey == null or focus != null:
		pointer = null
	elif pointer == null or not is_instance_valid(pointer) or not pointer.alive:
		pointer = _pick_pointer()


func _closest_member(p: Vector3) -> PackMember:
	var best: PackMember = null
	var best_d := INF
	for m in members:
		if m.alive:
			var d := m.global_position.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = m
	return best


## The boldest raptor (a scout if there is one) gets to point at prey.
func _pick_pointer() -> PackMember:
	var best: PackMember = null
	var best_score := -1.0
	for m in members:
		if not m.alive:
			continue
		var score := m.boldness() + (1.0 if m.role == PackMember.Role.SCOUT else 0.0)
		if score > best_score:
			best_score = score
			best = m
	return best
