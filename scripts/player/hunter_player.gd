class_name HunterPlayer
extends RaptorPlayer
## The hunter: a person on foot with a rifle, leading the raptor pack.
##
## The rifle is the one from the FPS Study lab, brought over as it is (the C# under
## gun/; see gun/README.md). It owns the view and the aim: its eye is the camera, the
## mouse turns its aim, and it fires, reloads and draws itself. This script is the body
## that carries it. It walks, sprints, crouches and jumps on the game's ground with the
## lab's numbers (gun/data/player.json), keeps the health, and answers the gun's
## questions about this world: what a shot's ray meets, and what happens to it.
##
## It extends RaptorPlayer so that the pack, the wildlife and the HUD, which all know the
## player as one, work without changes. Everything raptor (the pounce, the bite, the
## snout in view) is replaced here.

const GUN_SCRIPT := "res://gun/src/Boot/Main.cs"
## Where `dotnet build` leaves the game's C# (RaptorPack.csproj).
const GUN_BUILT := "res://.godot/mono/temp/bin/Debug/RaptorPack.dll"
## Deep enough to swim (metres of water over the feet).
const SWIM_AT := 1.3
## How hard a prey animal is thrown along a bullet's path (m/s per point of damage).
const SHOT_SHOVE := 0.03
## How fast every animal moves while you are the hunter, as a share of its species' speeds
## (scripts/dino/species.gd). Those speeds suit a raptor that sprints at 16 m/s. The
## hunter walks at 5.6 and sprints at 8.6, so at 0.7 the pack runs at 11 (still faster
## than you, and its run animation plays at about twice its natural speed instead of
## three times), a Triceratops charges at 8 and a Tyrannosaurus runs at 7.4: you can just
## outrun both at a sprint, and neither while you are shooting.
const ANIMAL_PACE := 0.7

## The rifle's host (gun/src/Boot/Main.cs).
var gun: Node
## Why the hunter could not be set up, or "" when all is well. Main falls back to the
## raptor when this is set.
var failed := ""
## Shots fired, for the scripted test.
var shots := 0

var _slump := 0.0
var _crouching := false
var _sprinting := false
var _splashes: Array = []
var _census := 0.0
## The scripted test walks the body with this instead of the keys.
var script_move := Vector2.ZERO
## -1 not looked at yet, 0 no, 1 yes (see available()).
static var _available := -1


## True when this copy of Godot can run the rifle: the .NET edition, with the game's C#
## built (the desktop launcher builds it; see README "The hunter").
static func available() -> bool:
	if _available < 0:
		_available = 0
		# Asking Godot for a C# script whose code is not built makes it log errors, so
		# look for the built code first (tools/play.ps1 and `dotnet build` put it there).
		if ClassDB.class_exists("CSharpScript") and FileAccess.file_exists(GUN_BUILT) and ResourceLoader.exists(GUN_SCRIPT):
			var script := load(GUN_SCRIPT) as Script
			if script != null and script.can_instantiate():
				_available = 1
	return _available == 1


func setup(p_terrain: Terrain) -> void:
	terrain = p_terrain
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	floor_stop_on_slope = true
	safe_margin = 0.02
	_scale = 1.0

	var script := load(GUN_SCRIPT) as Script
	if script == null or not script.can_instantiate():
		failed = "The rifle's code is not built."
		return
	gun = script.new()
	gun.name = "Gun"
	gun.Setup(self, Terrain.WATER_LEVEL)
	add_child(gun)
	if String(gun.Problem()) != "":
		failed = String(gun.Problem())
		gun.queue_free()
		gun = null
		return

	var n: Dictionary = gun.Numbers()
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(n["radius"])
	capsule.height = float(n["height"])
	var cs := CollisionShape3D.new()
	cs.shape = capsule
	cs.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	add_child(cs)
	camera = gun.Camera()
	# Nothing here sprints like a raptor: the grass parts as it does for a walker.
	RenderingServer.global_shader_parameter_set("rush", 0.0)

	apply_profile()
	Game.profile_changed.connect(apply_profile)
	Game.settings_changed.connect(_apply_settings)
	_apply_settings()


## The world's light, for the gun, which is drawn apart from the world: its sun, and
## the rest of its air (the sky, the ambient light, the exposure and the colour grade,
## which the gun reads from the world's environment every frame), so the rifle sits in
## the same light as everything round it whatever the mood.
func set_air(atmosphere: Atmosphere) -> void:
	if gun != null:
		gun.SetSun(atmosphere.sun)
		gun.SetAir(atmosphere.env)


func apply_profile() -> void:
	if gun == null:
		return
	var old_max := max_health
	max_health = float(gun.Numbers()["health"])
	health = clampf(health + (max_health - old_max), 1.0, max_health) if alive else health


func _apply_settings() -> void:
	if gun == null:
		return
	gun.SetLook(float(Game.settings["mouse_sensitivity"]), bool(Game.settings["invert_y"]))
	# The game's own sounds are switched off, so nothing else sets the volume.
	var v := clampf(float(Game.settings["volume"]), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))


func place(pos: Vector3, yaw: float) -> void:
	super(pos, yaw)
	if gun != null:
		gun.SetAim(yaw, 0.0)


## Points the aim (the scripted test; the mouse does this in play).
func aim_at(yaw: float, pitch: float) -> void:
	look_yaw = yaw
	look_pitch = pitch
	gun.SetAim(yaw, pitch)


## True while the rifle is being aimed down its sight. (The pack does not care to have
## it pointed at them.)
func aiming() -> bool:
	return gun != null and alive and bool(gun.WantsAim())


func chest() -> Vector3:
	return global_position + Vector3.UP * (0.6 if _crouching else 1.2)


func add_trauma(amount: float) -> void:
	if gun != null:
		gun.Shake(amount)


# --------------------------------------------------------------------------- input

func _unhandled_input(_event: InputEvent) -> void:
	pass  # the gun turns its own aim with the mouse (gun/src/Players/Pawn.cs)


func _gamepad_look(delta: float) -> void:
	if input_locked:
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length_squared() < 0.0001:
		return
	var sens := rad_to_deg(2.6) * float(Game.settings["mouse_sensitivity"])
	var down := look.y * sens * 0.7 * delta
	if bool(Game.settings["invert_y"]):
		down = -down
	gun.TurnDegrees(look.x * sens * delta, down)


# --------------------------------------------------------------------------- body

func _physics_process(delta: float) -> void:
	if gun == null:
		return
	super(delta)
	_census -= delta
	if _census <= 0.0:
		_census = 0.5
		_meet_animals()
	var walk := float(gun.Numbers()["walk"])
	gun.SetBody(_crouching and alive, _sprinting and alive, is_on_floor() or _swim, horizontal_speed() / maxf(walk, 0.1), velocity)


## Tells the gun of every wild animal it has not met, so that each reacts to being shot at
## as its species' block in gun/data/animals.json says (the lab's nerve and reactions:
## gun/src/Enemies/Animals.cs decides, WildDino.react_set carries it out). Animals come
## and go all hunt long, so this looks again twice a second.
func _meet_animals() -> void:
	if Game.wildlife == null:
		return
	for a in Game.wildlife.agents:
		if not is_instance_valid(a) or not a.alive or a.has_meta("gun_met") or not (a is WildDino):
			continue
		a.set_meta("gun_met", true)
		gun.AnimalAdd(a, String(a.spec["id"]), String(a.spec["name"]))
		a.died.connect(_on_animal_died)
		a.removed.connect(_on_animal_removed)


func _on_animal_died(agent: DinoAgent, _killer: Node3D) -> void:
	if gun != null:
		gun.AnimalDied(agent)


func _on_animal_removed(agent: DinoAgent) -> void:
	if gun != null:
		gun.AnimalRemove(agent)


## Walking, sprinting, crouching and jumping as the lab's player does (its numbers are
## gun/data/player.json), on this game's ground: slower in water and swimming where it
## is deep, kept inside the map and out of large animals.
func _move(delta: float) -> void:
	var n: Dictionary = gun.Numbers()
	var input := script_move
	if not input_locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var depth := Terrain.WATER_LEVEL - global_position.y
	in_water = depth > 0.12
	_swim = depth > SWIM_AT - 0.02
	var on_floor := is_on_floor()
	var grounded := on_floor or _swim
	_crouching = not input_locked and Input.is_action_pressed("stalk") and not _swim
	# Crouched is this game's stalking: prey notices you later and the pack creeps too.
	stalking = _crouching and on_floor
	coil = 0.0
	_sprinting = not input_locked and Input.is_action_pressed("sprint") and input.y < -0.3 and not _crouching \
			and not bool(gun.WantsAim()) and not bool(gun.TriggerHeld())

	var speed := float(n["crouch"]) if _crouching else (float(n["sprint"]) if _sprinting else float(n["walk"]))
	speed *= float(gun.MoveScale()) * lerpf(1.0, 0.5, clampf(depth / 0.9, 0.0, 1.0)) * _speed_buff
	var wish := Basis(Vector3.UP, look_yaw) * Vector3(input.x, 0.0, input.y)
	if wish.length_squared() > 1.0:
		wish = wish.normalized()

	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if grounded:
		flat = flat.move_toward(wish * speed, float(n["ground_decel"] if wish == Vector3.ZERO else n["ground_accel"]) * delta)
		if on_floor and not input_locked and Input.is_action_just_pressed("jump"):
			velocity.y = float(n["jump"])
	elif wish != Vector3.ZERO:
		flat = flat.move_toward(wish * speed, float(n["air_accel"]) * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if _swim:
		var surface := Terrain.WATER_LEVEL - SWIM_AT
		velocity.y = clampf((surface - global_position.y) * 8.0, -3.0, 5.0)
	elif not on_floor:
		velocity.y -= float(n["gravity"]) * delta
	var fall := maxf(0.0, -velocity.y)

	move_and_slide()
	_keep_in_bounds(delta)
	if Game.wildlife != null:
		Game.wildlife.push_out(self)

	var now_on_floor := is_on_floor()
	if now_on_floor and not _was_on_floor:
		gun.Land(fall)
		if fall > 4.0 and Game.fx != null:
			Game.fx.dust(global_position, clampf(fall * 0.1, 0.4, 1.5))
			if in_water:
				Game.fx.splash(global_position)
	_was_on_floor = now_on_floor

	# Blocked by a steep bank or a boulder while pushing forward: step up it.
	if now_on_floor and is_on_wall() and wish.length() > 0.3 and horizontal_speed() < 1.0 and get_wall_normal().y > 0.12:
		_stuck_t += delta
		if _stuck_t > 0.15:
			_stuck_t = 0.0
			velocity.y = 5.0
			velocity += wish.normalized() * 2.0
			_was_on_floor = false
	else:
		_stuck_t = 0.0


## The hunter has no bite: the gun reads its own buttons. What is left is the pack.
func _attack_input(_delta: float) -> void:
	if input_locked:
		return
	_pack_orders(120.0)
	if Input.is_action_just_pressed("roar") and roar_cd <= 0.0 and Game.pack != null:
		roar_cd = 1.0
		Game.pack.recall()
		Game.pack.acknowledge("come")
		if Game.hud != null:
			Game.hud.toast("Pack: to me")


func take_damage(amount: float, attacker: Node3D, knock: Vector3 = Vector3.ZERO) -> void:
	var was := health
	super(amount, attacker, knock)
	if gun != null and health < was:
		gun.PlayerHurt(amount, attacker.global_position if attacker != null else global_position)


## A kill with a rifle is not felt through the body as a bite is: no shake, just the word.
func _on_kill(target: DinoAgent) -> void:
	if Game.has_ability("blood_rush"):
		speed_burst(1.22, 6.0)
	if Game.hud != null:
		Game.hud.toast("%s down" % String(target.spec["name"]))


# --------------------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if gun == null:
		return
	_gamepad_look(delta)
	look_yaw = float(gun.YawRadians())
	look_pitch = float(gun.PitchRadians())
	# Dead, the view sinks to the ground and the gun is let go.
	_slump = move_toward(_slump, 0.0 if alive else 1.0, delta * (1.4 if not alive else 5.0))
	gun.SetDown(not alive, smoothstep(0.0, 1.0, _slump))
	gun.SetLocked(input_locked)
	for i in range(_splashes.size() - 1, -1, -1):
		_splashes[i]["in"] = float(_splashes[i]["in"]) - delta
		if float(_splashes[i]["in"]) <= 0.0:
			if Game.fx != null:
				Game.fx.splash(_splashes[i]["at"], 0.6)
			_splashes.remove_at(i)
	if Game.veg != null:
		Game.veg.set_focus(get_global_transform_interpolated().origin)


# --------------------------------------------------------------------------- what the gun asks

## What a shot's ray meets among the animals before `max_t` metres (the gun has already
## found the ground, trunks, rocks and water): {"animal", "t", "part"} or nothing.
func gun_ray(origin: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	if Game.wildlife == null:
		return {}
	return Game.wildlife.ray_hit(origin, dir, max_t)


## A bullet struck an animal. Returns the health it really took (armour may take less than
## the gun asked for); the gun reads `alive` to know whether that killed it.
func gun_hit(animal: Object, damage: float, _part: int, at: Vector3, dir: Vector3) -> float:
	var agent := animal as DinoAgent
	if agent == null or not is_instance_valid(agent) or not agent.alive:
		return 0.0
	var dealt := agent.take_damage(damage, self, "shot")
	last_target = agent
	if int(agent.spec["size_class"]) == 0:
		agent.knockback(dir * (dealt * SHOT_SHOVE))
	if Game.fx != null:
		Game.fx.blood(at - dir * 0.08, -dir, clampf(dealt / 20.0, 0.5, 2.0))
	# The pack takes a shot at something as the order to go for it.
	struck.emit(agent, "shot", dealt)
	if not agent.alive:
		_on_kill(agent)
	return dealt


## A bullet went into the water there, `delay` seconds from now (when the round arrives).
func gun_splash(at: Vector3, delay: float) -> void:
	_splashes.append({"at": at, "in": delay})


## A shot left the muzzle along this path. (What the animals make of it is the gun's
## side: gun/src/Enemies/Animals.cs.)
func gun_fired(_from: Vector3, to: Vector3) -> void:
	shots += 1
	# Every head in the pack turns to where it went.
	if Game.pack != null:
		Game.pack.on_player_fired(to)


func gun_toast(text: String) -> void:
	if Game.hud != null:
		Game.hud.toast(text)
