class_name StarRow
extends Control
## Earned/unearned stars drawn as chunky shapes. Setting `stars` pops the newest one.

var stars := 0:
	set(v):
		if v > stars:
			_pop[clampi(v - 1, 0, 2)] = 1.0
		stars = v
		queue_redraw()
var total := 3
var _pop := [0.0, 0.0, 0.0]
var _t := 0.0


func _init(p_stars := 0, star_size := 32.0) -> void:
	stars = p_stars
	_pop = [0.0, 0.0, 0.0]
	custom_minimum_size = Vector2(star_size * 3.6, star_size * 1.15)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	for i in 3:
		_pop[i] = maxf(0.0, _pop[i] - delta * 2.5)
	queue_redraw()


func _draw() -> void:
	var step := size.x / total
	var base_r := minf(step * 0.46, size.y * 0.5)
	for i in total:
		var r := base_r * (0.85 if i != 1 else 1.0)
		var c := Vector2(step * (i + 0.5), size.y * 0.5 + (0.0 if i == 1 else r * 0.12))
		var p: float = _pop[i]
		if p > 0.0:
			r *= 1.0 + 0.5 * sin(p * PI)
			for k in 8:
				var a := k * TAU / 8.0 + i
				var d := r * (1.2 + (1.0 - p) * 0.8)
				draw_circle(c + Vector2.from_angle(a) * d, 4.0 * p + 1.0, Color(UIKit.YELLOW, p))
		GameIcons.star(self, c, r, i < stars)
