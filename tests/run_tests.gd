extends SceneTree
## Headless logic tests. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd

var failures := 0

## A scripted welder's settings that 3-star each job's weld: [speed, dab interval, weave, aim, speed ramp].
## Found with tests/tune_levels.gd.
const WINNING := {
	"l10_ss_v": [2.6, 0.45, 3.0, 0.0, 0.0],
	"l11_al_lap": [3.0, 0.45, 0.0, 2.0, 0.4],
	"l12_al_v": [2.3, 0.55, 3.0, 0.0, 0.4],
	"l13_ss_wavy": [2.6, 0.45, 2.0, 0.0, 0.0],
	"l14_paint": [2.0, 0.55, 1.0, 0.0, 0.0],
	"l15_draft": [2.0, 0.55, 0.0, 0.0, 0.0],
	"l16_draft_al": [2.6, 0.45, 0.0, 2.0, 0.0],
	"l17_draft_tee": [1.7, 0.80, 0.0, 1.0, 0.0],
	"l18_ti_sheet": [3.5, 0.45, 0.0, 0.0, 0.0],
	"l19_ti_v": [2.0, 0.68, 0.0, 0.0, 0.0],
	"l1_vbutt": [2.0, 0.68, 0.0, 0.0, 0.0],
	"l20_ti_lap": [2.6, 0.45, 0.0, 2.0, 0.0],
	"l21_ti_gap": [2.0, 0.55, 1.0, 0.0, 0.0],
	"l22_ti_draft": [1.4, 0.80, 0.0, 0.5, 0.0],
	"l23_steve": [2.6, 0.68, 2.0, 0.0, 0.0],
	"l2_vbutt_8": [1.4, 0.80, 3.0, 0.0, 0.0],
	"l3_sheet": [2.6, 0.45, 3.0, 0.0, 0.0],
	"l4_lap": [2.0, 0.68, 0.0, 2.0, 0.0],
	"l5_tee": [1.4, 0.80, 0.0, 1.0, 0.0],
	"l6_wide": [1.4, 0.80, 2.0, 0.0, 0.0],
	"l7_taper": [2.0, 0.55, 1.0, 0.0, 0.0],
	"l8_rusty": [2.0, 0.80, 2.0, 0.0, 0.0],
	"l9_ss_sheet": [3.5, 0.45, 0.0, 0.0, 0.0],
}


func _init() -> void:
	test_bevel_reaches_line()
	test_end_on_bevel()
	test_clean_tools()
	test_good_weld_scores_three_stars()
	test_sloppy_weld_scores_lower()
	test_job2_weldable()
	test_cold_dab()
	test_input_skip()
	test_torch_wander()
	test_endless_ramp()
	test_two_thumbs()
	test_rhythm_track()
	test_endless_weave()
	test_music()
	test_every_job_winnable()
	test_job_variations()
	test_titanium_gas()
	test_draught()
	test_unlocks_and_levels()
	print("\n%s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		failures += 1


func make_plates(level: Dictionary) -> Array:
	var a := PlateSurface.new(level.plate_length, level.plate_width, true, level, 1)
	var b := PlateSurface.new(level.plate_length, level.plate_width, false, level, 2)
	a.add_oil_spot(Vector2(30, 6), 3.0)
	b.add_oil_spot(Vector2(70, 8), 3.0)
	return [a, b]


func perfect_prep(level: Dictionary, plates: Array) -> void:
	var r := 2.5
	for p: PlateSurface in plates:
		var y := p.bevel_target - r
		for pass_i in 8:
			var x := -3.0
			while x < p.length + 3.0:
				p.grind(Vector2(x, y), r, 1.0 / 60.0)
				x += 40.0 / 60.0
		# Wire wheel the zone in strips, then acetone and wipe everything.
		for strip in range(0, 18, 3):
			for pass_i in 3:
				var x := 0.0
				while x < p.length:
					p.wire_wheel(Vector2(x, strip + 1.5), 3.5, 1.0 / 60.0)
					x += 30.0 / 60.0
		var t := 0.0
		for strip in range(0, 18, 3):
			var x := 0.0
			while x < p.length:
				p.spray(Vector2(x, strip + 1.5), 4.0, t)
				p.wipe(Vector2(x, strip + 1.5), 4.0, 0.2, t)
				x += 2.0
				t += 0.01


func run_weld(w: WeldSim, speed: float, dab_every: float, wobble: float) -> void:
	var dt := 1.0 / 60.0
	var x := 0.0
	var t := 0.0
	var next_dab := 0.6
	# Hold the arc to form a puddle first.
	for i in 40:
		w.step(dt, true, Vector2(x, 0))
	while x < w.length:
		var y := sin(t * 3.0) * wobble
		w.step(dt, true, Vector2(x, y))
		t += dt
		if t >= next_dab:
			w.dab()
			next_dab += dab_every
		x += speed * dt
	w.step(dt, false, Vector2(x, 0))


func test_bevel_reaches_line() -> void:
	print("bevel")
	var level := LevelDefs.get_level("l1_vbutt")
	var plates := make_plates(level)
	perfect_prep(level, plates)
	var p: PlateSurface = plates[0]
	check(p.bevel_coverage() > 0.95, "bevel covers the edge (%.2f)" % p.bevel_coverage())
	check(absf(p.average_bevel_angle() - 30.0) < 3.0, "average angle near 30° (%.1f)" % p.average_bevel_angle())


## Grind until the root face reaches `land`, holding the grinder at `angle_fn(t)`.
func grind_to_land(b: BevelGrind, angle_fn: Callable, land: float) -> void:
	var t := 0.0
	while b.land() > land and t < 30.0:
		b.grind(angle_fn.call(t), 1.0 / 60.0)
		t += 1.0 / 60.0


func test_end_on_bevel() -> void:
	print("end-on bevel")
	var level := LevelDefs.get_level("l1_vbutt")
	var good := BevelGrind.new(level.thickness)
	grind_to_land(good, func(_t): return 30.0, level.land)
	var fit := good.face_fit()
	check(fit.ok and absf(fit.angle - 30.0) < 1.0, "steady 30° grind gives a 30° face (%.1f°)" % fit.angle)
	check(fit.rms < 0.08, "steady grind is flat (rms %.3f mm)" % fit.rms)
	check(absf(good.land() - level.land) < 0.1, "stopping at the land leaves it (%.2f mm)" % good.land())
	var notes: Array[String] = []
	check(CampaignScoring.bevel_quality(level, good, "left", notes) > 0.95, "good bevel scores full marks")
	var wobbly := BevelGrind.new(level.thickness)
	grind_to_land(wobbly, func(t): return 40.0 if t < 2.8 else 22.0, level.land)
	var wn: Array[String] = []
	var wq := CampaignScoring.bevel_quality(level, wobbly, "left", wn)
	check(wobbly.face_fit().rms > good.face_fit().rms * 2.0, "changing the tilt mid-grind leaves facets (rms %.3f)" % wobbly.face_fit().rms)
	check(wq < 0.9 and wn.any(func(n): return "faceted" in n), "faceted bevel loses points and is called out (%.2f)" % wq)
	var deep := BevelGrind.new(level.thickness)
	grind_to_land(deep, func(_t): return 30.0, 0.5)
	var dn: Array[String] = []
	CampaignScoring.bevel_quality(level, deep, "right", dn)
	check(dn.any(func(n): return "stop sooner" in n), "grinding away the land is called out")
	var flat := BevelGrind.new(level.thickness)
	grind_to_land(flat, func(_t): return 45.0, level.land)
	var fn: Array[String] = []
	CampaignScoring.bevel_quality(level, flat, "left", fn)
	check(fn.any(func(n): return "too flat" in n), "45° bevel is called too flat")
	# Carry the bevel to the bench view and wire-wheel only the visible scale (beyond the
	# bevel): the clean zone should come out fully clean.
	var plate := PlateSurface.new(level.plate_length, level.plate_width, true, level, 3)
	plate.repaint_all()
	plate.apply_bevel(good.bevel_width())
	var y := good.bevel_width() + 1.0
	while y < level.clean_zone + 3.0:
		for pass_i in 3:
			var x := 0.0
			while x < plate.length:
				plate.wire_wheel(Vector2(x, y), WorkpieceView.WHEEL_R, 1.0 / 60.0)
				x += 0.5
		y += 2.0
	check(plate.zone_cleanliness() > 0.98, "no hidden scale left under the bevel (%.2f)" % plate.zone_cleanliness())
	var knife := BevelGrind.new(level.thickness)
	grind_to_land(knife, func(_t): return 30.0, 0.0)
	var kn: Array[String] = []
	check(CampaignScoring.bevel_quality(level, knife, "left", kn) < 0.72 and kn.any(func(n): return "knife edge" in n), "a knife-edge root costs the whole land score")
	check(absf(good.bevel_width() - LevelDefs.bevel_target_width(level)) < 0.2, "bevel width on top matches the target (%.2f mm)" % good.bevel_width())


func test_clean_tools() -> void:
	print("clean")
	var level := LevelDefs.get_level("l1_vbutt")
	var plates := make_plates(level)
	var p: PlateSurface = plates[0]
	check(p.zone_cleanliness() < 0.05, "starts dirty")
	check(p.oil_remaining() > 0.99, "starts oily")
	p.wipe(Vector2(30, 6), 4.0, 1.0, 0.0)
	check(p.oil_remaining() > 0.99, "dry rag does nothing")
	perfect_prep(level, plates)
	check(p.zone_cleanliness() > 0.95, "wire wheel cleans zone (%.2f)" % p.zone_cleanliness())
	check(p.oil_remaining() < 0.05, "acetone + rag removes oil (%.2f)" % p.oil_remaining())


func test_good_weld_scores_three_stars() -> void:
	print("good weld")
	var level := LevelDefs.get_level("l1_vbutt")
	var plates := make_plates(level)
	perfect_prep(level, plates)
	var w := WeldSim.new(level.plate_length)
	run_weld(w, 2.2, 0.68, 0.0)
	var res := CampaignScoring.score(level, plates, w)
	for s in res.sections:
		print("    %s %d/%d %s" % [s.name, s.score, s.max, s.notes])
	check(res.stars == 3, "3 stars (%d / %d)" % [res.score, res.max])


func test_job2_weldable() -> void:
	print("job 2")
	var level := LevelDefs.get_level("l2_vbutt_8")
	var plates := make_plates(level)
	perfect_prep(level, plates)
	var bevels := [BevelGrind.new(level.thickness), BevelGrind.new(level.thickness)]
	for b in bevels:
		grind_to_land(b, func(_t): return level.bevel_angle, level.land)
	var w := WeldSim.new(level.plate_length)
	run_weld(w, 1.9, 0.62, 1.2)
	var res := CampaignScoring.score(level, plates, w, bevels)
	for sec in res.sections:
		print("    %s %d/%d %s" % [sec.name, sec.score, sec.max, sec.notes])
	check(res.stars == 3, "job 2 can be welded for 3 stars with a small weave (%d / %d)" % [res.score, res.max])


func test_sloppy_weld_scores_lower() -> void:
	print("sloppy weld")
	var level := LevelDefs.get_level("l1_vbutt")
	var plates := make_plates(level)
	var w := WeldSim.new(level.plate_length)
	run_weld(w, 5.0, 1.2, 2.5)
	var res := CampaignScoring.score(level, plates, w)
	for s in res.sections:
		print("    %s %d/%d %s" % [s.name, s.score, s.max, s.notes])
	check(res.stars <= 1, "no prep + fast sloppy weld <= 1 star (%d)" % res.score)
	var w2 := WeldSim.new(level.plate_length)
	run_weld(w2, 0.8, 0.68, 0.0)
	var heat_sec: Dictionary = CampaignScoring.score(level, plates, w2).sections[2]
	check(heat_sec.notes.any(func(n): return "overheated" in n), "slow travel overheats")


func test_cold_dab() -> void:
	print("cold dab")
	var w := WeldSim.new(50.0)
	check(not w.dab(), "dab with no arc is cold")
	for i in 60:
		w.step(1.0 / 60.0, true, Vector2(10, 0))
	check(w.dab(), "dab into molten puddle works")
	check(w.cold_dabs == 1, "cold dab counted")


func test_input_skip() -> void:
	print("input skip")
	# Steady weld, then the pointer skips 8 mm ahead for a moment (a jerky mouse or a thumb
	# skipping on glass) and comes back to where the hand really is.
	var w := WeldSim.new(100.0)
	var dt := 1.0 / 60.0
	var x := 10.0
	for i in 40:
		w.step(dt, true, Vector2(x, 0))
	for i in 120:
		x += 2.2 * dt
		w.step(dt, true, Vector2(x, 0))
	var before := w.puddle_radius
	var min_r := INF
	var max_step := 0.0
	for i in 40:
		x += 2.2 * dt
		var aim := Vector2(x + (8.0 if i < 4 else 0.0), 0)
		var prev := w.torch
		w.step(dt, true, aim)
		max_step = maxf(max_step, w.torch.distance_to(prev))
		min_r = minf(min_r, w.puddle_radius)
	check(max_step <= WeldSim.MAX_TRAVEL * dt + 0.001, "torch never jumps faster than MAX_TRAVEL")
	check(min_r > before * 0.6, "puddle survives a skip (%.2f -> min %.2f mm)" % [before, min_r])
	# A shaky hand: the pointer jitters +/-1.5 mm every frame while travelling steadily.
	var wj := WeldSim.new(100.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var xj := 10.0
	for i in 60:
		wj.step(dt, true, Vector2(xj, 0))
	var rmin := INF
	var rmax := 0.0
	for i in 420:
		xj += 2.2 * dt
		wj.step(dt, true, Vector2(xj + rng.randf_range(-1.5, 1.5), rng.randf_range(-0.5, 0.5)))
		if i > 240:
			rmin = minf(rmin, wj.puddle_radius)
			rmax = maxf(rmax, wj.puddle_radius)
	check(rmax - rmin < 1.2, "a shaky hand barely changes the puddle (%.2f..%.2f mm)" % [rmin, rmax])
	# Moving the pointer well away on purpose: the torch goes there promptly, and a dab on
	# that cold metal is a cold dab (no free filler from the buffer).
	var cold_before := w.cold_dabs
	var target := Vector2(x + 30.0, 0)
	var t := 0.0
	while w.torch.distance_to(target) > 0.5 and t < 2.0:
		w.step(dt, true, target)
		t += dt
	check(t < 0.3, "a deliberate 30 mm move arrives promptly (%.2f s)" % t)
	w.dab()
	check(w.cold_dabs == cold_before + 1, "dab on metal the arc just reached is cold")
	# Weaving across the joint isn't flattened by the buffer.
	var wv := WeldSim.new(100.0)
	for i in 40:
		wv.step(dt, true, Vector2(20, 0))
	var peak := 0.0
	for i in 180:
		var tt := i * dt
		wv.step(dt, true, Vector2(20.0 + tt * 2.0, 4.0 * sin(tt * TAU * 1.5)))
		if i > 60:
			peak = maxf(peak, absf(wv.torch.y))
	check(peak > 3.4, "a 1.5 Hz +/-4 mm weave keeps most of its swing (%.2f mm)" % peak)


func test_torch_wander() -> void:
	print("torch wander")
	var dt := 1.0 / 60.0
	# Hands off: holding the pointer dead on the joint, a wobbly torch wanders off it.
	var w := WeldSim.new(200.0)
	w.wobble = 1.0
	w.seed_wobble(11)
	var worst := 0.0
	var max_step := 0.0
	var prev := Vector2.ZERO
	for i in 600:
		w.step(dt, true, Vector2(10.0 + i * dt * 2.0, 0))
		if i > 0:
			max_step = maxf(max_step, w.torch.distance_to(prev) - 2.0 * dt)
		prev = w.torch
		worst = maxf(worst, absf(w.torch.y))
	check(worst > 3.0, "left alone, the torch wanders off the joint (%.2f mm)" % worst)
	check(worst <= WeldSim.WANDER_MAX + 1.0, "but not absurdly far (%.2f mm)" % worst)
	check(max_step < 0.25, "the wander slides smoothly, no jumps (max %.3f mm/frame)" % max_step)
	# Steering back: a player who sees the torch off the joint and corrects keeps it close.
	var c := WeldSim.new(200.0)
	c.wobble = 1.0
	c.seed_wobble(11)
	var aim_y := 0.0
	var off := 0.0
	for i in 600:
		# React with a little lag, like a person: nudge the pointer against the drift.
		aim_y -= c.torch.y * 6.0 * dt
		c.step(dt, true, Vector2(10.0 + i * dt * 2.0, aim_y))
		if i > 60:
			off = maxf(off, absf(c.torch.y))
	check(off < 2.0, "steering against the drift keeps it on the joint (%.2f mm)" % off)
	# Releasing the trigger and striking again starts where you point.
	w.step(dt, false, Vector2(50, 0))
	w.step(dt, true, Vector2(50, 0))
	check(w.torch.is_equal_approx(Vector2(50, 0)), "a fresh strike starts at the pointer")
	# A steady torch (wobble 0) doesn't wander at all.
	var s := WeldSim.new(100.0)
	for i in 300:
		s.step(dt, true, Vector2(10.0 + i * dt * 2.0, 0))
	check(absf(s.torch.y) < 0.001, "wobble 0 stays put")
	# Weaving +/-4 mm without correcting: the wander never breaks the arc on its own.
	var wv := WeldSim.new(400.0)
	wv.wobble = 1.0
	wv.seed_wobble(3)
	var breaks := 0
	for i in 3600:
		var tt := i * dt
		wv.step(dt, true, Vector2(10.0 + tt, 4.0 * sin(tt * TAU)))
		if not wv.arc_on:
			breaks += 1
	check(breaks == 0, "the wander alone never puts the arc out (%d frames out)" % breaks)


func test_endless_ramp() -> void:
	print("endless ramp")
	var RM := RhythmTrack
	var at1: float = RM.base_speed_at(60.0)
	var at5: float = RM.base_speed_at(300.0)
	# The old ramp hit 218 px/s at one minute, which most players couldn't survive.
	check(at1 < 150.0, "one minute in is still comfortable (%.0f px/s)" % at1)
	check(at5 > 250.0 and at5 < 300.0, "five minutes in is near the old 1:45 top speed (%.0f px/s)" % at5)
	check(RM.base_speed_at(1000.0) == RM.MAX_SPEED, "speed tops out")


func test_rhythm_track() -> void:
	print("rhythm")
	var track := RhythmTrack.new(7)
	var prev := track.center_at(0.0)
	var max_step := 0.0
	for i in range(1, 2000):
		var c := track.center_at(i * 5.0)
		max_step = maxf(max_step, absf(c - prev))
		prev = c
	check(max_step < 7.0, "joint path is smooth (max step %.2f)" % max_step)
	var wide := 0
	for i in 2000:
		if track.gap_at(i * 5.0) > 40.0:
			wide += 1
	check(wide > 50 and wide < 1500, "has some wide sections needing a weave (%d)" % wide)
	var j := RhythmJudge.new()
	check(j.judge(0.02) == RhythmJudge.PERFECT, "20 ms early is perfect")
	check(j.judge(0.12) == RhythmJudge.GOOD, "120 ms is good")
	check(j.judge(0.3) == RhythmJudge.MISS, "300 ms is a miss")


func test_endless_weave() -> void:
	print("endless weave")
	# Widest gap, torch following the weave guide at 3 px of travel per frame.
	var gap := RhythmTrack.WIDE
	var e := Vector2(-gap * 0.5, gap * 0.5)
	var b := EndlessBead.new()
	var ok := true
	for i in 400:
		var s := i * 3.0
		b.wet(s, EndlessBead.weave_offset(s, gap), e)
		var span := EndlessBead.wet_span(gap)
		if s > EndlessBead.WEAVE_WAVE and not (b.top_wet(s, span) and b.bot_wet(s, span)):
			ok = false
	check(ok, "following the weave guide keeps both edges wetted")
	var bead_ok := true
	for i in 400:
		var s := i * 3.0
		b.add_point(s, EndlessBead.weave_offset(s, gap))
	for i in range(20, b.path_s.size() - 20):
		var ext := b.extents(i)
		if ext.x > e.x or ext.y < e.y:
			bead_ok = false
	check(bead_ok, "a weaved bead covers both edges of the widest gap")
	var straight := EndlessBead.new()
	for i in 400:
		straight.wet(i * 3.0, 0.0, e)
	check(not straight.top_wet(1200.0) and not straight.bot_wet(1200.0), "running straight down a wide gap wets neither edge")
	var narrow := EndlessBead.new()
	var ne := Vector2(-RhythmTrack.NARROW * 0.5, RhythmTrack.NARROW * 0.5)
	for i in 400:
		narrow.wet(i * 3.0, 9.0 * sin(i * 0.05), ne)
	var ns := EndlessBead.wet_span(RhythmTrack.NARROW)
	check(narrow.top_wet(1200.0, ns) and narrow.bot_wet(1200.0, ns), "a narrow gap needs no weave, with some slack for wobble")
	check(not EndlessBead.needs_weave(RhythmTrack.NARROW) and EndlessBead.needs_weave(RhythmTrack.WIDE), "weave guide only on wide gaps")
	var drift := EndlessBead.new()
	for i in 100:
		drift.wet(i * 3.0, 0.0, ne)
	for i in range(100, 120):
		drift.wet(i * 3.0, 40.0, ne)
	check(not drift.top_wet(359.0, ns), "drifting off a narrow joint shows within 30 px of travel")


func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e


func _drag(index: int, pos: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = relative
	return e


func test_two_thumbs() -> void:
	print("two thumbs (endless touch)")
	# Endless layout on a 1280x720 screen: steer on the right 60%, dab on the left.
	var p := PointerInput.new()
	p.play_rect = Rect2(512, 0, 768, 720)
	p.dab_zone = Rect2(0, 100, 512, 620)
	p.dab_enabled = true
	p.touch_offset = Vector2.ZERO
	var dabs := [0]
	p.dab_pressed.connect(func(): dabs[0] += 1)
	# Steering thumb goes down and drags 30 px.
	p.handle(_touch(0, Vector2(1000, 360), true))
	p.handle(_drag(0, Vector2(1000, 390), Vector2(0, 30)))
	check(is_equal_approx(p.consume_delta().y, 30.0), "steering drag moves the torch")
	# Dab thumb taps on the left while steering is held.
	p.handle(_touch(1, Vector2(150, 600), true))
	p.handle(_touch(1, Vector2(150, 600), false))
	check(dabs[0] == 1, "left tap dabs")
	check(p.active and p.is_touch and p.finger_pos == Vector2(1000, 390), "dab tap leaves the steering finger alone")
	check(p.consume_delta() == Vector2.ZERO, "dab tap adds no steering movement")
	# Godot's web build measures relative against the dab touch's slot, so the next
	# steering drag reports a huge bogus relative. Only the real 4 px move must count.
	p.handle(_drag(0, Vector2(1000, 394), Vector2(1000, 394) - Vector2(150, 600)))
	check(is_equal_approx(p.consume_delta().y, 4.0), "steering after a dab moves only by the real finger motion")
	# Dab finger sliding around doesn't steer either.
	p.handle(_touch(1, Vector2(160, 500), true))
	p.handle(_drag(1, Vector2(170, 300), Vector2(10, -200)))
	check(p.consume_delta() == Vector2.ZERO and p.finger_pos == Vector2(1000, 394), "dab finger drag doesn't steer")


func test_music() -> void:
	print("music")
	for track: String in MusicTracks.TRACKS:
		var stream := load(MusicTracks.TRACKS[track]) as AudioStreamOggVorbis
		check(stream != null and stream.get_length() > 45.0, "%s track loads and is a decent length" % track)


func test_every_job_winnable() -> void:
	print("every job winnable")
	for id in LevelDefs.ORDER:
		var lv := LevelDefs.get_level(id)
		check(WINNING.has(id), "%s has winning settings" % id)
		if not WINNING.has(id):
			continue
		var p: Array = WINNING[id]
		var r := Bot.run(lv, p[0], p[1], p[2], p[3], p[4])
		check(r.frac >= 0.93, "%s weld can score near full marks (%.3f)" % [id, r.frac])
		# Same settings with the wobbly torch on and a welder correcting it a reaction time late.
		var rw := Bot.run(lv, p[0], p[1], p[2], p[3], p[4], 1.0)
		check(rw.frac >= 0.86, "%s is still fair with the torch wobbling (%.3f)" % [id, rw.frac])


func test_job_variations() -> void:
	print("job variations")
	var taper := LevelDefs.get_level("l7_taper")
	check(absf(LevelDefs.gap_at(taper, 0.0) - 1.5) < 0.01 and absf(LevelDefs.gap_at(taper, 100.0) - 4.0) < 0.01, "taper gap opens from 1.5 to 4 mm")
	check(LevelDefs.fill_target_at(taper, 100.0) > LevelDefs.fill_target_at(taper, 0.0), "wider gap needs more filler")
	var wavy := LevelDefs.get_level("l13_ss_wavy")
	var lo := 99.0
	var hi := 0.0
	for x in range(0, 101):
		var g := LevelDefs.gap_at(wavy, x)
		lo = minf(lo, g)
		hi = maxf(hi, g)
	check(lo >= 1.2 - 0.01 and hi <= 3.6 + 0.01 and hi - lo > 1.2, "wavy gap wanders within its range (%.1f..%.1f)" % [lo, hi])
	# Straight down the middle of a wide gap: fuses neither toe.
	var wide := LevelDefs.get_level("l6_wide")
	var ws := WeldSim.new(wide.plate_length)
	ws.configure(wide)
	run_weld(ws, 1.4, 0.5, 0.0)
	var straight: Dictionary = CampaignScoring._weld(wide, ws, 5000)
	var woven := Bot.run(wide, 1.4, 0.8, 2.0, 0.0, 0.0)
	check(woven.frac > straight.score / 5000.0 + 0.1 and straight.notes.any(func(n): return "toe" in n), "wide gap rewards a weave (%.2f vs %.2f)" % [woven.frac, straight.score / 5000.0])
	# Lap joint: aiming at the bottom plate beats aiming at the top edge.
	var lap := LevelDefs.get_level("l4_lap")
	var low := Bot.run(lap, 2.0, 0.68, 0.0, 2.0, 0.0)
	var high := Bot.run(lap, 2.0, 0.68, 0.0, -1.0, 0.0)
	check(low.frac > high.frac + 0.1 and high.notes.any(func(n): return "edge away" in n or "wet out" in n), "lap joint wants aiming at the bottom plate (%.2f vs %.2f)" % [low.frac, high.frac])
	# Aluminium heat soak: holding the same pace overheats the far end.
	var al := LevelDefs.get_level("l12_al_v")
	var steady := Bot.run(al, 2.3, 0.55, 3.0, 0.0, 0.0)
	var ramped := Bot.run(al, 2.3, 0.55, 3.0, 0.0, 0.4)
	check(ramped.frac >= steady.frac, "aluminium rewards speeding up (%.3f vs %.3f)" % [ramped.frac, steady.frac])
	check((ramped.sim as WeldSim).base_heat > 0.2, "aluminium plate soaks up heat (%.2f)" % (ramped.sim as WeldSim).base_heat)
	# Thin sheet burns through sooner than plate.
	var sheet := LevelDefs.get_level("l3_sheet")
	var w := WeldSim.new(sheet.plate_length)
	w.configure(sheet)
	var w6 := WeldSim.new(100.0)
	w6.configure(LevelDefs.get_level("l1_vbutt"))
	check(w.burn < w6.burn and w.heat_mul > w6.heat_mul, "3 mm sheet heats faster and burns through sooner")
	# Tacks need melting in.
	var rusty := LevelDefs.get_level("l8_rusty")
	var wt := WeldSim.new(rusty.plate_length)
	wt.configure(rusty)
	var notes: Array = CampaignScoring._weld(rusty, wt, 5000).notes
	check(notes.any(func(n): return "tack" in n), "unmelted tacks are called out")
	# Paint is slower to wheel off than mill scale.
	var pp := PlateSurface.new(100, 25, false, LevelDefs.get_level("l14_paint"), 1)
	var pm := PlateSurface.new(100, 25, false, LevelDefs.get_level("l1_vbutt"), 1)
	check(pp.wire_mul < pm.wire_mul, "paint takes longer to wire wheel than mill scale")


func test_titanium_gas() -> void:
	print("titanium gas")
	var lv := LevelDefs.get_level("l19_ti_v")
	var good := Bot.run(lv, 2.0, 0.68, 0.0, 0.0, 0.0)
	var gw: WeldSim = good.sim
	var max_ox := 0.0
	for o in gw.oxid:
		max_ox = maxf(max_ox, o)
	check(max_ox < 0.16, "steady titanium weld stays silver/straw (max %.2f)" % max_ox)
	# Weld, then wave the torch off somewhere else straight away: the crater goes blue.
	var w := WeldSim.new(lv.plate_length)
	w.configure(lv)
	for i in 240:
		w.step(1.0 / 60.0, true, Vector2(30.0 + i * 0.03, 0))
	for i in 3:
		w.step(1.0 / 60.0, false, Vector2(37, 0))
	# Strike again far away: the gas follows the torch and leaves the hot crater bare.
	for i in 120:
		w.step(1.0 / 60.0, true, Vector2(80, 0))
	var crater := w.oxid[int(37.0 / WeldSim.SAMPLE)]
	check(crater > 0.06, "leaving a hot titanium crater without gas discolours it (%.2f)" % crater)
	# Same weld, but stopping in place: post-flow keeps it silver.
	var w2 := WeldSim.new(lv.plate_length)
	w2.configure(lv)
	for i in 240:
		w2.step(1.0 / 60.0, true, Vector2(30.0 + i * 0.03, 0))
	for i in 300:
		w2.step(1.0 / 60.0, false, Vector2(37.2, 0))
	var crater2 := w2.oxid[int(37.0 / WeldSim.SAMPLE)]
	check(crater2 < crater * 0.5, "post-flow protects the crater (%.2f vs %.2f)" % [crater2, crater])
	var empty := WeldSim.new(lv.plate_length)
	empty.configure(lv)
	check(CampaignScoring._gas(lv, empty, 2000).score == 0, "no gas points for a joint that was never welded")
	var res: Dictionary = CampaignScoring._gas(lv, w, 2000)
	check(res.notes.size() > 0, "gas section explains the discolouring")


func test_draught() -> void:
	print("draught")
	var lv := LevelDefs.get_level("l15_draft")
	var d := Draft.new(6.0, 3)
	var gusted := false
	for i in 60 * 20:
		d.update(1.0 / 60.0)
		gusted = gusted or d.level >= 1.0
	check(gusted and d.gusts >= 2, "gusts come and go (%d gusts in 20 s)" % d.gusts)
	var w := WeldSim.new(lv.plate_length)
	w.configure(lv)
	w.draft = Vector2(0, 6)
	for i in 300:
		w.step(1.0 / 60.0, true, Vector2(20 + i * 0.03, 0))
	var g: Dictionary = CampaignScoring._gas(lv, w, 2000)
	check(g.notes.any(func(n): return "pinholes" in n), "welding through a gust leaves porosity")
	var calm := Bot.run(lv, 2.0, 0.55, 0.0, 0.0, 0.0)
	check(calm.frac > 0.93, "waiting out the gusts keeps the weld clean (%.3f)" % calm.frac)


func test_unlocks_and_levels() -> void:
	print("levels")
	check(LevelDefs.ORDER.size() >= 20, "plenty of jobs (%d)" % LevelDefs.ORDER.size())
	for id in LevelDefs.ORDER:
		var lv := LevelDefs.get_level(id)
		var m: Dictionary = lv.max_score
		check(LevelDefs.max_total(lv) == 10000, "%s is out of 10000" % id)
		check(m.has("prep") == LevelDefs.has_prep(lv), "%s has a prep section only if it has a bevel" % id)
		check(m.has("gas") == LevelDefs.gas_matters(lv), "%s scores gas only where it matters" % id)
	check(LevelDefs.get_level("l6_wide").note[1].contains("Steve near a grinder"), "Steve's first wide gap gets the grinder note")
	var plates := make_plates(LevelDefs.get_level("l4_lap"))
	var w := WeldSim.new(100.0)
	w.configure(LevelDefs.get_level("l4_lap"))
	var res := CampaignScoring.score(LevelDefs.get_level("l4_lap"), plates, w)
	check(res.sections.size() == 2 and res.sections[0].name == "Clean", "fillet jobs skip prep scoring")
