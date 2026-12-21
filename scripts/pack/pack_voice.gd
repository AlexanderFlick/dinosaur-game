class_name PackVoice
extends Node
## The raptor pack's voice: growls, snarls, barks, chirps and the rest. It is the only
## sound in the game besides the hunter's rifle; the wildlife and the world stay silent
## (Game.SOUND_ENABLED). "Pack sounds" in Settings switches it off.
##
## The sounds are .wav files in assets/voice/, made by tools/voice/make_pack_voice.py
## (synthesised: a pulse train through throat-like filters, no recordings). To use a
## recording instead, replace a file of the same name. A kind with no files is silent.
##
## Each raptor speaks from its own head, at its own pitch (smaller animals higher, the
## lead a little lower), one sound at a time: a new one cuts off the last.

const DIR := "res://assets/voice/"

## kind -> [how many files, how loud (dB), the distance (m) at which it is as loud as the file].
const KINDS := {
	"growl": [3, -2.0, 5.0],     # at the player, low and long
	"snarl": [3, -2.0, 6.0],     # at another raptor, or into a bite
	"snap": [2, -5.0, 5.0],      # jaws closing on nothing
	"bark": [3, -1.0, 11.0],     # the call
	"alarm": [2, 0.0, 13.0],     # two sharp barks: danger
	"chirp": [4, -9.0, 7.0],     # small talk, and keeping in touch on the run
	"trill": [2, -6.0, 4.0],     # a greeting
	"chuff": [2, -8.0, 4.0],     # understood
	"yelp": [2, -3.0, 9.0],      # hurt
	"shriek": [1, 0.0, 13.0],    # dying
	"hiss": [2, -11.0, 4.0],     # stared at
}

## How many times each kind has been said (the pack test reads it).
static var said: Dictionary = {}

## Files the game looked for and did not find.
var missing: Array[String] = []

var _streams: Dictionary = {}
var _last: Dictionary = {}
# Sounds waiting their moment: [seconds left, raptor, kind, dB].
var _queue: Array = []


func _ready() -> void:
	for kind: String in KINDS.keys():
		var found: Array[AudioStream] = []
		for i in int(KINDS[kind][0]):
			var path := "%s%s_%d.wav" % [DIR, kind, i + 1]
			if ResourceLoader.exists(path):
				found.append(load(path))
			else:
				missing.append(path)
		if not found.is_empty():
			_streams[kind] = found
	_apply_volume()
	Game.settings_changed.connect(_apply_volume)


func _exit_tree() -> void:
	# Whatever is still sounding when the game closes: stop it, so that less is left
	# for the engine to complain about on the way out.
	_queue.clear()
	if Game.pack != null and is_instance_valid(Game.pack):
		for m in Game.pack.members:
			if is_instance_valid(m) and m.voice_player != null:
				m.voice_player.stop()


func enabled() -> bool:
	return bool(Game.settings.get("pack_voice", true))


## The game's own sounds are switched off, so nothing else sets the volume when there
## is no rifle. (The hunter sets it the same way.)
func _apply_volume() -> void:
	var v := clampf(float(Game.settings["volume"]), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)
	if not enabled():
		_queue.clear()


## One raptor makes one sound. `db` is on top of the kind's own level; `delay` is how
## long from now (s).
func say(who: PackMember, kind: String, db: float = 0.0, delay: float = 0.0) -> void:
	if not enabled() or not _streams.has(kind) or who == null:
		return
	if delay > 0.0:
		_queue.append([delay, who, kind, db])
	else:
		_play(who, kind, db)


func _process(delta: float) -> void:
	if _queue.is_empty():
		return
	for i in range(_queue.size() - 1, -1, -1):
		var entry: Array = _queue[i]
		entry[0] = float(entry[0]) - delta
		if float(entry[0]) <= 0.0:
			_queue.remove_at(i)
			_play(entry[1], String(entry[2]), float(entry[3]))


func _play(who: PackMember, kind: String, db: float) -> void:
	if not is_instance_valid(who) or (not who.alive and kind != "shriek"):
		return
	var p := who.voice_player
	if p == null:
		p = AudioStreamPlayer3D.new()
		p.name = "Voice"
		p.max_distance = 150.0
		p.attenuation_filter_cutoff_hz = 7000.0
		p.max_db = 3.0
		who.add_child(p)
		# At its head: up and a little forward of its feet.
		p.position = Vector3(0.0, float(who.spec["height"]) * who.size * 0.85, -0.9 * who.size)
		who.voice_player = p
	var files: Array = _streams[kind]
	var pick := randi() % files.size()
	if files.size() > 1 and pick == int(_last.get(kind, -1)):
		pick = (pick + 1) % files.size()
	_last[kind] = pick
	p.stream = files[pick]
	p.volume_db = float(KINDS[kind][1]) + db
	p.unit_size = float(KINDS[kind][2])
	p.pitch_scale = who.voice_pitch * (0.93 if who.manager != null and who.manager.lead == who else 1.0) * randf_range(0.96, 1.04)
	p.play()
	said[kind] = int(said.get(kind, 0)) + 1
