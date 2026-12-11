extends Node
## Procedurally generated sound effects, so the game needs no audio files yet.
## Volume is set on the "SFX" bus (see Music). Loops: arc, grinder, wirewheel, spray, rag. One-shots: dab, tick, perfect, good, miss, star, clunk.

const RATE := 22050
## Loud loops that push the background music down while they run. Not the arc: endless
## mode keeps it on for the whole run.
const DUCKS_MUSIC := ["grinder", "wirewheel"]

var _streams: Dictionary = {}
var _loops: Dictionary = {}
var _oneshot_pool: Array[AudioStreamPlayer] = []
var _pool_index := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1234
	_streams["arc"] = _make_loop(_gen_arc(RATE))
	_streams["grinder"] = _make_loop(_gen_grinder(RATE))
	_streams["wirewheel"] = _make_loop(_gen_wirewheel(RATE))
	_streams["spray"] = _make_loop(_gen_spray(RATE / 2))
	_streams["rag"] = _make_loop(_gen_rag(RATE / 2))
	_streams["dab"] = _make_oneshot(_gen_dab())
	_streams["tick"] = _make_oneshot(_gen_tone([1600.0], 0.035, 60.0, 0.5))
	_streams["perfect"] = _make_oneshot(_gen_tone([880.0, 1320.0], 0.18, 18.0, 0.35))
	_streams["good"] = _make_oneshot(_gen_tone([660.0], 0.12, 22.0, 0.3))
	_streams["miss"] = _make_oneshot(_gen_tone([110.0, 117.0], 0.2, 14.0, 0.5))
	_streams["star"] = _make_oneshot(_gen_tone([1046.5, 1568.0, 2093.0], 0.5, 6.0, 0.3))
	_streams["clunk"] = _make_oneshot(_gen_tone([180.0, 240.0], 0.12, 30.0, 0.5))
	for name in ["arc", "grinder", "wirewheel", "spray", "rag"]:
		var p := AudioStreamPlayer.new()
		p.stream = _streams[name]
		p.volume_db = -80.0
		p.bus = "SFX"
		add_child(p)
		_loops[name] = {"player": p, "on": false}
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_oneshot_pool.append(p)


## Turn a looping sound on/off. Volume in dB, pitch as a scale.
func loop(name: String, on: bool, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if not _loops.has(name):
		return
	var entry: Dictionary = _loops[name]
	var p: AudioStreamPlayer = entry.player
	if name in DUCKS_MUSIC:
		Music.duck(name, on)
	if on:
		p.volume_db = volume_db
		p.pitch_scale = clampf(pitch, 0.25, 4.0)
		if not p.playing:
			p.play()
	elif p.playing:
		p.stop()
	entry.on = on


func stop_all_loops() -> void:
	for name in _loops:
		loop(name, false)


func play(name: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if not _streams.has(name):
		return
	var p := _oneshot_pool[_pool_index]
	_pool_index = (_pool_index + 1) % _oneshot_pool.size()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


# --- generation -----------------------------------------------------------

func _make_loop(samples: PackedFloat32Array) -> AudioStreamWAV:
	var s := _make_oneshot(samples)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = samples.size()
	return s


func _make_oneshot(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


func _gen_arc(n: int) -> PackedFloat32Array:
	# Crackly TIG buzz: low-passed noise, a 100 Hz hum and random pops.
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1, 1) - lp) * 0.35
		var hum := sin(TAU * 100.0 * t) * 0.25 + sin(TAU * 200.0 * t) * 0.1
		var crackle := 0.0
		if _rng.randf() < 0.004:
			crackle = _rng.randf_range(-1, 1)
		out[i] = (lp * 0.5 + hum * (0.6 + 0.4 * lp) + crackle * 0.6) * 0.6
	return out


func _gen_grinder(n: int) -> PackedFloat32Array:
	# Angle-grinder whine: harmonics of 300 Hz with gritty noise.
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1, 1) - lp) * 0.6
		var whine := sin(TAU * 300.0 * t) * 0.3 + sin(TAU * 600.0 * t) * 0.25 + sin(TAU * 1500.0 * t) * 0.12
		out[i] = (whine * (0.75 + 0.25 * sin(TAU * 20.0 * t)) + lp * 0.45) * 0.55
	return out


func _gen_wirewheel(n: int) -> PackedFloat32Array:
	# Bristles slapping: bright noise chopped at ~70 Hz.
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var w := _rng.randf_range(-1, 1)
		var hp := w - prev
		prev = w
		var chop := 0.5 + 0.5 * absf(sin(TAU * 35.0 * t))
		out[i] = hp * chop * 0.35 + sin(TAU * 220.0 * t) * 0.08
	return out


func _gen_spray(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var prev := 0.0
	for i in n:
		var w := _rng.randf_range(-1, 1)
		out[i] = (w - prev) * 0.25
		prev = w
	return out


func _gen_rag(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1, 1) - lp) * 0.08
		out[i] = lp * 1.6 * (0.6 + 0.4 * sin(TAU * 2.0 * t))
	return out


func _gen_dab() -> PackedFloat32Array:
	# Short sizzle + tick when the rod touches the puddle.
	var n := int(RATE * 0.12)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 35.0)
		out[i] = (_rng.randf_range(-1, 1) * 0.5 + sin(TAU * 900.0 * t) * 0.5) * env * 0.6
	return out


func _gen_tone(freqs: Array, length: float, decay: float, vol: float) -> PackedFloat32Array:
	var n := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t)
		var attack := minf(1.0, t * 400.0)
		out[i] = v / freqs.size() * exp(-t * decay) * attack * vol
	return out
