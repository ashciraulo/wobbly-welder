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
# Wobbly hands: while the arc is on, the torch wanders off the pointer and the player has to
# keep steering it back. The drift's velocity is a smooth random walk (so it slides rather than
# shakes), with the odd lurch, and is reined in softly once it gets a long way off.
const WANDER_SPEED := 2.2     # mm/s, typical sideways drift speed at wobble 1
const WANDER_TIME := 0.9      # s, how long the drift keeps heading the same way
const WANDER_ALONG := 0.35    # drift along the joint, relative to across it
const WANDER_MAX := 7.0       # mm, beyond this the drift is reined back in
const LURCH_EVERY := Vector2(3.0, 7.0)  # s between lurches (random in this range)
const LURCH_KICK := 4.5       # mm/s sideways kick of a lurch at wobble 1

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
## How wobbly the welder's hands are (0 = rock steady). Set per job.
var wobble := 0.0
var drift := Vector2.ZERO       # where the torch has wandered to, relative to the pointer
var _drift_v := Vector2.ZERO
var _follow := Vector2.ZERO     # the smoothed pointer the torch follows before drifting
var _lurch_in := 4.0
var _rng := RandomNumberGenerator.new()

# --- Job and material settings (see configure) ---
var heat_mul := 1.0             # material + plate thickness + joint
var cool_mul := 1.0
var overheat := OVERHEAT
var burn := BURN
var soak := 0.0                 # aluminium: background heat gained per second of arc
var base_heat := 0.0            # aluminium: how warm the whole plate has got
var bias := Vector2.ONE         # how readily the puddle spreads to the top / bottom side
var gap := PackedFloat32Array() # root gap per sample, mm

# --- Shielding gas ---
const GAS_RADIUS := 4.2         # mm of cover around the cup
const POSTFLOW := 3.0           # s the gas keeps flowing where the arc stopped
const OXIDISE_RATE := 0.38      # titanium oxidation per second per unit of heat above `react`
var react := -1.0               # titanium: hotter than this and it oxidises unless covered
var trail := 0.0                # mm of trailing shield behind the cup
var draft := Vector2.ZERO       # mm the wind is pushing the gas right now (set by the level)
var gas_tracked := false        # porosity/oxidation matter on this job
var oxid := PackedFloat32Array()   # titanium oxide per sample (0 = silver)
var pores := PackedFloat32Array()  # seconds the puddle spent unshielded per sample
var gas_pos := Vector2.ZERO
var _gas_left := 0.0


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
	gap.resize(n)
	gap.fill(1.5)
	oxid.resize(n)
	oxid.fill(0.0)
	pores.resize(n)
	pores.fill(0.0)


## Set the sim up for a job: material, plate, joint, root gap and gas.
func configure(level: Dictionary) -> void:
	var mat := Materials.get_mat(level.material)
	heat_mul = LevelDefs.heat_factor(level)
	cool_mul = float(mat.cool)
	overheat = float(mat.overheat)
	burn = float(mat.burn) * LevelDefs.burn_factor(level)
	soak = float(mat.soak)
	react = float(mat.react)
	trail = float(level.trailing_shield)
	bias = LevelDefs.side_bias(level)
	gas_tracked = LevelDefs.gas_matters(level)
	for i in n:
		gap[i] = LevelDefs.gap_at(level, i * SAMPLE)
	# Tack welds: a little filler already in the joint, which still needs melting in.
	for tx in LevelDefs.tack_positions(level):
		for i in n:
			var dx := i * SAMPLE - tx
			if absf(dx) < 2.5:
				fill[i] += 0.55 * (1.0 - absf(dx) / 2.5)


## Burn-through threshold at sample i: a wide gap drops through sooner.
func burn_at(i: int) -> float:
	return burn - maxf(0.0, gap[i] - 2.0) * 0.12


func seed_wobble(seed: int) -> void:
	_rng.seed = seed
	_lurch_in = _rng.randf_range(LURCH_EVERY.x, LURCH_EVERY.y)


func can_strike(p: Vector2) -> bool:
	return absf(p.y) <= STRIKE_RANGE and p.x >= -2.0 and p.x <= length + 2.0


## Advance by dt with the pointer at `aim`. While the arc stays on, the torch follows the
## pointer smoothly and no faster than MAX_TRAVEL, so a sudden jump in the input becomes a
## short, quick move rather than a teleport onto cold metal.
func step(dt: float, want_arc: bool, aim: Vector2) -> void:
	var p := aim
	var welding := arc_on and want_arc and dt > 0.0
	if welding:
		_far_time = _far_time + dt if absf(aim.x - _follow.x) > JUMP_DIST else 0.0
		if _far_time <= JUMP_TIME:
			var ex := lerpf(_follow.x, aim.x, 1.0 - exp(-dt / FOLLOW_TIME))
			var step_x := clampf(ex - _follow.x, -MAX_TRAVEL * dt, MAX_TRAVEL * dt)
			p = Vector2(_follow.x + step_x, lerpf(_follow.y, aim.y, 1.0 - exp(-dt / FOLLOW_TIME_Y)))
		_wander(dt)
	else:
		_far_time = 0.0
		drift = Vector2.ZERO   # a fresh strike starts where you point
		_drift_v = Vector2.ZERO
	_follow = p
	if welding:
		# The wander alone never carries the torch out of arc range: only the pointer can.
		var lim := STRIKE_RANGE - 0.5
		var y := clampf(p.y + drift.y, -maxf(lim, absf(p.y)), maxf(lim, absf(p.y)))
		if y != p.y + drift.y:
			drift.y = y - p.y
			_drift_v.y = 0.0
	p += drift
	torch = p
	var was_on := arc_on
	arc_on = want_arc and can_strike(p)
	if arc_on:
		arc_time += dt
		# Heat goes in less efficiently when the torch is off the joint.
		var eff := clampf(1.0 - maxf(0.0, absf(p.y) - 2.0) / 7.0, 0.2, 1.0) * heat_mul
		# In a wide gap the arc has nothing to bite on in the middle: weave to the edges.
		var g := gap_at(p.x)
		if g > 2.2 and absf(p.y) < g * 0.5 - 0.6:
			eff *= 0.6
		var i0 := maxi(0, int((p.x - HEAT_SIGMA * 4.0) / SAMPLE))
		var i1 := mini(n - 1, int((p.x + HEAT_SIGMA * 4.0) / SAMPLE) + 1)
		for i in range(i0, i1 + 1):
			var dx := i * SAMPLE - p.x
			heat[i] += HEAT_IN * eff * exp(-dx * dx / (2.0 * HEAT_SIGMA * HEAT_SIGMA)) * dt
	var k := exp(-COOL * cool_mul * dt)
	if soak > 0.0:
		base_heat = minf(base_heat + soak * dt, 0.42) if arc_on else maxf(0.0, base_heat - 0.02 * dt)
		var b := base_heat * (1.0 - k)
		for i in n:
			heat[i] = heat[i] * k + b
	else:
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
			left_cov[i] = minf(left_cov[i], p.y - half * bias.x)
			right_cov[i] = maxf(right_cov[i], p.y + half * bias.y)
	for i in range(maxi(0, int((p.x - 6.0) / SAMPLE)), mini(n, int((p.x + 6.0) / SAMPLE) + 1)):
		max_heat[i] = maxf(max_heat[i], heat[i])
		if heat[i] > burn_at(i) and absf(p.y) < 3.0:
			burned[i] = 1
	if gas_tracked:
		_gas_step(dt)


## Shielding gas: follows the cup while the arc is on, then keeps flowing where it stopped
## for POSTFLOW seconds. The draught pushes it off the weld. An unshielded puddle gets
## porosity; unshielded hot titanium oxidises.
func _gas_step(dt: float) -> void:
	if arc_on:
		gas_pos = torch
		_gas_left = POSTFLOW
	else:
		_gas_left -= dt
	if arc_on and puddle_radius > 0.0 and not is_covered(torch):
		var i := clampi(int(round(torch.x / SAMPLE)), 0, n - 1)
		pores[i] += dt
	if react > 0.0:
		for i in n:
			var h := heat[i]
			if h > react and not is_covered(Vector2(i * SAMPLE, 0.0)):
				oxid[i] += (h - react) * OXIDISE_RATE * dt


func gas_active() -> bool:
	return arc_on or _gas_left > 0.0


## Is the shielding gas covering point p right now?
func is_covered(p: Vector2) -> bool:
	if not gas_active():
		return false
	# With the arc off you hold the cup down close over the crater, so a gust shifts the
	# post-flow gas less.
	var c := gas_pos + draft * (1.0 if arc_on else 0.5)
	var r := GAS_RADIUS * (1.0 if arc_on else 0.85)
	if p.distance_squared_to(c) <= r * r:
		return true
	return trail > 0.0 and arc_on and p.x <= c.x and p.x >= c.x - trail and absf(p.y - c.y) <= r * 0.8


func gap_at(x: float) -> float:
	var i := clampi(int(round(x / SAMPLE)), 0, n - 1)
	return gap[i]


## Is the torch's own puddle out in the wind right now?
func puddle_exposed() -> bool:
	return gas_tracked and arc_on and not is_covered(torch)


## Advance the torch's wander: a smooth random walk in velocity (Ornstein-Uhlenbeck), so it
## slides off steadily in one direction for a while, plus an occasional lurch.
func _wander(dt: float) -> void:
	if wobble <= 0.0:
		drift = Vector2.ZERO
		return
	var k := exp(-dt / WANDER_TIME)
	var sigma := WANDER_SPEED * wobble * sqrt(1.0 - k * k)
	_drift_v = _drift_v * k + Vector2(_rng.randfn() * WANDER_ALONG, _rng.randfn()) * sigma
	_lurch_in -= dt
	if _lurch_in <= 0.0:
		_lurch_in = _rng.randf_range(LURCH_EVERY.x, LURCH_EVERY.y)
		# Lurch away from the joint if already off it, otherwise either way.
		var side := signf(drift.y) if absf(drift.y) > 1.0 else (1.0 if _rng.randf() < 0.5 else -1.0)
		_drift_v.y += side * LURCH_KICK * wobble
	drift += _drift_v * dt
	# Rein it in once it's far off (the welder's hand isn't *that* bad).
	var lim := Vector2(WANDER_MAX * WANDER_ALONG, WANDER_MAX)
	for a in 2:
		var over := absf(drift[a]) - lim[a]
		if over > 0.0:
			drift[a] -= signf(drift[a]) * over * minf(1.0, dt * 4.0)
			if signf(_drift_v[a]) == signf(drift[a]):
				_drift_v[a] *= exp(-dt * 6.0)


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
