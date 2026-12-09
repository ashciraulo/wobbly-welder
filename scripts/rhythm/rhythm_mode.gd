extends Node2D
## Endless weld, side-on: the joint scrolls in from the left toward the torch on the right.
## Filler markers sit on the joint where metal is needed (closer together where the gap is
## wide, irregular otherwise); dab as each one reaches the weld pool.
## Steer up/down to follow the joint (weave through wide gaps). Bead quality drains on
## misses; the run ends at zero.

enum State { READY, PLAYING, OVER }

const DabButton := preload("res://scripts/campaign/campaign_level.gd").DabButton
const PUDDLE_R := 15.0
const SEG := 24.0              # px of travel judged at a time for fusion
const START_SPEED := 110.0
const MAX_SPEED := 300.0
const FIRST_MARK := 520.0       # px of joint before the first filler marker

var track := RhythmTrack.new(randi())
var judge := RhythmJudge.new()
var input := PointerInput.new()
var state := State.READY

var t := 0.0
var s := 0.0
var speed := START_SPEED
var base_speed := START_SPEED
var perfect_dabs := 0
var torch_x := 0.0             # sideways offset of the torch from the screen centre line (vertical on screen)
var score := 0
var combo := 0
var best_combo := 0
var quality := 100.0

var _notes: Array[Dictionary] = []      # {t, done}
var _next_mark := FIRST_MARK
var _speed_noise := FastNoiseLite.new()
var _bead: Array[Vector2] = []          # (s, x)
var _dimes: Array[Dictionary] = []      # {s, x, r, kind}
var _pops: Array[Dictionary] = []       # floating feedback text {text, color, age, x}
var _seg_start := 0.0
var _seg_min := INF
var _seg_max := -INF
var _last_lap_msg := -10.0
var _dab_anim := 0.0
var _hit_flash := 0.0
var _rng := RandomNumberGenerator.new()

var _hud: Control
var _score_lbl: Label
var _menu_btn: Control
var _combo_lbl: Label
var _quality: HudWidgets.RingGauge
var _dist: HudWidgets.RingGauge
var _overlay_layer: CanvasLayer
var _overlay: Control
var _dab_button: Control


func _ready() -> void:
	_rng.randomize()
	track.amp_scale = 0.6
	_speed_noise.seed = _rng.randi()
	_speed_noise.frequency = 0.01
	input.touch_offset = Vector2.ZERO
	input.dab_pressed.connect(_on_dab)
	_add_vignette()
	_build_hud()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_ready()


func _screen() -> Vector2:
	return get_viewport_rect().size


func _torch_sx() -> float:
	return _screen().x * 0.72


func _cy() -> float:
	return _screen().y * 0.56


## Screen x of a point on the joint `world_s` along it. Ahead of the torch is to the left.
func _col_x(world_s: float) -> float:
	return _torch_sx() - (world_s - s)


func _layout() -> void:
	var sz := _screen()
	# Right side steers the torch; the left thumb dabs.
	input.play_rect = Rect2(sz.x * 0.4, 0, sz.x * 0.6, sz.y)
	input.dab_zone = Rect2(0, 100, sz.x * 0.4, sz.y - 100)
	input.dab_enabled = true


func _add_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.1, 0.03, 0.2, 0.75))
	g.add_point(0.55, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 1.05)
	var rect := TextureRect.new()
	rect.texture = tex
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UIKit.theme()
	layer.add_child(_hud)
	var menu_btn := HudWidgets.IconButton.new("pause", 70.0, UIKit.PURPLE)
	menu_btn.position = Vector2(14, 8)
	menu_btn.pressed.connect(_quit_to_menu)
	_hud.add_child(menu_btn)
	_menu_btn = menu_btn
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	col.offset_left = -200
	col.offset_right = 200
	col.offset_top = 4
	col.add_theme_constant_override("separation", -6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(col)
	_score_lbl = UIKit.title("0", 56, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_score_lbl)
	_combo_lbl = UIKit.title("", 24, UIKit.PINK, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(_combo_lbl)
	var gauges := HBoxContainer.new()
	gauges.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	gauges.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	gauges.offset_top = 6
	gauges.offset_right = -14
	gauges.add_theme_constant_override("separation", 8)
	gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(gauges)
	_quality = HudWidgets.RingGauge.new("QUALITY", UIKit.LIME, 84.0)
	gauges.add_child(_quality)
	_dist = HudWidgets.RingGauge.new("WELDED", UIKit.YELLOW, 84.0)
	gauges.add_child(_dist)
	_dab_button = DabButton.new()
	_dab_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_dab_button.offset_left = 20
	_dab_button.offset_top = -230
	_dab_button.offset_right = 230
	_dab_button.offset_bottom = -20
	_dab_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_dab_button)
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
	var panel := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.TEAL))
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.add_child(UIKit.title("ENDLESS MODE", 20, Color.WHITE))
	box.add_child(badge)
	box.add_child(UIKit.title("ENDLESS WELD", 60, UIKit.YELLOW))
	var tips := [
		["STEER", "Follow the joint: move the mouse up and down, or drag with your right thumb.", UIKit.BLUE],
		["WEAVE", "Where the gap opens up, swing side to side to wet both edges.", UIKit.PURPLE],
		["DAB", "Filler markers sit on the joint. Dab as each one reaches the weld pool: Space, click, or DAB with your left thumb.", UIKit.ORANGE],
		["SURVIVE", "Missed spots, extra blobs and drifting drain bead quality. Travel speed keeps creeping up!", UIKit.PINK],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for tip in tips:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UIKit.pill_box(tip[2]))
		chip.add_child(UIKit.title(tip[0], 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		chip.custom_minimum_size = Vector2(120, 0)
		grid.add_child(chip)
		var l := UIKit.label(tip[1], 19, UIKit.CREAM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)
		grid.add_child(l)
	box.add_child(UIKit.title("HIGH SCORE  %d" % GameState.get_high_score("rhythm"), 26, UIKit.TEAL))
	var start := UIKit.button("STRIKE THE ARC!", Vector2(0, 84), 36, UIKit.LIME)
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
	var panel := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIKit.title("BEAD FAILED!", 48, UIKit.RED, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.title("%d" % score, 96, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	if is_best:
		var nb := PanelContainer.new()
		nb.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.PINK))
		nb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		nb.add_child(UIKit.title("NEW HIGH SCORE!", 24, Color.WHITE))
		box.add_child(nb)
	else:
		box.add_child(UIKit.title("HIGH SCORE  %d" % GameState.get_high_score("rhythm"), 24, UIKit.TEAL, HORIZONTAL_ALIGNMENT_CENTER))
	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 12)
	box.add_child(stats)
	for st in [["BEST COMBO", str(best_combo), UIKit.ORANGE], ["WELDED", "%.1f m" % (s / 1000.0), UIKit.BLUE], ["PERFECT DABS", str(perfect_dabs), UIKit.PURPLE]]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UIKit.pill_box(st[2]))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.add_child(UIKit.title(st[0], 15, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UIKit.title(st[1], 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		chip.add_child(v)
		chip.custom_minimum_size = Vector2(170, 0)
		stats.add_child(chip)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var retry := UIKit.button("WELD AGAIN", Vector2(240, 80), 30, UIKit.LIME)
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	buttons.add_child(retry)
	var menu := UIKit.button("MENU", Vector2(180, 80), 30, UIKit.PURPLE)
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
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and not _menu_btn.get_global_rect().has_point(mb.position):
			_on_dab()
			get_viewport().set_input_as_handled()
		return
	if input.handle(event):
		get_viewport().set_input_as_handled()


func _on_dab() -> void:
	if state != State.PLAYING:
		return
	_dab_anim = 1.0
	_dab_button.flash()
	var best: Dictionary = {}
	var best_off := INF
	for n in _notes:
		if n.done:
			continue
		var off: float = absf(float(n.s) - s) / speed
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
	_hit_flash = 1.0
	if result == RhythmJudge.PERFECT:
		perfect_dabs += 1
		score += 100 * mult
		quality = minf(100.0, quality + 2.0)
		_pop("PERFECT!", UIKit.LIME)
		Sfx.play("perfect", -10.0)
	else:
		score += 50 * mult
		quality = minf(100.0, quality + 0.5)
		_pop("GOOD", UIKit.YELLOW)
		Sfx.play("good", -10.0)
	Sfx.play("dab", -8.0, _rng.randf_range(0.9, 1.1))
	_dimes.append({"s": s, "x": torch_x, "r": PUDDLE_R + 3.0, "kind": "perfect" if result == RhythmJudge.PERFECT else "good"})


func _pop(text: String, color: Color) -> void:
	_pops.append({"text": text, "color": color, "age": 0.0, "x": torch_x})


# --- simulation -------------------------------------------------------------------

func _process(delta: float) -> void:
	_dab_anim = maxf(0.0, _dab_anim - delta * 6.0)
	_hit_flash = maxf(0.0, _hit_flash - delta * 4.0)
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
	# Travel speed creeps up, and surges/eases a little so timing never settles into a beat.
	base_speed = minf(MAX_SPEED, START_SPEED + t * 1.8)
	speed = base_speed * (1.0 + 0.22 * _speed_noise.get_noise_1d(t * 40.0))
	s += speed * delta
	_steer(delta)
	_schedule_notes()
	_judge_missed_notes()
	_track_fusion()
	if quality <= 0.0:
		quality = 0.0
		_game_over()


func _steer(delta: float) -> void:
	var limit := _screen().y * 0.5 - 70.0
	var d := input.consume_delta()
	if input.is_touch:
		if input.active:
			torch_x += d.y * 1.25
	elif input.has_hover:
		var target := input.finger_pos.y - _cy()
		torch_x = lerpf(torch_x, target, 1.0 - exp(-18.0 * delta))
	var k := Input.get_axis("ui_up", "ui_down")
	torch_x += k * 320.0 * delta
	torch_x = clampf(torch_x, -limit, limit)
	if _bead.is_empty() or s - _bead[-1].x > 3.0:
		_bead.append(Vector2(s, torch_x))


func _schedule_notes() -> void:
	# Filler markers live on the joint itself. Wide gaps need more metal, so markers bunch up
	# there; elsewhere the spacing wanders so the timing stays unpredictable.
	var ahead := s + _torch_sx() + 60.0
	while _next_mark < ahead:
		_notes.append({"s": _next_mark, "done": false})
		var gap := track.gap_at(_next_mark)
		var wide := clampf((gap - RhythmTrack.NARROW) / (RhythmTrack.WIDE - RhythmTrack.NARROW), 0.0, 1.0)
		var spacing := lerpf(78.0, 40.0, wide) * _rng.randf_range(0.65, 1.5)
		if wide < 0.2 and _rng.randf() < 0.12:
			spacing += _rng.randf_range(60.0, 160.0)   # a stretch that needs no filler
		_next_mark += spacing


func _judge_missed_notes() -> void:
	for i in range(_notes.size() - 1, -1, -1):
		var n := _notes[i]
		if not n.done and (s - float(n.s)) / speed > RhythmJudge.GOOD_WINDOW:
			n.done = true
			combo = 0
			quality -= 8.0
			_pop("MISS", UIKit.BAD)
			Sfx.play("miss", -8.0)
		if n.done and s - float(n.s) > 200.0:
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
	_combo_lbl.text = ("COMBO %d   x%d" % [combo, mult]) if combo > 0 else ""
	_quality.value = quality / 100.0
	_quality.center_text = "%d%%" % roundi(quality)
	_quality.color = UIKit.LIME if quality > 50 else (UIKit.ORANGE if quality > 25 else UIKit.RED)
	_dist.value = fmod(s / 1000.0, 1.0)
	_dist.center_text = "%.1fm" % (s / 1000.0)


# --- drawing ---------------------------------------------------------------------

const INK := Color("1a1030")
const PLATE_W := 250.0     # px from the joint edge to the far plate edge
const CLEAN_W := 120.0     # wire-wheeled band
const BEVEL_W := 20.0      # ground bevel band


func _draw() -> void:
	var sz := _screen()
	var cy := _cy()
	var tx := _torch_sx()
	_draw_table(sz)
	# Plates, built from bands following the joint: bevel, cleaned zone, mill scale.
	var xs := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var bots := PackedFloat32Array()
	var x := -24.0
	while x <= sz.x + 24.0:
		var e := track.edges_at(s + (tx - x))
		xs.append(x)
		tops.append(cy + e.x)
		bots.append(cy + e.y)
		x += 8.0
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0))
	for side in [-1.0, 1.0]:
		var edge := tops if side < 0 else bots
		_band(xs, edge, side, 0.0, PLATE_W + 6.0, Color(0.02, 0.0, 0.1, 0.45), Vector2(4, 6))
		_band(xs, edge, side, 0.0, PLATE_W + 3.0, INK)
		_band(xs, edge, side, 0.0, PLATE_W, Color("3a4150"))
		_band(xs, edge, side, 0.0, CLEAN_W, Color("aeb5c4"))
		_band(xs, edge, side, 0.0, BEVEL_W, Color("e9edf4"))
		_band(xs, edge, side, BEVEL_W - 2.0, BEVEL_W, Color("c3c9d6"))
	# Dark gap between the plates.
	var gap_poly := PackedVector2Array()
	for i in xs.size():
		gap_poly.append(Vector2(xs[i], tops[i]))
	for i in range(xs.size() - 1, -1, -1):
		gap_poly.append(Vector2(xs[i], bots[i]))
	draw_colored_polygon(gap_poly, Color(0.03, 0.02, 0.06))
	_draw_speckles(sz)
	# Weave hint for an upcoming wide gap.
	var ahead_s := s + 220.0
	if track.gap_at(ahead_s) > 40.0 and state == State.PLAYING:
		var wob := sin(t * 10.0) * 10.0
		UIKit.draw_text(self, Vector2(tx - 220 - 120, cy + track.center_at(ahead_s) - 64 + wob), "WEAVE!", 34, UIKit.PINK, HORIZONTAL_ALIGNMENT_CENTER, 240, 10)
	# Heat tint, fused track and stack of dimes trailing behind the torch (to the right).
	for b in _bead:
		var bx := _col_x(b.x)
		if bx < tx - 5 or bx > sz.x + 40:
			continue
		draw_circle(Vector2(bx, cy + b.y), PUDDLE_R * 2.4, Color(0.86, 0.72, 0.40, 0.10))
		draw_circle(Vector2(bx, cy + b.y), PUDDLE_R * 1.6, Color(0.52, 0.30, 0.55, 0.10))
	for b in _bead:
		var bx := _col_x(b.x)
		if bx < tx - 5 or bx > sz.x + 40:
			continue
		draw_circle(Vector2(bx, cy + b.y), PUDDLE_R * 0.8, Color(0.55, 0.55, 0.58))
	for d in _dimes:
		var dx := _col_x(d.s)
		if dx > sz.x + 40:
			continue
		var p := Vector2(dx, cy + float(d.x))
		var r: float = d.r
		var base := Color(0.80, 0.81, 0.83)
		var rim := Color(0.80, 0.62, 0.36)
		if d.kind == "good":
			base = Color(0.72, 0.73, 0.75)
		elif d.kind == "blob":
			base = Color(0.56, 0.56, 0.58)
			rim = Color(0.35, 0.35, 0.40)
		draw_circle(p, r, rim.darkened(0.2))
		draw_circle(p + Vector2(-1.0, 0), r * 0.88, base.darkened(0.12))
		draw_circle(p + Vector2(-2.5, 0), r * 0.62, base)
		draw_arc(p, r * 0.94, -PI * 0.5, PI * 0.5, 20, base.darkened(0.5), 2.0)
		draw_arc(p + Vector2(-r * 0.1, -r * 0.2), r * 0.5, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.55), 2.5)
	_trim_offscreen(sz)
	# Auto-darkening helmet tint, then the bright stuff on top.
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.02, 0.16, 0.38))
	_draw_notes(sz, cy, tx)
	var tp := Vector2(tx, cy + torch_x)
	var flicker := 0.9 + 0.1 * sin(t * 53.0) * sin(t * 31.0)
	var pulse := 1.0 + 0.15 * _hit_flash
	for k in 7:
		draw_circle(tp, (24.0 + k * 22.0) * flicker * pulse, Color(1.0, 0.55, 0.2, 0.06))
	draw_arc(tp, 34.0 * pulse, 0, TAU, 40, INK, 10.0, true)
	draw_arc(tp, 34.0 * pulse, 0, TAU, 40, Color(UIKit.YELLOW, 0.6 + 0.4 * _hit_flash), 5.0, true)
	draw_circle(tp, PUDDLE_R * pulse, Color(1.0, 0.62, 0.25))
	draw_circle(tp, PUDDLE_R * 0.78 * pulse, Color(1.0, 0.86, 0.55))
	draw_circle(tp + Vector2(-3, -3), PUDDLE_R * 0.4, Color(1, 1, 0.92))
	draw_circle(tp, 4.0 * flicker, Color.WHITE)
	# Torch leans back (to the right, behind travel); filler rod feeds in from ahead (left).
	var cup := tp + Vector2(40, -24)
	GameIcons._capsule(self, cup + Vector2(10, -6), cup + Vector2(130, -80), 10.0, Color("2b2b3a"))
	GameIcons._capsule(self, cup + Vector2(92, -56), cup + Vector2(114, -70), 11.0, UIKit.PURPLE)
	draw_circle(cup, 19.0, INK)
	draw_circle(cup, 16.0, Color("f28c6a"))
	draw_circle(cup, 8.0, Color(0.3, 0.25, 0.25))
	draw_line(cup, tp, Color("d8e3ff"), 3.0)
	var tip := tp + Vector2(-36, -16).lerp(Vector2(-12, -5), _dab_anim)
	draw_line(tip, tip + Vector2(-170, -110), INK, 8.0)
	draw_line(tip, tip + Vector2(-170, -110), Color("d99a5b"), 4.0)
	_draw_pops(tp)


## A strip following the joint edge, from `d0` to `d1` px away from it on one side.
func _band(xs: PackedFloat32Array, edge: PackedFloat32Array, side: float, d0: float, d1: float, col: Color, offset := Vector2.ZERO) -> void:
	var pts := PackedVector2Array()
	for i in xs.size():
		pts.append(Vector2(xs[i], edge[i] + side * d0) + offset)
	for i in range(xs.size() - 1, -1, -1):
		pts.append(Vector2(xs[i], edge[i] + side * d1) + offset)
	draw_colored_polygon(pts, col)


func _draw_table(sz: Vector2) -> void:
	# Same blue fixture table as the campaign, scrolling with travel.
	draw_rect(Rect2(Vector2.ZERO, sz), Color("2e4a7d"))
	var step := 110.0
	var off := fmod(s, step)
	var y := 30.0
	while y < sz.y + step:
		var x := -step + off
		while x < sz.x + step:
			draw_circle(Vector2(x, y + 2.5), 15.0, Color("3d5f99"))
			draw_circle(Vector2(x, y), 14.0, Color("16244a"))
			x += step
		y += step


func _draw_notes(sz: Vector2, cy: float, tx: float) -> void:
	var palette := [UIKit.PINK, UIKit.YELLOW, UIKit.TEAL, UIKit.ORANGE]
	for n in _notes:
		if n.done:
			continue
		var nx := _col_x(float(n.s))
		if nx < -40 or nx > tx + 60:
			continue
		var ny := cy + track.center_at(float(n.s))
		var col: Color = palette[int(float(n.s) / 7.0) % palette.size()]
		var p := Vector2(nx, ny)
		var near := clampf(1.0 - absf(nx - tx) / 120.0, 0.0, 1.0)
		var r := 13.0 + 6.0 * near
		draw_circle(p, r + 12.0, Color(col, 0.18 + 0.25 * near))
		draw_circle(p, r + 4.0, UIKit.INK)
		draw_circle(p + Vector2(0, 3), r, col.darkened(0.35))
		draw_circle(p, r, col)
		draw_circle(p + Vector2(-r * 0.3, -r * 0.35), r * 0.35, Color(1, 1, 1, 0.55))


func _draw_speckles(sz: Vector2) -> void:
	# Rust and scale blotches on the uncleaned part of the plates, scrolling with travel.
	var tx := _torch_sx()
	var cy := _cy()
	var band := 50.0
	var first := floorf((s - (sz.x - tx) - 60.0) / band)
	var last := ceilf((s + tx + 60.0) / band)
	for k in range(int(first), int(last) + 1):
		var h := hash(k)
		for j in 4:
			var hv := float((h >> (j * 7)) & 127) / 127.0
			var ws := k * band + j * 13.0
			var e := track.edges_at(ws)
			var side := -1.0 if j % 2 == 0 else 1.0
			var d := lerpf(CLEAN_W + 14.0, PLATE_W - 14.0, hv)
			var y := cy + (e.x - d if side < 0 else e.y + d)
			var col := Color("8a4a22") if (h >> (j + 20)) & 1 == 0 else Color("2c313d")
			draw_circle(Vector2(_col_x(ws), y), 4.0 + (h >> (j * 3)) % 6, Color(col, 0.45))


func _trim_offscreen(sz: Vector2) -> void:
	var limit := s - (sz.x - _torch_sx()) - 60.0
	while _bead.size() > 0 and _bead[0].x < limit:
		_bead.remove_at(0)
	while _dimes.size() > 0 and float(_dimes[0].s) < limit:
		_dimes.remove_at(0)


func _draw_pops(tp: Vector2) -> void:
	for i in _pops.size():
		var p := _pops[i]
		var a := 1.0 - float(p.age) / 0.8
		var col: Color = p.color
		col.a = a
		var grow := 1.0 + 0.4 * maxf(0.0, 1.0 - float(p.age) * 6.0)
		var pos := Vector2(tp.x - 260, tp.y - 60 - float(p.age) * 70.0 - (_pops.size() - 1 - i) * 38.0)
		UIKit.draw_text(self, pos, p.text, int(34 * grow), col, HORIZONTAL_ALIGNMENT_CENTER, 320, 10)
