extends Control
## Small top-down preview of a level layout (water, ground, towers by owner
## and a few trees). Reads the same LevelLayout file the gameplay scene
## loads, so the preview always matches the real level.

const LevelLayout := preload("res://scripts/levels/level_layout.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

var _map_size := Vector2(44, 28)
var _shape := 0
var _towers: Array = []
var _walls: Array = []
var _ironwall := false
var _seed := 1
var _box: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = StyleBoxFlat.new()
	_box.bg_color = Color(0.3, 0.6, 0.82)
	_box.set_corner_radius_all(10)

## {map_size: Vector2, towers: [{p, o, s, role, layer}], walls: [{a, b, layer}],
##  ironwall: bool, seed}. Towers are sorted top to bottom for drawing order.
static func read_layout(path: String) -> Dictionary:
	var result := {"map_size": Vector2(44, 28), "shape": 0, "towers": [], "walls": [], "seed": 1, "ironwall": false}
	if path.is_empty() or not ResourceLoader.exists(path):
		return result
	var layout: Resource = load(path)
	if layout == null:
		return result
	var size_value: Variant = layout.get("map_size")
	if typeof(size_value) == TYPE_VECTOR2:
		result["map_size"] = size_value
	var shape_value: Variant = layout.get("map_shape")
	if typeof(shape_value) == TYPE_INT:
		result["shape"] = int(shape_value)
	var seed_value: Variant = layout.get("scenery_seed")
	if typeof(seed_value) == TYPE_INT:
		result["seed"] = seed_value
	if layout.has_method("is_ironwall_siege") and bool(layout.call("is_ironwall_siege")):
		result["ironwall"] = true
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
			var role_value: Variant = spawn.get("role")
			var layer_value: Variant = spawn.get("layer_index")
			towers.append({
				"p": p,
				"o": int(spawn.get("owner_type")),
				"s": int(spawn.get("soldiers")),
				"role": int(role_value) if role_value != null else 0,
				"layer": int(layer_value) if layer_value != null else 0,
			})
	towers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["p"] as Vector2).y < (b["p"] as Vector2).y)
	result["towers"] = towers
	var walls: Array = []
	var walls_value: Variant = layout.get("walls")
	if typeof(walls_value) == TYPE_ARRAY:
		for item in (walls_value as Array):
			if not (item is Resource):
				continue
			var wall: Resource = item
			var wa: Variant = wall.get("start")
			var wb: Variant = wall.get("end")
			if typeof(wa) != TYPE_VECTOR2 or typeof(wb) != TYPE_VECTOR2:
				continue
			var layer_value: Variant = wall.get("layer_index")
			walls.append({"a": wa, "b": wb, "layer": int(layer_value) if layer_value != null else 0})
	result["walls"] = walls
	return result

func set_layout_path(path: String) -> void:
	var info := read_layout(path)
	_map_size = info["map_size"]
	_shape = int(info.get("shape", 0))
	_towers = info["towers"]
	_walls = info.get("walls", [])
	_ironwall = bool(info.get("ironwall", false))
	_seed = int(info["seed"])
	queue_redraw()

func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var margin := 10.0
	var scale_f: float = minf((size.x - margin * 2.0) / maxf(_map_size.x, 1.0), (size.y - margin * 2.0) / maxf(_map_size.y, 1.0))
	var field_size: Vector2 = _map_size * scale_f
	var origin: Vector2 = (size - field_size) * 0.5
	var field := Rect2(origin, field_size)
	var center: Vector2 = origin + field_size * 0.5
	var border_col: Color = Color(0.66, 0.56, 0.4) if _ironwall else Color(0.88, 0.8, 0.55)
	var ground_col: Color = Color(0.37, 0.33, 0.26) if _ironwall else Color(0.47, 0.73, 0.33)
	if _shape != LevelLayout.MapShape.RECTANGLE:
		var outer := PackedVector2Array()
		for p in LevelLayout.shape_polygon(_map_size, _shape, 0.0):
			outer.append(center + p * scale_f)
		draw_colored_polygon(outer, border_col)
		var inner := PackedVector2Array()
		for p in LevelLayout.shape_polygon(_map_size, _shape, 1.1):
			inner.append(center + p * scale_f)
		draw_colored_polygon(inner, ground_col)
	else:
		draw_rect(field.grow(3.0), border_col)
		draw_rect(field, ground_col)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for i in 46:
		var wp := Vector2(rng.randf_range(-0.47, 0.47) * _map_size.x, rng.randf_range(-0.45, 0.45) * _map_size.y)
		if _shape != LevelLayout.MapShape.RECTANGLE and not LevelLayout.shape_contains_point(_map_size, _shape, wp, 1.8):
			continue
		var near := false
		for t: Dictionary in _towers:
			if wp.distance_to(t["p"] as Vector2) < 3.5:
				near = true
				break
		if not near:
			draw_circle(center + wp * scale_f, maxf(1.6, scale_f * 0.55), Color(0.24, 0.5, 0.25) if not _ironwall else Color(0.27, 0.26, 0.22))
	# Ironwall walls: dark masonry lines with a bronze cap.
	for w: Dictionary in _walls:
		var wa: Vector2 = center + (w["a"] as Vector2) * scale_f
		var wb: Vector2 = center + (w["b"] as Vector2) * scale_f
		var layer: int = int(w.get("layer", 0))
		var line_col: Color = Color(0.28, 0.27, 0.26) if layer > 0 else Color(0.36, 0.35, 0.33)
		var cap_col: Color = Color(0.68, 0.56, 0.36) if layer > 0 else Color(0.52, 0.5, 0.46)
		draw_line(wa, wb, Color(0, 0, 0, 0.3), maxf(3.0, scale_f * 1.1), true)
		draw_line(wa, wb, line_col, maxf(2.2, scale_f * 0.72), true)
		draw_line(wa, wb, cap_col, maxf(1.0, scale_f * 0.26), true)
	for t: Dictionary in _towers:
		var sp: Vector2 = center + (t["p"] as Vector2) * scale_f
		draw_circle(sp, scale_f * 3.4, TeamColors.territory_for_owner(int(t["o"])))
	for t: Dictionary in _towers:
		var sp: Vector2 = center + (t["p"] as Vector2) * scale_f
		var col: Color = TeamColors.for_owner(int(t["o"]))
		var role: int = int(t.get("role", 0))
		var gate: bool = role == 1
		var capital: bool = role == 3 or role == 4 or role == 9
		var r: float = maxf(4.5, scale_f * (1.55 if gate else 1.2))
		if gate:
			draw_circle(sp, r + maxf(1.2, scale_f * 0.32), Color(0.9, 0.68, 0.34, 0.95))
		elif capital:
			draw_circle(sp, r + maxf(1.0, scale_f * 0.28), col.lightened(0.3))
		draw_circle(sp + Vector2(0, 1.5), r, Color(0, 0, 0, 0.3))
		draw_circle(sp, r, col.darkened(0.3))
		draw_circle(sp, r * 0.7, col)
