class_name BevelDiagram
extends Control
## Cross-section sketch of the joint prep: two plates, bevels, root face and gap.

var level: Dictionary


func _draw() -> void:
	if level.is_empty():
		return
	var t: float = level.thickness
	var land: float = level.land
	var gap: float = level.gap
	var bh := t - land
	var bw := LevelDefs.bevel_target_width(level)
	var span := 13.0
	var s := minf(size.x / (span * 2.0), size.y / (t * 2.2))
	var o := Vector2(size.x * 0.5, size.y * 0.5 - t * s * 0.5)
	var hg := gap * 0.5
	var steel := Color(0.55, 0.6, 0.66)
	var edge := Color(0.85, 0.88, 0.92)
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array([
			Vector2(side * span, 0), Vector2(side * (hg + bw), 0), Vector2(side * hg, bh),
			Vector2(side * hg, t), Vector2(side * span, t),
		])
		for i in pts.size():
			pts[i] = o + pts[i] * s
		draw_colored_polygon(pts, steel)
		pts.append(pts[0])
		draw_polyline(pts, edge, 2.0, true)
	var font := get_theme_default_font()
	var fs := 16
	var accent := UIKit.ACCENT
	# Bevel angle arc on the right plate.
	var pivot := o + Vector2(hg, bh) * s
	var up := Vector2(0, -1)
	var bevel_dir := (Vector2(hg + bw, 0) - Vector2(hg, bh)).normalized()
	draw_line(pivot, pivot + up * bh * s * 1.1, Color(1, 1, 1, 0.4), 1.5)
	draw_arc(pivot, bh * s * 0.7, up.angle(), bevel_dir.angle(), 16, accent, 2.0, true)
	draw_string(font, pivot + Vector2(bw * s * 0.6, -bh * s * 0.85), "%d°" % int(level.bevel_angle), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, accent)
	draw_string(font, o + Vector2(-60, t * s + 22), "gap %.1f mm" % gap, HORIZONTAL_ALIGNMENT_CENTER, 120, fs, UIKit.MUTED)
	# Root face: bracket on the right plate's square edge.
	var rf_top := o + Vector2(hg, bh) * s
	var rf_bot := o + Vector2(hg, t) * s
	draw_line(rf_top + Vector2(4, 0), rf_top + Vector2(40, 0), Color(1, 1, 1, 0.35), 1.0)
	draw_line(rf_bot + Vector2(4, 0), rf_bot + Vector2(40, 0), Color(1, 1, 1, 0.35), 1.0)
	draw_string(font, o + Vector2(span * s - 150, t * s + 22), "root face %.1f mm" % land, HORIZONTAL_ALIGNMENT_RIGHT, 150, fs, UIKit.MUTED)
	draw_string(font, o + Vector2(-span * s, -10), "%s mm %s" % [str(t), String(level.material).to_lower()], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.MUTED)
