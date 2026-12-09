class_name RhythmJudge
extends RefCounted
## Timing windows for filler dabs, in seconds either side of the beat.

enum { PERFECT, GOOD, MISS }

const PERFECT_WINDOW := 0.075
const GOOD_WINDOW := 0.15


func judge(offset: float) -> int:
	var a := absf(offset)
	if a <= PERFECT_WINDOW:
		return PERFECT
	if a <= GOOD_WINDOW:
		return GOOD
	return MISS


static func multiplier(combo: int) -> int:
	return mini(4, 1 + combo / 10)
