class_name Quips
extends RefCounted
## The shop banter: results headlines, toasts and menu taglines. Wobbly Welder shouldn't
## take itself too seriously.

const HEADLINES := [
	["WELL... IT'S STUCK", "MODERN ART!", "THAT'S... A WELD?"],
	["PIGEON POO WELD", "IT'LL HOLD. PROBABLY", "GRIND IT AND PAINT IT"],
	["SOLID WORK!", "NOT BAD AT ALL!", "GAZZA NODDED!"],
	["STACK OF DIMES!", "WELD OF THE WEEK!", "FRAME THAT ONE!"],
]

const VERDICTS := [
	["Gazza's going to need a minute.", "Steve says he's seen worse. Steve made worse.", "Let's call it a learning experience."],
	["It's holding together, mostly out of politeness.", "Nothing a flap disc and some paint can't hide.", "The client squinted and said \"yeah, nah\"."],
	["Gazza says \"yeah, that'll do\". High praise.", "Clean, strong, and only a little wobbly.", "The client didn't even check it. Respect."],
	["Gazza took a photo for the shop Instagram.", "Steve wants to know how you did that.", "Those dimes are so stacked they're paying tax."],
]

const SPOT_ON := ["Spot on!", "Chef's kiss.", "Textbook stuff.", "Nothing to see here. Perfect."]

const COLD_DAB := [
	"COLD DAB! WAIT FOR THE PUDDLE",
	"ROD STUCK! SMOOTH.",
	"THAT'S A COLD ONE!",
	"STUCK THE ROD! CLASSIC.",
]

const BURN := [
	"OOPS, A HOLE!",
	"BURNED THROUGH! VERY AIRY.",
	"THAT'S A VENT NOW",
	"TOO HOT! IT FELL OUT!",
]

const GUST := [
	"GUST INCOMING!",
	"HERE COMES THE DOCTOR!",
	"WIND'S UP! LET GO!",
	"STEVE! THE DOOR!",
]

const PAUSE := [
	"Smoko break. Gazza's timing you.",
	"Have a sausage roll. You've earned it.",
	"Steve is still looking for the grinder key.",
	"The kettle's on.",
]

const TAGLINES := [
	"PREP IT  ·  CLEAN IT  ·  STACK THOSE DIMES",
	"NOW WITH 40% MORE WOBBLE",
	"KEEP STEVE AWAY FROM THE GRINDER",
	"SAFETY GLASSES ON, LEGENDS",
	"NO STEVES WERE HARMED IN THIS GAME",
]


static func pick(list: Array, rng: RandomNumberGenerator) -> String:
	return list[rng.randi() % list.size()]


static func headline(stars: int, rng: RandomNumberGenerator) -> String:
	return pick(HEADLINES[clampi(stars, 0, 3)], rng)


static func verdict(stars: int, rng: RandomNumberGenerator) -> String:
	return pick(VERDICTS[clampi(stars, 0, 3)], rng)


static func spot_on(rng: RandomNumberGenerator) -> String:
	return pick(SPOT_ON, rng)
