extends Control
## Stylised painted emblem for one Royal Building shown in the upgrade list.
## Drawn with vector shapes in code (no 3D model shown in the list) and tinted
## with the building's accent colour.

const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")

const OUTLINE := Color(0.24, 0.15, 0.08)
const CREAM := Color(0.98, 0.93, 0.8)
const WALL := Color(0.93, 0.88, 0.76)
const STONE := Color(0.66, 0.68, 0.72)
const STONE_LIGHT := Color(0.82, 0.83, 0.85)
const ROOF_RED := Color(0.78, 0.25, 0.2)
const ROOF_BLUE := Color(0.28, 0.46, 0.76)
const ROOF_ORANGE := Color(0.9, 0.5, 0.18)
const GOLD := Color(1.0, 0.8, 0.28)
const GOLD_LIGHT := Color(1.0, 0.92, 0.55)
const WOOD := Color(0.62, 0.4, 0.22)
const WOOD_DARK := Color(0.38, 0.24, 0.13)
const IRON := Color(0.26, 0.28, 0.32)
const FLAG := Color(0.24, 0.5, 0.9)
const GROUND := Color(0.3, 0.5, 0.26)

var kind: String = RoyalBuildings.ID_BARRACKS
var _accent := Color(0.78, 0.26, 0.2)
var _frame_style: StyleBoxFlat
var _sky_style: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(112, 88)

func _ready() -> void:
	resized.connect(queue_redraw)
	_build_styles()
	queue_redraw()

func setup(id: String) -> void:
	kind = id
	_accent = RoyalBuildings.get_accent(id)
	if _frame_style == null:
		_build_styles()
	queue_redraw()

func _build_styles() -> void:
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = _accent.darkened(0.28)
	_frame_style.border_color = OUTLINE
	_frame_style.set_border_width_all(3)
	_frame_style.set_corner_radius_all(14)
	_frame_style.shadow_color = Color(0, 0, 0, 0.25)
	_frame_style.shadow_size = 4
	_frame_style.shadow_offset = Vector2(0, 2)
	_sky_style = StyleBoxFlat.new()
	_sky_style.bg_color = _accent.lightened(0.16)
	_sky_style.set_corner_radius_all(10)
	_sky_style.border_color = Color(1, 1, 1, 0.12)
	_sky_style.set_border_width_all(1)

func _draw() -> void:
	if size.x < 20.0 or size.y < 20.0:
		return
	if _frame_style == null:
		_build_styles()
	var s: float = minf(size.x / 120.0, size.y / 92.0)
	draw_set_transform(size * 0.5, 0.0, Vector2(s, s))
	draw_style_box(_frame_style, Rect2(-58, -45, 116, 90))
	draw_style_box(_sky_style, Rect2(-53, -40, 106, 76))
	# Soft glow disc behind the landmark.
	draw_circle(Vector2(0, -4), 40.0, Color(1, 1, 1, 0.10))
	# Ground.
	_ellipse(Vector2(0, 30), 45.0, 11.0, GROUND.darkened(0.25))
	_ellipse(Vector2(0, 28), 42.0, 8.5, GROUND)
	match kind:
		RoyalBuildings.ID_BALLISTA:
			_draw_ballista_keep()
		RoyalBuildings.ID_MINT:
			_draw_royal_mint()
		RoyalBuildings.ID_WORKSHOP:
			_draw_siege_workshop()
		RoyalBuildings.ID_CITADEL:
			_draw_citadel()
		_:
			_draw_barracks()
	# Tiny sparkle.
	var sp := Vector2(39, -33)
	draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -6), sp + Vector2(2, -2), sp + Vector2(6, 0), sp + Vector2(2, 2), sp + Vector2(0, 6), sp + Vector2(-2, 2), sp + Vector2(-6, 0), sp + Vector2(-2, -2)]), GOLD_LIGHT)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ellipse(c: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)

func _shape(pts: Array, fill: Color, line: float = 2.2) -> void:
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(Vector2(float(p[0]), float(p[1])))
	draw_colored_polygon(poly, fill)
	var closed := PackedVector2Array(poly)
	closed.append(poly[0])
	draw_polyline(closed, OUTLINE, line, true)

func _rect(x: float, y: float, w: float, h: float, fill: Color, line: float = 2.2) -> void:
	var r := Rect2(x, y, w, h)
	draw_rect(r, fill, true)
	draw_rect(r, OUTLINE, false, line)

func _flag(x: float, y: float, flip: float = 1.0) -> void:
	draw_line(Vector2(x, y), Vector2(x, y - 24), OUTLINE, 3.4, true)
	draw_line(Vector2(x, y), Vector2(x, y - 24), WOOD_DARK, 1.8, true)
	draw_colored_polygon(PackedVector2Array([Vector2(x, y - 24), Vector2(x + flip * 13, y - 20), Vector2(x, y - 14)]), FLAG)
	draw_polyline(PackedVector2Array([Vector2(x, y - 24), Vector2(x + flip * 13, y - 20), Vector2(x, y - 14)]), OUTLINE, 1.8, true)

func _draw_barracks() -> void:
	# Drill hall.
	_rect(-33, -2, 66, 28, CREAM)
	_shape([[-42, 0], [-24, -22], [24, -22], [42, 0]], ROOF_RED)
	for i in 3:
		draw_line(Vector2(-24 + i * 18, -20), Vector2(-36 + i * 22, -2), Color(0.55, 0.16, 0.14), 2.0, true)
	_rect(-7, 9, 14, 17, WOOD_DARK, 2.0)
	_rect(-24, 4, 10, 10, GOLD, 1.8)
	_rect(14, 4, 10, 10, GOLD, 1.8)
	draw_line(Vector2(-19, 4), Vector2(-19, 14), OUTLINE, 1.4)
	draw_line(Vector2(-24, 9), Vector2(-14, 9), OUTLINE, 1.4)
	draw_line(Vector2(19, 4), Vector2(19, 14), OUTLINE, 1.4)
	draw_line(Vector2(14, 9), Vector2(24, 9), OUTLINE, 1.4)
	# Banners.
	_flag(-39, 20)
	_flag(39, 20, -1.0)
	# Crossed swords by the door.
	for dir in [-1.0, 1.0]:
		draw_line(Vector2(10 * dir, 20), Vector2(20 * dir, 6), OUTLINE, 4.0, true)
		draw_line(Vector2(10 * dir, 20), Vector2(20 * dir, 6), Color(0.86, 0.9, 0.95), 2.0, true)
		draw_line(Vector2(11 * dir, 17), Vector2(15 * dir, 14), GOLD, 2.0, true)

func _draw_ballista_keep() -> void:
	# Stone keep with battlements.
	_rect(-18, -10, 36, 38, STONE)
	for bx in [-19.0, -7.0, 5.0]:
		_rect(bx, -16, 12, 9, STONE_LIGHT, 1.8)
	# Stone seams.
	for row in 3:
		var y: float = 2.0 + row * 9.0
		draw_line(Vector2(-16, y), Vector2(16, y), Color(0.45, 0.46, 0.5, 0.6), 1.2, true)
	for row in 2:
		var y2: float = 6.5 + row * 9.0
		for col in 3:
			var x: float = -10.0 + col * 10.0
			draw_line(Vector2(x, y2), Vector2(x, y2 + 5.0), Color(0.45, 0.46, 0.5, 0.5), 1.0, true)
	_rect(-5, 12, 10, 16, WOOD_DARK, 2.0)
	_rect(-3, -4, 6, 8, GOLD, 1.5)
	# Ballista on top.
	draw_line(Vector2(0, -16), Vector2(0, -30), OUTLINE, 4.0, true)
	draw_line(Vector2(0, -16), Vector2(0, -30), WOOD, 2.2, true)
	draw_line(Vector2(-22, -30), Vector2(0, -24), OUTLINE, 5.0, true)
	draw_line(Vector2(22, -30), Vector2(0, -24), OUTLINE, 5.0, true)
	draw_line(Vector2(-22, -30), Vector2(0, -24), WOOD, 2.6, true)
	draw_line(Vector2(22, -30), Vector2(0, -24), WOOD, 2.6, true)
	draw_line(Vector2(-22, -30), Vector2(22, -30), Color(0.9, 0.88, 0.8), 1.4, true)
	draw_line(Vector2(0, -24), Vector2(0, -38), GOLD, 3.0, true)
	draw_line(Vector2(0, -38), Vector2(4, -34), GOLD, 2.0, true)
	# Flag.
	_flag(-25, 18, -1.0)

func _draw_royal_mint() -> void:
	# Golden treasury with purple roof and dome.
	_shape([[-44, 26], [-34, 30], [34, 30], [44, 26], [38, 22], [-38, 22]], STONE_LIGHT)
	_rect(-34, 2, 68, 22, CREAM)
	for px in [-29.0, -10.0, 10.0, 29.0]:
		_rect(px - 3, -2, 6, 27, GOLD, 1.8)
	_shape([[-40, 2], [0, -17], [40, 2]], ROOF_BLUE)
	draw_circle(Vector2(0, -23), 14.0, OUTLINE)
	draw_circle(Vector2(0, -23), 11.5, GOLD)
	draw_arc(Vector2(0, -23), 8.0, PI * 1.1, PI * 1.9, 10, GOLD_LIGHT, 2.0, true)
	# Large gold coin above the pillars.
	draw_circle(Vector2(0, 8), 10.5, OUTLINE)
	draw_circle(Vector2(0, 8), 8.5, GOLD)
	draw_arc(Vector2(0, 8), 5.5, 0, TAU, 20, GOLD_LIGHT, 1.6, true)
	draw_line(Vector2(0, 4), Vector2(0, 12), OUTLINE, 2.0, true)
	draw_line(Vector2(-3, 6), Vector2(3, 6), OUTLINE, 1.6, true)
	# Coin stacks.
	for side in [-1.0, 1.0]:
		for row in 3:
			draw_circle(Vector2(side * 35.0, 20.0 - row * 3.4), 5.4, OUTLINE)
			draw_circle(Vector2(side * 35.0, 20.0 - row * 3.4), 4.2, GOLD)
	_flag(-48, 16, 1.0)
	_flag(48, 16, -1.0)

func _draw_siege_workshop() -> void:
	# Timber workshop with big wheels and orange roof.
	_rect(-32, 2, 64, 27, Color(0.72, 0.5, 0.3))
	for px in [-22.0, -8.0, 8.0, 22.0]:
		draw_line(Vector2(px, 3), Vector2(px, 28), Color(0.4, 0.25, 0.14), 2.0, true)
	_shape([[-41, 4], [-24, -18], [24, -18], [41, 4]], ROOF_ORANGE)
	_rect(20, -24, 8, 20, STONE, 2.0)
	draw_circle(Vector2(24, -25), 5.5, Color(0.75, 0.75, 0.78, 0.75))
	_rect(-8, 11, 13, 18, WOOD_DARK, 2.0)
	# Big iron gear/wheel.
	var wc := Vector2(34, 24)
	draw_circle(wc, 15.5, OUTLINE)
	draw_circle(wc, 12.5, IRON)
	draw_arc(wc, 12.5, 0, TAU, 24, Color(0.5, 0.52, 0.56), 2.8, true)
	for i in 8:
		var a := TAU * float(i) / 8.0
		draw_line(wc + Vector2(cos(a), sin(a)) * 4.0, wc + Vector2(cos(a), sin(a)) * 12.0, Color(0.55, 0.57, 0.6), 2.2, true)
	draw_circle(wc, 3.8, GOLD)
	# Anvil / crate.
	_rect(-33, 21, 14, 9, IRON, 1.8)
	_rect(-30, 18, 8, 4, IRON, 1.5)
	_rect(-48, 18, 10, 11, WOOD, 1.8)
	_flag(-44, 6, 1.0)

func _draw_citadel() -> void:
	# Wide stone fortress with two roofed towers and a gate.
	_rect(-37, 3, 74, 27, STONE)
	for bx in [-33.0, -21.0, -9.0, 3.0, 15.0, 27.0]:
		_rect(bx, -3, 8, 8, STONE_LIGHT, 1.5)
	for side in [-1.0, 1.0]:
		_rect(side * 34.0 - 12.0, -21, 24, 50, STONE_LIGHT if side > 0 else STONE, 2.4)
		for bx in [-11.0, 0.0]:
			_rect(side * 34.0 + bx, -27, 9, 8, STONE_LIGHT, 1.5)
		_shape([
			[side * 34.0 - 16.0, -20],
			[side * 34.0, -39],
			[side * 34.0 + 16.0, -20],
		], ROOF_BLUE)
		_rect(side * 34.0 - 3, -10, 6, 10, GOLD, 1.6)
		_flag(side * 22.0, 2, side)
	# Gate.
	_rect(-10, 14, 20, 16, WOOD_DARK, 2.2)
	draw_arc(Vector2(0, 14), 10.0, PI, TAU, 12, OUTLINE, 2.2, true)
	draw_line(Vector2(0, 14), Vector2(0, 30), Color(0.2, 0.13, 0.08), 1.6, true)
	# Royal shield above gate.
	draw_circle(Vector2(0, 3), 7.0, OUTLINE)
	draw_circle(Vector2(0, 3), 5.4, ROOF_BLUE)
	draw_line(Vector2(0, -1), Vector2(0, 7), GOLD, 2.0, true)
	draw_line(Vector2(-3, 2), Vector2(3, 2), GOLD, 2.0, true)
