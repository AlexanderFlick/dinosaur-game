extends Node
## Scripted smoke test: plays a short hunt with simulated input and prints what happened.
## Given a folder and a real renderer it also saves screenshots along the way.
##
##   godot --headless --path . --fixed-fps 60 -- --autotest
##   godot --path . --fixed-fps 6 -- --autotest=/tmp/shots --quality=1
##
## With --hunter (and the .NET edition of Godot) it plays the hunter instead: walks,
## puts shots just past one Gallimimus (it should leap aside), shoots another, empties a
## magazine into the Triceratops and lets the rifle reload, sends the pack, and puts
## rounds into the Tyrannosaurus's head until it staggers. That run also checks itself and prints
## AUTOTEST FAILED lines for anything that did not happen.
##
## With --pack (as a raptor or as the hunter) it tests the pack's manners instead of the
## hunt: it stands still and stares at the boldest raptor (which should watch back and
## then growl), then sprints for eight seconds and measures how far the raptors swing off
## the player's line. That run checks itself too.

var main: Node
var out_dir := ""

var _t := 0.0
var _step := 0
var _prey: WildDino
var _tri: WildDino
var _rex: WildDino
var _kills := 0
var _max_speed := 0.0
var _max_height := 0.0
var _latched_seen := false
var _plan: Array = []
# The hunter's run.
var _hunter: HunterPlayer
var _aim_at: DinoAgent
var _aim_head := false
## Metres to the side of the target to aim, for a shot that is meant to pass it closely.
var _aim_wide := 0.0
var _spooked: WildDino
var _fire := false
var _fire_new := false
var _aim_in := false
var _reload_seen := false
var _empty_seen := false
var _hurt_seen := false
var _failures: Array = []
# The pack test.
var _pack_test := false
var _stare: PackMember
var _running := false
var _swing: Dictionary = {}
var _near_before := 0.0
var _held_at := Vector3.ZERO
var _tri_health := 0.0
var _flank_best := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame = 64
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().process_frame
	var player: RaptorPlayer = Game.player
	if OS.get_cmdline_user_args().has("--pack"):
		_hunter = player as HunterPlayer
		_pack_plan()
		return
	# Stage the cast in front of the player so the run always has something to hunt.
	var fwd := player.flat_look()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var wl: Wildlife = Game.wildlife
	for i in 5:
		var p := player.global_position + fwd * (34.0 + i * 3.0) - right * (10.0 + float(i) * 3.0)
		var g := wl.spawn("gallimimus", "prey", p, p, 900)
		if i == 0:
			_prey = g
		elif i == 4:
			_spooked = g
	var tp := player.global_position + fwd * 64.0 + right * 2.0
	_tri = wl.spawn("triceratops", "charger", tp, tp, 901)
	var rp := player.global_position + fwd * 40.0 - right * 220.0
	_rex = wl.spawn("tyrannosaur", "apex", rp, rp, 902)
	for a in wl.agents:
		a.died.connect(func(_a: DinoAgent, _k: Node3D) -> void: _kills += 1)
	if player is HunterPlayer:
		_hunter = player
		if OS.get_cmdline_user_args().has("--gunlight"):
			_gunlight_plan()
			return
		_hunter_plan()
		return
	if main.get("_mode_forced") and OS.get_cmdline_user_args().has("--hunter"):
		_failures.append("asked for the hunter, but this run is a raptor (is this the .NET edition, with the C# built?)")

	_plan = [
		[0.5, func() -> void: _shot("01_start")],
		[0.7, func() -> void:
			_press("move_forward", true)
			_press("sprint", true)],
		[1.2, func() -> void: _exercise_systems()],
		[2.6, func() -> void: (main.get("atmosphere") as Atmosphere).set_mood(0, 0.4)],
		[2.8, func() -> void: _shot("02_sprint")],
		[3.2, func() -> void: _press("jump", true)],
		[3.5, func() -> void: _shot("03_leap")],
		[3.7, func() -> void: _press("jump", false)],
		[4.4, func() -> void:
			_press("sprint", false)
			_press("move_forward", false)
			_press("stalk", true)],
		[5.3, func() -> void:
			# Put the triceratops within pouncing range so the latch is always exercised.
			if is_instance_valid(_tri) and _tri.alive:
				var pl: RaptorPlayer = Game.player
				_tri.global_position = Game.terrain.snap(pl.global_position + pl.flat_look() * 9.5)
				_tri.reset_physics_interpolation()],
		[5.4, func() -> void: _shot("04_stalk")],
		[5.6, func() -> void: _press("jump", true)],
		[5.75, func() -> void:
			_press("jump", false)
			_press("stalk", false)],
		[5.95, func() -> void: _shot("05_pounce")],
		[6.6, func() -> void: _press("bite", true)],
		[7.4, func() -> void: _shot("06_latched")],
		[9.0, func() -> void: _press("jump", true)],
		[9.2, func() -> void:
			_press("jump", false)
			_press("move_forward", true)
			_press("sprint", true)],
		[11.5, func() -> void: _shot("07_triceratops")],
		[13.5, func() -> void:
			_press("claw", true)
			_shot("08_pack_attack")],
		[14.0, func() -> void:
			# Bring the tyrannosaur into the fight.
			if is_instance_valid(_rex):
				var pl: RaptorPlayer = Game.player
				_rex.global_position = Game.terrain.snap(pl.global_position + pl.flat_look() * 46.0)
				_rex.reset_physics_interpolation()],
		[17.0, func() -> void: _shot("09_rex")],
		[19.5, func() -> void: _shot("10_rex_close")],
		[21.0, func() -> void:
			for a in ["move_forward", "sprint", "bite", "claw", "jump", "stalk"]:
				Input.action_release(a)
			if out_dir != "" and DisplayServer.get_name() != "headless":
				main.call("_open_menu")
				_menu_shot()
			else:
				_finish()],
	]


## The hunter's run: every part of carrying and firing the rifle in this world.
func _hunter_plan() -> void:
	_hunter.hurt.connect(func(_amount: float) -> void: _hurt_seen = true)
	_hunter.gun.SetSteady(true)
	_plan = [
		[0.5, func() -> void:
			print("AUTOTEST hunter: ", _hunter.gun.Report())
			_shot("h01_start")],
		[0.7, func() -> void:
			_press("move_forward", true)
			_press("sprint", true)],
		[1.6, func() -> void:
			_press("sprint", false)
			_press("jump", true)],
		[1.8, func() -> void:
			_press("jump", false)
			_press("move_forward", false)
			# Three rounds just past a Gallimimus: close calls. It should leap aside.
			_aim_at = _spooked
			_aim_wide = _spooked.radius + 0.5
			_start_fire(false)],
		[2.1, func() -> void:
			_fire = false
			_aim_wide = 0.0],
		[2.5, func() -> void:
			var seen: Dictionary = _hunter.gun.Report()
			if int(seen["near_misses"]) < 1:
				_failures.append("shots passing a Gallimimus were not near misses")
			if int(seen["scatters"]) + int(seen["flinches"]) + int(seen["flees"]) < 1:
				_failures.append("no animal reacted to shots passing it (%d near misses, %d close calls)" % [int(seen["near_misses"]), int(seen["close_calls"])])
			# Another Gallimimus, from the hip, to kill.
			_aim_at = _prey
			_start_fire(false)],
		[2.9, func() -> void: _shot("h02_firing")],
		[3.9, func() -> void:
			_fire = false
			if is_instance_valid(_prey) and _prey.alive:
				_failures.append("the Gallimimus survived %d shots (%d hits)" % [int(_hunter.gun.Report()["shots"]), int(_hunter.gun.Report()["hits"])])
			# The menu and back, and the pack sent by hand.
			main.call("_open_menu")
			main.call("_resume")
			_press("stalk", true)
			_aim_at = _tri
			_aim_in = true],
		[4.3, func() -> void:
			_press("pack_attack", true)
			_shot("h03_aimed")],
		[4.4, func() -> void:
			_press("pack_attack", false)
			if Game.pack.focus != _tri:
				_failures.append("F did not send the pack at the Triceratops")
			# The rest of the magazine into the Triceratops, aimed in, until the rifle reloads itself.
			_start_fire(true)],
		[8.9, func() -> void:
			_fire = false
			_press("stalk", false)
			if not _empty_seen:
				_failures.append("the magazine never ran dry")
			if not _reload_seen:
				_failures.append("the rifle never reloaded")
			_shot("h04_reloaded")],
		[9.2, func() -> void:
			# The Tyrannosaurus, close enough to come for the hunter.
			if is_instance_valid(_rex):
				_rex.global_position = Game.terrain.snap(_hunter.global_position + _hunter.flat_look() * 30.0)
				_rex.reset_physics_interpolation()
			_aim_at = _rex
			_aim_head = true
			_start_fire(true)],
		[10.6, func() -> void:
			# A blow from the side, so being hurt is exercised whatever the Tyrannosaurus decides to do.
			var from := Node3D.new()
			add_child(from)
			from.global_position = _hunter.global_position + Basis(Vector3.UP, _hunter.look_yaw).x * 3.0
			_hunter.take_damage(14.0, from)
			from.queue_free()
			if not _hurt_seen:
				_failures.append("a blow did not hurt the hunter")],
		[11.0, func() -> void: _shot("h05_rex")],
		[15.0, func() -> void: _shot("h06_rex_close")],
		[18.0, func() -> void:
			_fire = false
			for a in ["move_forward", "sprint", "jump", "stalk", "pack_attack"]:
				Input.action_release(a)
			_finish()],
	]


## --hunter --gunlight, with a folder for the pictures: the rifle in the hunter's hands
## under each mood in turn, to see that its light is the scene's. Nothing is tested.
func _gunlight_plan() -> void:
	var atm := main.get("atmosphere") as Atmosphere
	_plan = []
	for i in Atmosphere.MOODS.size():
		_plan.append([0.5 + i * 1.5, func() -> void: atm.set_mood(i, 0.0)])
		_plan.append([0.5 + i * 1.5 + 1.35, func() -> void: _shot("gun_mood_%d" % i)])
	_plan.append([0.6 + Atmosphere.MOODS.size() * 1.5, func() -> void: get_tree().quit()])


## The pack's manners: what it does about the player standing, staring and running.
func _pack_plan() -> void:
	_pack_test = true
	PackMember.watch_count = 0
	PackMember.growl_count = 0
	PackMember.glance_count = 0
	PackMember.squabble_count = 0
	PackMember.yield_count = 0
	PackMember.greet_count = 0
	PackMember.snap_count = 0
	PackVoice.said = {}
	for m: PackMember in Game.pack.members:
		m.died.connect(func(a: DinoAgent, killer: Node3D) -> void:
			print("AUTOTEST pack: %s died at %.1f s, killed by %s" % [a.name, _t, (String(killer.name) if killer != null else "nothing")]))
	# This test is about the pack, in a world that is otherwise left alone: the animals
	# that pick fights (a Tyrannosaurus walking in broke off the flank one run in ten)
	# are taken out, and the test brings its own Triceratops.
	for a: DinoAgent in Game.wildlife.agents.duplicate():
		if a is WildDino and (a as WildDino).kind != "prey":
			a.removed.emit(a)
			a.queue_free()
	var names: Array[String] = []
	for m: PackMember in Game.pack.members:
		names.append("%s (%s%s)" % [m.given_name, m.role_word(), (": " + String(m.identity["words"])) if String(m.identity["words"]) != "" else ""])
	print("AUTOTEST pack: ", ", ".join(names))
	_plan = [
		[3.0, func() -> void:
			# Stare at the boldest raptor in reach. It should watch back, then growl.
			var best := -1.0
			for m: PackMember in Game.pack.members:
				if m.alive and m.global_position.distance_to(Game.player.global_position) < PackMember.STARE_REACH - 3.0 and m.boldness() > best:
					best = m.boldness()
					_stare = m
			if _stare == null:
				_failures.append("no raptor stayed near the standing player")
			# (A squabble is due every so often; for the test, one is due now.)
			Game.pack.squabble_in = 0.0],
		[9.0, func() -> void:
			# Whether two raptors fall out in these ten seconds is a roll of the dice
			# (about nine runs in ten). If they have not, start one, so that the
			# squabble itself is always run.
			if PackMember.squabble_count == 0:
				var pair: Array[PackMember] = []
				for m: PackMember in Game.pack.members:
					if m.alive and m != _stare and pair.size() < 2:
						pair.append(m)
				if pair.size() == 2:
					print("AUTOTEST pack: no squabble yet, starting one between %s and %s" % [pair[0].given_name, pair[1].given_name])
					pair[0].start_squabble(pair[1])],
		[13.0, func() -> void:
			print("AUTOTEST pack standing: watched=%d growled=%d" % [PackMember.watch_count, PackMember.growl_count])
			if PackMember.watch_count < 1:
				_failures.append("no raptor turned to watch the player")
			if PackMember.growl_count < 1:
				_failures.append("no raptor growled at the player, though one was stared at for ten seconds")
			_stare = null
			_running = true
			_press("move_forward", true)
			_press("sprint", true)],
		[21.0, func() -> void:
			_running = false
			for a in ["move_forward", "sprint"]:
				Input.action_release(a)
			# Each raptor's swing is what it reaches in nine samples out of ten: its single
			# widest moment is usually a swerve round a tree, which says nothing of veering.
			var widest := 0.0
			var total := 0.0
			for key: int in _swing.keys():
				var seen: Array = _swing[key]
				seen.sort()
				var reach := float(seen[int(float(seen.size() - 1) * 0.9)])
				widest = maxf(widest, reach)
				total += reach
			var mean := total / maxf(float(_swing.size()), 1.0)
			print("AUTOTEST pack running: raptors=%d swing=%.1f deg each side on average (widest %.1f), glances=%d" % [
				_swing.size(), rad_to_deg(mean), rad_to_deg(widest), PackMember.glance_count])
			if rad_to_deg(mean) < 5.0:
				_failures.append("the raptors ran almost straight (%.1f degrees of swing)" % rad_to_deg(mean))
			if PackMember.glance_count < 1:
				_failures.append("no running raptor glanced at the player")],
		[24.0, func() -> void:
			# Standing again. Hurt the player: the pack should close up round him.
			_near_before = _pack_spread()
			Game.player.take_damage(5.0, null)],
		[28.5, func() -> void:
			var near := _pack_spread()
			print("AUTOTEST pack guarding: %.1f m from the player on average before he was hurt, %.1f m after" % [_near_before, near])
			if near > _near_before - 0.5:
				_failures.append("the pack did not close up round the hurt player (%.1f m, then %.1f m)" % [_near_before, near])
			# Hold, and walk away from them.
			var pl: RaptorPlayer = Game.player
			_held_at = pl.global_position
			Game.pack.order_hold(pl.global_position, pl.heading())
			Game.pack.acknowledge("hold")
			_press("move_forward", true)],
		[34.0, func() -> void:
			_press("move_forward", false)
			var pl: RaptorPlayer = Game.player
			var stayed := 0
			var alive := 0
			for m: PackMember in Game.pack.members:
				if m.alive:
					alive += 1
					if m.mode == PackMember.Mode.HOLD and m.global_position.distance_to(_held_at) < 14.0:
						stayed += 1
			var walked := pl.global_position.distance_to(_held_at)
			print("AUTOTEST pack holding: %d of %d stayed while the player walked %.0f m off" % [stayed, alive, walked])
			if stayed < alive or walked < 15.0:
				_failures.append("told to hold, %d of %d raptors stayed (the player walked %.0f m)" % [stayed, alive, walked])
			# A Triceratops out in front: flank it.
			var at := pl.global_position + pl.flat_look() * 46.0
			_tri = Game.wildlife.spawn("triceratops", "charger", at, at, 901)
			_tri_health = _tri.health
			Game.pack.order_flank(_tri)],
		[49.0, func() -> void:
			var pl: RaptorPlayer = Game.player
			var count: Vector2i = Game.pack.flank_count()
			# How many are on the far side of it from the player.
			var beyond := 0
			var out := (_tri.global_position - pl.global_position).normalized()
			for m: PackMember in Game.pack.members:
				if m.alive and (m.global_position - _tri.global_position).dot(out) > 0.0:
					beyond += 1
			print("AUTOTEST pack flanking: %d of %d on station, %d beyond the animal, still waiting=%s, its health %.0f of %.0f" % [
				count.x, count.y, beyond, str(Game.pack.flanking), _tri.health, _tri_health])
			if Game.pack.flanking and _flank_best * 5 < count.y * 3:
				_failures.append("told to flank, at most %d of %d raptors were on station at once" % [_flank_best, count.y])
			if beyond * 2 < Game.pack.alive_count():
				_failures.append("told to flank, only %d raptors got round the far side" % beyond)
			# Go.
			Game.pack.order_attack(_tri)],
		[50.0, func() -> void:
			if Game.pack.flanking or Game.pack.flank_count().x > 0:
				_failures.append("sent in, the pack went on waiting")
			if is_instance_valid(_tri) and _tri.alive:
				_tri.take_damage(1000000.0, Game.player, "bite")],
		[60.0, func() -> void:
			print("AUTOTEST pack politics: lead=%s squabbles=%d greetings=%d" % [
				(String(Game.pack.lead.name) if Game.pack.lead != null else "none"), PackMember.squabble_count, PackMember.greet_count])
			if Game.pack.lead == null:
				_failures.append("the pack has no lead animal")
			if PackMember.squabble_count < 1 or PackMember.yield_count < 1:
				_failures.append("no two raptors squabbled (%d started, %d gave way)" % [PackMember.squabble_count, PackMember.yield_count])
			if PackMember.greet_count < 1:
				_failures.append("no raptor came over to the player after the kill")
			# The pack's voice: every file found, and each of these said at least once.
			var said: Dictionary = PackVoice.said
			print("AUTOTEST pack voice: ", said)
			if Game.voice == null or not Game.voice.missing.is_empty():
				_failures.append("the pack's voice is missing files: %s" % (str(Game.voice.missing) if Game.voice != null else "all of it"))
			for kind: String in ["growl", "snarl", "snap", "chirp", "trill", "alarm", "chuff"]:
				if int(said.get(kind, 0)) < 1:
					_failures.append("no raptor made a %s" % kind)
			_finish()],
	]


## How far (m) the living pack is from the player, on average.
func _pack_spread() -> float:
	var total := 0.0
	var n := 0
	for m: PackMember in Game.pack.members:
		if m.alive:
			total += m.global_position.distance_to(Game.player.global_position)
			n += 1
	return total / maxf(float(n), 1.0)


## One tick of the pack test: hold the stare, and while running measure each raptor's
## line against the player's.
func _pack_tick() -> void:
	var player: RaptorPlayer = Game.player
	if Game.pack.flanking:
		_flank_best = maxi(_flank_best, Game.pack.flank_count().x)
	if _stare != null and is_instance_valid(_stare) and _stare.alive:
		var to := _stare.centre() - player.camera.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		if _hunter != null:
			_hunter.aim_at(yaw, pitch)
		else:
			player.look_yaw = yaw
			player.look_pitch = pitch
	# (Only at a real run: when the player is slowed by a bank or a thicket the raptors
	# overshoot and turn back, which is not what is being measured.)
	var fast := 7.0 if _hunter != null else 11.0
	if _running and player.horizontal_speed() > fast and _t > 15.0:
		var head := player.heading()
		for m: PackMember in Game.pack.members:
			var v := Vector3(m.vel.x, 0.0, m.vel.z)
			if not m.alive or m.mode != PackMember.Mode.FOLLOW or v.length() < fast * 0.7:
				continue
			var off := absf(head.signed_angle_to(v.normalized(), Vector3.UP))
			var key := m.get_instance_id()
			if not _swing.has(key):
				_swing[key] = []
			(_swing[key] as Array).append(off)


func _start_fire(aim: bool) -> void:
	_fire = true
	_fire_new = true
	_aim_in = aim


## Poke the parts a scripted run would not reach on its own: a kill, feeding, the roar,
## pack orders, every customization path, and a save/load round trip.
func _exercise_systems() -> void:
	var player: RaptorPlayer = Game.player
	var before := Game.profile.duplicate(true)
	if is_instance_valid(_prey):
		player.call("_deal", _prey, 9999.0, "bite")
		player.health = 20.0
		player.call("_feed", _prey)
		print("AUTOTEST fed: health now %.0f, carcass meat %.0f" % [player.health, _prey.meat])
		_prey.meat = 0.0
	player.call("_roar")
	var seen: DinoAgent = Game.wildlife.pick_target(player.camera.global_position, player.look_dir(), 90.0, 0.5, false)
	print("AUTOTEST sighted: ", String(seen.spec["name"]) if seen != null else "nothing")
	Game.pack.recall()
	Game.set_profile_value("feathers", 3)
	Game.set_profile_value("size", 1.12)
	Game.set_profile_value("pack_size", 9)
	Game.set_profile_value("pattern", 3)
	Game.set_profile_value("base_color", Color(0.2, 0.3, 0.35))
	Game.randomize_look()
	Game.bump_stat("hide", -1)
	Game.bump_stat("legs", 1)
	Game.toggle_ability("ambush")
	Game.toggle_ability("air_twist")
	main.call("_open_menu")
	main.call("_resume")
	# Every mood applied at once, then a blend into the storm with a lightning strike.
	var atm: Atmosphere = main.get("atmosphere")
	for i in Atmosphere.MOODS.size():
		atm.set_mood(i, 0.0)
	atm.next_mood(0.0)
	atm.set_mood(4, 0.5)
	atm.set("_strike_in", 0.7)
	Game.settings["mood"] = 2
	atm.follow_setting()
	Game.settings["mood"] = -1
	print("AUTOTEST moods: %d, blending to %s, sound %s" % [
		Atmosphere.mood_names().size(), atm.current_name(), "on" if Game.audio != null else "off"])
	Game.save_data()
	Game.load_data()
	print("AUTOTEST profile round trip: pack=%d members=%d legs=%d abilities=%s" % [
		int(Game.profile["pack_size"]), Game.pack.members.size(), int(Game.profile["legs"]), str(Game.profile["abilities"])])
	# Put things back so the rest of the run is comparable from one run to the next.
	Game.profile = before
	Game.profile_changed.emit()
	Game.settings_changed.emit()


func _press(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _face(target: Vector3, pitch: float = 0.0) -> void:
	var player: RaptorPlayer = Game.player
	var to := target - player.global_position
	player.look_yaw = atan2(-to.x, -to.z)
	player.look_pitch = pitch


func _shot(shot_name: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


func _menu_shot() -> void:
	for i in 3:
		await get_tree().process_frame
	await _shot("11_menu")
	_finish()


## The hunter's aim and trigger, every drawn frame (the rifle fires on drawn frames).
func _process(_delta: float) -> void:
	if _hunter == null or _pack_test or _plan.is_empty() or not _hunter.alive:
		return
	if _aim_at != null and is_instance_valid(_aim_at) and _aim_at.alive:
		var at := _aim_at.centre()
		if _aim_head and _aim_at.body.skeleton != null and _aim_at.body.bone.has("head"):
			at = _aim_at.body.skeleton.global_transform * _aim_at.body.skeleton.get_bone_global_pose(int(_aim_at.body.bone["head"])).origin
		var to := at - _hunter.camera.global_position
		if _aim_wide > 0.0:
			to += Vector3(-to.z, 0.0, to.x).normalized() * _aim_wide
		_hunter.aim_at(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif _fire:
		_fire = false
	_hunter.gun.ScriptInput(_fire, _fire and _fire_new, false, _aim_in)
	_fire_new = false
	var report: Dictionary = _hunter.gun.Report()
	if String(report["phase"]) == "Reloading":
		_reload_seen = true
	if int(report["rounds"]) == 0:
		_empty_seen = true


func _physics_process(delta: float) -> void:
	var player: RaptorPlayer = Game.player
	if player == null or _plan.is_empty():
		return
	_t += delta
	_max_speed = maxf(_max_speed, player.horizontal_speed())
	_max_height = maxf(_max_height, player.global_position.y - Game.terrain.height_at(player.global_position.x, player.global_position.z))
	if player.latched_to != null:
		_latched_seen = true
	if int(_t / 2.0) != int((_t - delta) / 2.0):
		var tri_d := player.global_position.distance_to(_tri.global_position) if is_instance_valid(_tri) else -1.0
		var rex_d := player.global_position.distance_to(_rex.global_position) if is_instance_valid(_rex) else -1.0
		print("t=%4.1f spd=%5.1f hp=%3.0f pack=%d focus=%s tri(d=%.0f hp=%.0f st=%s) rex(d=%.0f hp=%.0f st=%s) latched=%s" % [
			_t, player.horizontal_speed(), player.health, Game.pack.alive_count(),
			(String(Game.pack.focus.spec["id"]) if (Game.pack.focus != null and is_instance_valid(Game.pack.focus)) else "-"),
			tri_d, (_tri.health if is_instance_valid(_tri) else 0.0), (str(_tri.state) if is_instance_valid(_tri) else "-"),
			rex_d, (_rex.health if is_instance_valid(_rex) else 0.0), (str(_rex.state) if is_instance_valid(_rex) else "-"),
			str(player.latched_to != null)])
	while _step < _plan.size() and _t >= float(_plan[_step][0]):
		(_plan[_step][1] as Callable).call()
		_step += 1
	if _pack_test:
		_pack_tick()
		return
	if _hunter != null:
		return
	# Steering for each phase of the run.
	if _t >= 4.4 and _t < 9.0 and is_instance_valid(_tri) and _tri.alive and player.latched_to == null:
		var d := player.global_position.distance_to(_tri.global_position)
		_face(_tri.centre(), clampf(0.2 + d * 0.012, 0.2, 0.5))
	elif _t >= 9.0 and _t < 14.0 and is_instance_valid(_tri) and _tri.alive:
		# Work round to the flank, away from the horns.
		var behind := _tri.global_position - _tri.forward() * 4.0
		_face(behind if player.global_position.distance_to(behind) > 2.5 else _tri.centre())
	elif _t >= 14.0 and is_instance_valid(_rex) and _rex.alive:
		var d2 := player.global_position.distance_to(_rex.global_position)
		var flank := _rex.global_position - _rex.forward() * 5.0
		_face(_rex.centre() if (d2 > 14.0 or player.global_position.distance_to(flank) < 3.0) else flank, 0.25 if d2 < 16.0 else 0.05)


func _finish() -> void:
	var player: RaptorPlayer = Game.player
	print("AUTOTEST max_speed=%.1f max_height=%.1f health=%.0f/%.0f pack=%d/%d kills=%d latched=%s wildlife=%d" % [
		_max_speed, _max_height, player.health, player.max_health,
		Game.pack.alive_count(), int(Game.profile["pack_size"]), _kills, str(_latched_seen), Game.wildlife.agents.size()])
	print("AUTOTEST tri=%s rex=%s" % [
		("%.0f" % _tri.health) if is_instance_valid(_tri) else "gone",
		("%.0f" % _rex.health) if is_instance_valid(_rex) else "gone"])
	print("AUTOTEST hops=%d lowest_clearance=%s" % [DinoAgent.hop_count,
		("%.2f m" % DinoAgent.hop_worst_clear) if DinoAgent.hop_worst_clear < INF else "none"])
	if _hunter != null and not _pack_test:
		var report: Dictionary = _hunter.gun.Report()
		print("AUTOTEST hunter: shots=%d hits=%d kills=%d rounds=%d %s, emptied=%s reloaded=%s hurt=%s arms=%s" % [
			int(report["shots"]), int(report["hits"]), int(report["kills"]), int(report["rounds"]), String(report["phase"]),
			str(_empty_seen), str(_reload_seen), str(_hurt_seen), str(report["arms"])])
		print("AUTOTEST reactions: animals=%d near_misses=%d close_calls=%d flinches=%d scatters=%d flees=%d staggers=%d interrupts=%d pace=%.2f" % [
			int(report["animals"]), int(report["near_misses"]), int(report["close_calls"]), int(report["flinches"]),
			int(report["scatters"]), int(report["flees"]), int(report["staggers"]), int(report["interrupts"]), Game.animal_pace])
		if int(report["animals"]) < 10:
			_failures.append("only %d animals were given a nerve" % int(report["animals"]))
		if int(report["staggers"]) < 1:
			_failures.append("rounds into the Tyrannosaurus's head never staggered it")
		if PackMember.snap_count < 1 and Game.pack != null:
			# Whether any raptor was free to look when a round went off is chance: about
			# one run in six, the first round hits the Gallimimus it was meant to pass and
			# the pack is hunting from then on. So call them in and let one more off.
			Game.pack.recall()
			var muzzle := _hunter.camera.global_position
			_hunter.gun_fired(muzzle, muzzle + _hunter.flat_look() * 30.0)
		print("AUTOTEST pack and the rifle: heads turned to a shot %d times" % PackMember.snap_count)
		if PackMember.snap_count < 1:
			_failures.append("no raptor looked where a shot went")
		if int(report["shots"]) < 30:
			_failures.append("only %d shots were fired" % int(report["shots"]))
		if int(report["hits"]) < 10:
			_failures.append("only %d shots hit an animal" % int(report["hits"]))
		if int(report["kills"]) < 1:
			_failures.append("the rifle killed nothing")
		if not bool(report["arms"]):
			_failures.append("the rifle has no arms (gun/models/third_party did not load)")
	for f: String in _failures:
		print("AUTOTEST FAILED: ", f)
	if FileAccess.file_exists(Game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	print("AUTOTEST DONE")
	get_tree().quit(1 if not _failures.is_empty() else 0)
