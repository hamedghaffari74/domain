extends Control
## Soft drifting clouds over the campaign map. They move slower than the map
## when scrolling (parallax) and drift sideways over time. Purely visual.

var scroll := 0.0
var _time := 0.0

const PUFFS := [Vector2(-40, 6), Vector2(-14, -10), Vector2(16, -4), Vector2(42, 8), Vector2(0, 10)]
const RADII := [22.0, 28.0, 25.0, 18.0, 24.0]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var span: float = size.y + 500.0
	var wrap_w: float = size.x + 360.0
	for i in 7:
		var base := Vector2(rng.randf() * wrap_w, rng.randf() * span)
		var speed := rng.randf_range(5.0, 14.0)
		var s := rng.randf_range(0.8, 1.5)
		var x: float = fposmod(base.x + _time * speed, wrap_w) - 180.0
		var y: float = fposmod(base.y - scroll * 0.35, span) - 250.0
		_cloud(Vector2(x, y), s)

func _cloud(c: Vector2, s: float) -> void:
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		draw_circle(c + offset * s + Vector2(26, 60) * s, radius * s, Color(0.1, 0.15, 0.05, 0.06))
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		draw_circle(c + offset * s, radius * s, Color(1, 1, 1, 0.24))
