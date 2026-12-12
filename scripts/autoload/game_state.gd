extends Node
## Global save data and navigation helpers.

const SAVE_PATH := "user://save.cfg"

var current_level_id: String = "l1_vbutt"
var last_result: Dictionary = {}

var _cfg := ConfigFile.new()


func _ready() -> void:
	_cfg.load(SAVE_PATH)
	if "--unlock-all" in OS.get_cmdline_user_args():
		unlock_all = true
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search", true)
		if typeof(q) == TYPE_STRING and "unlock" in q:
			unlock_all = true


func get_best(level_id: String) -> Dictionary:
	return {
		"score": int(_cfg.get_value("campaign", level_id + "_score", 0)),
		"stars": int(_cfg.get_value("campaign", level_id + "_stars", 0)),
	}


func record_campaign_result(level_id: String, score: int, stars: int) -> bool:
	var best := get_best(level_id)
	var improved: bool = score > int(best.score)
	if improved:
		_cfg.set_value("campaign", level_id + "_score", score)
	if stars > int(best.stars):
		_cfg.set_value("campaign", level_id + "_stars", stars)
	_cfg.save(SAVE_PATH)
	return improved


## Debug: every job unlocked (?unlock on the web, --unlock-all on the command line).
var unlock_all := false


## Jobs unlock in order: earn at least one star on a job to open the next.
func is_unlocked(level_id: String) -> bool:
	if unlock_all:
		return true
	var i := LevelDefs.ORDER.find(level_id)
	if i <= 0:
		return true
	return int(get_best(LevelDefs.ORDER[i - 1]).stars) > 0


func next_level_id(level_id: String) -> String:
	var i := LevelDefs.ORDER.find(level_id)
	if i < 0 or i + 1 >= LevelDefs.ORDER.size():
		return ""
	return LevelDefs.ORDER[i + 1]


func get_high_score(mode: String) -> int:
	return int(_cfg.get_value("endless", mode, 0))


func record_high_score(mode: String, score: int) -> bool:
	if score > get_high_score(mode):
		_cfg.set_value("endless", mode, score)
		_cfg.save(SAVE_PATH)
		return true
	return false


func get_setting(section: String, key: String, default: Variant) -> Variant:
	return _cfg.get_value("settings_" + section, key, default)


func set_setting(section: String, key: String, value: Variant, save := true) -> void:
	_cfg.set_value("settings_" + section, key, value)
	if save:
		_cfg.save(SAVE_PATH)


func goto(scene_path: String) -> void:
	get_tree().call_deferred("change_scene_to_file", scene_path)
