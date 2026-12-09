class_name WorkpieceView
extends Node2D
## Draws the bench, both plates, guides, the weld bead, tools and particles.
## Everything is drawn in millimetres; the node's scale maps mm to pixels.
## Workpiece space: x along the joint (0..length), y across it (joint centreline at 0,
## top plate at negative y).

enum Tool { NONE, GRINDER, WIRE_WHEEL, ACETONE, RAG, TORCH }

const GRINDER_R := 2.5
const WHEEL_R := 3.5
const SPRAY_R := 4.0
const RAG_R := 4.0

var level: Dictionary
var plates: Array = []          # [top, bottom]
var weld: WeldSim
var tool := Tool.NONE
var tool_pos := Vector2.ZERO
var tool_visible := false
var tool_active := false
var show_bevel_guides := false
var show_clean_guides := false
var dab_anim := 0.0

var _particles: Array[Dictionary] = []
var _wet_stamps: Array[Dictionary] = []   # {pos, t}
var _time := 0.0
var _spin := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_level: Dictionary, p_plates: Array, p_weld: WeldSim) -> void:
	level = p_level
	plates = p_plates
	weld = p_weld
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func half_gap() -> float:
	return level.gap * 0.5


## Plate-space position (x along, d from the joint edge) for workpiece position p.
func to_plate(plate_index: int, p: Vector2) -> Vector2:
	if plate_index == 0:
		return Vector2(p.x, -p.y - half_gap())
	return Vector2(p.x, p.y - half_gap())


func bounds() -> Rect2:
	var h: float = half_gap() + level.plate_width
	return Rect2(-6, -h - 3, level.plate_length + 12, (h + 3) * 2)


func _process(delta: float) -> void:
	_time += delta
	_spin += delta * (40.0 if tool_active else 6.0)
	dab_anim = maxf(0.0, dab_anim - delta * 5.0)
	for i in range(_particles.size() - 1, -1, -1):
		var p := _particles[i]
		p.life -= delta
		if p.life <= 0.0:
			_particles.remove_at(i)
			continue
		p.pos += p.vel * delta
		p.vel *= exp(-p.drag * delta)
	for i in range(_wet_stamps.size() - 1, -1, -1):
		if _time - float(_wet_stamps[i].t) > PlateSurface.WET_TIME:
			_wet_stamps.remove_at(i)
	queue_redraw()


func now() -> float:
	return _time


func add_wet_stamp(p: Vector2) -> void:
	if _wet_stamps.size() > 0 and _wet_stamps[-1].pos.distance_to(p) < 1.0:
		_wet_stamps[-1].t = _time
		return
	_wet_stamps.append({"pos": p, "t": _time})


func emit_sparks(p: Vector2, count: int, dir: Vector2, spread: float, speed: float, color := Color(1.0, 0.75, 0.3)) -> void:
	for i in count:
		var a := dir.angle() + _rng.randf_range(-spread, spread)
		var s := speed * _rng.randf_range(0.5, 1.3)
		_particles.append({
			"pos": p, "vel": Vector2.from_angle(a) * s, "life": _rng.randf_range(0.15, 0.45),
			"drag": 2.0, "color": color, "size": 0.25, "streak": true,
		})


func emit_dust(p: Vector2, count: int, color: Color, speed := 8.0, size := 0.35, life := 0.6) -> void:
	for i in count:
		_particles.append({
			"pos": p + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)),
			"vel": Vector2.from_angle(_rng.randf() * TAU) * speed * _rng.randf_range(0.3, 1.0),
			"life": _rng.randf_range(life * 0.5, life), "drag": 4.0, "color": color, "size": size, "streak": false,
		})


# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	if plates.is_empty():
		return
	var L: float = level.plate_length
	var W: float = level.plate_width
	var hg := half_gap()
	_draw_bench()
	# Plates with a soft shadow.
	var top_rect := Rect2(0, -hg - W, L, W)
	var bot_rect := Rect2(0, hg, L, W)
	for r in [top_rect, bot_rect]:
		draw_rect(Rect2(r.position + Vector2(0.8, 1.2), r.size), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(0, -hg, L, hg * 2), Color(0.03, 0.03, 0.04))
	draw_texture_rect(plates[0].texture, top_rect, false)
	draw_texture_rect(plates[1].texture, bot_rect, false)
	draw_rect(top_rect, Color(0, 0, 0, 0.5), false, 0.15)
	draw_rect(bot_rect, Color(0, 0, 0, 0.5), false, 0.15)

	_draw_wet()
	if show_bevel_guides:
		_draw_bevel_guides()
	if show_clean_guides:
		_draw_clean_guides()
	if weld:
		_draw_weld()
	if weld and weld.arc_on:
		# Auto-darkening helmet: everything dims except the arc.
		draw_rect(Rect2(-500, -500, L + 1000, 1000), Color(0.0, 0.02, 0.05, 0.62))
		_draw_puddle()
	_draw_particles()
	if tool_visible:
		_draw_tool()


func _draw_bench() -> void:
	var L: float = level.plate_length
	var r := Rect2(-400, -300, L + 800, 600)
	draw_rect(r, Color(0.16, 0.17, 0.19))
	var x := -400.0
	while x < L + 400:
		draw_rect(Rect2(x, -300, 2.0, 600), Color(0.11, 0.12, 0.13))
		x += 25.0


func _draw_wet() -> void:
	for s in _wet_stamps:
		var age := (_time - float(s.t)) / PlateSurface.WET_TIME
		var a := 0.28 * (1.0 - age)
		draw_circle(s.pos, SPRAY_R, Color(0.75, 0.88, 1.0, a))
		draw_circle(s.pos + Vector2(-1.2, -1.2), SPRAY_R * 0.35, Color(1, 1, 1, a * 0.8))


func _dashed_h(y: float, color: Color, width: float, dash := 2.0, gap := 1.5) -> void:
	var x := 0.0
	var L: float = level.plate_length
	while x < L:
		draw_line(Vector2(x, y), Vector2(minf(x + dash, L), y), color, width)
		x += dash + gap


func _draw_bevel_guides() -> void:
	var hg := half_gap()
	var bt := LevelDefs.bevel_target_width(level)
	var c := Color(1.0, 1.0, 1.0, 0.75)
	_dashed_h(-hg - bt, c, 0.18, 1.2, 0.8)
	_dashed_h(hg + bt, c, 0.18, 1.2, 0.8)


func _draw_clean_guides() -> void:
	var hg := half_gap()
	var z: float = level.clean_zone
	var chalk := Color(0.95, 0.95, 0.85, 0.7)
	_dashed_h(-hg - z, chalk, 0.35, 3.0, 2.0)
	_dashed_h(hg + z, chalk, 0.35, 3.0, 2.0)


func _heat_color(h: float) -> Color:
	# Oxide colours from cool to hot: straw, gold, purple, blue, grey.
	var stops := [
		[0.40, Color(0.85, 0.78, 0.50, 0.0)],
		[0.55, Color(0.86, 0.72, 0.40, 0.45)],
		[0.75, Color(0.78, 0.50, 0.22, 0.55)],
		[0.95, Color(0.52, 0.30, 0.55, 0.6)],
		[1.20, Color(0.25, 0.38, 0.75, 0.6)],
		[1.50, Color(0.42, 0.43, 0.46, 0.7)],
	]
	if h <= stops[0][0]:
		return stops[0][1]
	for i in range(1, stops.size()):
		if h <= stops[i][0]:
			var t: float = (h - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0])
			return (stops[i - 1][1] as Color).lerp(stops[i][1], t)
	return stops[-1][1]


func _draw_weld() -> void:
	var s := WeldSim.SAMPLE
	# Heat tint: soft oxide-coloured bands fading out from the joint.
	for i in weld.n - 1:
		var h0 := weld.max_heat[i]
		var h1 := weld.max_heat[i + 1]
		if h0 < 0.45 and h1 < 0.45:
			continue
		var x0 := i * s
		var x1 := x0 + s
		var w0 := 3.0 + h0 * 7.0
		var w1 := 3.0 + h1 * 7.0
		var c0 := _heat_color(h0)
		var c1 := _heat_color(h1)
		var e0 := _heat_color(h0 * 0.6)
		var e1 := _heat_color(h1 * 0.6)
		e0.a = 0.0
		e1.a = 0.0
		for side in [-1.0, 1.0]:
			draw_polygon(
				PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, side * w1), Vector2(x0, side * w0)]),
				PackedColorArray([c0, c1, e1, e0]))
	# Fused (autogenous) track where the puddle passed.
	for i in weld.n - 1:
		var j := i + 1
		if weld.right_cov[i] <= weld.left_cov[i] or weld.right_cov[j] <= weld.left_cov[j]:
			continue
		var f0 := clampf(weld.fill[i], 0.0, 1.5)
		var f1 := clampf(weld.fill[j], 0.0, 1.5)
		var dull := Color(0.46, 0.46, 0.48)
		var shiny := Color(0.66, 0.66, 0.68)
		draw_polygon(
			PackedVector2Array([Vector2(i * s, weld.left_cov[i]), Vector2(j * s, weld.left_cov[j]), Vector2(j * s, weld.right_cov[j]), Vector2(i * s, weld.right_cov[i])]),
			PackedColorArray([dull.lerp(shiny, f0), dull.lerp(shiny, f1), dull.lerp(shiny, f1), dull.lerp(shiny, f0)]))
	# Stack of dimes: each dab leaves a ripple; newer ones overlap older ones.
	for d in weld.dimes:
		var p: Vector2 = d.pos
		var r: float = d.r
		var h: float = d.heat
		var base := Color(0.80, 0.81, 0.83)
		var rim := Color(0.80, 0.62, 0.36)
		if h > WeldSim.OVERHEAT:
			base = Color(0.56, 0.56, 0.58)
			rim = Color(0.35, 0.35, 0.40)
		elif h < 0.7:
			base = Color(0.70, 0.71, 0.73)
			rim = Color(0.62, 0.62, 0.62)
		draw_circle(p, r, rim.darkened(0.2))
		draw_circle(p + Vector2(0.12, 0), r * 0.88, base.darkened(0.12))
		draw_circle(p + Vector2(0.3, 0), r * 0.62, base)
		draw_arc(p, r * 0.94, PI * 0.5, PI * 1.5, 24, base.darkened(0.5), 0.25)
		draw_arc(p + Vector2(-r * 0.1, -r * 0.2), r * 0.5, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.55), 0.35)
	# Burn-through holes.
	for i in weld.n:
		if weld.burned[i]:
			var p := Vector2(i * s, 0)
			draw_circle(p, 1.1, Color(0.95, 0.45, 0.1, 0.8))
			draw_circle(p, 0.85, Color(0.02, 0.02, 0.02))


func _draw_puddle() -> void:
	var p := weld.torch
	var flicker := 0.85 + 0.15 * sin(_time * 53.0) * sin(_time * 31.0)
	for k in 6:
		var rr := 4.0 + k * 3.5
		draw_circle(p, rr * flicker, Color(1.0, 0.55, 0.2, 0.07))
	if weld.puddle_radius > 0.0:
		var r := weld.puddle_radius
		draw_circle(p, r, Color(1.0, 0.62, 0.25, 0.95))
		draw_circle(p, r * 0.78, Color(1.0, 0.86, 0.55))
		draw_circle(p + Vector2(-r * 0.2, -r * 0.2), r * 0.4, Color(1, 1, 0.92))
	draw_circle(p, 0.9 * flicker, Color(0.85, 0.92, 1.0))
	draw_circle(p, 0.5, Color.WHITE)


func _draw_particles() -> void:
	for p in _particles:
		var c: Color = p.color
		c.a *= clampf(p.life * 4.0, 0.0, 1.0)
		if p.streak:
			draw_line(p.pos, p.pos - p.vel * 0.03, c, p.size)
		else:
			draw_circle(p.pos, p.size, c)


func _draw_tool() -> void:
	var p := tool_pos
	var away := -1.0 if p.y < 0 else 1.0   # direction away from the joint
	match tool:
		Tool.GRINDER:
			var body_dir := Vector2(0.35, away).normalized()
			var body_start := p + body_dir * (GRINDER_R + 1.5)
			draw_line(body_start, body_start + body_dir * 22.0, Color(0.05, 0.05, 0.06, 0.35), 8.5)
			draw_line(body_start, body_start + body_dir * 22.0, Color(0.12, 0.42, 0.52, 0.9), 7.0)
			draw_line(body_start + body_dir * 16.0, body_start + body_dir * 21.0, Color(0.1, 0.1, 0.12, 0.9), 7.0)
			draw_circle(p, GRINDER_R + 1.2, Color(0.25, 0.27, 0.3, 0.55))
			draw_circle(p, GRINDER_R, Color(0.35, 0.33, 0.32, 0.55))
			for k in 3:
				var a := _spin + k * TAU / 3.0
				draw_line(p, p + Vector2.from_angle(a) * GRINDER_R, Color(0.9, 0.9, 0.9, 0.5), 0.2)
			draw_arc(p, GRINDER_R, 0, TAU, 32, Color(1, 1, 1, 0.9), 0.18)
		Tool.WIRE_WHEEL:
			draw_circle(p, WHEEL_R, Color(0.75, 0.6, 0.3, 0.35))
			for k in 16:
				var a := _spin * 1.3 + k * TAU / 16.0
				draw_line(p + Vector2.from_angle(a) * 0.8, p + Vector2.from_angle(a) * WHEEL_R, Color(0.85, 0.7, 0.4, 0.85), 0.15)
			draw_circle(p, 0.8, Color(0.3, 0.3, 0.32))
			draw_arc(p, WHEEL_R, 0, TAU, 32, Color(1, 1, 1, 0.8), 0.15)
		Tool.ACETONE:
			var bottle := p + Vector2(6, away * 9)
			draw_rect(Rect2(bottle - Vector2(2.5, 4.5), Vector2(5, 9)), Color(0.85, 0.2, 0.2, 0.9))
			draw_rect(Rect2(bottle - Vector2(2.5, 1.0), Vector2(5, 2)), Color(0.95, 0.95, 0.95, 0.9))
			draw_line(bottle, p, Color(0.2, 0.2, 0.2, 0.9), 0.6)
			draw_arc(p, SPRAY_R, 0, TAU, 32, Color(0.7, 0.9, 1.0, 0.8), 0.15)
		Tool.RAG:
			var wob := Vector2(sin(_time * 18.0), cos(_time * 14.0)) * (0.4 if tool_active else 0.0)
			var q := p + wob
			draw_circle(q, RAG_R, Color(0.72, 0.8, 0.9, 0.85))
			draw_circle(q + Vector2(-1.2, -1.0), RAG_R * 0.55, Color(0.82, 0.88, 0.95, 0.9))
			for k in 4:
				var a := k * 1.7 + 0.3
				draw_line(q + Vector2.from_angle(a) * 1.0, q + Vector2.from_angle(a + 0.6) * 3.4, Color(0.55, 0.62, 0.72, 0.8), 0.2)
		Tool.TORCH:
			# Torch leans back from the direction of travel; cup sits just behind the arc.
			var cup := p + Vector2(-2.2, -3.2)
			draw_line(cup + Vector2(-2, -3), cup + Vector2(-12, -26), Color(0.08, 0.08, 0.09), 5.0)
			draw_line(cup + Vector2(-2, -3), cup + Vector2(-12, -26), Color(0.2, 0.2, 0.22), 3.6)
			draw_circle(cup, 2.6, Color(0.88, 0.58, 0.48, 0.92))
			draw_circle(cup, 1.4, Color(0.3, 0.25, 0.25, 0.9))
			draw_line(cup, p, Color(0.6, 0.6, 0.65), 0.35)
			# Filler rod comes in from the front.
			var tip := p + Vector2(4.5, -3.5).lerp(Vector2(1.6, -0.8), dab_anim)
			draw_line(tip + Vector2(16, -22), tip, Color(0.82, 0.58, 0.35), 0.55)
			if not (weld and weld.arc_on):
				draw_arc(p, 1.2, 0, TAU, 16, Color(1, 1, 1, 0.8), 0.15)
