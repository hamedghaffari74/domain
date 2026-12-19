extends RefCounted
## Low-poly decoration painters for the campaign map (trees, pines, rocks,
## bushes, flowers, houses, small castle towers, grass patches and ponds).
## Static helpers that draw on the given CanvasItem; call from _draw().

static func ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color, segments: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in segments:
		var a: float = TAU * float(i) / float(segments)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, color)

static func ngon(c: Vector2, r: float, n: int, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a: float = rot + TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

## Flattened hexagon. Points 0..3 run right -> bottom-right -> bottom-left ->
## left, so edges 0-1, 1-2, 2-3 are the front faces of an island.
static func hex_flat(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts

## Desaturated version of a color (locked levels).
static func grey(c: Color) -> Color:
	var l: float = c.get_luminance()
	return c.lerp(Color(l, l, l), 0.78).darkened(0.05)

static func draw_patch(ci: CanvasItem, patch: Dictionary, time: float) -> void:
	var p: Vector2 = patch["pos"]
	var rx: float = patch["rx"]
	var ry: float = patch["ry"]
	var v: float = patch["v"]
	if str(patch["kind"]) == "pond":
		ellipse(ci, p, rx * 0.75 + 6.0, ry * 0.75 + 5.0, Color(0.88, 0.8, 0.55))
		ellipse(ci, p, rx * 0.75, ry * 0.75, Color(0.32, 0.62, 0.86))
		ellipse(ci, p + Vector2(-rx * 0.15, -ry * 0.15), rx * 0.4, ry * 0.3, Color(0.5, 0.78, 0.95))
		if time >= 0.0:
			draw_patch_ripple(ci, patch, time)
	else:
		var tint := Color(1.0, 1.0, 0.7, 0.12) if v > 0.5 else Color(0.1, 0.3, 0.05, 0.08)
		ellipse(ci, p, rx, ry, tint)

## Animated pond ripple only; the pond itself is baked with the static map.
static func draw_patch_ripple(ci: CanvasItem, patch: Dictionary, time: float) -> void:
	if str(patch["kind"]) != "pond":
		return
	var p: Vector2 = patch["pos"]
	var rx: float = patch["rx"]
	var ry: float = patch["ry"]
	var v: float = patch["v"]
	var ripple: float = fposmod(time * 0.5 + v, 1.0)
	ci.draw_arc(p + Vector2(rx * 0.2, ry * 0.1), 6.0 + ripple * 14.0, 0.0, TAU, 20, Color(1, 1, 1, 0.5 * (1.0 - ripple)), 1.5, true)

static func draw_decor(ci: CanvasItem, item: Dictionary, time: float) -> void:
	var p: Vector2 = item["pos"]
	var s: float = item["s"]
	var v: float = item["v"]
	match str(item["kind"]):
		"pine":
			ellipse(ci, p + Vector2(2, 1), 13.0 * s, 4.5 * s, Color(0, 0, 0, 0.16))
			ci.draw_rect(Rect2(p.x - 2.0 * s, p.y - 8.0 * s, 4.0 * s, 9.0 * s), Color(0.45, 0.3, 0.18))
			var green: Color = Color(0.18, 0.5, 0.28).lerp(Color(0.32, 0.56, 0.22), v)
			for i in 3:
				var w: float = (15.0 - float(i) * 3.5) * s
				var base: float = p.y - (6.0 + float(i) * 9.0) * s
				var apex := Vector2(p.x, base - 15.0 * s)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(p.x - w, base), apex, Vector2(p.x, base)]), green.lightened(0.18))
				ci.draw_colored_polygon(PackedVector2Array([Vector2(p.x, base), apex, Vector2(p.x + w, base)]), green.darkened(0.12))
		"tree":
			ellipse(ci, p + Vector2(2, 1), 14.0 * s, 5.0 * s, Color(0, 0, 0, 0.16))
			ci.draw_rect(Rect2(p.x - 2.5 * s, p.y - 13.0 * s, 5.0 * s, 13.0 * s), Color(0.47, 0.31, 0.18))
			var leaf: Color = Color(0.36, 0.66, 0.26).lerp(Color(0.6, 0.7, 0.24), v)
			if v > 0.82:
				leaf = Color(0.92, 0.56, 0.2)
			var c := p + Vector2(0, -23.0 * s)
			var hex := ngon(c, 14.0 * s, 6, 0.3)
			ci.draw_colored_polygon(hex, leaf.darkened(0.15))
			ci.draw_colored_polygon(PackedVector2Array([c, hex[2], hex[3], hex[4]]), leaf.lightened(0.12))
		"rock":
			ellipse(ci, p + Vector2(1, 1), 10.0 * s, 3.5 * s, Color(0, 0, 0, 0.15))
			var rc := p + Vector2(0, -5.0 * s)
			var rock := ngon(rc, 8.0 * s, 5, v * 2.0)
			ci.draw_colored_polygon(rock, Color(0.55, 0.55, 0.58))
			ci.draw_colored_polygon(PackedVector2Array([rc, rock[2], rock[3], rock[4]]), Color(0.72, 0.72, 0.74))
		"bush":
			var bush: Color = Color(0.3, 0.6, 0.24).lerp(Color(0.42, 0.66, 0.26), v)
			ci.draw_circle(p + Vector2(-6, -5) * s, 6.0 * s, bush.darkened(0.1))
			ci.draw_circle(p + Vector2(6, -5) * s, 6.0 * s, bush.darkened(0.15))
			ci.draw_circle(p + Vector2(0, -9) * s, 7.0 * s, bush.lightened(0.08))
		"flowers":
			var colors := [Color(1, 0.55, 0.7), Color(1, 0.88, 0.3), Color(1, 1, 1), Color(0.75, 0.55, 1)]
			for k in 4:
				var offset := Vector2(cos(float(k) * 1.9 + v * 6.0), sin(float(k) * 2.7 + v * 4.0)) * 7.0 * s
				var fc: Color = colors[(k + int(v * 4.0)) % colors.size()]
				ci.draw_circle(p + offset, 2.4 * s, fc)
		"house":
			ellipse(ci, p + Vector2(2, 1), 15.0 * s, 4.5 * s, Color(0, 0, 0, 0.16))
			ci.draw_rect(Rect2(p.x - 9.0 * s, p.y - 14.0 * s, 18.0 * s, 14.0 * s), Color(0.96, 0.89, 0.72))
			ci.draw_rect(Rect2(p.x + 1.0 * s, p.y - 14.0 * s, 8.0 * s, 14.0 * s), Color(0.86, 0.78, 0.62))
			var roof: Color = Color(0.8, 0.32, 0.22).lerp(Color(0.55, 0.36, 0.6), v)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(p.x - 12.0 * s, p.y - 14.0 * s), Vector2(p.x, p.y - 26.0 * s), Vector2(p.x, p.y - 14.0 * s)]), roof.lightened(0.1))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(p.x, p.y - 14.0 * s), Vector2(p.x, p.y - 26.0 * s), Vector2(p.x + 12.0 * s, p.y - 14.0 * s)]), roof.darkened(0.15))
			ci.draw_rect(Rect2(p.x - 5.0 * s, p.y - 7.0 * s, 4.0 * s, 7.0 * s), Color(0.4, 0.26, 0.16))
		"castle":
			ellipse(ci, p + Vector2(2, 1), 14.0 * s, 4.5 * s, Color(0, 0, 0, 0.18))
			var stone := Color(0.78, 0.76, 0.72)
			ci.draw_rect(Rect2(p.x - 8.0 * s, p.y - 26.0 * s, 16.0 * s, 26.0 * s), stone)
			ci.draw_rect(Rect2(p.x + 1.0 * s, p.y - 26.0 * s, 7.0 * s, 26.0 * s), stone.darkened(0.14))
			for k in 3:
				ci.draw_rect(Rect2(p.x - 9.0 * s + float(k) * 7.0 * s, p.y - 31.0 * s, 4.0 * s, 5.0 * s), stone.darkened(0.06 * float(k)))
			ci.draw_rect(Rect2(p.x - 3.0 * s, p.y - 9.0 * s, 6.0 * s, 9.0 * s), Color(0.36, 0.24, 0.15))
			var top := Vector2(p.x, p.y - 31.0 * s)
			ci.draw_line(top, top + Vector2(0, -14.0 * s), Color(0.35, 0.24, 0.15), maxf(1.0, 1.6 * s), true)
			var banner := Color(0.85, 0.18, 0.18) if v < 0.5 else Color(1.0, 0.78, 0.25)
			var wave: float = sin(time * 4.0 + v * 9.0) * 2.0 * s
			var ft := top + Vector2(0, -14.0 * s)
			ci.draw_colored_polygon(PackedVector2Array([ft, ft + Vector2(12.0 * s, 3.5 * s + wave), ft + Vector2(0, 7.0 * s)]), banner)
