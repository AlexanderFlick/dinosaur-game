extends Node
## Scripted smoke test: plays a short hunt with simulated input and prints what happened.
## Given a folder and a real renderer it also saves screenshots along the way.
##
##   godot --headless --path . --fixed-fps 60 -- --autotest
##   godot --path . --fixed-fps 6 -- --autotest=/tmp/shots --quality=1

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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_physics_steps_per_frame = 64
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().process_frame
	var player: RaptorPlayer = Game.player
	# Stage the cast in front of the player so the run always has something to hunt.
	var fwd := player.flat_look()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var wl: Wildlife = Game.wildlife
	for i in 5:
		var p := player.global_position + fwd * (34.0 + i * 3.0) - right * (10.0 + float(i) * 3.0)
		var g := wl.spawn("gallimimus", "prey", p, p, 900)
		if i == 0:
			_prey = g
	var tp := player.global_position + fwd * 64.0 + right * 2.0
	_tri = wl.spawn("triceratops", "charger", tp, tp, 901)
	var rp := player.global_position + fwd * 40.0 - right * 220.0
	_rex = wl.spawn("tyrannosaur", "apex", rp, rp, 902)
	for a in wl.agents:
		a.died.connect(func(_a: DinoAgent, _k: Node3D) -> void: _kills += 1)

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
	if FileAccess.file_exists(Game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.save_path))
	print("AUTOTEST DONE")
	get_tree().quit()
