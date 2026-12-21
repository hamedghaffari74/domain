extends RefCounted
## Code-drawn 2.5D artwork for the settlement view.
##
## The village is shown from a top-down camera with a slight forward angle, so
## buildings have visible front/side walls and roof volume (a 2.5D / low-poly
## 3D feel) while plots, roads and terrain stay readable as a map. Everything
## is drawn with CanvasItem primitives to match the project's vector style.
##
## Each building has three genuinely different visual levels. The same
## function signatures are used by SettlementView.

const UiArt := preload("res://scripts/ui/ui_art.gd")

const ROOF_RED := Color(0.74, 0.31, 0.24)
const ROOF_RED_DARK := Color(0.52, 0.2, 0.16)
const ROOF_RED_LIGHT := Color(0.88, 0.45, 0.34)
const ROOF_BLUE := Color(0.33, 0.43, 0.62)
const ROOF_BLUE_DARK := Color(0.22, 0.3, 0.46)
const ROOF_BLUE_LIGHT := Color(0.48, 0.6, 0.78)
const ROOF_WOOD := Color(0.58, 0.4, 0.24)
const ROOF_WOOD_DARK := Color(0.4, 0.27, 0.15)
const ROOF_WOOD_LIGHT := Color(0.74, 0.55, 0.34)
const WALL := Color(0.93, 0.87, 0.74)
const WALL_DARK := Color(0.78, 0.7, 0.56)
const WALL_SIDE := Color(0.72, 0.64, 0.5)
const STONE := Color(0.72, 0.7, 0.65)
const STONE_DARK := Color(0.5, 0.49, 0.46)
const STONE_LIGHT := Color(0.84, 0.82, 0.76)
const WOOD := Color(0.58, 0.39, 0.22)
const WOOD_DARK := Color(0.4, 0.26, 0.14)
const WOOD_LIGHT := Color(0.76, 0.56, 0.34)
const GRASS := Color(0.5, 0.75, 0.34)
const GRASS_DARK := Color(0.4, 0.63, 0.27)
const GRASS_LIGHT := Color(0.6, 0.82, 0.4)
const DIRT := Color(0.72, 0.56, 0.34)
const DIRT_DARK := Color(0.58, 0.43, 0.25)
const WATER := Color(0.32, 0.62, 0.72)
const WATER_LIGHT := Color(0.52, 0.8, 0.86)
const OUTLINE := Color(0.24, 0.18, 0.12, 0.55)

static var _pills: Dictionary = {}

# --- Small helpers ---------------------------------------------------------

static func ngon(c: Vector2, r: float, n: int, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a: float = rot + TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

static func ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color, segments: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in segments:
		var a: float = TAU * float(i) / float(segments)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, color)

static func text_centered(ci: CanvasItem, center: Vector2, text: String, font_size: int, color: Color, outline: int = 0, outline_color: Color = Color(0, 0, 0, 0.55)) -> void:
	var font := ThemeDB.fallback_font
	var shown: String = Loc.t(text)
	var width: float = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := Vector2(center.x - width * 0.5, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	if outline > 0:
		ci.draw_string_outline(font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, outline_color)
	ci.draw_string(font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

static func pill(ci: CanvasItem, center: Vector2, text: String, font_size: int, bg: Color, border: Color, fg: Color) -> void:
	var font := ThemeDB.fallback_font
	var shown: String = Loc.t(text)
	var w: float = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 20.0
	var h: float = float(font_size) + 12.0
	var key := "%s|%s|%d" % [bg.to_html(), border.to_html(), font_size]
	if not _pills.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = bg
		box.border_color = border
		box.set_border_width_all(2)
		box.set_corner_radius_all(int(h * 0.5))
		box.shadow_color = Color(0, 0, 0, 0.25)
		box.shadow_size = 4
		box.shadow_offset = Vector2(0, 2)
		_pills[key] = box
	ci.draw_style_box((_pills[key] as StyleBox), Rect2(center - Vector2(w, h) * 0.5, Vector2(w, h)))
	text_centered(ci, center, text, font_size, fg)

static func _scale(rect: Rect2) -> float:
	return clampf(minf(rect.size.x, rect.size.y) / 150.0, 0.82, 1.18)

static func _poly(ci: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	if points.size() >= 3:
		ci.draw_colored_polygon(points, color)

static func _outline(ci: CanvasItem, points: PackedVector2Array, color: Color = OUTLINE, width: float = 1.6) -> void:
	if points.size() < 2:
		return
	var closed := points.duplicate()
	closed.append(points[0])
	ci.draw_polyline(closed, color, width, true)

# --- 2.5D primitives -------------------------------------------------------

## A box with visible top, front and right faces. `c` is the center of the
## footprint; `h` lifts the top face upward to fake depth.
static func _box(ci: CanvasItem, c: Vector2, w: float, d: float, h: float, top_col: Color, front_col: Color, side_col: Color) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var tl := c + Vector2(-hw, -hd - h)
	var tr := c + Vector2(hw, -hd - h)
	var br := c + Vector2(hw, hd - h)
	var bl := c + Vector2(-hw, hd - h)
	var blb := c + Vector2(-hw, hd)
	var brb := c + Vector2(hw, hd)
	var brs := c + Vector2(hw, hd)
	var trs := c + Vector2(hw, -hd)
	# Front face.
	_poly(ci, PackedVector2Array([bl, br, brb, blb]), front_col)
	_outline(ci, PackedVector2Array([bl, br, brb, blb]))
	# Side face.
	_poly(ci, PackedVector2Array([br, tr, trs, brs]), side_col)
	_outline(ci, PackedVector2Array([br, tr, trs, brs]))
	# Top face.
	_poly(ci, PackedVector2Array([tl, tr, br, bl]), top_col)
	_outline(ci, PackedVector2Array([tl, tr, br, bl]))
	# Subtle roof planks.
	var lines := maxi(2, int(w / 16.0))
	for i in range(1, lines):
		var t := float(i) / float(lines)
		var a := tl.lerp(tr, t)
		var b := bl.lerp(br, t)
		ci.draw_line(a, b, top_col.darkened(0.1), 1.0, true)

## A gable roof sitting on top of a box. The ridge runs along X.
static func _gable(ci: CanvasItem, c: Vector2, w: float, d: float, base_h: float, roof_h: float, top_col: Color, front_col: Color, side_col: Color) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var tl := c + Vector2(-hw, -hd - base_h)
	var tr := c + Vector2(hw, -hd - base_h)
	var br := c + Vector2(hw, hd - base_h)
	var bl := c + Vector2(-hw, hd - base_h)
	var ridge_l := c + Vector2(-hw, -base_h - roof_h)
	var ridge_r := c + Vector2(hw, -base_h - roof_h)
	# Front gable wall.
	_poly(ci, PackedVector2Array([bl, br, ridge_r, ridge_l]), front_col)
	_outline(ci, PackedVector2Array([bl, br, ridge_r, ridge_l]))
	# Roof right slope.
	_poly(ci, PackedVector2Array([br, tr, ridge_r]), side_col)
	_outline(ci, PackedVector2Array([br, tr, ridge_r]))
	# Roof left slope (main visible top).
	_poly(ci, PackedVector2Array([tl, tr, ridge_r, ridge_l]), top_col)
	_outline(ci, PackedVector2Array([tl, tr, ridge_r, ridge_l]))
	# Ridge line.
	ci.draw_line(ridge_l, ridge_r, top_col.darkened(0.28), 2.0, true)
	# Roof texture.
	var rows := 3
	for i in range(1, rows + 1):
		var t := float(i) / float(rows + 1)
		var a := tl.lerp(bl, t)
		var b := tr.lerp(br, t)
		ci.draw_line(a.lerp(ridge_l, t * 0.15), b.lerp(ridge_r, t * 0.15), top_col.darkened(0.1), 1.0, true)

static func _window(ci: CanvasItem, rect: Rect2, lit: Color = Color(0.95, 0.86, 0.55)) -> void:
	ci.draw_rect(rect, WOOD_DARK)
	ci.draw_rect(rect.grow(-1.5), lit)
	ci.draw_line(Vector2(rect.get_center().x, rect.position.y + 1), Vector2(rect.get_center().x, rect.end.y - 1), WOOD_DARK, 1.0, true)
	ci.draw_line(Vector2(rect.position.x + 1, rect.get_center().y), Vector2(rect.end.x - 1, rect.get_center().y), WOOD_DARK, 1.0, true)

static func _door(ci: CanvasItem, rect: Rect2) -> void:
	ci.draw_rect(rect, WOOD_DARK)
	ci.draw_rect(rect.grow(-2.0), Color(0.52, 0.34, 0.2))
	ci.draw_circle(Vector2(rect.end.x - 4.0, rect.get_center().y), 1.6, Color(0.95, 0.8, 0.35))
	var arch := PackedVector2Array([
		Vector2(rect.position.x + 2.0, rect.position.y + 2.0),
		Vector2(rect.get_center().x, rect.position.y - 3.0),
		Vector2(rect.end.x - 2.0, rect.position.y + 2.0),
	])
	ci.draw_polyline(arch, WOOD_DARK, 1.5, true)

static func _chimney(ci: CanvasItem, pos: Vector2, s: float, time: float) -> void:
	var base := Rect2(pos.x - 5.0 * s, pos.y - 16.0 * s, 10.0 * s, 16.0 * s)
	ci.draw_rect(base, Color(0.55, 0.38, 0.3))
	ci.draw_rect(Rect2(base.position.x - 1.0 * s, base.position.y - 2.0 * s, base.size.x + 2.0 * s, 3.0 * s), STONE_DARK)
	_smoke(ci, Vector2(pos.x, pos.y - 18.0 * s), time, s)

static func _smoke(ci: CanvasItem, origin: Vector2, time: float, strength: float = 1.0) -> void:
	for i in 3:
		var t: float = fmod(time * 0.28 + float(i) * 0.34, 1.0)
		var p := origin + Vector2(sin(time * 0.7 + float(i) * 2.0) * 5.0 - t * 7.0, -t * 28.0) * strength
		ci.draw_circle(p, (4.0 + t * 6.0) * strength, Color(0.95, 0.95, 0.92, (1.0 - t) * 0.35))

static func _crate(ci: CanvasItem, c: Vector2, s: float) -> void:
	var r := Rect2(c - Vector2(8, 8) * s, Vector2(16, 16) * s)
	ci.draw_rect(Rect2(r.position + Vector2(2, 2) * s, r.size), Color(0, 0, 0, 0.15))
	ci.draw_rect(r, WOOD_DARK)
	ci.draw_rect(r.grow(-2.0 * s), WOOD_LIGHT)
	ci.draw_line(r.position + Vector2(2, 2) * s, r.end - Vector2(2, 2) * s, WOOD_DARK, 1.5, true)
	ci.draw_line(Vector2(r.end.x - 2 * s, r.position.y + 2 * s), Vector2(r.position.x + 2 * s, r.end.y - 2 * s), WOOD_DARK, 1.5, true)

static func _barrel(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_circle(c + Vector2(2, 3) * s, 8.0 * s, Color(0, 0, 0, 0.16))
	ci.draw_circle(c, 8.0 * s, WOOD_DARK)
	ci.draw_circle(c, 6.2 * s, WOOD)
	ci.draw_arc(c, 4.5 * s, 0.0, TAU, 18, WOOD_LIGHT, 1.2 * s, true)
	ci.draw_line(c + Vector2(-6, -2) * s, c + Vector2(6, -2) * s, WOOD_DARK, 1.0, true)
	ci.draw_line(c + Vector2(-6, 3) * s, c + Vector2(6, 3) * s, WOOD_DARK, 1.0, true)

static func _hay(ci: CanvasItem, c: Vector2, s: float) -> void:
	ellipse(ci, c + Vector2(2, 3) * s, 10.0 * s, 6.0 * s, Color(0, 0, 0, 0.14), 16)
	ellipse(ci, c, 10.0 * s, 7.0 * s, Color(0.86, 0.72, 0.34), 16)
	ci.draw_arc(c, 5.0 * s, 0.2, TAU - 0.4, 18, Color(0.7, 0.55, 0.22), 1.4 * s, true)
	ci.draw_arc(c, 2.5 * s, 0.6, TAU - 0.8, 14, Color(0.7, 0.55, 0.22), 1.2 * s, true)

static func _small_tree(ci: CanvasItem, c: Vector2, s: float) -> void:
	ellipse(ci, c + Vector2(2, 2) * s, 8.0 * s, 4.0 * s, Color(0, 0, 0, 0.12), 12)
	ci.draw_circle(c, 2.0 * s, WOOD_DARK)
	ci.draw_circle(c + Vector2(0, -8) * s, 7.0 * s, Color(0.33, 0.58, 0.26))
	ci.draw_circle(c + Vector2(-3, -10) * s, 4.0 * s, Color(0.46, 0.72, 0.34))
# --- Ground, paths and plots ----------------------------------------------

static func draw_grass(ci: CanvasItem, rect: Rect2, base: Color = GRASS) -> void:
	ci.draw_rect(rect, base)
	var band_y := rect.position.y
	var index := 0
	while band_y < rect.end.y:
		ci.draw_rect(Rect2(rect.position.x, band_y, rect.size.x, 48.0), base.lightened(0.035) if index % 2 == 0 else base.darkened(0.025))
		band_y += 48.0
		index += 1

static func draw_grass_patch(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color) -> void:
	ellipse(ci, c, rx, ry, color, 18)
	ellipse(ci, c + Vector2(-rx * 0.1, -ry * 0.12), rx * 0.7, ry * 0.62, color.lightened(0.06), 16)

static func draw_path(ci: CanvasItem, points: PackedVector2Array, width: float = 22.0) -> void:
	if points.size() < 2:
		return
	var shadow := PackedVector2Array()
	for p in points:
		shadow.append(p + Vector2(0, 3))
	ci.draw_polyline(shadow, Color(0, 0, 0, 0.11), width + 6.0, true)
	ci.draw_polyline(points, DIRT_DARK, width + 4.0, true)
	ci.draw_polyline(points, DIRT, width, true)
	for i in range(1, points.size() - 1, 2):
		ci.draw_circle(points[i] + Vector2(4, 2), maxf(1.5, width * 0.08), DIRT_DARK)

static func draw_pond(ci: CanvasItem, c: Vector2, rx: float, ry: float, time: float) -> void:
	ellipse(ci, c + Vector2(4, 6), rx + 10.0, ry + 7.0, Color(0, 0, 0, 0.14), 30)
	ellipse(ci, c, rx + 6.0, ry + 4.0, Color(0.72, 0.65, 0.48), 30)
	ellipse(ci, c, rx, ry, WATER, 32)
	ellipse(ci, c + Vector2(-rx * 0.12, -ry * 0.15), rx * 0.72, ry * 0.6, WATER_LIGHT, 28)
	for i in 3:
		var t: float = fmod(time * 0.35 + float(i) * 0.33, 1.0)
		var ring_rx := rx * (0.25 + t * 0.55)
		var ring_ry := ry * (0.25 + t * 0.55)
		var pts := PackedVector2Array()
		for k in 25:
			var a: float = TAU * float(k) / 24.0
			pts.append(c + Vector2(cos(a) * ring_rx, sin(a) * ring_ry))
		ci.draw_polyline(pts, Color(1, 1, 1, (1.0 - t) * 0.34), 1.6, true)
	for pad in [Vector2(-0.38, 0.12), Vector2(0.28, -0.24), Vector2(0.5, 0.35), Vector2(-0.15, 0.42)]:
		var p := c + Vector2(pad.x * rx, pad.y * ry)
		ci.draw_circle(p, 6.0, Color(0.32, 0.58, 0.3))
		ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(6, -3), p + Vector2(7, 3)]), WATER)
	ci.draw_circle(c + Vector2(rx * 0.3, -ry * 0.2), 2.6, Color(1.0, 0.82, 0.92))
	for i in 7:
		var base := c + Vector2(-rx * 0.8 + float(i) * rx * 0.22, -ry * 0.78 + sin(float(i) * 1.7) * 4.0)
		ci.draw_line(base, base + Vector2(sin(time * 1.4 + float(i)) * 2.0, -12.0), Color(0.4, 0.6, 0.28), 1.6, true)
		ci.draw_circle(base + Vector2(0, -12), 2.0, Color(0.55, 0.42, 0.24))

static func draw_plaza(ci: CanvasItem, c: Vector2, r: float, time: float) -> void:
	ci.draw_circle(c + Vector2(4, 6), r + 6.0, Color(0, 0, 0, 0.12))
	ci.draw_circle(c, r + 6.0, Color(0.7, 0.66, 0.57))
	ci.draw_circle(c, r, Color(0.8, 0.76, 0.66))
	ci.draw_arc(c, r * 0.93, 0.0, TAU, 40, Color(0.6, 0.56, 0.48), 2.0, true)
	for i in 12:
		var a: float = TAU * float(i) / 12.0
		ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.24, c + Vector2(cos(a), sin(a)) * r * 0.9, Color(0.66, 0.62, 0.53, 0.65), 1.5, true)
	ci.draw_circle(c, 33.0, STONE_DARK)
	ci.draw_circle(c, 29.0, STONE)
	ci.draw_circle(c, 23.0, Color(0.55, 0.55, 0.52))
	ci.draw_circle(c, 19.0, WATER)
	ci.draw_circle(c + Vector2(-4, -4), 12.0, WATER_LIGHT)
	var pulse: float = 0.5 + 0.5 * sin(time * 2.2)
	ci.draw_circle(c, 7.0, Color(0.8, 0.77, 0.7))
	ci.draw_circle(c, 4.0 + pulse * 1.5, Color(0.85, 0.93, 0.95))
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + time * 0.35
		var p := c + Vector2(cos(a), sin(a)) * (10.0 + pulse * 3.0)
		ci.draw_circle(p, 1.8 + pulse, Color(0.9, 0.97, 1.0, 0.8))
	var ripple := fmod(time * 0.4, 1.0)
	ci.draw_arc(c, 19.0 + ripple * 6.0, 0.0, TAU, 30, Color(1, 1, 1, (1.0 - ripple) * 0.35), 1.4, true)

static func draw_plot_base(ci: CanvasItem, rect: Rect2, unlocked: bool, hovered: bool) -> void:
	var visual := rect.grow(-6.0)
	ci.draw_rect(Rect2(visual.position + Vector2(3, 5), visual.size), Color(0, 0, 0, 0.1))
	var base: Color = Color(0.58, 0.76, 0.4) if unlocked else Color(0.55, 0.66, 0.4)
	ci.draw_rect(visual, base)
	ci.draw_rect(visual, (Color(0.86, 0.74, 0.44) if unlocked else Color(0.62, 0.62, 0.45)).lightened(0.08), false, 2.0)
	if not unlocked:
		for i in 9:
			var px := visual.position.x + 16.0 + fmod(float(i) * 53.0, maxf(visual.size.x - 32.0, 20.0))
			var py := visual.position.y + 18.0 + fmod(float(i) * 37.0, maxf(visual.size.y - 36.0, 20.0))
			ci.draw_circle(Vector2(px, py), 5.0, Color(0.46, 0.6, 0.3, 0.7))
			ci.draw_line(Vector2(px, py), Vector2(px + 2.0, py - 7.0), Color(0.38, 0.52, 0.24, 0.8), 1.4, true)
	else:
		ellipse(ci, visual.get_center() + Vector2(0, 10), visual.size.x * 0.3, visual.size.y * 0.22, Color(0.66, 0.58, 0.4, 0.45), 18)
	if hovered:
		ci.draw_rect(visual.grow(2.0), Color(1.0, 0.88, 0.4, 0.95), false, 4.0)
		ci.draw_rect(visual.grow(6.0), Color(1.0, 0.88, 0.4, 0.32), false, 2.0)

static func draw_fence_line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color = Color(0.58, 0.4, 0.22)) -> void:
	var length := a.distance_to(b)
	if length < 2.0:
		return
	var dir := (b - a) / length
	var posts := maxi(1, int(length / 20.0))
	for i in posts + 1:
		var p := a + dir * (length * float(i) / float(posts))
		ci.draw_circle(p, 2.6, color.darkened(0.18))
		ci.draw_circle(p, 1.8, color.lightened(0.12))
	ci.draw_line(a, b, color, 2.2, true)
	var side := Vector2(-dir.y, dir.x) * 2.3
	ci.draw_line(a + side, b + side, color.lightened(0.12), 1.2, true)

static func draw_fence_rect(ci: CanvasItem, rect: Rect2, gap_top: bool, color: Color = Color(0.58, 0.4, 0.22)) -> void:
	var gap := 42.0
	var cx := rect.get_center().x
	if gap_top:
		draw_fence_line(ci, rect.position, Vector2(cx - gap * 0.5, rect.position.y), color)
		draw_fence_line(ci, Vector2(cx + gap * 0.5, rect.position.y), Vector2(rect.end.x, rect.position.y), color)
		draw_fence_line(ci, Vector2(rect.end.x, rect.position.y), rect.end, color)
		draw_fence_line(ci, rect.end, Vector2(rect.position.x, rect.end.y), color)
		draw_fence_line(ci, Vector2(rect.position.x, rect.end.y), rect.position, color)
	else:
		draw_fence_line(ci, rect.position, Vector2(rect.end.x, rect.position.y), color)
		draw_fence_line(ci, Vector2(rect.end.x, rect.position.y), rect.end, color)
		draw_fence_line(ci, rect.end, Vector2(cx + gap * 0.5, rect.end.y), color)
		draw_fence_line(ci, Vector2(cx - gap * 0.5, rect.end.y), Vector2(rect.position.x, rect.end.y), color)
		draw_fence_line(ci, Vector2(rect.position.x, rect.end.y), rect.position, color)
	var gate_y: float = rect.position.y if gap_top else rect.end.y
	ci.draw_circle(Vector2(cx - gap * 0.5, gate_y), 3.4, color.darkened(0.25))
	ci.draw_circle(Vector2(cx + gap * 0.5, gate_y), 3.4, color.darkened(0.25))

static func draw_empty_marker(ci: CanvasItem, rect: Rect2, unlocked: bool, cost: int) -> void:
	var c := rect.get_center()
	if unlocked:
		var board := Rect2(c + Vector2(-52, -8), Vector2(104, 40))
		ci.draw_rect(Rect2(board.position + Vector2(2, 3), board.size), Color(0, 0, 0, 0.2))
		ci.draw_rect(board, Color(0.9, 0.84, 0.68))
		ci.draw_rect(board, WOOD_DARK, false, 2.0)
		ci.draw_line(Vector2(c.x, board.end.y), Vector2(c.x, board.end.y + 18), WOOD_DARK, 3.0, true)
		text_centered(ci, c + Vector2(0, 6), "Build here", 15, Color(0.36, 0.25, 0.13))
	else:
		UiArt.draw_lock(ci, c + Vector2(0, -18), 12.0, Color(0.95, 0.93, 0.86))
		pill(ci, c + Vector2(0, 18), "%d coins" % cost, 14, Color(0.35, 0.26, 0.17, 0.94), Color(0.58, 0.44, 0.26), Color(0.98, 0.9, 0.7))
		text_centered(ci, c + Vector2(0, 42), "Locked plot", 13, Color(0.28, 0.3, 0.24))

# --- Buildings (2.5D) ------------------------------------------------------

static func draw_house(ci: CanvasItem, rect: Rect2, level: int, time: float) -> void:
	var c := rect.get_center() + Vector2(0, 10)
	var s := _scale(rect)
	var w := 58.0 * s
	var d := 40.0 * s
	var wall_h := 18.0 * s
	var roof_h := 14.0 * s
	var roof_col := ROOF_RED
	var roof_light := ROOF_RED_LIGHT
	var roof_side := ROOF_RED_DARK
	if level == 2:
		w = 72.0 * s
		d = 46.0 * s
		wall_h = 22.0 * s
		roof_h = 16.0 * s
	elif level >= 3:
		w = 86.0 * s
		d = 52.0 * s
		wall_h = 26.0 * s
		roof_h = 18.0 * s
		roof_col = ROOF_BLUE
		roof_light = ROOF_BLUE_LIGHT
		roof_side = ROOF_BLUE_DARK
	# Ground shadow.
	ellipse(ci, c + Vector2(6, 8) * s, w * 0.62, d * 0.45, Color(0, 0, 0, 0.16), 20)
	# Level 3 side wing.
	if level >= 3:
		var wc := c + Vector2(-w * 0.42, d * 0.1)
		_box(ci, wc, w * 0.38, d * 0.72, wall_h * 0.75, roof_side.lightened(0.1), WALL_DARK, WALL_SIDE.darkened(0.08))
		_gable(ci, wc, w * 0.42, d * 0.76, wall_h * 0.75, roof_h * 0.55, roof_col.darkened(0.08), roof_side, roof_side.darkened(0.15))
	# Level 2 annex.
	if level == 2:
		var ac := c + Vector2(-w * 0.38, d * 0.12)
		_box(ci, ac, w * 0.34, d * 0.58, wall_h * 0.7, ROOF_WOOD_LIGHT, WALL_DARK, WALL_SIDE)
		_gable(ci, ac, w * 0.38, d * 0.62, wall_h * 0.7, roof_h * 0.5, ROOF_WOOD, ROOF_WOOD_DARK, ROOF_WOOD_DARK)
	# Main body.
	_box(ci, c, w, d, wall_h, roof_light, WALL, WALL_SIDE)
	# Front windows/door.
	var front_y := c.y + d * 0.5 - wall_h
	_door(ci, Rect2(c.x - 7.0 * s, front_y + wall_h - 18.0 * s, 14.0 * s, 18.0 * s))
	_window(ci, Rect2(c.x - w * 0.32, front_y + wall_h * 0.28, 12.0 * s, 10.0 * s))
	_window(ci, Rect2(c.x + w * 0.14, front_y + wall_h * 0.28, 12.0 * s, 10.0 * s))
	if level >= 2:
		_window(ci, Rect2(c.x - w * 0.08, front_y + wall_h * 0.28, 10.0 * s, 9.0 * s))
	# Gable roof.
	_gable(ci, c, w + 8.0 * s, d + 6.0 * s, wall_h, roof_h, roof_light, roof_col, roof_side)
	# Chimney + smoke.
	_chimney(ci, c + Vector2(w * 0.26, -d * 0.18 - wall_h), s, time)
	if level >= 3:
		_chimney(ci, c + Vector2(-w * 0.18, -d * 0.05 - wall_h), s * 0.8, time + 1.2)
		# Stone path and planter.
		var path_rect := Rect2(c.x - 10.0 * s, c.y + d * 0.5, 20.0 * s, 18.0 * s)
		ci.draw_rect(path_rect, STONE_LIGHT)
		ci.draw_rect(path_rect, STONE_DARK, false, 1.0)
		_small_tree(ci, c + Vector2(w * 0.62, d * 0.25), s * 0.8)
		ci.draw_circle(c + Vector2(w * 0.62, d * 0.25 - 8.0 * s), 2.5, Color(0.9, 0.45, 0.4))
	if level >= 2:
		# Flower boxes.
		for i in 3:
			var fx := c.x - w * 0.28 + float(i) * w * 0.24
			var fy := front_y + wall_h - 2.0 * s
			ci.draw_rect(Rect2(fx - 5.0, fy, 10.0, 4.0), WOOD_DARK)
			ci.draw_circle(Vector2(fx, fy - 1.0), 2.2, [Color(0.95, 0.4, 0.35), Color(0.98, 0.78, 0.3), Color(0.86, 0.55, 0.78)][i])
	# Fence behind house for depth.
	draw_fence_line(ci, c + Vector2(-w * 0.65, -d * 0.1), c + Vector2(w * 0.75, -d * 0.1), WOOD)

static func draw_farm(ci: CanvasItem, rect: Rect2, level: int, time: float) -> void:
	var c := rect.get_center() + Vector2(0, 10)
	var s := _scale(rect)
	var field_w := 90.0 * s
	var field_h := 48.0 * s
	if level >= 2:
		field_w = 104.0 * s
		field_h = 54.0 * s
	if level >= 3:
		field_w = 116.0 * s
		field_h = 58.0 * s
	var field := Rect2(c - Vector2(field_w, field_h) * 0.5 + Vector2(-6, 10), Vector2(field_w, field_h))
	ellipse(ci, field.get_center() + Vector2(5, 6), field_w * 0.55, field_h * 0.58, Color(0, 0, 0, 0.12), 20)
	ci.draw_rect(field.grow(3), Color(0.5, 0.36, 0.2))
	ci.draw_rect(field, Color(0.64, 0.47, 0.27))
	var rows := 4 if level == 1 else (6 if level == 2 else 8)
	var wheat: Color = Color(0.56, 0.74, 0.3) if level < 3 else Color(0.9, 0.76, 0.28)
	for row in rows:
		var yy := field.position.y + 6.0 + (field.size.y - 12.0) * (float(row) + 0.5) / float(rows)
		var sway := sin(time * 1.5 + float(row) * 0.75) * 2.2
		ci.draw_line(Vector2(field.position.x + 4, yy), Vector2(field.end.x - 4, yy), Color(0.48, 0.34, 0.19), 2.0, true)
		var count := 8 if level < 3 else 10
		for i in count:
			var px := field.position.x + 8.0 + float(i) * (field.size.x - 16.0) / float(count - 1) + sway
			ci.draw_circle(Vector2(px, yy - 2.0), 2.6, wheat)
			ci.draw_circle(Vector2(px + 1.0, yy - 3.5), 1.5, wheat.lightened(0.2))
	# Barn / shed (2.5D).
	if level >= 3:
		var bc := c + Vector2(field_w * 0.34, -field_h * 0.42)
		_box(ci, bc, 34.0 * s, 24.0 * s, 16.0 * s, ROOF_RED_LIGHT, Color(0.82, 0.45, 0.3), Color(0.66, 0.35, 0.24))
		_gable(ci, bc, 38.0 * s, 28.0 * s, 16.0 * s, 12.0 * s, ROOF_RED_LIGHT, ROOF_RED, ROOF_RED_DARK)
		_door(ci, Rect2(bc.x - 6.0 * s, bc.y + 8.0 * s - 16.0 * s, 12.0 * s, 16.0 * s))
		_window(ci, Rect2(bc.x + 9.0 * s, bc.y - 4.0 * s, 7.0 * s, 6.0 * s), Color(0.9, 0.82, 0.5))
	else:
		var sc := c + Vector2(field_w * 0.34, -field_h * 0.4)
		_box(ci, sc, 24.0 * s, 18.0 * s, 12.0 * s, ROOF_WOOD_LIGHT, WALL_DARK, WALL_SIDE)
		_gable(ci, sc, 28.0 * s, 22.0 * s, 12.0 * s, 10.0 * s, ROOF_WOOD_LIGHT, ROOF_WOOD, ROOF_WOOD_DARK)
	# Fences and scarecrow.
	if level >= 2:
		var fr := field.grow(5.0)
		draw_fence_line(ci, fr.position, Vector2(fr.end.x, fr.position.y), WOOD)
		draw_fence_line(ci, Vector2(fr.end.x, fr.position.y), fr.end, WOOD)
		draw_fence_line(ci, fr.end, Vector2(fr.position.x, fr.end.y), WOOD)
		var sc := field.get_center() + Vector2(10.0, field.size.y * 0.08)
		ci.draw_line(sc + Vector2(0, -20), sc + Vector2(0, 12), WOOD_DARK, 3.0, true)
		ci.draw_line(sc + Vector2(-14, -10), sc + Vector2(14, -10), WOOD_DARK, 3.0, true)
		ci.draw_circle(sc + Vector2(0, -24), 6.0, Color(0.86, 0.72, 0.45))
		ci.draw_colored_polygon(PackedVector2Array([sc + Vector2(-8, -28), sc + Vector2(0, -36), sc + Vector2(8, -28)]), Color(0.5, 0.34, 0.18))
		ci.draw_rect(Rect2(sc.x - 8, sc.y - 10, 16, 14), Color(0.7, 0.28, 0.22))
		ci.draw_line(sc + Vector2(-14, -10), sc + Vector2(-20, -16 + sin(time * 2.0) * 2.0), Color(0.82, 0.68, 0.35), 2.0, true)
		ci.draw_line(sc + Vector2(14, -10), sc + Vector2(20, -16 - sin(time * 2.0) * 2.0), Color(0.82, 0.68, 0.35), 2.0, true)
	if level >= 3:
		_hay(ci, field.position + Vector2(12, field.size.y - 8), s * 0.85)
		_hay(ci, field.position + Vector2(28, field.size.y - 4), s * 0.7)
		_small_tree(ci, c + Vector2(-field_w * 0.55, -field_h * 0.1), s * 0.9)

static func draw_warehouse(ci: CanvasItem, rect: Rect2, level: int, time: float) -> void:
	var c := rect.get_center() + Vector2(0, 10)
	var s := _scale(rect)
	var w := 72.0 * s
	var d := 44.0 * s
	var wall_h := 22.0 * s
	var roof_h := 14.0 * s
	var roof_col := ROOF_WOOD
	var roof_light := ROOF_WOOD_LIGHT
	var roof_side := ROOF_WOOD_DARK
	if level == 2:
		w = 88.0 * s
		d = 50.0 * s
		wall_h = 26.0 * s
		roof_h = 16.0 * s
	elif level >= 3:
		w = 100.0 * s
		d = 56.0 * s
		wall_h = 30.0 * s
		roof_h = 18.0 * s
		roof_col = ROOF_BLUE
		roof_light = ROOF_BLUE_LIGHT
		roof_side = ROOF_BLUE_DARK
	ellipse(ci, c + Vector2(6, 8) * s, w * 0.62, d * 0.45, Color(0, 0, 0, 0.16), 20)
	if level >= 3:
		var ac := c + Vector2(-w * 0.44, d * 0.08)
		_box(ci, ac, w * 0.3, d * 0.76, wall_h * 0.72, ROOF_WOOD_LIGHT, WALL_DARK, WALL_SIDE)
		_gable(ci, ac, w * 0.34, d * 0.8, wall_h * 0.72, roof_h * 0.55, ROOF_WOOD_LIGHT, ROOF_WOOD, ROOF_WOOD_DARK)
	_box(ci, c, w, d, wall_h, roof_light, WALL, WALL_SIDE)
	# Big front door and small windows.
	_door(ci, Rect2(c.x - 12.0 * s, c.y + d * 0.5 - wall_h + wall_h - 20.0 * s, 24.0 * s, 20.0 * s))
	_window(ci, Rect2(c.x - w * 0.36, c.y + d * 0.5 - wall_h * 0.68, 10.0 * s, 9.0 * s))
	_window(ci, Rect2(c.x + w * 0.22, c.y + d * 0.5 - wall_h * 0.68, 10.0 * s, 9.0 * s))
	_gable(ci, c, w + 8.0 * s, d + 6.0 * s, wall_h, roof_h, roof_light, roof_col, roof_side)
	# Loading dock / props.
	ci.draw_rect(Rect2(c.x - w * 0.3, c.y + d * 0.5 + 1.0, w * 0.6, 7.0 * s), WOOD)
	ci.draw_rect(Rect2(c.x - w * 0.3, c.y + d * 0.5 + 1.0, w * 0.6, 7.0 * s), WOOD_DARK, false, 1.2)
	_crate(ci, c + Vector2(-w * 0.42, d * 0.62), s)
	_crate(ci, c + Vector2(-w * 0.3, d * 0.74), s * 0.9)
	_barrel(ci, c + Vector2(w * 0.36, d * 0.68), s)
	if level >= 2:
		_crate(ci, c + Vector2(w * 0.48, d * 0.56), s * 0.85)
		_barrel(ci, c + Vector2(w * 0.26, d * 0.8), s * 0.9)
	if level >= 3:
		# Cart and lantern.
		var cart := c + Vector2(w * 0.06, d * 0.88)
		ci.draw_rect(Rect2(cart.x - 14, cart.y - 6, 28, 12), WOOD_LIGHT)
		ci.draw_rect(Rect2(cart.x - 14, cart.y - 6, 28, 12), WOOD_DARK, false, 1.5)
		ci.draw_circle(cart + Vector2(-10, 8), 4.5, WOOD_DARK)
		ci.draw_circle(cart + Vector2(10, 8), 4.5, WOOD_DARK)
		ci.draw_circle(cart + Vector2(-10, 8), 2.2, STONE)
		ci.draw_circle(cart + Vector2(10, 8), 2.2, STONE)
		var glow: float = 0.5 + 0.5 * sin(time * 2.0)
		ci.draw_circle(c + Vector2(w * 0.52, d * 0.1), 8.0 + glow * 3.0, Color(1.0, 0.84, 0.35, 0.12 + glow * 0.08))
		ci.draw_circle(c + Vector2(w * 0.52, d * 0.1), 3.0, Color(1.0, 0.86, 0.42))
	draw_fence_line(ci, c + Vector2(-w * 0.7, -d * 0.1), c + Vector2(-w * 0.1, -d * 0.1), WOOD)
static func draw_windmill(ci: CanvasItem, rect: Rect2, level: int, time: float) -> void:
	var c := rect.get_center() + Vector2(0, 16)
	var s := _scale(rect)
	var base_r := 24.0 * s
	var top_r := 18.0 * s
	var tower_h := 40.0 * s
	var sail_len := 42.0 * s
	var speed := 0.85
	var cap_col := ROOF_WOOD
	var cap_dark := ROOF_WOOD_DARK
	var body_col := Color(0.9, 0.84, 0.72)
	var body_shade := Color(0.78, 0.71, 0.58)
	if level == 2:
		base_r = 28.0 * s
		top_r = 21.0 * s
		tower_h = 48.0 * s
		sail_len = 52.0 * s
		speed = 0.68
	elif level >= 3:
		base_r = 32.0 * s
		top_r = 24.0 * s
		tower_h = 58.0 * s
		sail_len = 62.0 * s
		speed = 0.54
		cap_col = ROOF_BLUE
		cap_dark = ROOF_BLUE_DARK
		body_col = Color(0.86, 0.82, 0.74)
		body_shade = Color(0.72, 0.68, 0.6)
	# Ground shadow and grassy base.
	ellipse(ci, c + Vector2(8, 12) * s, base_r * 1.8, base_r * 0.85, Color(0, 0, 0, 0.16), 24)
	ellipse(ci, c + Vector2(0, 8) * s, base_r * 1.35, base_r * 0.62, Color(0.56, 0.72, 0.38, 0.55), 20)
	# Small yard props.
	if level >= 2:
		_hay(ci, c + Vector2(-base_r * 1.7, base_r * 0.55), s * 0.8)
		_crate(ci, c + Vector2(base_r * 1.55, base_r * 0.4), s * 0.75)
	if level >= 3:
		var gc := c + Vector2(base_r * 2.0, base_r * 0.0)
		_box(ci, gc, 28.0 * s, 20.0 * s, 13.0 * s, ROOF_WOOD_LIGHT, WALL_DARK, WALL_SIDE)
		_gable(ci, gc, 32.0 * s, 24.0 * s, 13.0 * s, 9.0 * s, ROOF_WOOD_LIGHT, ROOF_WOOD, ROOF_WOOD_DARK)
		_small_tree(ci, c + Vector2(-base_r * 2.1, -base_r * 0.2), s * 0.75)
	# Stone foundation ring.
	ellipse(ci, c + Vector2(0, 4) * s, base_r + 5.0 * s, (base_r + 5.0 * s) * 0.42, STONE_DARK, 24)
	ellipse(ci, c + Vector2(0, 2) * s, base_r + 2.0 * s, (base_r + 2.0 * s) * 0.4, STONE_LIGHT, 24)
	# Tapered tower body (2.5D).
	var top_c := c + Vector2(0, -tower_h)
	var bl := c + Vector2(-base_r, 0)
	var br := c + Vector2(base_r, 0)
	var brs := c + Vector2(base_r * 0.55, base_r * 0.34)
	var tl := top_c + Vector2(-top_r, 0)
	var tr := top_c + Vector2(top_r, 0)
	var trs := top_c + Vector2(top_r * 0.55, top_r * 0.28)
	# Front wall.
	_poly(ci, PackedVector2Array([bl, br, tr, tl]), body_col)
	_outline(ci, PackedVector2Array([bl, br, tr, tl]))
	# Side wall.
	_poly(ci, PackedVector2Array([br, brs, trs, tr]), body_shade)
	_outline(ci, PackedVector2Array([br, brs, trs, tr]))
	# Stone/wood texture bands.
	for i in 4:
		var t := 0.2 + float(i) * 0.18
		var a := bl.lerp(tl, t)
		var b := br.lerp(tr, t)
		ci.draw_line(a, b, Color(0, 0, 0, 0.06), 1.2, true)
	# Vertical plank lines.
	for i in 3:
		var t := 0.25 + float(i) * 0.25
		ci.draw_line(bl.lerp(br, t), tl.lerp(tr, t), Color(0, 0, 0, 0.04), 1.0, true)
	# Door and windows.
	_door(ci, Rect2(c.x - 7.0 * s, c.y - 19.0 * s, 14.0 * s, 19.0 * s))
	_window(ci, Rect2(c.x - 6.0 * s, c.y - tower_h * 0.45, 11.0 * s, 9.0 * s), Color(0.92, 0.86, 0.62))
	if level >= 2:
		_window(ci, Rect2(c.x - 5.0 * s, c.y - tower_h * 0.72, 9.0 * s, 8.0 * s), Color(0.92, 0.86, 0.62))
	# Balcony ring on higher levels.
	if level >= 2:
		var by := c.y - tower_h * 0.82
		var ring := PackedVector2Array([
			Vector2(c.x - top_r - 6.0 * s, by),
			Vector2(c.x + top_r + 6.0 * s, by),
			Vector2(c.x + top_r + 2.0 * s, by + 7.0 * s),
			Vector2(c.x - top_r - 2.0 * s, by + 7.0 * s),
		])
		_poly(ci, ring, WOOD)
		_outline(ci, ring, WOOD_DARK, 1.0)
		for i in 7:
			var t := float(i) / 6.0
			var px := lerpf(c.x - top_r - 4.0 * s, c.x + top_r + 4.0 * s, t)
			ci.draw_line(Vector2(px, by), Vector2(px, by + 7.0 * s), WOOD_DARK, 1.2, true)
	# Cap / roof.
	var cap_base := top_c + Vector2(0, -2.0 * s)
	ellipse(ci, cap_base + Vector2(0, 4.0 * s), top_r + 4.0 * s, (top_r + 4.0 * s) * 0.35, cap_dark, 22)
	_poly(ci, PackedVector2Array([
		cap_base + Vector2(-top_r - 4.0 * s, 2.0 * s),
		cap_base + Vector2(top_r + 4.0 * s, 2.0 * s),
		cap_base + Vector2(0, -18.0 * s),
	]), cap_col)
	_poly(ci, PackedVector2Array([
		cap_base + Vector2(top_r + 4.0 * s, 2.0 * s),
		cap_base + Vector2(top_r * 0.35, 8.0 * s),
		cap_base + Vector2(0, -18.0 * s),
	]), cap_dark)
	ci.draw_line(cap_base + Vector2(-top_r - 4.0 * s, 2.0 * s), cap_base + Vector2(0, -18.0 * s), cap_dark, 1.5, true)
	ci.draw_line(cap_base + Vector2(top_r + 4.0 * s, 2.0 * s), cap_base + Vector2(0, -18.0 * s), cap_dark, 1.5, true)
	ci.draw_circle(cap_base + Vector2(0, -18.0 * s), 3.0 * s, cap_dark)
	# Tail vane (small, natural detail).
	ci.draw_line(top_c + Vector2(-top_r * 0.2, -10.0 * s), top_c + Vector2(-top_r * 1.2, -2.0 * s), WOOD_DARK, 2.0, true)
	_poly(ci, PackedVector2Array([
		top_c + Vector2(-top_r * 1.2, -2.0 * s),
		top_c + Vector2(-top_r * 1.6, -6.0 * s),
		top_c + Vector2(-top_r * 1.15, -10.0 * s),
	]), Color(0.72, 0.56, 0.36))
	# Sails.
	var hub := top_c + Vector2(0, -6.0 * s)
	var angle: float = time * speed
	for i in 4:
		var a: float = angle + TAU * float(i) / 4.0
		var dir := Vector2(cos(a), sin(a) * 0.52)
		var side := Vector2(-dir.y, dir.x)
		var slen := side.length()
		if slen > 0.001:
			side = side / slen
		var root := hub + dir * 6.0 * s
		var tip := hub + dir * sail_len
		# Main spar.
		ci.draw_line(root, tip, Color(0.45, 0.3, 0.18), 3.0 * s, true)
		# Cloth frame.
		var frame := PackedVector2Array([
			root + side * 4.2 * s + dir * 10.0 * s,
			tip + side * 5.2 * s,
			tip - side * 1.5 * s,
			root - side * 1.0 * s + dir * 10.0 * s,
		])
		_poly(ci, frame, Color(0.95, 0.91, 0.8, 0.94))
		_outline(ci, frame, Color(0.55, 0.4, 0.25), 1.0)
		# Lattice.
		for k in 4:
			var t := 0.28 + float(k) * 0.18
			var p := root.lerp(tip, t)
			var left := p + side * lerpf(4.2, 5.2, t) * s
			var right := p - side * lerpf(1.0, 1.5, t) * s
			ci.draw_line(left, right, Color(0.52, 0.37, 0.22), 1.0, true)
		ci.draw_line(root + side * 1.5 * s + dir * 18.0 * s, tip - side * 0.5 * s, Color(0.52, 0.37, 0.22), 0.9, true)
	# Hub.
	ci.draw_circle(hub, 5.5 * s, WOOD_DARK)
	ci.draw_circle(hub, 3.2 * s, WOOD_LIGHT)
	ci.draw_circle(hub, 1.4 * s, WOOD_DARK)
static func draw_workshop(ci: CanvasItem, rect: Rect2, level: int, time: float) -> void:
	var c := rect.get_center() + Vector2(0, 10)
	var s := _scale(rect)
	var w := 68.0 * s
	var d := 44.0 * s
	var wall_h := 20.0 * s
	var roof_h := 14.0 * s
	var roof_col := Color(0.48, 0.36, 0.3)
	var roof_light := Color(0.62, 0.46, 0.36)
	var roof_side := Color(0.36, 0.27, 0.22)
	if level == 2:
		w = 84.0 * s
		d = 50.0 * s
		wall_h = 24.0 * s
	elif level >= 3:
		w = 98.0 * s
		d = 56.0 * s
		wall_h = 28.0 * s
		roof_col = ROOF_BLUE_DARK
		roof_light = ROOF_BLUE_LIGHT
		roof_side = ROOF_BLUE_DARK
	ellipse(ci, c + Vector2(6, 8) * s, w * 0.62, d * 0.45, Color(0, 0, 0, 0.16), 20)
	if level >= 3:
		var wc := c + Vector2(-w * 0.42, d * 0.08)
		_box(ci, wc, w * 0.34, d * 0.7, wall_h * 0.75, ROOF_WOOD_LIGHT, WALL_DARK, WALL_SIDE)
		_gable(ci, wc, w * 0.38, d * 0.74, wall_h * 0.75, roof_h * 0.55, ROOF_WOOD_LIGHT, ROOF_WOOD, ROOF_WOOD_DARK)
	_box(ci, c, w, d, wall_h, roof_light, Color(0.84, 0.76, 0.64), Color(0.7, 0.62, 0.5))
	# Open front / forge.
	var forge := Rect2(c.x - 12.0 * s, c.y + d * 0.5 - wall_h + wall_h - 16.0 * s, 24.0 * s, 16.0 * s)
	ci.draw_rect(forge, Color(0.24, 0.18, 0.15))
	var glow: float = 0.55 + 0.45 * sin(time * 3.0)
	ci.draw_rect(forge.grow(-2.0), Color(1.0, 0.5 + glow * 0.2, 0.18, 0.65 + glow * 0.25))
	ci.draw_circle(c + Vector2(0, d * 0.5 + 6.0), (10.0 + glow * 5.0) * s, Color(1.0, 0.6, 0.2, 0.1 + glow * 0.08))
	_window(ci, Rect2(c.x - w * 0.34, c.y + d * 0.5 - wall_h * 0.68, 10.0 * s, 9.0 * s), Color(1.0, 0.86, 0.5))
	_window(ci, Rect2(c.x + w * 0.2, c.y + d * 0.5 - wall_h * 0.68, 10.0 * s, 9.0 * s), Color(1.0, 0.86, 0.5))
	_gable(ci, c, w + 8.0 * s, d + 6.0 * s, wall_h, roof_h, roof_light, roof_col, roof_side)
	_chimney(ci, c + Vector2(w * 0.26, -d * 0.18 - wall_h), s, time)
	if level >= 3:
		_chimney(ci, c + Vector2(-w * 0.18, -d * 0.05 - wall_h), s * 0.8, time + 1.6)
	# Anvil and tools.
	var anvil := c + Vector2(-w * 0.45, d * 0.55)
	ci.draw_rect(Rect2(anvil.x - 8, anvil.y - 4, 16, 6), Color(0.28, 0.28, 0.3))
	ci.draw_colored_polygon(PackedVector2Array([anvil + Vector2(-8, -4), anvil + Vector2(-13, -8), anvil + Vector2(-8, -10)]), Color(0.3, 0.3, 0.32))
	ci.draw_rect(Rect2(anvil.x - 3, anvil.y + 2, 6, 6), WOOD_DARK)
	# Hammer sparkle.
	var spark: float = maxf(0.0, sin(time * 6.0))
	if spark > 0.8:
		ci.draw_circle(anvil + Vector2(6, -10), 2.0 * spark, Color(1.0, 0.9, 0.5, spark))
	_barrel(ci, c + Vector2(w * 0.42, d * 0.68), s * 0.9)
	_crate(ci, c + Vector2(w * 0.55, d * 0.52), s * 0.8)
	if level >= 2:
		_crate(ci, c + Vector2(-w * 0.62, d * 0.62), s * 0.85)
	if level >= 3:
		# Crane.
		var base := c + Vector2(-w * 0.46, d * 0.78)
		ci.draw_line(base, base + Vector2(0, -42.0 * s), WOOD_DARK, 4.0, true)
		ci.draw_line(base + Vector2(0, -42.0 * s), base + Vector2(36.0 * s, -34.0 * s), WOOD_DARK, 4.0, true)
		ci.draw_line(base + Vector2(36.0 * s, -34.0 * s), base + Vector2(36.0 * s, -18.0 * s), Color(0.8, 0.75, 0.6), 1.4, true)
		_crate(ci, base + Vector2(36.0 * s, -12.0 * s), s * 0.75)
		# Lumber stack.
		var lumber := c + Vector2(w * 0.26, d * 0.84)
		for i in 3:
			ci.draw_rect(Rect2(lumber.x - 16, lumber.y + float(i) * 4.0, 32, 3.5), WOOD_LIGHT if i % 2 == 0 else WOOD)

# --- Nature and props ------------------------------------------------------

static func draw_tree(ci: CanvasItem, c: Vector2, s: float, time: float, fruit: bool = false) -> void:
	ellipse(ci, c + Vector2(4, 6) * s, 18.0 * s, 10.0 * s, Color(0, 0, 0, 0.16), 18)
	ci.draw_rect(Rect2(c.x - 3.0 * s, c.y - 8.0 * s, 6.0 * s, 10.0 * s), WOOD_DARK)
	var sway := sin(time * 1.1 + c.x * 0.05) * 1.4 * s
	var top := c + Vector2(sway, -18.0 * s)
	ci.draw_circle(top + Vector2(1, 2) * s, 15.0 * s, Color(0.25, 0.47, 0.2))
	ci.draw_circle(top, 14.0 * s, Color(0.34, 0.61, 0.26))
	ci.draw_circle(top + Vector2(-4, -4) * s, 9.0 * s, Color(0.45, 0.73, 0.33))
	ci.draw_circle(top + Vector2(-5, -6) * s, 4.0 * s, Color(0.58, 0.82, 0.42, 0.8))
	if fruit:
		for i in 3:
			var a: float = TAU * float(i) / 3.0 + c.x * 0.02
			ci.draw_circle(top + Vector2(cos(a), sin(a)) * 8.0 * s, 2.2 * s, Color(0.9, 0.4, 0.28))

static func draw_pine(ci: CanvasItem, c: Vector2, s: float, time: float) -> void:
	ellipse(ci, c + Vector2(3, 5) * s, 14.0 * s, 8.0 * s, Color(0, 0, 0, 0.15), 16)
	ci.draw_rect(Rect2(c.x - 2.5 * s, c.y - 6.0 * s, 5.0 * s, 8.0 * s), WOOD_DARK)
	var sway := sin(time * 0.9 + c.y * 0.04) * 1.2 * s
	var top := c + Vector2(sway, -8.0 * s)
	for i in 3:
		var y := top.y - float(i) * 10.0 * s
		var w := (16.0 - float(i) * 3.0) * s
		var col := Color(0.2, 0.45 + float(i) * 0.05, 0.24)
		_poly(ci, PackedVector2Array([Vector2(top.x - w, y + 10.0 * s), Vector2(top.x, y - 6.0 * s), Vector2(top.x + w, y + 10.0 * s)]), col)
		ci.draw_line(Vector2(top.x, y - 6.0 * s), Vector2(top.x + w, y + 10.0 * s), col.darkened(0.18), 1.2, true)

static func draw_rock(ci: CanvasItem, c: Vector2, s: float) -> void:
	ellipse(ci, c + Vector2(3, 4) * s, 12.0 * s, 7.0 * s, Color(0, 0, 0, 0.14), 14)
	var pts := PackedVector2Array([c + Vector2(-10, 4) * s, c + Vector2(-7, -6) * s, c + Vector2(1, -9) * s, c + Vector2(9, -4) * s, c + Vector2(11, 4) * s, c + Vector2(3, 8) * s])
	_poly(ci, pts, STONE_DARK)
	_poly(ci, PackedVector2Array([c + Vector2(-6, 2) * s, c + Vector2(-4, -4) * s, c + Vector2(2, -6) * s, c + Vector2(7, -2) * s, c + Vector2(6, 4) * s, c + Vector2(1, 6) * s]), STONE)

static func draw_bush(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_circle(c + Vector2(2, 3) * s, 9.0 * s, Color(0, 0, 0, 0.12))
	ci.draw_circle(c + Vector2(-5, 0) * s, 7.0 * s, Color(0.3, 0.55, 0.24))
	ci.draw_circle(c + Vector2(5, 1) * s, 6.0 * s, Color(0.35, 0.61, 0.27))
	ci.draw_circle(c + Vector2(0, -5) * s, 6.0 * s, Color(0.42, 0.68, 0.3))

static func draw_flowers(ci: CanvasItem, c: Vector2, s: float) -> void:
	ellipse(ci, c, 13.0 * s, 8.0 * s, Color(0.45, 0.68, 0.3, 0.7), 14)
	var colors := [Color(0.94, 0.4, 0.4), Color(0.98, 0.82, 0.34), Color(0.9, 0.55, 0.82), Color(0.96, 0.96, 0.9)]
	for i in 6:
		var a: float = TAU * float(i) / 6.0 + 0.3
		var p := c + Vector2(cos(a) * 8.0, sin(a) * 5.0) * s
		ci.draw_circle(p, 2.0 * s, colors[i % colors.size()])

static func draw_lamp(ci: CanvasItem, c: Vector2, time: float) -> void:
	ellipse(ci, c + Vector2(2, 3), 7.0, 4.0, Color(0, 0, 0, 0.16), 12)
	ci.draw_rect(Rect2(c.x - 2, c.y - 16, 4, 16), Color(0.35, 0.32, 0.3))
	ci.draw_circle(c, 4.5, STONE_DARK)
	var glow: float = 0.5 + 0.5 * sin(time * 2.4 + c.x * 0.1)
	ci.draw_circle(c + Vector2(0, -18), 8.0 + glow * 2.0, Color(1.0, 0.82, 0.35, 0.1 + glow * 0.06))
	ci.draw_rect(Rect2(c.x - 4, c.y - 22, 8, 8), Color(0.32, 0.3, 0.28))
	ci.draw_rect(Rect2(c.x - 2.5, c.y - 20.5, 5, 5), Color(1.0, 0.86, 0.45, 0.85 + glow * 0.15))

static func draw_bench(ci: CanvasItem, c: Vector2, s: float = 1.0) -> void:
	ci.draw_rect(Rect2(c.x - 11.0 * s, c.y - 5.0 * s, 22.0 * s, 9.0 * s), WOOD)
	ci.draw_rect(Rect2(c.x - 11.0 * s, c.y - 10.0 * s, 22.0 * s, 4.0 * s), WOOD_LIGHT)
	ci.draw_rect(Rect2(c.x - 10.0 * s, c.y + 4.0 * s, 3.0 * s, 5.0 * s), WOOD_DARK)
	ci.draw_rect(Rect2(c.x + 7.0 * s, c.y + 4.0 * s, 3.0 * s, 5.0 * s), WOOD_DARK)

static func draw_stall(ci: CanvasItem, c: Vector2, s: float) -> void:
	# 2.5D market stall.
	ellipse(ci, c + Vector2(2, 6) * s, 18.0 * s, 8.0 * s, Color(0, 0, 0, 0.12), 14)
	ci.draw_rect(Rect2(c.x - 14.0 * s, c.y - 8.0 * s, 3.0 * s, 16.0 * s), WOOD_DARK)
	ci.draw_rect(Rect2(c.x + 11.0 * s, c.y - 8.0 * s, 3.0 * s, 16.0 * s), WOOD_DARK)
	ci.draw_rect(Rect2(c.x - 15.0 * s, c.y - 2.0 * s, 30.0 * s, 10.0 * s), WOOD_LIGHT)
	ci.draw_rect(Rect2(c.x - 15.0 * s, c.y - 2.0 * s, 30.0 * s, 10.0 * s), WOOD_DARK, false, 1.2)
	# Awning.
	var awning := PackedVector2Array([c + Vector2(-18, -10) * s, c + Vector2(18, -10) * s, c + Vector2(16, -2) * s, c + Vector2(-16, -2) * s])
	_poly(ci, awning, Color(0.86, 0.3, 0.26))
	for i in 4:
		var x0 := -18.0 + float(i) * 9.0
		var x1 := x0 + 4.5
		var stripe := PackedVector2Array([c + Vector2(x0, -10) * s, c + Vector2(x1, -10) * s, c + Vector2(x1 - 1.0, -2) * s, c + Vector2(x0 - 1.0, -2) * s])
		_poly(ci, stripe, Color(0.96, 0.92, 0.84))
	_outline(ci, awning, WOOD_DARK, 1.0)
	# Goods.
	ci.draw_circle(c + Vector2(-6, -5) * s, 2.4, Color(0.92, 0.55, 0.2))
	ci.draw_circle(c + Vector2(0, -4) * s, 2.4, Color(0.55, 0.78, 0.3))
	ci.draw_circle(c + Vector2(6, -5) * s, 2.4, Color(0.88, 0.35, 0.3))

# --- Special areas ---------------------------------------------------------

static func draw_future_district(ci: CanvasItem, rect: Rect2, time: float) -> void:
	var visual := rect.grow(-4.0)
	ci.draw_rect(Rect2(visual.position + Vector2(3, 4), visual.size), Color(0, 0, 0, 0.12))
	ci.draw_rect(visual, Color(0.55, 0.66, 0.42))
	for i in 6:
		var p := visual.position + Vector2(14.0 + fmod(float(i) * 41.0, visual.size.x - 28.0), 16.0 + fmod(float(i) * 31.0, visual.size.y - 32.0))
		ci.draw_circle(p, 5.0, Color(0.47, 0.6, 0.33, 0.8))
	draw_fence_rect(ci, visual, true, Color(0.5, 0.36, 0.22))
	var c := visual.get_center()
	# 2.5D construction scaffold.
	ci.draw_rect(Rect2(c.x - 28, c.y - 10, 56, 8), WOOD_DARK)
	ci.draw_rect(Rect2(c.x - 22, c.y - 26, 4, 30), WOOD_DARK)
	ci.draw_rect(Rect2(c.x + 18, c.y - 26, 4, 30), WOOD_DARK)
	ci.draw_line(c + Vector2(-22, -10), c + Vector2(22, -26), WOOD, 3.0, true)
	ci.draw_line(c + Vector2(22, -10), c + Vector2(-22, -26), WOOD, 3.0, true)
	_crate(ci, c + Vector2(-18, 18), 0.9)
	_barrel(ci, c + Vector2(20, 18), 0.9)
	var bob := sin(time * 1.6) * 1.5
	pill(ci, c + Vector2(0, -38 + bob), "FUTURE DISTRICT", 12, Color(0.35, 0.28, 0.2, 0.94), Color(0.55, 0.42, 0.27), Color(0.96, 0.86, 0.62))
	text_centered(ci, c + Vector2(0, 36), "More plots soon", 12, Color(0.28, 0.33, 0.23), 3, Color(0, 0, 0, 0.3))

static func draw_entrance_sign(ci: CanvasItem, c: Vector2, village_name: String) -> void:
	var board := Rect2(c + Vector2(-92, -18), Vector2(184, 36))
	ci.draw_rect(Rect2(board.position + Vector2(3, 4), board.size), Color(0, 0, 0, 0.2))
	ci.draw_rect(board, Color(0.55, 0.38, 0.22))
	ci.draw_rect(board.grow(-3.0), Color(0.72, 0.53, 0.32))
	ci.draw_rect(board, Color(0.38, 0.25, 0.14), false, 2.0)
	ci.draw_circle(board.position + Vector2(16, 18), 2.2, Color(0.9, 0.82, 0.6))
	ci.draw_circle(Vector2(board.end.x - 16, board.position.y + 18), 2.2, Color(0.9, 0.82, 0.6))
	text_centered(ci, c, village_name.to_upper(), 17, Color(0.97, 0.9, 0.72), 4, Color(0.32, 0.2, 0.1))
	ci.draw_rect(Rect2(c.x - 62, board.end.y, 7, 20), WOOD_DARK)
	ci.draw_rect(Rect2(c.x + 55, board.end.y, 7, 20), WOOD_DARK)

