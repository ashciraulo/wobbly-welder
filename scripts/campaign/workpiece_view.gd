class_name WorkpieceView
extends Node2D
## Draws the bench, both plates, guides, the weld bead, tools and particles.
## Everything is drawn in millimetres; the node's scale maps mm to pixels.
##
## Drawn in three layers so little is redrawn each frame: this node draws the bench,
## props, plates and clamps (redrawn only when the view moves; the plate textures update
## themselves); `_weld_layer` draws guides and the weld (redrawn only while welding); and
## `_fx_layer` draws the moving things (tools, puddle, particles, spray) every frame.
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
var show_bevel_guides := false:
	set(v):
		show_bevel_guides = v
		_redraw_weld = true
var show_clean_guides := false:
	set(v):
		show_clean_guides = v
		_redraw_weld = true
var dab_anim := 0.0
var draft_level := 0.0            # 0..1, how hard the wind is blowing (drawn as streaks)
var draft_dir := Vector2.DOWN

var _particles: Array[Dictionary] = []
var _wet_stamps: Array[Dictionary] = []   # {pos, t}
var _time := 0.0
var _spin := 0.0
var _rng := RandomNumberGenerator.new()
var _weld_layer: Painter
var _ci: CanvasItem                       # the layer being drawn right now
var _fx_layer: Painter
var _redraw_weld := true
var _last_vis := Rect2()
var _last_dimes := -1
var _was_arc := false
var _cool_redraw := 0.0


func _ready() -> void:
	_weld_layer = Painter.new(_draw_weld_layer)
	add_child(_weld_layer)
	_fx_layer = Painter.new(_draw_fx_layer)
	add_child(_fx_layer)


func setup(p_level: Dictionary, p_plates: Array, p_weld: WeldSim) -> void:
	level = p_level
	plates = p_plates
	weld = p_weld
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_redraw_weld = true
	queue_redraw()


## Half the narrowest root gap: where the plate edges sit. Wider stretches of an uneven gap
## are drawn as missing plate edge.
func half_gap() -> float:
	return LevelDefs.min_gap(level) * 0.5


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
	# The bench only needs redrawing when the view moves (its hole grid is culled to it).
	var vis := _visible_rect()
	if not vis.is_equal_approx(_last_vis):
		_last_vis = vis
		queue_redraw()
	if weld:
		var arc := weld.arc_on
		if arc or _was_arc or weld.dimes.size() != _last_dimes:
			_redraw_weld = true
		# Titanium keeps colouring up while it cools after the arc stops.
		_cool_redraw = 5.0 if arc else _cool_redraw - delta
		if weld.react > 0.0 and _cool_redraw > 0.0:
			_redraw_weld = true
		_was_arc = arc
		_last_dimes = weld.dimes.size()
	if _redraw_weld and _weld_layer:
		_weld_layer.queue_redraw()
		_redraw_weld = false
	if _fx_layer:
		_fx_layer.queue_redraw()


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
	_ci = self
	if plates.is_empty():
		return
	var L: float = level.plate_length
	var W: float = level.plate_width
	var hg := half_gap()
	_draw_bench()
	# Plates with a soft shadow.
	var top_rect := Rect2(0, -hg - W, L, W)
	var bot_rect := Rect2(0, hg, L, W)
	_ci.draw_rect(Rect2(0, -hg, L, hg * 2), Color(0.03, 0.02, 0.06))
	_ci.draw_texture_rect(plates[0].texture, top_rect, false)
	_ci.draw_texture_rect(plates[1].texture, bot_rect, false)
	if level.joint == "tee":
		# The upright plate of the T, seen from above at a slant: its face in shade, its top
		# edge catching the light, and a shadow down onto the base plate.
		_ci.draw_rect(top_rect, Color(0.08, 0.04, 0.2, 0.32))
		var cap := float(level.thickness) * 0.6
		_ci.draw_rect(Rect2(0, -hg - W - cap, L, cap), Color(0.86, 0.87, 0.9))
		_ci.draw_rect(Rect2(0, -hg - W - cap, L, cap), INK, false, 0.45)
	if LevelDefs.is_fillet(level):
		for k in 6:
			_ci.draw_rect(Rect2(0, hg + k * 0.4, L, 0.4), Color(0.05, 0.02, 0.15, 0.4 - k * 0.065))
		_ci.draw_line(Vector2(0, -hg - 0.25), Vector2(L, -hg - 0.25), Color(1, 1, 1, 0.55), 0.35)
	_ci.draw_rect(top_rect, INK, false, 0.45)
	_ci.draw_rect(bot_rect, INK, false, 0.45)
	if level.gap_profile != "even":
		_draw_uneven_gap()
	_draw_clamps()


## The extra width of an uneven root gap: the plate edges aren't straight.
func _draw_uneven_gap() -> void:
	var L: float = level.plate_length
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var x := 0.0
	while x <= L + 0.01:
		var h := LevelDefs.gap_at(level, x) * 0.5
		top.append(Vector2(x, -h))
		bot.append(Vector2(x, h))
		x += 1.0
	var poly := top.duplicate()
	for i in range(bot.size() - 1, -1, -1):
		poly.append(bot[i])
	_ci.draw_colored_polygon(poly, Color(0.03, 0.02, 0.06))
	# Rough, freshly cut edges.
	_ci.draw_polyline(top, Color(0.85, 0.86, 0.9), 0.3)
	_ci.draw_polyline(bot, Color(0.85, 0.86, 0.9), 0.3)


func _draw_weld_layer(_layer: Painter) -> void:
	_ci = _weld_layer
	if plates.is_empty():
		return
	if show_bevel_guides:
		_draw_bevel_guides()
	if show_clean_guides:
		_draw_clean_guides()
	if weld:
		_draw_weld()


func _draw_fx_layer(_layer: Painter) -> void:
	_ci = _fx_layer
	if plates.is_empty():
		return
	var L: float = level.plate_length
	_draw_wet()
	if draft_level > 0.02:
		_draw_draft()
	if weld and weld.gas_tracked and weld.gas_active():
		_draw_gas()
	if weld and weld.arc_on:
		# Auto-darkening helmet: everything dims except the arc.
		_fx_layer.draw_rect(Rect2(-500, -500, L + 1000, 1000), Color(0.06, 0.02, 0.16, 0.62))
		_draw_puddle()
	_draw_particles()
	if tool_visible:
		_draw_tool()


const INK := Color("1a1030")


func _draw_bench() -> void:
	var L: float = level.plate_length
	var W: float = level.plate_width
	var hg := half_gap()
	# Fixture table: painted blue steel with a grid of holes.
	_ci.draw_rect(Rect2(-400, -300, L + 800, 600), Color("2e4a7d"))
	var vis := _visible_rect()
	var step := 12.5
	var y := floorf(vis.position.y / step) * step
	while y < vis.end.y + step:
		var x := floorf(vis.position.x / step) * step
		while x < vis.end.x + step:
			_ci.draw_circle(Vector2(x, y) + Vector2(0, 0.3), 1.9, Color("3d5f99"))
			_ci.draw_circle(Vector2(x, y), 1.7, Color("16244a"))
			x += step
		y += step
	# Props around the job.
	_draw_rods(Vector2(-34, hg + W + 6))
	_draw_helmet(Vector2(-26, -hg - W - 10))
	_draw_soapstone(Vector2(L + 14, -hg - W + 4))
	_draw_tape(Vector2(L + 20, hg + W + 2))
	_draw_mug(Vector2(L + 30, -6))
	# Plate shadows.
	for r in [Rect2(0, -hg - W, L, W), Rect2(0, hg, L, W)]:
		_ci.draw_rect(Rect2(r.position + Vector2(1.2, 1.8), r.size), Color(0.02, 0.0, 0.1, 0.5))


func _visible_rect() -> Rect2:
	var inv := get_global_transform_with_canvas().affine_inverse()
	var vp := get_viewport_rect().size
	var a := inv * Vector2.ZERO
	var b := inv * vp
	return Rect2(a, b - a)


func _draw_clamps() -> void:
	var L: float = level.plate_length
	var W: float = level.plate_width
	var hg := half_gap()
	for x in [10.0, L - 10.0]:
		for side in [-1.0, 1.0]:
			var edge: float = side * (hg + W)
			_draw_clamp(Vector2(x, edge), side)


func _draw_clamp(at: Vector2, side: float) -> void:
	# Small orange C-clamp biting the far edge of a plate (top-down).
	var body := Rect2(at.x - 3.0, at.y + (1.0 if side > 0 else -8.0), 6.0, 7.0)
	_outlined_rect(body, Color("ff8a1f"), 1.0)
	_ci.draw_rect(Rect2(body.position + Vector2(0.8, 0.8), Vector2(1.4, body.size.y - 1.6)), Color(1, 1, 1, 0.3))
	var pad := at + Vector2(0, -side * 1.6)
	_ci.draw_circle(pad, 2.1, INK)
	_ci.draw_circle(pad, 1.6, Color("c8cdd9"))
	_ci.draw_circle(pad + Vector2(-0.5, -0.5), 0.6, Color(1, 1, 1, 0.7))
	var screw_end := at + Vector2(0, side * 12.0)
	_ci.draw_line(at + Vector2(0, side * 8.0), screw_end, INK, 1.6)
	_ci.draw_line(at + Vector2(0, side * 8.0), screw_end, Color("8d93a6"), 0.9)
	_ci.draw_line(screw_end + Vector2(-3, 0), screw_end + Vector2(3, 0), INK, 2.0)
	_ci.draw_line(screw_end + Vector2(-3, 0), screw_end + Vector2(3, 0), Color("ff4f8b"), 1.2)


func _capsule(a: Vector2, b: Vector2, r: float, col: Color) -> void:
	_ci.draw_line(a, b, INK, r * 2.0 + 0.9)
	_ci.draw_circle(a, r + 0.45, INK)
	_ci.draw_circle(b, r + 0.45, INK)
	_ci.draw_line(a, b, col, r * 2.0)
	_ci.draw_circle(a, r, col)
	_ci.draw_circle(b, r, col)
	var off := Vector2(-r * 0.35, -r * 0.35)
	_ci.draw_line(a + off, b + off, col.lightened(0.3), r * 0.45)


func _outlined_rect(r: Rect2, c: Color, _radius: float) -> void:
	_ci.draw_rect(r.grow(0.5), INK)
	_ci.draw_rect(r, c)


func _draw_rods(at: Vector2) -> void:
	for k in 5:
		var o := at + Vector2(k * 1.6, k * 1.1)
		_ci.draw_line(o, o + Vector2(70, 10), INK, 1.6)
		_ci.draw_line(o, o + Vector2(70, 10), Color("d99a5b"), 0.9)
		_ci.draw_line(o + Vector2(0, -0.2), o + Vector2(70, 9.8), Color(1, 0.85, 0.6, 0.6), 0.3)
	_ci.draw_line(at + Vector2(20, -2), at + Vector2(22, 10), INK, 3.2)
	_ci.draw_line(at + Vector2(20, -2), at + Vector2(22, 10), Color("3d8bff"), 2.2)


func _draw_helmet(c: Vector2) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := k * TAU / 24.0
		pts.append(c + Vector2(cos(a) * 20.0, sin(a) * 14.0))
	var o := pts.duplicate()
	o.append(pts[0])
	_ci.draw_colored_polygon(pts, Color("2a2440"))
	_ci.draw_polyline(o, INK, 1.4, true)
	# Flame decal.
	var flame := PackedVector2Array([c + Vector2(-14, 6), c + Vector2(-6, -6), c + Vector2(-4, 2), c + Vector2(2, -9), c + Vector2(4, 1), c + Vector2(10, -5), c + Vector2(12, 6)])
	_ci.draw_colored_polygon(flame, Color("ff4f8b"))
	var inner := PackedVector2Array([c + Vector2(-10, 6), c + Vector2(-5, -1), c + Vector2(-2, 4), c + Vector2(3, -4), c + Vector2(5, 4), c + Vector2(9, 1), c + Vector2(10, 6)])
	_ci.draw_colored_polygon(inner, Color("ffd23f"))
	_ci.draw_rect(Rect2(c + Vector2(-7, 7), Vector2(14, 4.5)), Color("1fc8b8"))
	_ci.draw_rect(Rect2(c + Vector2(-7, 7), Vector2(14, 4.5)), INK, false, 0.8)


func _draw_soapstone(at: Vector2) -> void:
	_ci.draw_set_transform(at, -0.4, Vector2.ONE)
	_ci.draw_rect(Rect2(-1.8, -9, 3.6, 18), INK)
	_ci.draw_rect(Rect2(-1.2, -8.4, 2.4, 16.8), Color("f4f1ea"))
	_ci.draw_rect(Rect2(-2.4, 2, 4.8, 8.5), INK)
	_ci.draw_rect(Rect2(-1.8, 2.6, 3.6, 7.3), Color("7ed957"))
	_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tape(c: Vector2) -> void:
	_ci.draw_circle(c, 9.5, INK)
	_ci.draw_circle(c, 8.6, Color("ffd23f"))
	_ci.draw_circle(c, 4.0, INK)
	_ci.draw_circle(c, 3.2, Color("2a2440"))
	_ci.draw_circle(c + Vector2(-3, -3.5), 2.0, Color(1, 1, 1, 0.4))
	_ci.draw_rect(Rect2(c + Vector2(-16, 6), Vector2(16, 3)), INK)
	_ci.draw_rect(Rect2(c + Vector2(-15.5, 6.5), Vector2(15.5, 2)), Color("fff6e5"))


func _draw_mug(c: Vector2) -> void:
	_ci.draw_circle(c + Vector2(6, 0), 3.4, INK)
	_ci.draw_circle(c + Vector2(6, 0), 2.2, Color("2e4a7d"))
	_ci.draw_circle(c, 7.2, INK)
	_ci.draw_circle(c, 6.4, Color("ff4f8b"))
	_ci.draw_circle(c, 5.0, Color("5a3218"))
	_ci.draw_circle(c + Vector2(-1.5, -1.5), 1.6, Color(1, 1, 1, 0.25))


func _draw_wet() -> void:
	for s in _wet_stamps:
		var age := (_time - float(s.t)) / PlateSurface.WET_TIME
		var a := 0.28 * (1.0 - age)
		_ci.draw_circle(s.pos, SPRAY_R, Color(0.75, 0.88, 1.0, a))
		_ci.draw_circle(s.pos + Vector2(-1.2, -1.2), SPRAY_R * 0.35, Color(1, 1, 1, a * 0.8))


func _dashed_h(y: float, color: Color, width: float, dash := 2.0, gap := 1.5) -> void:
	var x := 0.0
	var L: float = level.plate_length
	while x < L:
		_ci.draw_line(Vector2(x, y), Vector2(minf(x + dash, L), y), color, width)
		x += dash + gap


func _draw_bevel_guides() -> void:
	var hg := half_gap()
	var bt := LevelDefs.bevel_target_width(level)
	var c := Color("ffd23f")
	_dashed_h(-hg - bt, c, 0.3, 1.2, 0.8)
	_dashed_h(hg + bt, c, 0.3, 1.2, 0.8)


func _draw_clean_guides() -> void:
	var hg := half_gap()
	var z: float = level.clean_zone
	var chalk := Color("7ef0ff")
	_dashed_h(-hg - z, chalk, 0.35, 3.0, 2.0)
	_dashed_h(hg + z, chalk, 0.35, 3.0, 2.0)


# Oxide colours from cool to hot: straw, gold, purple, blue, grey.
const HEAT_STOPS := [
	[0.40, Color(0.85, 0.78, 0.50, 0.0)],
	[0.55, Color(0.86, 0.72, 0.40, 0.45)],
	[0.75, Color(0.78, 0.50, 0.22, 0.55)],
	[0.95, Color(0.52, 0.30, 0.55, 0.6)],
	[1.20, Color(0.25, 0.38, 0.75, 0.6)],
	[1.50, Color(0.42, 0.43, 0.46, 0.7)],
]


func _heat_color(h: float) -> Color:
	if h <= HEAT_STOPS[0][0]:
		return HEAT_STOPS[0][1]
	for i in range(1, HEAT_STOPS.size()):
		if h <= HEAT_STOPS[i][0]:
			var t: float = (h - HEAT_STOPS[i - 1][0]) / (HEAT_STOPS[i][0] - HEAT_STOPS[i - 1][0])
			return (HEAT_STOPS[i - 1][1] as Color).lerp(HEAT_STOPS[i][1], t)
	return HEAT_STOPS[-1][1]


func _draw_weld() -> void:
	var s := WeldSim.SAMPLE
	var n := weld.n
	# Heat tint: soft oxide-coloured bands fading out from the joint, and the fused
	# (autogenous) track where the puddle passed. Each is one batched strip.
	var xs := PackedFloat32Array()
	var zero := PackedFloat32Array()
	var up := PackedFloat32Array()
	var down := PackedFloat32Array()
	var hot := PackedColorArray()
	var fade := PackedColorArray()
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	var track_col := PackedColorArray()
	xs.resize(n)
	zero.resize(n)
	up.resize(n)
	down.resize(n)
	hot.resize(n)
	fade.resize(n)
	left.resize(n)
	right.resize(n)
	track_col.resize(n)
	var dull := Color(0.46, 0.46, 0.48)
	var shiny := Color(0.66, 0.66, 0.68)
	var reactive := weld.react > 0.0
	# Aluminium doesn't colour up when hot; stainless colours up a lot.
	var tint_k: float = {"aluminium": 0.25, "stainless": 1.25}.get(level.material, 1.0)
	var any_heat := false
	var any_track := false
	for i in n:
		var h := weld.max_heat[i]
		xs[i] = i * s
		var w := 3.0 + h * 7.0
		up[i] = -w
		down[i] = w
		if h >= 0.45:
			any_heat = true
			hot[i] = _heat_color(h)
			hot[i].a = minf(1.0, hot[i].a * tint_k)
			if reactive:
				hot[i] = Materials.oxide_color(weld.oxid[i])
				hot[i].a = 0.75
			var e := _heat_color(h * 0.6)
			e.a = 0.0
			fade[i] = e
		else:
			var cold := _heat_color(h)
			cold.a = 0.0
			hot[i] = cold
			fade[i] = cold
		if weld.right_cov[i] > weld.left_cov[i]:
			any_track = true
			left[i] = weld.left_cov[i]
			right[i] = weld.right_cov[i]
		else:
			left[i] = 0.0
			right[i] = 0.0
		track_col[i] = dull.lerp(shiny, clampf(weld.fill[i], 0.0, 1.5))
		if reactive and weld.oxid[i] > 0.03:
			track_col[i] = track_col[i].lerp(Materials.oxide_color(weld.oxid[i]), 0.8)
	if any_heat:
		DrawUtil.strip(_ci, xs, zero, up, hot, fade)
		DrawUtil.strip(_ci, xs, zero, down, hot, fade)
	if any_track:
		DrawUtil.strip(_ci, xs, left, right, track_col, track_col)
	# Tack welds that haven't been melted in yet.
	for tx in LevelDefs.tack_positions(level):
		var ti := clampi(int(round(tx / s)), 0, n - 1)
		if weld.max_heat[ti] < WeldSim.MELT:
			var tp := Vector2(tx, 0)
			_ci.draw_circle(tp, 2.6, INK)
			_ci.draw_circle(tp, 2.2, Color(0.55, 0.55, 0.58))
			_ci.draw_circle(tp + Vector2(-0.5, -0.6), 1.0, Color(0.8, 0.8, 0.82))
	# Stack of dimes: each dab leaves a ripple; newer ones overlap older ones.
	for d in weld.dimes:
		var p: Vector2 = d.pos
		var r: float = d.r
		var h: float = d.heat
		var base := Color(0.80, 0.81, 0.83)
		var rim := Color(0.80, 0.62, 0.36)
		if reactive:
			var ox := weld.oxid[clampi(int(round(p.x / s)), 0, n - 1)]
			base = Materials.oxide_color(ox)
			rim = base.darkened(0.25)
		elif h > weld.overheat:
			base = Color(0.56, 0.56, 0.58)
			rim = Color(0.35, 0.35, 0.40)
		elif h < 0.7:
			base = Color(0.70, 0.71, 0.73)
			rim = Color(0.62, 0.62, 0.62)
		_ci.draw_circle(p, r, rim.darkened(0.2))
		_ci.draw_circle(p + Vector2(0.12, 0), r * 0.88, base.darkened(0.12))
		_ci.draw_circle(p + Vector2(0.3, 0), r * 0.62, base)
		_ci.draw_arc(p, r * 0.94, PI * 0.5, PI * 1.5, 24, base.darkened(0.5), 0.25)
		_ci.draw_arc(p + Vector2(-r * 0.1, -r * 0.2), r * 0.5, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.55), 0.35)
	# Porosity: pinholes where the gas blew off the puddle.
	if weld.gas_tracked:
		for i in range(0, n, 2):
			if weld.pores[i] > 0.06:
				var pp := Vector2(i * s, 0.6 * sin(i * 1.7))
				_ci.draw_circle(pp, 0.45, Color(0.1, 0.08, 0.1, 0.9))
				_ci.draw_circle(pp + Vector2(0.12, 0.12), 0.2, Color(1, 1, 1, 0.3))
	# Burn-through holes.
	for i in weld.n:
		if weld.burned[i]:
			var p := Vector2(i * s, 0)
			_ci.draw_circle(p, 1.1, Color(0.95, 0.45, 0.1, 0.8))
			_ci.draw_circle(p, 0.85, Color(0.02, 0.02, 0.02))


func _draw_puddle() -> void:
	var p := weld.torch
	var flicker := 0.85 + 0.15 * sin(_time * 53.0) * sin(_time * 31.0)
	DrawUtil.glow(_ci, p, 24.0 * flicker, Color(1.0, 0.55, 0.2, 0.42))
	if weld.shown_radius > 0.0:
		var r := weld.shown_radius
		_ci.draw_circle(p, r, Color(1.0, 0.62, 0.25, 0.95))
		_ci.draw_circle(p, r * 0.78, Color(1.0, 0.86, 0.55))
		_ci.draw_circle(p + Vector2(-r * 0.2, -r * 0.2), r * 0.4, Color(1, 1, 0.92))
	_ci.draw_circle(p, 0.9 * flicker, Color(0.85, 0.92, 1.0))
	_ci.draw_circle(p, 0.5, Color.WHITE)


## Wind streaks blowing across the bench while a gust is on.
func _draw_draft() -> void:
	var vis := _visible_rect()
	var d := draft_dir.normalized()
	var a := clampf(draft_level, 0.0, 1.0)
	for k in 26:
		var u := fmod(k * 0.379 + _time * (0.55 + (k % 4) * 0.12) * (0.5 + a), 1.0)
		var across := fmod(k * 0.6180339 * 997.0, 1.0)
		var start := vis.position + Vector2(across * vis.size.x * 1.2 - vis.size.x * 0.1, -vis.size.y * 0.15)
		var p := start + d * u * vis.size.y * 1.3
		var streak := 10.0 + (k % 3) * 6.0
		_ci.draw_line(p, p + d * streak, Color(0.85, 0.95, 1.0, 0.35 * a), 0.5 + (k % 2) * 0.3)


## Shielding gas: a soft blue cloud around the cup (pushed about by the wind), plus the
## trailing shield's copper box behind the torch on titanium jobs.
func _draw_gas() -> void:
	var c := weld.gas_pos + weld.draft * (1.0 if weld.arc_on else 0.5)
	var r := WeldSim.GAS_RADIUS * (1.0 if weld.arc_on else 0.85)
	var a := 0.16 if weld.arc_on else 0.1
	_ci.draw_circle(c, r, Color(0.55, 0.8, 1.0, a))
	_ci.draw_arc(c, r, 0, TAU, 32, Color(0.7, 0.9, 1.0, a * 2.2), 0.25)
	if weld.trail > 0.0 and weld.arc_on:
		var box := Rect2(c.x - weld.trail, c.y - r * 0.8, weld.trail, r * 1.6)
		_ci.draw_rect(box, Color(0.55, 0.8, 1.0, a * 0.8))
		_ci.draw_rect(box, Color(0.85, 0.5, 0.25, 0.7), false, 0.4)
	if weld.puddle_exposed():
		_ci.draw_arc(weld.torch, 2.0 + 0.5 * sin(_time * 20.0), 0, TAU, 16, Color(1, 0.3, 0.3, 0.8), 0.35)


func _draw_particles() -> void:
	for p in _particles:
		var c: Color = p.color
		c.a *= clampf(p.life * 4.0, 0.0, 1.0)
		if p.streak:
			_ci.draw_line(p.pos, p.pos - p.vel * 0.03, c, p.size)
		else:
			_ci.draw_circle(p.pos, p.size, c)


func _draw_tool() -> void:
	var p := tool_pos
	var away := -1.0 if p.y < 0 else 1.0   # direction away from the joint
	match tool:
		Tool.GRINDER:
			var body_dir := Vector2(0.35, away).normalized()
			var body_start := p + body_dir * (GRINDER_R + 1.5)
			_ci.draw_line(body_start + Vector2(1, 1.5), body_start + body_dir * 22.0 + Vector2(1, 1.5), Color(0, 0, 0.1, 0.3), 7.5)
			_capsule(body_start, body_start + body_dir * 14.0, 3.2, Color("1fc8b8"))
			_capsule(body_start + body_dir * 15.0, body_start + body_dir * 22.0, 2.8, Color("2b2b3a"))
			_ci.draw_circle(body_start + body_dir * 4.0, 1.0, Color("ffd23f"))
			_ci.draw_arc(p, GRINDER_R + 1.0, body_dir.angle() + PI * 0.55, body_dir.angle() + PI * 1.45, 16, INK, 1.4)
			_ci.draw_arc(p, GRINDER_R + 1.0, body_dir.angle() + PI * 0.55, body_dir.angle() + PI * 1.45, 16, Color("ffd23f"), 0.7)
			_ci.draw_circle(p, GRINDER_R, Color(0.35, 0.33, 0.32, 0.55))
			for k in 3:
				var a := _spin + k * TAU / 3.0
				_ci.draw_line(p, p + Vector2.from_angle(a) * GRINDER_R, Color(0.9, 0.9, 0.9, 0.5), 0.2)
			_ci.draw_arc(p, GRINDER_R, 0, TAU, 32, Color(1, 1, 1, 0.9), 0.18)
		Tool.WIRE_WHEEL:
			_ci.draw_circle(p, WHEEL_R + 0.4, Color(INK, 0.6))
			_ci.draw_circle(p, WHEEL_R, Color(0.85, 0.65, 0.25, 0.45))
			for k in 16:
				var a := _spin * 1.3 + k * TAU / 16.0
				_ci.draw_line(p + Vector2.from_angle(a) * 0.8, p + Vector2.from_angle(a) * WHEEL_R, Color(0.85, 0.7, 0.4, 0.85), 0.15)
			_ci.draw_circle(p, 0.8, Color(0.3, 0.3, 0.32))
			_ci.draw_arc(p, WHEEL_R, 0, TAU, 32, Color(1, 1, 1, 0.8), 0.15)
		Tool.ACETONE:
			var bottle := p + Vector2(6, away * 9)
			_ci.draw_line(bottle, p, INK, 1.0)
			_ci.draw_line(bottle, p, Color("eeeeee"), 0.5)
			_outlined_rect(Rect2(bottle - Vector2(2.5, 4.5), Vector2(5, 9)), Color("ff4d4d"), 1.0)
			_ci.draw_rect(Rect2(bottle - Vector2(2.5, 1.0), Vector2(5, 2)), Color("fff6e5"))
			_ci.draw_rect(Rect2(bottle - Vector2(1.8, 3.8), Vector2(1.0, 7.6)), Color(1, 1, 1, 0.3))
			_ci.draw_arc(p, SPRAY_R, 0, TAU, 32, Color(0.7, 0.9, 1.0, 0.8), 0.15)
		Tool.RAG:
			var wob := Vector2(sin(_time * 18.0), cos(_time * 14.0)) * (0.4 if tool_active else 0.0)
			var q := p + wob
			_ci.draw_circle(q, RAG_R + 0.45, INK)
			_ci.draw_circle(q, RAG_R, Color("7fb2ff"))
			_ci.draw_circle(q + Vector2(-1.2, -1.0), RAG_R * 0.55, Color(0.82, 0.88, 0.95, 0.9))
			for k in 4:
				var a := k * 1.7 + 0.3
				_ci.draw_line(q + Vector2.from_angle(a) * 1.0, q + Vector2.from_angle(a + 0.6) * 3.4, Color(0.55, 0.62, 0.72, 0.8), 0.2)
		Tool.TORCH:
			# Torch leans back from the direction of travel; cup sits just behind the arc.
			var cup := p + Vector2(-2.2, -3.2)
			_capsule(cup + Vector2(-2, -4), cup + Vector2(-12, -26), 2.0, Color("2b2b3a"))
			_capsule(cup + Vector2(-9, -19), cup + Vector2(-11, -24), 2.2, Color("8a5cff"))
			_ci.draw_circle(cup, 3.1, INK)
			_ci.draw_circle(cup, 2.6, Color("f28c6a"))
			_ci.draw_circle(cup, 1.4, Color(0.3, 0.25, 0.25, 0.9))
			_ci.draw_line(cup, p, Color(0.6, 0.6, 0.65), 0.35)
			# Filler rod comes in from the front.
			var tip := p + Vector2(4.5, -3.5).lerp(Vector2(1.6, -0.8), dab_anim)
			_ci.draw_line(tip + Vector2(16, -22), tip, Materials.get_mat(level.material).rod, 0.55)
			if not (weld and weld.arc_on):
				_ci.draw_arc(p, 1.2, 0, TAU, 16, Color(1, 1, 1, 0.8), 0.15)
