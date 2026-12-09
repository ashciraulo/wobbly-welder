class_name UIKit
extends RefCounted
## Shared game look: chunky fonts, bright workshop palette, squishy 3D buttons.

# Palette
const ORANGE := Color("ff8a1f")
const YELLOW := Color("ffd23f")
const TEAL := Color("1fc8b8")
const PINK := Color("ff4f8b")
const BLUE := Color("3d8bff")
const PURPLE := Color("8a5cff")
const LIME := Color("7ed957")
const RED := Color("ff4d4d")
const INK := Color("1a1030")          # outlines / darkest
const NIGHT := Color("231a45")        # panels
const NIGHT_2 := Color("2f2360")
const CREAM := Color("fff6e5")

# Older names used around the code base
const ACCENT := ORANGE
const BG := Color("1b1336")
const PANEL := NIGHT
const TEXT := CREAM
const MUTED := Color("b9b0d8")
const GOOD := LIME
const BAD := RED

static var _theme: Theme
static var _title_font: Font
static var _body_font: Font


static func title_font() -> Font:
	if _title_font == null:
		_title_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	return _title_font


static func body_font() -> Font:
	if _body_font == null:
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/Fredoka.ttf")
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
		_body_font = v
	return _body_font


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", INK)
	_style_button(t, "Button", ORANGE)
	t.set_stylebox("panel", "PanelContainer", panel_box(NIGHT))
	t.set_stylebox("panel", "Panel", panel_box(NIGHT))
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(1, 1, 1, 0.25)
	grabber.set_corner_radius_all(6)
	t.set_stylebox("grabber", "VScrollBar", grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", grabber)
	t.set_stylebox("grabber_pressed", "VScrollBar", grabber)
	var track := StyleBoxEmpty.new()
	t.set_stylebox("scroll", "VScrollBar", track)
	_theme = t
	return t


static func _style_button(t: Theme, type: String, c: Color) -> void:
	t.set_stylebox("normal", type, chunky_box(c))
	t.set_stylebox("hover", type, chunky_box(c.lightened(0.12)))
	t.set_stylebox("pressed", type, chunky_box(c.darkened(0.08), true))
	t.set_stylebox("hover_pressed", type, chunky_box(c.lightened(0.05), true))
	t.set_stylebox("disabled", type, chunky_box(Color("4a4270")))
	t.set_stylebox("focus", type, StyleBoxEmpty.new())
	t.set_font("font", type, title_font())
	t.set_color("font_color", type, Color.WHITE)
	t.set_color("font_hover_color", type, Color.WHITE)
	t.set_color("font_pressed_color", type, Color.WHITE)
	t.set_color("font_hover_pressed_color", type, Color.WHITE)
	t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.45))
	t.set_color("font_outline_color", type, INK)
	t.set_constant("outline_size", type, 8)


## A rounded box with a thick darker "base" so it looks like a physical button.
static func chunky_box(c: Color, pressed := false, radius := 20) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.border_color = c.darkened(0.38)
	s.border_width_bottom = 2 if pressed else 8
	s.border_width_left = 0
	s.border_width_right = 0
	s.border_width_top = 0
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 12 + (6 if pressed else 0)
	s.content_margin_bottom = 12
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 0 if pressed else 6
	s.shadow_offset = Vector2(0, 5)
	s.anti_aliasing = true
	return s


static func panel_box(c: Color, radius := 28) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.border_color = Color(1, 1, 1, 0.12)
	s.set_border_width_all(3)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 8)
	s.content_margin_left = 28
	s.content_margin_right = 28
	s.content_margin_top = 24
	s.content_margin_bottom = 24
	return s


static func pill_box(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(40)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 8
	return s


static func button(text: String, min_size := Vector2(0, 72), font_size := 28, color := ORANGE) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	if color != ORANGE:
		recolor(b, color)
	return b


static func recolor(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", chunky_box(color))
	b.add_theme_stylebox_override("hover", chunky_box(color.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", chunky_box(color.darkened(0.08), true))
	b.add_theme_stylebox_override("hover_pressed", chunky_box(color.lightened(0.05), true))


static func label(text: String, size := 22, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", INK)
	return l


## Big chunky headline text in the title font.
static func title(text: String, size := 48, color := YELLOW, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := label(text, size, color, align, maxi(6, size / 5))
	l.add_theme_font_override("font", title_font())
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	l.add_theme_constant_override("shadow_offset_y", maxi(2, size / 14))
	l.add_theme_constant_override("shadow_offset_x", 0)
	return l


static func panel(margin := 28, color := NIGHT) -> PanelContainer:
	var p := PanelContainer.new()
	var box := panel_box(color)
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
	dim.color = Color(0.08, 0.04, 0.16, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	center.add_child(child)
	# Pop in.
	child.pivot_offset = child.get_combined_minimum_size() * 0.5
	child.scale = Vector2(0.85, 0.85)
	child.modulate.a = 0.0
	root.ready.connect(func():
		child.pivot_offset = child.size * 0.5
		var tw := child.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(child, "scale", Vector2.ONE, 0.28)
		tw.tween_property(child, "modulate:a", 1.0, 0.15))
	return root


static func stars_text(stars: int, of := 3) -> String:
	return "%d/%d stars" % [stars, of]


## Draw text with a thick outline straight onto a CanvasItem.
static func draw_text(ci: CanvasItem, pos: Vector2, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 8) -> void:
	var f := title_font()
	if outline > 0:
		ci.draw_string_outline(f, pos, text, align, width, size, outline, Color(INK, color.a))
	ci.draw_string(f, pos, text, align, width, size, color)
