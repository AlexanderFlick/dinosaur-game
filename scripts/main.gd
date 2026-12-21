extends Node3D
## Entry point. Builds the world, the player, the pack and the wildlife, and switches
## between the menu (world paused) and the hunt.
##
## Command-line options, after a "--" separator:
##   --seed=1337        world seed
##   --quality=0..3     graphics preset for this run
##   --autotest[=dir]   scripted smoke test (see scripts/dev/autotest.gd)
##   --hunter, --raptor play as the hunter or as a raptor this run, whatever the setting

const DEFAULT_SEED := 1337

var world: Node3D
var terrain: Terrain
var atmosphere: Atmosphere
var veg: Vegetation
var fx: Fx
var audio: AudioBank
var player: RaptorPlayer
var pack: PackManager
var wildlife: Wildlife
var hud: Hud
var menu: GameMenu

var _started := false
var _in_menu := false
## Whether this run's player is the hunter (the setting can change in the menu; then
## the hunt is started again).
var _as_hunter := false
var _restarting := false
## --hunter or --raptor was given: this run keeps that, whatever the menu says.
var _mode_forced := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := user_args()
	if args.has("quality"):
		Game.settings["quality"] = clampi(int(args["quality"]), 0, 3)
	var world_seed := int(args.get("seed", DEFAULT_SEED))

	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	terrain = Terrain.new()
	terrain.name = "Terrain"
	world.add_child(terrain)
	terrain.generate(world_seed)
	atmosphere = Atmosphere.new()
	atmosphere.name = "Atmosphere"
	world.add_child(atmosphere)
	atmosphere.build(terrain)
	veg = Vegetation.new()
	veg.name = "Vegetation"
	world.add_child(veg)
	veg.build(terrain, int(Game.settings["quality"]))
	fx = Fx.new()
	fx.name = "Fx"
	world.add_child(fx)
	if Game.SOUND_ENABLED:
		audio = AudioBank.new()
		audio.name = "Audio"
		add_child(audio)
		audio.build()

	Game.terrain = terrain
	Game.veg = veg
	Game.fx = fx
	Game.audio = audio
	# The pack has a voice even while the rest of the game's sound is off.
	var voice := PackVoice.new()
	voice.name = "PackVoice"
	add_child(voice)
	Game.voice = voice

	# Who you are: a raptor, or the hunter (a person with the rifle). The hunter needs
	# the .NET edition of Godot with the game's C# built; without it you are a raptor.
	var want_hunter := (bool(Game.settings.get("hunter", false)) or args.has("hunter")) and not args.has("raptor")
	var hunter_problem := ""
	if want_hunter and not HunterPlayer.available():
		hunter_problem = "The hunter needs the .NET edition of Godot with the game's C# built. Playing as a raptor."
		want_hunter = false
	_mode_forced = args.has("hunter") or args.has("raptor")
	_as_hunter = want_hunter
	player = _make_player(want_hunter)
	if player is HunterPlayer and (player as HunterPlayer).failed != "":
		hunter_problem = "%s Playing as a raptor." % (player as HunterPlayer).failed
		world.remove_child(player)
		player.free()
		_as_hunter = false
		player = _make_player(false)
	player.place(terrain.spawn_point + Vector3.UP * 0.3, _open_view_yaw(terrain.spawn_point))
	Game.player = player
	# A person on foot cannot keep up with animals that suit a raptor: they all slow down.
	Game.animal_pace = HunterPlayer.ANIMAL_PACE if _as_hunter else 1.0

	pack = PackManager.new()
	pack.name = "Pack"
	world.add_child(pack)
	pack.setup(terrain, veg, player)
	Game.pack = pack
	pack.spawn_all()

	wildlife = Wildlife.new()
	wildlife.name = "Wildlife"
	world.add_child(wildlife)
	wildlife.setup(terrain, veg)
	Game.wildlife = wildlife
	wildlife.populate()

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	hud.name = "Hud"
	ui.add_child(hud)
	hud.connect_player(player)
	Game.hud = hud
	menu = GameMenu.new()
	menu.name = "Menu"
	ui.add_child(menu)
	menu.play_pressed.connect(_resume)
	menu.quit_pressed.connect(_quit)
	menu.visible = false
	Game.settings_changed.connect(_on_settings_changed)
	atmosphere.mood_changed.connect(func(mood_name: String) -> void: hud.toast(mood_name))
	if hunter_problem != "":
		push_warning(hunter_problem)
		hud.toast(hunter_problem)

	if args.has("autotest"):
		# The test edits and saves the profile; keep it away from the real save file.
		Game.save_path = "user://autotest_profile.json"
		var tester: Node = load("res://scripts/dev/autotest.gd").new()
		tester.set("main", self)
		tester.set("out_dir", String(args["autotest"]))
		add_child(tester)
		_resume()
		return
	# Let the world draw a couple of frames so the menu opens over a live scene.
	for i in 3:
		await get_tree().process_frame
	_open_menu()


func _make_player(hunter: bool) -> RaptorPlayer:
	var p: RaptorPlayer = HunterPlayer.new() if hunter else RaptorPlayer.new()
	p.name = "Player"
	world.add_child(p)
	p.setup(terrain)
	if p is HunterPlayer:
		(p as HunterPlayer).set_sun(atmosphere.sun)
	return p


static func user_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var parts := s.split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else ""
	return out


## Face the direction with the longest clear run, so the first view is open country.
func _open_view_yaw(from: Vector3) -> float:
	var best_yaw := 0.0
	var best_score := -INF
	for i in 16:
		var yaw := TAU * float(i) / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var score := 0.0
		for step in range(1, 9):
			var p := from + dir * (float(step) * 12.0)
			if terrain.height_at(p.x, p.z) > Terrain.WATER_LEVEL + 0.3:
				score += 1.0 - terrain.forest_at(p.x, p.z) * 0.8
		if score > best_score:
			best_score = score
			best_yaw = yaw
	return best_yaw


func _open_menu() -> void:
	_in_menu = true
	menu.set_playing(_started)
	menu.sync()
	menu.visible = true
	hud.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _resume() -> void:
	_in_menu = false
	_started = true
	menu.visible = false
	hud.visible = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.save_data()


func _quit() -> void:
	Game.save_data()
	get_tree().quit()


func _on_settings_changed() -> void:
	atmosphere.apply_quality(int(Game.settings["quality"]))
	atmosphere.follow_setting()
	# Raptor to hunter or back: a different body, so the hunt starts again.
	var want_hunter := bool(Game.settings.get("hunter", false)) and HunterPlayer.available()
	if want_hunter != _as_hunter and _in_menu and not _restarting and not _mode_forced:
		_restarting = true
		Game.save_data()
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("customize"):
		if _in_menu:
			_resume()
		else:
			_open_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("next_mood") and not _in_menu:
		atmosphere.next_mood()
		# Picking a mood by hand holds it; the settings menu can put the cycle back.
		Game.settings["mood"] = atmosphere.mood_index


func _process(delta: float) -> void:
	if _in_menu or player == null:
		return
	var rush := player.horizontal_speed() / maxf(Game.sprint_speed(), 1.0)
	if not player.is_on_floor():
		rush = maxf(rush, minf(absf(player.velocity.y) / 14.0, 1.0))
	if audio != null:
		audio.set_wind(rush * rush, delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Game.save_data()


func _exit_tree() -> void:
	TreeModels.release()
	DinoModels.release()
