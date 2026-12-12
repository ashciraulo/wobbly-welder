class_name Bot
extends RefCounted
## A scripted welder for tests and tuning: travels at a set speed with a set dab interval,
## weave and aim offset, ramping speed up for aluminium heat soak, and easing off the arc
## through gusts on draughty jobs.

## With `wobble` > 0 the torch wanders like in the game, and the bot steers against the drift
## it saw a human reaction time ago, slightly under-correcting.
static func run(lv: Dictionary, speed: float, dab_every: float, weave: float, aim: float, ramp: float, wobble := 0.0) -> Dictionary:
	var w := WeldSim.new(lv.plate_length)
	w.configure(lv)
	w.wobble = wobble
	w.seed_wobble(int(lv.seed) + 7)
	var seen: Array[Vector2] = []
	const LAG := 15   # frames, ~0.25 s
	var draft := Draft.new(float(lv.draft), int(lv.seed))
	var dt := 1.0 / 60.0
	var x := 0.0
	var t := 0.0
	var next_dab := 0.6
	for i in 40:
		w.step(dt, true, Vector2(x, aim))
	var guard := 0
	while x < w.length and guard < 60 * 300:
		guard += 1
		draft.update(dt)
		w.draft = draft.offset()
		if draft.level > 0.15:
			w.step(dt, false, Vector2(x, aim))
			next_dab = t + 0.5
			t += dt
			continue
		var extra := maxf(0.0, w.gap_at(x) - 1.5)
		var y := aim + sin(t * 3.0) * (weave + extra * 0.6)
		seen.append(w.drift)
		var fix := seen[maxi(0, seen.size() - 1 - LAG)] * 0.85 if wobble > 0.0 else Vector2.ZERO
		w.step(dt, true, Vector2(x, y) - fix)
		t += dt
		if t >= next_dab and w.is_molten():
			w.dab()
			next_dab = t + dab_every / LevelDefs.fill_target_at(lv, x)
		x += speed * (1.0 + ramp * x / w.length) * dt
	for i in 240:
		w.step(dt, false, Vector2(x, aim))
	var m: Dictionary = lv.max_score
	var secs := [CampaignScoring._weld(lv, w, m.weld)]
	if m.has("gas"):
		secs.append(CampaignScoring._gas(lv, w, m.gas))
	var sc := 0
	var mx := 0
	var notes := []
	for s in secs:
		sc += int(s.score)
		mx += int(s.max)
		notes.append_array(s.notes)
	return {"frac": float(sc) / mx, "speed": speed, "dab": dab_every, "weave": weave, "aim": aim, "ramp": ramp, "notes": notes, "sim": w}
