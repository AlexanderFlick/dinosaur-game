class_name PackManager
extends Node3D
## Owns the player's pack: spawning, the shared hunt target, attack turns, the Rally Roar
## frenzy and bringing in replacements for raptors that were killed.
##
## Orders: go (order_attack: take that animal down), flank (order_flank: get round the far
## side of it and wait there), hold (order_hold: stay here) and to me (recall).
## It also keeps what the pack as a whole knows: which raptor leads, whether the player
## has just been hurt and by what, and where his last shot went.

## How often (s) the pack looks round for prey and danger.
const SCAN_EVERY := 0.4
## How far (m) from the player the pack keeps an eye on prey.
const PREY_RANGE := 100.0
## Within this distance (m) of the player a Tyrannosaurus puts the pack on edge.
const REX_RANGE := 90.0
## How long (s) the pack stays closed up round the player after he is hurt.
const GUARD_SECONDS := 7.0
## A flanking pack that is in position waits this long (s) for the player to start the
## fight before it goes in by itself.
const FLANK_WAIT := 25.0
## The wait (s) between two squabbles anywhere in the pack: shortest and longest.
const SQUABBLE_EVERY := [14.0, 30.0]
## The pack's small talk (see _chatter): the wait (s) between two sounds, shortest and
## longest, while it stands about, while it runs with the player, and in a fight.
const CHATTER_IDLE := [4.0, 9.0]
const CHATTER_RUN := [3.5, 8.0]
const CHATTER_HUNT := [1.6, 3.6]
## How often a chirp on the run is answered by another raptor.
const CHATTER_ANSWER := 0.55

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
## The lead animal: the boldest raptor alive. The others give way to it and let it feed first.
var lead: PackMember
## True while the pack holds at hold_at instead of following (the Hold order).
var holding := false
var hold_at := Vector3.ZERO
## True from a Flank order until the pack goes in: the raptors take station round the far
## side of the focus and wait.
var flanking := false
## Seconds left of closing up round a player who has just been hurt, and what hurt him.
var guard := 0.0
var guard_from: Node3D
## Seconds until the next squabble may start.
var squabble_in := 10.0
## Seconds since the player last fired (the first shot after a quiet spell startles).
var quiet := 99.0

var _scan_in := 0.0

var _tokens: Array[PackMember] = []
var _recruit_in := 0.0
var _calm_time := 0.0
var _flank_time := 0.0
var _flank_told := false
var _greeted: DinoAgent
var _chatter_in := 5.0
## The numbers (see PackIdentity) of raptors that have died: never given out again.
var _fallen: Dictionary = {}


func setup(p_terrain: Terrain, p_veg: Vegetation, player: RaptorPlayer) -> void:
	terrain = p_terrain
	veg = p_veg
	player.leaped.connect(_on_player_leaped)
	player.struck.connect(_on_player_struck)
	player.respawned.connect(_on_player_respawned)
	player.attacked.connect(_on_player_attacked)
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
	# Who it is: the lowest number no living or fallen raptor has had.
	var who := 0
	while _fallen.has(who) or _has_ident(who):
		who += 1
	m.ident = who
	m.identity = PackIdentity.make(who)
	m.given_name = String(m.identity["name"])
	m.setup(Species.RAPTOR, Game.pack_look(who), terrain, veg)
	m.init_member(self, i)
	# Its own voice: the smaller the higher, and no two quite alike.
	var vr := RandomNumberGenerator.new()
	vr.seed = 31337 * (who + 1)
	m.voice_pitch = clampf(1.0 + (0.95 - m.size) * 0.9, 0.88, 1.15) * vr.randf_range(0.95, 1.06)
	m.global_position = terrain.snap(pos)
	m.yaw = randf() * TAU
	m.rotation.y = m.yaw
	m.reset_physics_interpolation()
	members.append(m)
	_pick_lead()
	return m


func _has_ident(who: int) -> bool:
	for m in members:
		if m.ident == who:
			return true
	return false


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
		var m2 := members[i]
		var look := Game.pack_look(m2.ident)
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


## Go: the whole pack takes that animal down.
func order_attack(t: DinoAgent) -> void:
	if t == null or not t.alive:
		return
	focus = t
	holding = false
	flanking = false
	_calm_time = 0.0
	for m in members:
		if m.alive:
			m.set_target(t)


## Flank: the pack gets round the far side of that animal (far from the player, so it is
## caught between them and out of his line of fire) and waits there, low, until the fight
## starts: the player strikes it or sends the pack in, it runs, or FLANK_WAIT runs out.
func order_flank(t: DinoAgent) -> void:
	if t == null or not t.alive:
		return
	focus = t
	holding = false
	flanking = true
	_flank_time = 0.0
	_flank_told = false
	_calm_time = 0.0
	for m in members:
		if m.alive:
			m.set_target(t, true)


## Hold: the pack stays round this spot instead of following, until another order.
func order_hold(at: Vector3, facing: Vector3) -> void:
	focus = null
	flanking = false
	holding = true
	hold_at = at
	_tokens.clear()
	for m in members:
		if m.alive:
			m.has_token = false
			m.set_target(null)
			m.hold(at, facing)


## To me: drop whatever it was and follow again.
func recall() -> void:
	focus = null
	holding = false
	flanking = false
	_tokens.clear()
	for m in members:
		if m.alive:
			m.has_token = false
			m.set_target(null)


## The pack answers an order from the player: "go", "flank", "hold" or "come". A go is
## barked; a flank or a hold is taken quietly.
func acknowledge(order: String) -> void:
	var first := lead if (lead != null and lead.alive) else _any_member(null)
	if first == null:
		return
	var second := _any_member(first)
	match order:
		"go":
			first.say("bark", 0.0, 0.12)
			if second != null:
				second.say("snarl", -2.0, 0.4)
		"flank", "hold":
			first.say("chuff", 0.0, 0.15)
			if second != null:
				second.say("chuff", -2.0, 0.45)
		_:
			first.say("chirp", 3.0, 0.15)
			if second != null:
				second.say("chirp", 1.0, 0.5)


func _any_member(but: PackMember) -> PackMember:
	var pool: Array[PackMember] = []
	for m in members:
		if m.alive and m != but:
			pool.append(m)
	return pool[randi() % pool.size()] if not pool.is_empty() else null


## The pack's small talk: who says something next, and what. Silent while the player is
## stalking or the pack is waiting in a flank (a hunt is no time for talk), short chirps
## answered across the pack on the run, soft noises standing about, snarls in a fight.
func _chatter(player: RaptorPlayer) -> void:
	var gap: Array = CHATTER_IDLE
	if player.stalking or flanking or not player.alive:
		pass
	elif focus != null and is_instance_valid(focus) and focus.alive:
		gap = CHATTER_HUNT
		var hunters: Array[PackMember] = []
		for m in members:
			if m.alive and m.mode == PackMember.Mode.HUNT:
				hunters.append(m)
		if not hunters.is_empty():
			hunters[randi() % hunters.size()].say("snarl" if randf() < 0.6 else "bark", -3.0)
	elif still_time <= 0.0:
		gap = CHATTER_RUN
		var caller := _any_member(null)
		if caller != null and caller.mode == PackMember.Mode.FOLLOW:
			caller.say("chirp")
			var other := _any_member(caller)
			if other != null and randf() < CHATTER_ANSWER:
				other.say("chirp", -1.0, randf_range(0.3, 0.7))
	else:
		# Standing about: mostly chirps and clicks, now and then a chuff or a trill.
		# (A raptor that is sitting or lying keeps quiet.)
		var idler := _any_member(null)
		if idler != null and idler.is_free_to_play():
			var roll := randf()
			idler.say("chirp" if roll < 0.6 else ("chuff" if roll < 0.85 else "trill"), -2.0)
	_chatter_in = randf_range(float(gap[0]), float(gap[1]))


## How many raptors are on station for a flank, and how many were sent.
func flank_count() -> Vector2i:
	var ready := 0
	var sent := 0
	for m in members:
		if m.alive and m.target == focus and m.mode == PackMember.Mode.HUNT:
			sent += 1
			if m.flank_ready():
				ready += 1
	return Vector2i(ready, sent)


func rally(seconds: float) -> void:
	frenzy = seconds
	for m in members:
		if m.alive and m.mode == PackMember.Mode.SCATTER:
			m.mode = PackMember.Mode.FOLLOW
		if m.alive and randf() < 0.6:
			m.body.act("call")
			m.say("bark", 0.0, randf_range(0.1, 0.9))


func scatter(from: Vector3, seconds: float) -> void:
	if frenzy > 0.0:
		return
	for m in members:
		m.scatter(from, seconds * randf_range(0.7, 1.2))


## Something attacked the player: unless the pack is already busy, the bolder half turns
## on it and the rest stay to close up round him.
func defend_against(attacker: DinoAgent) -> void:
	if focus != null or attacker == null or not attacker.alive:
		return
	focus = attacker
	holding = false
	flanking = false
	_calm_time = 0.0
	for m in members:
		if not m.alive:
			continue
		if m.boldness() >= 0.5 or m == lead:
			m.set_target(attacker)
		elif m.mode == PackMember.Mode.HOLD:
			# A hold is over once the pack is fighting.
			m.set_target(null)


## The player was hurt: close up round him for a while, and go for whatever did it.
func _on_player_attacked(attacker: Node3D, _amount: float) -> void:
	if guard <= 0.0 and lead != null and lead.alive:
		lead.say("alarm", 0.0, 0.15)
	guard = GUARD_SECONDS
	guard_from = attacker
	for m in members:
		if m.alive:
			m.on_player_hurt()
	if attacker is DinoAgent:
		defend_against(attacker as DinoAgent)


## The player fired: heads turn to where the shot went, and the first shot after a quiet
## spell makes the pack start.
func on_player_fired(at: Vector3) -> void:
	var startle := quiet > 6.0
	quiet = 0.0
	for m in members:
		if m.alive:
			m.on_shot(at, startle)


func on_member_hurt(_m: PackMember, attacker: Node3D) -> void:
	if not (attacker is DinoAgent) or not (attacker as DinoAgent).alive:
		return
	if focus == null or flanking:
		# (A flank is over the moment one of them is hurt: by the animal they are waiting
		# round, or by something else that came up while they waited.)
		order_attack(attacker as DinoAgent)


func on_member_died(m: PackMember) -> void:
	members.erase(m)
	release_token(m)
	for i in members.size():
		members[i].index = i
	_pick_lead()
	_recruit_in = 30.0
	_fallen[m.ident] = true
	if Game.hud != null:
		Game.hud.toast("%s has fallen" % m.given_name)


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
		if focus == null or not is_instance_valid(focus) or not focus.alive or (flanking and t == focus):
			# (Striking the animal the pack is waiting round is the signal to go in.)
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
	holding = false
	flanking = false
	_tokens.clear()
	# One of them comes over to the player first: the one nearest him that is not the lead
	# (the lead has a carcass to claim).
	var player := Game.player
	var greeter: PackMember = null
	var best := 110.0
	var first := carcass != _greeted
	_greeted = carcass
	if first and player != null and player.alive:
		for m in members:
			if m.alive and m != lead:
				var d := m.global_position.distance_to(player.global_position)
				if d < best:
					best = d
					greeter = m
	for m in members:
		if m.alive:
			m.has_token = false
			m.feed_on(carcass)
	if greeter != null:
		greeter.greet(carcass)


## The lead is the boldest raptor alive (the earlier-joined of two equally bold).
func _pick_lead() -> void:
	lead = null
	var best := -1.0
	for m in members:
		if m.alive and m.rank() > best:
			best = m.rank()
			lead = m


func _physics_process(delta: float) -> void:
	time += delta
	frenzy = maxf(frenzy - delta, 0.0)
	guard = maxf(guard - delta, 0.0)
	squabble_in -= delta
	quiet += delta
	var player := Game.player
	if player == null:
		return
	if lead == null or not is_instance_valid(lead) or not lead.alive:
		_pick_lead()
	if flanking:
		_flank_tick(delta)
	_chatter_in -= delta
	if _chatter_in <= 0.0:
		_chatter(player)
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
			var joined := _spawn(members.size(), p)
			if Game.hud != null:
				Game.hud.toast("%s joins the pack" % joined.given_name)


## A flank in progress: say when the pack is in position, and send it in when the animal
## bolts or the wait runs out. (The player striking the animal, or sending the pack with
## Go, is order_attack, which ends the flank by itself.)
func _flank_tick(delta: float) -> void:
	if focus == null or not is_instance_valid(focus) or not focus.alive:
		flanking = false
		return
	_flank_time += delta
	var count := flank_count()
	if not _flank_told and count.y > 0 and count.x * 5 >= count.y * 3:
		_flank_told = true
		if Game.hud != null:
			Game.hud.toast("Pack: in position")
	var small := int(focus.spec["size_class"]) == 0
	if _flank_time > FLANK_WAIT or (small and focus.speed > 6.0 and _flank_time > 1.0):
		order_attack(focus)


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
