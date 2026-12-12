extends SceneTree
## Screenshot helper (not part of the test run):
##   xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/shot.gd -- <what> <level> <out.png>
## what: menu, jobs, brief, clean, weld

var _what := ""
var _out := ""
var _frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_what = args[0]
	var lv := args[1]
	_out = args[2]
	root.get_node("GameState").unlock_all = true
	root.get_node("GameState").current_level_id = lv
	var scene := "res://scenes/main_menu.tscn" if _what in ["menu", "jobs"] else "res://scenes/campaign_level.tscn"
	change_scene_to_file(scene)


func _process(_dt: float) -> bool:
	_frames += 1
	var s := current_scene
	if _frames == 5 and s:
		match _what:
			"jobs":
				s._show_jobs()
			"clean":
				s._enter_stage(s.Stage.CLEAN)
			"weld":
				_fake_weld(s)
			"results":
				_fake_weld(s)
				s._finish()
	if _frames == (150 if _what == "results" else 30):
		var img := root.get_texture().get_image()
		img.save_png(_out)
		quit()
	return false


## Clean the plates, then run a scripted weld two thirds of the way along, arc still lit.
func _fake_weld(s) -> void:
	s._enter_stage(s.Stage.WELD)
	for p in s.plates:
		for i in p.dirt.size():
			p.dirt[i] = 0.0
		for i in p.oil.size():
			p.oil[i] = 0.0
		p.repaint_all()
	var w: WeldSim = s.weld
	var lv: Dictionary = s.level
	var aim := 1.2 if LevelDefs.is_fillet(lv) else 0.0
	var dt := 1.0 / 60.0
	var x := 0.0
	var t := 0.0
	var next_dab := 0.6
	var bad := "bad" in _out
	while x < w.length * 0.62:
		s.draft.update(dt)
		w.draft = s.draft.offset() if not bad else Vector2(0, 6)
		var y := aim + sin(t * 3.0) * (maxf(0.0, w.gap_at(x) - 1.5) * 0.6 + 0.5)
		w.step(dt, true, Vector2(x, y))
		t += dt
		if t >= next_dab and w.is_molten():
			w.dab()
			next_dab = t + 0.6 / LevelDefs.fill_target_at(lv, x)
		x += (3.2 if bad else 2.0) * dt
	s.input.active = true
	s.tool = s.T.TORCH
