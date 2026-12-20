extends Control
## Animated golden loading ring with a royal crown in the middle.

const UiArt := preload("res://scripts/ui/ui_art.gd")

const GOLD := Color(1.0, 0.8, 0.34)
const GOLD_SOFT := Color(1.0, 0.86, 0.5, 0.9)
const BLUE := Color(0.5, 0.72, 1.0)
const PLATE := Color(0.055, 0.075, 0.11, 0.96)
const RIM := Color(0.85, 0.67, 0.36, 0.5)

var _angle := 0.0
var _active := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(128, 128)

func _ready() -> void:
	resized.connect(queue_redraw)
	set_process(false)

func set_active(active: bool) -> void:
	_active = active
	set_process(active)
	queue_redraw()

func _process(delta: float) -> void:
	_angle = fmod(_angle + delta * 2.4, TAU)
	queue_redraw()

func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	if r <= 4.0:
		return
	var c := size * 0.5
	# Dark medallion plate with a thin gold rim.
	draw_circle(c + Vector2(0, r * 0.06), r * 0.95, Color(0, 0, 0, 0.35))
	draw_circle(c, r * 0.94, PLATE)
	draw_arc(c, r * 0.9, 0.0, TAU, 48, RIM, maxf(1.6, r * 0.06), true)
	# Rotating progress arcs.
	var arc_r := r * 0.8
	var width := maxf(3.0, r * 0.095)
	draw_arc(c, arc_r, 0.0, TAU, 44, Color(1, 1, 1, 0.08), width, true)
	draw_arc(c, arc_r, _angle, _angle + 1.55, 22, GOLD, width, true)
	draw_arc(c, arc_r, _angle + PI, _angle + PI + 1.05, 18, BLUE, width * 0.72, true)
	var lead := _angle + 1.55
	draw_circle(c + Vector2(cos(lead), sin(lead)) * arc_r, width * 0.72, GOLD_SOFT)
	# Crown emblem in the center.
	UiArt.draw_crown(self, c + Vector2(0, r * 0.05), r * 0.42, Color(1.0, 0.82, 0.32), true)
	# Orbiting sparkle.
	var spark_a := -_angle * 1.35 + 0.4
	var sp := c + Vector2(cos(spark_a), sin(spark_a)) * r * 0.62
	draw_colored_polygon(UiArt.star_points(sp, r * 0.11, r * 0.045, 4, -PI * 0.5), Color(1.0, 0.94, 0.72))
