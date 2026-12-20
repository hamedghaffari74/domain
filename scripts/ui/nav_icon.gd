extends Control
## Vector icons for the campaign top-bar navigation buttons (map, crown,
## village). Replaces the old text labels with crisp code-drawn emblems.

const UiArt := preload("res://scripts/ui/ui_art.gd")

enum Kind { CAMPAIGN, CROWN, VILLAGE, IRONWALL }

const OUTLINE := Color(0.27, 0.17, 0.09)
const PARCHMENT := Color(0.98, 0.9, 0.68)
const PARCHMENT_DARK := Color(0.86, 0.76, 0.52)
const ROUTE_RED := Color(0.84, 0.26, 0.2)
const ROOF_RED := Color(0.86, 0.34, 0.21)
const WALL_CREAM := Color(0.97, 0.9, 0.72)
const WOOD_DARK := Color(0.42, 0.27, 0.14)
const WINDOW_GOLD := Color(1.0, 0.84, 0.36)

var kind: int = Kind.CAMPAIGN

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func setup(new_kind: int) -> void:
	kind = new_kind
	queue_redraw()

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	if r <= 3.0:
		return
	var c: Vector2 = size * 0.5
	match kind:
		Kind.CROWN:
			_draw_crown(c, r)
		Kind.VILLAGE:
			_draw_village(c, r)
		Kind.IRONWALL:
			_draw_ironwall(c, r)
		_:
			_draw_map(c, r)

func _pts(c: Vector2, r: float, coords: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		out.append(c + Vector2(float(coords[i]), float(coords[i + 1])) * r)
	return out

func _outline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 2:
		return
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	ci.draw_polyline(closed, color, width, true)

func _draw_map(c: Vector2, r: float) -> void:
	var line: float = maxf(1.7, r * 0.115)
	# Folded parchment map (zig-zag top and bottom edges).
	var map_pts := _pts(c, r, [
		-0.80, -0.54, -0.27, -0.68, 0.27, -0.52, 0.80, -0.66,
		0.80, 0.54, 0.27, 0.68, -0.27, 0.52, -0.80, 0.66,
	])
	var shadow := PackedVector2Array()
	for p in map_pts:
		shadow.append(p + Vector2(0, r * 0.09))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.18))
	draw_colored_polygon(map_pts, PARCHMENT)
	# Shaded side panels for a folded look.
	draw_colored_polygon(_pts(c, r, [-0.80, -0.54, -0.27, -0.68, -0.27, 0.52, -0.80, 0.66]), Color(0.75, 0.62, 0.38, 0.35))
	draw_colored_polygon(_pts(c, r, [0.27, -0.52, 0.80, -0.66, 0.80, 0.54, 0.27, 0.68]), PARCHMENT_DARK)
	# Fold creases.
	var crease := Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.5)
	draw_line(c + Vector2(-0.27 * r, -0.68 * r), c + Vector2(-0.27 * r, 0.52 * r), crease, maxf(1.1, line * 0.65), true)
	draw_line(c + Vector2(0.27 * r, -0.52 * r), c + Vector2(0.27 * r, 0.68 * r), crease, maxf(1.1, line * 0.65), true)
	_outline(self, map_pts, OUTLINE, line)
	# Dotted adventure route + red X destination.
	draw_polyline(_pts(c, r, [-0.56, 0.34, -0.34, 0.14, -0.08, 0.16, 0.12, -0.08, 0.26, -0.28]), ROUTE_RED, maxf(2.0, r * 0.12), true)
	draw_circle(c + Vector2(-0.56 * r, 0.34 * r), r * 0.075, OUTLINE)
	draw_circle(c + Vector2(-0.56 * r, 0.34 * r), r * 0.045, WINDOW_GOLD)
	var xc: Vector2 = c + Vector2(0.43, -0.34) * r
	var xl: float = r * 0.13
	draw_line(xc + Vector2(-xl, -xl), xc + Vector2(xl, xl), OUTLINE, maxf(2.6, r * 0.19), true)
	draw_line(xc + Vector2(-xl, xl), xc + Vector2(xl, -xl), OUTLINE, maxf(2.6, r * 0.19), true)
	draw_line(xc + Vector2(-xl, -xl), xc + Vector2(xl, xl), ROUTE_RED, maxf(1.4, r * 0.10), true)
	draw_line(xc + Vector2(-xl, xl), xc + Vector2(xl, -xl), ROUTE_RED, maxf(1.4, r * 0.10), true)

func _draw_crown(c: Vector2, r: float) -> void:
	# Gold royal crown; UiArt draws the matching crown style used elsewhere.
	var shadow := PackedVector2Array()
	for i in 18:
		var a: float = TAU * float(i) / 18.0
		shadow.append(c + Vector2(cos(a) * r * 0.70, r * 0.66 + sin(a) * r * 0.12))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.18))
	UiArt.draw_crown(self, c + Vector2(0.0, r * 0.06), r * 0.86, Color(1.0, 0.82, 0.22), true)
	# Little sparkle accents.
	for s in [[-0.68, -0.55, 0.13], [0.70, -0.64, 0.10]]:
		var sp: Vector2 = c + Vector2(float(s[0]), float(s[1])) * r
		var sr: float = r * float(s[2])
		draw_colored_polygon(UiArt.star_points(sp, sr, sr * 0.42, 4, -PI * 0.5), Color(1.0, 0.95, 0.68))
		draw_circle(sp, sr * 0.25, Color(1, 1, 0.9))

func _draw_ironwall(c: Vector2, r: float) -> void:
	# Bronze shield with a dark portcullis gate (Ironwall Siege tab).
	var shadow := PackedVector2Array()
	for i in 18:
		var a: float = TAU * float(i) / 18.0
		shadow.append(c + Vector2(cos(a) * r * 0.72, r * 0.68 + sin(a) * r * 0.12))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.18))
	UiArt.draw_ironwall_shield(self, c + Vector2(0.0, r * 0.02), r * 0.88, Color(0.9, 0.68, 0.34), true)
	# Two small rivets/sparkle accents on the corners.
	var spark := c + Vector2(r * 0.66, -r * 0.62)
	draw_colored_polygon(UiArt.star_points(spark, r * 0.12, r * 0.045, 4, -PI * 0.5), Color(1.0, 0.93, 0.68))

func _draw_village(c: Vector2, r: float) -> void:
	var line: float = maxf(1.7, r * 0.115)
	# Soft ground shadow.
	var shadow := PackedVector2Array()
	for i in 20:
		var a: float = TAU * float(i) / 20.0
		shadow.append(c + Vector2(cos(a) * r * 0.82, r * 0.62 + sin(a) * r * 0.14))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.17))
	# Back house (right).
	var bh_wall := _pts(c, r, [0.16, 0.28, 0.64, 0.28, 0.64, 0.58, 0.16, 0.58])
	draw_colored_polygon(bh_wall, Color(0.93, 0.85, 0.66))
	_outline(self, bh_wall, OUTLINE, line * 0.85)
	var bh_roof := _pts(c, r, [0.06, 0.31, 0.40, -0.10, 0.74, 0.31])
	draw_colored_polygon(bh_roof, Color(0.78, 0.31, 0.19))
	_outline(self, bh_roof, OUTLINE, line * 0.85)
	draw_rect(Rect2(c + Vector2(0.34, 0.40) * r, Vector2(0.10, 0.18) * r), WOOD_DARK)
	# Chimney on back house.
	draw_rect(Rect2(c + Vector2(0.50, -0.06) * r, Vector2(0.09, 0.20) * r), WOOD_DARK)
	# Front house (left).
	var fh_wall := _pts(c, r, [-0.62, 0.16, 0.04, 0.16, 0.04, 0.58, -0.62, 0.58])
	draw_colored_polygon(fh_wall, WALL_CREAM)
	_outline(self, fh_wall, OUTLINE, line)
	var fh_roof := _pts(c, r, [-0.74, 0.20, -0.29, -0.42, 0.16, 0.20])
	draw_colored_polygon(fh_roof, ROOF_RED)
	_outline(self, fh_roof, OUTLINE, line)
	# Door and glowing window on front house.
	draw_rect(Rect2(c + Vector2(-0.42, 0.34) * r, Vector2(0.16, 0.24) * r), OUTLINE)
	draw_rect(Rect2(c + Vector2(-0.40, 0.36) * r, Vector2(0.12, 0.22) * r), WOOD_DARK)
	draw_rect(Rect2(c + Vector2(-0.16, 0.30) * r, Vector2(0.14, 0.15) * r), OUTLINE)
	draw_rect(Rect2(c + Vector2(-0.14, 0.32) * r, Vector2(0.10, 0.11) * r), WINDOW_GOLD)
	# Tiny path/stone at the doorstep.
	draw_circle(c + Vector2(-0.34, 0.62) * r, r * 0.055, Color(0.72, 0.67, 0.56))
