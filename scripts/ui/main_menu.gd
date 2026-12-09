extends Control
## Title screen: campaign, endless rhythm weld, robot mode (coming soon).

var _t := 0.0
var _sound_btn: Button


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var title := UIKit.label("WOBBLY WELDER", 64, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.1, 0.0))
	title.add_theme_constant_override("outline_size", 10)
	box.add_child(title)
	box.add_child(UIKit.label("Prep it. Clean it. Lay a perfect stack of dimes.", 20, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(Control.new())

	var best := GameState.get_best("l1_vbutt")
	var camp := UIKit.button("Campaign  ·  Job 1          ", Vector2(520, 76), 26)
	var camp_stars := StarRow.new(best.stars, 30.0)
	camp_stars.position = Vector2(400, 23)
	camp.add_child(camp_stars)
	camp.pressed.connect(func():
		GameState.current_level_id = "l1_vbutt"
		GameState.goto("res://scenes/campaign_level.tscn"))
	box.add_child(camp)
	var rhythm := UIKit.button("Endless Rhythm Weld   ·   best %d" % GameState.get_high_score("rhythm"), Vector2(520, 76), 26)
	rhythm.pressed.connect(func(): GameState.goto("res://scenes/rhythm_mode.tscn"))
	box.add_child(rhythm)
	var robot := UIKit.button("Robot Mode   ·   coming soon", Vector2(520, 76), 26)
	robot.disabled = true
	box.add_child(robot)
	_sound_btn = UIKit.button("", Vector2(520, 56), 20)
	_sound_btn.pressed.connect(func():
		Sfx.muted = not Sfx.muted
		_refresh_sound())
	box.add_child(_sound_btn)
	_refresh_sound()
	if not OS.has_feature("web"):
		var quit := UIKit.button("Quit", Vector2(520, 56), 20)
		quit.pressed.connect(func(): get_tree().quit())
		box.add_child(quit)


func _refresh_sound() -> void:
	_sound_btn.text = "Sound: %s" % ("off" if Sfx.muted else "on")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# A bead laying itself along the bottom of the screen, forever.
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), UIKit.BG)
	var y := sz.y - 70.0
	draw_rect(Rect2(0, y - 40, sz.x, 36), Color(0.28, 0.3, 0.34))
	draw_rect(Rect2(0, y + 4, sz.x, 36), Color(0.28, 0.3, 0.34))
	var head := fmod(_t * 90.0, sz.x + 200.0)
	var x := 0.0
	while x < head and x < sz.x:
		var p := Vector2(x, y)
		var base := Color(0.84, 0.80, 0.70)
		draw_circle(p, 14, base.darkened(0.3))
		draw_circle(p + Vector2(1, 0), 12, base)
		draw_arc(p, 13, 0, TAU, 20, base.darkened(0.5), 1.5)
		x += 12.0
	if head < sz.x:
		var hp := Vector2(head, y)
		for k in 6:
			draw_circle(hp, 18.0 + k * 16.0, Color(1.0, 0.55, 0.2, 0.06))
		draw_circle(hp, 13, Color(1.0, 0.85, 0.55))
