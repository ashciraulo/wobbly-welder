class_name RhythmTrack
extends RefCounted
## The endless joint for rhythm mode. Distance travelled s (pixels) maps to the joint's
## sideways offset and its gap width. Starts gentle, gets wigglier the further you go.

const NARROW := 16.0
const WIDE := 64.0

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
	var amp := 50.0 + minf(110.0, s / 60.0)
	return (_path.get_noise_1d(s) * amp * 1.8 + sin(s * 0.0035) * amp * 0.35) * amp_scale


## Gap between the plates. Wide stretches need a weave.
func gap_at(s: float) -> float:
	var v := _gap.get_noise_1d(s)
	# No wide sections right at the start; ease them in.
	return lerpf(NARROW, WIDE, smoothstep(0.04, 0.36, v) * smoothstep(700.0, 1300.0, s))


func edges_at(s: float) -> Vector2:
	var c := center_at(s)
	var g := gap_at(s) * 0.5
	return Vector2(c - g, c + g)
