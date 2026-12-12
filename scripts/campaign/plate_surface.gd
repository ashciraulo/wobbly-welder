class_name PlateSurface
extends RefCounted
## One plate's surface: mill scale/rust ("dirt"), oil, acetone wetness and the
## bevel along the joint edge. Coordinates are in millimetres in plate space:
##   x = along the joint (0..length), d = distance from the joint edge (0..width).
## Also owns an Image/ImageTexture so the view can draw it; only touched cells are repainted.

const CELL := 0.25            # mm per cell
const GRIND_RATE := 5.0       # mm/s of bevel growth while the disc covers the bevel boundary
const WIRE_RATE := 4.0        # dirt removed per second at the wheel centre
const RAG_RATE := 3.5         # oil removed per second where wet
const WET_TIME := 5.0         # seconds acetone stays wet

var length: float
var width: float
var cols: int
var rows: int
var flip: bool                # true when the joint edge is at the bottom of the image (top plate)

var bevel_height: float
var bevel_target: float
var clean_zone: float
var wire_mul := 1.0           # paint and heavy rust are slower to wheel off
var _mat: Dictionary
var _coat: Dictionary

var dirt := PackedFloat32Array()
var oil := PackedFloat32Array()
var oil_start := PackedFloat32Array()
var wet_until := PackedFloat32Array()
var bevel_w := PackedFloat32Array()   # per column, mm

var image: Image
var texture: ImageTexture

var _n_scale: Image
var _n_rust: Image
var _n_brush: Image
var _clean_col := PackedColorArray()   # per cell: brushed bare steel
var _dirty_col := PackedColorArray()   # per cell: mill scale / rust
var _dirty := Rect2i()
var _has_dirty := false


func _init(p_length: float, p_width: float, p_flip: bool, level: Dictionary, seed: int) -> void:
	length = p_length
	width = p_width
	flip = p_flip
	cols = int(round(length / CELL))
	rows = int(round(width / CELL))
	bevel_height = LevelDefs.bevel_height(level)
	bevel_target = LevelDefs.bevel_target_width(level)
	clean_zone = level.clean_zone
	_mat = Materials.get_mat(level.get("material", "mild"))
	_coat = Materials.coating(level.get("coating", "mill_scale"))
	wire_mul = float(_coat.wire)
	var n := cols * rows
	dirt.resize(n)
	dirt.fill(1.0)
	oil.resize(n)
	oil.fill(0.0)
	wet_until.resize(n)
	wet_until.fill(-100.0)
	bevel_w.resize(cols)
	bevel_w.fill(0.0)
	_make_noise(seed)
	_bake_colors()
	image = Image.create(cols, rows, false, Image.FORMAT_RGBA8)


func _make_noise(seed: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	_n_scale = noise.get_image(cols, rows)
	noise.seed = seed + 7
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	_n_rust = noise.get_image(cols, rows)
	noise.seed = seed + 13
	noise.frequency = 0.25
	noise.fractal_octaves = 2
	_n_brush = noise.get_image(maxi(1, cols / 16), rows)


## Works out each cell's clean and dirty colours once, so repainting a cell is cheap.
func _bake_colors() -> void:
	var n := cols * rows
	_clean_col.resize(n)
	_dirty_col.resize(n)
	var bw_max := _n_brush.get_width() - 1
	for cy in rows:
		for cx in cols:
			var bx := float(cx) / 16.0
			var bw0 := mini(int(bx), bw_max)
			var bw1 := mini(bw0 + 1, bw_max)
			var brush := lerpf(_n_brush.get_pixel(bw0, cy).r, _n_brush.get_pixel(bw1, cy).r, bx - int(bx))
			var s := _n_scale.get_pixel(cx, cy).r
			var rust := smoothstep(0.55, 0.75, _n_rust.get_pixel(cx, cy).r)
			var scale_col: Color = (_coat.a as Color).lerp(_coat.b, s)
			var i := cy * cols + cx
			_clean_col[i] = (_mat.clean_a as Color).lerp(_mat.clean_b, brush)
			_dirty_col[i] = scale_col.lerp(_coat.accent, rust * float(_coat.accent_amt))


func add_oil_spot(center: Vector2, radius: float) -> void:
	var c0 := _cell_of(center)
	var rc := int(ceil(radius / CELL)) + 1
	for cy in range(maxi(0, c0.y - rc), mini(rows, c0.y + rc + 1)):
		for cx in range(maxi(0, c0.x - rc), mini(cols, c0.x + rc + 1)):
			var p := _cell_center(cx, cy)
			var f := 1.0 - p.distance_to(center) / radius
			if f > 0.0:
				var i := cy * cols + cx
				oil[i] = clampf(oil[i] + smoothstep(0.0, 0.35, f), 0.0, 1.0)
	oil_start = oil.duplicate()


# --- tools ---------------------------------------------------------------

## Grinder disc at plate-space position p. Returns how much grinding happened (for sparks/sound).
func grind(p: Vector2, radius: float, dt: float) -> float:
	var work := 0.0
	var c0 := int(floor((p.x - radius) / CELL))
	var c1 := int(ceil((p.x + radius) / CELL))
	for cx in range(maxi(0, c0), mini(cols, c1 + 1)):
		var x := (cx + 0.5) * CELL
		var dx := x - p.x
		if absf(dx) > radius:
			continue
		var half := sqrt(radius * radius - dx * dx)
		var w := bevel_w[cx]
		# The disc only cuts if it reaches the current bevel boundary (or the edge itself).
		if p.y - half <= w and p.y + half > w:
			var grow := GRIND_RATE * dt
			var new_w := minf(w + grow, minf(p.y + half, width))
			if new_w > w:
				bevel_w[cx] = new_w
				work += new_w - w
				_mark_dirty_rect(Rect2i(cx, 0, 1, int(ceil(new_w / CELL)) + 1))
	# The disc face also knocks scale off whatever it touches.
	_brush(p, radius, 6.0 * dt, true)
	return work


func wire_wheel(p: Vector2, radius: float, dt: float) -> float:
	return _brush(p, radius, WIRE_RATE * wire_mul * dt, false)


func spray(p: Vector2, radius: float, now: float) -> void:
	var c0 := _cell_of(p)
	var rc := int(ceil(radius / CELL))
	for cy in range(maxi(0, c0.y - rc), mini(rows, c0.y + rc + 1)):
		for cx in range(maxi(0, c0.x - rc), mini(cols, c0.x + rc + 1)):
			if _cell_center(cx, cy).distance_to(p) <= radius:
				wet_until[cy * cols + cx] = now + WET_TIME


func wipe(p: Vector2, radius: float, dt: float, now: float) -> float:
	var removed := 0.0
	var c0 := _cell_of(p)
	var rc := int(ceil(radius / CELL))
	for cy in range(maxi(0, c0.y - rc), mini(rows, c0.y + rc + 1)):
		for cx in range(maxi(0, c0.x - rc), mini(cols, c0.x + rc + 1)):
			var i := cy * cols + cx
			if oil[i] <= 0.0 or wet_until[i] < now:
				continue
			if _cell_center(cx, cy).distance_to(p) > radius:
				continue
			var r := minf(oil[i], RAG_RATE * dt)
			oil[i] -= r
			removed += r
			_mark_dirty_cell(cx, cy)
	return removed


func _brush(p: Vector2, radius: float, amount: float, is_grinder: bool) -> float:
	var removed := 0.0
	var c0 := _cell_of(p)
	var rc := int(ceil(radius / CELL))
	var y0 := maxi(0, c0.y - rc)
	var y1 := mini(rows, c0.y + rc + 1)
	var x0 := maxi(0, c0.x - rc)
	var x1 := mini(cols, c0.x + rc + 1)
	var r2 := radius * radius
	var inv_r := 1.0 / radius
	var touched := false
	for cy in range(y0, y1):
		var dy := (cy + 0.5) * CELL - p.y
		var row := cy * cols
		for cx in range(x0, x1):
			var i := row + cx
			var d0 := dirt[i]
			if d0 <= 0.0:
				continue
			var dx := (cx + 0.5) * CELL - p.x
			var dd := dx * dx + dy * dy
			if dd > r2:
				continue
			var f := 1.0 if is_grinder else (1.0 - 0.5 * sqrt(dd) * inv_r)
			var r := minf(d0, amount * f)
			dirt[i] = d0 - r
			removed += r
			touched = true
	if touched:
		_mark_dirty_rect(Rect2i(x0, y0, x1 - x0, y1 - y0))
	return removed


## Sets the bevel ground end-on: `width` along the whole edge with a little natural wander.
## The grinder takes the scale off the bevel along with the metal.
func apply_bevel(width: float, phase := 0.0) -> void:
	for cx in cols:
		var bw := maxf(0.0, width + 0.12 * sin(cx * 0.05 + phase) * minf(width, 1.0)) if width > 0.0 else 0.0
		bevel_w[cx] = bw
		for cy in mini(rows, int(ceil(bw / CELL))):
			dirt[cy * cols + cx] = 0.0
	repaint_all()


# --- queries -------------------------------------------------------------

func bevel_angle_at(x: float) -> float:
	var cx := clampi(int(x / CELL), 0, cols - 1)
	return rad_to_deg(atan(bevel_w[cx] / bevel_height))


func bevel_coverage() -> float:
	var done := 0
	for w in bevel_w:
		if w > bevel_target * 0.5:
			done += 1
	return float(done) / cols


func average_bevel_angle() -> float:
	var total := 0.0
	var n := 0
	for w in bevel_w:
		if w > 0.05:
			total += rad_to_deg(atan(w / bevel_height))
			n += 1
	return total / n if n > 0 else 0.0


## Fraction of the clean zone (beyond the bevel) free of scale.
func zone_cleanliness() -> float:
	var zr := mini(rows, int(ceil(clean_zone / CELL)))
	var total := 0.0
	for cy in zr:
		for cx in cols:
			total += 1.0 - dirt[cy * cols + cx]
	return total / float(zr * cols)


func oil_remaining() -> float:
	var start := 0.0
	var now := 0.0
	for i in oil_start.size():
		start += oil_start[i]
		now += oil[i]
	return now / start if start > 0.0 else 0.0


func is_wet(p: Vector2, now: float) -> bool:
	var c := _cell_of(p)
	if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
		return false
	return wet_until[c.y * cols + c.x] >= now


# --- drawing -------------------------------------------------------------

func repaint_all() -> void:
	for cy in rows:
		for cx in cols:
			_paint(cx, cy)
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)
	_has_dirty = false


func flush() -> void:
	if not _has_dirty:
		return
	var r := _dirty.intersection(Rect2i(0, 0, cols, rows))
	for cy in range(r.position.y, r.end.y):
		for cx in range(r.position.x, r.end.x):
			_paint(cx, cy)
	texture.update(image)
	_has_dirty = false


func _paint(cx: int, cy: int) -> void:
	var i := cy * cols + cx
	var d := (cy + 0.5) * CELL
	var iy := rows - 1 - cy if flip else cy
	var c := _clean_col[i]
	var bw := bevel_w[cx]
	if d < bw:
		# Freshly ground bevel: bright, shaded by slope, with swirl marks.
		var t := d / maxf(bw, 0.001)
		var swirl := 0.04 * sin(cx * 0.9 + cy * 2.3)
		c = Color(0.95, 0.96, 0.98).darkened(0.32 * (1.0 - t) - swirl)
		if bw - d < CELL * 1.5:
			c = c.darkened(0.25)
	elif dirt[i] > 0.0:
		c = c.lerp(_dirty_col[i], dirt[i])
	var o := oil[i]
	if o > 0.0:
		# Oily film: amber-brown with a faint rainbow sheen.
		var sheen := 0.5 + 0.5 * sin(cx * 0.45 + cy * 0.6 + o * 6.0)
		var oil_col := Color(0.32, 0.22, 0.08).lerp(Color(0.30, 0.22, 0.42), sheen * 0.6)
		c = c.lerp(oil_col, 0.6 * o)
		if sheen > 0.85:
			c = c.lightened(0.12 * o)
	image.set_pixel(cx, iy, c)


func _mark_dirty_cell(cx: int, cy: int) -> void:
	_mark_dirty_rect(Rect2i(cx, cy, 1, 1))


func _mark_dirty_rect(r: Rect2i) -> void:
	if _has_dirty:
		_dirty = _dirty.merge(r)
	else:
		_dirty = r
		_has_dirty = true


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


func _cell_center(cx: int, cy: int) -> Vector2:
	return Vector2((cx + 0.5) * CELL, (cy + 0.5) * CELL)
