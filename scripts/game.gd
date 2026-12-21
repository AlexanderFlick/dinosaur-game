extends Node
## Autoload "Game": input map, the raptor profile (customization), settings and save data.
##
## Everything the customization screen edits lives in `profile`. Gameplay code never
## reads the raw stat points; it asks the helper functions at the bottom
## (sprint_speed(), bite_damage(), ...) so balance lives in one place.

signal profile_changed
signal settings_changed

const SAVE_PATH := "user://raptor_profile.json"
## Master switch for audio. Off for now: the synthesised sounds were placeholders.
## Set this to true to bring them back (see scripts/fx/audio_bank.gd).
const SOUND_ENABLED := false

const STAT_KEYS := ["legs", "spring", "jaws", "hide"]
const STAT_NAMES := {"legs": "Legs", "spring": "Spring", "jaws": "Jaws", "hide": "Hide"}
const STAT_HINTS := {
	"legs": "Top sprint speed",
	"spring": "Leap and pounce power",
	"jaws": "Bite and claw damage",
	"hide": "Health",
}
const STAT_POINTS := 12
const STAT_MIN := 1
const STAT_MAX := 6
const MAX_ABILITIES := 2

const PATTERNS := ["Plain", "Stripes", "Bands", "Spots", "Mottled"]
const FEATHERS := ["Scaly", "Quill crest", "Crest and arm feathers", "Full plumage"]
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]

const ABILITIES := {
	"rally_roar": {
		"name": "Rally Roar",
		"desc": "Press Q: the pack goes into a frenzy for 8 seconds and small prey panics.",
	},
	"air_twist": {
		"name": "Air Twist",
		"desc": "Jump a second time in mid-air to change direction.",
	},
	"blood_rush": {
		"name": "Blood Rush",
		"desc": "Every kill gives you a burst of speed.",
	},
	"ambush": {
		"name": "Ambush",
		"desc": "Strikes from a stalk or from the air hit far harder.",
	},
}

var profile: Dictionary = {}
var settings: Dictionary = {}
## Where the profile is saved. The smoke test points this at a scratch file.
var save_path := SAVE_PATH

# Live references, set by Main while a hunt is running.
var terrain: Terrain
var veg: Vegetation
var player: RaptorPlayer
var pack: PackManager
var wildlife: Wildlife
var fx: Fx
var audio: AudioBank
## The pack's voice: the one part of the game's sound that is on (see PackVoice).
var voice: PackVoice
var hud: Hud
## How fast every animal moves, as a share of its species' speeds. 1 when you are a raptor;
## Main sets it lower for the hunter (HunterPlayer.ANIMAL_PACE), who is on foot.
var animal_pace := 1.0


static func default_profile() -> Dictionary:
	return {
		"base_color": Color(0.34, 0.27, 0.17),
		"belly_color": Color(0.74, 0.66, 0.50),
		"pattern_color": Color(0.09, 0.07, 0.05),
		"eye_color": Color(0.95, 0.62, 0.08),
		"feather_color": Color(0.16, 0.12, 0.09),
		"pattern": 1,
		"pattern_scale": 1.0,
		"feathers": 2,
		"size": 1.0,
		"legs": 3,
		"spring": 3,
		"jaws": 3,
		"hide": 3,
		"abilities": ["rally_roar", "ambush"],
		"pack_size": 6,
		"pack_varied": true,
	}


static func default_settings() -> Dictionary:
	return {
		"mouse_sensitivity": 1.0,
		"fov": 75.0,
		"quality": 2,
		"invert_y": false,
		"volume": 0.8,
		"camera_bob": 1.0,
		# How strongly a sprint is dressed up (wider view, blurred edges, streaks,
		# a lower eye). 0 switches all of it off.
		"speed_feel": 1.0,
		# -1 drifts through the moods; 0 and up holds one (see Atmosphere.MOODS).
		"mood": -1,
		# Play as the hunter (a person with a rifle leading the pack) instead of a raptor.
		# Needs the .NET edition of Godot; see HunterPlayer.available().
		"hunter": false,
		# The pack's own voice (growls, barks, chirps). The rest of the game's sound is off.
		"pack_voice": true,
	}


func _init() -> void:
	profile = default_profile()
	settings = default_settings()
	_setup_input()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_data()


# --------------------------------------------------------------------------- input

func _setup_input() -> void:
	_keys("move_forward", [KEY_W, KEY_UP])
	_keys("move_back", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_keys("sprint", [KEY_SHIFT])
	_keys("jump", [KEY_SPACE])
	_keys("stalk", [KEY_CTRL, KEY_C])
	_keys("roar", [KEY_Q])
	_keys("pack_attack", [KEY_F])
	_keys("pack_flank", [KEY_G])
	_keys("pack_hold", [KEY_X])
	_keys("feed", [KEY_E])
	_keys("customize", [KEY_TAB])
	_keys("pause", [KEY_ESCAPE])
	_keys("fullscreen", [KEY_F11])
	_keys("next_mood", [KEY_M])
	_mouse("bite", MOUSE_BUTTON_LEFT)
	_mouse("claw", MOUSE_BUTTON_RIGHT)
	# Gamepad
	_pad_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_pad_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("bite", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_axis("claw", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_pad_button("jump", JOY_BUTTON_A)
	_pad_button("stalk", JOY_BUTTON_B)
	_pad_button("sprint", JOY_BUTTON_LEFT_STICK)
	_pad_button("roar", JOY_BUTTON_Y)
	_pad_button("pack_attack", JOY_BUTTON_X)
	_pad_button("pack_flank", JOY_BUTTON_DPAD_LEFT)
	_pad_button("pack_hold", JOY_BUTTON_DPAD_DOWN)
	_pad_button("feed", JOY_BUTTON_RIGHT_SHOULDER)
	_pad_button("customize", JOY_BUTTON_BACK)
	_pad_button("pause", JOY_BUTTON_START)
	for a in ["look_left", "look_right", "look_up", "look_down"]:
		_ensure(a)
	_pad_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_pad_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_pad_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_pad_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.25)


func _keys(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _pad_button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _pad_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var w := get_window()
		if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
			w.mode = Window.MODE_WINDOWED
		else:
			w.mode = Window.MODE_FULLSCREEN


# --------------------------------------------------------------------------- profile

func set_profile_value(key: String, value: Variant) -> void:
	profile[key] = value
	profile_changed.emit()


func points_spent() -> int:
	var total := 0
	for k in STAT_KEYS:
		total += int(profile[k])
	return total


func points_left() -> int:
	return STAT_POINTS - points_spent()


## Try to change a stat by +1/-1 while respecting the shared point pool.
func bump_stat(key: String, delta: int) -> bool:
	var v := int(profile[key]) + delta
	if v < STAT_MIN or v > STAT_MAX:
		return false
	if delta > 0 and points_left() < delta:
		return false
	profile[key] = v
	profile_changed.emit()
	return true


func has_ability(id: String) -> bool:
	return (profile["abilities"] as Array).has(id)


func toggle_ability(id: String) -> bool:
	var list: Array = profile["abilities"]
	if list.has(id):
		list.erase(id)
	elif list.size() < MAX_ABILITIES:
		list.append(id)
	else:
		return false
	profile_changed.emit()
	return true


func randomize_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var hue := rng.randf()
	var earthy := rng.randf() < 0.7
	var sat := rng.randf_range(0.2, 0.55) if earthy else rng.randf_range(0.45, 0.8)
	if earthy:
		hue = rng.randf_range(0.04, 0.16)
	profile["base_color"] = Color.from_hsv(hue, sat, rng.randf_range(0.18, 0.5))
	profile["belly_color"] = Color.from_hsv(fposmod(hue + rng.randf_range(-0.03, 0.05), 1.0), sat * 0.5, rng.randf_range(0.6, 0.85))
	profile["pattern_color"] = Color.from_hsv(fposmod(hue + rng.randf_range(-0.08, 0.08), 1.0), sat * 0.8, rng.randf_range(0.03, 0.2))
	profile["feather_color"] = Color.from_hsv(fposmod(hue + rng.randf_range(-0.5, 0.5), 1.0), rng.randf_range(0.2, 0.8), rng.randf_range(0.08, 0.6))
	profile["eye_color"] = Color.from_hsv(rng.randf_range(0.03, 0.2), rng.randf_range(0.7, 1.0), rng.randf_range(0.75, 1.0))
	profile["pattern"] = rng.randi_range(0, PATTERNS.size() - 1)
	profile["pattern_scale"] = rng.randf_range(0.6, 1.8)
	profile["feathers"] = rng.randi_range(0, FEATHERS.size() - 1)
	profile_changed.emit()


func reset_profile() -> void:
	profile = default_profile()
	profile_changed.emit()


## Look parameters for a pack member: a relative of the player's raptor with small variations.
## The look of the pack raptor that joined `index`-th (see PackIdentity): the player's
## own look, with that raptor's scars and, when packmates vary, its own shade, size and
## marking.
func pack_look(index: int) -> Dictionary:
	var look := profile.duplicate(true)
	var who := PackIdentity.make(index)
	look["scars"] = int(who["scars"])
	look["scar_sides"] = int(who["scar_sides"])
	if not bool(profile["pack_varied"]):
		return look
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (index + 1)
	var base: Color = profile["base_color"]
	var hsv_h := fposmod(base.h + rng.randf_range(-0.025, 0.025), 1.0)
	look["base_color"] = Color.from_hsv(hsv_h, clampf(base.s * rng.randf_range(0.8, 1.2), 0.0, 1.0), clampf(base.v * rng.randf_range(0.75, 1.25), 0.02, 1.0))
	var belly: Color = profile["belly_color"]
	look["belly_color"] = belly.darkened(rng.randf_range(0.0, 0.18))
	look["pattern_scale"] = float(profile["pattern_scale"]) * rng.randf_range(0.8, 1.3)
	look["size"] = float(profile["size"]) * rng.randf_range(0.86, 1.02)
	# Its marking: darker than its hide, or paler than its belly.
	look["mark"] = int(who["mark"])
	# (A pale marking shows far more than a dark one on a dark hide: ease it off.)
	look["mark_strength"] = float(who["strength"]) * (0.7 if bool(who["pale"]) else 1.0)
	look["mark_size"] = float(who["size"])
	look["mark_seed"] = float(who["seed"])
	var hide: Color = look["base_color"]
	look["mark_color"] = hide.lerp(belly, 0.7) if bool(who["pale"]) else Color(hide.r * 0.2, hide.g * 0.17, hide.b * 0.15)
	return look


# --------------------------------------------------------------------------- derived stats

func _stat01(key: String) -> float:
	return float(int(profile[key]) - STAT_MIN) / float(STAT_MAX - STAT_MIN)


func sprint_speed() -> float:
	return lerpf(12.5, 18.5, _stat01("legs"))


func trot_speed() -> float:
	return lerpf(5.2, 6.4, _stat01("legs"))


func leap_power() -> float:
	return lerpf(0.84, 1.3, _stat01("spring"))


func bite_damage() -> float:
	return lerpf(14.0, 30.0, _stat01("jaws"))


func claw_damage() -> float:
	return lerpf(7.0, 15.0, _stat01("jaws"))


func max_health() -> float:
	return lerpf(70.0, 180.0, _stat01("hide"))


func body_scale() -> float:
	return float(profile["size"])


# --------------------------------------------------------------------------- save / load

func save_data() -> void:
	var out := {"profile": {}, "settings": settings}
	for k in profile.keys():
		var v: Variant = profile[k]
		out["profile"][k] = (v as Color).to_html(false) if v is Color else v
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "\t"))


func load_data() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var def := default_profile()
	if data.get("profile") is Dictionary:
		var saved: Dictionary = data["profile"]
		for k in def.keys():
			if not saved.has(k):
				continue
			var dv: Variant = def[k]
			var sv: Variant = saved[k]
			if dv is Color:
				if sv is String:
					profile[k] = Color.html(sv)
			elif dv is int:
				profile[k] = int(sv)
			elif dv is float:
				profile[k] = float(sv)
			elif dv is bool:
				profile[k] = bool(sv)
			elif dv is Array and sv is Array:
				var arr: Array = []
				for item in sv:
					if ABILITIES.has(item) and arr.size() < MAX_ABILITIES:
						arr.append(item)
				profile[k] = arr
	_sanitize_profile()
	if data.get("settings") is Dictionary:
		var ss: Dictionary = data["settings"]
		var sdef := default_settings()
		for k in sdef.keys():
			if ss.has(k):
				var dv2: Variant = sdef[k]
				if dv2 is bool:
					settings[k] = bool(ss[k])
				elif dv2 is int:
					settings[k] = int(ss[k])
				else:
					settings[k] = float(ss[k])
	profile_changed.emit()
	settings_changed.emit()


func _sanitize_profile() -> void:
	for k in STAT_KEYS:
		profile[k] = clampi(int(profile[k]), STAT_MIN, STAT_MAX)
	# If a hand-edited save overspends, trim the highest stats until it fits.
	while points_spent() > STAT_POINTS:
		var hi: String = STAT_KEYS[0]
		for k in STAT_KEYS:
			if int(profile[k]) > int(profile[hi]):
				hi = k
		profile[hi] = int(profile[hi]) - 1
	profile["pattern"] = clampi(int(profile["pattern"]), 0, PATTERNS.size() - 1)
	profile["feathers"] = clampi(int(profile["feathers"]), 0, FEATHERS.size() - 1)
	profile["size"] = clampf(float(profile["size"]), 0.85, 1.2)
	profile["pattern_scale"] = clampf(float(profile["pattern_scale"]), 0.4, 2.5)
	profile["pack_size"] = clampi(int(profile["pack_size"]), 2, 12)
