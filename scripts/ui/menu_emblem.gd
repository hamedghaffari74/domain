extends Control
## Small gold crest above the DOMAIN logo: a slowly pulsing diamond with thin
## side lines. Drawn in code, like the rest of the menu art.

const GOLD := Color(0.96, 0.78, 0.44)

const REDRAW_INTERVAL := 1.0 / 20.0
var _time := 0.0
var _redraw_accum := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, 80.0)
	resized.connect(queue_redraw)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	var pulse := 1.0 + sin(_time * 1.4) * 0.035
	var radius := minf(23.0, size.y * 0.30) * pulse
	# Soft halo.
	for i in range(7, 0, -1):
		var t := float(i) / 7.0
		draw_circle(center, radius * (1.25 + t * 1.35), Color(GOLD.r, GOLD.g, GOLD.b, 0.014))
	# Thin wings.
	var wing := Color(GOLD.r, GOLD.g, GOLD.b, 0.32)
	draw_line(center + Vector2(-46.0, 0.0), center + Vector2(-radius - 12.0, 0.0), wing, 1.0, true)
	draw_line(center + Vector2(radius + 12.0, 0.0), center + Vector2(46.0, 0.0), wing, 1.0, true)
	draw_circle(center + Vector2(-46.0, 0.0), 1.6, Color(GOLD.r, GOLD.g, GOLD.b, 0.55))
	draw_circle(center + Vector2(46.0, 0.0), 1.6, Color(GOLD.r, GOLD.g, GOLD.b, 0.55))
	# Diamond crest.
	var outer := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius * 0.82, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius * 0.82, 0.0),
	])
	draw_colored_polygon(outer, Color(0.070, 0.086, 0.118, 0.92))
	var outline := PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[0]])
	draw_polyline(outline, Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 1.6, true)
	var inner := PackedVector2Array([
		center + Vector2(0.0, -radius * 0.42),
		center + Vector2(radius * 0.34, 0.0),
		center + Vector2(0.0, radius * 0.42),
		center + Vector2(-radius * 0.34, 0.0),
	])
	draw_colored_polygon(inner, Color(GOLD.r, GOLD.g, GOLD.b, 0.82))
