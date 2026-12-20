class_name AudioBank
extends Node
## Every sound in the game is synthesised here at start-up, so the project ships with
## no audio files. Swap any entry in `streams` for a recorded sample (load a .wav or
## .ogg into the same key) to upgrade it; nothing else needs to change.

const RATE := 22050

var streams: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i2 := 0
var _wind: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _wind_level := 0.0


func build() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261219
	streams["step"] = _wav(_mix(_scale(_env(_lowpass(_noise(0.12), 500.0), 0.002, 0.025), 0.7), _thump(0.12, 95.0, 55.0, 0.03)))
	streams["splash_step"] = _wav(_scale(_env(_highpass(_lowpass(_noise(0.32), 5000.0), 700.0), 0.004, 0.07), 0.8))
	streams["land"] = _wav(_mix(_thump(0.3, 78.0, 38.0, 0.07), _scale(_env(_lowpass(_noise(0.3), 350.0), 0.002, 0.05), 0.9)))
	streams["stomp"] = _wav(_mix(_thump(0.6, 52.0, 26.0, 0.14), _scale(_env(_lowpass(_noise(0.6), 220.0), 0.004, 0.12), 1.0)))
	streams["jump"] = _wav(_scale(_shape(_sweep_noise(0.28, 300.0, 1500.0), 0.35), 0.6))
	streams["claw"] = _wav(_scale(_shape(_highpass(_sweep_noise(0.16, 2500.0, 6000.0), 1200.0), 0.2), 0.7))
	streams["bite"] = _wav(_mix(_scale(_env(_highpass(_noise(0.09), 1400.0), 0.001, 0.009), 1.0), _thump(0.09, 320.0, 150.0, 0.018)))
	streams["hit"] = _wav(_mix(_scale(_am(_env(_lowpass(_noise(0.2), 950.0), 0.002, 0.045), 55.0, 0.6), 1.0), _thump(0.2, 85.0, 45.0, 0.05)))
	streams["eat"] = _wav(_scale(_am(_shape(_lowpass(_noise(0.34), 700.0), 0.3), 17.0, 0.8), 0.9))
	streams["hurt"] = _wav(_voice(0.24, 950.0, 520.0, 60.0, 0.5, 0.25, 0.15))
	streams["chirp"] = _wav(_concat(_voice(0.07, 1500.0, 2200.0, 0.0, 0.0, 0.05, 0.3), _voice(0.11, 2100.0, 1400.0, 0.0, 0.0, 0.05, 0.3)))
	streams["call"] = _wav(_voice(0.34, 760.0, 430.0, 48.0, 0.6, 0.3, 0.2))
	streams["roar"] = _wav(_voice(1.15, 560.0, 290.0, 44.0, 0.7, 0.45, 0.25))
	streams["squeal"] = _wav(_voice(0.36, 1900.0, 1150.0, 70.0, 0.35, 0.15, 0.3))
	streams["bellow"] = _wav(_lowpass(_voice(1.25, 150.0, 92.0, 24.0, 0.55, 0.25, 0.3), 1100.0))
	streams["rex_growl"] = _wav(_lowpass(_voice(0.95, 78.0, 58.0, 21.0, 0.8, 0.5, 0.3), 700.0))
	streams["rex_roar"] = _wav(_mix(_lowpass(_voice(2.7, 96.0, 52.0, 27.0, 0.8, 0.55, 0.2), 900.0), _scale(_shape(_lowpass(_noise(2.7), 420.0), 0.2), 0.5)))
	streams["wind"] = _loop(_scale(_am(_lowpass(_noise(3.0), 650.0), 0.7, 0.35), 0.8))
	streams["ambience"] = _loop(_ambience_bed(6.0))

	for i in 16:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
		p.max_distance = 260.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)
	for i in 8:
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		_pool2d.append(p2)
	_wind = AudioStreamPlayer.new()
	_wind.stream = streams["wind"]
	_wind.volume_db = -60.0
	add_child(_wind)
	_wind.play()
	_ambience = AudioStreamPlayer.new()
	_ambience.stream = streams["ambience"]
	_ambience.volume_db = -16.0
	add_child(_ambience)
	_ambience.play()
	apply_volume()
	Game.settings_changed.connect(apply_volume)


func apply_volume() -> void:
	var v := clampf(float(Game.settings["volume"]), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)


## Play a sound. Pass a world position for a positional sound, or null for one "in the head".
func play(sound: String, pos: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = streams.get(sound)
	if stream == null:
		return
	if pos == null:
		_i2 = (_i2 + 1) % _pool2d.size()
		var p := _pool2d[_i2]
		p.stream = stream
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()
	else:
		_i3 = (_i3 + 1) % _pool3d.size()
		var p3 := _pool3d[_i3]
		p3.stream = stream
		p3.volume_db = volume_db
		p3.pitch_scale = pitch
		p3.global_position = pos
		p3.play()


## Rushing air, driven by the player's speed (0..1).
func set_wind(level: float, delta: float) -> void:
	_wind_level = lerpf(_wind_level, clampf(level, 0.0, 1.2), 1.0 - exp(-4.0 * delta))
	_wind.volume_db = lerpf(-46.0, -7.0, clampf(_wind_level, 0.0, 1.0))
	_wind.pitch_scale = lerpf(0.7, 1.5, clampf(_wind_level, 0.0, 1.0))


# --------------------------------------------------------------------------- synthesis

func _n(seconds: float) -> int:
	return int(seconds * RATE)


func _noise(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(_n(seconds))
	for i in out.size():
		out[i] = _rng.randf_range(-1.0, 1.0)
	return out


func _lowpass(x: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in x.size():
		y += a * (x[i] - y)
		x[i] = y
	return x


func _highpass(x: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	for i in x.size():
		y += a * (x[i] - y)
		x[i] = x[i] - y
	return x


## Noise through a low-pass whose cutoff glides from f0 to f1 (a whoosh).
func _sweep_noise(seconds: float, f0: float, f1: float) -> PackedFloat32Array:
	var out := _noise(seconds)
	var y := 0.0
	var n := out.size()
	for i in n:
		var f := lerpf(f0, f1, float(i) / n)
		var a := 1.0 - exp(-TAU * f / RATE)
		y += a * (out[i] - y)
		out[i] = y * 2.5
	return out


## Fast attack, exponential decay.
func _env(x: PackedFloat32Array, attack: float, decay: float) -> PackedFloat32Array:
	var na := maxf(attack * RATE, 1.0)
	for i in x.size():
		var t := float(i)
		var e := minf(t / na, 1.0) * exp(-maxf(t - na, 0.0) / (decay * RATE))
		x[i] *= e
	return x


## Smooth rise and fall; `peak` is where along the sound it is loudest (0..1).
func _shape(x: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var n := x.size()
	for i in n:
		var t := float(i) / n
		var e := (t / peak) if t < peak else (1.0 - (t - peak) / (1.0 - peak))
		x[i] *= e * e * (3.0 - 2.0 * e)
	return x


func _am(x: PackedFloat32Array, hz: float, depth: float) -> PackedFloat32Array:
	for i in x.size():
		x[i] *= 1.0 - depth * (0.5 + 0.5 * sin(TAU * hz * i / RATE))
	return x


func _scale(x: PackedFloat32Array, gain: float) -> PackedFloat32Array:
	for i in x.size():
		x[i] *= gain
	return x


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = (a[i] if i < a.size() else 0.0) + (b[i] if i < b.size() else 0.0)
	return out


func _concat(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	out.append_array(b)
	return out


## Sine that drops in pitch: the body of a footfall or impact.
func _thump(seconds: float, f0: float, f1: float, decay: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := _n(seconds)
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, t) / RATE
		out[i] = sin(phase) * exp(-float(i) / (decay * RATE))
	return out


## Animal voice: a harmonic-rich tone gliding from f0 to f1, roughened by amplitude
## modulation and breath noise. Covers chirps, barks, bellows and roars.
func _voice(seconds: float, f0: float, f1: float, rough_hz: float, rough: float, breath: float, peak: float) -> PackedFloat32Array:
	var n := _n(seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var wobble := _rng.randf() * TAU
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t * t * (3.0 - 2.0 * t)) * (1.0 + 0.03 * sin(t * 40.0 + wobble))
		phase += TAU * f / RATE
		var s := sin(phase) + 0.5 * sin(phase * 2.0) + 0.33 * sin(phase * 3.0) + 0.2 * sin(phase * 4.0) + 0.12 * sin(phase * 5.0)
		if rough_hz > 0.0:
			s *= 1.0 - rough * (0.5 + 0.5 * sin(TAU * rough_hz * i / RATE + sin(t * 9.0) * 2.0))
		lp += 0.35 * (_rng.randf_range(-1.0, 1.0) - lp)
		s = s * 0.45 + lp * breath
		var e := (t / peak) if t < peak else (1.0 - (t - peak) / (1.0 - peak))
		out[i] = s * e * e * (3.0 - 2.0 * e)
	return out


## Looping background: wind in the trees with scattered insect trills.
func _ambience_bed(seconds: float) -> PackedFloat32Array:
	var bed := _lowpass(_noise(seconds), 1100.0)
	var n := bed.size()
	for i in n:
		var t := float(i) / n
		bed[i] *= 0.35 * (0.65 + 0.35 * sin(TAU * t * 2.0)) * (0.8 + 0.2 * sin(TAU * t * 5.0 + 1.0))
	for k in 9:
		var start := int(_rng.randf() * (n - RATE))
		var length := int(_rng.randf_range(0.25, 0.7) * RATE)
		var f := _rng.randf_range(3800.0, 6200.0)
		var trill := _rng.randf_range(28.0, 55.0)
		var gain := _rng.randf_range(0.02, 0.06)
		for i in length:
			var t2 := float(i) / length
			var e := sin(t2 * PI)
			bed[start + i] += sin(TAU * f * i / RATE) * (0.5 + 0.5 * sin(TAU * trill * i / RATE)) * e * gain
	# Cross-fade the ends so the loop is seamless.
	var fade := RATE / 2
	for i in fade:
		var w := float(i) / fade
		bed[i] = bed[i] * w + bed[n - fade + i] * (1.0 - w)
	bed.resize(n - fade)
	return bed


func _bytes(x: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(x.size() * 2)
	for i in x.size():
		bytes.encode_s16(i * 2, int(clampf(x[i], -1.0, 1.0) * 32000.0))
	return bytes


func _wav(x: PackedFloat32Array) -> AudioStreamWAV:
	# Normalise, then a short fade-out to avoid a click at the end.
	var peak := 0.001
	for v in x:
		peak = maxf(peak, absf(v))
	var n := x.size()
	var tail := mini(int(0.01 * RATE), n)
	for i in n:
		x[i] = x[i] / peak * 0.9
		if i >= n - tail:
			x[i] *= float(n - i) / tail
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = _bytes(x)
	return s


func _loop(x: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.001
	for v in x:
		peak = maxf(peak, absf(v))
	for i in x.size():
		x[i] = x[i] / peak * 0.85
	# Blend the first and last quarter second so the wind loop has no seam.
	var fade := mini(RATE / 4, x.size() / 4)
	var n := x.size()
	for i in fade:
		var w := float(i) / fade
		x[i] = x[i] * w + x[n - fade + i] * (1.0 - w)
	x.resize(n - fade)
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = _bytes(x)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = x.size()
	return s
