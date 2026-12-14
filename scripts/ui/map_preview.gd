extends Control
## Small top-down preview of a level layout (water, ground, towers by owner
## and a few trees). Reads the same LevelLayout file the gameplay scene
## loads, so the preview always matches the real level.

const TeamColors := preload("res://scripts/core/team_colors.gd")

var _map_size := Vector2(44, 28)
var _towers: Array = []
var _seed := 1
var _box: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = StyleBoxFlat.new()
	_box.bg_color = Color(0.3, 0.6, 0.82)
	_box.set_corner_radius_all(10)

## {map_size: Vector2, towers: [{p: Vector2, o: owner, s: soldiers}], seed}
## Towers are sorted top to bottom for drawing order.
static func read_layout(path: String) -> Dictionary:
	var result := {"map_size": Vector2(44, 28), "towers": [], "seed": 1}
	if path.is_empty() or not ResourceLoader.exists(path):
		return result
	var layout: Resource = load(path)
	if layout == null:
		return result
	var size_value: Variant = layout.get("map_size")
	if typeof(size_value) == TYPE_VECTOR2:
		result["map_size"] = size_value
	var seed_value: Variant = layout.get("scenery_seed")
	if typeof(seed_value) == TYPE_INT:
		result["seed"] = seed_value
	var towers: Array = []
	var list_value: Variant = layout.get("towers")
	if typeof(list_value) == TYPE_ARRAY:
		var list: Array = list_value
		for item in list:
			if not (item is Resource):
				continue
			var spawn: Resource = item
			var p: Variant = spawn.get("position")
			if typeof(p) != TYPE_VECTOR2:
				continue
			towers.append({"p": p, "o": int(spawn.get("owner_type")), "s": int(spawn.get("soldiers"))})
	towers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["p"] as Vector2).y < (b["p"] as Vector2).y)
	result["towers"] = towers
	return result

func set_layout_path(path: String) -> void:
	var info := read_layout(path)
	_map_size = info["map_size"]
	_towers = info["towers"]
	_seed = int(info["seed"])
	queue_redraw()

func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var margin := 10.0
	var scale_f: float = minf((size.x - margin * 2.0) / maxf(_map_size.x, 1.0), (size.y - margin * 2.0) / maxf(_map_size.y, 1.0))
	var field_size: Vector2 = _map_size * scale_f
	var origin: Vector2 = (size - field_size) * 0.5
	var field := Rect2(origin, field_size)
	draw_rect(field.grow(3.0), Color(0.88, 0.8, 0.55))
	draw_rect(field, Color(0.47, 0.73, 0.33))
	var center: Vector2 = origin + field_size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for i in 46:
		var wp := Vector2(rng.randf_range(-0.47, 0.47) * _map_size.x, rng.randf_range(-0.45, 0.45) * _map_size.y)
		var near := false
		for t: Dictionary in _towers:
			if wp.distance_to(t["p"] as Vector2) < 3.5:
				near = true
				break
		if not near:
			draw_circle(center + wp * scale_f, maxf(1.6, scale_f * 0.55), Color(0.24, 0.5, 0.25))
	for t: Dictionary in _towers:
		var sp: Vector2 = center + (t["p"] as Vector2) * scale_f
		draw_circle(sp, scale_f * 3.4, TeamColors.territory_for_owner(int(t["o"])))
	for t: Dictionary in _towers:
		var sp: Vector2 = center + (t["p"] as Vector2) * scale_f
		var col: Color = TeamColors.for_owner(int(t["o"]))
		var r: float = maxf(4.5, scale_f * 1.2)
		draw_circle(sp + Vector2(0, 1.5), r, Color(0, 0, 0, 0.3))
		draw_circle(sp, r, col.darkened(0.3))
		draw_circle(sp, r * 0.7, col)
