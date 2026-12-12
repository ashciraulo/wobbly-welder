extends Control
## Title screen: big wobbly title, three mode cards, sparks everywhere.

var _t := 0.0
var _title: Label
var _sparks: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _sound_btn: HudWidgets.IconButton
# Layers: the backdrop is drawn once, the bead only when it grows a dime, and just the
# sparks, dots and arc are drawn every frame.
var _bg: Painter
var _bead: Painter
var _fx: Painter
var _dimes_drawn := -1


func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	_bg = Painter.new(_draw_bg)
	add_child(_bg)
	_bead = Painter.new(_draw_bead)
	add_child(_bead)
	_fx = Painter.new(_draw_fx)
	add_child(_fx)
	resized.connect(func():
		_bg.queue_redraw()
		_bead.queue_redraw())

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	col.offset_bottom = -70
	add_child(col)

	_title = UIKit.title("WOBBLY WELDER", 110, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	_title.add_theme_constant_override("outline_size", 22)
	_title.add_theme_constant_override("shadow_offset_y", 10)
	_title.add_theme_color_override("font_shadow_color", Color(0.05, 0, 0.12, 0.7))
	col.add_child(_title)

	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.PINK))
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.add_child(UIKit.title(Quips.pick(Quips.TAGLINES, _rng), 22, Color.WHITE))
	col.add_child(tag)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	col.add_child(gap)

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 28)
	col.add_child(cards)

	var total_stars := 0
	for id in LevelDefs.ORDER:
		total_stars += int(GameState.get_best(id).stars)
	var camp := _card("CAMPAIGN", "%d jobs on the board" % LevelDefs.ORDER.size(), "campaign", UIKit.ORANGE, -1, "%d / %d STARS" % [total_stars, LevelDefs.ORDER.size() * 3])
	camp.pressed.connect(_show_jobs)
	cards.add_child(camp)
	var rhythm := _card("ENDLESS WELD", "Steer, weave and dab", "rhythm", UIKit.TEAL, -1, "BEST %d" % GameState.get_high_score("rhythm"))
	rhythm.pressed.connect(func(): GameState.goto("res://scenes/rhythm_mode.tscn"))
	cards.add_child(rhythm)
	var robot := _card("ROBOT MODE", "Coming soon", "robot", UIKit.PURPLE, -1, "LOCKED")
	robot.disabled = true
	cards.add_child(robot)

	_sound_btn = HudWidgets.IconButton.new("music_on" if Music.get_music_volume() > 0.0 else "music_off", 70.0, UIKit.PURPLE)
	_sound_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_sound_btn.offset_left = -92
	_sound_btn.offset_top = 14
	_sound_btn.pressed.connect(_show_audio)
	add_child(_sound_btn)
	Music.play("menu")

	if not OS.has_feature("web") and not OS.has_feature("mobile"):
		var quit := UIKit.button("QUIT", Vector2(130, 60), 22, UIKit.NIGHT_2)
		quit.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		quit.position = Vector2(18, 18)
		quit.pressed.connect(func(): get_tree().quit())
		add_child(quit)


func _show_audio() -> void:
	var holder: Array[Control] = []
	var ov := UIKit.overlay(AudioSettings.panel(func():
		_sound_btn.icon_kind = "music_on" if Music.get_music_volume() > 0.0 else "music_off"
		_sound_btn.queue_redraw()
		holder[0].queue_free()))
	holder.append(ov)
	add_child(ov)


## The job board: pick a campaign job. Jobs are grouped by chapter; each job unlocks once
## the one before it has at least a star.
func _show_jobs() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := UIKit.panel(26)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	var title := UIKit.title("JOB BOARD", 50, UIKit.YELLOW)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UIKit.button("BACK", Vector2(160, 62), 24, UIKit.PURPLE)
	back.pressed.connect(func(): layer.queue_free())
	head.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1080, minf(540.0, size.y - 170.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	var chapter := -1
	var grid: GridContainer
	var first_open: Control
	for id in LevelDefs.ORDER:
		var lv := LevelDefs.get_level(id)
		if int(lv.chapter) != chapter:
			chapter = int(lv.chapter)
			var ch: Dictionary = LevelDefs.CHAPTERS[chapter]
			var ch_row := HBoxContainer.new()
			ch_row.add_theme_constant_override("separation", 12)
			list.add_child(ch_row)
			var pill := PanelContainer.new()
			pill.add_theme_stylebox_override("panel", UIKit.pill_box(ch.color))
			pill.add_child(UIKit.title("CHAPTER %d  ·  %s" % [chapter + 1, ch.name], 22, Color.WHITE))
			ch_row.add_child(pill)
			var sub := UIKit.label(ch.sub, 18, UIKit.MUTED)
			sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ch_row.add_child(sub)
			grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 14)
			grid.add_theme_constant_override("v_separation", 12)
			list.add_child(grid)
		var tile := _job_tile(lv, LevelDefs.CHAPTERS[chapter].color)
		grid.add_child(tile)
		if not tile.disabled and int(GameState.get_best(id).stars) == 0 and first_open == null:
			first_open = tile
	var ov := UIKit.overlay(panel)
	ov.theme = UIKit.theme()
	layer.add_child(ov)
	# Scroll to the first job still waiting for a star.
	if first_open:
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(scroll) and is_instance_valid(first_open):
			scroll.scroll_vertical = int(maxf(0.0, first_open.get_global_rect().position.y - scroll.get_global_rect().position.y - 60.0))


func _job_tile(lv: Dictionary, color: Color) -> Button:
	var id: String = lv.id
	var unlocked := GameState.is_unlocked(id)
	var best := GameState.get_best(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(526, 92)
	b.focus_mode = Control.FOCUS_NONE
	UIKit.recolor(b, UIKit.TEAL if lv.tutorial else color)
	b.add_theme_stylebox_override("disabled", UIKit.chunky_box(UIKit.NIGHT_2))
	b.disabled = not unlocked
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 18
	row.offset_right = -18
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var num := UIKit.title(str(lv.number), 40, Color.WHITE if unlocked else UIKit.MUTED)
	num.custom_minimum_size = Vector2(50, 0)
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(num)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", -4)
	row.add_child(col)
	var name_lbl := UIKit.title(String(lv.title).to_upper(), 24, Color.WHITE if unlocked else UIKit.MUTED)
	name_lbl.clip_text = true
	col.add_child(name_lbl)
	var sub := UIKit.label(lv.subtitle if unlocked else "Locked: earn a star on job %d" % (lv.number - 1), 17, Color(1, 1, 1, 0.85) if unlocked else UIKit.MUTED)
	sub.clip_text = true
	col.add_child(sub)
	if unlocked:
		var sr := StarRow.new(int(best.stars), 26.0)
		sr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sr)
	else:
		var lock := IconBadge.new("lock", 56.0)
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lock)
	b.pressed.connect(func():
		GameState.current_level_id = id
		GameState.goto("res://scenes/campaign_level.tscn"))
	return b


func _card(title: String, sub: String, icon: String, color: Color, stars: int, extra: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(290, 280)
	b.focus_mode = Control.FOCUS_NONE
	UIKit.recolor(b, color)
	b.add_theme_stylebox_override("disabled", UIKit.chunky_box(color.darkened(0.45)))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_top = 16
	box.offset_bottom = -22
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	var ic := IconBadge.new(icon, 120.0)
	ic.locked = extra == "LOCKED"
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(ic)
	box.add_child(UIKit.title(title, 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	var s := UIKit.label(sub, 18, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(s)
	if stars >= 0:
		var sr := StarRow.new(stars, 30.0)
		sr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(sr)
	elif extra != "":
		box.add_child(UIKit.title(extra, 24, UIKit.YELLOW if extra != "LOCKED" else Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER))
	# Hover wobble.
	b.mouse_entered.connect(func():
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "scale", Vector2(1.05, 1.05), 0.12).set_trans(Tween.TRANS_BACK))
	b.mouse_exited.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.12))
	return b


func _process(delta: float) -> void:
	_t += delta
	if _title:
		_title.pivot_offset = _title.size * 0.5
		_title.rotation = sin(_t * 1.7) * 0.025
		var sc := 1.0 + sin(_t * 2.3) * 0.015
		_title.scale = Vector2(sc, sc)
	# Sparks shower up from the bead at the bottom.
	var head := fmod(_t * 110.0, size.x + 240.0)
	if head < size.x:
		for i in 2:
			_sparks.append({
				"p": Vector2(head, size.y - 62), "v": Vector2(_rng.randf_range(-160, 160), _rng.randf_range(-420, -120)),
				"life": _rng.randf_range(0.5, 1.2), "c": [UIKit.YELLOW, UIKit.ORANGE, Color.WHITE][_rng.randi() % 3],
			})
	for i in range(_sparks.size() - 1, -1, -1):
		var sp := _sparks[i]
		sp.life -= delta
		if sp.life <= 0.0:
			_sparks.remove_at(i)
			continue
		sp.v += Vector2(0, 520) * delta
		sp.p += sp.v * delta
	var dimes := _dime_count()
	if dimes != _dimes_drawn:
		_dimes_drawn = dimes
		_bead.queue_redraw()
	_fx.queue_redraw()


func _head() -> float:
	return fmod(_t * 110.0, size.x + 240.0)


func _dime_count() -> int:
	return int(ceilf(minf(_head(), size.x) / 13.0))


## Sunset-in-the-workshop gradient, a soft glow and the plates. Drawn once.
func _draw_bg(ci: Painter) -> void:
	var sz := size
	var top := Color("1b1040")
	var mid := Color("4a1f6e")
	var bottom := Color("c2410c")
	ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(sz.x, 0), Vector2(sz.x, sz.y * 0.5), Vector2(0, sz.y * 0.5)]), PackedColorArray([top, top, mid, mid]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, sz.y * 0.5), Vector2(sz.x, sz.y * 0.5), Vector2(sz.x, sz.y), Vector2(0, sz.y)]), PackedColorArray([mid, mid, bottom, bottom]))
	DrawUtil.glow(ci, Vector2(sz.x * 0.5, sz.y * 0.3), 440.0, Color(1, 0.6, 0.3, 0.3))
	var y0 := sz.y - 62.0
	ci.draw_rect(Rect2(0, y0 - 44, sz.x, 40), Color("8b93ab"))
	ci.draw_rect(Rect2(0, y0 + 4, sz.x, 40), Color("8b93ab"))
	ci.draw_rect(Rect2(0, y0 - 44, sz.x, 6), Color("b9c0d4"))
	ci.draw_rect(Rect2(0, y0 + 4, sz.x, 6), Color("b9c0d4"))
	ci.draw_rect(Rect2(0, y0 - 4, sz.x, 8), Color("1a1030"))


## The stack of dimes laid so far. Redrawn only when a new dime goes down.
func _draw_bead(ci: Painter) -> void:
	var y0 := size.y - 62.0
	for k in _dime_count():
		var p := Vector2(k * 13.0, y0)
		ci.draw_circle(p, 17, Color("c98a3a"))
		ci.draw_circle(p + Vector2(1, 0), 14, Color("d9dbe3"))
		ci.draw_arc(p, 15, PI * 0.5, PI * 1.5, 12, Color("6b6f80"), 2.0)
		ci.draw_circle(p + Vector2(-3, -5), 4, Color(1, 1, 1, 0.6))


## Floating dots, the arc and its sparks: the only things drawn every frame.
func _draw_fx(ci: Painter) -> void:
	var sz := size
	for k in 30:
		var x := fmod(k * 137.0 + _t * (8 + k % 5 * 3), sz.x)
		var y := fmod(k * 91.0 - _t * (10 + k % 7 * 4), sz.y)
		if y < 0:
			y += sz.y
		ci.draw_circle(Vector2(x, y), 2 + k % 3, Color(1, 0.85, 0.6, 0.12))
	var head := _head()
	if head < sz.x:
		var hp := Vector2(head, sz.y - 62.0)
		DrawUtil.glow(ci, hp, 150.0, Color(1.0, 0.55, 0.2, 0.5))
		ci.draw_circle(hp, 16, Color(1.0, 0.85, 0.55))
		ci.draw_circle(hp, 8, Color.WHITE)
	for sp in _sparks:
		var c: Color = sp.c
		c.a = clampf(sp.life * 2.0, 0, 1)
		ci.draw_line(sp.p, sp.p - sp.v * 0.03, c, 3.0)


## Icon in a round badge, for the mode cards.
class IconBadge:
	extends Control
	var kind := ""
	var locked := false
	var _t := 0.0

	func _init(p_kind: String, p_size: float) -> void:
		kind = p_kind
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c, r + 5, UIKit.INK)
		draw_circle(c, r, Color(1, 1, 1, 0.22))
		GameIcons.draw(self, kind, c + Vector2(0, sin(_t * 3.0) * 3.0), r * 1.5, _t)
		if locked:
			GameIcons.draw(self, "lock", c + Vector2(r * 0.6, r * 0.6), r * 0.8)
