extends Control
## Code-drawn preview of one shop cosmetic: a circle for a solid color, a
## split circle for a two-tone color, a textured square for a pattern, a
## small tower silhouette for a tower model and a chibi soldier silhouette
## for a troop skin (drawn with the colors passed to set_look).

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
	if type == Cosmetics.TYPE_UNIT:
		_draw_unit(String(item["id"]), c, r)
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

# --- Troop silhouettes ---------------------------------------------------------
# Coordinates use the same normalized space as the tower icons (x in [-1, 1],
# y in [0, 1] bottom-to-top). These mirror scripts/soldiers/soldier_skins.gd.

func _draw_unit(id: String, c: Vector2, r: float) -> void:
	var main: Color = primary
	var second: Color = secondary if two_tone else primary
	var acc: Color = second.darkened(0.3)
	var light: Color = second.lightened(0.28)
	var glow: Color = second.lightened(0.5)
	var steel := Color(0.72, 0.75, 0.8)
	var steel_dark := Color(0.42, 0.45, 0.5)
	var skin := Color(0.9, 0.69, 0.52)
	var leather := Color(0.45, 0.3, 0.18)
	var dark := Color(0.27, 0.18, 0.12)
	var gold := Color(0.95, 0.77, 0.32)
	var white := Color(0.94, 0.92, 0.84)
	match id:
		"mace_guard":
			# Stocky armored guard, big round shield and spiked mace.
			_rect(c, r, -0.15, 0.05, -0.03, 0.26, dark)
			_rect(c, r, 0.03, 0.05, 0.15, 0.26, dark)
			_rect(c, r, -0.27, 0.24, 0.27, 0.56, main)
			_rect(c, r, -0.24, 0.29, 0.24, 0.34, dark)
			_rect(c, r, -0.17, 0.40, 0.17, 0.56, steel)
			_rect(c, r, -0.04, 0.45, 0.04, 0.53, gold)
			for s: float in [-1.0, 1.0]:
				_dot(c, r, s * 0.27, 0.56, 0.095, steel_dark)
				_rect(c, r, s * 0.27 - 0.05, 0.34, s * 0.27 + 0.05, 0.55, acc)
			_dot(c, r, 0.0, 0.68, 0.135, skin)
			_dot(c, r, 0.0, 0.735, 0.15, steel)
			_rect(c, r, -0.17, 0.71, 0.17, 0.755, steel_dark)
			_rect(c, r, -0.035, 0.80, 0.035, 0.91, light)
			# Round shield (left)
			_dot(c, r, -0.36, 0.44, 0.235, steel_dark)
			_dot(c, r, -0.36, 0.44, 0.195, main)
			draw_line(_pt(c, r, -0.36, 0.27), _pt(c, r, -0.36, 0.61), gold, 3.0, true)
			draw_line(_pt(c, r, -0.53, 0.44), _pt(c, r, -0.19, 0.44), gold, 3.0, true)
			_dot(c, r, -0.36, 0.44, 0.055, steel)
			# Morningstar mace (right)
			draw_line(_pt(c, r, 0.41, 0.18), _pt(c, r, 0.41, 0.80), leather, 4.0, true)
			var mace_star := PackedVector2Array()
			for i in 16:
				var mace_a: float = TAU * float(i) / 16.0
				var mace_rad: float = 0.20 if i % 2 == 0 else 0.12
				mace_star.append(_pt(c, r, 0.41 + cos(mace_a) * mace_rad, 0.84 + sin(mace_a) * mace_rad))
			draw_colored_polygon(mace_star, steel)
			mace_star.append(mace_star[0])
			draw_polyline(mace_star, OUTLINE, 1.5, true)
			_dot(c, r, 0.41, 0.84, 0.06, gold)
		"ranger":
			# Hooded archer with cloak, quiver and a bow + arrow.
			_poly(c, r, [-0.27, 0.24, 0.27, 0.24, 0.20, 0.60, -0.20, 0.60], acc)
			_rect(c, r, -0.13, 0.05, -0.02, 0.25, dark)
			_rect(c, r, 0.02, 0.05, 0.13, 0.25, dark)
			_rect(c, r, -0.21, 0.24, 0.21, 0.55, main)
			_rect(c, r, -0.22, 0.30, 0.22, 0.345, leather)
			for s: float in [-1.0, 1.0]:
				_rect(c, r, s * 0.23 - 0.045, 0.32, s * 0.23 + 0.045, 0.54, acc)
			# Quiver + arrows over the back-right shoulder.
			_rect(c, r, 0.17, 0.45, 0.29, 0.68, leather)
			for q: float in [-0.055, 0.0, 0.055]:
				draw_line(_pt(c, r, 0.23 + q, 0.68), _pt(c, r, 0.23 + q * 1.6, 0.88), white, 2.0, true)
				_dot(c, r, 0.23 + q * 1.6, 0.90, 0.045, light)
			_dot(c, r, 0.0, 0.67, 0.13, skin)
			_dot(c, r, 0.0, 0.72, 0.145, main)
			_poly(c, r, [-0.10, 0.78, 0.10, 0.78, 0.0, 0.95], main)
			draw_line(_pt(c, r, -0.14, 0.66), _pt(c, r, 0.14, 0.66), acc, 2.0, true)
			# Recurve bow (left) + horizontal arrow.
			var bow_pts := PackedVector2Array()
			for i in 9:
				var t: float = float(i) / 8.0
				var by: float = lerpf(0.20, 0.82, t)
				var bx: float = -0.43 - 0.13 * sin(t * PI)
				bow_pts.append(_pt(c, r, bx, by))
			draw_polyline(bow_pts, leather, 3.5, true)
			draw_line(_pt(c, r, -0.43, 0.20), _pt(c, r, -0.43, 0.82), white, 1.3, true)
			draw_line(_pt(c, r, -0.53, 0.52), _pt(c, r, 0.58, 0.52), white, 2.4, true)
			_poly(c, r, [0.54, 0.44, 0.70, 0.52, 0.54, 0.60], gold)
			_poly(c, r, [-0.53, 0.47, -0.62, 0.52, -0.53, 0.57], light)
		"knight":
			# Full plate knight, great helm, big kite shield and broadsword.
			_poly(c, r, [-0.27, 0.24, 0.27, 0.24, 0.22, 0.62, -0.22, 0.62], main)
			_rect(c, r, -0.14, 0.04, -0.02, 0.25, steel_dark)
			_rect(c, r, 0.02, 0.04, 0.14, 0.25, steel_dark)
			_rect(c, r, -0.21, 0.25, 0.21, 0.55, main)
			_rect(c, r, -0.15, 0.40, 0.15, 0.55, steel)
			_rect(c, r, -0.035, 0.44, 0.035, 0.52, gold)
			_rect(c, r, -0.23, 0.30, 0.23, 0.34, leather)
			for s: float in [-1.0, 1.0]:
				_dot(c, r, s * 0.25, 0.56, 0.095, steel)
				_rect(c, r, s * 0.25 - 0.045, 0.32, s * 0.25 + 0.045, 0.54, acc)
			# Great helm + gold band + visor slit + tall plume.
			_rect(c, r, -0.15, 0.62, 0.15, 0.84, steel)
			_poly(c, r, [-0.15, 0.84, 0.15, 0.84, 0.0, 0.94], steel)
			_rect(c, r, -0.17, 0.64, 0.17, 0.68, gold)
			_rect(c, r, -0.12, 0.74, 0.12, 0.775, steel_dark)
			_rect(c, r, -0.03, 0.68, 0.03, 0.84, gold)
			_rect(c, r, -0.04, 0.88, 0.04, 1.00, light)
			# Kite shield (left) with gold cross.
			_poly(c, r, [-0.52, 0.70, -0.22, 0.70, -0.22, 0.34, -0.37, 0.18, -0.52, 0.34], steel_dark)
			_poly(c, r, [-0.49, 0.67, -0.25, 0.67, -0.25, 0.36, -0.37, 0.23, -0.49, 0.36], main)
			draw_line(_pt(c, r, -0.37, 0.25), _pt(c, r, -0.37, 0.67), gold, 3.0, true)
			draw_line(_pt(c, r, -0.49, 0.57), _pt(c, r, -0.25, 0.57), gold, 3.0, true)
			_dot(c, r, -0.37, 0.57, 0.055, gold)
			# Broadsword (right).
			_poly(c, r, [0.34, 0.50, 0.42, 0.50, 0.42, 0.94, 0.38, 1.02, 0.34, 0.94], steel)
			_rect(c, r, 0.26, 0.48, 0.50, 0.54, gold)
			_rect(c, r, 0.35, 0.31, 0.41, 0.49, leather)
			_dot(c, r, 0.38, 0.30, 0.05, gold)
		"mage":
			# Robed battle mage: pointed hat, glowing orb staff, spellbook.
			_poly(c, r, [-0.32, 0.06, 0.32, 0.06, 0.21, 0.54, -0.21, 0.54], main)
			_poly(c, r, [-0.12, 0.06, 0.12, 0.06, 0.19, 0.26, -0.19, 0.26], acc)
			_rect(c, r, -0.21, 0.39, 0.21, 0.43, gold)
			_poly(c, r, [-0.21, 0.43, 0.21, 0.43, 0.15, 0.62, -0.15, 0.62], main)
			for s: float in [-1.0, 1.0]:
				_rect(c, r, s * 0.21 - 0.045, 0.42, s * 0.21 + 0.045, 0.58, acc)
			_dot(c, r, 0.0, 0.69, 0.125, skin)
			# Wide-brimmed pointed hat with gold band + star.
			_rect(c, r, -0.27, 0.75, 0.27, 0.795, main)
			_poly(c, r, [-0.20, 0.79, 0.20, 0.79, 0.0, 1.04], main)
			_rect(c, r, -0.205, 0.79, 0.205, 0.83, gold)
			_poly(c, r, [-0.04, 0.87, 0.04, 0.87, 0.0, 0.95], gold)
			_poly(c, r, [0.0, 0.83, 0.04, 0.87, 0.0, 0.91, -0.04, 0.87], gold)
			# Open spellbook (left).
			_poly(c, r, [-0.50, 0.44, -0.30, 0.40, -0.26, 0.54, -0.46, 0.58], acc)
			_poly(c, r, [-0.47, 0.44, -0.31, 0.41, -0.28, 0.51, -0.44, 0.54], white)
			# Staff with glowing orb (right).
			draw_line(_pt(c, r, 0.37, 0.10), _pt(c, r, 0.37, 0.78), leather, 4.0, true)
			_rect(c, r, 0.31, 0.76, 0.43, 0.82, gold)
			_dot(c, r, 0.37, 0.89, 0.115, glow)
			_dot(c, r, 0.37, 0.89, 0.05, white)
		_:
			# Default Footman: kettle helmet, round shield, upright spear.
			_rect(c, r, -0.13, 0.05, -0.02, 0.26, dark)
			_rect(c, r, 0.02, 0.05, 0.13, 0.26, dark)
			_rect(c, r, -0.21, 0.23, 0.21, 0.55, main)
			_rect(c, r, -0.22, 0.30, 0.22, 0.345, leather)
			_rect(c, r, -0.04, 0.30, 0.04, 0.345, gold)
			for s: float in [-1.0, 1.0]:
				_rect(c, r, s * 0.24 - 0.045, 0.33, s * 0.24 + 0.045, 0.54, acc)
				_dot(c, r, s * 0.24, 0.56, 0.075, steel_dark)
			_dot(c, r, 0.0, 0.67, 0.13, skin)
			_dot(c, r, 0.0, 0.73, 0.145, steel)
			_rect(c, r, -0.17, 0.70, 0.17, 0.745, steel_dark)
			_rect(c, r, -0.03, 0.80, 0.03, 0.91, light)
			# Round shield (left).
			_dot(c, r, -0.36, 0.44, 0.20, steel_dark)
			_dot(c, r, -0.36, 0.44, 0.165, main)
			draw_line(_pt(c, r, -0.36, 0.30), _pt(c, r, -0.36, 0.58), gold, 2.5, true)
			draw_line(_pt(c, r, -0.50, 0.44), _pt(c, r, -0.22, 0.44), gold, 2.5, true)
			# Upright spear + pennant (right).
			draw_line(_pt(c, r, 0.38, 0.18), _pt(c, r, 0.38, 0.88), leather, 3.5, true)
			_poly(c, r, [0.33, 0.86, 0.43, 0.86, 0.38, 1.00], steel)
			_poly(c, r, [0.38, 0.82, 0.56, 0.86, 0.38, 0.90], light)
			_rect(c, r, 0.33, 0.80, 0.43, 0.84, gold)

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
