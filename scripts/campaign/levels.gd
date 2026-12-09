class_name LevelDefs
extends RefCounted
## Campaign job cards. All lengths in millimetres, angles in degrees.

const STAR_THRESHOLDS := [0.5, 0.75, 0.9]

const LEVELS := {
	"l1_vbutt": {
		"id": "l1_vbutt",
		"number": 1,
		"title": "Single-V Butt Joint",
		"subtitle": "Tutorial: 6 mm plate",
		"tutorial": true,
		"blurb": "Two mild steel plates need a full-length butt weld. Bevel the edges, clean them up and run a single TIG pass. This first job shows you guide lines and readouts.",
		"material": "Mild steel",
		"thickness": 6.0,
		"plate_length": 100.0,
		"plate_width": 25.0,
		"bevel_angle": 30.0,
		"angle_tolerance": 3.0,
		"land": 1.0,
		"gap": 1.5,
		"clean_zone": 15.0,
		"oil_spots": 5,
		"toe_margin": 0.3,
		"weld_ends_margin": 3.0,
		"seed": 101,
		"max_score": {"prep": 3000, "clean": 2000, "weld": 5000},
	},
	"l2_vbutt_8": {
		"id": "l2_vbutt_8",
		"number": 2,
		"title": "Heavier Single-V",
		"subtitle": "8 mm plate, no guides",
		"tutorial": false,
		"blurb": "Thicker plate and a wider bevel. No guide lines or readouts this time: judge the angle and the cleaning by eye. The wider joint wants a little weave.",
		"material": "Mild steel",
		"thickness": 8.0,
		"plate_length": 100.0,
		"plate_width": 28.0,
		"bevel_angle": 35.0,
		"angle_tolerance": 3.0,
		"land": 1.5,
		"gap": 1.5,
		"clean_zone": 17.0,
		"oil_spots": 7,
		"toe_margin": 0.3,
		"weld_ends_margin": 3.0,
		"seed": 202,
		"max_score": {"prep": 3000, "clean": 2000, "weld": 5000},
	},
}

const ORDER := ["l1_vbutt", "l2_vbutt_8"]


static func get_level(id: String) -> Dictionary:
	return LEVELS.get(id, LEVELS["l1_vbutt"])


static func bevel_height(level: Dictionary) -> float:
	return level.thickness - level.land


static func bevel_target_width(level: Dictionary) -> float:
	return bevel_height(level) * tan(deg_to_rad(level.bevel_angle))


## Half-width the cap must reach on each side of the joint centreline to wet both toes.
static func required_half_cap(level: Dictionary) -> float:
	return level.gap * 0.5 + bevel_target_width(level) + level.toe_margin


static func max_total(level: Dictionary) -> int:
	var m: Dictionary = level.max_score
	return int(m.prep + m.clean + m.weld)


static func stars_for(score: int, max_score: int) -> int:
	var frac := float(score) / float(max_score)
	var stars := 0
	for t in STAR_THRESHOLDS:
		if frac >= t:
			stars += 1
	return stars
