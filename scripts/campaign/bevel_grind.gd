class_name BevelGrind
extends RefCounted
## One plate's edge seen end-on (looking along the joint), for grinding the bevel.
## x = distance from the plate edge, away from the gap (mm); y = height above the bench (mm).
## The plate is solid from y = 0 up to `h[i]` in each thin column.
##
## The angle grinder's disc face is a straight line tilted `angle` degrees from vertical.
## While grinding, the disc rides on the metal and eats into it at CUT_RATE, removing
## everything on the gap side of its face. Change the tilt mid-way and you get facets;
## keep going too long and you grind away the root face (land).

const CELL := 0.05            # mm per column
const SPAN := 14.0            # mm of plate modelled from the edge (> 8 mm * tan(MAX_ANGLE))
const CUT_RATE := 0.9         # mm/s the disc face advances into the metal (square to the face)
const MIN_ANGLE := 12.0
const MAX_ANGLE := 55.0

var thickness: float
var n: int
var h := PackedFloat32Array()
var ground_time := 0.0

var _face_d := -INF           # where the disc face last sat (see face_x)
var _last_angle := 0.0


func _init(p_thickness: float) -> void:
	thickness = p_thickness
	n = int(round(SPAN / CELL)) + 1
	h.resize(n)
	h.fill(thickness)


func x_of(i: int) -> float:
	return (i + 0.5) * CELL


## x of the disc face at height y, for a face at offset d and tilt angle.
static func face_x(d: float, y: float, angle: float) -> float:
	return d + y * tan(deg_to_rad(angle))


## Where a disc at this tilt would first touch the metal.
func contact_d(angle: float) -> float:
	var t := tan(deg_to_rad(angle))
	var d := INF
	for i in n:
		d = minf(d, x_of(i) - h[i] * t)
	return d


## Height at which a disc at this tilt first touches the metal (the top corner of an
## untouched edge, working down to the root as the bevel deepens).
func contact_y(angle: float) -> float:
	var t := tan(deg_to_rad(angle))
	var d := INF
	var y := thickness
	for i in n:
		var di := x_of(i) - h[i] * t
		if di < d:
			d = di
			y = h[i]
	return y


## Grind for dt seconds with the disc tilted `angle` degrees from vertical.
## Returns how much metal came off (mm², for sparks and sound).
func grind(angle: float, dt: float) -> float:
	angle = clampf(angle, MIN_ANGLE, MAX_ANGLE)
	var t := tan(deg_to_rad(angle))
	var d := contact_d(angle) + CUT_RATE * dt / cos(deg_to_rad(angle))
	var removed := 0.0
	for i in n:
		var limit := maxf(0.0, (x_of(i) - d) / t)
		if h[i] > limit:
			removed += (h[i] - limit) * CELL
			h[i] = limit
	if removed > 0.0:
		ground_time += dt
	_face_d = d
	_last_angle = angle
	return removed


func is_ground() -> bool:
	return h[0] < thickness - 0.05


## Height of the root face left at the edge.
func land() -> float:
	return h[0]


## Width of the bevel on the top surface (how far from the edge the top is untouched).
func bevel_width() -> float:
	for i in n:
		if h[i] >= thickness - 0.02:
			return x_of(i)
	return SPAN


## Fits a straight line to the bevel face. Returns {angle, rms, ok}: the face angle from
## vertical in degrees, and how far (mm) the face strays from flat (facets, rounding).
func face_fit() -> Dictionary:
	var lo := land() + 0.15
	var hi := thickness - 0.15
	var sy := 0.0
	var sx := 0.0
	var syy := 0.0
	var sxy := 0.0
	var k := 0
	for i in n:
		var y := h[i]
		if y > lo and y < hi:
			var x := x_of(i)
			sx += x
			sy += y
			syy += y * y
			sxy += x * y
			k += 1
	if k < 4:
		return {"angle": 0.0, "rms": 0.0, "ok": false}
	# x = a + b*y, so the face's tilt from vertical is atan(b).
	var den := k * syy - sy * sy
	if absf(den) < 1e-9:
		return {"angle": 0.0, "rms": 0.0, "ok": false}
	var b := (k * sxy - sx * sy) / den
	var a := (sx - b * sy) / k
	var err := 0.0
	for i in n:
		var y := h[i]
		if y > lo and y < hi:
			var r := x_of(i) - (a + b * y)
			err += r * r
	return {"angle": rad_to_deg(atan(b)), "rms": sqrt(err / k) * cos(atan(b)), "ok": true}
