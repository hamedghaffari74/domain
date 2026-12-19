extends Control
## Code-drawn preview of one shop cosmetic: a circle for a solid color, a
## split circle for a two-tone color, a textured square for a pattern and a
## small tower silhouette for a tower model (drawn with the colors passed to
## set_look, normally the equipped ones).

const Cosmetics := preload("res://scripts/campaign/cosmetics.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

const OUTLINE := Color(0.25, 0.16, 0.08)
const STONE := Color(0.56, 0.54, 0.5)
const DARK := Color(0.22, 0.18, 0.15)
const WHITE := Color(0.95, 0.93, 0.88)
const LAMP := Color(1.0, 0.92, 0.55)

var item: Dictionary = {}
var primary: Color = TeamColors.PLAYER
var secondary: Color = TeamColors.PLAYER
var two_tone: bool = false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(new_item: Dictionary) -> void:
	item = new_item
	queue_redraw()

func set_look(new_primary: Color, new_secondary: Color, is_two_tone: bool) -> void:
	primary = new_primary
	secondary = new_secondary
	two_tone = is_two_tone
	queue_redraw()

func _draw() -> void:
	if item.is_empty():
		return
	var r: float = minf(size.x, size.y) * 0.5 - 3.0
	if r <= 2.0:
		return
	var c: Vector2 = size * 0.5
	var type: String = String(item.get("type", ""))
	if type == Cosmetics.TYPE_TOWER:
		_draw_tower(String(item["id"]), c, r)
		return
	if type == Cosmetics.TYPE_PATTERN:
		var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		var second: Color = TeamColors.pattern_second(primary, secondary, two_tone)
		var tex: Texture2D = TeamColors.pattern_texture(String(item["id"]), primary, second)
		if tex == null:
			draw_rect(rect, primary)
		else:
			draw_texture_rect(tex, rect, true)
		draw_rect(rect, OUTLINE, false, 3.0)
		return
	var p: Color = item.get("primary", primary)
	draw_circle(c, r, p)
	if type == Cosmetics.TYPE_TWO_TONE:
		var s: Color = item.get("secondary", p)
		var pts := PackedVector2Array()
		for i in 25:
			var a: float = -PI * 0.5 + PI * float(i) / 24.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, s)
	draw_arc(c, r, 0.0, TAU, 48, OUTLINE, 3.0, true)

# --- Tower silhouettes ---------------------------------------------------------
# Coordinates: x in [-1, 1] (times r) from the center, y in [0, 1] from the
# bottom of the swatch (times 2r). Mirrors the 3D models in tower_skins.gd.

func _draw_tower(id: String, c: Vector2, r: float) -> void:
	var main: Color = primary
	var second: Color = secondary if two_tone else primary
	var acc: Color = second.darkened(0.25)
	var glow: Color = second.lightened(0.35)
	_rect(c, r, -0.9, 0.0, 0.9, 0.04, STONE)
	match id:
		"keep":
			_rect(c, r, -0.55, 0.04, 0.55, 0.55, main)
			_rect(c, r, -0.5, 0.55, -0.36, 0.62, acc)
			_rect(c, r, 0.36, 0.55, 0.5, 0.62, acc)
			_rect(c, r, -0.25, 0.55, 0.25, 0.7, main)
			_poly(c, r, [-0.32, 0.7, 0.32, 0.7, 0.0, 0.86], acc)
			for s: float in [-1.0, 1.0]:
				_rect(c, r, s * 0.55, 0.04, s * 0.82, 0.68, main)
				_poly(c, r, [s * 0.5, 0.68, s * 0.87, 0.68, s * 0.685, 0.9], acc)
				_dot(c, r, s * 0.685, 0.92, 0.05, glow)
				_rect(c, r, s * 0.24, 0.2, s * 0.34, 0.46, acc)
			_rect(c, r, -0.13, 0.04, 0.13, 0.26, DARK)
			_rect(c, r, -0.06, 0.34, 0.06, 0.44, glow)
		"wizard":
			_rect(c, r, -0.5, 0.04, 0.5, 0.1, STONE)
			_poly(c, r, [-0.38, 0.1, 0.38, 0.1, 0.26, 0.6, -0.26, 0.6], main)
			_rect(c, r, -0.34, 0.29, 0.34, 0.32, acc)
			_rect(c, r, -0.29, 0.5, 0.29, 0.53, acc)
			_poly(c, r, [-0.3, 0.6, 0.3, 0.6, 0.46, 0.65, -0.46, 0.65], STONE)
			_rect(c, r, -0.22, 0.65, 0.22, 0.72, main)
			_poly(c, r, [-0.4, 0.72, 0.4, 0.72, 0.0, 0.92], acc)
			_dot(c, r, 0.0, 0.95, 0.09, glow)
			_rect(c, r, -0.12, 0.1, 0.12, 0.24, DARK)
			_rect(c, r, -0.06, 0.36, 0.06, 0.46, glow)
			_gem(c, r, -0.72, 0.5, glow)
			_gem(c, r, 0.74, 0.62, glow)
			_gem(c, r, 0.6, 0.3, glow)
		"pagoda":
			_rect(c, r, -0.5, 0.04, 0.5, 0.3, main)
			_poly(c, r, [-0.82, 0.3, 0.82, 0.3, 0.42, 0.38, -0.42, 0.38], acc)
			_rect(c, r, -0.38, 0.38, 0.38, 0.55, main)
			_poly(c, r, [-0.68, 0.55, 0.68, 0.55, 0.32, 0.62, -0.32, 0.62], acc)
			_rect(c, r, -0.27, 0.62, 0.27, 0.75, main)
			_poly(c, r, [-0.56, 0.75, 0.56, 0.75, 0.0, 0.9], acc)
			draw_line(_pt(c, r, 0.0, 0.9), _pt(c, r, 0.0, 1.0), STONE, 2.0)
			_dot(c, r, 0.0, 0.95, 0.06, glow)
			for s: float in [-1.0, 1.0]:
				_dot(c, r, s * 0.72, 0.25, 0.07, LAMP)
				_dot(c, r, s * 0.6, 0.5, 0.06, LAMP)
			_rect(c, r, -0.12, 0.04, 0.12, 0.2, DARK)
			_rect(c, r, -0.18, 0.45, 0.18, 0.47, glow)
		"crystal":
			_poly(c, r, [-0.6, 0.04, 0.6, 0.04, 0.5, 0.16, -0.5, 0.16], STONE)
			_rect(c, r, -0.54, 0.16, 0.54, 0.19, acc)
			for s: float in [-1.0, 1.0]:
				_poly(c, r, [s * 0.5, 0.19, s * 0.28, 0.19, s * 0.62, 0.55], acc)
				_poly(c, r, [s * 0.62, 0.04, s * 0.76, 0.04, s * 0.78, 0.24], glow)
			_poly(c, r, [-0.25, 0.19, 0.25, 0.19, 0.3, 0.34, 0.0, 0.97, -0.3, 0.34], main)
			draw_line(_pt(c, r, 0.0, 0.19), _pt(c, r, 0.0, 0.97), main.lightened(0.4), 1.5, true)
			_gem(c, r, -0.78, 0.72, glow)
			_gem(c, r, 0.8, 0.64, glow)
		"lighthouse":
			_rect(c, r, -0.5, 0.04, 0.5, 0.1, STONE)
			for i in 4:
				var y0: float = 0.1 + 0.13 * float(i)
				var w0: float = 0.42 - 0.04 * float(i)
				_poly(c, r, [-w0, y0, w0, y0, w0 - 0.04, y0 + 0.13, -(w0 - 0.04), y0 + 0.13], main if i % 2 == 0 else WHITE)
			_rect(c, r, -0.4, 0.62, 0.4, 0.66, DARK)
			for s: float in [-1.0, 1.0]:
				_poly(c, r, [s * 0.2, 0.7, s * 0.95, 0.63, s * 0.95, 0.81, s * 0.2, 0.74], Color(LAMP, 0.55), false)
			draw_line(_pt(c, r, -0.38, 0.71), _pt(c, r, 0.38, 0.71), DARK, 1.5)
			_rect(c, r, -0.2, 0.66, 0.2, 0.78, LAMP)
			_poly(c, r, [-0.3, 0.78, 0.3, 0.78, 0.0, 0.9], acc)
			_dot(c, r, 0.0, 0.92, 0.05, acc)
			_rect(c, r, -0.1, 0.1, 0.1, 0.23, DARK)
		_:
			# Classic tower (tower.tscn + stone trim, battlements, two-tier roof).
			_rect(c, r, -0.48, 0.04, 0.48, 0.09, STONE)
			_rect(c, r, -0.38, 0.10, 0.38, 0.50, main)
			_rect(c, r, -0.43, 0.10, -0.36, 0.51, STONE)
			_rect(c, r, 0.36, 0.10, 0.43, 0.51, STONE)
			_rect(c, r, -0.47, 0.48, 0.47, 0.54, STONE)
			_rect(c, r, -0.10, 0.10, 0.10, 0.25, DARK)
			_rect(c, r, -0.16, 0.29, -0.08, 0.39, LAMP)
			_rect(c, r, 0.08, 0.29, 0.16, 0.39, LAMP)
			_rect(c, r, -0.065, 0.33, 0.065, 0.43, STONE)
			_rect(c, r, -0.04, 0.35, 0.04, 0.41, acc)
			_poly(c, r, [-0.37, 0.54, 0.37, 0.54, 0.18, 0.70, -0.18, 0.70], acc)
			for i in 5:
				var mx: float = -0.40 + 0.20 * float(i)
				_rect(c, r, mx - 0.065, 0.54, mx + 0.065, 0.61, STONE)
			_poly(c, r, [-0.18, 0.70, 0.18, 0.70, 0.0, 0.84], acc)
			draw_line(_pt(c, r, 0.0, 0.84), _pt(c, r, 0.0, 1.0), DARK, 2.0)
			_dot(c, r, 0.0, 0.86, 0.05, LAMP)
			_poly(c, r, [0.0, 0.99, 0.0, 0.91, 0.30, 0.95], acc)

func _pt(c: Vector2, r: float, x: float, y: float) -> Vector2:
	return Vector2(c.x + x * r, c.y + r - y * 2.0 * r)

func _poly(c: Vector2, r: float, coords: Array, col: Color, outline: bool = true) -> void:
	var pts := PackedVector2Array()
	for i in range(0, coords.size() - 1, 2):
		pts.append(_pt(c, r, float(coords[i]), float(coords[i + 1])))
	draw_colored_polygon(pts, col)
	if outline:
		pts.append(pts[0])
		draw_polyline(pts, OUTLINE, 1.5, true)

func _rect(c: Vector2, r: float, x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	var a: float = minf(x0, x1)
	var b: float = maxf(x0, x1)
	_poly(c, r, [a, y0, b, y0, b, y1, a, y1], col)

func _dot(c: Vector2, r: float, x: float, y: float, radius: float, col: Color) -> void:
	draw_circle(_pt(c, r, x, y), r * radius, col)

## Small diamond gem.
func _gem(c: Vector2, r: float, x: float, y: float, col: Color) -> void:
	_poly(c, r, [x, y - 0.06, x + 0.08, y, x, y + 0.06, x - 0.08, y], col)
