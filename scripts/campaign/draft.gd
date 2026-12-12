class_name Draft
extends RefCounted
## Gusts through the roller door. Calm spells, then a gust builds over about a second (the
## warning), blows for a couple of seconds and dies away. `offset()` is how far it pushes the
## shielding gas, in mm.

enum Phase { CALM, RISING, GUST, FALLING }

const RISE_TIME := 1.1
const FALL_TIME := 0.8

var strength := 0.0          # mm of push at the height of a gust
var dir := Vector2(0.35, 1.0).normalized()
var phase := Phase.CALM
var level := 0.0             # 0 calm .. 1 full gust
var gusts := 0               # gusts so far
var _left := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(p_strength: float, rng_seed: int) -> void:
	strength = p_strength
	_rng.seed = rng_seed
	_left = _rng.randf_range(4.0, 6.0)   # a calm start so the player can get going


func update(dt: float) -> void:
	if strength <= 0.0:
		return
	_t += dt
	_left -= dt
	match phase:
		Phase.CALM:
			level = 0.0
			if _left <= 0.0:
				phase = Phase.RISING
				_left = RISE_TIME
				gusts += 1
		Phase.RISING:
			level = 1.0 - _left / RISE_TIME
			if _left <= 0.0:
				phase = Phase.GUST
				_left = _rng.randf_range(1.5, 2.6)
		Phase.GUST:
			level = 1.0
			if _left <= 0.0:
				phase = Phase.FALLING
				_left = FALL_TIME
		Phase.FALLING:
			level = _left / FALL_TIME
			if _left <= 0.0:
				phase = Phase.CALM
				_left = _rng.randf_range(3.5, 6.5)
	level = clampf(level, 0.0, 1.0)


func offset() -> Vector2:
	if strength <= 0.0:
		return Vector2.ZERO
	var flutter := 0.15 * sin(_t * 7.0) + 0.1 * sin(_t * 12.3)
	return dir * strength * clampf(level * (1.0 + flutter), 0.0, 1.2)


func blowing() -> bool:
	return phase != Phase.CALM
