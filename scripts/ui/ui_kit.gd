class_name UIKit
extends RefCounted
## Small helpers so every screen shares one look without hand-made theme files.

const ACCENT := Color(0.91, 0.64, 0.24)
const BG := Color(0.09, 0.10, 0.12)
const PANEL := Color(0.13, 0.15, 0.19, 0.94)
const TEXT := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.62, 0.66, 0.72)
const GOOD := Color(0.45, 0.85, 0.5)
const BAD := Color(0.95, 0.42, 0.35)

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	var normal := _box(Color(0.20, 0.23, 0.29), 12)
	var hover := _box(Color(0.26, 0.30, 0.37), 12)
	var pressed := _box(ACCENT.darkened(0.15), 12)
	var disabled := _box(Color(0.15, 0.16, 0.19), 12)
	var focus := _box(Color(0, 0, 0, 0), 12)
	focus.border_color = ACCENT
	focus.set_border_width_all(2)
	for state in [["normal", normal], ["hover", hover], ["pressed", pressed], ["disabled", disabled], ["focus", focus]]:
		t.set_stylebox(state[0], "Button", state[1])
	var toggled := _box(ACCENT, 12)
	t.set_stylebox("hover_pressed", "Button", toggled)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color(0.1, 0.08, 0.05))
	t.set_color("font_hover_pressed_color", "Button", Color(0.1, 0.08, 0.05))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.47, 0.5))
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, 18))
	t.set_stylebox("panel", "Panel", _box(PANEL, 18))
	_theme = t
	return t


static func _box(c: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


static func button(text: String, min_size := Vector2(0, 64), font_size := 24) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func label(text: String, size := 22, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	return l


static func panel(margin := 24) -> PanelContainer:
	var p := PanelContainer.new()
	var box := _box(PANEL, 18)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	p.add_theme_stylebox_override("panel", box)
	return p


## Full-screen dimmer with a centred child, used for briefs, pause and results.
static func overlay(child: Control) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	center.add_child(child)
	return root


static func stars_text(stars: int, of := 3) -> String:
	return "%d/%d stars" % [stars, of]
