class_name DrawUtil
extends RefCounted
## Cheap drawing helpers. Strips are sent as one pre-indexed triangle list (no
## polygon triangulation), and glows are one textured quad instead of stacks of
## translucent circles.

static var _glow: ImageTexture


## Soft round glow: white in the middle fading to transparent at the edge.
static func glow_texture() -> ImageTexture:
	if _glow == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a))
		_glow = ImageTexture.create_from_image(img)
	return _glow


static func glow(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	ci.draw_texture_rect(glow_texture(), Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


static func glow_ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color) -> void:
	ci.draw_texture_rect(glow_texture(), Rect2(center - radii, radii * 2.0), false, color)


## A strip between two lines that share x positions: line A at (xs[i], ya[i]) and line B
## at (xs[i], yb[i]). Colours are per vertex (ca for line A, cb for line B).
static func strip(ci: CanvasItem, xs: PackedFloat32Array, ya: PackedFloat32Array, yb: PackedFloat32Array, ca: PackedColorArray, cb: PackedColorArray) -> void:
	var n := xs.size()
	if n < 2:
		return
	var pts := PackedVector2Array()
	pts.resize(n * 2)
	var cols := PackedColorArray()
	cols.resize(n * 2)
	var idx := PackedInt32Array()
	idx.resize((n - 1) * 6)
	for i in n:
		pts[i * 2] = Vector2(xs[i], ya[i])
		pts[i * 2 + 1] = Vector2(xs[i], yb[i])
		cols[i * 2] = ca[i]
		cols[i * 2 + 1] = cb[i]
	for i in n - 1:
		var a := i * 2
		var k := i * 6
		idx[k] = a
		idx[k + 1] = a + 1
		idx[k + 2] = a + 2
		idx[k + 3] = a + 1
		idx[k + 4] = a + 3
		idx[k + 5] = a + 2
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)


## Same as strip() in one colour.
static func strip_flat(ci: CanvasItem, xs: PackedFloat32Array, ya: PackedFloat32Array, yb: PackedFloat32Array, col: Color) -> void:
	strip_two(ci, xs, ya, yb, col, col)


## Same as strip() with one colour per line.
static func strip_two(ci: CanvasItem, xs: PackedFloat32Array, ya: PackedFloat32Array, yb: PackedFloat32Array, col_a: Color, col_b: Color) -> void:
	var ca := PackedColorArray()
	ca.resize(xs.size())
	ca.fill(col_a)
	var cb := PackedColorArray()
	cb.resize(xs.size())
	cb.fill(col_b)
	strip(ci, xs, ya, yb, ca, cb)


## Offsets every value in ys by d.
static func shifted(ys: PackedFloat32Array, d: float) -> PackedFloat32Array:
	var out := ys.duplicate()
	for i in out.size():
		out[i] += d
	return out
