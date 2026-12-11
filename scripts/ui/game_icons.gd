class_name GameIcons
extends RefCounted
## Procedural, chunky, outlined icons. Every icon is drawn in a box of `s` pixels centred at `c`.

const INK := Color("1a1030")


static func draw(ci: CanvasItem, kind: String, c: Vector2, s: float, t := 0.0) -> void:
	var u := s / 100.0   # 1 unit = 1% of the icon size
	match kind:
		"grinder":
			# Angle grinder, side-on: motor body, gear head, side handle, guard and disc.
			_capsule(ci, c + Vector2(-6, -14) * u, c + Vector2(40, -14) * u, 13 * u, UIKit.TEAL)
			for k in 3:
				ci.draw_line(c + Vector2(14 + k * 8, -24) * u, c + Vector2(14 + k * 8, -4) * u, INK, 3 * u)
			_capsule(ci, c + Vector2(40, -14) * u, c + Vector2(48, -14) * u, 10 * u, Color("2b2b3a"))
			_round_rect(ci, Rect2(c + Vector2(-34, -28) * u, Vector2(28, 26) * u), 6 * u, Color("3a3f50"))
			_capsule(ci, c + Vector2(-20, -28) * u, c + Vector2(-20, -46) * u, 6 * u, Color("2b2b3a"))
			ci.draw_line(c + Vector2(-20, -2) * u, c + Vector2(-20, 10) * u, INK, 8 * u)
			# Disc seen slightly from above: a flat ellipse, spinning.
			ci.draw_set_transform(c + Vector2(-20, 14) * u, 0.0, Vector2(1.0, 0.32))
			ci.draw_circle(Vector2.ZERO, 40 * u, INK)
			ci.draw_circle(Vector2.ZERO, 35 * u, Color("8d93a6"))
			ci.draw_arc(Vector2.ZERO, 26 * u, t * 8.0, t * 8.0 + 1.6, 12, Color.WHITE, 6 * u)
			ci.draw_circle(Vector2.ZERO, 8 * u, INK)
			ci.draw_arc(Vector2.ZERO, 40 * u, PI * 1.05, PI * 1.95, 16, UIKit.YELLOW, 12 * u)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"wirewheel":
			_disc(ci, c, 40 * u, Color("c99a3d"))
			for k in 18:
				var a := t * 6.0 + k * TAU / 18.0
				ci.draw_line(c + Vector2.from_angle(a) * 14 * u, c + Vector2.from_angle(a) * 38 * u, UIKit.YELLOW.lightened(0.3), 3 * u)
			_disc(ci, c, 14 * u, Color("5b5f70"))
			ci.draw_circle(c, 5 * u, INK)
		"acetone":
			_round_rect(ci, Rect2(c + Vector2(-22, -18) * u, Vector2(44, 62) * u), 10 * u, UIKit.RED)
			_round_rect(ci, Rect2(c + Vector2(-22, 2) * u, Vector2(44, 18) * u), 4 * u, UIKit.CREAM, false)
			_round_rect(ci, Rect2(c + Vector2(-10, -34) * u, Vector2(20, 18) * u), 4 * u, Color("eeeeee"))
			_round_rect(ci, Rect2(c + Vector2(-4, -44) * u, Vector2(30, 10) * u), 4 * u, Color("444455"))
			for k in 3:
				ci.draw_circle(c + Vector2(34 + k * 6, -46 + k * 6 - k * k * 2) * u, (5 - k) * u, Color(0.7, 0.9, 1.0, 0.9))
		"rag":
			var pts := PackedVector2Array()
			for k in 14:
				var a := k * TAU / 14.0
				var r := (36.0 + 6.0 * sin(k * 2.7)) * u
				pts.append(c + Vector2.from_angle(a) * r)
			_poly(ci, pts, UIKit.BLUE.lightened(0.25))
			ci.draw_polyline(PackedVector2Array([c + Vector2(-20, -8) * u, c + Vector2(0, 4) * u, c + Vector2(22, -4) * u]), UIKit.BLUE.darkened(0.2), 4 * u)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-16, 14) * u, c + Vector2(4, 20) * u, c + Vector2(18, 12) * u]), UIKit.BLUE.darkened(0.2), 4 * u)
		"torch":
			_capsule(ci, c + Vector2(-6, -6) * u, c + Vector2(30, 38) * u, 13 * u, Color("2b2b3a"))
			_capsule(ci, c + Vector2(-14, -16) * u, c + Vector2(-2, -2) * u, 15 * u, Color("f28c6a"))
			ci.draw_line(c + Vector2(-16, -18) * u, c + Vector2(-30, -34) * u, INK, 7 * u)
			ci.draw_line(c + Vector2(-16, -18) * u, c + Vector2(-30, -34) * u, Color("d8e3ff"), 3.5 * u)
			var flick := 1.0 + 0.15 * sin(t * 40.0)
			ci.draw_circle(c + Vector2(-34, -38) * u, 12 * u * flick, Color(1.0, 0.6, 0.2, 0.5))
			ci.draw_circle(c + Vector2(-34, -38) * u, 6 * u * flick, Color(1, 0.95, 0.7))
		"prep":
			draw(ci, "grinder", c, s, t)
		"clean":
			draw(ci, "acetone", c, s, t)
		"weld":
			draw(ci, "torch", c, s, t)
		"campaign":
			# Two plates and a bead.
			_round_rect(ci, Rect2(c + Vector2(-42, -30) * u, Vector2(84, 26) * u), 6 * u, Color("9aa3b8"))
			_round_rect(ci, Rect2(c + Vector2(-42, 4) * u, Vector2(84, 26) * u), 6 * u, Color("9aa3b8"))
			for k in 6:
				_disc(ci, c + Vector2(-34 + k * 12, 0) * u, 11 * u, Color("e8e2d2"))
			ci.draw_circle(c + Vector2(38, 0) * u, 14 * u, Color(1, 0.7, 0.3, 0.6))
			ci.draw_circle(c + Vector2(38, 0) * u, 8 * u, Color(1, 0.95, 0.75))
		"rhythm":
			for k in 3:
				var y := (-30 + k * 26) * u
				_disc(ci, c + Vector2(-14 + k * 14, y), 14 * u, [UIKit.PINK, UIKit.YELLOW, UIKit.TEAL][k])
			ci.draw_arc(c + Vector2(14, 22) * u, 22 * u, 0, TAU, 24, INK, 8 * u)
			ci.draw_arc(c + Vector2(14, 22) * u, 22 * u, 0, TAU, 24, UIKit.CREAM, 4 * u)
		"robot":
			_round_rect(ci, Rect2(c + Vector2(-30, -26) * u, Vector2(60, 46) * u), 12 * u, Color("9aa3b8"))
			_disc(ci, c + Vector2(-12, -4) * u, 9 * u, UIKit.TEAL)
			_disc(ci, c + Vector2(12, -4) * u, 9 * u, UIKit.TEAL)
			ci.draw_line(c + Vector2(0, -26) * u, c + Vector2(0, -40) * u, INK, 6 * u)
			_disc(ci, c + Vector2(0, -42) * u, 7 * u, UIKit.RED)
			_round_rect(ci, Rect2(c + Vector2(-18, 22) * u, Vector2(36, 16) * u), 5 * u, Color("6b7287"))
		"pause":
			_round_rect(ci, Rect2(c + Vector2(-22, -26) * u, Vector2(16, 52) * u), 5 * u, UIKit.CREAM)
			_round_rect(ci, Rect2(c + Vector2(6, -26) * u, Vector2(16, 52) * u), 5 * u, UIKit.CREAM)
		"sound_on", "sound_off":
			_poly(ci, PackedVector2Array([c + Vector2(-34, -12) * u, c + Vector2(-18, -12) * u, c + Vector2(2, -30) * u, c + Vector2(2, 30) * u, c + Vector2(-18, 12) * u, c + Vector2(-34, 12) * u]), UIKit.CREAM)
			if kind == "sound_on":
				ci.draw_arc(c + Vector2(4, 0) * u, 18 * u, -0.9, 0.9, 10, UIKit.CREAM, 6 * u)
				ci.draw_arc(c + Vector2(4, 0) * u, 32 * u, -0.9, 0.9, 12, UIKit.CREAM, 6 * u)
			else:
				ci.draw_line(c + Vector2(14, -14) * u, c + Vector2(38, 14) * u, UIKit.RED, 7 * u)
				ci.draw_line(c + Vector2(38, -14) * u, c + Vector2(14, 14) * u, UIKit.RED, 7 * u)
		"music_on", "music_off":
			# Two beamed eighth notes.
			var stem_l := c + Vector2(-10, 16) * u
			var stem_r := c + Vector2(22, 10) * u
			_poly(ci, PackedVector2Array([stem_l + Vector2(0, -44) * u, stem_r + Vector2(0, -44) * u, stem_r + Vector2(0, -32) * u, stem_l + Vector2(0, -32) * u]), UIKit.CREAM)
			ci.draw_line(stem_l + Vector2(0, -44) * u, stem_l, UIKit.CREAM, 6 * u)
			ci.draw_line(stem_r + Vector2(0, -44) * u, stem_r, UIKit.CREAM, 6 * u)
			for h in [stem_l, stem_r]:
				ci.draw_set_transform(h + Vector2(-9, 0) * u, -0.4, Vector2(1.0, 0.72))
				ci.draw_circle(Vector2.ZERO, 12 * u, UIKit.CREAM)
				ci.draw_set_transform(Vector2.ZERO)
			if kind == "music_off":
				ci.draw_line(c + Vector2(-32, -30) * u, c + Vector2(32, 30) * u, UIKit.INK, 13 * u)
				ci.draw_line(c + Vector2(-32, -30) * u, c + Vector2(32, 30) * u, UIKit.RED, 7 * u)
		"check":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-26, 0) * u, c + Vector2(-8, 18) * u, c + Vector2(26, -20) * u]), INK, 16 * u)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-26, 0) * u, c + Vector2(-8, 18) * u, c + Vector2(26, -20) * u]), Color.WHITE, 9 * u)
		"arrow":
			_poly(ci, PackedVector2Array([c + Vector2(-20, -30) * u, c + Vector2(28, 0) * u, c + Vector2(-20, 30) * u]), Color.WHITE)
		"lock":
			ci.draw_arc(c + Vector2(0, -10) * u, 16 * u, PI, TAU, 12, INK, 12 * u)
			ci.draw_arc(c + Vector2(0, -10) * u, 16 * u, PI, TAU, 12, Color("c8c3dd"), 6 * u)
			_round_rect(ci, Rect2(c + Vector2(-24, -10) * u, Vector2(48, 38) * u), 8 * u, Color("c8c3dd"))


static func star(ci: CanvasItem, c: Vector2, r: float, filled: bool, color := UIKit.YELLOW) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var rad := r if k % 2 == 0 else r * 0.48
		pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * rad)
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, INK, maxf(3.0, r * 0.22), true)
	if filled:
		ci.draw_colored_polygon(pts, color)
		var hi := PackedVector2Array()
		for p in pts:
			hi.append(c + (p - c) * 0.55 + Vector2(-r * 0.08, -r * 0.1))
		ci.draw_colored_polygon(hi, color.lightened(0.35))
	else:
		ci.draw_colored_polygon(pts, Color(1, 1, 1, 0.12))


static func _disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r + maxf(2.0, r * 0.18), INK)
	ci.draw_circle(c, r, col)
	ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.35, col.lightened(0.3))


static func _capsule(ci: CanvasItem, a: Vector2, b: Vector2, r: float, col: Color) -> void:
	ci.draw_line(a, b, INK, r * 2.0 + maxf(4.0, r * 0.4))
	ci.draw_circle(a, r + maxf(2.0, r * 0.2), INK)
	ci.draw_circle(b, r + maxf(2.0, r * 0.2), INK)
	ci.draw_line(a, b, col, r * 2.0)
	ci.draw_circle(a, r, col)
	ci.draw_circle(b, r, col)
	ci.draw_line(a + Vector2(-r * 0.3, -r * 0.4), b + Vector2(-r * 0.3, -r * 0.4), col.lightened(0.25), r * 0.5)


static func _round_rect(ci: CanvasItem, r: Rect2, radius: float, col: Color, outline := true) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	if outline:
		sb.border_color = INK
		sb.set_border_width_all(int(maxf(2.0, radius * 0.45)))
		sb.expand_margin_left = sb.border_width_left
		sb.expand_margin_right = sb.border_width_left
		sb.expand_margin_top = sb.border_width_left
		sb.expand_margin_bottom = sb.border_width_left
	ci.draw_style_box(sb, r)


static func _poly(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	var o := pts.duplicate()
	o.append(pts[0])
	ci.draw_polyline(o, INK, 7.0, true)
	ci.draw_colored_polygon(pts, col)
