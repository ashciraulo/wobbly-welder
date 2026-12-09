class_name StarRow
extends Control
## Draws earned/unearned stars as shapes (no font glyphs needed).

var stars := 0:
	set(v):
		stars = v
		queue_redraw()
var total := 3
var pop := 0.0


func _init(p_stars := 0, star_size := 32.0) -> void:
	stars = p_stars
	custom_minimum_size = Vector2(star_size * 3.4, star_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := size.y * 0.5
	var step := size.x / total
	for i in total:
		var c := Vector2(step * (i + 0.5), r)
		var pts := PackedVector2Array()
		for k in 10:
			var rad := r if k % 2 == 0 else r * 0.45
			pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * rad)
		if i < stars:
			draw_colored_polygon(pts, UIKit.ACCENT)
		else:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.08))
		pts.append(pts[0])
		draw_polyline(pts, UIKit.ACCENT if i < stars else Color(1, 1, 1, 0.3), maxf(1.5, r * 0.08), true)
