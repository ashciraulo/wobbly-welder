extends Node2D
## Campaign level: brief -> prep (grinder) -> clean (wire wheel, acetone, rag) -> TIG weld -> results.

enum Stage { BRIEF, PREP, CLEAN, WELD, RESULTS }

const T := WorkpieceView.Tool
const TOP_H := 78.0
const BOTTOM_H := 104.0
const SIDE_W := 210.0

const STAGE_INFO := {
	Stage.PREP: {
		"name": "1 · Prep",
		"hint": "Grind a %d° bevel along both plate edges. Make passes until the bevel reaches the dashed line.",
		"tools": [T.GRINDER],
		"next": "Next: Clean  »",
	},
	Stage.CLEAN: {
		"name": "2 · Clean",
		"hint": "Wire wheel everything inside the chalk lines. Spray acetone on oil spots, then wipe them with the rag.",
		"tools": [T.WIRE_WHEEL, T.ACETONE, T.RAG],
		"next": "Next: Weld  »",
	},
	Stage.WELD: {
		"name": "3 · TIG Weld",
		"hint": "Hold to strike the arc and travel left to right. Dab filler into the puddle (Space, right click or DAB).",
		"tools": [T.TORCH],
		"next": "Finish  »",
	},
}

const TOOL_NAMES := {
	T.GRINDER: "Grinder", T.WIRE_WHEEL: "Wire wheel", T.ACETONE: "Acetone", T.RAG: "Rag", T.TORCH: "TIG torch",
}

var level: Dictionary
var plates: Array = []
var weld: WeldSim
var view: WorkpieceView
var input := PointerInput.new()
var stage := Stage.BRIEF
var tool := T.NONE
var paused := false

var _hud: Control
var _stage_label: Label
var _hint_label: Label
var _readout: Label
var _toast: Label
var _tool_bar: HBoxContainer
var _next_btn: Button
var _dab_button: DabButton
var _overlay_layer: CanvasLayer
var _overlay: Control
var _tool_buttons := {}
var _readout_timer := 0.0
var _toast_time := 0.0
var _spark_accum := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	level = LevelDefs.get_level(GameState.current_level_id)
	_rng.seed = int(level.seed)
	var L: float = level.plate_length
	var W: float = level.plate_width
	plates = [
		PlateSurface.new(L, W, true, level, int(level.seed)),
		PlateSurface.new(L, W, false, level, int(level.seed) + 50),
	]
	_place_oil()
	for p: PlateSurface in plates:
		p.repaint_all()
	weld = WeldSim.new(L)
	view = WorkpieceView.new()
	add_child(view)
	view.setup(level, plates, weld)
	_build_hud()
	input.dab_pressed.connect(_on_dab)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_show_brief()


func _place_oil() -> void:
	var bt := LevelDefs.bevel_target_width(level)
	for i in int(level.oil_spots):
		var x := _rng.randf_range(8.0, level.plate_length - 8.0)
		var d := _rng.randf_range(bt + 2.5, level.clean_zone - 3.0)
		plates[i % 2].add_oil_spot(Vector2(x, d), _rng.randf_range(2.0, 3.2))


# --- layout & HUD -------------------------------------------------------------

func _screen() -> Vector2:
	return get_viewport_rect().size


func _layout() -> void:
	var sz := _screen()
	var avail := Rect2(24, TOP_H + 12, sz.x - SIDE_W - 48, sz.y - TOP_H - BOTTOM_H - 24)
	var b := view.bounds()
	var s := minf(avail.size.x / b.size.x, avail.size.y / b.size.y)
	view.scale = Vector2(s, s)
	view.position = avail.get_center() - b.get_center() * s
	input.play_rect = Rect2(0, TOP_H, sz.x - SIDE_W, sz.y - TOP_H - BOTTOM_H)
	input.dab_zone = Rect2(sz.x - SIDE_W, TOP_H, SIDE_W, sz.y - TOP_H - BOTTOM_H)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UIKit.theme()
	layer.add_child(_hud)

	# Top bar
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _bar_style())
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size = Vector2(0, TOP_H)
	_hud.add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	top.add_child(top_row)
	var menu_btn := UIKit.button("II", Vector2(64, 56), 28)
	menu_btn.pressed.connect(_show_pause)
	top_row.add_child(menu_btn)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	top_row.add_child(titles)
	_stage_label = UIKit.label("", 22, UIKit.ACCENT)
	titles.add_child(_stage_label)
	_hint_label = UIKit.label("", 17, UIKit.TEXT)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(_hint_label)
	var job := UIKit.label("Job %d · %s" % [level.number, level.title], 18, UIKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	job.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(job)

	# Bottom bar
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", _bar_style())
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -BOTTOM_H
	_hud.add_child(bottom)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	bottom.add_child(bottom_row)
	_tool_bar = HBoxContainer.new()
	_tool_bar.add_theme_constant_override("separation", 12)
	_tool_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(_tool_bar)
	_next_btn = UIKit.button("Next", Vector2(220, 80), 24)
	_next_btn.pressed.connect(_next_stage)
	bottom_row.add_child(_next_btn)

	# Side panel: live readouts and the DAB button
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", _bar_style(0.75))
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -SIDE_W
	side.offset_top = TOP_H
	side.offset_bottom = -BOTTOM_H
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(side)
	var side_box := VBoxContainer.new()
	side_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(side_box)
	_readout = UIKit.label("", 18)
	_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_readout.custom_minimum_size = Vector2(SIDE_W - 32, 0)
	_readout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_box.add_child(_readout)
	_dab_button = DabButton.new()
	_dab_button.custom_minimum_size = Vector2(0, 170)
	_dab_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dab_button.visible = false
	side_box.add_child(_dab_button)

	_toast = UIKit.label("", 26, UIKit.BAD, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = TOP_H + 14
	_toast.offset_right = -SIDE_W
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	_hud.add_child(_toast)

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 20
	add_child(_overlay_layer)


func _bar_style(alpha := 0.92) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.11, 0.12, 0.15, alpha)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _set_overlay(c: Control) -> void:
	if _overlay:
		_overlay.queue_free()
	_overlay = c
	if c:
		c.theme = UIKit.theme()
		_overlay_layer.add_child(c)


func toast(text: String, color := UIKit.BAD) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast_time = 1.8


# --- stages ---------------------------------------------------------------------

func _show_brief() -> void:
	stage = Stage.BRIEF
	var panel := UIKit.panel(28)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIKit.label("JOB %d" % level.number, 18, UIKit.ACCENT))
	box.add_child(UIKit.label(level.title, 36))
	var blurb := UIKit.label(level.blurb, 19, UIKit.MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(720, 0)
	box.add_child(blurb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	box.add_child(row)
	var diagram := BevelDiagram.new()
	diagram.level = level
	diagram.custom_minimum_size = Vector2(340, 170)
	row.add_child(diagram)
	var specs := GridContainer.new()
	specs.columns = 2
	specs.add_theme_constant_override("h_separation", 18)
	row.add_child(specs)
	var spec_rows := [
		["Joint", "Single-V butt"],
		["Material", "%s, %s mm" % [level.material, str(level.thickness)]],
		["Bevel", "%d° each side (±%d°)" % [int(level.bevel_angle), int(level.angle_tolerance)]],
		["Root face", "%.1f mm" % level.land],
		["Root gap", "%.1f mm" % level.gap],
		["Clean", "%d mm each side" % int(level.clean_zone)],
		["Max score", "%d" % LevelDefs.max_total(level)],
	]
	for r in spec_rows:
		specs.add_child(UIKit.label(r[0], 18, UIKit.MUTED))
		specs.add_child(UIKit.label(r[1], 18))
	var best := GameState.get_best(level.id)
	if best.score > 0:
		var best_row := HBoxContainer.new()
		best_row.add_child(UIKit.label("Best: %d  " % best.score, 20, UIKit.ACCENT))
		best_row.add_child(StarRow.new(best.stars, 22.0))
		box.add_child(best_row)
	var controls := UIKit.label("Mouse: hold left button to use a tool · Space / right click to dab filler\nTouch: drag with one finger · tap DAB with the other thumb", 16, UIKit.MUTED)
	box.add_child(controls)
	var start := UIKit.button("Start job  »", Vector2(0, 72), 28)
	start.pressed.connect(func(): _enter_stage(Stage.PREP))
	box.add_child(start)
	_set_overlay(UIKit.overlay(panel))


func _enter_stage(s: Stage) -> void:
	_set_overlay(null)
	stage = s
	input.active = false
	Sfx.stop_all_loops()
	var info: Dictionary = STAGE_INFO[s]
	_stage_label.text = info.name
	var hint: String = info.hint
	_hint_label.text = hint % int(level.bevel_angle) if "%d" in hint else hint
	_next_btn.text = info.next
	view.show_bevel_guides = s == Stage.PREP
	view.show_clean_guides = s == Stage.CLEAN
	input.dab_enabled = s == Stage.WELD
	_dab_button.visible = s == Stage.WELD
	for c in _tool_bar.get_children():
		c.queue_free()
	_tool_buttons.clear()
	var i := 1
	for t in info.tools:
		var b := UIKit.button("%d  %s" % [i, TOOL_NAMES[t]], Vector2(170, 80), 22)
		b.toggle_mode = true
		b.pressed.connect(_select_tool.bind(t))
		_tool_bar.add_child(b)
		_tool_buttons[t] = b
		i += 1
	_select_tool(info.tools[0])


func _select_tool(t: int) -> void:
	tool = t
	Sfx.stop_all_loops()
	for k in _tool_buttons:
		(_tool_buttons[k] as Button).set_pressed_no_signal(k == t)


func _next_stage() -> void:
	match stage:
		Stage.PREP:
			_enter_stage(Stage.CLEAN)
		Stage.CLEAN:
			_enter_stage(Stage.WELD)
		Stage.WELD:
			_finish()


func _finish() -> void:
	stage = Stage.RESULTS
	input.active = false
	Sfx.stop_all_loops()
	weld.step(0.0, false, Vector2.ZERO)
	var res := CampaignScoring.score(level, plates, weld)
	var improved := GameState.record_campaign_result(level.id, res.score, res.stars)
	GameState.last_result = res
	_show_results(res, improved)


func _show_results(res: Dictionary, improved: bool) -> void:
	var panel := UIKit.panel(28)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIKit.label("JOB %d COMPLETE" % level.number, 18, UIKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	var stars := StarRow.new(0, 64.0)
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(stars)
	var score_lbl := UIKit.label("%d / %d" % [res.score, res.max], 32, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(score_lbl)
	if improved:
		box.add_child(UIKit.label("New best!", 20, UIKit.GOOD, HORIZONTAL_ALIGNMENT_CENTER))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for s in res.sections:
		var row := HBoxContainer.new()
		list.add_child(row)
		var name_lbl := UIKit.label(s.name, 22)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)
		var frac := float(s.score) / float(s.max)
		row.add_child(UIKit.label("%d / %d" % [s.score, s.max], 22, UIKit.GOOD if frac >= 0.9 else (UIKit.ACCENT if frac >= 0.6 else UIKit.BAD)))
		if s.notes.is_empty():
			list.add_child(UIKit.label("   Spot on.", 17, UIKit.MUTED))
		for n in s.notes:
			var nl := UIKit.label("   • " + n, 17, UIKit.MUTED)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(nl)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var retry := UIKit.button("Retry", Vector2(180, 64))
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	buttons.add_child(retry)
	var view_btn := UIKit.button("Admire weld", Vector2(200, 64))
	view_btn.pressed.connect(func(): _set_overlay(_admire_overlay(res, improved)))
	buttons.add_child(view_btn)
	var menu := UIKit.button("Menu", Vector2(180, 64))
	menu.pressed.connect(func(): GameState.goto("res://scenes/main_menu.tscn"))
	buttons.add_child(menu)
	_set_overlay(UIKit.overlay(panel))
	# Reveal stars one at a time.
	for i in res.stars:
		await get_tree().create_timer(0.45 + i * 0.4).timeout
		if not is_instance_valid(stars):
			return
		stars.stars = i + 1
		Sfx.play("star", -6.0, 1.0 + i * 0.12)


func _admire_overlay(res: Dictionary, improved: bool) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := UIKit.button("Back to results", Vector2(260, 64))
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.offset_left = -130
	back.offset_right = 130
	back.offset_top = -BOTTOM_H + 16
	back.offset_bottom = -BOTTOM_H + 80
	back.pressed.connect(func(): _show_results(res, false))
	root.add_child(back)
	return root


func _show_pause() -> void:
	if stage == Stage.RESULTS or stage == Stage.BRIEF:
		GameState.goto("res://scenes/main_menu.tscn")
		return
	paused = true
	input.active = false
	Sfx.stop_all_loops()
	var panel := UIKit.panel(28)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(UIKit.label("Paused", 34, UIKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UIKit.button("Resume", Vector2(320, 68))
	resume.pressed.connect(func():
		paused = false
		_set_overlay(null))
	box.add_child(resume)
	var restart := UIKit.button("Restart job", Vector2(320, 68))
	restart.pressed.connect(func(): get_tree().reload_current_scene())
	box.add_child(restart)
	var menu := UIKit.button("Main menu", Vector2(320, 68))
	menu.pressed.connect(func(): GameState.goto("res://scenes/main_menu.tscn"))
	box.add_child(menu)
	_set_overlay(UIKit.overlay(panel))


# --- input ------------------------------------------------------------------------

func _playing() -> bool:
	return not paused and stage in [Stage.PREP, Stage.CLEAN, Stage.WELD]


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			if paused:
				paused = false
				_set_overlay(null)
			else:
				_show_pause()
			get_viewport().set_input_as_handled()
			return
		if _playing():
			if k >= KEY_1 and k <= KEY_5:
				var tools: Array = STAGE_INFO[stage].tools
				var idx := k - KEY_1
				if idx < tools.size():
					_select_tool(tools[idx])
				get_viewport().set_input_as_handled()
				return
			if k == KEY_ENTER or k == KEY_KP_ENTER:
				_next_stage()
				get_viewport().set_input_as_handled()
				return
	if not _playing():
		return
	if input.handle(event):
		get_viewport().set_input_as_handled()


func _on_dab() -> void:
	if not _playing() or stage != Stage.WELD:
		return
	view.dab_anim = 1.0
	_dab_button.flash()
	if weld.dab():
		Sfx.play("dab", -6.0, _rng.randf_range(0.9, 1.1))
		view.emit_sparks(weld.torch, 4, Vector2.UP, PI, 25.0, Color(1.0, 0.9, 0.6))
	else:
		Sfx.play("clunk", -4.0)
		toast("Cold dab! Wait for a puddle first." if weld.arc_on else "Strike the arc before dabbing.")


# --- per-frame ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_toast_time -= delta
	if _toast_time <= 0.0:
		_toast.text = ""
	var playing := _playing()
	var wp := view.get_global_transform_with_canvas().affine_inverse() * input.screen_pos
	view.tool = tool
	view.tool_pos = wp
	view.tool_visible = playing and (input.active or input.has_hover)
	view.tool_active = playing and input.active
	if playing:
		match stage:
			Stage.PREP, Stage.CLEAN:
				_use_tool(wp, delta)
			Stage.WELD:
				_weld_step(wp, delta)
	elif stage == Stage.WELD or weld.arc_on:
		weld.step(delta, false, wp)
	for p: PlateSurface in plates:
		p.flush()
	_readout_timer -= delta
	if _readout_timer <= 0.0:
		_readout_timer = 0.1
		_update_readout(wp)


func _use_tool(wp: Vector2, dt: float) -> void:
	if not input.active:
		Sfx.stop_all_loops()
		return
	var away := -1.0 if wp.y < 0 else 1.0
	match tool:
		T.GRINDER:
			var work := 0.0
			for i in 2:
				work += plates[i].grind(view.to_plate(i, wp), WorkpieceView.GRINDER_R, dt)
			_spark_accum += work * 60.0 + dt * 6.0
			var n := int(_spark_accum)
			_spark_accum -= n
			if work > 0.0:
				view.emit_sparks(wp + Vector2(0, -away * 1.5), mini(n, 12), Vector2(1.0, -away * 0.6), 0.5, 90.0)
			Sfx.loop("grinder", true, -8.0, 0.92 if work > 0.0 else 1.05)
		T.WIRE_WHEEL:
			var removed := 0.0
			for i in 2:
				removed += plates[i].wire_wheel(view.to_plate(i, wp), WorkpieceView.WHEEL_R, dt)
			if removed > 0.002:
				view.emit_dust(wp, 2, Color(0.25, 0.22, 0.2, 0.8), 14.0, 0.25)
			if _rng.randf() < 0.3:
				view.emit_sparks(wp, 1, Vector2.from_angle(_rng.randf() * TAU), 0.3, 50.0, Color(1, 0.8, 0.5))
			Sfx.loop("wirewheel", true, -10.0, 1.0 if removed > 0.002 else 1.1)
		T.ACETONE:
			for i in 2:
				plates[i].spray(view.to_plate(i, wp), WorkpieceView.SPRAY_R, view.now())
			view.add_wet_stamp(wp)
			view.emit_dust(wp, 2, Color(0.8, 0.92, 1.0, 0.5), 10.0, 0.5, 0.4)
			Sfx.loop("spray", true, -12.0)
		T.RAG:
			var removed := 0.0
			for i in 2:
				removed += plates[i].wipe(view.to_plate(i, wp), WorkpieceView.RAG_R, dt, view.now())
			if removed > 0.001:
				view.emit_dust(wp, 1, Color(0.2, 0.16, 0.1, 0.6), 6.0, 0.3)
			var moving := input.consume_delta().length() > 0.5
			Sfx.loop("rag", moving, -8.0)


func _weld_step(wp: Vector2, dt: float) -> void:
	var want := input.active and tool == T.TORCH
	weld.step(dt, want, wp)
	if weld.arc_on:
		var molten := weld.is_molten()
		Sfx.loop("arc", true, -10.0 if molten else -14.0, 1.0 + clampf(weld.puddle_heat - 1.0, -0.2, 0.3))
		if molten and _rng.randf() < 0.15:
			view.emit_sparks(wp, 1, Vector2.from_angle(_rng.randf() * TAU), PI, 20.0, Color(1, 0.85, 0.5))
	else:
		Sfx.loop("arc", false)


func _update_readout(wp: Vector2) -> void:
	match stage:
		Stage.PREP:
			var lines := ["BEVEL  target %d°" % int(level.bevel_angle), "plate  done  avg angle", ""]
			var names := ["Top", "Bottom"]
			for i in 2:
				var p: PlateSurface = plates[i]
				lines.append("%s  %d%%  %.1f°" % [names[i], roundi(p.bevel_coverage() * 100.0), p.average_bevel_angle()])
			if input.active:
				var idx := 0 if wp.y < 0 else 1
				var pp := view.to_plate(idx, wp)
				if pp.x >= 0 and pp.x <= level.plate_length:
					lines.append("")
					lines.append("Under disc: %.1f°" % plates[idx].bevel_angle_at(pp.x))
			_readout.text = "\n".join(lines)
		Stage.CLEAN:
			var clean: float = (plates[0].zone_cleanliness() + plates[1].zone_cleanliness()) * 0.5
			var oil: float = (plates[0].oil_remaining() + plates[1].oil_remaining()) * 0.5
			var lines := ["CLEAN ZONE", "", "Scale removed  %d%%" % roundi(clean * 100.0), "Oil left  %d%%" % roundi(oil * 100.0)]
			if tool == T.RAG and input.active:
				var wet := false
				for i in 2:
					wet = wet or plates[i].is_wet(view.to_plate(i, wp), view.now())
				lines.append("")
				lines.append("Wet with acetone" if wet else "Dry: spray acetone first")
			_readout.text = "\n".join(lines)
		Stage.WELD:
			var lines := ["TIG WELD", "", "Welded  %d%%" % roundi(weld.progress(level.weld_ends_margin) * 100.0), "Dabs  %d" % weld.dimes.size(), ""]
			if weld.arc_on:
				var h := weld.puddle_heat
				var state := "Heating up..."
				if h >= WeldSim.MELT:
					if h < 0.7:
						state = "Cold: slow down"
					elif h <= 1.25:
						state = "Puddle: good"
					elif h <= WeldSim.OVERHEAT:
						state = "Hot: speed up"
					else:
						state = "TOO HOT!"
				lines.append(state)
			else:
				lines.append("Arc off")
			_readout.text = "\n".join(lines)
		_:
			_readout.text = ""


## The big round DAB button for thumbs. Purely visual; PointerInput handles the touch.
class DabButton:
	extends Control
	var _flash := 0.0

	func flash() -> void:
		_flash = 1.0

	func _process(delta: float) -> void:
		_flash = maxf(0.0, _flash - delta * 6.0)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		draw_circle(c, r, Color(0.91, 0.64, 0.24, 0.25 + 0.5 * _flash))
		draw_arc(c, r, 0, TAU, 48, UIKit.ACCENT, 4.0, true)
		var font := get_theme_default_font()
		draw_string(font, c + Vector2(-r, 10), "DAB", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 34, UIKit.TEXT)
