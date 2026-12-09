class_name EndlessBead
extends RefCounted
## The bead laid down in endless mode: the torch path, the filler ripples, missed spots,
## stray blobs, and which joint edges the puddle has wetted recently.
## Distances are pixels of travel (s) and pixels across the joint (y).

const STEP := 4.0           # px of travel between path samples
const SPREAD := 58.0        # bead width follows the torch swing over this much travel either side (half a weave wave plus a bit)
const BEAD_R := 15.0        # half-width of a bead laid without weaving
const PUDDLE_R := 16.0
const WET_SPAN := 110.0     # while weaving, an edge stays wetted for this much travel after the puddle touches it
const WET_SPAN_NARROW := 30.0   # on a narrow joint there's no swing to wait for, so drifting off shows quickly
const EDGE_TOL := 4.0
const WEAVE_WAVE := 110.0   # travel per full side-to-side swing on the weave guide

var path_s := PackedFloat32Array()
var path_y := PackedFloat32Array()
var path_c := PackedFloat32Array()     # joint centre at each sample, so the bead follows bends
var ripples: Array[Dictionary] = []   # {s, kind: "perfect" | "good"}
var craters: Array[float] = []        # s of filler markers that were missed
var blobs: Array[Vector2] = []        # (s, y) of stray dabs
var wet_top_s := -INF
var wet_bot_s := -INF


## Records the torch position (y) and the joint centre (c). Returns true when a new path
## sample was added.
func add_point(s: float, y: float, c: float = 0.0) -> bool:
	if path_s.size() > 0 and s - path_s[-1] < STEP:
		return false
	path_s.append(s)
	path_y.append(y)
	path_c.append(c)
	return true


## Marks the joint edges the puddle at (s, y) is touching. e = (top edge y, bottom edge y).
func wet(s: float, y: float, e: Vector2) -> void:
	if y - PUDDLE_R <= e.x + EDGE_TOL and y + PUDDLE_R >= e.x - 2.0:
		wet_top_s = s
	if y + PUDDLE_R >= e.y - EDGE_TOL and y - PUDDLE_R <= e.y + 2.0:
		wet_bot_s = s


func top_wet(s: float, span := WET_SPAN) -> bool:
	return s - wet_top_s <= span


func bot_wet(s: float, span := WET_SPAN) -> bool:
	return s - wet_bot_s <= span


## How long an edge stays wetted on a joint with this gap.
static func wet_span(gap: float) -> float:
	return WET_SPAN if needs_weave(gap) else WET_SPAN_NARROW


## Index of the first path sample at or after s.
func index_at(s: float) -> int:
	return path_s.bsearch(s)


## Top and bottom of the bead at path sample i: the torch's swing nearby (measured from
## the joint centre, so bends don't fatten it), plus the puddle.
func extents(i: int) -> Vector2:
	var s0 := path_s[i] - SPREAD
	var s1 := path_s[i] + SPREAD
	var lo := path_y[i] - path_c[i]
	var hi := lo
	var j := i - 1
	while j >= 0 and path_s[j] >= s0:
		var o := path_y[j] - path_c[j]
		lo = minf(lo, o)
		hi = maxf(hi, o)
		j -= 1
	j = i + 1
	while j < path_s.size() and path_s[j] <= s1:
		var o := path_y[j] - path_c[j]
		lo = minf(lo, o)
		hi = maxf(hi, o)
		j += 1
	return Vector2(lo - BEAD_R, hi + BEAD_R) + Vector2.ONE * path_c[i]


## Bead extents at an arbitrary s (nearest sample), or ZERO if there's no bead there.
func extents_at(s: float) -> Vector2:
	if path_s.is_empty():
		return Vector2.ZERO
	var i := clampi(index_at(s), 0, path_s.size() - 1)
	return extents(i)


## Drops everything behind `limit`.
func trim(limit: float) -> void:
	var k := index_at(limit)
	if k > 0:
		path_s = path_s.slice(k)
		path_y = path_y.slice(k)
		path_c = path_c.slice(k)
	while ripples.size() > 0 and float(ripples[0].s) < limit:
		ripples.remove_at(0)
	while craters.size() > 0 and craters[0] < limit:
		craters.remove_at(0)
	while blobs.size() > 0 and blobs[0].x < limit:
		blobs.remove_at(0)


## Side-to-side offset of the weave guide from the joint centre, for a gap of `gap` px.
## Following it wets both edges.
static func weave_offset(s: float, gap: float) -> float:
	var amp := maxf(0.0, gap * 0.5 - PUDDLE_R + 6.0)
	var ph := fposmod(s / WEAVE_WAVE + 0.25, 1.0)
	return amp * (1.0 - 4.0 * absf(ph - 0.5))


## True when a gap is wide enough to need weaving.
static func needs_weave(gap: float) -> bool:
	return gap > 2.0 * (PUDDLE_R + EDGE_TOL) - 4.0
