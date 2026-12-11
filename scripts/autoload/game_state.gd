extends Node
## Global save data and navigation helpers.

const SAVE_PATH := "user://save.cfg"

var current_level_id: String = "l1_vbutt"
var last_result: Dictionary = {}

var _cfg := ConfigFile.new()


func _ready() -> void:
	_cfg.load(SAVE_PATH)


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
