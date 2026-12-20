extends Control
## Compact top-bar icon for the Royal Buildings list button: a little golden-
## roofed keep with blue banners and a sparkle, matching NavIcon/ShopIcon.

const OUTLINE := Color(0.25, 0.15, 0.08)
const WALL := Color(0.98, 0.92, 0.78)
const WALL_SHADE := Color(0.84, 0.77, 0.6)
const ROOF := Color(0.86, 0.26, 0.2)
const BLUE := Color(0.25, 0.52, 0.88)
const GOLD := Color(1.0, 0.82, 0.3)
const WOOD := Color(0.4, 0.25, 0.14)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	if r <= 3.0:
		return
	var c: Vector2 = size * 0.5
	var line: float = maxf(1.6, r * 0.10)
	# Ground shadow.
	var shadow := PackedVector2Array()
	for i in 18:
		var a: float = TAU * float(i) / 18.0
		shadow.append(c + Vector2(cos(a) * r * 0.72, r * 0.74 + sin(a) * r * 0.11))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.2))
	# Side towers.
	for side in [-1.0, 1.0]:
		var tx: float = c.x + side * r * 0.52
		var tower := Rect2(tx - r * 0.18, c.y - r * 0.34, r * 0.36, r * 0.98)
		draw_rect(tower.grow(line * 0.5), OUTLINE)
		draw_rect(tower, WALL)
		draw_rect(Rect2(tx - r * 0.13, c.y - r * 0.02, r * 0.26, r * 0.66), WALL_SHADE)
		# Battlement + roof.
		for bx in [-0.18, -0.03, 0.12]:
			draw_rect(Rect2(tx + bx * r, c.y - r * 0.46, r * 0.16, r * 0.14), OUTLINE)
			draw_rect(Rect2(tx + bx * r + line * 0.4, c.y - r * 0.46 + line * 0.4, r * 0.16 - line * 0.8, r * 0.14 - line * 0.4), WALL)
		# Flag.
		draw_line(Vector2(tx, c.y - r * 0.46), Vector2(tx, c.y - r * 0.86), OUTLINE, line * 1.2, true)
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx, c.y - r * 0.86),
			Vector2(tx + side * r * 0.34, c.y - r * 0.74),
			Vector2(tx, c.y - r * 0.60),
		]), BLUE)
	# Central keep.
	var keep := Rect2(c.x - r * 0.36, c.y - r * 0.12, r * 0.72, r * 0.82)
	draw_rect(keep.grow(line * 0.5), OUTLINE)
	draw_rect(keep, WALL)
	for bx in [-0.36, -0.12, 0.12]:
		draw_rect(Rect2(c.x + bx * r, c.y - r * 0.26, r * 0.25, r * 0.18), OUTLINE)
		draw_rect(Rect2(c.x + bx * r + line * 0.4, c.y - r * 0.26 + line * 0.4, r * 0.25 - line * 0.8, r * 0.18 - line * 0.4), WALL)
	# Roof.
	var roof := PackedVector2Array([
		Vector2(c.x - r * 0.48, c.y - r * 0.20),
		Vector2(c.x, c.y - r * 0.66),
		Vector2(c.x + r * 0.48, c.y - r * 0.20),
	])
	draw_colored_polygon(roof, ROOF)
	var roof_closed := PackedVector2Array(roof)
	roof_closed.append(roof[0])
	draw_polyline(roof_closed, OUTLINE, line, true)
	# Gate and glowing window.
	draw_rect(Rect2(c.x - r * 0.13, c.y + r * 0.28, r * 0.26, r * 0.40), OUTLINE)
	draw_rect(Rect2(c.x - r * 0.08, c.y + r * 0.34, r * 0.16, r * 0.34), WOOD)
	draw_circle(Vector2(c.x, c.y + r * 0.04), r * 0.098, OUTLINE)
	draw_circle(Vector2(c.x, c.y + r * 0.04), r * 0.07, GOLD)
	# Gold sparkle top-right.
	var sp := c + Vector2(r * 0.76, -r * 0.78)
	draw_colored_polygon(PackedVector2Array([
		sp + Vector2(0, -r * 0.20), sp + Vector2(r * 0.07, -r * 0.07),
		sp + Vector2(r * 0.20, 0), sp + Vector2(r * 0.07, r * 0.07),
		sp + Vector2(0, r * 0.20), sp + Vector2(-r * 0.07, r * 0.07),
		sp + Vector2(-r * 0.20, 0), sp + Vector2(-r * 0.07, -r * 0.07),
	]), GOLD)
