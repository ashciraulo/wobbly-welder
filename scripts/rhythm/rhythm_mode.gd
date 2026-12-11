extends Node2D
## Endless weld, side-on: the joint scrolls in from the left toward the torch on the right.
## Filler markers sit on the joint where metal is needed, irregularly spaced; dab as each
## one reaches the weld pool.
## Steer up/down to follow the joint (weave through wide gaps, following the guide).
## Bead quality drains on misses; the run ends at zero.
##
## Drawing is split so little is redrawn each frame: the table and the plates are drawn
## once per chunk of joint and just slide along; the bead redraws only the chunk being
## welded; the torch, markers and effects are the only things drawn every frame.

enum State { READY, PLAYING, OVER }

const DabButton := preload("res://scripts/campaign/campaign_level.gd").DabButton
const PUDDLE_R := EndlessBead.PUDDLE_R
const SEG := 24.0              # px of travel judged at a time for fusion
const CHUNK := 440.0           # px of joint per pre-drawn chunk
const HOLE_STEP := 110.0       # fixture table hole pitch
const START_SPEED := RhythmTrack.START_SPEED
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
var bead := EndlessBead.new()
var _seg_quality := {}                  # segment index -> 0 fused, 1 one edge (cold lap), 2 off the joint
var _pops: Array[Dictionary] = []       # floating feedback text {text, color, age, x}
var _seg_start := 0.0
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
var _table: Node2D
var _ground_layer: Node2D
var _ground_detail_layer: Node2D
var _bead_layer: Node2D
var _bead_detail_layer: Node2D
var _tint: Node2D
var _fx: Node2D
var _chunks := {}                       # chunk index -> {ground, bead}


func _ready() -> void:
	_rng.randomize()
	Music.play("endless")
	track.amp_scale = 0.6
	_speed_noise.seed = _rng.randi()
	_speed_noise.frequency = 0.01
	input.touch_offset = Vector2.ZERO
	input.dab_pressed.connect(_on_dab)
	_table = Painter.new(_draw_table)
	add_child(_table)
	_ground_layer = Node2D.new()
	add_child(_ground_layer)
	_ground_detail_layer = Node2D.new()
	add_child(_ground_detail_layer)
	_tint = Painter.new(_draw_tint)
	add_child(_tint)
	_bead_layer = Node2D.new()
	add_child(_bead_layer)
	_bead_detail_layer = Node2D.new()
	add_child(_bead_detail_layer)
	_fx = Painter.new(_draw_fx)
	add_child(_fx)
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
	# Everything pre-drawn depends on the screen size.
	for k in _chunks.keys():
		_free_chunk(k)
	if _table:
		_table.queue_redraw()
		_tint.queue_redraw()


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
		bead.blobs.append(Vector2(s, torch_x))
		_dirty_bead(s)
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
	bead.ripples.append({"s": s, "kind": "perfect" if result == RhythmJudge.PERFECT else "good"})
	_dirty_bead(s)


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
	_sync_chunks()
	_update_hud()
	_fx.queue_redraw()


func _tick(delta: float) -> void:
	t += delta
	# Travel speed creeps up, and surges/eases a little so timing never settles into a beat.
	# Wide gaps slow you down, as weaving does for a real welder.
	base_speed = RhythmTrack.base_speed_at(t)
	var wide := smoothstep(RhythmTrack.NARROW + 8.0, RhythmTrack.WIDE, track.gap_at(s))
	speed = base_speed * (1.0 + 0.22 * _speed_noise.get_noise_1d(t * 40.0)) * lerpf(1.0, 0.5, wide)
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
	if Perf.autopilot:
		_autopilot(delta)
	torch_x = clampf(torch_x, -limit, limit)
	if bead.add_point(s, torch_x, track.center_at(s)):
		_dirty_bead(s)


## Debug only: follow the joint (and the weave guide) and dab on time.
func _autopilot(delta: float) -> void:
	var g := track.gap_at(s)
	var target := track.center_at(s)
	if EndlessBead.needs_weave(g):
		target += EndlessBead.weave_offset(s, g)
	torch_x = lerpf(torch_x, target, 1.0 - exp(-30.0 * delta))
	for n in _notes:
		if not n.done and float(n.s) - s < maxf(speed * 0.02, speed * delta * 0.6):
			_on_dab()
			break


func _schedule_notes() -> void:
	# Filler markers live on the joint itself, with irregular spacing so the timing stays
	# unpredictable. Wide gaps keep them a little sparser so there's time to weave.
	var ahead := s + _torch_sx() + 60.0
	while _next_mark < ahead:
		_notes.append({"s": _next_mark, "done": false})
		var gap := track.gap_at(_next_mark)
		var wide := clampf((gap - RhythmTrack.NARROW) / (RhythmTrack.WIDE - RhythmTrack.NARROW), 0.0, 1.0)
		var spacing := lerpf(78.0, 66.0, wide) * _rng.randf_range(0.65, 1.5)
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
			bead.craters.append(float(n.s))
			_dirty_bead(float(n.s))
			_pop("MISS", UIKit.BAD)
			Sfx.play("miss", -8.0)
		if n.done and s - float(n.s) > 200.0:
			_notes.remove_at(i)


func _track_fusion() -> void:
	bead.wet(s, torch_x, track.edges_at(s))
	if s - _seg_start < SEG:
		return
	var mid := _seg_start + SEG * 0.5
	var e := track.edges_at(mid)
	var span := EndlessBead.wet_span(e.y - e.x)
	var top_ok := bead.top_wet(s, span)
	var bot_ok := bead.bot_wet(s, span)
	var mult := RhythmJudge.multiplier(combo)
	var q := 0
	if top_ok and bot_ok:
		score += 5 * mult
		quality = minf(100.0, quality + 0.3)
	elif top_ok or bot_ok:
		q = 1
		# Skipping the weave on a wide gap costs more than a small wobble on a narrow one.
		quality -= 2.0 if EndlessBead.needs_weave(e.y - e.x) else 1.2
		if t - _last_lap_msg > 1.0:
			_last_lap_msg = t
			_pop("WEAVE!" if EndlessBead.needs_weave(e.y - e.x) else "COLD LAP", UIKit.ACCENT)
	else:
		q = 2
		quality -= 2.5
		if t - _last_lap_msg > 1.0:
			_last_lap_msg = t
			_pop("OFF THE JOINT", UIKit.BAD)
	_seg_quality[int(floorf(mid / SEG))] = q
	_dirty_bead(mid)
	_seg_start += SEG


func _update_hud() -> void:
	_score_lbl.text = str(score)
	var mult := RhythmJudge.multiplier(combo)
	_combo_lbl.text = ("COMBO %d   x%d" % [combo, mult]) if combo > 0 else ""
	_quality.value = quality / 100.0
	_quality.center_text = "%d%%" % roundi(quality)
	_quality.color = UIKit.LIME if quality > 50 else (UIKit.ORANGE if quality > 25 else UIKit.RED)
	_dist.value = fmod(s / 1000.0, 1.0)
	_dist.center_text = "%.1fm" % (s / 1000.0)


# --- chunks -------------------------------------------------------------------------

func _sync_chunks() -> void:
	var sz := _screen()
	var tx := _torch_sx()
	var cy := _cy()
	var k0 := floori((s - (sz.x - tx) - 60.0) / CHUNK)
	var k1 := floori((s + tx + 60.0) / CHUNK)
	for k in _chunks.keys():
		if k < k0 or k > k1:
			_free_chunk(k)
	for k in range(k0, k1 + 1):
		if not _chunks.has(k):
			var g := Painter.new(_draw_ground, k * CHUNK)
			var b := Painter.new(_draw_bead, k * CHUNK)
			var gd := Painter.new(_draw_ground_detail, k * CHUNK)
			var bd := Painter.new(_draw_bead_detail, k * CHUNK)
			_ground_layer.add_child(g)
			_ground_detail_layer.add_child(gd)
			_bead_layer.add_child(b)
			_bead_detail_layer.add_child(bd)
			_chunks[k] = [g, gd, b, bd]
		var pos := Vector2(tx - (k * CHUNK - s), cy)
		for node in _chunks[k]:
			node.position = pos
	_table.position = Vector2(tx + fposmod(s, HOLE_STEP), 0.0)
	var limit := s - (sz.x - tx) - 80.0
	bead.trim(limit)
	var old_seg := int(floorf(limit / SEG))
	for key in _seg_quality.keys():
		if key < old_seg:
			_seg_quality.erase(key)


func _free_chunk(k: int) -> void:
	for node in _chunks[k]:
		node.queue_free()
	_chunks.erase(k)


## The bead around `ws` changed: redraw the chunks it shows in.
func _dirty_bead(ws: float) -> void:
	var k0 := floori((ws - EndlessBead.SPREAD - 24.0) / CHUNK)
	var k1 := floori((ws + EndlessBead.SPREAD + 24.0) / CHUNK)
	for k in range(k0, k1 + 1):
		if _chunks.has(k):
			_chunks[k][2].queue_redraw()
			_chunks[k][3].queue_redraw()


# --- drawing ---------------------------------------------------------------------

const INK := Color("1a1030")
const PLATE_W := 250.0     # px from the joint edge to the far plate edge
const CLEAN_W := 120.0     # wire-wheeled band
const BEVEL_W := 20.0      # ground bevel band
const EDGE_STEP := 8.0     # px of travel between plate outline samples


## The blue fixture table, same as the campaign's. Drawn once; slides as you travel.
func _draw_table(ci: Painter) -> void:
	var sz := _screen()
	var tx := _torch_sx()
	ci.draw_rect(Rect2(-tx - HOLE_STEP * 2.0, 0, sz.x + HOLE_STEP * 4.0, sz.y), Color("2e4a7d"))
	var j0 := -int(ceilf((sz.x - tx) / HOLE_STEP)) - 1
	var j1 := int(ceilf(tx / HOLE_STEP)) + 2
	var y := 30.0
	while y < sz.y + HOLE_STEP:
		for j in range(j0, j1 + 1):
			var p := Vector2(-j * HOLE_STEP, y)
			ci.draw_circle(p + Vector2(0, 2.5), 15.0, Color("3d5f99"))
			ci.draw_circle(p, 14.0, Color("16244a"))
		y += HOLE_STEP


## One chunk of both plates, the gap and the weave guide. Local x = -(ws - s0), y from the
## screen's centre line.
func _draw_ground(ci: Painter) -> void:
	var s0 := ci.s0
	var xs := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var bots := PackedFloat32Array()
	var ws := s0 - EDGE_STEP
	while ws <= s0 + CHUNK + EDGE_STEP + 0.1:
		var e := track.edges_at(ws)
		xs.append(-(ws - s0))
		tops.append(e.x)
		bots.append(e.y)
		ws += EDGE_STEP
	# Drop shadow only over this chunk's own span, so neighbours don't double it up.
	var inner := xs.slice(1, xs.size() - 1)
	var shadow := Color(0.02, 0.0, 0.1, 0.45)
	var t_in := tops.slice(1, tops.size() - 1)
	var b_in := bots.slice(1, bots.size() - 1)
	DrawUtil.strip_flat(ci, DrawUtil.shifted(inner, 4.0), DrawUtil.shifted(t_in, 6.0 - PLATE_W - 6.0), DrawUtil.shifted(t_in, 6.0), shadow)
	DrawUtil.strip_flat(ci, DrawUtil.shifted(inner, 4.0), DrawUtil.shifted(b_in, 6.0), DrawUtil.shifted(b_in, 6.0 + PLATE_W + 6.0), shadow)
	for side in [-1.0, 1.0]:
		var edge := tops if side < 0 else bots
		_band(ci, xs, edge, side, 0.0, PLATE_W + 3.0, INK)
		_band(ci, xs, edge, side, 0.0, PLATE_W, Color("3a4150"))
		_band(ci, xs, edge, side, 0.0, CLEAN_W, Color("aeb5c4"))
		_band(ci, xs, edge, side, 0.0, BEVEL_W, Color("e9edf4"))
		_band(ci, xs, edge, side, BEVEL_W - 2.0, BEVEL_W, Color("c3c9d6"))
	# Dark gap between the plates, a little lighter at the root so it reads as depth.
	DrawUtil.strip_flat(ci, xs, tops, bots, Color(0.03, 0.02, 0.06))



## Rust speckles and the weave guide for one chunk, on a layer above all the plates so
## the next chunk's plates never cover them. Each chunk draws only its own span.
func _draw_ground_detail(ci: Painter) -> void:
	var s0 := ci.s0
	_draw_speckles(ci, s0)
	# Weave guide: a dotted zig-zag through wide gaps. Follow it and both edges get wetted.
	var ws := ceilf(s0 / 6.0) * 6.0
	while ws < s0 + CHUNK:
		var g := track.gap_at(ws)
		if EndlessBead.needs_weave(g):
			var k := clampf((g - 36.0) / 10.0, 0.0, 1.0)
			var y := track.center_at(ws) + EndlessBead.weave_offset(ws, g)
			ci.draw_circle(Vector2(-(ws - s0), y), 3.6, Color(INK, 0.8 * k))
			ci.draw_circle(Vector2(-(ws - s0), y), 2.4, Color(UIKit.PINK, k))
		ws += 6.0


## A strip following the joint edge, from `d0` to `d1` px away from it on one side.
func _band(ci: CanvasItem, xs: PackedFloat32Array, edge: PackedFloat32Array, side: float, d0: float, d1: float, col: Color) -> void:
	DrawUtil.strip_flat(ci, xs, DrawUtil.shifted(edge, side * d0), DrawUtil.shifted(edge, side * d1), col)


func _draw_speckles(ci: CanvasItem, s0: float) -> void:
	# Rust and scale blotches on the uncleaned part of the plates.
	var band := 55.0
	for k in range(int(ceilf(s0 / band)), int(ceilf((s0 + CHUNK) / band))):
		var h := hash(k)
		for j in 4:
			var ws := k * band + j * 13.0
			if ws >= s0 + CHUNK:
				continue
			var hv := float((h >> (j * 7)) & 127) / 127.0
			var e := track.edges_at(ws)
			var d := lerpf(CLEAN_W + 14.0, PLATE_W - 14.0, hv)
			var y := e.x - d if j % 2 == 0 else e.y + d
			var col := Color("8a4a22") if (h >> (j + 20)) & 1 == 0 else Color("2c313d")
			ci.draw_circle(Vector2(-(ws - s0), y), 4.0 + (h >> (j * 3)) % 6, Color(col, 0.45))


## Bead colours: [toe, crown, heat tint] for fused, cold-lapped and off-joint metal.
const BEAD_LOOKS := [
	[Color(0.47, 0.49, 0.54), Color(0.90, 0.91, 0.94), Color(0.92, 0.70, 0.30, 0.75), Color(0.35, 0.40, 0.85, 0.5)],
	[Color(0.40, 0.38, 0.37), Color(0.66, 0.64, 0.62), Color(0.55, 0.42, 0.30, 0.6), Color(0.30, 0.28, 0.30, 0.4)],
	[Color(0.28, 0.27, 0.27), Color(0.48, 0.46, 0.45), Color(0.25, 0.22, 0.22, 0.6), Color(0.12, 0.10, 0.10, 0.4)],
]


func _bead_look(ws: float) -> Array:
	return BEAD_LOOKS[int(_seg_quality.get(int(floorf(ws / SEG)), 0))]


## One chunk of the bead: heat tint, a rounded bead body, freeze ripples, filler dimes,
## missed (sunken) spots and stray blobs.
func _draw_bead(ci: Painter) -> void:
	var s0 := ci.s0
	var n := bead.path_s.size()
	if n < 2:
		return
	# Each chunk owns the segments that start inside it, so nothing is drawn twice.
	var i0 := bead.index_at(s0)
	var i1 := mini(n - 1, bead.index_at(s0 + CHUNK))
	if i0 >= n or i1 - i0 < 1:
		return
	var xs := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var bots := PackedFloat32Array()
	var mids := PackedFloat32Array()
	var toe := PackedColorArray()
	var crown := PackedColorArray()
	var tint := PackedColorArray()
	var tint2 := PackedColorArray()
	var clear := PackedColorArray()
	for i in range(i0, i1 + 1):
		var ws := bead.path_s[i]
		var e := bead.extents(i)
		var look := _bead_look(ws)
		xs.append(-(ws - s0))
		tops.append(e.x)
		bots.append(e.y)
		mids.append((e.x + e.y) * 0.5)
		toe.append(look[0])
		crown.append(look[1])
		tint.append(look[2])
		tint2.append(look[3])
		clear.append(Color(look[3], 0.0))
	# Oxide colours fading out from the toes: straw/gold, then blue, then nothing.
	DrawUtil.strip(ci, xs, DrawUtil.shifted(tops, -9.0), tops, tint2, tint)
	DrawUtil.strip(ci, xs, DrawUtil.shifted(tops, -20.0), DrawUtil.shifted(tops, -9.0), clear, tint2)
	DrawUtil.strip(ci, xs, bots, DrawUtil.shifted(bots, 9.0), tint, tint2)
	DrawUtil.strip(ci, xs, DrawUtil.shifted(bots, 9.0), DrawUtil.shifted(bots, 20.0), tint2, clear)
	# Rounded body: dark at the toes, bright along the crown (lit from above).
	DrawUtil.strip(ci, xs, DrawUtil.shifted(tops, -1.5), DrawUtil.shifted(mids, -2.0), toe, crown)
	DrawUtil.strip(ci, xs, DrawUtil.shifted(mids, -2.0), DrawUtil.shifted(bots, 1.5), crown, toe)


## Ripples, dimes, dips and blobs for one chunk, on a layer above every chunk's bead body.
## Each chunk draws only the details that start inside it.
func _draw_bead_detail(ci: Painter) -> void:
	var s0 := ci.s0
	var s1 := s0 + CHUNK
	var n := bead.path_s.size()
	if n < 2:
		return
	# Fine freeze ripples on every other sample, then a bold dime for each dab of filler.
	for i in range(bead.index_at(s0), mini(n, bead.index_at(s1))):
		var ws := bead.path_s[i]
		if int(roundf(ws / EndlessBead.STEP)) % 2 == 0:
			var e := bead.extents(i)
			_ripple(ci, -(ws - s0), e.x, e.y, 1.4, Color(0.1, 0.1, 0.2, 0.22), Color(1, 1, 1, 0.22))
	for r in bead.ripples:
		var ws: float = r.s
		if ws < s0 or ws >= s1:
			continue
		var e := bead.extents_at(ws)
		var strong: bool = r.kind == "perfect"
		_ripple(ci, -(ws - s0), e.x, e.y, 2.6, Color(0.2, 0.18, 0.25, 0.55), Color(1, 1, 1, 0.75 if strong else 0.5))
	for cs in bead.craters:
		if cs < s0 or cs >= s1:
			continue
		var e := bead.extents_at(cs)
		if e == Vector2.ZERO:
			continue
		# Underfilled spot: a shallow dip in the crown, shaded like a hollow (dark at the top,
		# lit at the bottom).
		var c := Vector2(-(cs - s0), (e.x + e.y) * 0.5)
		var r := minf(11.0, (e.y - e.x) * 0.3)
		ci.draw_set_transform(c, 0.0, Vector2(1.5, 1.0))
		ci.draw_circle(Vector2.ZERO, r, Color(0.36, 0.36, 0.40))
		ci.draw_arc(Vector2.ZERO, r, PI * 1.1, PI * 1.9, 10, Color(0.15, 0.14, 0.18, 0.8), 2.0)
		ci.draw_arc(Vector2.ZERO, r - 1.0, PI * 0.15, PI * 0.85, 10, Color(1, 1, 1, 0.45), 1.5)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for b in bead.blobs:
		if b.x < s0 or b.x >= s1:
			continue
		var p := Vector2(-(b.x - s0), b.y)
		ci.draw_circle(p + Vector2(2, 3), 19.0, Color(0.02, 0.0, 0.1, 0.4))
		ci.draw_circle(p, 18.0, INK)
		ci.draw_circle(p, 16.0, Color(0.50, 0.50, 0.52))
		ci.draw_circle(p + Vector2(-3, -3), 10.0, Color(0.62, 0.62, 0.64))
		ci.draw_circle(p + Vector2(-6, -7), 4.0, Color(1, 1, 1, 0.45))


## One ripple across the bead: a crescent bulging toward the direction of travel (left).
func _ripple(ci: CanvasItem, x: float, top: float, bot: float, width: float, shade: Color, shine: Color) -> void:
	var hw := (bot - top) * 0.5
	if hw < 2.0:
		return
	var c := Vector2(x + hw * 0.55, (top + bot) * 0.5)
	var a := 0.32 * PI
	ci.draw_arc(c, hw * 0.98, PI - a, PI + a, 12, shade, width)
	ci.draw_arc(c + Vector2(width + 0.8, 0), hw * 0.9, PI - a * 0.8, PI + a * 0.2, 8, shine, width * 0.7)


## Auto-darkening helmet tint over the plates. The bead stays bright on top of it so you
## can always see how your weld is coming out.
func _draw_tint(ci: Painter) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, _screen()), Color(0.06, 0.02, 0.16, 0.38))


## Everything that changes every frame: helmet dimming, markers, edge feedback, the
## puddle, the torch and the pop-up text.
func _draw_fx(ci: Painter) -> void:
	var sz := _screen()
	var cy := _cy()
	var tx := _torch_sx()
	# Weave hint for an upcoming wide gap.
	var ahead_s := s + 240.0
	if state == State.PLAYING and EndlessBead.needs_weave(track.gap_at(ahead_s)) and not EndlessBead.needs_weave(track.gap_at(s)):
		var wob := sin(t * 10.0) * 8.0
		UIKit.draw_text(ci, Vector2(tx - 240 - 120, cy + track.center_at(ahead_s) - 70 + wob), "WEAVE AHEAD", 30, UIKit.PINK, HORIZONTAL_ALIGNMENT_CENTER, 240, 10)
	_draw_notes(ci, cy, tx)
	var tp := Vector2(tx, cy + torch_x)
	var flicker := 0.9 + 0.1 * sin(t * 53.0) * sin(t * 31.0)
	var pulse := 1.0 + 0.15 * _hit_flash
	# Heat glow and the still-molten tail just behind the puddle.
	DrawUtil.glow(ci, tp, 150.0 * flicker * pulse, Color(1.0, 0.55, 0.2, 0.45))
	var ext := bead.extents_at(s - 10.0)
	if ext != Vector2.ZERO:
		DrawUtil.glow_ellipse(ci, Vector2(tx + 26.0, cy + (ext.x + ext.y) * 0.5), Vector2(46.0, (ext.y - ext.x) * 0.5 + 4.0), Color(1.0, 0.6, 0.25, 0.9))
	# Ring feedback: its top half shows the top edge, its bottom half the bottom edge.
	# Green while the puddle is wetting that edge; flashing red with an arrow when it isn't.
	var playing := state == State.PLAYING
	var span := EndlessBead.wet_span(track.gap_at(s))
	var top_ok := (not playing) or bead.top_wet(s, span)
	var bot_ok := (not playing) or bead.bot_wet(s, span)
	var rr := 30.0 * pulse
	ci.draw_arc(tp, rr, 0, TAU, 40, INK, 10.0, true)
	ci.draw_arc(tp, rr, PI + 0.12, TAU - 0.12, 20, _edge_col(top_ok), 6.0, true)
	ci.draw_arc(tp, rr, 0.12, PI - 0.12, 20, _edge_col(bot_ok), 6.0, true)
	if not top_ok:
		_arrow(ci, tp + Vector2(0, -rr - 8.0), -1.0)
	if not bot_ok:
		_arrow(ci, tp + Vector2(0, rr + 8.0), 1.0)
	ci.draw_circle(tp, PUDDLE_R * pulse, Color(1.0, 0.62, 0.25))
	ci.draw_circle(tp, PUDDLE_R * 0.78 * pulse, Color(1.0, 0.86, 0.55))
	ci.draw_circle(tp + Vector2(-3, -3), PUDDLE_R * 0.4, Color(1, 1, 0.92))
	ci.draw_circle(tp, 4.0 * flicker, Color.WHITE)
	# Torch leans back (to the right, behind travel); filler rod feeds in from ahead (left).
	var cup := tp + Vector2(40, -24)
	GameIcons._capsule(ci, cup + Vector2(10, -6), cup + Vector2(130, -80), 10.0, Color("2b2b3a"))
	GameIcons._capsule(ci, cup + Vector2(92, -56), cup + Vector2(114, -70), 11.0, UIKit.PURPLE)
	ci.draw_circle(cup, 19.0, INK)
	ci.draw_circle(cup, 16.0, Color("f28c6a"))
	ci.draw_circle(cup, 8.0, Color(0.3, 0.25, 0.25))
	ci.draw_line(cup, tp, Color("d8e3ff"), 3.0)
	var tip := tp + Vector2(-36, -16).lerp(Vector2(-12, -5), _dab_anim)
	ci.draw_line(tip, tip + Vector2(-170, -110), INK, 8.0)
	ci.draw_line(tip, tip + Vector2(-170, -110), Color("d99a5b"), 4.0)
	_draw_pops(ci, tp)


func _edge_col(ok: bool) -> Color:
	if ok:
		return UIKit.LIME
	return Color(UIKit.RED, 0.6 + 0.4 * absf(sin(t * 9.0)))


## A small arrow pointing up (dir -1) or down (dir 1) from `base`: steer this way.
func _arrow(ci: CanvasItem, base: Vector2, dir: float) -> void:
	var b := base + Vector2(0, dir * 4.0 * absf(sin(t * 9.0)))
	var tip := b + Vector2(0, dir * 16.0)
	var tri := PackedVector2Array([tip, b + Vector2(-11, 0), b + Vector2(11, 0)])
	ci.draw_colored_polygon(tri, UIKit.RED)
	ci.draw_polyline(PackedVector2Array([tip, b + Vector2(-11, 0), b + Vector2(11, 0), tip]), INK, 2.5)


func _draw_notes(ci: CanvasItem, cy: float, tx: float) -> void:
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
		DrawUtil.glow(ci, p, r + 22.0, Color(col, 0.35 + 0.45 * near))
		ci.draw_circle(p, r + 4.0, UIKit.INK)
		ci.draw_circle(p + Vector2(0, 3), r, col.darkened(0.35))
		ci.draw_circle(p, r, col)
		ci.draw_circle(p + Vector2(-r * 0.3, -r * 0.35), r * 0.35, Color(1, 1, 1, 0.55))


func _draw_pops(ci: CanvasItem, tp: Vector2) -> void:
	for i in _pops.size():
		var p := _pops[i]
		var a := 1.0 - float(p.age) / 0.8
		var col: Color = p.color
		col.a = a
		var grow := 1.0 + 0.4 * maxf(0.0, 1.0 - float(p.age) * 6.0)
		var pos := Vector2(tp.x - 260, tp.y - 60 - float(p.age) * 70.0 - (_pops.size() - 1 - i) * 38.0)
		UIKit.draw_text(ci, pos, p.text, int(34 * grow), col, HORIZONTAL_ALIGNMENT_CENTER, 320, 10)
