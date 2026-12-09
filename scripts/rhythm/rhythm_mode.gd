extends Node2D
## Endless rhythm weld: steer the torch along a wandering joint (weave through wide gaps)
## and dab filler in time with the beat. Bead quality drains on misses; the run ends at zero.

enum State { READY, PLAYING, OVER }

const LANE_W := 130.0
const LANE_SPEED := 330.0      # px/s that notes fall
const PUDDLE_R := 15.0
const SEG := 24.0              # px of travel judged at a time for fusion
const START_SPEED := 70.0
const MAX_SPEED := 230.0
const START_BPM := 72.0
const MAX_BPM := 150.0
const FIRST_BEAT := 2.0

var track := RhythmTrack.new(randi())
var judge := RhythmJudge.new()
var input := PointerInput.new()
var state := State.READY

var t := 0.0
var s := 0.0
var speed := START_SPEED
var bpm := START_BPM
var torch_x := 0.0             # offset from screen centre
var score := 0
var combo := 0
var best_combo := 0
var quality := 100.0

var _notes: Array[Dictionary] = []      # {t, done}
var _next_beat := FIRST_BEAT
var _bead: Array[Vector2] = []          # (s, x)
var _dimes: Array[Dictionary] = []      # {s, x, r, kind}
var _pops: Array[Dictionary] = []       # floating feedback text {text, color, age, x}
var _seg_start := 0.0
var _seg_min := INF
var _seg_max := -INF
var _last_lap_msg := -10.0
var _dab_anim := 0.0
var _beat_flash := 0.0
var _rng := RandomNumberGenerator.new()

var _hud: Control
var _score_lbl: Label
var _combo_lbl: Label
var _info_lbl: Label
var _quality_bar: ProgressBar
var _overlay_layer: CanvasLayer
var _overlay: Control


func _ready() -> void:
	_rng.randomize()
	input.touch_offset = Vector2.ZERO
	input.dab_pressed.connect(_on_dab)
	_build_hud()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_ready()


func _screen() -> Vector2:
	return get_viewport_rect().size


func _torch_y() -> float:
	return _screen().y * 0.66


func _cx() -> float:
	return (_screen().x - LANE_W - 40.0) * 0.5


func _layout() -> void:
	var sz := _screen()
	# Left of the note lane steers; the lane side (right) is the DAB zone for thumbs.
	input.play_rect = Rect2(0, 80, sz.x * 0.62, sz.y - 80)
	input.dab_zone = Rect2(sz.x * 0.62, 80, sz.x * 0.38, sz.y - 80)
	input.dab_enabled = true


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UIKit.theme()
	layer.add_child(_hud)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 16
	row.offset_top = 12
	row.offset_right = -16
	row.add_theme_constant_override("separation", 24)
	_hud.add_child(row)
	var menu_btn := UIKit.button("II", Vector2(64, 56), 28)
	menu_btn.pressed.connect(_quit_to_menu)
	row.add_child(menu_btn)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	_score_lbl = UIKit.label("0", 34)
	col.add_child(_score_lbl)
	_combo_lbl = UIKit.label("", 18, UIKit.ACCENT)
	col.add_child(_combo_lbl)
	var qcol := VBoxContainer.new()
	qcol.custom_minimum_size = Vector2(320, 0)
	row.add_child(qcol)
	qcol.add_child(UIKit.label("BEAD QUALITY", 14, UIKit.MUTED))
	_quality_bar = ProgressBar.new()
	_quality_bar.custom_minimum_size = Vector2(260, 18)
	_quality_bar.show_percentage = false
	_quality_bar.max_value = 100
	var fill := StyleBoxFlat.new()
	fill.bg_color = UIKit.GOOD
	fill.set_corner_radius_all(6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.2, 0.22, 0.26)
	bg.set_corner_radius_all(6)
	_quality_bar.add_theme_stylebox_override("fill", fill)
	_quality_bar.add_theme_stylebox_override("background", bg)
	qcol.add_child(_quality_bar)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_info_lbl = UIKit.label("", 16, UIKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(_info_lbl)
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 20
	add_child(_overlay_layer)


func _set_overlay(c: Control) -> void:
	if _overlay:
		_overlay.queue_free()
	_overlay = c
	if c:
		c.theme = UIKit.theme()
		_overlay_layer.add_child(c)


func _show_ready() -> void:
	var panel := UIKit.panel(28)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIKit.label("ENDLESS", 18, UIKit.ACCENT))
	box.add_child(UIKit.label("Rhythm Weld", 38))
	var how := UIKit.label(
		"• Steer the torch along the joint: move the mouse, or drag with your left thumb.\n" +
		"• Where the gap opens up, weave side to side so the puddle wets both edges.\n" +
		"• Dab filler when a note hits the ring: Space / click / right click, or tap the right side.\n" +
		"• Misses, stray dabs and drifting off the joint drain bead quality. The pace keeps rising.", 19, UIKit.TEXT)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size = Vector2(700, 0)
	box.add_child(how)
	box.add_child(UIKit.label("High score: %d" % GameState.get_high_score("rhythm"), 20, UIKit.ACCENT))
	var start := UIKit.button("Strike the arc  »", Vector2(0, 72), 28)
	start.pressed.connect(_start)
	box.add_child(start)
	_set_overlay(UIKit.overlay(panel))


func _start() -> void:
	_set_overlay(null)
	state = State.PLAYING
	Sfx.loop("arc", true, -16.0)


func _quit_to_menu() -> void:
	Sfx.stop_all_loops()
	GameState.goto("res://scenes/main_menu.tscn")


func _game_over() -> void:
	state = State.OVER
	Sfx.stop_all_loops()
	Sfx.play("miss", -2.0, 0.7)
	var is_best := GameState.record_high_score("rhythm", score)
	var panel := UIKit.panel(28)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIKit.label("BEAD FAILED", 18, UIKit.BAD, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.label("%d" % score, 56, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	if is_best:
		box.add_child(UIKit.label("New high score!", 22, UIKit.GOOD, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		box.add_child(UIKit.label("High score: %d" % GameState.get_high_score("rhythm"), 20, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.label("Best combo %d · %.1f m of weld · reached %d BPM" % [best_combo, s / 1000.0, int(bpm)], 18, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var retry := UIKit.button("Weld again", Vector2(220, 64))
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	buttons.add_child(retry)
	var menu := UIKit.button("Menu", Vector2(180, 64))
	menu.pressed.connect(_quit_to_menu)
	buttons.add_child(menu)
	_set_overlay(UIKit.overlay(panel))


# --- input ----------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		_quit_to_menu()
		return
	if state != State.PLAYING:
		return
	# With a mouse, the cursor steers and any click dabs.
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and mb.position.y > 80:
			_on_dab()
			get_viewport().set_input_as_handled()
		return
	if input.handle(event):
		get_viewport().set_input_as_handled()


func _on_dab() -> void:
	if state != State.PLAYING:
		return
	_dab_anim = 1.0
	var best: Dictionary = {}
	var best_off := INF
	for n in _notes:
		if n.done:
			continue
		var off: float = absf(float(n.t) - t)
		if off < best_off:
			best_off = off
			best = n
	var result := RhythmJudge.MISS
	if not best.is_empty() and best_off <= RhythmJudge.GOOD_WINDOW:
		result = judge.judge(best_off)
	if result == RhythmJudge.MISS:
		# Stray dab: a blob of filler where it wasn't wanted.
		combo = 0
		quality -= 5.0
		_dimes.append({"s": s, "x": torch_x, "r": PUDDLE_R * 1.35, "kind": "blob"})
		_pop("BLOB", UIKit.BAD)
		Sfx.play("clunk", -6.0)
		return
	best.done = true
	combo += 1
	best_combo = maxi(best_combo, combo)
	var mult := RhythmJudge.multiplier(combo)
	if result == RhythmJudge.PERFECT:
		score += 100 * mult
		quality = minf(100.0, quality + 2.0)
		_pop("PERFECT", UIKit.GOOD)
		Sfx.play("perfect", -10.0)
	else:
		score += 50 * mult
		quality = minf(100.0, quality + 0.5)
		_pop("GOOD", UIKit.ACCENT)
		Sfx.play("good", -10.0)
	Sfx.play("dab", -8.0, _rng.randf_range(0.9, 1.1))
	_dimes.append({"s": s, "x": torch_x, "r": PUDDLE_R + 3.0, "kind": "perfect" if result == RhythmJudge.PERFECT else "good"})


func _pop(text: String, color: Color) -> void:
	_pops.append({"text": text, "color": color, "age": 0.0, "x": torch_x})


# --- simulation -------------------------------------------------------------------

func _process(delta: float) -> void:
	_dab_anim = maxf(0.0, _dab_anim - delta * 6.0)
	_beat_flash = maxf(0.0, _beat_flash - delta * 4.0)
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].age += delta
		if _pops[i].age > 0.8:
			_pops.remove_at(i)
	if state == State.PLAYING:
		_tick(delta)
	_update_hud()
	queue_redraw()


func _tick(delta: float) -> void:
	t += delta
	bpm = minf(MAX_BPM, START_BPM + t * 0.75)
	speed = minf(MAX_SPEED, START_SPEED + t * 1.6)
	s += speed * delta
	_steer(delta)
	_schedule_notes()
	_judge_missed_notes()
	_track_fusion()
	if quality <= 0.0:
		quality = 0.0
		_game_over()


func _steer(delta: float) -> void:
	var limit := _cx() - 20.0
	var d := input.consume_delta()
	if input.is_touch:
		if input.active:
			torch_x += d.x * 1.25
	elif input.has_hover:
		var target := input.finger_pos.x - _cx()
		torch_x = lerpf(torch_x, target, 1.0 - exp(-18.0 * delta))
	var k := Input.get_axis("ui_left", "ui_right")
	torch_x += k * 320.0 * delta
	torch_x = clampf(torch_x, -limit, limit)
	if _bead.is_empty() or s - _bead[-1].x > 3.0:
		_bead.append(Vector2(s, torch_x))


func _schedule_notes() -> void:
	var lead := _torch_y() / LANE_SPEED + 0.2
	while _next_beat < t + lead:
		_notes.append({"t": _next_beat, "done": false, "ticked": false})
		var interval := 60.0 / bpm
		# After a while, sprinkle in some quick double-dabs.
		if t > 35.0 and _rng.randf() < 0.18:
			_notes.append({"t": _next_beat + interval * 0.5, "done": false, "ticked": false})
		_next_beat += interval
	for n in _notes:
		if not n.ticked and t >= float(n.t):
			n.ticked = true
			_beat_flash = 1.0
			Sfx.play("tick", -14.0)


func _judge_missed_notes() -> void:
	for i in range(_notes.size() - 1, -1, -1):
		var n := _notes[i]
		if not n.done and t - float(n.t) > RhythmJudge.GOOD_WINDOW:
			n.done = true
			combo = 0
			quality -= 8.0
			_pop("MISS", UIKit.BAD)
			Sfx.play("miss", -8.0)
		if n.done and t - float(n.t) > 1.0:
			_notes.remove_at(i)


func _track_fusion() -> void:
	_seg_min = minf(_seg_min, torch_x)
	_seg_max = maxf(_seg_max, torch_x)
	if s - _seg_start < SEG:
		return
	var e := track.edges_at(_seg_start + SEG * 0.5)
	var left_ok := _seg_min - PUDDLE_R <= e.x + 4.0 and _seg_max + PUDDLE_R >= e.x - 2.0
	var right_ok := _seg_max + PUDDLE_R >= e.y - 4.0 and _seg_min - PUDDLE_R <= e.y + 2.0
	var mult := RhythmJudge.multiplier(combo)
	if left_ok and right_ok:
		score += 5 * mult
		quality = minf(100.0, quality + 0.3)
	elif left_ok or right_ok:
		quality -= 1.2
		if t - _last_lap_msg > 1.0:
			_last_lap_msg = t
			_pop("WEAVE!" if e.y - e.x > 40.0 else "COLD LAP", UIKit.ACCENT)
	else:
		quality -= 2.5
		if t - _last_lap_msg > 1.0:
			_last_lap_msg = t
			_pop("OFF THE JOINT", UIKit.BAD)
	_seg_start += SEG
	_seg_min = INF
	_seg_max = -INF


func _update_hud() -> void:
	_score_lbl.text = str(score)
	var mult := RhythmJudge.multiplier(combo)
	_combo_lbl.text = ("Combo %d · x%d" % [combo, mult]) if combo > 0 else ""
	_quality_bar.value = quality
	var fill := _quality_bar.get_theme_stylebox("fill") as StyleBoxFlat
	fill.bg_color = UIKit.GOOD if quality > 50 else (UIKit.ACCENT if quality > 25 else UIKit.BAD)
	_info_lbl.text = "%d BPM\nBest %d" % [int(bpm), GameState.get_high_score("rhythm")]


# --- drawing ---------------------------------------------------------------------

func _row_y(world_s: float) -> float:
	return _torch_y() - (world_s - s)


func _draw() -> void:
	var sz := _screen()
	var cx := _cx()
	var ty := _torch_y()
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.02, 0.025))
	# Plates either side of the joint.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var edge_l := PackedVector2Array()
	var edge_r := PackedVector2Array()
	var y := -20.0
	while y <= sz.y + 20.0:
		var e := track.edges_at(s + (ty - y))
		left.append(Vector2(cx + e.x, y))
		right.append(Vector2(cx + e.y, y))
		y += 8.0
	edge_l = left.duplicate()
	edge_r = right.duplicate()
	left.append(Vector2(0, sz.y + 20))
	left.append(Vector2(0, -20))
	right.append(Vector2(sz.x - LANE_W - 40, sz.y + 20))
	right.append(Vector2(sz.x - LANE_W - 40, -20))
	right.reverse()
	draw_colored_polygon(left, Color(0.27, 0.29, 0.33))
	draw_colored_polygon(right, Color(0.27, 0.29, 0.33))
	_draw_speckles(cx, ty, sz)
	draw_polyline(edge_l, Color(0.72, 0.74, 0.78), 5.0)
	draw_polyline(edge_r, Color(0.72, 0.74, 0.78), 5.0)
	# Weave hint for upcoming wide gap.
	var ahead := track.gap_at(s + 160.0)
	if ahead > 40.0 and state == State.PLAYING:
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(cx + track.center_at(s + 160.0) - 60, ty - 170), "<<  WEAVE  >>", HORIZONTAL_ALIGNMENT_CENTER, 120, 22, Color(1, 0.8, 0.4, 0.8))
	# Heat tint and bead behind the torch.
	for b in _bead:
		var by := _row_y(b.x)
		if by < ty - 5 or by > sz.y + 40:
			continue
		draw_circle(Vector2(cx + b.y, by), PUDDLE_R * 1.9, Color(0.45, 0.3, 0.55, 0.06))
	for b in _bead:
		var by := _row_y(b.x)
		if by < ty - 5 or by > sz.y + 40:
			continue
		draw_circle(Vector2(cx + b.y, by), PUDDLE_R * 0.75, Color(0.45, 0.45, 0.48))
	for d in _dimes:
		var dy := _row_y(d.s)
		if dy > sz.y + 40:
			continue
		var p := Vector2(cx + float(d.x), dy)
		var r: float = d.r
		var base := Color(0.84, 0.80, 0.70)
		if d.kind == "good":
			base = Color(0.76, 0.74, 0.70)
		elif d.kind == "blob":
			base = Color(0.55, 0.55, 0.57)
		draw_circle(p, r, base.darkened(0.3))
		draw_circle(p + Vector2(0, -1.5), r * 0.86, base)
		draw_arc(p, r * 0.93, 0, TAU, 28, base.darkened(0.5), 2.0)
		draw_arc(p + Vector2(-r * 0.15, -r * 0.2), r * 0.55, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.45), 2.5)
	_trim_offscreen(sz)
	# Puddle and arc glow.
	var tp := Vector2(cx + torch_x, ty)
	var flicker := 0.9 + 0.1 * sin(t * 53.0) * sin(t * 31.0)
	var pulse := 1.0 + 0.12 * _beat_flash
	for k in 7:
		draw_circle(tp, (24.0 + k * 22.0) * flicker * pulse, Color(1.0, 0.55, 0.2, 0.05))
	draw_circle(tp, PUDDLE_R * pulse, Color(1.0, 0.62, 0.25))
	draw_circle(tp, PUDDLE_R * 0.75 * pulse, Color(1.0, 0.86, 0.55))
	draw_circle(tp + Vector2(-3, -3), PUDDLE_R * 0.35, Color(1, 1, 0.92))
	# Torch (leans back, behind the direction of travel) and filler rod (in front).
	var cup := tp + Vector2(20, 20)
	draw_line(cup, cup + Vector2(120, 70), Color(0.08, 0.08, 0.09), 26.0)
	draw_line(cup, cup + Vector2(120, 70), Color(0.2, 0.2, 0.22), 18.0)
	draw_circle(cup, 16.0, Color(0.88, 0.58, 0.48))
	draw_circle(cup, 8.0, Color(0.3, 0.25, 0.25))
	var tip := tp + Vector2(-10, -34).lerp(Vector2(-4, -12), _dab_anim)
	draw_line(tip, tip + Vector2(-70, -160), Color(0.82, 0.58, 0.35), 4.0)
	_draw_lane(sz, ty)
	_draw_pops(cx, ty)


func _draw_speckles(cx: float, ty: float, sz: Vector2) -> void:
	# Mill-scale blotches that scroll with the plates, so motion is readable.
	var band := 60.0
	var first := floorf((s - (sz.y - ty) - 40.0) / band)
	var last := ceilf((s + ty + 40.0) / band)
	for k in range(int(first), int(last) + 1):
		var h := hash(k)
		for j in 3:
			var hx := float((h >> (j * 8)) & 255) / 255.0
			var x := lerpf(20.0, sz.x - LANE_W - 60.0, hx)
			var y := _row_y(k * band + j * 20.0)
			var e := track.edges_at(k * band + j * 20.0)
			if x > cx + e.x - 10 and x < cx + e.y + 10:
				continue
			draw_circle(Vector2(x, y), 6.0 + j * 3.0, Color(0.21, 0.22, 0.26))


func _trim_offscreen(sz: Vector2) -> void:
	var limit := s - (sz.y - _torch_y()) - 60.0
	while _bead.size() > 0 and _bead[0].x < limit:
		_bead.remove_at(0)
	while _dimes.size() > 0 and float(_dimes[0].s) < limit:
		_dimes.remove_at(0)


func _draw_lane(sz: Vector2, ty: float) -> void:
	var x0 := sz.x - LANE_W - 20.0
	var lane := Rect2(x0, 0, LANE_W, sz.y)
	draw_rect(lane, Color(0.08, 0.09, 0.11, 0.9))
	draw_line(Vector2(x0, 0), Vector2(x0, sz.y), Color(1, 1, 1, 0.08), 2.0)
	var c := Vector2(x0 + LANE_W * 0.5, ty)
	draw_circle(c, 34.0, Color(0.91, 0.64, 0.24, 0.12 + 0.35 * _beat_flash))
	draw_arc(c, 34.0, 0, TAU, 40, UIKit.ACCENT, 4.0, true)
	for n in _notes:
		var ny: float = ty - (float(n.t) - t) * LANE_SPEED
		if ny < -30 or ny > sz.y + 30:
			continue
		if n.done:
			continue
		draw_circle(Vector2(c.x, ny), 22.0, Color(0.82, 0.58, 0.35))
		draw_circle(Vector2(c.x, ny), 14.0, Color(0.95, 0.75, 0.5))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(x0, sz.y - 24), "DAB", HORIZONTAL_ALIGNMENT_CENTER, LANE_W, 24, UIKit.MUTED)


func _draw_pops(cx: float, ty: float) -> void:
	var font := ThemeDB.fallback_font
	for p in _pops:
		var a := 1.0 - float(p.age) / 0.8
		var col: Color = p.color
		col.a = a
		var pos := Vector2(cx + float(p.x) - 120, ty - 50 - float(p.age) * 60.0)
		draw_string_outline(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, 240, 28, 6, Color(0, 0, 0, a))
		draw_string(font, pos, p.text, HORIZONTAL_ALIGNMENT_CENTER, 240, 28, col)
