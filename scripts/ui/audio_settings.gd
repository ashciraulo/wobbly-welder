class_name AudioSettings
extends RefCounted
## The "Turn it up!" panel: music and sound-effect volume, each with a mute button.
## Used from the main menu and the campaign pause screen.


## Build the panel. `on_done` runs when the player closes it.
static func panel(on_done: Callable) -> PanelContainer:
	var p := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	p.add_child(box)
	box.add_child(UIKit.title("TURN IT UP!", 52, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(_row("TUNES", "music", UIKit.PINK, Music.get_music_volume, Music.set_music_volume, false))
	box.add_child(_row("CLANKS & BANGS", "sound", UIKit.TEAL, Music.get_sfx_volume, Music.set_sfx_volume, true))
	var done := UIKit.button("DONE", Vector2(260, 76), 28, UIKit.LIME)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(on_done)
	box.add_child(done)
	return p


static func _row(caption: String, icon: String, color: Color, getter: Callable, setter: Callable, blip: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var btn := HudWidgets.IconButton.new(icon + ("_on" if getter.call() > 0.0 else "_off"), 72.0, UIKit.PURPLE)
	row.add_child(btn)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	right.add_child(UIKit.label(caption, 24, UIKit.CREAM, HORIZONTAL_ALIGNMENT_LEFT, 6))
	var bar := VolumeBar.new(color)
	bar.value = getter.call()
	right.add_child(bar)
	# Remember the last audible level so un-muting goes back to it.
	var last := [getter.call() if getter.call() > 0.0 else 0.7]
	var refresh := func():
		btn.icon_kind = icon + ("_on" if bar.value > 0.0 else "_off")
		btn.queue_redraw()
	bar.changed.connect(func(v: float, final: bool):
		setter.call(v, final)
		if v > 0.0:
			last[0] = v
		refresh.call()
		if blip and final and v > 0.0:
			Sfx.play("good"))
	btn.pressed.connect(func():
		bar.value = 0.0 if bar.value > 0.0 else last[0]
		setter.call(bar.value, true)
		refresh.call()
		if blip and bar.value > 0.0:
			Sfx.play("good"))
	return row


## Chunky segmented volume bar: tap or drag along it. Ten steps, left end is silent.
class VolumeBar:
	extends Control
	signal changed(value: float, final: bool)
	const STEPS := 10
	var color := UIKit.PINK
	var value := 0.7:
		set(v):
			value = clampf(snappedf(v, 1.0 / STEPS), 0.0, 1.0)
			queue_redraw()
	var _dragging := false

	func _init(p_color: Color) -> void:
		color = p_color
		custom_minimum_size = Vector2(360, 48)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			_dragging = mb.pressed
			_set_from(mb.position.x, not mb.pressed)
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_set_from((event as InputEventMouseMotion).position.x, false)
			accept_event()

	func _set_from(x: float, final: bool) -> void:
		var v := ceilf(clampf(x / size.x, 0.0, 1.0) * STEPS - 0.25) / STEPS
		var old := value
		value = v
		if final or not is_equal_approx(old, value):
			changed.emit(value, final)

	func _draw() -> void:
		var gap := 6.0
		var w := (size.x - gap * (STEPS - 1)) / STEPS
		for i in STEPS:
			var h := lerpf(0.45, 1.0, float(i) / (STEPS - 1)) * size.y
			var r := Rect2(i * (w + gap), size.y - h, w, h)
			var on := value >= float(i + 1) / STEPS - 0.001
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(6)
			sb.border_color = UIKit.INK
			sb.set_border_width_all(3)
			sb.bg_color = color.lightened(0.1 * i / STEPS) if on else UIKit.NIGHT_2
			draw_style_box(sb, r)
