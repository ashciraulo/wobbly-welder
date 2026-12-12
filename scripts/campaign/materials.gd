class_name Materials
extends RefCounted
## How each metal behaves under the torch and how it looks on the bench.
##   heat_in   how readily it takes heat from the arc (aluminium wants lots of amps)
##   cool      how fast heat leaves (aluminium wicks it away, stainless and titanium hang on to it)
##   overheat  heat above which the bead goes wide and heat-tinted
##   burn      heat above which it drops through
##   soak      aluminium: the whole plate warms up as you go, so you have to speed up
##   react     titanium: metal hotter than this soaks up oxygen unless the gas covers it
##   tint_cost how much a heat-tinted (overheated) bead costs; stainless hates it

const DATA := {
	"mild": {
		"name": "Mild steel",
		"heat_in": 1.0, "cool": 1.0, "overheat": 1.4, "burn": 1.8, "soak": 0.0, "react": -1.0, "tint_cost": 1.0,
		"clean_a": Color(0.66, 0.68, 0.71), "clean_b": Color(0.80, 0.82, 0.85),
		"rod": Color("d99a5b"),
	},
	"stainless": {
		"name": "Stainless steel",
		"heat_in": 0.95, "cool": 0.72, "overheat": 1.3, "burn": 1.75, "soak": 0.0, "react": -1.0, "tint_cost": 2.0,
		"clean_a": Color(0.74, 0.76, 0.80), "clean_b": Color(0.90, 0.92, 0.95),
		"rod": Color("c9ced8"),
	},
	"aluminium": {
		"name": "Aluminium",
		"heat_in": 1.3, "cool": 1.9, "overheat": 1.4, "burn": 1.7, "soak": 0.011, "react": -1.0, "tint_cost": 1.0,
		"clean_a": Color(0.80, 0.82, 0.84), "clean_b": Color(0.91, 0.92, 0.93),
		"rod": Color("e4e6ea"),
	},
	"titanium": {
		"name": "Titanium",
		"heat_in": 0.95, "cool": 1.0, "overheat": 1.4, "burn": 1.8, "soak": 0.0, "react": 0.45, "tint_cost": 1.0,
		"clean_a": Color(0.58, 0.58, 0.60), "clean_b": Color(0.72, 0.72, 0.73),
		"rod": Color("b8b9bd"),
	},
}

## What's on the plates before you clean them: [dark colour, light colour, rust-ish accent,
## how hard the wire wheel has to work (1 = mill scale)].
const COATINGS := {
	"mill_scale": {"a": Color(0.20, 0.22, 0.26), "b": Color(0.33, 0.35, 0.40), "accent": Color(0.50, 0.27, 0.12), "accent_amt": 0.85, "wire": 1.0},
	"rust": {"a": Color(0.42, 0.20, 0.08), "b": Color(0.58, 0.31, 0.12), "accent": Color(0.30, 0.13, 0.06), "accent_amt": 1.0, "wire": 0.7},
	"paint": {"a": Color(1.0, 0.31, 0.55), "b": Color(1.0, 0.45, 0.66), "accent": Color(0.85, 0.2, 0.42), "accent_amt": 0.5, "wire": 0.55},
	"grime": {"a": Color(0.48, 0.48, 0.50), "b": Color(0.60, 0.60, 0.62), "accent": Color(0.40, 0.36, 0.30), "accent_amt": 0.5, "wire": 1.4},
	"oxide": {"a": Color(0.62, 0.63, 0.64), "b": Color(0.74, 0.75, 0.76), "accent": Color(0.86, 0.86, 0.84), "accent_amt": 0.8, "wire": 1.2},
	"ti_oxide": {"a": Color(0.36, 0.36, 0.40), "b": Color(0.46, 0.46, 0.50), "accent": Color(0.52, 0.48, 0.56), "accent_amt": 0.5, "wire": 1.2},
}


static func get_mat(id: String) -> Dictionary:
	return DATA.get(id, DATA["mild"])


static func coating(id: String) -> Dictionary:
	return COATINGS.get(id, COATINGS["mill_scale"])


## Titanium's oxide colour for an oxidation amount, and how much it's worth (1 = bright silver).
## Silver and light straw pass; blue is a reject; grey/white is very much a reject.
const OXIDE_STOPS := [
	[0.0, Color(0.86, 0.87, 0.90), 1.0],     # silver
	[0.06, Color(0.92, 0.84, 0.55), 0.9],    # light straw
	[0.16, Color(0.80, 0.60, 0.28), 0.6],    # dark straw
	[0.32, Color(0.30, 0.45, 0.92), 0.25],   # blue
	[0.55, Color(0.55, 0.32, 0.75), 0.1],    # purple
	[0.85, Color(0.84, 0.84, 0.80), 0.0],    # grey / white powder
]


static func oxide_color(o: float) -> Color:
	for i in range(OXIDE_STOPS.size() - 1, -1, -1):
		if o >= OXIDE_STOPS[i][0]:
			if i == OXIDE_STOPS.size() - 1:
				return OXIDE_STOPS[i][1]
			var t: float = (o - OXIDE_STOPS[i][0]) / (OXIDE_STOPS[i + 1][0] - OXIDE_STOPS[i][0])
			return (OXIDE_STOPS[i][1] as Color).lerp(OXIDE_STOPS[i + 1][1], clampf(t * t * t, 0.0, 1.0))
	return OXIDE_STOPS[0][1]


static func oxide_score(o: float) -> float:
	for i in range(OXIDE_STOPS.size() - 1, -1, -1):
		if o >= OXIDE_STOPS[i][0]:
			return OXIDE_STOPS[i][2]
	return 1.0


static func oxide_name(o: float) -> String:
	if o < 0.06:
		return "silver"
	if o < 0.16:
		return "straw"
	if o < 0.32:
		return "dark straw"
	if o < 0.55:
		return "blue"
	if o < 0.85:
		return "purple"
	return "grey"
