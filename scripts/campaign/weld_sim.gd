class_name WeldSim
extends RefCounted
## TIG weld along a straight joint on the x axis (centreline at y = 0), in millimetres.
## The joint is split into samples every SAMPLE mm. Each sample tracks heat, how far the
## puddle reached on each side (fusion at the toes), and how much filler landed there.

const SAMPLE := 0.5
const HEAT_IN := 1.45         # heat per second at the torch centre
const COOL := 0.6             # fraction of heat lost per second
const HEAT_SIGMA := 1.5       # mm, spread of the arc's heat along the joint
const MELT := 0.5             # heat needed for a molten puddle
const OVERHEAT := 1.4         # beyond this: wide bead, heavy heat tint
const BURN := 1.8             # beyond this: burn-through
const DAB_VOLUME := 3.0       # fill units per dab (target fill is 1.0 per sample)
const DAB_SIGMA := 1.0        # mm, spread of a dab along the joint
const STRIKE_RANGE := 9.0     # mm from the centreline where the arc can be struck
# Input buffering, so a jerky mouse or a thumb skipping on glass doesn't wreck the puddle.
const FOLLOW_TIME := 0.12     # s, along the joint the torch eases toward the pointer over about this long
const FOLLOW_TIME_Y := 0.03   # s, across the joint it follows almost directly, so weaving still works
const MAX_TRAVEL := 10.0      # mm/s, fastest the torch travels along the joint while the arc is on (good travel is ~2)
const JUMP_DIST := 8.0        # mm: if the pointer stays this far ahead or behind the torch...
const JUMP_TIME := 0.12       # s: ...for this long, it's a deliberate move, so the torch goes straight there
const POOL_TIME := 0.25       # s: the puddle is a blob of molten metal with its own heat, so it
                              # grows and shrinks over about this long instead of jumping with the torch
const DAB_MIN_LOCAL := MELT   # metal right under the arc must be molten for a dab to take

var length: float
var n: int
var heat := PackedFloat32Array()
var max_heat := PackedFloat32Array()
var fill := PackedFloat32Array()
var left_cov := PackedFloat32Array()   # most negative y the puddle reached (lower = better)
var right_cov := PackedFloat32Array()  # most positive y the puddle reached
var burned := PackedByteArray()

var dimes: Array[Dictionary] = []      # {pos: Vector2, r: float, heat: float}
var cold_dabs := 0
var arc_time := 0.0

var arc_on := false
var torch := Vector2.ZERO
var puddle_heat := 0.0          # heat of the metal under the arc: drives fusion, dabs and the HUD
var puddle_radius := 0.0
var shown_radius := 0.0         # the puddle as drawn (same as puddle_radius)
var local_heat := 0.0           # heat of the metal right under the arc this instant
var _far_time := 0.0


func _init(p_length: float) -> void:
	length = p_length
	n = int(round(length / SAMPLE)) + 1
	heat.resize(n)
	heat.fill(0.0)
	max_heat.resize(n)
	max_heat.fill(0.0)
	fill.resize(n)
	fill.fill(0.0)
	left_cov.resize(n)
	left_cov.fill(INF)
	right_cov.resize(n)
	right_cov.fill(-INF)
	burned.resize(n)
	burned.fill(0)


func can_strike(p: Vector2) -> bool:
	return absf(p.y) <= STRIKE_RANGE and p.x >= -2.0 and p.x <= length + 2.0


## Advance by dt with the pointer at `aim`. While the arc stays on, the torch follows the
## pointer smoothly and no faster than MAX_TRAVEL, so a sudden jump in the input becomes a
## short, quick move rather than a teleport onto cold metal.
func step(dt: float, want_arc: bool, aim: Vector2) -> void:
	var p := aim
	if arc_on and want_arc and dt > 0.0:
		_far_time = _far_time + dt if absf(aim.x - torch.x) > JUMP_DIST else 0.0
		if _far_time <= JUMP_TIME:
			var ex := lerpf(torch.x, aim.x, 1.0 - exp(-dt / FOLLOW_TIME))
			var step_x := clampf(ex - torch.x, -MAX_TRAVEL * dt, MAX_TRAVEL * dt)
			p = Vector2(torch.x + step_x, lerpf(torch.y, aim.y, 1.0 - exp(-dt / FOLLOW_TIME_Y)))
	else:
		_far_time = 0.0
	torch = p
	var was_on := arc_on
	arc_on = want_arc and can_strike(p)
	if arc_on:
		arc_time += dt
		# Heat goes in less efficiently when the torch is off the joint.
		var eff := clampf(1.0 - maxf(0.0, absf(p.y) - 2.0) / 7.0, 0.2, 1.0)
		var i0 := maxi(0, int((p.x - HEAT_SIGMA * 4.0) / SAMPLE))
		var i1 := mini(n - 1, int((p.x + HEAT_SIGMA * 4.0) / SAMPLE) + 1)
		for i in range(i0, i1 + 1):
			var dx := i * SAMPLE - p.x
			heat[i] += HEAT_IN * eff * exp(-dx * dx / (2.0 * HEAT_SIGMA * HEAT_SIGMA)) * dt
	var k := exp(-COOL * dt)
	for i in n:
		heat[i] *= k
	local_heat = heat_at(p.x) if arc_on else 0.0
	if arc_on and was_on:
		puddle_heat = lerpf(puddle_heat, local_heat, 1.0 - exp(-dt / POOL_TIME))
	else:
		puddle_heat = local_heat
	puddle_radius = radius_for_heat(puddle_heat) if arc_on else 0.0
	shown_radius = puddle_radius
	# Fusion only reaches as far as the metal under the arc is actually melting.
	var fuse_r := minf(puddle_radius, radius_for_heat(local_heat))
	if fuse_r > 0.0:
		var r := fuse_r
		var i0 := maxi(0, int(ceil((p.x - r) / SAMPLE)))
		var i1 := mini(n - 1, int(floor((p.x + r) / SAMPLE)))
		for i in range(i0, i1 + 1):
			var dx := i * SAMPLE - p.x
			var half := sqrt(maxf(0.0, r * r - dx * dx))
			left_cov[i] = minf(left_cov[i], p.y - half)
			right_cov[i] = maxf(right_cov[i], p.y + half)
	for i in range(maxi(0, int((p.x - 6.0) / SAMPLE)), mini(n, int((p.x + 6.0) / SAMPLE) + 1)):
		max_heat[i] = maxf(max_heat[i], heat[i])
		if heat[i] > BURN and absf(p.y) < 3.0:
			burned[i] = 1


static func radius_for_heat(h: float) -> float:
	if h < MELT:
		return 0.0
	return clampf(2.0 + (h - MELT) * 6.0, 0.0, 6.5)


func heat_at(x: float) -> float:
	var f := clampf(x / SAMPLE, 0.0, n - 1.0)
	var i := int(f)
	var j := mini(i + 1, n - 1)
	return lerpf(heat[i], heat[j], f - i)


func is_molten() -> bool:
	return arc_on and puddle_radius > 0.0 and local_heat >= DAB_MIN_LOCAL


## Dab the filler rod into the puddle. Returns false for a cold dab (rod sticks).
func dab() -> bool:
	if not is_molten():
		cold_dabs += 1
		return false
	var p := torch
	var i0 := maxi(0, int((p.x - DAB_SIGMA * 4.0) / SAMPLE))
	var i1 := mini(n - 1, int((p.x + DAB_SIGMA * 4.0) / SAMPLE) + 1)
	var weights: Array[float] = []
	var total := 0.0
	for i in range(i0, i1 + 1):
		var dx := i * SAMPLE - p.x
		var w := exp(-dx * dx / (2.0 * DAB_SIGMA * DAB_SIGMA))
		weights.append(w)
		total += w
	if total > 0.0:
		for k in weights.size():
			fill[i0 + k] += DAB_VOLUME * weights[k] / total
	dimes.append({"pos": p, "r": puddle_radius, "heat": puddle_heat})
	return true


## How much of the weldable length (ignoring run-on/run-off margins) has been fused at all.
func progress(margin: float) -> float:
	var i0 := int(margin / SAMPLE)
	var i1 := n - 1 - i0
	var done := 0
	for i in range(i0, i1 + 1):
		if right_cov[i] > left_cov[i]:
			done += 1
	return float(done) / float(i1 - i0 + 1)
