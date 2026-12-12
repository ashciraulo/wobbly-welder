extends Node2D
## Campaign level: brief -> prep (grinder) -> clean (wire wheel, acetone, rag) -> TIG weld -> results.

enum Stage { BRIEF, PREP, CLEAN, WELD, RESULTS }

const T := WorkpieceView.Tool

const STAGE_INFO := {
	Stage.PREP: {
		"index": 0,
		"hint": "Point to tilt the grinder, hold to grind. Cut a %d° bevel and stop at the root face. Do both plates!",
		"tools": [T.GRINDER],
		"next": "NEXT: CLEAN",
	},
	Stage.CLEAN: {
		"index": 1,
		"hint": "Wire wheel inside the chalk lines. Spray acetone on oil, then wipe it off with the rag.",
		"tools": [T.WIRE_WHEEL, T.ACETONE, T.RAG],
		"next": "NEXT: WELD",
	},
	Stage.WELD: {
		"index": 2,
		"hint": "Hold to strike the arc and travel left to right. Tap DAB to feed filler into the puddle!",
		"tools": [T.TORCH],
		"next": "FINISH",
	},
}

const TOOL_INFO := {
	T.GRINDER: ["grinder", "Grinder"],
	T.WIRE_WHEEL: ["wirewheel", "Wire wheel"],
	T.ACETONE: ["acetone", "Acetone"],
	T.RAG: ["rag", "Rag"],
	T.TORCH: ["torch", "TIG torch"],
}

var level: Dictionary
var plates: Array = []
var weld: WeldSim
var view: WorkpieceView
var bevels: Array = []            # [left, right] BevelGrind: the plate edges seen end-on
var bevel_view: BevelView
var input := PointerInput.new()
var stage := Stage.BRIEF
var tool := T.NONE
var paused := false

var _hud: Control
var _pause_btn: HudWidgets.IconButton
var _tracker: HudWidgets.StageTracker
var _hint: PanelContainer
var _hint_label: Label
var _gauges: HBoxContainer
var _gauge_a: HudWidgets.RingGauge
var _gauge_b: HudWidgets.RingGauge
var _heat: HudWidgets.HeatDial
var _dock: HBoxContainer
var _next_btn: Button
var _dab_button: DabButton
var _tag: HudWidgets.FloatTag
var _toast: Label
var _overlay_layer: CanvasLayer
var _overlay: Control
var _tool_buttons := {}
var _readout_timer := 0.0
var _toast_time := 0.0
var _hint_time := 0.0
var _spark_accum := 0.0
var _rng := RandomNumberGenerator.new()
var draft: Draft
var _quips := {}                 # quip id -> time it can next be shown
var _burned_seen := 0
var _job_time := 0.0


func _ready() -> void:
	level = LevelDefs.get_level(GameState.current_level_id)
	Music.play("campaign")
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
	# Wobbly hands: gentler on the tutorial job, a job card can override with "wobble".
	weld.wobble = float(level.get("wobble", 0.6 if _tutorial() else 1.0))
	weld.seed_wobble(int(level.seed) + 7)
	weld.configure(level)
	draft = Draft.new(float(level.draft), int(level.seed) + 7)
	view = WorkpieceView.new()
	add_child(view)
	view.setup(level, plates, weld)
	bevels = [BevelGrind.new(level.thickness), BevelGrind.new(level.thickness)]
	bevel_view = BevelView.new()
	bevel_view.setup(level, bevels)
	bevel_view.visible = false
	add_child(bevel_view)
	_add_vignette()
	_build_hud()
	input.dab_pressed.connect(_on_dab)
	input.blocker = _hud_blocks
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
	var avail := Rect2(30, 100, sz.x - 60, sz.y - 100 - 112)
	var b := view.bounds()
	var s := minf(avail.size.x / b.size.x, avail.size.y / b.size.y)
	view.scale = Vector2(s, s)
	view.position = avail.get_center() - b.get_center() * s
	bevel_view.layout(sz)
	input.play_rect = Rect2(Vector2.ZERO, sz)
	input.dab_center = Vector2(sz.x - 108, sz.y - 238)
	input.dab_radius = 92.0


func _hud_blocks(p: Vector2) -> bool:
	for c: Control in [_pause_btn, _dock, _next_btn]:
		if c and c.visible and c.get_global_rect().grow(6).has_point(p):
			return true
	return false


func _add_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.1, 0.03, 0.2, 0.75))
	g.add_point(0.55, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 1.05)
	var rect := TextureRect.new()
	rect.texture = tex
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = UIKit.theme()
	layer.add_child(_hud)

	_pause_btn = HudWidgets.IconButton.new("pause", 70.0, UIKit.PURPLE)
	_pause_btn.position = Vector2(14, 8)
	_pause_btn.pressed.connect(_show_pause)
	_hud.add_child(_pause_btn)

	_tracker = HudWidgets.StageTracker.new()
	_tracker.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tracker.offset_left = -165
	_tracker.offset_right = 165
	_tracker.offset_top = 6
	_tracker.offset_bottom = 102
	_hud.add_child(_tracker)

	_hint = PanelContainer.new()
	_hint.add_theme_stylebox_override("panel", UIKit.pill_box(Color(UIKit.INK, 0.85)))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = -168
	_hint.offset_bottom = -124
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_hint)
	_hint_label = UIKit.label("", 19, UIKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_hint.add_child(_hint_label)

	_gauges = HBoxContainer.new()
	_gauges.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_gauges.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gauges.offset_top = 6
	_gauges.offset_right = -14
	_gauges.add_theme_constant_override("separation", 8)
	_gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_gauges)
	_heat = HudWidgets.HeatDial.new()
	_heat.custom_minimum_size = Vector2(170, 104)
	_gauges.add_child(_heat)
	_gauge_a = HudWidgets.RingGauge.new("", UIKit.TEAL, 84.0)
	_gauges.add_child(_gauge_a)
	_gauge_b = HudWidgets.RingGauge.new("", UIKit.TEAL, 84.0)
	_gauges.add_child(_gauge_b)

	_dock = HBoxContainer.new()
	_dock.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock.offset_left = 16
	_dock.offset_bottom = -8
	_dock.add_theme_constant_override("separation", 14)
	_hud.add_child(_dock)

	_next_btn = UIKit.button("NEXT", Vector2(250, 84), 30, UIKit.LIME)
	_next_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_next_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_next_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_next_btn.offset_right = -16
	_next_btn.offset_bottom = -16
	_next_btn.pressed.connect(_next_stage)
	_hud.add_child(_next_btn)

	_dab_button = DabButton.new()
	_dab_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dab_button.offset_left = -200
	_dab_button.offset_top = -330
	_dab_button.offset_right = -16
	_dab_button.offset_bottom = -146
	_dab_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dab_button.visible = false
	_hud.add_child(_dab_button)

	_tag = HudWidgets.FloatTag.new()
	_hud.add_child(_tag)

	_toast = UIKit.title("", 40, UIKit.RED, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 120
	_hud.add_child(_toast)

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 20
	add_child(_overlay_layer)
	_set_hud_visible(false)


func _set_hud_visible(v: bool) -> void:
	for c: Control in [_tracker, _hint, _gauges, _dock, _next_btn]:
		c.visible = v


func _set_overlay(c: Control) -> void:
	if _overlay:
		_overlay.queue_free()
	_overlay = c
	if c:
		c.theme = UIKit.theme()
		_overlay_layer.add_child(c)


func toast(text: String, color := UIKit.RED) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2(1.3, 1.3)
	_toast.create_tween().tween_property(_toast, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	_toast_time = 1.8


# --- stages ---------------------------------------------------------------------

func _show_brief() -> void:
	stage = Stage.BRIEF
	_set_hud_visible(false)
	var panel := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.ORANGE))
	badge.add_child(UIKit.title("WORK ORDER #%d" % level.number, 22, Color.WHITE))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(badge)
	var best := GameState.get_best(level.id)
	if best.score > 0:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(spacer)
		head.add_child(UIKit.label("BEST %d" % best.score, 20, UIKit.YELLOW))
		head.add_child(StarRow.new(best.stars, 26.0))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 18)
	box.add_child(title_row)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 6)
	title_row.add_child(title_col)
	title_col.add_child(UIKit.title(level.title, 52, UIKit.YELLOW))
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	title_col.add_child(chips)
	var chip_texts := []
	if not LevelDefs.material_name(level).to_upper() in level.tags:
		chip_texts.append(LevelDefs.material_name(level).to_upper())
	if not ("LAP JOINT" in level.tags or "T-JOINT" in level.tags):
		chip_texts.append(LevelDefs.joint_name(level).to_upper())
	for tag_text in chip_texts + Array(level.tags):
		var chip := PanelContainer.new()
		var is_new: bool = tag_text in level.tags
		chip.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.PINK if is_new else UIKit.NIGHT_2))
		chip.add_child(UIKit.title(("NEW: " if is_new and tag_text != "FINAL BOSS" else "") + tag_text, 15, Color.WHITE))
		chips.add_child(chip)
	if not level.note.is_empty():
		title_row.add_child(StickyNote.new(level.note[0], level.note[1]))
	var blurb := UIKit.label(level.blurb, 20, UIKit.MUTED)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(780, 0)
	box.add_child(blurb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	box.add_child(row)
	var diagram := BevelDiagram.new()
	diagram.level = level
	diagram.custom_minimum_size = Vector2(380, 196)
	row.add_child(diagram)
	var specs := GridContainer.new()
	specs.columns = 2
	specs.add_theme_constant_override("h_separation", 10)
	specs.add_theme_constant_override("v_separation", 8)
	row.add_child(specs)
	var gap_text := "%.1f mm" % level.gap
	if level.gap_profile != "even":
		gap_text = "%.1f to %.1f mm" % [LevelDefs.min_gap(level), LevelDefs.max_gap(level)]
	var spec_rows := []
	if LevelDefs.has_prep(level):
		spec_rows.append(["BEVEL", "%d° ± %d°" % [int(level.bevel_angle), int(level.angle_tolerance)], UIKit.TEAL])
		spec_rows.append(["ROOT FACE", "%.1f mm" % level.land, UIKit.BLUE])
	elif LevelDefs.is_fillet(level):
		spec_rows.append(["FILLET LEG", "%.1f mm" % LevelDefs.fillet_leg(level), UIKit.TEAL])
	else:
		spec_rows.append(["PREP", "None! Square edges", UIKit.TEAL])
	if not LevelDefs.is_fillet(level):
		spec_rows.append(["ROOT GAP", gap_text, UIKit.PURPLE])
	spec_rows.append(["CLEAN", "%d mm each side" % int(level.clean_zone), UIKit.PINK])
	if float(level.draft) > 0.0:
		spec_rows.append(["WIND", "Gusty. Very gusty", UIKit.BLUE])
	if float(level.trailing_shield) > 0.0:
		spec_rows.append(["GAS", "Trailing shield", UIKit.BLUE])
	if spec_rows.size() < 5:
		spec_rows.append(["MAX SCORE", "%d" % LevelDefs.max_total(level), UIKit.ORANGE])
	for r in spec_rows:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UIKit.pill_box(r[2]))
		chip.add_child(UIKit.title(r[0], 16, Color.WHITE))
		specs.add_child(chip)
		specs.add_child(UIKit.label(r[1], 22, UIKit.CREAM))
	var controls := UIKit.label("Mouse: hold left button to use tools, Space or right click to dab filler.   Touch: drag with one finger, tap DAB with the other thumb.", 16, UIKit.MUTED)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.custom_minimum_size = Vector2(780, 0)
	box.add_child(controls)
	var start := UIKit.button("START JOB", Vector2(0, 84), 36, UIKit.LIME)
	start.pressed.connect(func(): _enter_stage(Stage.PREP if LevelDefs.has_prep(level) else Stage.CLEAN))
	box.add_child(start)
	_set_overlay(UIKit.overlay(panel))


func _enter_stage(s: Stage) -> void:
	_set_overlay(null)
	_set_hud_visible(true)
	stage = s
	input.active = false
	Sfx.stop_all_loops()
	var info: Dictionary = STAGE_INFO[s]
	_tracker.current = info.index
	var hint: String = info.hint
	if s == Stage.CLEAN and not _tutorial():
		var what: String = {"rust": "rust", "paint": "pink paint", "oxide": "white oxide", "grime": "grime", "ti_oxide": "oxide"}.get(level.coating, "scale")
		var grease := "finger grease" if level.material == "titanium" else "oil"
		hint = "Wire wheel the %s off %d mm each side of the joint. Spray acetone on the %s, then wipe it off with the rag." % [what, int(level.clean_zone), grease]
	elif s == Stage.WELD:
		hint = _weld_hint(hint)
	_hint_label.text = hint % int(level.bevel_angle) if "%d" in hint else hint
	_hint.modulate.a = 1.0
	_hint_time = 8.0
	_next_btn.text = info.next
	if s == Stage.CLEAN and LevelDefs.has_prep(level):
		_apply_bevels()
	view.visible = s != Stage.PREP
	bevel_view.visible = s == Stage.PREP
	bevel_view.show_guides = _tutorial()
	view.show_bevel_guides = false
	view.show_clean_guides = s == Stage.CLEAN and _tutorial()
	input.dab_enabled = s == Stage.WELD
	_dab_button.visible = s == Stage.WELD
	_heat.visible = s == Stage.WELD
	# Readouts for prep and cleaning are training wheels: tutorial job only.
	_gauge_a.visible = s == Stage.WELD or _tutorial()
	_gauge_b.visible = s != Stage.WELD and _tutorial()
	match s:
		Stage.PREP:
			_gauge_a.caption = "LEFT"
			_gauge_b.caption = "RIGHT"
		Stage.CLEAN:
			_gauge_a.caption = "SCALE"
			_gauge_a.color = UIKit.ORANGE
			_gauge_b.caption = "OIL"
			_gauge_b.color = UIKit.PINK
		Stage.WELD:
			_gauge_a.caption = "WELDED"
			_gauge_a.color = UIKit.YELLOW
	for c in _dock.get_children():
		c.queue_free()
	_tool_buttons.clear()
	var i := 1
	for t in info.tools:
		var b := HudWidgets.IconButton.new(TOOL_INFO[t][0], 96.0, UIKit.NIGHT_2)
		b.caption = TOOL_INFO[t][1]
		b.key_hint = str(i)
		b.pressed.connect(_select_tool.bind(t))
		_dock.add_child(b)
		_tool_buttons[t] = b
		i += 1
	_select_tool(info.tools[0])
	Sfx.play("star", -14.0, 0.8)
	if s == Stage.CLEAN and not LevelDefs.has_prep(level):
		toast("NO GRINDING TODAY!" if level.joint == "butt_sq" else "NO BEVEL ON A FILLET!", UIKit.LIME)


func _weld_hint(default: String) -> String:
	if level.material == "titanium":
		return "Keep the gas over the hot metal: travel steady, and stop in place so the post-flow covers the crater."
	if float(level.draft) > 0.0:
		return "Watch for the wind! When a gust picks up, let go of the arc and wait for it to pass."
	if level.material == "aluminium":
		return "Aluminium soaks up heat: start slow, then speed up as the plate warms."
	if level.joint == "lap":
		return "Aim a touch toward the bottom plate: the top edge melts first."
	if level.joint == "tee":
		return "Wet out onto the wall AND the base. Don't hug the wall."
	if LevelDefs.max_gap(level) > 2.2:
		return "Wide gap: weave from edge to edge and dab more filler."
	return default

func _tutorial() -> bool:
	return bool(level.get("tutorial", false))


## Carry the end-on bevels over to the bench view: each plate's bevel band is as wide as the
## bevel ground on its edge, with a little natural wander along the length.
func _apply_bevels() -> void:
	for i in 2:
		var b: BevelGrind = bevels[i]
		var p: PlateSurface = plates[i]
		p.apply_bevel(b.bevel_width() if b.is_ground() else 0.0, i * 2.0)


func _select_tool(t: int) -> void:
	tool = t
	Sfx.stop_all_loops()
	for k in _tool_buttons:
		(_tool_buttons[k] as HudWidgets.IconButton).selected = k == t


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
	var res := CampaignScoring.score(level, plates, weld, bevels)
	var improved := GameState.record_campaign_result(level.id, res.score, res.stars)
	GameState.last_result = res
	_show_results(res, improved)


func _show_results(res: Dictionary, improved: bool) -> void:
	_set_hud_visible(false)
	_dab_button.visible = false
	var panel := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIKit.title(Quips.headline(int(res.stars), _rng), 54, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	var verdict := UIKit.label(Quips.verdict(int(res.stars), _rng), 20, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(verdict)
	var stars := StarRow.new(0, 84.0)
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(stars)
	var score_lbl := UIKit.title("0", 46, UIKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(score_lbl)
	if improved:
		var nb := PanelContainer.new()
		nb.add_theme_stylebox_override("panel", UIKit.pill_box(UIKit.PINK))
		nb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		nb.add_child(UIKit.title("NEW BEST!", 20, Color.WHITE))
		box.add_child(nb)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(780, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var colors := {"Prep": UIKit.TEAL, "Clean": UIKit.BLUE, "Weld": UIKit.ORANGE, "Gas": UIKit.PURPLE}
	for s in res.sections:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		list.add_child(row)
		var name_lbl := UIKit.title(String(s.name).to_upper(), 24, colors.get(s.name, UIKit.CREAM))
		name_lbl.custom_minimum_size = Vector2(110, 0)
		row.add_child(name_lbl)
		var frac := float(s.score) / float(s.max)
		var bar := ScoreBar.new(frac, colors.get(s.name, UIKit.LIME))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		row.add_child(UIKit.title("%d / %d" % [s.score, s.max], 22, UIKit.CREAM))
		if s.notes.is_empty():
			list.add_child(UIKit.label("      " + Quips.spot_on(_rng), 17, UIKit.LIME))
		for n in s.notes:
			var nl := UIKit.label("      • " + n, 17, UIKit.MUTED)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(nl)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var retry := UIKit.button("RETRY", Vector2(190, 76), 28, UIKit.BLUE)
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	buttons.add_child(retry)
	var view_btn := UIKit.button("ADMIRE WELD", Vector2(240, 76), 28, UIKit.TEAL)
	view_btn.pressed.connect(func(): _set_overlay(_admire_overlay(res)))
	buttons.add_child(view_btn)
	var menu := UIKit.button("MENU", Vector2(190, 76), 28, UIKit.PURPLE)
	menu.pressed.connect(func(): GameState.goto("res://scenes/main_menu.tscn"))
	buttons.add_child(menu)
	var next_id := GameState.next_level_id(level.id)
	if next_id != "" and GameState.is_unlocked(next_id):
		var next := UIKit.button("NEXT JOB", Vector2(220, 76), 28, UIKit.LIME)
		next.pressed.connect(func():
			GameState.current_level_id = next_id
			get_tree().reload_current_scene())
		buttons.add_child(next)
	_set_overlay(UIKit.overlay(panel))
	# Count the score up, then pop the stars in one by one.
	var tw := score_lbl.create_tween()
	tw.tween_method(func(v: float): score_lbl.text = "%d / %d" % [int(v), res.max], 0.0, float(res.score), 1.0).set_ease(Tween.EASE_OUT)
	for i in res.stars:
		await get_tree().create_timer(0.5 + i * 0.35).timeout
		if not is_instance_valid(stars):
			return
		stars.stars = i + 1
		Sfx.play("star", -6.0, 1.0 + i * 0.12)


func _admire_overlay(res: Dictionary) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := UIKit.button("BACK TO RESULTS", Vector2(320, 76), 26, UIKit.PURPLE)
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.grow_horizontal = Control.GROW_DIRECTION_BOTH
	back.grow_vertical = Control.GROW_DIRECTION_BEGIN
	back.offset_bottom = -20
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
	var panel := UIKit.panel(30)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(UIKit.title("PAUSED", 56, UIKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.label(Quips.pick(Quips.PAUSE, _rng), 18, UIKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UIKit.button("RESUME", Vector2(340, 80), 30, UIKit.LIME)
	resume.pressed.connect(func():
		paused = false
		_set_overlay(null))
	box.add_child(resume)
	var restart := UIKit.button("RESTART JOB", Vector2(340, 80), 30, UIKit.BLUE)
	restart.pressed.connect(func(): get_tree().reload_current_scene())
	box.add_child(restart)
	var sound := UIKit.button("SOUND", Vector2(340, 80), 30, UIKit.PINK)
	sound.pressed.connect(func(): _set_overlay(UIKit.overlay(AudioSettings.panel(_show_pause))))
	box.add_child(sound)
	var menu := UIKit.button("MAIN MENU", Vector2(340, 80), 30, UIKit.PURPLE)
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
		view.emit_sparks(weld.torch, 6, Vector2.UP, PI, 25.0, UIKit.YELLOW)
	else:
		Sfx.play("clunk", -4.0)
		toast(Quips.pick(Quips.COLD_DAB, _rng) if weld.arc_on else "STRIKE THE ARC FIRST!")


# --- per-frame ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_toast_time -= delta
	if _toast_time <= 0.0:
		_toast.text = ""
	_hint_time -= delta
	if _hint_time < 1.0:
		_hint.modulate.a = clampf(_hint_time, 0.0, 1.0)
	var playing := _playing()
	var wp := view.get_global_transform_with_canvas().affine_inverse() * input.screen_pos
	view.tool = tool
	view.tool_pos = wp
	view.tool_visible = playing and (input.active or input.has_hover) and not _hud_blocks(input.finger_pos)
	view.tool_active = playing and input.active
	if stage == Stage.PREP:
		view.tool_visible = false
		var holding := playing and input.active and tool == T.GRINDER
		bevel_view.pointer_visible = playing and (input.active or input.has_hover) and not _hud_blocks(input.finger_pos)
		var removed := bevel_view.update(delta, input.screen_pos, holding)
		if holding:
			Sfx.loop("grinder", true, -8.0, 0.92 if removed > 0.0 else 1.05)
		else:
			Sfx.loop("grinder", false)
	elif playing:
		match stage:
			Stage.CLEAN:
				_use_tool(wp, delta)
			Stage.WELD:
				_weld_step(wp, delta)
				if weld.arc_on:
					view.tool_pos = weld.torch   # draw the torch where the arc actually is
	elif stage == Stage.WELD or weld.arc_on:
		weld.step(delta, false, wp)
	for p: PlateSurface in plates:
		p.flush()
	_job_effects(delta)
	_tag.position = input.screen_pos + Vector2(0, -78)
	_readout_timer -= delta
	if _readout_timer <= 0.0:
		_readout_timer = 0.08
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
				view.emit_sparks(wp + Vector2(0, -away * 1.5), mini(n, 14), Vector2(1.0, -away * 0.6), 0.55, 95.0)
			Sfx.loop("grinder", true, -8.0, 0.92 if work > 0.0 else 1.05)
		T.WIRE_WHEEL:
			var removed := 0.0
			for i in 2:
				removed += plates[i].wire_wheel(view.to_plate(i, wp), WorkpieceView.WHEEL_R, dt)
			if removed > 0.002:
				view.emit_dust(wp, 2, Color(0.55, 0.3, 0.15, 0.9), 16.0, 0.3)
			if _rng.randf() < 0.35:
				view.emit_sparks(wp, 1, Vector2.from_angle(_rng.randf() * TAU), 0.3, 50.0, UIKit.YELLOW)
			Sfx.loop("wirewheel", true, -10.0, 1.0 if removed > 0.002 else 1.1)
		T.ACETONE:
			for i in 2:
				plates[i].spray(view.to_plate(i, wp), WorkpieceView.SPRAY_R, view.now())
			view.add_wet_stamp(wp)
			view.emit_dust(wp, 3, Color(0.6, 0.9, 1.0, 0.7), 12.0, 0.5, 0.45)
			Sfx.loop("spray", true, -12.0)
		T.RAG:
			var removed := 0.0
			for i in 2:
				removed += plates[i].wipe(view.to_plate(i, wp), WorkpieceView.RAG_R, dt, view.now())
			if removed > 0.001:
				view.emit_dust(wp, 1, Color(0.45, 0.3, 0.1, 0.7), 6.0, 0.3)
				if _rng.randf() < 0.2:
					view.emit_dust(wp, 1, Color(1, 1, 1, 0.9), 10.0, 0.25, 0.3)
			var moving := input.consume_delta().length() > 0.5
			Sfx.loop("rag", moving, -8.0)


## A thumb skipping across glass lifts for a frame or two. Keep the arc going through a lift
## this short, so touching down again carries on the same puddle.
const ARC_GRACE := 0.12
var _arc_grace := 0.0
var _wobble_tip_shown := false


func _weld_step(wp: Vector2, dt: float) -> void:
	var want := input.active and tool == T.TORCH
	if want:
		_arc_grace = ARC_GRACE
	else:
		_arc_grace -= dt
		want = tool == T.TORCH and weld.arc_on and _arc_grace > 0.0
	weld.step(dt, want, wp)
	if not _wobble_tip_shown and absf(weld.drift.y) > 2.5:
		_wobble_tip_shown = true
		toast("WOBBLY HANDS! STEER IT BACK ON THE JOINT", UIKit.YELLOW)
	if weld.arc_on:
		var molten := weld.is_molten()
		Sfx.loop("arc", true, -10.0 if molten else -14.0, 1.0 + clampf(weld.puddle_heat - 1.0, -0.2, 0.3))
		if molten and _rng.randf() < 0.2:
			view.emit_sparks(weld.torch, 1, Vector2.from_angle(_rng.randf() * TAU), PI, 20.0, UIKit.YELLOW)
	else:
		Sfx.loop("arc", false)


## Per-job happenings while welding: wind gusts, and a running commentary when things go
## wrong (or very pink).
func _job_effects(delta: float) -> void:
	var welding := _playing() and stage == Stage.WELD
	if welding:
		_job_time += delta
		draft.update(delta)
	weld.draft = draft.offset()
	view.draft_level = draft.level if stage == Stage.WELD else 0.0
	view.draft_dir = draft.dir
	if not welding:
		return
	if draft.phase == Draft.Phase.RISING and draft.gusts == 1:
		_quip("first_gust", "WHO LEFT THE ROLLER DOOR OPEN?!", UIKit.BLUE, 99.0)
	elif draft.phase == Draft.Phase.RISING:
		_quip("gust", Quips.pick(Quips.GUST, _rng), UIKit.BLUE, 6.0)
	if weld.puddle_exposed() and draft.level > 0.5:
		_quip("pores", "POROSITY! LET GO TILL IT PASSES", UIKit.RED, 4.0)
	if weld.react > 0.0 and weld.arc_on:
		var i := clampi(int(round((weld.torch.x - 3.0) / WeldSim.SAMPLE)), 0, weld.n - 1)
		if weld.oxid[i] > 0.32:
			_quip("blue", "IT'S GOING BLUE! KEEP THE GAS ON IT!", UIKit.BLUE, 5.0)
	var burned := 0
	for b in weld.burned:
		burned += b
	if burned > _burned_seen:
		_quip("burn", Quips.pick(Quips.BURN, _rng), UIKit.RED, 4.0)
	_burned_seen = burned
	if weld.soak > 0.0 and weld.base_heat > 0.3:
		_quip("soak", "THE PLATE'S HEATING UP: SPEED UP!", UIKit.ORANGE, 99.0)


## A toast that only shows again after `cooldown` seconds.
func _quip(id: String, text: String, color: Color, cooldown: float) -> void:
	if _job_time < float(_quips.get(id, 0.0)):
		return
	_quips[id] = _job_time + cooldown
	toast(text, color)


func _update_readout(wp: Vector2) -> void:
	_tag.text = ""
	match stage:
		Stage.PREP:
			if not _tutorial():
				return
			for i in 2:
				var bv: BevelGrind = bevels[i]
				var g: HudWidgets.RingGauge = _gauge_a if i == 0 else _gauge_b
				var depth := float(level.thickness) - bv.land()
				var want := float(level.thickness) - float(level.land)
				g.value = clampf(depth / want, 0.0, 1.0)
				var fit := bv.face_fit()
				var ok_angle: bool = fit.ok and absf(float(fit.angle) - level.bevel_angle) <= level.angle_tolerance
				g.center_text = "%d°" % roundi(fit.angle) if fit.ok else "--"
				g.color = UIKit.LIME if ok_angle else UIKit.TEAL
			if input.active or input.has_hover:
				var a: float = bevel_view.aim_angle
				_tag.text = "%d°" % roundi(a)
				var err := a - float(level.bevel_angle)
				_tag.color = UIKit.LIME if absf(err) <= level.angle_tolerance else (UIKit.YELLOW if err < 0 else UIKit.RED)
		Stage.CLEAN:
			if not _tutorial():
				if tool == T.RAG and input.active:
					var wet_now := false
					for i in 2:
						wet_now = wet_now or plates[i].is_wet(view.to_plate(i, wp), view.now())
					_tag.text = "" if wet_now else "DRY! SPRAY FIRST"
					_tag.color = UIKit.YELLOW
				return
			var clean: float = (plates[0].zone_cleanliness() + plates[1].zone_cleanliness()) * 0.5
			var oil: float = (plates[0].oil_remaining() + plates[1].oil_remaining()) * 0.5
			_gauge_a.value = clean
			_gauge_a.center_text = "%d%%" % roundi(clean * 100.0)
			_gauge_b.value = 1.0 - oil
			_gauge_b.center_text = "%d%%" % roundi((1.0 - oil) * 100.0)
			if tool == T.RAG and input.active:
				var wet := false
				for i in 2:
					wet = wet or plates[i].is_wet(view.to_plate(i, wp), view.now())
				_tag.text = "WET" if wet else "DRY! SPRAY FIRST"
				_tag.color = UIKit.TEAL if wet else UIKit.YELLOW
		Stage.WELD:
			var prog := weld.progress(level.weld_ends_margin)
			_gauge_a.value = prog
			_gauge_a.center_text = "%d%%" % roundi(prog * 100.0)
			var h := weld.puddle_heat if weld.arc_on else 0.0
			_heat.heat = clampf(h / 1.8, 0.0, 1.0)
			_heat.good_from = 0.7 / 1.8
			_heat.good_to = minf(1.25, weld.overheat - 0.1) / 1.8
			var lbl := "ARC OFF"
			if weld.arc_on:
				lbl = "HEATING..."
				if h >= WeldSim.MELT:
					if h < 0.7:
						lbl = "COLD: SLOW DOWN"
					elif h <= minf(1.25, weld.overheat - 0.1):
						lbl = "PERFECT HEAT"
					elif h <= weld.overheat:
						lbl = "HOT: SPEED UP"
					else:
						lbl = "TOO HOT!"
			_heat.label = lbl


## Animated score bar for the results screen.
class ScoreBar:
	extends Control
	var target := 0.0
	var shown := 0.0
	var color := UIKit.LIME

	func _init(p_target: float, p_color: Color) -> void:
		target = p_target
		color = p_color
		custom_minimum_size = Vector2(200, 30)

	func _process(delta: float) -> void:
		if shown != target:
			shown = move_toward(shown, target, delta * 0.9)
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0, 4), Vector2(size.x, size.y - 8))
		var bg := StyleBoxFlat.new()
		bg.bg_color = UIKit.INK
		bg.set_corner_radius_all(12)
		draw_style_box(bg, r)
		if shown > 0.01:
			var fg := StyleBoxFlat.new()
			fg.bg_color = color
			fg.set_corner_radius_all(10)
			draw_style_box(fg, Rect2(r.position + Vector2(3, 3), Vector2((r.size.x - 6) * shown, r.size.y - 6)))
			draw_rect(Rect2(r.position + Vector2(8, 6), Vector2(maxf(0, (r.size.x - 22) * shown), 4)), Color(1, 1, 1, 0.3))


## The big round DAB button for thumbs. Purely visual; PointerInput handles the touch.
class DabButton:
	extends Control
	var _flash := 0.0
	var _t := 0.0

	func flash() -> void:
		_flash = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_flash = maxf(0.0, _flash - delta * 6.0)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44 * (1.0 + 0.08 * _flash)
		draw_circle(c, r + 14 + 3 * sin(_t * 3.0), Color(UIKit.ORANGE, 0.18))
		draw_circle(c + Vector2(0, 8 - 5 * _flash), r + 5, UIKit.INK)
		draw_circle(c, r + 5, UIKit.INK)
		draw_circle(c + Vector2(0, 6 - 4 * _flash), r, UIKit.ORANGE.darkened(0.4))
		draw_circle(c + Vector2(0, 2 * _flash), r, UIKit.ORANGE.lerp(UIKit.YELLOW, _flash))
		draw_circle(c + Vector2(-r * 0.25, -r * 0.3), r * 0.4, Color(1, 1, 1, 0.18))
		# Filler rod icon.
		draw_line(c + Vector2(-r * 0.45, r * 0.05), c + Vector2(r * 0.5, -r * 0.6), UIKit.INK, 12)
		draw_line(c + Vector2(-r * 0.45, r * 0.05), c + Vector2(r * 0.5, -r * 0.6), Color("d99a5b"), 6)
		UIKit.draw_text(self, c + Vector2(-r, r * 0.55), "DAB", 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 10)


## The foreman's note stuck to the work order.
class StickyNote:
	extends Control

	func _init(who: String, text: String) -> void:
		custom_minimum_size = Vector2(270, 150)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var body := UIKit.label(text.replace("\n", " "), 19, UIKit.INK)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.position = Vector2(22, 34)
		body.size = Vector2(228, 90)
		add_child(body)
		var sig := UIKit.title("- " + who, 18, Color("c2410c"), HORIZONTAL_ALIGNMENT_RIGHT)
		sig.remove_theme_constant_override("outline_size")
		sig.add_theme_constant_override("outline_size", 0)
		sig.position = Vector2(20, 112)
		sig.size = Vector2(230, 26)
		add_child(sig)
		resized.connect(func(): pivot_offset = size * 0.5)
		rotation = deg_to_rad(3.0)

	func _draw() -> void:
		var r := Rect2(Vector2(8, 6), size - Vector2(16, 12))
		draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.35))
		draw_rect(r.grow(3), UIKit.INK)
		draw_rect(r, Color("ffe066"))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 20)), Color("ffd23f"))
		draw_rect(Rect2(Vector2(size.x * 0.5 - 34, r.position.y - 10), Vector2(68, 20)), Color(1, 1, 1, 0.55))
