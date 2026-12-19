extends Control
## Pretty vector market-stall icon used instead of the word "Shop" (shop
## panel header and campaign top-bar shop button). Drawn in code so it scales
## crisply at every UI size and matches the rest of the flat medieval UI.

const UiArt := preload("res://scripts/ui/ui_art.gd")

const OUTLINE := Color(0.27, 0.17, 0.09)
const WOOD := Color(0.73, 0.46, 0.23)
const WOOD_LIGHT := Color(0.85, 0.59, 0.33)
const WOOD_DARK := Color(0.38, 0.24, 0.13)
const AWNING_ORANGE := Color(0.88, 0.42, 0.2)
const AWNING_CREAM := Color(0.97, 0.89, 0.69)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	if r <= 3.0:
		return
	var c: Vector2 = size * 0.5
	var line: float = maxf(1.6, r * 0.105)

	# Soft ground shadow oval.
	var shadow := PackedVector2Array()
	for i in 20:
		var a: float = TAU * float(i) / 20.0
		shadow.append(c + Vector2(cos(a) * r * 0.66, r * 0.74 + sin(a) * r * 0.12))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.17))

	# Stall posts behind the counter.
	for sx: float in [-1.0, 1.0]:
		draw_rect(Rect2(c.x + sx * 0.55 * r - 0.055 * r, c.y - 0.26 * r, 0.11 * r, 0.52 * r), OUTLINE)
		draw_rect(Rect2(c.x + sx * 0.55 * r - 0.025 * r, c.y - 0.26 * r, 0.05 * r, 0.52 * r), WOOD_DARK)

	# Counter feet.
	for sx: float in [-1.0, 1.0]:
		draw_rect(Rect2(c.x + sx * 0.48 * r - 0.055 * r, c.y + 0.56 * r, 0.11 * r, 0.16 * r), OUTLINE)
		draw_rect(Rect2(c.x + sx * 0.48 * r - 0.028 * r, c.y + 0.56 * r, 0.056 * r, 0.16 * r), WOOD_DARK)

	# Wooden counter body.
	var counter := Rect2(c.x - 0.68 * r, c.y + 0.18 * r, 1.36 * r, 0.44 * r)
	draw_rect(counter, OUTLINE)
	draw_rect(Rect2(counter.position + Vector2(line, line), counter.size - Vector2(line * 2.0, line * 2.0)), WOOD)
	draw_rect(Rect2(c.x - 0.61 * r, c.y + 0.24 * r, 1.22 * r, 0.055 * r), WOOD_LIGHT)
	var seam_col := Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.45)
	for sx: float in [-0.30, 0.30]:
		draw_line(
			c + Vector2(sx * r, 0.30 * r),
			c + Vector2(sx * r, 0.55 * r),
			seam_col,
			maxf(1.0, r * 0.05),
			true
		)

	# Gold coin emblem on the counter front (makes the icon read as "shop").
	UiArt.draw_coin(self, c + Vector2(0.0, r * 0.43), r * 0.205)

	# Striped scalloped awning.
	var top_y: float = c.y - 0.64 * r
	var bot_y: float = c.y - 0.10 * r
	var top_half: float = 0.60 * r
	var bot_half: float = 0.86 * r
	var stripes: int = 4
	for i in stripes:
		var t0: float = float(i) / float(stripes)
		var t1: float = float(i + 1) / float(stripes)
		var col: Color = AWNING_ORANGE if i % 2 == 0 else AWNING_CREAM
		var xt0: float = c.x + lerpf(-top_half, top_half, t0)
		var xt1: float = c.x + lerpf(-top_half, top_half, t1)
		var xb0: float = c.x + lerpf(-bot_half, bot_half, t0)
		var xb1: float = c.x + lerpf(-bot_half, bot_half, t1)
		var mid_x: float = (xb0 + xb1) * 0.5
		var scallop_r: float = (xb1 - xb0) * 0.5
		draw_circle(Vector2(mid_x, bot_y), scallop_r, col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(xt0, top_y),
			Vector2(xt1, top_y),
			Vector2(xb1, bot_y),
			Vector2(xb0, bot_y),
		]), col)
	# Awning outline: top, slanted sides, stripe dividers and scalloped hem.
	draw_line(Vector2(c.x - top_half, top_y), Vector2(c.x + top_half, top_y), OUTLINE, line, true)
	draw_line(Vector2(c.x - top_half, top_y), Vector2(c.x - bot_half, bot_y), OUTLINE, line, true)
	draw_line(Vector2(c.x + top_half, top_y), Vector2(c.x + bot_half, bot_y), OUTLINE, line, true)
	for i in range(1, stripes):
		var t: float = float(i) / float(stripes)
		var xt: float = c.x + lerpf(-top_half, top_half, t)
		var xb: float = c.x + lerpf(-bot_half, bot_half, t)
		draw_line(Vector2(xt, top_y), Vector2(xb, bot_y), seam_col, maxf(1.0, line * 0.65), true)
	for i in stripes:
		var t0: float = float(i) / float(stripes)
		var t1: float = float(i + 1) / float(stripes)
		var xb0: float = c.x + lerpf(-bot_half, bot_half, t0)
		var xb1: float = c.x + lerpf(-bot_half, bot_half, t1)
		var center := Vector2((xb0 + xb1) * 0.5, bot_y)
		var rad: float = (xb1 - xb0) * 0.5
		draw_arc(center, rad, 0.0, PI, 10, OUTLINE, maxf(1.2, line * 0.7), true)

	# Small golden sparkle at the top-right corner.
	var star_c: Vector2 = c + Vector2(r * 0.78, -r * 0.66)
	var star_pts: PackedVector2Array = UiArt.star_points(star_c, r * 0.18, r * 0.075, 4, -PI * 0.5)
	draw_colored_polygon(star_pts, Color(1.0, 0.86, 0.36))
	star_pts.append(star_pts[0])
	draw_polyline(star_pts, OUTLINE, maxf(1.2, r * 0.055), true)
