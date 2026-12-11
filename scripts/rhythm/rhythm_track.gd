class_name RhythmTrack
extends RefCounted
## The endless joint for rhythm mode. Distance travelled s (pixels) maps to the joint's
## sideways offset and its gap width. Starts gentle, gets wigglier the further you go.

const NARROW := 16.0
const WIDE := 64.0
# Travel speed ramp (px/s), tuned so a good player's run lasts about five minutes (a couple
# of goes in a lunch break): it climbs RAMP_GAIN over RAMP_TIME seconds, gently at first.
const START_SPEED := 110.0
const MAX_SPEED := 310.0   # plateau just past the five-minute mark, for strong players
const RAMP_TIME := 300.0
const RAMP_GAIN := 170.0
const RAMP_CURVE := 1.15

## Scales how far the joint wanders sideways (1 = full width).
var amp_scale := 1.0
var _path := FastNoiseLite.new()
var _gap := FastNoiseLite.new()


func _init(seed: int) -> void:
	_path.seed = seed
	_path.frequency = 0.0011
	_path.fractal_octaves = 2
	_gap.seed = seed + 1
	_gap.frequency = 0.0025
	_gap.fractal_octaves = 1


## Sideways offset of the joint centreline from the middle of the screen.
func center_at(s: float) -> float:
	# Wiggle grows over roughly the first four minutes of a run (~44,000 px of travel).
	var amp := 50.0 + minf(110.0, s / 400.0)
	return (_path.get_noise_1d(s) * amp * 1.8 + sin(s * 0.0035) * amp * 0.35) * amp_scale


## Travel speed (before surges and weave slow-downs) after `time` seconds of a run.
static func base_speed_at(time: float) -> float:
	return minf(MAX_SPEED, START_SPEED + RAMP_GAIN * pow(maxf(time, 0.0) / RAMP_TIME, RAMP_CURVE))


## Gap between the plates. Wide stretches need a weave.
func gap_at(s: float) -> float:
	var v := _gap.get_noise_1d(s)
	# No wide sections right at the start; ease them in.
	return lerpf(NARROW, WIDE, smoothstep(0.04, 0.36, v) * smoothstep(700.0, 1300.0, s))


func edges_at(s: float) -> Vector2:
	var c := center_at(s)
	var g := gap_at(s) * 0.5
	return Vector2(c - g, c + g)
