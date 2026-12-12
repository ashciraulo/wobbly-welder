extends SceneTree
## Tuning aid: for each job, sweep travel speed / dab rate / weave / aim with a scripted welder
## and print the best weld (+gas) result. Run: godot --headless --path . --script res://tests/tune_levels.gd

func _init() -> void:
	var only := OS.get_environment("LEVEL")
	for id in LevelDefs.ORDER:
		if only != "" and id != only:
			continue
		var lv := LevelDefs.get_level(id)
		var best := {}
		for speed in [1.4, 1.7, 2.0, 2.3, 2.6, 3.0, 3.5]:
			for dab in [0.45, 0.55, 0.68, 0.8]:
				for weave in [0.0, 1.0, 2.0, 3.0]:
					for aim in ([0.0] if not LevelDefs.is_fillet(lv) else [0.5, 1.0, 1.5, 2.0]):
						for ramp in ([0.0] if float(Materials.get_mat(lv.material).soak) <= 0.0 else [0.0, 0.4, 0.8]):
							var r := Bot.run(lv, speed, dab, weave, aim, ramp, float(OS.get_environment("WOBBLE")) if OS.get_environment("WOBBLE") != "" else 0.0)
							if best.is_empty() or r.frac > best.frac:
								best = r
		print("%-14s best %.3f  speed %.1f dab %.2f weave %.1f aim %.1f ramp %.1f  %s" % [id, best.frac, best.speed, best.dab, best.weave, best.aim, best.ramp, best.notes])
	quit()
