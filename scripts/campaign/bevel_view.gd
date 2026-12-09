class_name BevelView
extends Node2D
## The prep stage, seen end-on: looking along the joint at the ends of both plates, so you
## can see the bevel angle you're grinding. Left plate = the top plate in the bench view.
## Aim the angle grinder (the disc tilts toward wherever you point, pivoting at the root of
## the plate you're on) and hold to grind.

const INK := Color("1a1030")
const STEEL := Color("7a8196")
const STEEL_DARK := Color("4a5064")
const SCALE := Color("2c313d")
const GROUND := Color("eef1f7")
const DISC_R := 9.0          # drawn disc radius in grinder units (stylised, much smaller than a real 115 mm disc)
const GRINDER_SCALE := 0.55  # the grinder is drawn smaller than the plates so it never hides the cut
const AIM_TIME := 0.06       # s, smoothing on the grinder tilt so a jittery hand doesn't facet the face
const SETTLE_TIME := 0.15    # s after pressing before the disc bites, so you see the tilt first (touch has no hover)

var level: Dictionary
var bevels: Array = []       # [left, right] BevelGrind
var show_guides := false:    # tutorial: target line and live angle
	set(v):
		show_guides = v
		queue_redraw()
var active := false          # grinding right now
var aim_side := 0            # which plate the pointer is over: 0 left, 1 right
var aim_angle := 30.0        # smoothed tilt of the disc from vertical, degrees
var pointer_visible := false
var px_per_mm := 30.0
var origin := Vector2.ZERO   # screen position of the gap centre at bench height

var _grinder_layer: Painter
var _hold_time := 0.0
var _particles: Array[Dictionary] = []
var _time := 0.0
var _spin := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_level: Dictionary, p_bevels: Array) -> void:
	level = p_level
	bevels = p_bevels
	# The grinder sits on its own layer above the sparks.
	_grinder_layer = Painter.new(_draw_grinder)
	add_child(_grinder_layer)


func layout(screen: Vector2) -> void:
	var span := BevelGrind.SPAN * 2.0 + float(level.gap) + 4.0
	px_per_mm = minf(screen.x * 0.8 / span, screen.y * 0.36 / float(level.thickness))
	origin = Vector2(screen.x * 0.5, screen.y * 0.66)
	queue_redraw()


## Screen position of plate point (x from the edge, y height) on side 0 (left) or 1 (right).
func to_screen(side: int, p: Vector2) -> Vector2:
	var sgn := -1.0 if side == 0 else 1.0
	return origin + Vector2(sgn * (float(level.gap) * 0.5 + p.x) * px_per_mm, -p.y * px_per_mm)


## The tilt the pointer asks for, pivoting at the root of the plate it's over.
func angle_for_pointer(screen_p: Vector2) -> Dictionary:
	var side := 0 if screen_p.x < origin.x else 1
	var root := to_screen(side, Vector2(0.0, float(level.land)))
	var v := screen_p - root
	var into := -v.x if side == 0 else v.x     # toward the plate
	var up := -v.y
	var a := rad_to_deg(atan2(into, maxf(up, 0.001)))
	return {"side": side, "angle": clampf(a, BevelGrind.MIN_ANGLE, BevelGrind.MAX_ANGLE)}


## Called every frame. Returns how much metal came off.
func update(dt: float, screen_p: Vector2, holding: bool) -> float:
	_time += dt
	_spin += dt * (40.0 if holding else 0.0)
	var want := angle_for_pointer(screen_p)
	var pressed_now := holding and not active
	if pressed_now or (not holding and want.side != aim_side):
		# A fresh press (or hovering over the other plate) snaps the aim; while holding,
		# the plate you started on stays locked even if the pointer strays across the gap.
		aim_side = want.side
		aim_angle = want.angle
	elif want.side == aim_side:
		aim_angle = lerpf(aim_angle, want.angle, 1.0 - exp(-dt / AIM_TIME))
	active = holding
	_hold_time = _hold_time + dt if holding else 0.0
	var removed := 0.0
	if holding and _hold_time >= SETTLE_TIME:
		var b: BevelGrind = bevels[aim_side]
		removed = b.grind(aim_angle, dt)
		if removed > 0.0:
			_emit_sparks(int(ceil(removed * 40.0)) + 1)
	for i in range(_particles.size() - 1, -1, -1):
		var p := _particles[i]
		p.life -= dt
		if p.life <= 0.0:
			_particles.remove_at(i)
			continue
		p.vel += Vector2(0, 900) * dt
		p.pos += p.vel * dt
	# The plates only change when metal comes off; the grinder and sparks move every frame.
	if removed > 0.0:
		queue_redraw()
	_grinder_layer.queue_redraw()
	return removed


func _emit_sparks(count: int) -> void:
	var b: BevelGrind = bevels[aim_side]
	var th := deg_to_rad(aim_angle)
	var sgn := -1.0 if aim_side == 0 else 1.0
	var u := Vector2(sgn * sin(th), -cos(th))      # up the face, on screen
	var m := Vector2(-sgn * cos(th), -sin(th))     # away from the metal, on screen
	# Sparks fly off the bottom of the cut, down the face and out into the gap.
	var y := clampf(b.land() + 0.5, 0.0, float(level.thickness))
	var d := b.contact_d(aim_angle)
	var at := to_screen(aim_side, Vector2(BevelGrind.face_x(d, y, aim_angle), y))
	var dir := (-u + m * 0.35).normalized()
	for i in mini(count, 10):
		var a := dir.angle() + _rng.randf_range(-0.45, 0.45)
		_particles.append({
			"pos": at, "vel": Vector2.from_angle(a) * _rng.randf_range(350.0, 900.0),
			"life": _rng.randf_range(0.15, 0.5),
			"color": [UIKit.YELLOW, UIKit.ORANGE, Color.WHITE][_rng.randi() % 3],
		})


# --- drawing --------------------------------------------------------------------------

func _draw() -> void:
	if bevels.is_empty():
		return
	var sz := get_viewport_rect().size
	var s := px_per_mm
	# Workshop backdrop and the fixture table, edge-on.
	draw_rect(Rect2(Vector2.ZERO, sz), Color("223a66"))
	DrawUtil.glow(self, origin + Vector2(0, -s * 4.0), sz.x * 0.45, Color(1, 0.7, 0.4, 0.18))
	var table_top := origin.y
	draw_rect(Rect2(0, table_top, sz.x, sz.y - table_top), Color("2e4a7d"))
	draw_rect(Rect2(0, table_top, sz.x, 10), Color("3d5f99"))
	draw_rect(Rect2(0, table_top + 10, sz.x, 4), INK)
	draw_rect(Rect2(0, table_top + 34, sz.x, 6), Color("3d5f99"))
	for side in 2:
		_draw_plate(side)
	if show_guides:
		_draw_guides()
	# Captions under each plate.
	for side in 2:
		var b: BevelGrind = bevels[side]
		var lbl := "LEFT PLATE" if side == 0 else "RIGHT PLATE"
		var c := to_screen(side, Vector2(BevelGrind.SPAN * 0.5, 0)) + Vector2(-120, 52)
		UIKit.draw_text(self, c, lbl, 24, UIKit.CREAM if b.is_ground() else UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 240, 8)


func _draw_plate(side: int) -> void:
	var b: BevelGrind = bevels[side]
	var t: float = level.thickness
	var s := px_per_mm
	var sz := get_viewport_rect().size
	# Square stock beyond the modelled span, out to the screen edge.
	var far_a := to_screen(side, Vector2(BevelGrind.SPAN - 0.2, 0))
	var far_x := 0.0 if side == 0 else sz.x
	var r := Rect2(Vector2(minf(far_a.x, far_x), far_a.y - t * s), Vector2(absf(far_x - far_a.x), t * s))
	draw_rect(r.grow(3.0), INK)
	# Outline, then the body and mill scale over it.
	var pts := PackedVector2Array()
	pts.append(to_screen(side, Vector2(0, 0)))
	for i in b.n:
		pts.append(to_screen(side, Vector2(b.x_of(i), b.h[i])))
	pts.append(to_screen(side, Vector2(BevelGrind.SPAN, 0)))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, INK, 6.0)
	# Body: a vertical gradient strip, darker at the bottom.
	var xs := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var bots := PackedFloat32Array()
	var ct := PackedColorArray()
	var cb := PackedColorArray()
	for i in b.n:
		var p := to_screen(side, Vector2(b.x_of(i), b.h[i]))
		xs.append(p.x)
		tops.append(p.y)
		bots.append(origin.y)
		ct.append(STEEL.lightened(0.15))
		cb.append(STEEL_DARK)
	DrawUtil.strip(self, xs, tops, bots, ct, cb)
	# End-grain shading on the square stock to match.
	draw_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([STEEL.lightened(0.15), STEEL.lightened(0.15), STEEL_DARK, STEEL_DARK]))
	# Surface: dark mill scale on the untouched top, bright where it's been ground.
	var surf := PackedVector2Array()
	var surf_cols := PackedColorArray()
	for i in b.n:
		surf.append(to_screen(side, Vector2(b.x_of(i), b.h[i])))
		surf_cols.append(GROUND if b.h[i] < t - 0.02 else SCALE)
	draw_polyline_colors(surf, surf_cols, 6.0)
	draw_line(Vector2(r.position.x, r.position.y + 2), Vector2(r.end.x, r.position.y + 2), SCALE, 7.0)
	# Root face: a short bright tick so the land is easy to judge.
	var land_top := to_screen(side, Vector2(0, b.land()))
	var land_bot := to_screen(side, Vector2(0, 0))
	draw_line(land_bot, land_top, Color("d6dbe6"), 5.0)


func _draw_guides() -> void:
	# Tutorial only: where the bevel should end up, and the live angle.
	var t: float = level.thickness
	var land: float = level.land
	var bw := LevelDefs.bevel_target_width(level)
	for side in 2:
		var a := to_screen(side, Vector2(0, land))
		var b := to_screen(side, Vector2(bw, t))
		_dashed(a, b, UIKit.YELLOW, 3.0)
		_dashed(to_screen(side, Vector2(-0.6, land)), to_screen(side, Vector2(0.9, land)), UIKit.TEAL, 3.0)
	UIKit.draw_text(self, to_screen(0, Vector2(bw + 1.0, t + 1.2)) + Vector2(-80, 0), "%d°" % int(level.bevel_angle), 26, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 160, 8)
	UIKit.draw_text(self, to_screen(1, Vector2(bw + 1.0, t + 1.2)) + Vector2(-80, 0), "%d°" % int(level.bevel_angle), 26, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 160, 8)


func _dashed(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var len := a.distance_to(b)
	var dir := (b - a) / maxf(len, 0.001)
	var d := 0.0
	while d < len:
		draw_line(a + dir * d, a + dir * minf(d + 10.0, len), col, w)
		d += 16.0


## An angle grinder seen side-on: the disc edge-on along the bevel face, the guard over its
## back half, the gear head on top of the spindle, and the motor body running parallel to
## the disc, with the side handle stub and a trigger switch.
func _draw_grinder(ci: Painter) -> void:
	for p in _particles:
		var pc: Color = p.color
		pc.a = clampf(p.life * 4.0, 0.0, 1.0)
		ci.draw_line(p.pos, p.pos - p.vel * 0.02, pc, 3.0)
	if not pointer_visible and not active:
		return
	var b: BevelGrind = bevels[aim_side]
	var th := deg_to_rad(aim_angle)
	var sgn := -1.0 if aim_side == 0 else 1.0
	var s := px_per_mm * GRINDER_SCALE
	# Plate-space directions -> screen: up the face (into the plate), and away from the metal.
	var u := Vector2(sgn * sin(th), -cos(th))
	var m := Vector2(-sgn * cos(th), -sin(th))
	var d := b.contact_d(aim_angle)
	# The disc's lower rim rests just below where it touches the metal.
	var y0 := maxf(0.0, b.contact_y(aim_angle) - 0.8)
	var base := to_screen(aim_side, Vector2(BevelGrind.face_x(d, y0, aim_angle), y0))
	# The disc's bottom rim sits at the root; the rest of the tool rides up and out of the way.
	var c := base + u * DISC_R * s * 1.05 + m * 0.6 * s
	var disc_a := c - u * DISC_R * s
	var disc_b := c + u * DISC_R * s
	# Shadow, disc (with a spinning-blur highlight), and its hub.
	ci.draw_line(disc_a + Vector2(6, 8), disc_b + Vector2(6, 8), Color(0, 0, 0.1, 0.25), 0.9 * s + 8)
	ci.draw_line(disc_a, disc_b, INK, 0.9 * s + 8.0)
	ci.draw_line(disc_a, disc_b, Color("5b5f70"), 0.9 * s)
	var blur := fposmod(_spin * 3.0, 1.0)
	ci.draw_line(disc_a.lerp(disc_b, blur * 0.7), disc_a.lerp(disc_b, blur * 0.7 + 0.3), Color(1, 1, 1, 0.35 if active else 0.0), 0.5 * s)
	# Guard over the back half of the disc.
	var g0 := c - u * DISC_R * s * 0.15 + m * 0.9 * s
	var g1 := c + u * DISC_R * s * 1.05 + m * 0.9 * s
	ci.draw_line(g0, g1, INK, 1.3 * s + 8.0)
	ci.draw_line(g0, g1, UIKit.YELLOW, 1.3 * s)
	# Spindle nut and gear head.
	var gh := c + m * 2.4 * s
	_capsule(ci, c + m * 0.8 * s, gh, 0.5 * s, Color("9aa3b8"))
	_capsule(ci, gh - u * 1.6 * s, gh + u * 2.2 * s, 1.6 * s, Color("3a3f50"))
	# Motor body, parallel to the disc, with vents and the switch.
	var b0 := gh + u * 2.6 * s + m * 0.4 * s
	var b1 := b0 + u * 13.0 * s
	_capsule(ci, b0, b1, 2.1 * s, UIKit.TEAL)
	for k in 3:
		var v := b0.lerp(b1, 0.55 + k * 0.12)
		ci.draw_line(v - m * 1.2 * s, v + m * 1.2 * s, INK, 4.0)
	_capsule(ci, b1 - u * 0.5 * s, b1 + u * 1.6 * s, 1.6 * s, Color("2b2b3a"))
	var sw := b0.lerp(b1, 0.3) - m * 2.1 * s
	_capsule(ci, sw, sw + u * 2.5 * s, 0.45 * s, UIKit.ORANGE if active else UIKit.RED)
	# Side handle, screwed into the gear head and sticking out toward you.
	ci.draw_circle(gh + m * 0.2 * s, 1.5 * s + 3.0, INK)
	ci.draw_circle(gh + m * 0.2 * s, 1.5 * s, Color("2b2b3a"))
	ci.draw_circle(gh + m * 0.2 * s + Vector2(-0.4, -0.4) * s, 0.5 * s, Color(1, 1, 1, 0.25))


func _capsule(ci: CanvasItem, a: Vector2, b: Vector2, r: float, col: Color) -> void:
	ci.draw_line(a, b, INK, r * 2.0 + 6.0)
	ci.draw_circle(a, r + 3.0, INK)
	ci.draw_circle(b, r + 3.0, INK)
	ci.draw_line(a, b, col, r * 2.0)
	ci.draw_circle(a, r, col)
	ci.draw_circle(b, r, col)
	var off := (b - a).orthogonal().normalized() * r * 0.4
	ci.draw_line(a + off, b + off, col.lightened(0.3), r * 0.5)
