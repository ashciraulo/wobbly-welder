class_name LevelDefs
extends RefCounted
## Campaign job cards. All lengths in millimetres, angles in degrees.
##
## Each job only lists what differs from DEFAULTS. The knobs:
##   joint       "butt_v" (bevelled butt), "butt_sq" (square-edge butt, thin sheet, no grinding),
##               "lap" (one plate on top of the other) or "tee" (a plate standing on another).
##               Lap and tee welds are fillets: no prep stage, and the two sides don't melt alike.
##   material    a Materials id: mild, stainless, aluminium, titanium
##   gap_profile how the root gap runs along the joint: even, taper, pinch or wavy (Steve's work),
##               from `gap` to `gap_to`
##   coating     what's on the plates: mill_scale, rust, paint, grime, oxide, ti_oxide
##   draft       mm the gusts push the shielding gas about (0 = no draught)
##   trailing_shield  mm of extra gas cover behind the torch (titanium jobs)
##   tacks       tack welds already holding the joint
##   note        the foreman's sticky note on the work order: [who, what]

const STAR_THRESHOLDS := [0.5, 0.75, 0.9]

const DEFAULTS := {
	"tutorial": false,
	"chapter": 0,
	"material": "mild",
	"joint": "butt_v",
	"thickness": 6.0,
	"plate_length": 100.0,
	"plate_width": 25.0,
	"bevel_angle": 30.0,
	"angle_tolerance": 3.0,
	"land": 1.0,
	"gap": 1.5,
	"gap_profile": "even",
	"gap_to": 1.5,
	"clean_zone": 15.0,
	"oil_spots": 5,
	"coating": "mill_scale",
	"toe_margin": 0.3,
	"weld_ends_margin": 3.0,
	"draft": 0.0,
	"trailing_shield": 0.0,
	"tacks": 0,
	"note": [],
	"tags": [],
	"seed": 1,
}

const CHAPTERS := [
	{"name": "FIRST WEEK", "sub": "Mild steel, mild manners", "color": Color("ff8a1f")},
	{"name": "SHINY THINGS", "sub": "Stainless and aluminium", "color": Color("1fc8b8")},
	{"name": "ROLLER DOOR SEASON", "sub": "The gas keeps blowing away", "color": Color("3d8bff")},
	{"name": "SPACE METAL", "sub": "Titanium. Don't let it breathe", "color": Color("8a5cff")},
]

const LEVELS := {
	# --- Chapter 1: First week -----------------------------------------------------------
	"l1_vbutt": {
		"title": "Single-V Butt Joint",
		"subtitle": "Tutorial: 6 mm plate",
		"tutorial": true,
		"blurb": "Welcome to the shop! Two mild steel plates, one weld, zero pressure. Bevel the edges, clean them up and run a single TIG pass. This first job has guide lines and readouts, like training wheels for welding.",
		"note": ["Gazza (foreman)", "Rule 1: don't weld your fingers.\nRule 2: see rule 1."],
		"seed": 101,
	},
	"l2_vbutt_8": {
		"title": "Heavier Single-V",
		"subtitle": "8 mm plate, no training wheels",
		"blurb": "Thicker plate, wider bevel, and the training wheels are off: judge the angle and the cleaning by eye. The wider joint wants a little weave.",
		"thickness": 8.0, "plate_width": 28.0, "bevel_angle": 35.0, "land": 1.5,
		"clean_zone": 17.0, "oil_spots": 7,
		"seed": 202,
	},
	"l3_sheet": {
		"title": "Thin Sheet Shuffle",
		"subtitle": "3 mm square butt",
		"blurb": "Dave's ute tray has a crack in it. It's 3 mm sheet so there's no bevel to grind, but it'll burn through if you look at it funny. Keep moving and don't cook it.",
		"joint": "butt_sq", "thickness": 3.0, "gap": 0.8, "gap_to": 0.8, "plate_width": 24.0,
		"clean_zone": 12.0, "oil_spots": 4,
		"note": ["Gazza", "No grinding on this one.\nSteve, put the grinder DOWN."],
		"tags": ["NO BEVEL", "THIN SHEET"],
		"seed": 303,
	},
	"l4_lap": {
		"title": "Lap It Up",
		"subtitle": "Lap joint fillet, 5 mm",
		"blurb": "One plate sits on top of the other and you weld the corner. The top plate's edge melts way faster than the plate underneath, so aim a touch toward the bottom plate or you'll eat the edge away.",
		"joint": "lap", "thickness": 5.0, "gap": 0.0, "gap_to": 0.0, "clean_zone": 12.0,
		"tags": ["LAP JOINT"],
		"seed": 404,
	},
	"l5_tee": {
		"title": "Tee Time",
		"subtitle": "T-joint fillet, 6 mm",
		"blurb": "A T-bracket for a box trailer. All that metal soaks up heat, so take it slower than you'd think and let the puddle wet both the wall and the base. Hug the wall too hard and you'll undercut it.",
		"joint": "tee", "thickness": 6.0, "gap": 0.0, "gap_to": 0.0, "clean_zone": 12.0,
		"tags": ["T-JOINT"],
		"seed": 505,
	},
	"l6_wide": {
		"title": "Mind The Gap",
		"subtitle": "3.5 mm root gap",
		"blurb": "These plates were fitted with a gap you could post a letter through. Weave from edge to edge and feed plenty of filler: the arc has nothing to bite on in the middle of the gap, and a hot puddle drops straight through.",
		"gap": 3.5, "gap_to": 3.5, "plate_width": 26.0,
		"note": ["Gazza", "Uh oh, someone let Steve near a grinder again!"],
		"tags": ["WIDE GAP"],
		"seed": 606,
	},
	"l7_taper": {
		"title": "Steve's Taper",
		"subtitle": "Gap opens from 1.5 to 4 mm",
		"blurb": "It starts off fine. It ends... less fine. Widen your weave and add more filler as the gap opens up.",
		"gap": 1.5, "gap_profile": "taper", "gap_to": 4.0,
		"note": ["Steve (apprentice)", "In my defence, the grinder\nwas already running."],
		"tags": ["UNEVEN GAP"],
		"seed": 707,
	},
	"l8_rusty": {
		"title": "Found It Behind The Shed",
		"subtitle": "Rusty 8 mm, tacked",
		"blurb": "Big Kev wants a hinge plate for his gate. The steel's been behind his shed since 1987. It's already tacked: melt those tacks into the weld, and go easy on the filler over them.",
		"thickness": 8.0, "plate_width": 28.0, "bevel_angle": 35.0, "land": 1.5, "clean_zone": 17.0,
		"coating": "rust", "oil_spots": 9, "tacks": 3,
		"note": ["Big Kev", "It's not rust, it's\n\"character\"."],
		"tags": ["RUST", "TACKS"],
		"seed": 808,
	},
	# --- Chapter 2: Shiny things ---------------------------------------------------------
	"l9_ss_sheet": {
		"chapter": 1,
		"title": "Stainless Splashback",
		"subtitle": "3 mm stainless square butt",
		"blurb": "Stainless holds on to heat like a grudge. Overheat it and the bead goes gold, then blue, then \"please explain\". Keep moving and keep it cool.",
		"material": "stainless", "joint": "butt_sq", "thickness": 3.0, "gap": 0.8, "gap_to": 0.8,
		"plate_width": 24.0, "clean_zone": 12.0, "coating": "grime",
		"tags": ["STAINLESS STEEL"],
		"seed": 909,
	},
	"l10_ss_v": {
		"chapter": 1,
		"title": "Coffee Van Counter",
		"subtitle": "6 mm stainless single-V",
		"blurb": "Gazza's mate runs a coffee van and wants a stainless counter bracket. It's going to be looked at by hipsters all day, so make it pretty: no heat tint.",
		"material": "stainless", "coating": "grime",
		"note": ["Coffee van guy", "Can you make the weld\nlook artisanal?"],
		"seed": 1010,
	},
	"l11_al_lap": {
		"chapter": 1,
		"title": "Tinnie Repair",
		"subtitle": "4 mm aluminium lap joint",
		"blurb": "Aluminium needs heaps of heat to get going, then the whole plate warms up and suddenly it's too much. Start slow, speed up as you go, and wire brush off every bit of that white oxide first.",
		"material": "aluminium", "joint": "lap", "thickness": 4.0, "gap": 0.0, "gap_to": 0.0,
		"clean_zone": 12.0, "coating": "oxide",
		"note": ["Gazza", "If it starts sagging,\nyou're too slow. Or too hot.\nOr both."],
		"tags": ["ALUMINIUM"],
		"seed": 1111,
	},
	"l12_al_v": {
		"chapter": 1,
		"title": "Boat Trailer",
		"subtitle": "6 mm aluminium single-V",
		"blurb": "A cracked boat trailer cross-member. Same deal as the tinnie: big heat to start, then speed up as the plate soaks it up.",
		"material": "aluminium", "coating": "oxide", "oil_spots": 7,
		"seed": 1212,
	},
	"l13_ss_wavy": {
		"chapter": 1,
		"title": "Freehand Friday",
		"subtitle": "Stainless, wavy gap",
		"blurb": "Steve cut these on the bandsaw. Freehand. On a Friday afternoon. The gap wanders all over the place, so keep adjusting your weave and filler, and don't cook the stainless.",
		"material": "stainless", "coating": "grime", "gap": 1.2, "gap_profile": "wavy", "gap_to": 3.6,
		"note": ["Steve", "It's not wonky,\nit's hand-crafted."],
		"tags": ["UNEVEN GAP"],
		"seed": 1313,
	},
	"l14_paint": {
		"chapter": 1,
		"title": "Fluoro Pink",
		"subtitle": "Painted plate, pinched gap",
		"blurb": "Someone painted the plates fluoro pink. Nobody knows why. Paint ruins welds, so wire wheel every last bit of it out of the clean zone. The gap opens up in the middle, too.",
		"coating": "paint", "gap": 1.5, "gap_profile": "pinch", "gap_to": 3.2,
		"note": ["Bev (accounts)", "It was MEANT to be\nfor the office bike rack."],
		"tags": ["PAINT"],
		"seed": 1414,
	},
	# --- Chapter 3: Roller door season ---------------------------------------------------
	"l15_draft": {
		"chapter": 2,
		"title": "Who Left The Door Open?",
		"subtitle": "Mild steel in a draught",
		"blurb": "The Fremantle Doctor is blowing straight through the roller door and taking your shielding gas with it. Watch for the gusts: when the wind picks up, ease off the arc and wait it out, or you'll get a bead full of pinholes.",
		"draft": 6.0,
		"note": ["Gazza", "STEVE. DOOR."],
		"tags": ["DRAUGHT"],
		"seed": 1515,
	},
	"l16_draft_al": {
		"chapter": 2,
		"title": "Breezy Boat Ramp",
		"subtitle": "Aluminium lap, in the wind",
		"blurb": "An emergency fix down at the boat ramp. Aluminium heat soak AND a sea breeze. Start hot, speed up, and dodge the gusts.",
		"material": "aluminium", "joint": "lap", "thickness": 4.0, "gap": 0.0, "gap_to": 0.0,
		"clean_zone": 12.0, "coating": "oxide", "draft": 5.0,
		"seed": 1616,
	},
	"l17_draft_tee": {
		"chapter": 2,
		"title": "Gusty Gate Post",
		"subtitle": "Rusty tacked T-joint, windy",
		"blurb": "Big Kev's back. The gate hinge worked, so now he wants the post welded on. Rusty, tacked, and the wind's up. Of course it is.",
		"joint": "tee", "gap": 0.0, "gap_to": 0.0, "clean_zone": 12.0, "coating": "rust",
		"tacks": 2, "draft": 5.5, "oil_spots": 7,
		"note": ["Big Kev", "Same steel as last time.\nFrom behind the OTHER shed."],
		"seed": 1717,
	},
	# --- Chapter 4: Space metal ----------------------------------------------------------
	"l18_ti_sheet": {
		"chapter": 3,
		"title": "Space Metal",
		"subtitle": "3 mm titanium, trailing shield",
		"blurb": "Titanium soaks up oxygen like Steve soaks up smoko. While it's hot it has to stay under argon, or it goes straw, then blue, then crumbly grey. You've got a trailing shield: travel steady, and when you stop, the gas keeps flowing at the torch to cover the crater.",
		"material": "titanium", "joint": "butt_sq", "thickness": 3.0, "gap": 0.8, "gap_to": 0.8,
		"plate_width": 24.0, "clean_zone": 12.0, "coating": "ti_oxide", "trailing_shield": 12.0,
		"note": ["Gazza", "Silver is good. Straw is OK.\nBlue is pretty. Blue is SCRAP."],
		"tags": ["TITANIUM", "GAS COVER"],
		"seed": 1818,
	},
	"l19_ti_v": {
		"chapter": 3,
		"title": "Bike Frame Bits",
		"subtitle": "6 mm titanium, no shield",
		"blurb": "No trailing shield this time, just the gas from the cup. The metal behind the puddle is still hot, so travel slow and steady and keep the cup over it. Big weaves drag the gas off the hot spots.",
		"material": "titanium", "coating": "ti_oxide",
		"note": ["Fancy cyclist", "It's for my 4 kg gravel\nbike. Please don't make\nit 5 kg."],
		"seed": 1919,
	},
	"l20_ti_lap": {
		"chapter": 3,
		"title": "Fingerprints",
		"subtitle": "4 mm titanium lap joint",
		"blurb": "Someone handled the titanium without gloves. Finger grease means a contaminated weld, so get the acetone on every smudge. Then aim for the bottom plate and keep the gas on it.",
		"material": "titanium", "joint": "lap", "thickness": 4.0, "gap": 0.0, "gap_to": 0.0,
		"clean_zone": 12.0, "coating": "ti_oxide", "oil_spots": 12, "trailing_shield": 8.0,
		"note": ["Gazza", "Whose pie fingers\nare these?! STEVE."],
		"seed": 2020,
	},
	"l21_ti_gap": {
		"chapter": 3,
		"title": "Titanium Taper",
		"subtitle": "Titanium, gap 1.5 to 3.5 mm",
		"blurb": "Steve got hold of the titanium. And the grinder. The gap opens up as you go, which means more weave, which means more chances to drag the gas off the hot metal.",
		"material": "titanium", "coating": "ti_oxide", "gap": 1.5, "gap_profile": "taper", "gap_to": 3.5,
		"trailing_shield": 8.0,
		"note": ["Steve", "Titanium is MUCH\nharder to grind straight.\nTrust me."],
		"seed": 2121,
	},
	"l22_ti_draft": {
		"chapter": 3,
		"title": "Rocket Bracket",
		"subtitle": "Titanium T-joint in a draught",
		"blurb": "A mount for a real rocket (allegedly). Titanium, a T-joint, and the roller door is open again. Wait out the gusts: a gust over hot titanium turns it blue in a heartbeat.",
		"material": "titanium", "joint": "tee", "gap": 0.0, "gap_to": 0.0, "clean_zone": 12.0,
		"coating": "ti_oxide", "draft": 4.5, "trailing_shield": 8.0,
		"note": ["Gazza", "If this goes to space\nwith blue welds I'm\nblaming the wind."],
		"seed": 2222,
	},
	"l23_steve": {
		"chapter": 3,
		"title": "Steve's Masterpiece",
		"subtitle": "Everything. All at once.",
		"blurb": "Steve's leaving trophy, made by Steve, for Steve. Stainless, painted pink, freehand-cut, tacked by Steve, in a gale. Weld it nicely: he cried a bit when he handed it over.",
		"material": "stainless", "coating": "paint", "gap": 1.2, "gap_profile": "wavy", "gap_to": 3.8,
		"tacks": 3, "draft": 5.0, "oil_spots": 8,
		"note": ["Steve", "Best. Apprenticeship.\nEver. (Sorry about\nthe grinders.)"],
		"tags": ["FINAL BOSS"],
		"seed": 2323,
	},
}

const ORDER := [
	"l1_vbutt", "l2_vbutt_8", "l3_sheet", "l4_lap", "l5_tee", "l6_wide", "l7_taper", "l8_rusty",
	"l9_ss_sheet", "l10_ss_v", "l11_al_lap", "l12_al_v", "l13_ss_wavy", "l14_paint",
	"l15_draft", "l16_draft_al", "l17_draft_tee",
	"l18_ti_sheet", "l19_ti_v", "l20_ti_lap", "l21_ti_gap", "l22_ti_draft", "l23_steve",
]

static var _cache := {}


## The full job card: defaults, the job's own settings, its number and its max scores.
static func get_level(id: String) -> Dictionary:
	if not LEVELS.has(id):
		id = ORDER[0]
	if _cache.has(id):
		return _cache[id]
	var lv := DEFAULTS.duplicate(true)
	lv.merge(LEVELS[id], true)
	lv.id = id
	lv.number = ORDER.find(id) + 1
	if not LEVELS[id].has("gap_to"):
		lv.gap_to = lv.gap
	lv.max_score = _max_scores(lv)
	_cache[id] = lv
	return lv


## Points available per section. Jobs without a bevel move the prep points to cleaning and
## welding; jobs where gas cover matters (titanium, draughts) get a Gas section.
static func _max_scores(lv: Dictionary) -> Dictionary:
	var gas := gas_matters(lv)
	if has_prep(lv):
		if gas:
			return {"prep": 2500, "clean": 1500, "weld": 4000, "gas": 2000}
		return {"prep": 3000, "clean": 2000, "weld": 5000}
	if gas:
		return {"clean": 2500, "weld": 5000, "gas": 2500}
	return {"clean": 3000, "weld": 7000}


static func has_prep(level: Dictionary) -> bool:
	return level.joint == "butt_v"


static func is_fillet(level: Dictionary) -> bool:
	return level.joint == "lap" or level.joint == "tee"


static func gas_matters(level: Dictionary) -> bool:
	return float(level.draft) > 0.0 or float(Materials.get_mat(level.material).react) > 0.0


static func material_name(level: Dictionary) -> String:
	return Materials.get_mat(level.material).name


static func joint_name(level: Dictionary) -> String:
	return {"butt_v": "Single-V butt", "butt_sq": "Square butt", "lap": "Lap fillet", "tee": "T fillet"}.get(level.joint, "Butt")


static func bevel_height(level: Dictionary) -> float:
	return level.thickness - level.land


static func bevel_target_width(level: Dictionary) -> float:
	if not has_prep(level):
		return 0.0
	return bevel_height(level) * tan(deg_to_rad(level.bevel_angle))


## Root gap at x mm along the joint.
static func gap_at(level: Dictionary, x: float) -> float:
	var g: float = level.gap
	var g2: float = level.gap_to
	var t := clampf(x / float(level.plate_length), 0.0, 1.0)
	match level.gap_profile:
		"taper":
			return lerpf(g, g2, t)
		"pinch":
			return lerpf(g, g2, sin(PI * t))
		"wavy":
			var w := 0.5 + 0.35 * sin(x * 0.11 + 0.7) + 0.25 * sin(x * 0.037 + 2.1)
			return lerpf(g, g2, clampf(w, 0.0, 1.0))
	return g


static func min_gap(level: Dictionary) -> float:
	return minf(float(level.gap), float(level.gap_to)) if level.gap_profile != "even" else float(level.gap)


static func max_gap(level: Dictionary) -> float:
	return maxf(float(level.gap), float(level.gap_to)) if level.gap_profile != "even" else float(level.gap)


## Fillet leg length: how far the weld has to wet out onto each plate.
static func fillet_leg(level: Dictionary) -> float:
	return clampf(float(level.thickness) * 0.55 + 0.8, 2.5, 4.2)


## Half-width the cap must reach on each side of the joint centreline to wet both toes, at x.
static func required_half_cap_at(level: Dictionary, x: float) -> float:
	match level.joint:
		"lap", "tee":
			return fillet_leg(level)
		"butt_sq":
			return gap_at(level, x) * 0.5 + 1.0 + level.toe_margin
	# The bevel band on the bench starts at the narrowest gap's edge (wider stretches just eat
	# into the plate), so the toe you can see is there; a wide stretch still needs the bead to
	# reach a little past the gap's edge.
	var toe := min_gap(level) * 0.5 + bevel_target_width(level)
	return maxf(toe, gap_at(level, x) * 0.5 + 0.8) + level.toe_margin


## Half-width the cap must reach for an even-gap job (kept for older callers and the HUD).
static func required_half_cap(level: Dictionary) -> float:
	return required_half_cap_at(level, 0.0)


## Filler wanted per sample at x, relative to a standard 1.5 mm gap. Wider gaps need more rod.
static func fill_target_at(level: Dictionary, x: float) -> float:
	if is_fillet(level):
		return 1.0
	return 1.0 + maxf(0.0, gap_at(level, x) - 1.5) * 0.35


## How readily the puddle spreads onto each side [top/left, bottom/right]. On a lap joint the
## top plate's thin edge melts first; on a tee the upright wall undercuts if you hug it.
static func side_bias(level: Dictionary) -> Vector2:
	match level.joint:
		"lap":
			return Vector2(1.35, 0.8)
		"tee":
			return Vector2(1.22, 0.84)
	return Vector2.ONE


## Heat input factor for the job: thin plate heats fast, thick plate and fillets soak it up.
static func heat_factor(level: Dictionary) -> float:
	var f := clampf(1.0 + (6.0 - float(level.thickness)) * 0.06, 0.85, 1.25)
	match level.joint:
		"tee":
			f *= 0.85
		"lap":
			f *= 0.92
	return f * float(Materials.get_mat(level.material).heat_in)


## Burn-through threshold scale: thin sheet drops through sooner.
static func burn_factor(level: Dictionary) -> float:
	return clampf(0.8 + float(level.thickness) * 0.035, 0.88, 1.1)


## Tack weld positions along the joint.
static func tack_positions(level: Dictionary) -> Array[float]:
	var out: Array[float] = []
	var n := int(level.tacks)
	var L: float = level.plate_length
	for k in n:
		out.append(L * (k + 1) / (n + 1))
	return out


static func max_total(level: Dictionary) -> int:
	var total := 0
	for v in level.max_score.values():
		total += int(v)
	return total


static func stars_for(score: int, max_score: int) -> int:
	var frac := float(score) / float(max_score)
	var stars := 0
	for t in STAR_THRESHOLDS:
		if frac >= t:
			stars += 1
	return stars
