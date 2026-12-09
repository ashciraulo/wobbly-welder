class_name HudWidgets
extends RefCounted
## Floating, game-style HUD pieces: round tool buttons, stage tracker, ring gauges, heat dial.


## Round chunky button with a drawn icon. Set `selected` for the glowing ring.
class IconButton:
	extends Button
	var icon_kind := ""
	var color := UIKit.NIGHT_2
	var key_hint := ""
	var caption := ""
	var selected := false:
		set(v):
			selected = v
			queue_redraw()
	var _t := 0.0
	var _bounce := 0.0

	func _init(p_icon: String, p_size := 92.0, p_color := UIKit.NIGHT_2) -> void:
		icon_kind = p_icon
		color = p_color
		custom_minimum_size = Vector2(p_size, p_size + 22)
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, empty)
		pressed.connect(func(): _bounce = 1.0)
		for sig in [mouse_entered, mouse_exited, button_down, button_up]:
			sig.connect(queue_redraw)

	func _process(delta: float) -> void:
		_t += delta
		# Only animate while there's something moving.
		if selected or _bounce > 0.0:
			queue_redraw()
		_bounce = maxf(0.0, _bounce - delta * 4.0)

	func _draw() -> void:
		var d := minf(size.x, size.y - 22)
		var r := d * 0.5 - 6.0
		var down := is_pressed() and is_hovered()
		var c := Vector2(size.x * 0.5, r + 6.0 + (4.0 if down else 0.0))
		var grow := 1.0 + 0.12 * sin(_bounce * PI) + (0.06 if selected else 0.0)
		r *= grow
		if selected:
			var pulse := 0.5 + 0.5 * sin(_t * 5.0)
			draw_circle(c, r + 10 + pulse * 3, Color(UIKit.YELLOW, 0.25))
		draw_circle(c + Vector2(0, 7 if not down else 2), r + 3, Color(0, 0, 0, 0.35))
		draw_circle(c + Vector2(0, 5 if not down else 1), r + 3, UIKit.INK)
		draw_circle(c, r + 3, UIKit.INK)
		var base := color.lightened(0.15) if is_hovered() else color
		if selected:
			base = UIKit.ORANGE
		draw_circle(c + Vector2(0, 4 if not down else 1), r, base.darkened(0.35))
		draw_circle(c, r, base)
		draw_circle(c + Vector2(-r * 0.2, -r * 0.3), r * 0.55, Color(1, 1, 1, 0.08))
		if disabled:
			modulate = Color(1, 1, 1, 0.5)
		GameIcons.draw(self, icon_kind, c, r * 1.25, _t if selected else 0.0)
		if key_hint != "":
			var kc := c + Vector2(r * 0.72, -r * 0.72)
			draw_circle(kc, 13, UIKit.INK)
			draw_circle(kc, 10, UIKit.CREAM)
			UIKit.draw_text(self, kc + Vector2(-10, 6), key_hint, 16, UIKit.INK, HORIZONTAL_ALIGNMENT_CENTER, 20, 0)
		if caption != "":
			UIKit.draw_text(self, Vector2(0, size.y - 2), caption, 17, UIKit.YELLOW if selected else UIKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, size.x, 6)


## Three linked badges showing Prep -> Clean -> Weld.
class StageTracker:
	extends Control
	var current := 0
	var names := ["PREP", "CLEAN", "WELD"]
	var icons := ["prep", "clean", "weld"]
	var colors := [UIKit.TEAL, UIKit.BLUE, UIKit.ORANGE]
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(330, 96)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var step := size.x / 3.0
		var y := 38.0
		draw_line(Vector2(step * 0.5, y), Vector2(step * 2.5, y), UIKit.INK, 14)
		draw_line(Vector2(step * 0.5, y), Vector2(step * (0.5 + clampf(current, 0, 2)), y), UIKit.YELLOW, 6)
		for i in 3:
			var c := Vector2(step * (i + 0.5), y)
			var active := i == current
			var r := 30.0 if active else 22.0
			if active:
				r += 2.0 * sin(_t * 4.0)
				draw_circle(c, r + 10, Color(colors[i], 0.3))
			draw_circle(c, r + 4, UIKit.INK)
			var col: Color = colors[i] if i <= current else UIKit.NIGHT_2
			draw_circle(c, r, col)
			if i < current:
				GameIcons.draw(self, "check", c, r * 1.3)
			else:
				GameIcons.draw(self, icons[i], c, r * 1.35, _t if active else 0.0)
			UIKit.draw_text(self, Vector2(c.x - 60, y + r + 24), names[i], 17 if active else 14, UIKit.CREAM if active else UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 120, 6)


## A ring gauge: 0..1 value, big centre text and a caption.
class RingGauge:
	extends Control
	var value := 0.0
	var shown := 0.0
	var color := UIKit.LIME:
		set(v):
			if v != color:
				color = v
				queue_redraw()
	var center_text := "":
		set(v):
			if v != center_text:
				center_text = v
				queue_redraw()
	var caption := ""

	func _init(p_caption := "", p_color := UIKit.LIME, p_size := 96.0) -> void:
		caption = p_caption
		color = p_color
		custom_minimum_size = Vector2(p_size, p_size + 24)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if absf(shown - value) > 0.0005:
			shown = lerpf(shown, value, 1.0 - exp(-10.0 * delta))
			queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y - 24) * 0.5 - 8.0
		var c := Vector2(size.x * 0.5, r + 8.0)
		draw_circle(c, r + 8, UIKit.INK)
		draw_circle(c, r - 6, UIKit.NIGHT)
		draw_arc(c, r, 0, TAU, 48, UIKit.NIGHT_2, 12, true)
		if shown > 0.005:
			draw_arc(c, r, -PI / 2, -PI / 2 + TAU * clampf(shown, 0, 1), 48, color, 12, true)
		UIKit.draw_text(self, c + Vector2(-r, 9), center_text, int(r * 0.6), UIKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, r * 2, 6)
		UIKit.draw_text(self, Vector2(0, size.y - 2), caption, 16, color.lightened(0.2), HORIZONTAL_ALIGNMENT_CENTER, size.x, 6)


## Half-dial with cold (blue) -> good (green) -> hot (red) bands and a needle.
class HeatDial:
	extends Control
	var heat := 0.0                 # 0..1 across the dial
	var good_from := 0.35
	var good_to := 0.7
	var label := "HEAT"
	var _shown := 0.0
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(210, 140)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		# The needle trembles while there's heat; at rest nothing needs redrawing.
		if heat > 0.001 or _shown > 0.001:
			_shown = lerpf(_shown, heat, 1.0 - exp(-12.0 * delta))
			queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y - 30)
		var r := minf(size.x * 0.5 - 14, size.y - 44)
		draw_circle(c, r + 12, UIKit.INK)
		draw_rect(Rect2(c.x - r - 14, c.y, (r + 14) * 2, 40), Color(0, 0, 0, 0))
		var bands := [[0.0, good_from, UIKit.BLUE], [good_from, good_to, UIKit.LIME], [good_to, 0.85, UIKit.ORANGE], [0.85, 1.0, UIKit.RED]]
		for b in bands:
			draw_arc(c, r - 4, PI + PI * b[0], PI + PI * b[1], 24, b[2], 16, true)
		draw_circle(c, r - 14, UIKit.NIGHT)
		var a := PI + PI * clampf(_shown, 0.0, 1.0) + 0.03 * sin(_t * 30.0) * _shown
		var tip := c + Vector2.from_angle(a) * (r - 6)
		draw_line(c, tip, UIKit.INK, 9)
		draw_line(c, tip, UIKit.CREAM, 4)
		draw_circle(c, 10, UIKit.INK)
		draw_circle(c, 6, UIKit.YELLOW)
		UIKit.draw_text(self, Vector2(0, size.y - 2), label, 18, UIKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, size.x, 6)


## Small floating text bubble that sits next to the tool (e.g. live bevel angle).
class FloatTag:
	extends Control
	var text := "":
		set(v):
			if v != text:
				text = v
				queue_redraw()
	var color := UIKit.CREAM:
		set(v):
			if v != color:
				color = v
				queue_redraw()
	var _sb: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sb = StyleBoxFlat.new()
		_sb.bg_color = UIKit.INK
		_sb.set_corner_radius_all(20)

	func _draw() -> void:
		if text == "":
			return
		var f := UIKit.title_font()
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 28
		var r := Rect2(Vector2(-w * 0.5, -22), Vector2(w, 40))
		draw_style_box(_sb, r)
		UIKit.draw_text(self, Vector2(-w * 0.5, 8), text, 26, color, HORIZONTAL_ALIGNMENT_CENTER, w, 0)
